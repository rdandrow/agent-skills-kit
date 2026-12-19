# Where a server meets its failures and its callers (`work-step` step 4)

Read this before writing the tests for an item that touches how an API reports
errors, who may call an endpoint, a health check, a database connection pool,
configuration the app reads from its own database, or a switch that's on only in
tests. Each section says what to build and what to test. It names no
driver's settings, because they differ: find yours in its docs or installed source,
prove them with the tests here, and record what you learn on the profile's
**Run → Quirks** line.

## 1. An API's errors

- **"Not found" and "the lookup failed" are different answers.** Give the missing
  record its own error type, and turn only that type into a 404 (and a refusal
  section 5 hides as missing). A bare `catch` that
  maps everything to "not found" reports an outage as missing data, and no alert fires.
- **Only errors you wrote for clients keep their message.** Anything else (a driver
  error, a bad environment variable, a bug) goes out as a generic message with a 500:
  no stack, host name, or query text.
- **The original goes to the server's log or error reporter, once,** at the same
  boundary that hides it. Expected errors aren't reported as failures.
- **A message or log line that repeats what the caller sent** (a field name, a path,
  a value) escapes it where the message is built, or a line break or a control
  character forges a log line. For the tests,
  load `kit-testing:review-tests` (if it's enabled) only to open `untrusted-input.md` at that skill's base directory with Read, not by searching, and read
  **Text that comes back in an error or a log line**.
- **The boundary covers the whole request,** including what runs before the handler:
  reading the session, checking the environment, opening a connection.

Test it over HTTP, not by calling the handler function:

- A missing record gives 404 with its own message, and nothing is reported.
- With the database unreachable (a connection string to a closed port), the same
  request gives 500, not 404. The body has no host, port, or driver text, and the
  reporter got the original error once.
- An error thrown while the request's context is being built is hidden the same way.

## 2. Configuration read from the database

**Write it strictly, read it leniently.** Validate the whole value when it's saved.
When it's read, let each missing or invalid field fall back to its own default, and
log which field did, so one bad row can't fail every page. Do this only where the
default is safe to run with: a value that grants access or sets a price should fail
instead. Test a stored value with one bad field: the good fields survive.

## 3. An idle pooled connection that dies

A server restart, or a host that closes idle connections, kills connections while
they sit in the pool. Find out what your driver and pool do then. Three answers seen:
the pool raises an error event that ends the process if nothing listens for it; the
next query is handed the dead connection and fails; the pool notices and replaces it.

- **A restart kills every pooled connection, not one.** A setting that tests each
  connection before use can still wait between dead ones: one pool's documented option
  was instant with one dead connection, took 7.5 seconds with four, and hit the pool's
  30-second timeout with eight. Prefer whatever replaces all the dead ones at once.
- **If you retry, replace the pool's dead connections first,** or the retry can be
  handed another one. Retry once, and only when the server closed the connection. Not
  after a timeout: the second try doubles the wait in a plain outage, and a driver may
  give timeouts the same base error class as a lost connection. And only what's safe to
  repeat: a write whose connection died may already have been committed.

Test with real deaths: open as many connections as the pool holds and return them,
then end them from a separate connection (Postgres: `pg_terminate_backend`, for the
pids of this test's `application_name` only) and make a request. It succeeds within a
second or two, and the process is still running.

## 4. A health check

- **Ping through the pool the app uses,** not a new connection made for the check:
  a fresh one can succeed while the app's pool is stuck.
- **Answer only up or down:** 200 or 503, with `Cache-Control: no-store`. The reason
  goes to the log, never the body.
- **One time limit covers the whole check:** the wait for a pool slot, connecting, and
  the query. These are usually separate settings, and a default can be 30 seconds or no
  limit at all. A connect timeout doesn't cover a connection that's already open and
  has gone silent (a network partition), and a statement timeout the server enforces
  can't reach you across a dead network.
- **The query's limit is the ping's own.** Set on the shared pool, a one-second query
  limit also ends every slower query the app makes. If the wait for a slot or for
  connecting can only be set for the whole pool, set it there, to a value that keeps
  the check within its limit and that ordinary requests can live with too.
- **When the limit passes, the query ends and its connection is thrown away.** Racing
  the ping against a timer isn't enough: it answers on time, but the abandoned ping
  keeps its connection, and a few checks use up the pool. Look for a client-side query
  limit (and check that its connection doesn't go back in the pool). With none, a timer
  that closes the ping's connection did it on the driver tried. Cancel that timer
  before the connection goes back, or it closes it under the next request.
- **Nothing that runs after the limit may touch the network without its own limit,**
  such as a driver's cancel, or a call that tests the pool's other connections.
- **Don't let this check restart the app.** A platform that restarts a process when
  its liveness check fails would restart every copy during a database outage, which
  fixes nothing. Use it for monitoring. Point liveness at an endpoint that doesn't
  touch the database, and readiness too, unless the app can serve nothing without the
  database: every copy fails this check at the same moment.

Test each way it can fail, with a time limit on the test itself. **All three belong to
the item:** a check that hangs on a silent connection passes the first test, so don't
stop there and report the others as left over. In a trial of this file, an agent did,
and committed the hang.

- **Refused:** a connection string to a closed port gives 503 within the limit, and no
  details.
- **Frozen halfway:** put a small TCP proxy in front of the test database, make one
  check that passes (the connection is now open and pooled), then have the proxy
  stop forwarding without closing anything. Start more checks than the pool has
  connections, all at once, then one more when they're done. **Every one** gives 503
  within the limit: the first wait on the query, the rest on a slot or on connecting.
- **Recovery:** let the proxy forward again. Both the check and an ordinary query
  work, with no restart.

Then look at the real thing once: with the app running, stop the database, see 503
within the limit and the process still up, start it again, and see 200. Only if you
started that database, and stop it the way `run-locally` step 5 says and start it
as `run-locally` step 2 says.
If it was already running, the proxy tests are enough.

## 5. Who may call an endpoint

Agents test a new endpoint's callers well without help. In a trial, every run
checked a guest, a lower role, and an owner in another organization, asserted the
exact status codes, and mutated the policy. Every run also skipped two things:

- **A test that lists the app's routes and fails on one with no authorization
  rows.** Read the routes from the framework's router, not from a hand-kept list,
  and keep the expected outcomes in one table: method and path × caller → allowed,
  401 (or the app's login redirect), 403, or 404. Key it on the method too: one path
  can serve a public GET and a staff-only PATCH. A route with no rows then fails CI,
  so the next one can't ship untested. Routes the framework adds itself, and public
  ones, get rows too, saying who may call them; a public row is a decision, so say
  so in the table, rather than an exemption.
- **The routes already there.** When the item brings in the table, give every
  existing route its rows, not only the new ones, in a commit of their own that the
  PR names. In the trial app, no existing route had a single test that a caller is
  refused. A row that shows an existing route letting in a caller it shouldn't is a
  bug: fix it in its own commit, or list it under the PR's "Left for the user" when
  the rule is the user's call.

Every route gets rows for the same callers: anonymous, each role, the same role in
another tenant (a role held there never counts here), and a user who doesn't own the
resource. Answer 404 for a resource the caller shouldn't learn exists, with the same
body as a real missing record (section 1), and 403 where its existence isn't secret;
write the choice down where step 4 says exceptions go. Assert the code, never only
"it failed", and for a refused write, that nothing changed. What an allowed caller
gets back is the item's own tests' job. Give each refused call a valid request, so
the row shows the policy and not a validation error.

## 6. A switch for tests only

A fake mail sender, a rate limit turned off, a login that skips its email: a switch
that changes what the app does under test must never be on in a real install.

- **Each switch is off unless set to one exact value** (`1`, `off`), and any other
  value stops the app at startup. Don't key it on the stack's production mode
  (`NODE_ENV` and the like): a test server often runs a production build.
- **The check that allows it fails closed: a real install unless something says
  otherwise.** Honor a switch only when a marker that the test setup sets says this
  is a test run (say `APP_ENV=test`, set in the e2e runner's config and the CI job),
  and refuse it otherwise. Don't look for production by one value
  (`DEPLOY_ENV === "production"`): a self-hosted install, a renamed environment, or
  a new host sets nothing, and the check opens. In a trial, agents got the switch
  itself right and this check wrong: one did exactly that, one saw the gap and left
  the item unfinished. Where the host marks its production deploys, that marker
  wins over the test marker, so the test setup must not carry it (a start script
  shared with deploys may export it).
- **A marker value the check doesn't know counts as a real install.** With a switch
  set, stop at startup and name the variable and its value. With none set, start as
  usual: an existing variable may already hold values like `staging`. A variable
  only the test setup sets avoids the question.
- **One test per branch:** no marker at all (the switch is refused), each known
  value, an unknown value, the test marker under the host's production marker, and
  the test marker with the stack's production mode on, the way the test server runs.
- **The protection still has a test with it on:** for each thing a switch turns off,
  one test runs with the switch off and expects the protection (N+1 attempts, then
  a 429; the real sender called). `kit-testing:review-tests` (if it's enabled)
  reports a missing one, in its `e2e-review.md`.

## Before moving on

Tests that need a real database follow `kit-testing:db-integration-tests` (if it's
enabled). In `work-step` step 5, the mutations worth making are the ones each rule guards
against: map every error to 404, send the original message, remove whatever
handles a dead connection, remove the time limit, replace it with a bare race against
a timer (the frozen or the recovery test must fail), remove a policy check, widen one
by a role, drop its tenant condition, delete a route's rows (the route-list test
must fail), and let a test-only switch on with no test marker.
