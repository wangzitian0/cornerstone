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

# The whole history, with the rules in .gitleaks.toml: this repository is public.
gitleaks detect --no-banner --redact --source "$here" || fail "the history holds what looks like a secret, or could not be read"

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
# Here the clients, zsh and op must be present, so a skipped check is a failure.
if grep -qE 'SKIPPED: (claude|codex|agy|zsh|op)' <<<"$report"; then echo "FAIL: a check that must run was skipped" >&2; exit 1; fi
uv run "$here/prove.py"
