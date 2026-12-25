#!/usr/bin/env bash
# Base tools, agent command line clients, shell and git for macOS and Linux (apt).
#   --skip-packages  links only the config files
#   --packages-only  everything but linking the config files, for a setup that keeps its own
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
packages=1
links=1
if [ "$#" -gt 1 ]; then
  echo "usage: install.sh [--skip-packages|--packages-only]" >&2
  exit 2
fi
case "${1:-}" in
  "") ;;
  --skip-packages) packages=0 ;;
  --packages-only) links=0 ;;
  *) echo "usage: install.sh [--skip-packages|--packages-only]" >&2; exit 2 ;;
esac

# shellcheck source=SCRIPTDIR/../lib.sh
. "$here/../lib.sh"

# On PATH, or where the vendors' installers put their programs.
have() { command -v "$1" >/dev/null 2>&1 || [ -x "$HOME/.local/bin/$1" ]; }

# Reads all of apt-cache's output: grep -q would close the pipe early.
apt_has() { LC_ALL=C apt-cache policy "$1" | grep 'Candidate: [0-9]' >/dev/null; }

install_linux() {
  local apt root tmp arch latest version archive gh_path
  root=(env)
  [ "$(id -u)" -eq 0 ] || root=(sudo)
  apt=("${root[@]}" env DEBIAN_FRONTEND=noninteractive apt-get)
  tmp="$(mktemp -d)"

  "${apt[@]}" update -qq
  # gh and gitleaks are not in every apt source, so they come after the rest.
  grep -vxE 'gh|gitleaks' "$here/apt.txt" | xargs "${apt[@]}" install -y -qq
  arch="$(dpkg --print-architecture)"

  # gh comes from GitHub's own apt repository, as cli/cli docs/install_linux.md gives it: that
  # page calls the 2.45 and 2.46 builds that distributions ship broken. A gh that apt did not
  # install is left alone.
  gh_path="$(command -v "$HOME/.local/bin/gh" || command -v gh || true)"
  if [ -z "$gh_path" ] || dpkg -S "$(readlink -f "$gh_path")" >/dev/null 2>&1; then
    if ! grep -qsE '^[^#]*cli\.github\.com/packages' /etc/apt/sources.list /etc/apt/sources.list.d/*; then
      echo "installing GitHub's apt repository"
      curl -fsSL -o "$tmp/gh.gpg" https://cli.github.com/packages/githubcli-archive-keyring.gpg
      "${root[@]}" install -D -m 644 "$tmp/gh.gpg" /etc/apt/keyrings/githubcli-archive-keyring.gpg
      echo "deb [arch=$arch signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" |
        "${root[@]}" tee /etc/apt/sources.list.d/github-cli.list >/dev/null
      "${apt[@]}" update -qq
      gh_path="" # one that apt installed before the repository was there gets replaced
    fi
    # Also when an earlier run added the repository and then failed.
    case "$(dpkg-query -W -f='${Version}' gh 2>/dev/null)" in 2.4[56].*) gh_path="" ;; esac
    if [ -z "$gh_path" ]; then
      echo "installing gh"
      "${apt[@]}" install -y -qq gh
    fi
  fi

  if apt_has gitleaks; then
    "${apt[@]}" install -y -qq gitleaks || echo "NOT INSTALLED: gitleaks, apt could not install it" >&2
  else
    echo "NOT INSTALLED: gitleaks, apt has no package for it here" >&2
  fi

  # Not in apt.txt: a node from another source must not be replaced.
  if ! command -v node >/dev/null 2>&1; then
    echo "installing node"
    "${apt[@]}" install -y -qq nodejs npm || echo "NOT INSTALLED: node, apt could not install it" >&2
  fi

  if ! have op; then
    # 1Password's apt repository and signature policy, as its "Get started" page gives them.
    echo "installing 1Password CLI"
    command -v gpg >/dev/null 2>&1 || "${apt[@]}" install -y -qq gnupg
    curl -fsSL -o "$tmp/op.asc" https://downloads.1password.com/linux/keys/1password.asc
    curl -fsSL -o "$tmp/op.pol" https://downloads.1password.com/linux/debian/debsig/1password.pol
    GNUPGHOME="$tmp" gpg --batch --dearmor --output "$tmp/op.gpg" "$tmp/op.asc"
    "${root[@]}" install -D -m 644 "$tmp/op.gpg" /usr/share/keyrings/1password-archive-keyring.gpg
    "${root[@]}" install -D -m 644 "$tmp/op.gpg" /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg
    "${root[@]}" install -D -m 644 "$tmp/op.pol" /etc/debsig/policies/AC2D62742012EA22/1password.pol
    echo "deb [arch=$arch signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] https://downloads.1password.com/linux/debian/$arch stable main" |
      "${root[@]}" tee /etc/apt/sources.list.d/1password.list >/dev/null
    "${apt[@]}" update -qq
    "${apt[@]}" install -y -qq 1password-cli
  fi

  if ! have asdf; then
    # asdf's documentation: take the binary from its release page and put it on PATH.
    echo "installing asdf"
    latest="$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/asdf-vm/asdf/releases/latest)"
    version="${latest##*/}"
    archive="asdf-$version-linux-$arch.tar.gz"
    curl -fsSL -o "$tmp/$archive" "https://github.com/asdf-vm/asdf/releases/download/$version/$archive"
    curl -fsSL -o "$tmp/$archive.md5" "https://github.com/asdf-vm/asdf/releases/download/$version/$archive.md5"
    [ "$(md5sum <"$tmp/$archive" | cut -d' ' -f1)" = "$(cut -d' ' -f1 <"$tmp/$archive.md5")" ] ||
      { echo "checksum mismatch: $archive" >&2; return 1; }
    tar -xzf "$tmp/$archive" -C "$tmp" asdf
    install -D -m 755 "$tmp/asdf" "$HOME/.local/bin/asdf"
  fi
  rm -rf "$tmp"
}

