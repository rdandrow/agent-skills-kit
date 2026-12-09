# When the browser tools are missing (`browser-check`, Pick the tool)

Read this when the repo has no Playwright CLI, when browser tools are present in some
sessions and missing in others, or when there are none at all.

**No Playwright CLI in the repo?** Then a browser MCP server's "run code" tool
(`browser_run_code_unsafe` in `@playwright/mcp`) is the sequence path: run each
scenario, its actions and then the state reads, as one call that returns numbers. It's
one permission prompt instead of one per click, with no gaps between steps.

**Browser tools that come and go with the client** (present in some sessions,
missing in others) leave checks to chance. Suggest a project-scoped server instead:
`@playwright/mcp` in the repo's `.mcp.json`, pinned to a version. Before writing its
flags into the profile, read its `--help` from that version (`--isolated` for a fresh
profile each session; `--caps vision` adds the coordinate mouse tools a canvas
needs; `--output-dir` for auto-named output). Claude Code doesn't connect to a
`.mcp.json` server until the user approves it (`claude mcp list` shows it as
pending approval, per its `--help`), and in one repo a server added mid-session only loaded after a restart.
Adding it is the user's decision.

**No browser tools at all**, and the profile rules out Playwright:

1. Check what can be checked without a browser: the page HTML contains the dev
   client (for Vite, `@vite/client`), `curl` returns 200 for the entry module and
   each module you changed (on a dev server, that means it compiled), and the dev log
   shows no errors.
2. Hand the visual check to the user: a numbered list, one behavior and its expected
   result per line, with the dev server left running. The screenshots they send
   back are the visual evidence; read them like your own. In one repo, every visual
   check of a feature ran this way, and the user's screenshots found three real
   issues.
3. Report plainly that you did no visual check yourself.
