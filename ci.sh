#!/usr/bin/env bash
# What a new user does, start to finish, on a machine that will be thrown away: run init.sh,
# check the versions and the tool servers, run it again, then verify and prove.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
[ "${CI:-}" = true ] || { echo "ci.sh installs packages and global tools. Run it on a throwaway machine, with CI=true." >&2; exit 2; }
HOME="$(mktemp -d)"
export HOME
# Each of these would send an installer or a client outside the HOME above.
unset CLAUDE_CONFIG_DIR CODEX_HOME XDG_CONFIG_HOME XDG_DATA_HOME ZDOTDIR BACKUP_ROOT OP_SERVICE_ACCOUNT_TOKEN
fail() { echo "FAIL: $*" >&2; exit 1; }
clean_clone() {
  local dirty
  dirty="$(git -C "$here" status --porcelain)" || fail "cannot tell whether the clone is clean"
  [ -z "$dirty" ] || fail "the clone is not clean $1:"$'\n'"$dirty"
}
# What a new zsh login shell answers. PATH is still the one from before the installers, so
# whatever they added has to come from the installed shell config.
answer() { zsh -l -c "$1" </dev/null; }
# How many steps of a run changed something, from Ansible's last line.
changed() { sed -n 's/^localhost .*changed=\([0-9]*\).*/\1/p' <<<"$1" | tail -1; }

# The same check ends up after the installers, so say so before spending the time.
if command -v git >/dev/null 2>&1; then clean_clone "before the installers (commit first)"; fi
# What is already here is not installed again, so this run says nothing about that.
for tool in claude codex agy op mise; do
  if command -v "$tool" >/dev/null 2>&1; then
    echo "NOTE: $tool was already at $(command -v "$tool"): this run does not show that it gets installed"
  fi
done
CORNERSTONE_PROFILE=owner bash "$here/init.sh" </dev/null
[ "$(cat "$HOME/.config/cornerstone/profile")" = owner ] || fail "init.sh did not save the profile"
clean_clone "after init.sh"

# The whole history, with the rules in .gitleaks.toml: this repository is public.
gitleaks detect --no-banner --redact --source "$here" || fail "the history holds what looks like a secret, or could not be read"

set -a
# shellcheck source=SCRIPTDIR/setup/versions.conf
. "$here/setup/versions.conf"
set +a
version() { # version <command> <what its answer must hold>
  local got
  got="$(answer "$1" 2>&1 | head -1)" || fail "'$1' does not run in a new shell: $got"
  case "$got" in *"$2"*) echo "PASS: $1 -> $got" ;; *) fail "'$1' answers '$got', not $2" ;; esac
}
version 'node --version' "v$NODE_VERSION"
version 'python --version' "$PYTHON_VERSION"
version 'uv --version' "$UV_VERSION"
version 'mise version' "${MISE_VERSION#v}"
for tool in git gh op jq rg direnv podman claude codex agy; do
  answer "$tool --version" >/dev/null 2>&1 || fail "$tool does not answer in a new shell"
done
if [ "$(uname -s -m)" = "Linux x86_64" ]; then answer 'google-chrome --version' || fail "Chrome does not answer"; fi
echo "PASS: every listed tool answers in a new shell"
if [ "$(uname -s)" = Linux ]; then
  for part in /etc/debsig/policies/AC2D62742012EA22/1password.pol /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg; do
    [ -s "$part" ] || fail "1Password's signature policy is not in place: $part"
  done
fi

# The desktop apps: there where there is a desktop, and not where there is none. This depends on
# the vendors' servers, so a failure can be theirs.
apps=(claude-desktop antigravity-app chatgpt)
has_package() { dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null | grep -q '^ii'; }
if [ "$(uname -s)" = Darwin ]; then
  for app in Claude ChatGPT Antigravity; do [ -d "/Applications/$app.app" ] || fail "$app is not in /Applications"; done
  echo "PASS: the desktop apps are installed"
