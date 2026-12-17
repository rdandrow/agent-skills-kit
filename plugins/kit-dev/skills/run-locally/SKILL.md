---
name: run-locally
description: Start this repo's app (and any services it needs, like a database) locally, confirm it is actually serving, run a production build, and stop and clean up everything you started. Use before reporting any user-visible change complete, before backend tests that need a service, when tests fail with connection errors, and at the end of any session that started a server or service.
---

Read the **Run** section of `.claude/project-profile.md` first. It has this repo's
start command, ready check, port, services, and quirks. If the profile is missing or
the Run section is empty, use the `project-profile` skill to fill it in, or ask the
user for the start command and URL. Don't guess.

The rule throughout: **leave the machine the way you found it.** Anything already
running belongs to the user; anything you start, you stop.

## 1. Check what's already running

```sh
lsof -nP -iTCP:<port> -sTCP:LISTEN || echo "no listener visible"   # each port the profile lists, services too
```

`lsof` exits 1 when it finds nothing, which is the outcome you want, not an error. But
"nothing visible" isn't proof the port is free: without root, `lsof` may not show
sockets owned by other users (a system database, a root-owned container proxy), and a
missing `lsof` also exits non-zero. Before treating a port as free, confirm with the
ready check or `nc -z 127.0.0.1 <port>` that nothing answers.

Also run each service's ready check (a database that's already up belongs to the user),
and the profile's **Status / stop** command for **every** server it lists (dev,
preview, anything else), not just the dev server. Some frameworks detach preview servers into daemons too, when an agent runs
them, and those outlive the shell that started them.

- If something is already listening, it's the user's or an earlier turn's. Use it if
  it's this app (run the ready check), and don't stop it later. If it's something else,
  ask before doing anything.
