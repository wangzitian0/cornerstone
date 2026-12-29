#!/usr/bin/env bash
# The one start script of every place: a new macOS or Linux (apt) machine, a digital employee's,
# a hosted agent session. This file alone is enough, fetched or chosen as a hosted environment's
# setup script: it gets the rest. It gets a pinned Ansible running and lets setup/playbook.yml
# do the rest.
#   bash init.sh                  what the profile of this place asks for, see below
#   bash init.sh --check          change nothing: list where this machine differs
#   bash init.sh --skip-packages  config files, rules and skills only; installs nothing
#   bash init.sh --packages-only  packages, tools and clients, for a setup that keeps its own dotfiles
# The profile is CORNERSTONE_PROFILE, or else the one an earlier run saved:
#   none, cloud       rules and skills only; downloads nothing more and touches no config of yours
#   owner, employee   everything: packages, clients, config files, rules, skills and tool servers
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
usage() { echo "usage: init.sh [--check|--skip-packages|--packages-only]" >&2; exit 2; }
[ "$#" -le 1 ] || usage
mode="${1:-}"
case "$mode" in "" | --check | --skip-packages | --packages-only) ;; *) usage ;; esac

config="${XDG_CONFIG_HOME:-$HOME/.config}/cornerstone"
profile="${CORNERSTONE_PROFILE:-}"
if [ -z "$profile" ] && [ -f "$config/profile" ]; then profile="$(head -n 1 "$config/profile")"; fi

# Only this file is here: fetch the rest and run it from there.
if [ ! -f "$here/process/install.sh" ]; then
  repo="$HOME/cornerstone"
  fetch_and_run() {
    [ -d "$repo" ] || git clone -q --depth 1 https://github.com/wangzitian0/cornerstone "$repo" || return
    [ -f "$repo/process/install.sh" ] || { echo "init.sh: $repo is not a checkout of cornerstone" >&2; return 1; }
    bash "$repo/init.sh" "$@"
  }
  code=0
  fetch_and_run "$@" || code=$?
  # A hosted session that does not start is worse than one without the rules, so where no
  # profile asked for more, a failure only leaves the agent a note.
  if [ "$code" != 0 ] && [ "${profile:-cloud}" = cloud ]; then
    mkdir -p "$HOME/.claude"
    echo 'cornerstone did not install here: tell the owner.' >>"$HOME/.claude/CLAUDE.md"
    code=0
  fi
  exit "$code"
fi

if [ "$mode" = --skip-packages ]; then
  bash "$here/setup/link.sh"
  exec bash "$here/process/install.sh"
fi

if [ "$mode" = "" ]; then
  # A place that says nothing about itself is taken for a hosted one and gets the least.
  case "${profile:-cloud}" in
    cloud)
      echo "profile cloud: rules and skills only. For a whole machine: CORNERSTONE_PROFILE=owner bash init.sh"
      exec bash "$here/process/install.sh"
      ;;
    owner | employee)
      mkdir -p "$config" && chmod 700 "$config"
      printf '%s\n' "$profile" >"$config/profile"
      ;;
    *) echo "init.sh: unknown profile '$profile': cloud, owner or employee" >&2; exit 2 ;;
  esac
fi

set -a
# shellcheck source=SCRIPTDIR/setup/versions.conf
. "$here/setup/versions.conf"
set +a
export PATH="$HOME/.local/bin:$PATH"
uv="$HOME/.local/bin/uv"
have_uv() { [ -x "$uv" ] && [ "$("$uv" --version | awk '{print $2}')" = "$UV_VERSION" ]; }

# What Ansible itself needs: git, curl, python3 and uv. --check installs none of them.
root=(env)
[ "$(id -u)" -eq 0 ] || root=(sudo)
if [ "$mode" = --check ]; then
  have_uv || { echo "cannot tell: uv $UV_VERSION is not installed, so nothing else was looked at. Run init.sh." >&2; exit 2; }
elif [ "$(uname -s)" = Darwin ]; then
  if ! command -v brew >/dev/null 2>&1 && [ ! -x /opt/homebrew/bin/brew ] && [ ! -x /usr/local/bin/brew ]; then
    installer="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    # With a terminal it can ask for the sudo password; without one it must not wait for anything.
    if [ -t 0 ]; then
      env -u OP_SERVICE_ACCOUNT_TOKEN /bin/bash -c "$installer"
    else
      env -u OP_SERVICE_ACCOUNT_TOKEN NONINTERACTIVE=1 /bin/bash -c "$installer"
    fi
  fi
elif ! command -v git >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1 || [ ! -x /usr/bin/python3 ]; then
  "${root[@]}" env DEBIAN_FRONTEND=noninteractive apt-get update -qq
  "${root[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git curl ca-certificates python3
fi
for brew in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  if [ "$(uname -s)" = Darwin ] && [ -x "$brew" ]; then eval "$("$brew" shellenv)"; break; fi
done
if ! have_uv; then
  echo "installing uv $UV_VERSION"
  curl -LsSf "https://astral.sh/uv/$UV_VERSION/install.sh" | env -u OP_SERVICE_ACCOUNT_TOKEN UV_NO_MODIFY_PATH=1 sh
fi

# The one value a person may paste. Kept in a file only they can read; zsh and with-env read it there.
if [ "$mode" = "" ] && [ -t 0 ] && [ -z "${OP_SERVICE_ACCOUNT_TOKEN:-}" ] && [ ! -s "$config/op-token" ]; then
  read -r -s -p "1Password service account token (Enter to skip): " token
  echo
  if [ -n "$token" ]; then
    mkdir -p "$config" && chmod 700 "$config"
    (umask 077 && printf '%s\n' "$token" >"$config/op-token")
  fi
  unset token
fi

args=()
[ "$mode" != --check ] || args+=(--check --diff)
# On Linux the system's Python runs Ansible's modules: it has the apt bindings, and the Python
# that runs Ansible itself is a throwaway one.
[ "$(uname -s)" != Linux ] || args+=(-e ansible_python_interpreter=/usr/bin/python3)
[ "$mode" != --packages-only ] || args+=(-e '{"links": false}')
# Only a person can type a sudo password; with none needed, nothing is asked. -k: a password
# typed a moment ago does not count, because Ansible's own sudo cannot use it.
if [ "$(uname -s)" = Linux ] && [ "$(id -u)" -ne 0 ] && ! sudo -k -n true 2>/dev/null; then args+=(--ask-become-pass); fi
locale=C.UTF-8
[ "$(uname -s)" != Darwin ] || locale=en_US.UTF-8
from=(--python "$PYTHON_VERSION" --from "ansible-core==$ANSIBLE_CORE_VERSION" --with "ansible==$ANSIBLE_VERSION")
if [ "$mode" = --check ]; then
  # Not even Ansible is downloaded to look.
  from=(--offline "${from[@]}")
  LC_ALL="$locale" "$uv" tool run "${from[@]}" ansible-playbook --version >/dev/null 2>&1 ||
    { echo "cannot tell: Ansible $ANSIBLE_CORE_VERSION is not downloaded, so nothing else was looked at. Run init.sh." >&2; exit 2; }
fi
status=0
LC_ALL="$locale" "$uv" tool run "${from[@]}" \
  ansible-playbook -i localhost, "$here/setup/playbook.yml" "${args[@]+"${args[@]}"}" || status=$?

[ "$mode" = --check ] && exit "$status"
if [ "$status" != 0 ]; then
  echo "THE RUN FAILED, see above. Put it right and run init.sh again." >&2
  exit "$status"
fi
bash "$here/setup/remaining.sh"
