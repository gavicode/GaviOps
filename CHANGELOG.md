# Changelog

## Unreleased

- `Invoke-OutOfTreeTask.ps1`: each run uses its own new folder, created already closed to ordinary
  users. Before, a user of the machine could create the shared folder first and swap the
  script that runs as SYSTEM. `-TaskName` accepts only letters, numbers, spaces, dot, dash and
  underscore.
- `healthcheck-host.sh --json`: a backslash or control character in a name no longer breaks the JSON.
- Automatic tests of the Linux scripts and of `Invoke-OutOfTreeTask.ps1` on every change.
- PSScriptAnalyzer warnings now stop a change, not only errors.
- The automatic checks have read-only permissions and use a fixed version of the GitHub action.
- Security policy with a private contact and an answer time.

## 1.0.0 (2026-12-12)

First version: Linux health check and PostgreSQL backup, Windows maintenance scripts, and Docker,
nginx and systemd templates.
