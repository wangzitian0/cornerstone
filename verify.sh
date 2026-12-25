#!/usr/bin/env bash
# Prove that this repository works on its own: copy it, install into an empty HOME, check what each client would read.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
box="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$box"' EXIT
cp -R "$here" "$box/copy"
mkdir "$box/home"
clean() { env -i HOME="$box/home" PATH="$PATH" TERM=dumb "$@"; }
# macOS has no timeout(1) unless coreutils is installed.
limit="$(command -v timeout || command -v gtimeout || true)"
fail() { echo "FAIL: $*" >&2; exit 1; }

clean bash "$box/copy/setup/install.sh" --skip-packages >/dev/null
clean bash "$box/copy/process/install.sh" >/dev/null

links=0
while IFS= read -r l; do
  target="$(readlink "$l")"
  # The one link that may leave the folder: the codex that ships inside the ChatGPT app on macOS.
  case "$target" in "$box/copy"/* | /Applications/ChatGPT.app/*) ;; *) fail "$l points outside the folder: $target" ;; esac
  [ -e "$l" ] || fail "$l is broken"
  links=$((links + 1))
done < <(find "$box/home" -type l)
[ "$links" -gt 0 ] || fail "nothing was linked"
expect() { # expect <path under HOME> <path under the folder>
  [ "$box/home/$1" -ef "$box/copy/$2" ] || fail "$1 under HOME is not linked to $2"
}
expect .zshenv setup/zsh/zshenv
expect .zshrc setup/zsh/zshrc
expect .gitconfig setup/git/gitconfig
expect .ssh/config setup/ssh/config
expect .claude/CLAUDE.md process/PRINCIPLES.md
expect .codex/AGENTS.md process/PRINCIPLES.md
expect .gemini/GEMINI.md process/PRINCIPLES.md
for skill in "$box/copy/process/skills"/*/; do
  name="$(basename "$skill")"
  for client in .claude .agents .gemini; do expect "$client/skills/$name" "process/skills/$name"; done
done
expect .local/bin/ws-pr-gate process/bin/ws-pr-gate
expect .local/bin/ws-delivery-status process/bin/ws-delivery-status
clean python3 "$box/home/.local/bin/ws-pr-gate" --help >/dev/null
clean python3 "$box/home/.local/bin/ws-delivery-status" --help >/dev/null
echo "PASS: $links links, all inside the folder"

# A vendor installer may edit shell start files, through our link too, and then fail. It may
# also replace a link with a file, or write through a link that led nowhere.
echo mine >"$box/home/.profile"
# The dangling link goes through a linked folder: only a physical cd finds where it leads,
# and a logical one would move the innocent file away instead.
mkdir -p "$box/home/sub/dir" && ln -s sub/dir "$box/home/d" && ln -s d/../made "$box/home/.zprofile"
echo innocent >"$box/home/made"
# shellcheck disable=SC2016
if clean bash -c 'set -euo pipefail; . "$1/lib.sh"
  edit() {
    : >"$HOME/edit-ran"
    echo edited >>"$HOME/.zshrc"
    echo changed >"$HOME/.profile"
    echo new >"$HOME/.bashrc"
    rm "$HOME/.zshenv"; echo replaced >"$HOME/.zshenv"
    echo through >"$HOME/.zprofile"
    false
  }
  keep_start_files edit' - "$box/copy" >/dev/null 2>&1; then
  fail "a failing installer was not reported"
fi
[ -e "$box/home/edit-ran" ] || fail "cannot tell: the stand-in installer did not run"
expect .zshrc setup/zsh/zshrc
cmp -s "$box/copy/setup/zsh/zshrc" "$here/setup/zsh/zshrc" || fail "an installer's edit stayed in the folder"
[ "$(cat "$box/home/.profile")" = mine ] || fail "a start file of yours was not put back"
[ ! -e "$box/home/.bashrc" ] || fail "a start file that an installer created stayed"
expect .zshenv setup/zsh/zshenv
[ "$(readlink "$box/home/.zprofile")" = d/../made ] || fail "a link that led nowhere was changed"
[ ! -e "$box/home/.zprofile" ] || fail "a link that led nowhere leads somewhere now"
[ "$(cat "$box/home/made")" = innocent ] || fail "a file that no start file leads to was moved"
# Nothing the installer left behind may be gone for good: each is in a backup.
for line in edited changed new replaced through; do
  grep -rqx "$line" "$box/home/.dotfiles-backup" || fail "what the installer wrote was not kept: $line"
done
echo "PASS: start files are put back after an installer that edits them and fails"

if command -v zsh >/dev/null 2>&1; then
  [ "$(clean zsh -i -c 'p8 10:00' 2>/dev/null)" = "18:30" ] || fail "zsh did not load the config"
  echo "PASS: zsh loads the config"
else
  echo "SKIPPED: zsh not installed"
fi

if command -v claude >/dev/null 2>&1; then
  # The initialize request lists skills and commands without calling a model.
  out="$(printf '%s\n' '{"type":"control_request","request_id":"1","request":{"subtype":"initialize"}}' |
    (cd "$box/home" && clean ${limit:+"$limit" 60} claude -p --input-format stream-json --output-format stream-json --verbose) 2>/dev/null || true)"
  for skill_dir in "$box/copy/process/skills"/*/; do
    skill="$(basename "$skill_dir")"
    grep -q "\"name\":\"$skill\"" <<<"$out" || fail "Claude Code does not list the skill $skill"
  done
  echo "PASS: Claude Code lists all skills"
else
  echo "SKIPPED: claude not installed"
fi

if command -v codex >/dev/null 2>&1; then
  out="$(cd "$box/home" && { clean ${limit:+"$limit" 60} codex debug prompt-input 2>/dev/null || true; })"
  for word in distill falsify audit ssot "Working principles"; do
    grep -q "$word" <<<"$out" || fail "Codex does not load: $word"
  done
  echo "PASS: Codex loads the principles and flow skills"
else
  echo "SKIPPED: codex not installed"
fi

if command -v agy >/dev/null 2>&1; then
  echo "SKIPPED: agy is installed, but this script has no offline check for it yet"
else
  echo "SKIPPED: agy not installed"
fi

# Everything above ran with a cleared environment. Say so where this shell is not like that.
for name in CLAUDE_CONFIG_DIR CODEX_HOME; do
  if [ -n "${!name:-}" ]; then
    echo "NOTE: $name is set here, so clients in this shell read ${!name}, which was not checked"
  fi
done
