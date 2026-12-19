# Checking a tool before you rely on it

For `work-step`'s rule "check the tool, not your memory", when a design or a fix
rests on how a tool behaves, and for any trial run of a tool. The shell traps that
spoil a trial (zsh's word splitting, a `$(a || b)` fallback) are in `run-locally`'s
**Shell traps**.

## Run it, not only read about it

- **Run what a design rests on, even when the docs answer it.** In one repo the docs
  said a setting made a failing hook block the call; a trial found a failure it
  doesn't cover (malformed output with a success exit code), and found a command that
  works headless though no doc lists it.
- **A delegated docs search is a lead, the conclusion isn't.** Ask a search agent for
  a URL and a verbatim quote for each answer, and "not found" where there is none,
  then read the quotes the work rests on yourself. In the same repo an agent's summary
  reported two sentences as missing from a page that has them.
- **Read a description to its end before quoting it, and search the API reference
  before writing that something can't be done.** A parameter's first sentence can say
  what its second takes back ("will be ignored" when it can't apply, with no error).
- **Say what the trial didn't cover:** run as the user, not in a container; one
  version; one platform.

## Make a trial prove something

- **Prove the outcome with a side effect, not with a model's report.** A command that
  creates a marker file shows whether a "blocked" call ran. What the model says
  happened is a claim.
- **Make the trigger specific to the call under test.** A hook that refused any input
  holding a marker word refused the call that *started* the sub-agent, because the
  word was in its prompt, so the trial showed nothing about sub-agents. Match on the
  tool too.
- **A model declining is not the control working.** Asked to overwrite a settings
  file, a model declined, and a "settings are protected" trial looked like a pass;
  told it was a test, it did it. Record the tool's behavior, not the model's caution.
- **Check a value's shape before a trial uses it** (`run-locally`'s **Shell traps**):
  a fallback that captured two lines makes the tool refuse the input, and the refusal
  reads as the thing under test failing.
- **A stub of a tool goes in a temporary directory put first on `PATH`, never over
  the real binary.** In one repo a stub written over the test runner's own binary, to
  test a CI summary's grep, was never put back: every local test run for a day exited
  0 and ran nothing, until a baseline showed a score and no test count.
- Vary one thing per run. A run that bills (a model request, a paid service) needs
  the user's go-ahead first, with its cost; one go-ahead can cover a batch.

## A trial of something that needs a credential

It can usually run with none: put a stub where the service goes, a few lines on a
loopback port or a Unix socket (`run-locally`'s **Shell traps** has the socket path
limit) that log each request and answer, or forward without a credential to
something public. That shows the paths, the headers, and whether the tool accepts
the route.

- **Assume the tool sends every credential it can find to wherever it's pointed.**
  In one repo, a CLI pointed at a stub with no API key set sent the machine's own
  sign-in to it. Before a run, take away what it could find (its config directory,
  its environment variables, its keychain entry if it can be told not to look), keep
  the stub on loopback, log a credential only as a short prefix and its length, and
  delete the log afterwards. Tell the user if one was sent anyway.
- **Say what a stub can't show:** anything the real service decides (a permission, a
  refusal, a limit).

## What an agent CLI loads, at no cost

Which plugins, skills, agents, and MCP servers Claude Code loads can be read without
a model request (checked on 2.1.345): a placeholder key and a base URL on a loopback
port nothing listens on, with no settings of yours loaded. Settings matter: an `env`
in them overrides the variables on the command line (tried: a base URL from settings
got the request), and they can start MCP servers. So the check runs with an empty
config directory (from a `mktemp -d` run on its own, or one under the scratchpad) and
no setting sources, and passes each plugin to try by path:

```sh
CLAUDE_CONFIG_DIR=<empty dir> ANTHROPIC_API_KEY=placeholder ANTHROPIC_BASE_URL=http://127.0.0.1:9 \
  perl -e 'alarm 25; exec @ARGV' claude -p hi --setting-sources "" \
  --plugin-dir <plugin dir> --output-format stream-json --verbose \
  --no-session-persistence </dev/null 2>/dev/null | head -1
```

Managed settings (an organization's) still apply: unverified whether they can send
it elsewhere, so don't run it where an administrator sets the API's address.

- The first line (`"subtype":"init"`) lists each plugin with its source and version,
  every skill, every agent, the tools, and the MCP servers. It's the proof that a
  plugin's own files load, which a check of the install alone isn't; whether a repo's
  settings enable it is the install check's part (`project-profile`). Point
  `--plugin-dir` at the copy to try, or at the installed one (its `installPath` in
  `claude plugin list --json`).
- The run then retries the dead port for minutes; the `perl` alarm stops it (macOS
  has no `timeout` command).
- A fresh config directory acts like a first run, which can differ from a second run
  on the same directory: in one repo a first headless run started without a
  pre-installed plugin that the second had. Run it twice on the same one: make it
  once, and write its path into both runs. `claude plugin …` commands make no model request either, but write
  to the config directory: isolate it the same way.

## Headless runs leave sessions behind

A `claude -p` run saves its session under `~/.claude/projects/`, one directory per
working directory. Pass `--no-session-persistence` to runs that don't test resuming.
Otherwise remove what your trials left with `claude purge --dry-run <dir>`, then
`claude purge -y <dir>`, for each directory made only for those runs, never another:
purge deletes every session recorded under it, so never a worktree that you or another
session worked in (`wrap-up` step 1). Do it **before removing the directory, with its resolved path**
(`cd <dir> && pwd -P`), which the session is recorded under: on macOS `/tmp` and
`/var` (where `mktemp -d` makes them) are under `/private`. For one already removed,
write the resolved form out: given `/tmp/…` then, purge prints "No Claude Code project
data found" and exits 1, while `/private/tmp/…` still finds the session (2.1.345,
tried).

## When the item's main tool isn't installed

Ask the user how it will be got: they install it, you install an alternative they
name, or it runs in CI only. Meanwhile build and commit the parts that can be
checked without it, run the trials that need only tools at hand, and hold the code
that would be written against the missing tool until it runs. In one repo an item
that builds container images went ahead this way on a machine with no container
tool: its sample project and plugin trials were done, and the build waited. Say in
the PR what was never run.
