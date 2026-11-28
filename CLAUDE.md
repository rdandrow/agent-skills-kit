# agent-skills-kit

A Claude Code plugin marketplace of reusable skills. Each skill holds a **workflow**.
Each consuming repo supplies its **facts** (commands, ports, base branch, plan source,
tooling quirks) in its own `.claude/project-profile.md`.

## Layout

- `.claude-plugin/marketplace.json`: the catalog. Every plugin under `plugins/` is
  listed here.
- `plugins/<plugin>/.claude-plugin/plugin.json`: name, version, description.
- `plugins/<plugin>/skills/<skill>/SKILL.md`, plus any supporting files next to it.
- `plugins/kit-dev/skills/project-profile/template.md`: the profile skeleton.
  **Its headings are the contract** that every skill reads by name.
- `scripts/check.sh`: run it before every commit.

## Rules for kit skills

1. **No project facts.** No repo names, absolute paths, ports, specific npm scripts, or
   one project's quirks. If a skill needs a fact, read it from a profile heading. If the
   heading doesn't exist, add it to `template.md` first. `scripts/check.sh` enforces
   part of this. Add new consuming repos' names to the gitignored `.forbidden-terms` file (one term per line), which `scripts/check.sh` reads.
2. **Read the profile first.** Every skill except `project-profile` opens by naming the
   profile sections it needs, and falls back to the `project-profile` skill or asking
   the user. Never guess.
3. **Cross-references use the namespaced name** for skills in other plugins
   (`kit-testing:review-tests`) and say "if it's enabled". Within a plugin, the bare
   name is fine.
4. **Keep the guardrails** that came from real incidents: no hard waits, never weaken a
   gate, never `git checkout -- <file>` to undo a mutation, only stop what you started,
   push only with approval, never use `max`/`ultra` review unless asked.
5. **Descriptions decide when a skill triggers.** Write them as "what it does + Use
   when …", with concrete trigger phrases. Keep them under 1024 characters.
6. Keep each SKILL.md under ~250 lines. Move long reference material into supporting
   files next to it.

## Releasing

- Bump `version` in the plugin's `plugin.json` for any change to that plugin (semver:
  a renamed profile heading or a removed skill is a major change).
- `scripts/check.sh`, then commit, then `claude plugin tag plugins/<plugin>` to create
  the `<plugin>--v<version>` tag.
- Consumers pick up changes with `/plugin marketplace update agent-skills-kit`.

## Harvesting from consuming repos

Run the repo-local `harvest` skill (`.claude/skills/harvest/`) to bring lessons from
consuming repos back into the kit. It relies on two gitignored local files:

- `.harvest-sources`: which repos to scan, and when each was last harvested
- `.forbidden-terms`: names that must never be published

`scripts/harvest-scan.sh` does the read-only scan. **Never name a consuming repo** in
commits, PRs, or files here.

## Developing against a real repo

From the consuming repo: `/plugin marketplace add ~/code/agent-skills-kit` uses the
local checkout instead of GitHub. Run `/reload-plugins` after editing a skill.
