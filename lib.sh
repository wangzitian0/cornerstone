# shellcheck shell=bash
# Shared by both installers.

# set_aside <path> [copy]: move it, or copy what it holds, into a new folder under
# ~/.dotfiles-backup, keeping its path relative to HOME. Never over an earlier backup, and
# never next to where it was, where a client would load it.
set_aside() {
  local root="${BACKUP_ROOT:-$HOME/.dotfiles-backup}" stamp n=1 relative
  stamp="$(date +%Y%m%d%H%M%S)"
  mkdir -p "$root"
  while [ -e "$root/$stamp.$n" ] || [ -L "$root/$stamp.$n" ]; do n=$((n + 1)); done
  mkdir "$root/$stamp.$n"
  relative="${1#"$HOME"/}"
  relative="${relative#/}"
  mkdir -p "$root/$stamp.$n/$(dirname "$relative")"
  if [ "${2:-}" = copy ]; then
    cp -p "$1" "$root/$stamp.$n/$relative" || return 1
    echo "kept a copy of $1 as it was before putting it back: $root/$stamp.$n/$relative"
    return 0
  fi
  mv "$1" "$root/$stamp.$n/$relative" || return 1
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

# write_file <destination> <line>...: move a finished file over the destination. A link there is
# replaced, never written through.
write_file() {
  local destination="$1" tmp
  shift
  mkdir -p "$(dirname "$destination")"
  tmp="$(mktemp "$destination.XXXXXX")"
  printf '%s\n' "$@" >"$tmp"
  mv -f "$tmp" "$destination"
}

# include_file <source> <destination> <line>...: the destination becomes a file of yours that
# reads the source through these lines, the last of which names it. What a tool writes into it
# stays in your home directory instead of landing in this repository.
include_file() {
  local source="$1" destination="$2"
  shift 2
  if [ ! -L "$destination" ]; then
    if [ "$destination" -ef "$source" ]; then
      echo "left alone: $destination is $source itself, through a linked folder" >&2
      return 0
    fi
    # Already done: keep it, with whatever has been added since.
    if [ -f "$destination" ] && grep -qxF -- "${!#}" "$destination"; then return 0; fi
  fi
  if [ -e "$destination" ] || [ -L "$destination" ]; then
    # A link to the source is what an earlier version made. Anything else is yours.
    if ! { [ -L "$destination" ] && [ "$destination" -ef "$source" ]; }; then set_aside "$destination"; fi
  fi
  write_file "$destination" "$@"
  echo "wrote $destination"
}

# copy_file <source> <destination>: for a client that cannot read a second file.
copy_file() {
  local tmp
  if [ ! -L "$2" ] && cmp -s "$1" "$2"; then return 0; fi
  if [ -e "$2" ] || [ -L "$2" ]; then
    if ! { [ -L "$2" ] && [ "$2" -ef "$1" ]; }; then set_aside "$2"; fi
  fi
  mkdir -p "$(dirname "$2")"
  tmp="$(mktemp "$2.XXXXXX")"
  cp "$1" "$tmp"
  mv -f "$tmp" "$2"
  echo "copied $2"
}

# shell_quote <text>: as one word of a sh or zsh script.
shell_quote() {
  local escaped="'\\''"
  printf "'%s'" "${1//\'/$escaped}"
}

# guard_clone <repository>: put its pre-push secret check into the clone's own hooks folder,
# where it stays whichever branch is checked out. Hooks that are already there are left alone.
guard_clone() {
  local repo="$1" common hooks elsewhere file
  [[ -e "$repo/.git" ]] && command -v git >/dev/null 2>&1 || return 0
  # An employee may install from a clone that is not its own: git refuses it, or it is read-only.
  common="$(git -C "$repo" rev-parse --git-common-dir 2>/dev/null)" || common=""
  case "$common" in "" | /*) ;; *) common="$repo/$common" ;; esac
  if [[ -z "$common" || ! -w "$common" || (-e "$common/hooks" && ! -w "$common/hooks") ]]; then
    echo "NOTE: pushes from $repo are not checked for secrets: this user cannot set up its hooks"
    return 0
  fi
  hooks="$common/hooks"
  elsewhere="$(git -C "$repo" config --get core.hooksPath || true)"
  if [[ -n "$elsewhere" && ! "$elsewhere" -ef "$hooks" ]]; then
    echo "NOTE: pushes from $repo are not checked for secrets: core.hooksPath is $elsewhere"
    return 0
  fi
  if [[ -e "$hooks/pre-push" || -L "$hooks/pre-push" ]] && ! grep -qF "cornerstone pre-push check" "$hooks/pre-push" 2>/dev/null; then
    echo "NOTE: pushes from $repo are not checked for secrets: it already has a pre-push hook"
    return 0
  fi
  mkdir -p "$hooks"
  for file in .gitleaks.toml:gitleaks.toml .githooks/pre-push:pre-push; do
    cp "$repo/${file%:*}" "$hooks/${file#*:}.new"
    mv -f "$hooks/${file#*:}.new" "$hooks/${file#*:}"
  done
  chmod 755 "$hooks/pre-push"
}

# warn_changes <repository> <path>...: say which shared files differ from what was committed. An
# earlier version linked them into HOME, so what a tool wrote then is still in them.
warn_changes() {
  local repo="$1" changed
  shift
  [[ -e "$repo/.git" ]] && command -v git >/dev/null 2>&1 || return 0
  changed="$(git -C "$repo" status --porcelain -- "$@" 2>/dev/null)" || return 0
  [[ -n "$changed" ]] || return 0
  echo "NOTE: shared files in $repo hold changes that are not committed. Move what is yours into"
  echo "your own files under your home directory, then restore them:"
  echo "$changed"
}

# The last one is fish's: Antigravity's installer edits it too.
start_files=(.zshrc .zshenv .zprofile .zlogin .bashrc .bash_profile .bash_login .profile .config/fish/config.fish)

# The permission string of what a path leads to, the same on GNU and BSD.
# shellcheck disable=SC2012
permissions() { ls -ldL "$1" 2>/dev/null | cut -c1-10; }

# keep_start_files <command...>: run it, then put the shell start files back exactly as they
# were, also when it fails. Vendor installers append to them.
keep_start_files() (
  saved="$(mktemp -d)" || exit 1
  for name in "${start_files[@]}"; do
    file="$HOME/$name" copy="$saved/${name##*/}"
    if [ -L "$file" ]; then readlink "$file" >"$copy.link" || exit 1; fi
    if [ -f "$file" ]; then
      cp -p "$file" "$copy" || exit 1
    elif [ ! -e "$file" ]; then
      : >"$copy.absent" # also a link that leads nowhere
    fi
  done
  trap 'restore_start_files "$saved"' EXIT
  "$@"
)

