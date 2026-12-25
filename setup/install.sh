#!/usr/bin/env bash
# Base tools, shell and git for macOS and Linux (apt).
# --skip-packages links only the config files; --packages-only installs only packages/shell/tools.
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

if [ "$packages" = 1 ]; then
  if [ "$(uname -s)" = Darwin ]; then
    if ! command -v brew >/dev/null 2>&1; then
      /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
      for prefix in /opt/homebrew /usr/local; do
        [ -x "$prefix/bin/brew" ] && { eval "$("$prefix/bin/brew" shellenv)"; break; }
      done
    fi
    brew bundle --file="$here/Brewfile"
  else
    apt=(env DEBIAN_FRONTEND=noninteractive apt-get)
    [ "$(id -u)" -eq 0 ] || apt=(sudo "${apt[@]}")
    "${apt[@]}" update -qq
    xargs -a "$here/apt.txt" "${apt[@]}" install -y -qq
    # Not in apt.txt: a node or uv from another source must not be replaced.
    command -v node >/dev/null 2>&1 || "${apt[@]}" install -y -qq nodejs npm
    command -v uv >/dev/null 2>&1 || curl -LsSf https://astral.sh/uv/install.sh | sh
  fi
  if [ ! -d "$HOME/.oh-my-zsh" ]; then
    git clone -q --depth 1 https://github.com/ohmyzsh/ohmyzsh "$HOME/.oh-my-zsh"
  fi
  for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
    dir="$HOME/.oh-my-zsh/custom/plugins/$plugin"
    [ -d "$dir" ] || git clone -q --depth 1 "https://github.com/zsh-users/$plugin" "$dir"
  done
fi

[ "$links" = 1 ] || exit 0

link "$here/zsh/zshenv" "$HOME/.zshenv"
link "$here/zsh/zshrc" "$HOME/.zshrc"
# An XDG git config would still apply beside ~/.gitconfig.
if [ -e "$HOME/.config/git/config" ] && [ ! -L "$HOME/.config/git/config" ]; then
  set_aside "$HOME/.config/git/config"
fi
link "$here/git/gitconfig" "$HOME/.gitconfig"
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
link "$here/ssh/config" "$HOME/.ssh/config"

if [ ! -e "$HOME/.gitconfig.local" ]; then
  printf '[user]\n\t# name = \n\t# email = \n' > "$HOME/.gitconfig.local"
  echo "fill in your name and email in $HOME/.gitconfig.local"
fi

# On macOS the Codex CLI ships inside the ChatGPT app.
codex_app="/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
if [ -x "$codex_app" ]; then link "$codex_app" "$HOME/.local/bin/codex"; fi

if [ -n "${SET_ASIDE:-}" ]; then
  echo "Copy your name and email into ~/.gitconfig.local and your own ssh hosts into ~/.ssh/config.local."
fi
if [ "$(uname -s)" = Linux ] && command -v zsh >/dev/null 2>&1 && [ "${SHELL:-}" != "$(command -v zsh)" ]; then
  echo "To make zsh the default shell: chsh -s \"$(command -v zsh)\""
fi