elif [ -n "$(ls /usr/share/xsessions/*.desktop /usr/share/wayland-sessions/*.desktop 2>/dev/null)" ]; then
  for app in "${apps[@]}"; do has_package "$app" || fail "$app is not installed on a machine with a desktop"; done
  sudo apt-get update -qq || fail "apt cannot read its sources after the desktop apps"
  echo "PASS: a machine with a desktop gets the desktop apps, and apt still reads its sources"
else
  for app in "${apps[@]}"; do ! has_package "$app" || fail "$app was installed on a machine with no desktop"; done
  echo "PASS: a machine without a desktop gets no desktop app"
fi

answer "python3 '$here/setup/tool_servers.py' --probe" || fail "a tool server is missing or does not answer"

# A project's own version file wins, with nothing here knowing the project.
project="$(mktemp -d)"
echo 22 >"$project/.nvmrc"
got="$(answer "cd '$project' && mise install >/dev/null 2>&1; node --version")"
case "$got" in v22.*) echo "PASS: a project's .nvmrc gives it Node $got" ;; *) fail "in a project that asks for Node 22, node answers $got" ;; esac

second="$(bash "$here/init.sh" </dev/null 2>&1)" || { echo "$second"; fail "a second run failed"; }
[ "$(changed "$second")" = 0 ] || { echo "$second"; fail "a second run changed something"; }
echo "PASS: a second run changes nothing"

# --check names a difference and leaves it.
list="$HOME/.config/mise/conf.d/cornerstone.toml"
rm "$list"
# Also without the signature policy and its folders, as on a machine set up before they came.
if [ "$(uname -s)" = Linux ]; then
  sudo rm -rf /etc/debsig/policies/AC2D62742012EA22 /usr/share/debsig/keyrings/AC2D62742012EA22
fi
looked="$(bash "$here/init.sh" --check </dev/null 2>&1)" || { echo "$looked"; fail "--check failed"; }
[ "$(changed "$looked")" -gt 0 ] || { echo "$looked"; fail "--check did not see a removed version list"; }
grep -q 'NOT LOOKED AT' <<<"$looked" || fail "--check did not say what it leaves out"
[ ! -e "$list" ] || fail "--check changed the machine"
bash "$here/init.sh" </dev/null >/dev/null 2>&1 || fail "a run after --check failed"
[ -e "$list" ] || fail "a run did not put the version list back"
if [ "$(uname -s)" = Linux ]; then
  [ -s /etc/debsig/policies/AC2D62742012EA22/1password.pol ] || fail "a run did not put the signature policy back"
fi
echo "PASS: --check reports a difference without changing it, and a run repairs it"

# A vendor installer appends to ~/.zshrc. Run one again now that the config is in place, with
# --packages-only: that flag must run the installers too.
rm -f "$HOME/.local/bin/agy"
third="$(bash "$here/init.sh" --packages-only </dev/null 2>&1)" || { echo "$third"; fail "installing agy again failed"; }
clean_clone "after installing agy again"
[ -x "$HOME/.local/bin/agy" ] || fail "--packages-only did not install agy again"
grep -qF "$here/setup/zsh/zshrc" "$HOME/.zshrc" || fail "$HOME/.zshrc no longer reads the shared one"
answer "agy --version" >/dev/null || fail "agy does not answer after installing it again"
echo "PASS: an installer that runs after setup leaves the clone clean"

export PATH="$HOME/.local/bin:$PATH"
report="$(bash "$here/verify.sh")" || { echo "$report"; exit 1; }
echo "$report"
# Here the clients, zsh and op must be present, so a skipped check is a failure.
if grep -qE 'SKIPPED: (claude|codex|agy|zsh|op)' <<<"$report"; then echo "FAIL: a check that must run was skipped" >&2; exit 1; fi
"$HOME/.local/bin/uv" run "$here/prove.py"
