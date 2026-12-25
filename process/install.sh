#!/usr/bin/env bash
# Link the principles and skills into Claude Code, Codex and Antigravity CLI.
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

link "$here/PRINCIPLES.md" "$claude_home/CLAUDE.md"
link "$here/PRINCIPLES.md" "$codex_home/AGENTS.md"
link "$here/PRINCIPLES.md" "$HOME/.gemini/GEMINI.md"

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
