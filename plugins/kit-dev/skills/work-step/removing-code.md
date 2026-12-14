# Removing code (work-step step 4)

Read this before an item removes code, a route, a schema object, or a build input.
Removing something is a behavior change like any other: the proof that nothing uses
it is the test-first step, and it goes in the PR.

## Code

- **Find every way it's reached, not only the direct calls:** routes, the dependency
  container's bindings, configuration, event listeners, scheduled jobs, templates,
  and dynamic calls (a class or method named in a string, reflection). A search for
  the name finds most; a string built at run time finds none, so read the code that
  builds names.
- **Delete the tests that exist only for it** in the same change, and keep every test
  of what stays. This is the one case where deleting a test is right: its subject is
  gone. List each deleted test in the PR as dropped on purpose, with why, so a review
  of the tests (`kit-testing:review-tests` section 3, if it's enabled) doesn't flag it.

## Schema

- **Remove schema through a new migration**, never by editing one that has run (where
  a generator owns the migrations, change the schema and regenerate:
  `kit-testing:db-integration-tests`, if it's enabled). Where the repo has down
  migrations, run the rollback once (down, then up again).

## Database indexes, with no production statistics

Usage statistics are the usual proof. Without them, show which indexes the queries
can use:

1. Capture every query the test suite runs, with a temporary hook that writes the SQL
   and its bindings to a file. Never commit the hook.
2. `EXPLAIN` each distinct query on a copy of the dev schema with sequential scans
   disabled (in Postgres, `SET enable_seqscan = off`; other databases: unverified), so
   the planner names the index it would pick.
3. Drop the candidates on the copy and run the plans again. A query that now falls
   back to a sequential scan lost real index access: keep what it used.

Traps:

- A full scan of a covering index, with no key condition, is the planner avoiding
  the disabled sequential scan, not a real use of that index.
- Small data shows which indexes *can* serve the queries, not how fast, and it hides
  an index whose value is its order. Before dropping one the check calls unused, read
  its queries' filter, `ORDER BY`, and `LIMIT`. In one repo the check called a
  three-column comment-thread index unused; it served the post page's ordered, unlimited
  load of comments, and stayed. The same check dropped 21 of 43 indexes on four tables
  with no query losing index access.

## Build inputs

To prove that removing a build input (a CSS framework's content source, a glob in a
bundler or content config) drops nothing the app uses: clear every cache the build
reads, build once with it and once without, and compare the outputs byte for byte
(`cmp`). Identical clean builds settle it, with no item-by-item audit. A build with
warm caches shows what the stray input was adding: in one repo, about 15 KB of CSS
from cached error pages.
