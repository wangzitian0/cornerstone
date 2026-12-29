#!/usr/bin/env bash
# Give Claude Code, Codex and Antigravity CLI the principles, the shared rules and the skills.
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
rules="$here/RULES.md"
# Rules of this machine only: yours, never part of this repository.
local_rules="$HOME/.config/cornerstone/rules.local.md"
warn_changes "$(cd "$here/.." && pwd -P)" process/PRINCIPLES.md process/RULES.md
both="$(mktemp)"
trap 'rm -f "$both"' EXIT
{ cat "$principles"; echo; cat "$rules"; if [ -f "$local_rules" ]; then echo; cat "$local_rules"; fi; } >"$both"
claude_md="$claude_home/CLAUDE.md"
sources=("$principles" "$rules")
if [ -f "$local_rules" ]; then sources+=("$local_rules"); fi
spaced=""
for source in "${sources[@]}"; do
  case "$source" in *[[:space:]]*) spaced=1 ;; esac
done
case "$spaced" in
  1) copy_file "$both" "$claude_md" ;; # an import path ends at a space
  *)
    if [ ! -L "$claude_md" ] && [ -f "$claude_md" ] && grep -qxF -- "@$principles" "$claude_md"; then
      # Yours already: add what it does not read yet, keep the rest.
      for source in "${sources[@]}"; do
        grep -qxF -- "@$source" "$claude_md" && continue
        printf '\n@%s\n' "$source" >>"$claude_md"
        echo "added $source to $claude_md"
      done
    else
      # include_file looks at the last line only, and that may be your rules file, which stays
      # where it is when this clone moves. So a file without this clone's principles is written again.
      if [ ! -L "$claude_md" ] && [ -f "$claude_md" ] && ! [ "$claude_md" -ef "$principles" ]; then set_aside "$claude_md"; fi
      include_file "$principles" "$claude_md" "<!-- Shared principles and rules. Lines added here stay on this machine. -->" "${sources[@]/#/@}"
    fi
    ;;
esac
# Codex cannot import a file and Antigravity's import is unchecked: each gets a copy, which
# running this script again brings up to date.
copy_file "$both" "$codex_home/AGENTS.md"
copy_file "$both" "$HOME/.gemini/GEMINI.md"

# Two Codex defaults are turned off:
#   omit_skill_descriptions  leaves skill descriptions out of what it sends, and a model picks a
#                            skill by its description;
#   shell_snapshot           writes every exported variable, tokens too, into a file under
#                            shell_snapshots while a session runs.
codex="$(command -v codex || echo "$HOME/.local/bin/codex")" # a new machine's shell may not find it yet
# Codex is asked what is on: a line in config.toml may sit under a profile and turn nothing off.
features="$([ ! -x "$codex" ] || CODEX_HOME="$codex_home" "$codex" features list 2>/dev/null)" || features=""
for feature in omit_skill_descriptions shell_snapshot; do
  if grep -qE "^$feature .* false$" <<<"$features"; then
    : # already off
  elif [ -x "$codex" ] && CODEX_HOME="$codex_home" "$codex" features disable "$feature" >/dev/null 2>&1; then
    echo "turned off $feature in $codex_home/config.toml"
  else
    echo "NOTE: Codex feature $feature was not turned off: run this again once codex is installed"
  fi
done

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
