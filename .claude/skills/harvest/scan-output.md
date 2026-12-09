# What the scan lists (harvest skill, section 1)

What `scripts/harvest-scan.sh` prints for each source, and what each part means.
Read it before section 2: the reading works from these lists.

For every source, the scan lists each changed agent file (local skills, profile,
Kit candidates file, `CLAUDE.md`) across all local and remote branches. For each file it shows the newest
commit and the version the last harvest saw (**diff from**). It flags changes not yet
on the default branch, and it lists uncommitted edits and stashes, which it doesn't
scan.

When a repo's candidates changed, the scan also lists its **Kit candidates to read**
(`scripts/kit-candidates.sh`), from every branch with new commits to them (not one the default branch already contains), each compared
with every version the last harvest saw. Candidates live in `.claude/kit-candidates.md`.
They used to be a section of the profile, and the scan still reads one that's there:
the two count as one list, and the source is flagged ("still in the profile") until
its default branch has moved them (the cleanup's patch does it: the skill's section 6). The list shows `NEW` lines, `CHANGED` open lines (and
deferred lines with new evidence), `DUP-ID` (an ID used twice, in one version, reused
for a different line, or new on two branches), and `MALFORMED` lines, marked `[only on: <branch>]` when they aren't on the
default branch. A harvest's report being applied (a covered line shortened, a status
set, an older line given its ID, a duplicate renumbered, a line moved from the profile to the file) isn't
listed. The list is a starting point,
not the whole input: lessons also arrive in profile sections and local skills,
which only the file diff shows.

When an earlier scan is still unmarked (no `--mark-harvested` since it, whether this
scan is a `--since` one or not), each source's block ends with **NEW SINCE THE FIRST
SCAN NOT YET MARKED**: the commits to agent files and the candidate lines new,
changed, duplicated, or malformed since that first scan; or a line saying there are
none, or that the record names no commit the repo has (so it can't tell). Every
later scan lists them again until the mark. `--mark-harvested` marks the newest scan,
so they count as reviewed once it runs (section 6 of the skill).

Last, it prints the **deferred ideas** from `.harvest-ideas` that are due for review
(their `review-by:` date has come) or whose evidence now meets their bar: the repos
listed in the idea, plus every source with an open, deferred, or older-format
candidate line matching the idea's pattern (marked `(new)`; reported as "also shows
in" for an idea with no bar). The pattern is a hint: read the matching lines first.

"Already harvested" means reachable from the branch tips the last harvest reviewed,
not older than a date. So a commit made before the last harvest but pushed after it
still shows up.