- Write down what was already running. Step 5 depends on it.
- For services managed by a service manager, also write down whether each is
  **registered** to start at login or boot (the user's setup, which you never change).
  For Homebrew, this prints "not registered" only when that's certain:

  ```sh
  brew services info <formula> --json | jq -e '.[0].registered == false' >/dev/null && echo "not registered"
  ```

  Anything else (registered, a brew error, a missing field, no `jq`) counts as
  registered. Step 5 runs it again to spot a registration made during the session.

## 2. Start services (only if the profile lists any)

Start each one for this session only, with the "run once" form. For Homebrew that's
`brew services run`: **never `start` or `restart`**, which register the service to
launch at login (or boot). Then wait on its ready check with a time limit:

```sh
for i in $(seq 60); do <ready-check> && break; sleep 0.5; done; <ready-check> || echo "NOT READY"
```

A loop like this is a compound command, so sessions with strict permissions may block it
or prompt for it. Prefer a single command when the tool can retry on its own (see the
`curl` form in step 3).

If a service was already running when you arrived, leave it running at the end and
say so.

- **Check it's the right one.** More than one version of a service can be installed,
  and only one can hold the port. Confirm the version that answers matches the
  profile's **Services** line (which should match CI and production), not just that
  something answers.
- **Throwaway test resources** (databases, buckets, queues created per run) get a fixed
  name prefix, so a leak check can count them afterwards. A setup that fails partway
  must still remove what it created.

## 3. Start the app

Run the start command in the background with its output going to a log in the
scratchpad (or in a `mktemp -d` if there's no scratchpad, never at a fixed name in
`/tmp`). Prefer the Bash tool's `run_in_background` so the harness owns the process.
Otherwise:

```sh
<start-command> > <scratchpad>/server.log 2>&1 &
# No scratchpad: run `mktemp -d` once, and write the path it prints here and in every
# later command (reading the log, removing it): a variable doesn't outlive one command.
```

Wait until it actually serves instead of sleeping a fixed time. One command, so it
works under strict permission rules:

```sh
curl --retry 60 --retry-delay 1 --retry-connrefused --max-time 5 --retry-max-time 120 \
  -sf -o /dev/null -w '%{http_code}\n' <url>
```

`--retry-connrefused` makes it wait for a server that isn't listening yet. `--max-time`
stops one attempt from hanging on a server that accepts the connection but never
answers, and `--retry-max-time` caps the whole wait. Raise them if the profile says the
first boot is slow.

If the ready check never passes:

- Read the log before anything else. Most dev servers move to the next free port
  when theirs is taken and print the real `Local:` URL there.
- Some start commands exit right away because the server detached itself as a
  daemon. The profile's Quirks line will say so. Use the status command, not the
  exit code.
- A first boot after a dependency change can take longer (dependency
  re-optimization). Give it one more wait before calling it broken.

Report the URL that actually served, not the default one.

## 4. Production build

Before calling a change done, run the profile's **Production build** command too. Dev
servers skip things a build validates (type checks, content schemas, generated
routes, sitemaps). If the profile says the build doesn't type-check, also run the
types command from the **Test** section.

## 5. Stop and clean up

At the end of the work session, not between commands:

1. Stop the app the way you started it: stop the background task, or use the
   profile's stop command for daemonized servers.
2. Check the port is free. Package-manager wrappers (`npm run`, `composer`) often fork
   the real server as a child, so stopping the wrapper can leave the port bound. If it's
   still bound **and you confirmed in step 1 that it was free**, stop that listener.
   Never kill by port when you didn't start the process.
3. Stop the services you started (not the ones that were already running), in a way
   that keeps the user's registrations (item 4). Clear any state the profile says goes
   stale, such as per-worker test databases. Run the profile's leak check for
   throwaway resources (for example, count databases with the test prefix) and remove
   leftovers you created. Remove a `mktemp -d` you made for the log, once you've read it.
4. **Stop services without changing their registration.** This rule overrides a
   profile stop command that uses plain `brew services stop`, because plain `stop`
   also **unregisters** the service (it deletes the login or boot registration).
   - **macOS:** `brew services stop --keep <formula>`. `run` never registers a service
     on macOS, so `--keep` leaves nothing of yours behind and never removes the user's.
   - **Linux:** `run` installs a unit file, so use plain `brew services stop` only if
     step 1 printed "not registered"; otherwise `stop --keep`.
   - Older Homebrew without `--keep` (`brew services stop --help` doesn't list it):
     ask the user before stopping a service that may be registered.
   - Don't use `brew services kill`: it refuses to stop services set to restart
     automatically (the Postgres formulas are), so the server keeps running.

   Then run step 1's check again. If a service was "not registered" at the start and
   isn't now, something registered it during the session: tell the user, and don't
   undo it yourself. Don't grep `~/Library/LaunchAgents` for any of this: it matches
   other versions' files and misses `sudo` registrations in `/Library/LaunchDaemons`.

In your final message, say what you stopped and what you left running.

## Things that break a running server

- **Installing dependencies under it.** `npm ci`, `composer install`, or switching to a
  branch with different lockfiles replaces files out from under the server, and
  bundlers often exit or keep serving stale output. Stop the app first and restart it
  afterwards.
- **Port collisions with test runners.** E2E and Lighthouse configs often bind their
  own ports. A leftover server there gets tested instead of the fresh build, unless the
  config refuses busy ports (`reuseExistingServer: false`, a port guard). Stop servers
  you started on those ports before running the suites.
- **Other tools touching the dev server's state files.** Some stacks find the dev
  server through a marker file (for example a "hot" file that tells the backend to use
  the dev server instead of the last build). If a test runner or build writes or
  deletes that file, the app quietly falls back to stale built assets. Confirm the page
  is actually served by the dev server before trusting a visual check.
- **A change to something it loads at startup** (a content schema, generated types)
  that a dev server you started keeps serving stale after a restart and a cache clear: check
  the production build (step 4) before spending more time on the dev server. If the
  build is right, review against the served build and record the dev-server gap in the
  profile's **Run → Quirks**. In one repo, ten minutes of restarts went on a content
  schema change that the build had picked up all along.

## Shell traps

These look like a broken repo or a broken tool, and are the shell:

- **zsh, macOS's default shell, doesn't split an unquoted variable into words.**
  `docker run $OPTS image` passes every flag as one argument ("unknown flag"), and a
  loop over gates held as strings (`g="e2e -- --reporter=dot"; npm run $g`) gets
  `Missing script: "e2e -- --reporter=dot"`. Give each command its own line, use an
  array, or run it through `bash`. In two repos this failed several runs before any
  of them tested anything.
- **`v=$(cmd-a || cmd-b)` keeps what `cmd-a` printed before it failed,** so the value
  is two lines: `git rev-parse HEAD~5` in a shallow clone prints `HEAD~5`, then
  fails. Check a captured value's shape before you use it. In one repo a trial passed
  such a value to a pin and read the tool's refusal as the pin not working.
- **A Unix socket's path is limited to about 100 bytes** (104 on macOS, 108 on
  Linux), and a session scratchpad's path is longer. A server told to listen there
  fails, and its client reports only "invalid argument". Start both ends from the
  socket's directory, and name it by a relative path.

## Updating the profile

If you hit a quirk that cost time and isn't in the profile (a hang, a port clash, a
command that exits early), add one line under **Run → Quirks**.
