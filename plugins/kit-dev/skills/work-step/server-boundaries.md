# Where a server meets its failures (`work-step` step 4)

Read this before writing the tests for an item that touches how an API reports
errors, a health check, a database connection pool, or configuration the app reads
from its own database. Each section says what to build and what to test. The examples
name drivers only to show how they differ: check what yours does.

## 1. An API's errors

- **"Not found" and "the lookup failed" are different answers.** Give the missing
  record its own error type, and turn only that type into a 404. A bare `catch` that
  maps everything to "not found" reports an outage as missing data, and no alert fires.
- **Only errors you wrote for clients keep their message.** Anything else (a driver
  error, a bad environment variable, a bug) goes out as a generic message with a 500:
  no stack, host name, or query text.
- **The original goes to the server's log or error reporter, once,** at the same
  boundary that hides it. Expected errors aren't reported as failures.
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
they sit in the pool. Find out what your driver and pool do then, from their docs or
source, because the answers differ:

| Pool | When an idle connection has died | What to set |
|---|---|---|
| node-postgres | The pool emits `error`. With no listener, the process exits | `pool.on('error', …)` that logs. The pool drops the connection itself |
| psycopg's `ConnectionPool` (3.3) | Nothing until it's used: the next query gets a dead one and fails | On a connection error, call `pool.check()`, which replaces every dead connection at once, and retry once |
| SQLAlchemy (2.1) | The same | `pool_pre_ping=True`: one dead connection found replaces them all |

- **A restart kills every pooled connection, not one,** so try it with the pool full.
  psycopg's documented `check=ConnectionPool.check_connection` waits longer after each
  dead connection it meets: instant with one, 7.5 seconds with four, and with eight the
  request failed at the pool's 30-second timeout.
- **Retry only what's safe to repeat.** A read is. A write whose connection died may
  already have been committed.
- **Test with real deaths:** open as many connections as the pool holds and return
  them, then end them from a separate connection (Postgres: `pg_terminate_backend`, for
  the pids of this test's `application_name` only) and make a request. It succeeds
  within a second or two, and the process is still running.

## 4. A health check

- **Ping through the handle the app uses,** not a new connection made for the check:
  a fresh one can succeed while the app's pool is stuck.
- **Answer only up or down:** 200 or 503, with `Cache-Control: no-store`. The reason
  goes to the log, never the body.
- **Put a time limit on the whole check:** the wait for a pool slot, connecting, and
  the query. A connect timeout doesn't cover a connection that's already open and has
  gone silent (a network partition), and a statement timeout the server enforces
  can't reach you across a dead network.
- **When the limit passes, the query must end and its connection be discarded.**
  Racing the ping against a timer answers on time, but the abandoned ping keeps its
  connection: tried on node-postgres and psycopg with a pool of two, two checks used
  up the pool, and on node-postgres it stayed stuck after the network came back.
  What worked, with the pool recovering by itself:
  - node-postgres 8.23: its client-side `query_timeout`
  - psycopg 3.3, which has no such setting: a `threading.Timer` that calls
    `conn.close()` on the ping's connection. (`asyncio.wait_for` on its async pool took
    11 seconds for a 1-second limit: psycopg first tries to cancel the query over the
    same dead network.)
  - another driver: look for a client-side query or socket timeout, and prove it with
    the frozen test below
- **Don't let this check restart the app.** A platform that restarts a process when
  its liveness check fails would restart every copy during a database outage, which
  fixes nothing. Point readiness and monitoring at this check, and liveness at one
  that doesn't touch the database.

Test each way it can fail, with a time limit on the test itself. **All three belong to
the item:** a check that hangs on a silent connection passes the first test, so don't
stop there and report the others as left over. In a trial of this file, an agent did,
and committed the hang.

- **Refused:** a connection string to a closed port gives 503 and no details.
- **Frozen halfway:** put a small TCP proxy in front of the test database, make one
  check that passes (the connection is now open and pooled), then have the proxy
  stop forwarding without closing anything. The next check gives 503 within the limit.
- **Recovery:** while frozen, make more checks than the pool has connections. Let the
  proxy forward again, and both the check and an ordinary query work, with no restart.

Then look at the real thing once: with the app running, stop the database, see 503
within the limit and the process still up, start it again, and see 200. Stop it only if you
started it (`run-locally`); if it was already running, the proxy tests are enough.

## Before moving on

Tests that need a real database follow `kit-testing:db-integration-tests` (if it's
enabled). In step 5, the mutations worth making are the ones each rule guards
against: map every error to 404, send the original message, remove the pool's
listener, check, or retry, remove the time limit.