# Where a link leads in the end, also when nothing is there yet. Gives up on a loop.
link_end() {
  local end="$1" target hops=0
  while [ -L "$end" ] && [ "$hops" -lt 40 ]; do
    target="$(readlink "$end")"
    case "$target" in /*) end="$target" ;; *) end="$(dirname "$end")/$target" ;; esac
    hops=$((hops + 1))
  done
  echo "$end"
}

# The second half of keep_start_files. First what each path is, then what it holds.
# A file that was not there before is kept aside, never deleted, and so is a copy of
# whatever is about to be written over: it may hold an edit of yours.
restore_start_files() {
  set +e # one file that cannot be restored must not stop the others
  trap '' HUP INT TERM
  local name file copy target end failed=0
  for name in "${start_files[@]}"; do
    file="$HOME/$name" copy="$1/${name##*/}"
    if [ -e "$copy.link" ]; then
      target="$(cat "$copy.link")"
      if [ "$(readlink "$file")" != "$target" ]; then
        if [ -L "$file" ]; then rm -f "$file"; elif [ -f "$file" ]; then set_aside "$file"; fi
        ln -s "$target" "$file" || failed=1
      fi
    elif [ -e "$copy.absent" ]; then
      if [ -L "$file" ]; then
        rm -f "$file" || failed=1
      elif [ -f "$file" ]; then
        set_aside "$file" || failed=1
      fi
    elif [ -L "$file" ]; then
      rm -f "$file" || failed=1
    fi
  done
  for name in "${start_files[@]}"; do
    file="$HOME/$name" copy="$1/${name##*/}"
    if [ -e "$copy" ]; then
      cmp -s "$copy" "$file" && [ "$(permissions "$copy")" = "$(permissions "$file")" ] && continue
      if [ -f "$file" ] && ! cmp -s "$copy" "$file"; then
        set_aside "$file" copy || { failed=1; continue; }
      fi
      # Write to the file itself: not every cp writes through a link.
      cp -p "$copy" "$(link_end "$file")" || failed=1
    elif [ -e "$copy.link" ] && [ -e "$copy.absent" ] && [ -f "$file" ]; then
      # The link led nowhere before, so the file it leads to now is new.
      end="$(link_end "$file")"
      # set_aside keeps the path relative to HOME, so it must hold no "..".
      end="$(cd -P "$(dirname "$end")" && pwd -P)/$(basename "$end")"
      set_aside "$end" || failed=1
    fi
  done
  if [ "$failed" = 0 ]; then
    rm -rf "$1"
  else
    echo "could not restore every shell start file; the originals are in $1" >&2
    exit 1
  fi
}