# Each from its vendor's installer, only when missing. Programs only: signing in comes later.
# One that fails is named and the others still run: a download that is down must not leave the
# machine without the rest, or without its config files.
# shellcheck disable=SC2317 # run through keep_start_files
vendor_installs() {
  local failed=""
  export PATH="$HOME/.local/bin:$PATH" # where they install
  unset CLAUDE_CONFIG_DIR CODEX_HOME XDG_CONFIG_HOME XDG_DATA_HOME ZDOTDIR # keep installs and rc edits in real HOME
  # Not in apt.txt: a uv from another source must not be replaced. macOS takes it from brew.
  if ! have uv; then
    echo "installing uv"
    curl -LsSf https://astral.sh/uv/install.sh | sh || failed="$failed uv"
  fi
  if ! have claude; then
    echo "installing Claude Code"
    curl -fsSL https://claude.ai/install.sh | bash || failed="$failed claude"
  fi
  if ! have codex; then
    echo "installing Codex CLI"
    curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh || failed="$failed codex"
  fi
  if ! have agy; then
    echo "installing Antigravity CLI"
    curl -fsSL https://antigravity.google/cli/install.sh | bash || failed="$failed agy"
  fi
  [ -z "$failed" ] || { echo "NOT INSTALLED:$failed, the installer failed. Run this again once the download works." >&2; return 1; }
}

