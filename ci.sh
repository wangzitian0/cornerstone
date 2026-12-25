#!/usr/bin/env bash
# What a new user does, start to finish, on a machine that will be thrown away:
# install both parts, ask every listed tool for its version, then verify and prove.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
[ "${CI:-}" = true ] || { echo "ci.sh installs packages and global tools. Run it on a throwaway machine, with CI=true." >&2; exit 2; }
HOME="$(mktemp -d)"
export HOME
# Each of these would send an installer or a client outside the HOME above.
unset CLAUDE_CONFIG_DIR CODEX_HOME XDG_CONFIG_HOME XDG_DATA_HOME ZDOTDIR BACKUP_ROOT
fail() { echo "FAIL: $*" >&2; exit 1; }
install_both() { bash "$here/setup/install.sh" && bash "$here/process/install.sh"; }
clean_clone() {
  local dirty
  dirty="$(git -C "$here" status --porcelain)" || fail "cannot tell whether the clone is clean"
  [ -z "$dirty" ] || fail "the clone is not clean $1:"$'\n'"$dirty"
}
# What a new zsh login shell answers. PATH is still the one from before the installers, so
# whatever they added has to come from the installed shell config.
answer() { zsh -l -c "$1" </dev/null; }

# The same check ends up after the installers, so say so before spending the time.
if command -v git >/dev/null 2>&1; then clean_clone "before the installers (commit first)"; fi
# What is already here is not installed again, so this run says nothing about that.
for tool in claude codex agy op asdf; do
  if command -v "$tool" >/dev/null 2>&1; then
    echo "NOTE: $tool was already at $(command -v "$tool"): this run does not show that it gets installed"
  fi
done
install_both
clean_clone "after the installers"

# Everything the history holds, through the pre-push check itself: this repository is public.
zeros=0000000000000000000000000000000000000000
{
  echo "HEAD $(git -C "$here" rev-parse HEAD) HEAD $zeros"
  git -C "$here" for-each-ref --format="ref %(objectname) ref $zeros"
} | (cd "$here" && .githooks/pre-push ci ci) || fail "the history holds what looks like a secret, or could not be read"

# Everything that setup/Brewfile and setup/apt.txt declare, and the three clients.
fd=fd
[ "$(uname -s)" = Darwin ] || fd=fdfind
broken=""
for tool in git zsh curl jq tree gh direnv rg "$fd" fzf shellcheck gitleaks podman python3 node uv asdf op claude codex agy; do
  ask="$tool --version"
  [ "$tool" != gitleaks ] || ask="gitleaks version"
  if out="$(answer "$ask" 2>/dev/null)"; then
    printf '  %-10s %s\n' "$tool" "${out%%$'\n'*}"
  else
    echo "  $tool does not answer:"
    answer "$ask" 2>&1 | head -5 || true
    broken="$broken $tool"
  fi
done
[ -z "$broken" ] || fail "not working in a new zsh login shell:$broken"
if [ "$(uname -s)" = Linux ]; then
  case "$(answer 'gh --version' 2>/dev/null)" in
    "gh version 2.45."* | "gh version 2.46."*) fail "gh is a version that its makers call broken" ;;
  esac
fi
echo "PASS: every listed tool answers in a new zsh login shell"

second="$(install_both 2>&1)" || { echo "$second"; fail "the second run failed"; }
if grep -E '^(linked |wrote |copied |kept your old file:|installing )' <<<"$second"; then fail "the second run changed something"; fi
clean_clone "after the second run"
echo "PASS: a second run installs and links nothing"

# A vendor installer appends to ~/.zshrc. Run one again now that the config is in place, with
# --packages-only: that flag must run the installers too.
rm -f "$HOME/.local/bin/agy"
third="$(bash "$here/setup/install.sh" --packages-only 2>&1)" || { echo "$third"; fail "installing agy again failed"; }
grep -q '^installing Antigravity CLI' <<<"$third" || fail "--packages-only did not run the agy installer"
clean_clone "after installing agy again"
grep -qF "$here/setup/zsh/zshrc" "$HOME/.zshrc" || fail "$HOME/.zshrc no longer reads the shared one"
answer "agy --version" >/dev/null || fail "agy does not answer after installing it again"
echo "PASS: an installer that runs after setup leaves the clone clean"

export PATH="$HOME/.local/bin:$PATH"
report="$(bash "$here/verify.sh")" || { echo "$report"; exit 1; }
echo "$report"
# Here the clients, zsh, op and gitleaks must be present, so a skipped check is a failure.
if grep -qE 'SKIPPED: (claude|codex|zsh|op|gitleaks)' <<<"$report"; then echo "FAIL: a check that must run was skipped" >&2; exit 1; fi
uv run "$here/prove.py"
