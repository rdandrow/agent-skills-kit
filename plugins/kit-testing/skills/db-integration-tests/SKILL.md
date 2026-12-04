---
name: db-integration-tests
description: Write and review integration tests that run against a real database (Postgres, MySQL, etc.) instead of mocks. Covers choosing the harness, one throwaway database per run, isolation without transaction rollback, factories, testing constraints by error code, proving constraint tests read the real schema by mutating the migration, tenant or organization scoping traps, concurrency tests, migration tests, and leak checks. Use when adding a table, migration, constraint, scoped query helper, or repository function, when setting up a test database, when DB tests are flaky or leave databases behind, and before trusting a test that claims the database enforces something.
---

Read the **Run** (**Services**: engine, version, test-resource prefix, leak check) and
**Test** (commands, **Test locations**) sections of `.claude/project-profile.md`, and
load the skill on its **Plan → Conventions skill** line if there is one: it may already
settle the harness and the data rules. If the profile is missing, use
`kit-dev:project-profile` (if it's enabled) or ask the user. If it doesn't say how the
test database is created, ask before inventing a setup.

The point of these tests: **the database is where the guarantees live** (uniqueness,
foreign keys, exclusion constraints, row scoping). A mock of the database can't break
the way the real one does, so a test against a mock proves nothing about them.

## 1. Use the real engine

- Run the same engine **and major version** as production and CI. Note it on the
  profile's **Run → Services** line. Two versions can be installed on one machine,
  and only one holds the port (`kit-dev:run-locally` step 2, if it's enabled).
- Don't substitute a lighter engine (SQLite for Postgres) when the app uses
  engine-specific features: full-text search, JSON operators, partial indexes,
  range types, exclusion constraints.
- Mock only external services (email, SMS, payment), behind an adapter with an
  in-memory fake. Never mock the database to test something the database enforces.

## 2. Pick the harness

Choose by what the machine and CI have, and record the choice on the profile's
**Run → Services** line:

| Option | Good when |
|---|---|
| Locally installed server, run per session | No container runtime. CI uses a service container of the same version |
| Container per run (Testcontainers or similar) | A container runtime is available locally and in CI |
| Embedded engine (for example PGlite) | No server at all. Check it supports every feature you test, such as extensions |
| Hosted dev branch | The production provider offers cheap branches. Mind latency and network flakiness |

**One throwaway database per test run**, not one per test and not a shared one:

- A global setup creates `<prefix>_<random>`, runs the migrations, and hands the URL to
  the tests (Vitest `globalSetup` + `provide`, a pytest session fixture, and so on).
- The teardown drops it, forcing out leftover connections (Postgres:
  `drop database … with (force)`). **If setup fails partway** (a migration error), it
  must still drop what it created.
- Frameworks that run tests in parallel workers may create a database per worker
  (Laravel's `--parallel` does) and keep them afterwards. Clean those up explicitly at
  the end of the session.
- **Leak check:** after a run, count databases with the prefix. It should be zero (or
  just the fixed ones the profile lists). Put the query on the profile's
  **Run → Services** line.

## 3. Isolation between tests

Wrapping each test in a transaction and rolling back is tempting, but it can't test
what happens on commit, concurrent writers, or deferred constraints. Prefer:

- **Factories** (under the profile's **Test locations**) that build valid rows with
  random suffixes on unique columns (slugs, emails). Parallel test files then never
  collide, and tests can commit.
- **Assertions about your own rows**, not table-wide counts that another test file can
  change. Order explicitly (`order by`) whenever the test reads more than one row.
- Data that a whole file needs goes in that file's setup, not in a seed every test
  depends on.

Run the suite in **shuffled order** once (`review-tests` step 4). Tests that share a
database by accident often pass in file order and fail shuffled.

## 4. Test constraints by their error

- Assert the **specific** failure: the engine's error code and the constraint name
  (Postgres `23505` plus the unique index name, `23503` for a foreign key, `23P01` for
  an exclusion constraint). Not "it throws": a typo in the query also throws.
- **Prove the test reads the real schema.** In a throwaway run, mutate the migration
  itself (drop the constraint from the SQL), run the constraint test, and confirm it
  fails. Restore the file and confirm it's byte-identical (the `mutate.sh` helper in
  `review-tests` does this). A test that still passes is testing application code or
  a mock, not the database.
- App-level checks (a friendly "already taken" message) are a second layer. Test the
  constraint without them, so removing the app check can't hide a missing constraint.
- **Test every CHECK constraint with NULL input**, not just bad values. A CHECK passes
  when its expression is NULL, and three-valued logic makes that easy to hit: in one
  repo a check meant to reject duplicate array elements compared each element with
  `= any(...)`, a NULL element made the whole sum NULL, and the bad row was accepted.
  Reject NULLs explicitly in the expression, and keep the NULL test.

## 5. Scoped access (tenants, organizations, owners)

When a helper adds a scope to every query (`where organization_id = ?`), test it as a
security boundary, with another tenant's rows in the database:

- select, update, and delete that **name another tenant's row** (by id, and inside the
  caller's own filter) return or change nothing
- inserts that **smuggle another tenant's id** are rewritten or rejected
- updates can't move a row to another tenant or change protected columns (`id`,
  `created_at`)
- an empty input list returns nothing instead of erroring or matching everything

**The OR trap:** some query builders join conditions with `and` without parenthesising
each one. A helper that does `and(scope, callerWhere)` then turns a caller's `a or b`
into `(scope and a) or b`, and `b` escapes the scope. In one repo, a select returned
another organization's row and a delete removed it. Wrap the caller's condition, and
keep a regression test whose filter is `<own row> or <other tenant's row>`, for select,
update, and delete.

**Scoping isn't only about queries.** A child row can point at another tenant's
parent (a room referencing another organization's building) even when every query is
scoped. Make the reference carry the tenant: a composite foreign key
`(parent_id, tenant_id) → parent(id, tenant_id)`, with `unique(id, tenant_id)` on the
parent, and **`tenant_id NOT NULL`** on the child (or `MATCH FULL`): under the default
`MATCH SIMPLE`, a NULL in either column skips the check entirely. Test it by inserting
a child with the other tenant's parent id and expecting the foreign-key error
(Postgres `23503`) with that constraint's name, and test a NULL tenant too.

Also test that unscoped access isn't exported: the package's public entry points and
the methods on a handle are exactly the intended ones.

## 6. Concurrency

For anything the database must serialise (double booking, unique claims, counters):

- Fire N writes in parallel on **separate connections**, and assert that exactly one
  succeeds and the rest fail with the expected constraint error.
- These tests must commit, which is another reason not to rely on rollback isolation.
- Assert the final state from a fresh connection too.

## 7. Migrations

- A migration test gets its **own empty database**. It applies every migration, and a
  second run must be a no-op (applied count unchanged). This is the test that catches
  ordering bugs, so keep it.
- **Assert against the schema definition, not a hand-written list.** A test that lists
  the expected tables by hand breaks on every new table and isn't a spec. Derive the
  list from the schema module (for example Drizzle's `getTableConfig` over its
  tables), so the test says "migrations create exactly what the schema defines".
- **Read generated SQL before committing it.** Generators can emit statements in an
  order the database rejects: one wrote a composite foreign key before the parent's
  matching unique constraint ("there is no unique constraint matching given keys").
  Reordering statements in an unmerged migration is the one hand edit that's fine,
  because the end state, and so the generator's snapshot, doesn't change. Confirm
  with the drift check below.
- Migrations only move forward. Never edit one that has shipped, including for
  formatting. Keep generated migration files out of the formatter.
- **Regenerate unmerged migrations instead of changing their content by hand.** A
  content edit leaves the generator's snapshot stale, and the next `generate` emits a
  spurious change: change the schema and regenerate.
- **Drift check:** run the generator again and require its "no changes" result. Don't
  rely on a tool's built-in `check` command until you know what it compares: Drizzle's
  `drizzle-kit check` only checks that migration snapshots agree with each other, not
  that the SQL matches the schema, so a hand-edited migration passes it. Treat the
  generator's output as the result, not its exit code: one exited 0 after printing an
  `ENOENT` error (`kit-ci:ci-github-actions`, if it's enabled, covers proving such a
  gate fails).
- Timestamps that the database sets (`updated_at`) use the database clock. Don't
  compare them with the test process's clock without a tolerance, or freeze one of
  them explicitly.

## 8. Seeds

Seeds that may ever run against a real deployment must not fight the owner's data:

- **Bootstrap an empty database only:** skip entirely if the root table (organizations,
  tenants) has any row. "Insert what's missing by key" brings back rows the owner
  deleted and duplicates rows they renamed.
- **Lock first, then check:** in the seed's transaction, take a lock that conflicts
  with itself on the root table (Postgres:
  `lock table <root> in share row exclusive mode`) **before** the "any rows?" check.
  Checking first, or a lock mode that doesn't conflict with itself, lets two runs both
  see an empty table and both insert.
- Leave facts nobody has confirmed (sizes, prices, names) **empty or marked as
  placeholders**, never guessed, and list them in the PR's "Left for the user".
- Tests, each on its own empty database: it seeds the expected rows; unconfirmed
  fields stay empty; a second run reports "skipped" with an identical snapshot (ids
  included); after the owner edits, deletes, and renames, a re-run changes nothing;
  N concurrent runs on separate connections give exactly one "seeded"; an unrelated
  existing tenant makes it skip.
- Mutations to prove it: remove the skip guard, remove the lock.

## 9. CI

- The CI service container uses the same major version, pinned by tag and digest
  (`kit-ci:ci-github-actions`, if it's enabled).
- Pass the test database URL through explicitly (task runners like Turborepo filter
  environment variables unless told to pass them through).
- Use the same global setup as local runs, so CI creates and drops its own database
  too.

## 10. Before calling it done

- Baseline green, plus one shuffled run of the DB tests.
- `review-tests` in quick mode before committing, and in full mode after
  `/code-review`.
- Mutation checks for each new test (`review-tests` step 2): remove the scope filter,
  drop the constraint from the migration, remove the policy that blocks the write.
- Leak check: no leftover test databases. Stop any server you started (`kit-dev:run-locally`
  step 5, if it's enabled).
- In the PR, list which guarantees are covered by which test, and the mutations that
  proved them.
