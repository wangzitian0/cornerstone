# shellcheck shell=bash
# Shared by both installers.

# set_aside <path>: move it into a new folder under ~/.dotfiles-backup, keeping its path
# relative to HOME. Never over an earlier backup, and never next to where it was, where a
# client would load it.
set_aside() {
  local root="${BACKUP_ROOT:-$HOME/.dotfiles-backup}" stamp n=1 relative
  stamp="$(date +%Y%m%d%H%M%S)"
  mkdir -p "$root"
  while [ -e "$root/$stamp.$n" ] || [ -L "$root/$stamp.$n" ]; do n=$((n + 1)); done
  mkdir "$root/$stamp.$n"
  relative="${1#"$HOME"/}"
  relative="${relative#/}"
  mkdir -p "$root/$stamp.$n/$(dirname "$relative")"
  mv "$1" "$root/$stamp.$n/$relative"
  # shellcheck disable=SC2034  # read by the installer that sources this file
  SET_ASIDE=1
  echo "kept your old file: $root/$stamp.$n/$relative"
}

# link <source> <destination>: point the destination at the source, keeping what was there.
link() {
  # -ef: the destination already is the source, directly or through any symlink.
  [ "$2" -ef "$1" ] && return 0
  case "$1/" in
    "$2"/*) echo "refusing: $1 is inside $2" >&2; return 1 ;;
  esac
  mkdir -p "$(dirname "$2")"
  if [ -e "$2" ] || [ -L "$2" ]; then
    set_aside "$2"
  fi
  ln -s "$1" "$2"
  echo "linked $2"
}
