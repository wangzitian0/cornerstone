#!/usr/bin/env bash
# What a new user does, start to finish, on a machine that will be thrown away:
# install both parts, install two of the clients, then verify and prove.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
[ "${CI:-}" = true ] || { echo "ci.sh installs packages and global tools. Run it on a throwaway machine, with CI=true." >&2; exit 2; }
HOME="$(mktemp -d)"
export HOME
# Each of these would send an installer or a client outside the HOME above.
unset CLAUDE_CONFIG_DIR CODEX_HOME XDG_CONFIG_HOME XDG_DATA_HOME ZDOTDIR BACKUP_ROOT
bash "$here/setup/install.sh"
bash "$here/process/install.sh"
export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"
npm install --silent --no-audit --no-fund -g --prefix "$HOME/.npm-global" @anthropic-ai/claude-code @openai/codex
report="$(bash "$here/verify.sh")" || { echo "$report"; exit 1; }
echo "$report"
# Here both clients and zsh must be present, so a skipped check is a failure.
if grep -qE 'SKIPPED: (claude|codex|zsh)' <<<"$report"; then echo "FAIL: a check that must run was skipped" >&2; exit 1; fi
uv run "$here/prove.py"
