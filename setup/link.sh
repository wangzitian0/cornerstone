#!/usr/bin/env bash
# Put the shell, git and ssh config and with-env in place. Installs nothing.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=SCRIPTDIR/../lib.sh
. "$here/../lib.sh"

# Tools write into these five (installers, `git config --global`, `gh auth login`), so each is a
# file of its own that reads the shared one, never a link into this repository.
note="# Reads the shared settings. Lines added here stay on this machine."
for name in zshenv zshrc; do
  include_file "$here/zsh/$name" "$HOME/.$name" "$note" "source $(shell_quote "$here/zsh/$name")"
done
# ~/.zprofile is often in use already (Homebrew's setup line goes there), so a file of yours
# keeps its lines and gets ours after them.
profile="$HOME/.zprofile" line="source $(shell_quote "$here/zsh/zprofile")"
if [ -f "$profile" ] && [ ! -L "$profile" ]; then
  if ! grep -qxF -- "$line" "$profile"; then
    set_aside "$profile" copy
    rest="$(grep -v -- '/setup/zsh/zprofile' "$profile" || true)" # not the line for another clone
    write_file "$profile" "$rest" "$note" "$line"
    echo "added a line to $profile"
  fi
else
  include_file "$here/zsh/zprofile" "$profile" "$note" "$line"
fi
# An XDG git config would still apply beside ~/.gitconfig.
if [ -e "$HOME/.config/git/config" ] && [ ! -L "$HOME/.config/git/config" ]; then
  set_aside "$HOME/.config/git/config"
fi
include_file "$here/git/gitconfig" "$HOME/.gitconfig" "$note" "[include]" "	path = \"$here/git/gitconfig\""
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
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
  printf '[user]\n\t# name = \n\t# email = \n' >"$HOME/.gitconfig.local"
  echo "wrote $HOME/.gitconfig.local"
fi

if [ -n "${SET_ASIDE:-}" ]; then
  echo "Copy your own lines back from ~/.dotfiles-backup: name and email into ~/.gitconfig.local,"
  echo "ssh hosts into ~/.ssh/config.local, shell lines into ~/.zshrc."
fi