status=0
if [ "$packages" = 1 ]; then
  # A machine that already has Homebrew gets its packages from it, also on Linux.
  if [ "$(uname -s)" = Darwin ] || command -v brew >/dev/null 2>&1; then
    if ! command -v brew >/dev/null 2>&1; then
      /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
      brew_on_path
    fi
    brew bundle --file="$here/Brewfile" || { echo "NOT INSTALLED: part of the Brewfile, see above" >&2; status=1; }
    have op || echo "NOT INSTALLED: op, the Brewfile takes it from a cask that only macOS has" >&2
  elif command -v apt-get >/dev/null 2>&1; then
    # In a shell of its own, so that a step that fails ends that part only. Not as
    # `install_linux ||`: that would switch errexit off inside it.
    set +e
    (set -e; install_linux)
    code=$?
    set -e
    [ "$code" = 0 ] || { echo "NOT INSTALLED: part of the Linux packages, see above" >&2; status=1; }
  else
    echo "Neither Homebrew nor apt-get here: the base packages are taken to be installed already." >&2
  fi
  if [ ! -d "$HOME/.oh-my-zsh" ]; then
    git clone -q --depth 1 https://github.com/ohmyzsh/ohmyzsh "$HOME/.oh-my-zsh" ||
      { echo "NOT INSTALLED: oh-my-zsh, the clone failed" >&2; status=1; }
  fi
  # Not without oh-my-zsh: the plugin folders would make the next run take it for installed.
  for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
    dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/$plugin"
    [ ! -d "$HOME/.oh-my-zsh" ] || [ -d "$dir" ] || git clone -q --depth 1 "https://github.com/zsh-users/$plugin" "$dir" ||
      { echo "NOT INSTALLED: $plugin, the clone failed" >&2; status=1; }
  done
fi

# On macOS the Codex CLI ships inside the ChatGPT app. Linked before the installers, so that
# none runs for it.
codex_app="/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
if [ "$packages" = 1 ] && ! have codex && [ -x "$codex_app" ]; then link "$codex_app" "$HOME/.local/bin/codex"; fi

if [ "$packages" = 1 ]; then keep_start_files vendor_installs || status=1; fi

[ "$links" = 1 ] || exit "$status"

# Tools write into these four (installers, `git config --global`, `gh auth login`), so each is a
# file of its own that reads the shared one, never a link into this repository.
note="# Reads the shared settings. Lines added here stay on this machine."
for name in zshenv zshrc; do
  include_file "$here/zsh/$name" "$HOME/.$name" "$note" "source $(shell_quote "$here/zsh/$name")"
done
prepare_home
include_file "$here/git/gitconfig" "$HOME/.gitconfig" "$note" "[include]" "	path = \"$here/git/gitconfig\""
include_file "$here/ssh/config" "$HOME/.ssh/config" "$note" "Include \"$here/ssh/config\""

warn_changes "$(cd "$here/.." && pwd -P)" setup/zsh setup/git setup/ssh

# with-env and the file of variables it reads, which stays outside the repository.
link "$here/bin/with-env" "$HOME/.local/bin/with-env"
env_file="${XDG_CONFIG_HOME:-$HOME/.config}/cornerstone/env"
if [ ! -e "$env_file" ] && [ ! -L "$env_file" ]; then
  mkdir -p "$(dirname "$env_file")"
  chmod 700 "$(dirname "$env_file")"
  (umask 077 && cp "$here/../.env.example" "$env_file")
  echo "wrote $env_file: put your variables there, with-env reads it"
fi

if [ ! -e "$HOME/.gitconfig.local" ]; then
  printf '[user]\n\t# name = \n\t# email = \n' > "$HOME/.gitconfig.local"
  echo "fill in your name and email in $HOME/.gitconfig.local"
fi

if [ -n "${SET_ASIDE:-}" ]; then
  echo "Copy your own lines back from ~/.dotfiles-backup: name and email into ~/.gitconfig.local,"
  echo "ssh hosts into ~/.ssh/config.local, shell lines into ~/.zshrc."
fi
if [ "$(uname -s)" = Linux ] && command -v zsh >/dev/null 2>&1 && [ "${SHELL:-}" != "$(command -v zsh)" ]; then
  echo "To make zsh the default shell: chsh -s \"$(command -v zsh)\""
fi
exit "$status"
