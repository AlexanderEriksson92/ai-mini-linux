# AGENTS.md

Guidelines for agents working in this repository.

## Coding rules

- **Portable, dependency-light Bash:** use standard `bash` and coreutils available on typical Linux systems; avoid new external tools or distro-specific assumptions without asking first.
- **Bash safety & shellcheck:** quote all variable expansions, use `set -euo pipefail` where safe, avoid `eval` and unquoted globbing, and verify changes with `shellcheck script.sh`.
- **ShellCheck gate (required before PR):** `./test_shellcheck.sh` must pass before a pull request is created. It runs `shellcheck` on `script.sh` and exits non-zero on any warning or error.

## Security checks

- **Never expose secrets:** do not print, log, or hardcode tokens, passwords, or keys, and never write credentials into `outdata.txt`, git history, or shell output.
- **No destructive or privileged actions:** no `sudo`/root escalation, no system-modifying commands, no writes outside the project directory, and no destructive file operations.
- **Read-only reconnaissance only:** keep host inspection passive; treat user, SUID, capability, process, and network findings as sensitive output and never transmit them elsewhere.
- **Explicit confirmation before saving reports:** display report output in the terminal first; only save it to `outdata.txt` after the user explicitly confirms, and do not save by default.
- **Review before push/commit:** inspect `git status` and `git diff`, run `shellcheck script.sh`, and obtain explicit user approval before committing or pushing.
