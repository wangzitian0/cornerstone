#!/usr/bin/env bash
# Put the shell, git and ssh config and with-env in place. Installs nothing.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=SCRIPTDIR/../lib.sh
. "$here/../lib.sh"

# with-env and the file of variables it reads, which stays outside the repository.
link "$here/bin/with-env" "$HOME/.local/bin/with-env"
env_file="${XDG_CONFIG_HOME:-$HOME/.config}/cornerstone/env"
if [ ! -e "$env_file" ] && [ ! -L "$env_file" ]; then
  mkdir -p "$(dirname "$env_file")"
  chmod 700 "$(dirname "$env_file")"
  (umask 077 && cp "$here/../.env.example" "$env_file")
  echo "wrote $env_file: put your variables there, with-env reads it"
fi

# A container that a platform runs for you signs commits and reaches git through its own
# settings; replacing them breaks both. A proxy that git signs in to is the sign of one.
if [ "${CLAUDE_CODE_REMOTE:-}" = true ] || git config --global --includes --get http.proxyAuthMethod >/dev/null 2>&1; then
  echo "left alone: the shell, git and ssh config of this place belong to the platform that runs it"
  exit 0
fi

# Tools write into these five (installers, `git config --global`, `gh auth login`), so each is a
# file of its own that reads the shared one, never a link into this repository.
note="# Reads the shared settings. Lines added here stay on this machine."
for name in zshenv zshrc; do
  include_file "$here/zsh/$name" "$HOME/.$name" "$note" "source $(shell_quote "$here/zsh/$name")"
done
# ~/.zprofile is often in use already (Homebrew's setup line goes there), so what yours does
# goes on happening: a file keeps its lines and gets ours after them, and a link moves to
# ~/.zprofile.yours, which the new file reads first. Nothing is written into what it links to.
profile="$HOME/.zprofile" line="source $(shell_quote "$here/zsh/zprofile")"
if [ -L "$profile" ] && [ -e "$profile" ] && ! [ "$profile" -ef "$here/zsh/zprofile" ] &&
  [ ! -e "$profile.yours" ] && [ ! -L "$profile.yours" ]; then
  mv "$profile" "$profile.yours"
  write_file "$profile" "source $(shell_quote "$profile.yours")" "$note" "$line"
  echo "wrote $profile: it reads $profile.yours, the link that was there"
elif [ -f "$profile" ] && [ ! -L "$profile" ]; then
  if ! grep -qxF -- "$line" "$profile"; then
    set_aside "$profile" copy
    # Drop only what this script wrote for another clone: its note and the line under it.
    rest="$(awk -v note="$note" '
      held { held = 0; if ($0 ~ /^source .*\/setup\/zsh\/zprofile.?$/) next; print note }
      $0 == note { held = 1; next }
      { print }
      END { if (held) print note }' "$profile")"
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

if [ ! -e "$HOME/.gitconfig.local" ]; then
  printf '[user]\n\t# name = \n\t# email = \n' >"$HOME/.gitconfig.local"
  echo "wrote $HOME/.gitconfig.local"
fi

if [ -n "${SET_ASIDE:-}" ]; then
  echo "Copy your own lines back from ~/.dotfiles-backup: name and email into ~/.gitconfig.local,"
  echo "ssh hosts into ~/.ssh/config.local, shell lines into ~/.zshrc."
fi
