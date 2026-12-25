#!/usr/bin/env bash
# Give Claude Code, Codex and Antigravity CLI the principles and skills.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
claude_home="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
codex_home="${CODEX_HOME:-$HOME/.codex}"

# shellcheck source=SCRIPTDIR/../lib.sh
. "$here/../lib.sh"

# Some setups point these elsewhere per directory, so say where the files really go.
[ "$claude_home" = "$HOME/.claude" ] ||
  echo "CLAUDE_CONFIG_DIR is set: Claude Code files go to $claude_home, not ~/.claude"
[ "$codex_home" = "$HOME/.codex" ] ||
  echo "CODEX_HOME is set: the Codex principles go to $codex_home, not ~/.codex"

# A client may write into its own rules file, so none of them is a link into this repository.
principles="$here/PRINCIPLES.md"
repo="$(cd "$here/.." && pwd -P)"
warn_changes "$repo" process/PRINCIPLES.md
case "$principles" in
  *[[:space:]]*) copy_file "$principles" "$claude_home/CLAUDE.md" ;; # an import path ends at a space
  *) include_file "$principles" "$claude_home/CLAUDE.md" "<!-- Shared principles. Lines added here stay on this machine. -->" "@$principles" ;;
esac
# Codex cannot import a file and Antigravity's import is unchecked: each gets a copy, which
# running this script again brings up to date.
copy_file "$principles" "$codex_home/AGENTS.md"
copy_file "$principles" "$HOME/.gemini/GEMINI.md"

for skill in "$here"/skills/*/; do
  name="$(basename "$skill")"
  link "${skill%/}" "$claude_home/skills/$name"
  link "${skill%/}" "$HOME/.agents/skills/$name" # Codex
  link "${skill%/}" "$HOME/.gemini/skills/$name" # Antigravity CLI
done

if [ -d "$here/bin" ]; then
  for tool in "$here"/bin/*; do
    [ -f "$tool" ] || continue
    name="$(basename "$tool")"
    case "$name" in _*|*.py|*.md) continue ;; esac
    link "$tool" "$HOME/.local/bin/$name"
  done
fi

# This repository is public: its own clone checks what it pushes.
guard_clone "$repo"
