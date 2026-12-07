# Changelog: kit-dev

What changed in each version for a repo that uses this plugin, newest first, and what
that repo has to do, if anything. A version is released when it reaches `main` (the date is its tag's, in UTC); its
tag is `kit-dev--v<version>`. Versions before 1.0.0 are in the tags and the git history.

## 1.2.3 (2026-12-07)

- Added this changelog, and `project-profile` says to read a plugin's changelog before updating it. Nothing to do.

## 1.2.2 (2026-12-07)

- When a harvest report marks a Kit candidate covered, the shortened line keeps "Local skill: `.claude/skills/<name>/`." if it named one (`project-profile`, **Apply a harvest report**, and the candidates file's comment). The kit now holds that skill: delete the local one once this repo has the release.
- Eval cases only otherwise. Nothing else to do.

## 1.2.1 (2026-12-07)

- Shorter descriptions for `project-profile`, `wrap-up`, and `add-package`, with the same trigger phrases. Nothing to do.

## 1.2.0 (2026-12-07)

- `work-step` records what an item taught before the PR (the start of its step 7): a quirk goes to the profile, a rule to `CLAUDE.md`, and a lesson that would help any repo to `.claude/kit-candidates.md`. A procedure that would work in another repo becomes a local skill plus a candidate line that points to it. PR bodies gain a **Lessons recorded** section.
- `work-step` names the review range by a rule: after a fetch, whichever of the base branch's remote-tracking ref and its local branch leaves the fewest commits before `HEAD`. A local base that was behind the remote used to put other merged work into the review.
- `wrap-up` names the one case where a lesson lives in two places (a portable procedure), and updates a candidate line `work-step` already wrote.
- Nothing to do.

## 1.1.0 (2026-12-07)

- A Kit candidate's `deferred` status now means "the kit is waiting on a condition the harvest named", not "waiting for another repo".
- A candidate for a skill the kit doesn't have targets `new: <plugin>:<name>` and names its local skill by path.
- The format comment at the top of `.claude/kit-candidates.md` changed to say so. A harvest's patch brings yours up to date; nothing to do by hand.

## 1.0.0 (2026-12-06)

- **Breaking: Kit candidates left the project profile.** They live in `.claude/kit-candidates.md` now, and the profile template no longer has a **Kit candidates** heading, so the skills that read the profile at every start no longer read the whole list.
- **What to do:** move the section out of your profile once. Either apply the patch the kit's maintainer sends (`git apply`; it creates the file and removes the section), or follow `project-profile`'s **The Kit candidates file**. Update this plugin to 1.0.0 or later first: an older `wrap-up` puts the section back.
- `wrap-up` writes candidates to the new file and offers the move itself the first time it has one to write.
