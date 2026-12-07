# Changelog: kit-testing

What changed in each version for a repo that uses this plugin, newest first, and what
that repo has to do, if anything. A version is released when it reaches `main` (the date is its tag's, in UTC); its
tag is `kit-testing--v<version>`. Versions before 0.4.0 are in the tags and the git history.

## 0.4.3 (2026-12-07)

- Added this changelog. Nothing to do.

## 0.4.2 (2026-12-07)

- Shorter descriptions for `review-tests` and `db-integration-tests`, with the same trigger phrases. Nothing to do.

## 0.4.1 (2026-12-07)

- `review-tests` names the diff's base by a rule (after a fetch, whichever of the base branch's remote-tracking ref and its local branch leaves the fewest commits before `HEAD`), and lists the base's tests from the commit the branch forked from, not the base's tip. Tests merged since the fork used to look removed.
- Nothing to do.

## 0.4.0 (2026-12-05)

- `mutate.sh` takes an optional fifth field in a spec line, a match number, for an old text that occurs more than once, and writes a `summary.tsv` beside its logs. Existing four-field specs work unchanged.
