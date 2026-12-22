# Security

The kit ships skills an agent follows and scripts that run in a repo with its user's
`git` and `gh` logins, so a fault here can act with those logins.

## Reporting a vulnerability

Report it privately: on this repo's **Security** tab, choose **Report a
vulnerability** (GitHub's private vulnerability reporting). Please don't open a public
issue or pull request for it.

In scope: a script or code template the plugins ship (under `plugins/*/skills/`), or a
skill's or agent's instructions, that can run a command, publish content, or delete data its user didn't ask for; a way
past this repo's release tagging; and anything that exposes a consuming repo's
content.

## Supported versions

The newest version of each plugin. Fixes are released as a new version: update with
the commands in the README's **Updating** section.
