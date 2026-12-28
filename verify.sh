#!/usr/bin/env bash
# Prove that this repository works on its own: copy it, install into an empty HOME, check what each client would read.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
box="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$box"' EXIT
cp -R "$here" "$box/copy"
rm -rf "$box/copy/.git"
mkdir "$box/home"
clean() { env -i HOME="$box/home" PATH="$PATH" TERM=dumb "$@"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

clean bash "$box/copy/setup/link.sh" >/dev/null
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
reads() { # reads <path under HOME> <path under the folder>: a file of yours that reads the shared one
  if [ -L "$box/home/$1" ] || ! grep -qF -- "$box/copy/$2" "$box/home/$1"; then fail "$1 under HOME does not read $2"; fi
}
reads .zshenv setup/zsh/zshenv
reads .zprofile setup/zsh/zprofile
reads .zshrc setup/zsh/zshrc
reads .gitconfig setup/git/gitconfig
reads .ssh/config setup/ssh/config
holds() { # holds <path under HOME>: a copy of yours with the principles and then the rules
  if [ -L "$box/home/$1" ] || ! cmp -s "$box/home/$1" <(cat "$box/copy/process/PRINCIPLES.md"; echo; cat "$box/copy/process/RULES.md"); then
    fail "$1 under HOME is not a copy of the principles and rules"
  fi
}
reads .claude/CLAUDE.md process/PRINCIPLES.md
reads .claude/CLAUDE.md process/RULES.md
holds .codex/AGENTS.md
holds .gemini/GEMINI.md
for skill in "$box/copy/process/skills"/*/; do
  name="$(basename "$skill")"
  for client in .claude .agents .gemini; do expect "$client/skills/$name" "process/skills/$name"; done
done
expect .local/bin/ws-pr-gate process/bin/ws-pr-gate
expect .local/bin/ws-delivery-status process/bin/ws-delivery-status
expect .local/bin/with-env setup/bin/with-env
clean python3 "$box/home/.local/bin/ws-pr-gate" --help >/dev/null
clean python3 "$box/home/.local/bin/ws-delivery-status" --help >/dev/null
echo "PASS: $links links, all inside the folder"

want="$(git config --file "$box/copy/setup/git/gitconfig" init.defaultBranch)"
[ "$(clean git config --global --includes init.defaultBranch)" = "$want" ] || fail "git does not read the shared config"
if command -v ssh >/dev/null 2>&1; then
  grep -qiE '^addkeystoagent (true|yes)$' <<<"$(clean ssh -F "$box/home/.ssh/config" -G github.com </dev/null 2>/dev/null)" ||
    fail "ssh does not read the shared config"
fi
echo "PASS: git and ssh read the shared config through your files"

# What tools write into your own files stays out of the folder, and running the installers
# again keeps it.
install_again() {
  clean bash "$box/copy/init.sh" --skip-packages >/dev/null
}
shared=(setup/zsh/zshenv setup/zsh/zprofile setup/zsh/zshrc setup/git/gitconfig setup/ssh/config process/PRINCIPLES.md process/RULES.md)
unreached() {
  for f in "${shared[@]}"; do cmp -s "$box/copy/$f" "$here/$f" || fail "$1 reached $f"; done
}
echo 'export FROM_A_TOOL=1' >>"$box/home/.zshrc"
echo 'Host from-a-tool' >>"$box/home/.ssh/config"
echo 'note from an agent' >>"$box/home/.claude/CLAUDE.md"
echo 'note from an agent' >>"$box/home/.codex/AGENTS.md"
if command -v git >/dev/null 2>&1; then clean git config --global user.name "From A Tool"; fi
if command -v gh >/dev/null 2>&1; then
  clean GH_TOKEN=unused gh auth setup-git --hostname github.com --force >/dev/null
fi
unreached "a tool's write"
install_again
grep -qx 'export FROM_A_TOOL=1' "$box/home/.zshrc" || fail "a second install dropped a line of ~/.zshrc"
grep -qx 'Host from-a-tool' "$box/home/.ssh/config" || fail "a second install dropped a host of ~/.ssh/config"
grep -qx 'note from an agent' "$box/home/.claude/CLAUDE.md" || fail "a second install dropped a line of CLAUDE.md"
grep -rqx 'note from an agent' "$box/home/.dotfiles-backup" || fail "the edited Codex file was not kept"
holds .codex/AGENTS.md
echo "PASS: what tools write into your files stays out of the folder, and is kept"

# A CLAUDE.md from before the rules existed gets them, and keeps what was added to it.
printf '@%s\nmy own line' "$box/copy/process/PRINCIPLES.md" >"$box/home/.claude/CLAUDE.md"
install_again
reads .claude/CLAUDE.md process/RULES.md
grep -qx 'my own line' "$box/home/.claude/CLAUDE.md" || fail "adding the rules dropped a line of CLAUDE.md"
echo "PASS: an earlier CLAUDE.md gets the rules and keeps its own lines"

# A ~/.zprofile of yours, with Homebrew's line or the like, keeps it and gets ours after.
printf 'eval "my own setup"\n' >"$box/home/.zprofile"
install_again
reads .zprofile setup/zsh/zprofile
[ "$(head -1 "$box/home/.zprofile")" = 'eval "my own setup"' ] || fail "a line of ~/.zprofile was dropped"
install_again
[ "$(grep -c 'setup/zsh/zprofile' "$box/home/.zprofile")" = 1 ] || fail "a second install added the ~/.zprofile line again"
printf 'source ~/mine/setup/zsh/zprofile\n' >"$box/home/.zprofile"
install_again
grep -qxF 'source ~/mine/setup/zsh/zprofile' "$box/home/.zprofile" || fail "a line of yours that looks like ours was dropped"
rm "$box/home/.zprofile"
printf 'mine\n' >"$box/home/own-profile" && ln -s own-profile "$box/home/.zprofile"
install_again
reads .zprofile setup/zsh/zprofile
grep -qF "$box/home/.zprofile.yours" "$box/home/.zprofile" || fail "a linked ~/.zprofile is no longer read"
[ "$(readlink "$box/home/.zprofile.yours")" = own-profile ] || fail "the link of ~/.zprofile was not kept"
[ "$(cat "$box/home/own-profile")" = mine ] || fail "what ~/.zprofile linked to was written into"
rm "$box/home/.zprofile.yours" "$box/home/own-profile"
echo "PASS: a ~/.zprofile of yours, a file or a link, goes on being read and gets ours once"

# Installing from another clone, or after the clone moved: CLAUDE.md names the clone that ran, also
# when its last line, your own rules file, is already there.
cp -R "$box/copy" "$box/second"
mkdir -p "$box/moved/.config/cornerstone"
echo '- a rule of this machine' >"$box/moved/.config/cornerstone/rules.local.md"
for clone in copy second; do
  env -i HOME="$box/moved" PATH="$PATH" TERM=dumb bash "$box/$clone/process/install.sh" >/dev/null
done
grep -qxF "@$box/second/process/PRINCIPLES.md" "$box/moved/.claude/CLAUDE.md" ||
  fail "installing from a second clone left CLAUDE.md on the first one"
echo "PASS: installing from a second clone points CLAUDE.md at it"

# A machine set up by an earlier version holds links where the files are now.
for pair in .zshrc:setup/zsh/zshrc .zshenv:setup/zsh/zshenv .gitconfig:setup/git/gitconfig \
  .ssh/config:setup/ssh/config .claude/CLAUDE.md:process/PRINCIPLES.md .codex/AGENTS.md:process/PRINCIPLES.md; do
  ln -sfn "$box/copy/${pair#*:}" "$box/home/${pair%%:*}"
done
install_again
reads .zshrc setup/zsh/zshrc
reads .gitconfig setup/git/gitconfig
reads .claude/CLAUDE.md process/PRINCIPLES.md
holds .codex/AGENTS.md
unreached "replacing an earlier link"
echo "PASS: the links of an earlier version become files"

env_file="$box/home/.config/cornerstone/env"
cmp -s "$env_file" "$here/.env.example" || fail "the env file is not the example"
if command -v op >/dev/null 2>&1; then
  echo 'PLAIN=hello' >"$env_file"
  # shellcheck disable=SC2016
  got="$(clean OP_SERVICE_ACCOUNT_TOKEN=unused "$box/home/.local/bin/with-env" sh -c 'echo "$PLAIN ${OP_SERVICE_ACCOUNT_TOKEN:-none}"')"
  [ "$got" = "hello none" ] || fail "with-env does not give a command the env file's variables without the 1Password token"
  echo "PASS: with-env reads an env file through op"
else
  echo "SKIPPED: op not installed"
fi

# A vendor installer may edit shell start files and then fail. It may also replace a file, or
# write through a link that led nowhere.
echo mine >"$box/home/.profile"
# The dangling link goes through a linked folder: only a physical cd finds where it leads,
# and a logical one would move the innocent file away instead.
rm "$box/home/.zprofile" && mkdir -p "$box/home/sub/dir" && ln -s sub/dir "$box/home/d" && ln -s d/../made "$box/home/.zprofile"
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
reads .zshrc setup/zsh/zshrc
if grep -qx edited "$box/home/.zshrc"; then fail "an installer's edit stayed in ~/.zshrc"; fi
[ "$(cat "$box/home/.profile")" = mine ] || fail "a start file of yours was not put back"
[ ! -e "$box/home/.bashrc" ] || fail "a start file that an installer created stayed"
reads .zshenv setup/zsh/zshenv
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

# What the 1Password token brings, against a stand-in for op: no account, no real secret.
mkdir -p "$box/op" "$box/vault"
cat >"$box/op/op" <<'EOF'
#!/usr/bin/env python3
import json, sys
call = sys.argv[1:3]
if call == ["item", "list"]:
    print(json.dumps([{"id": "item1", "vault": {"id": "vault1"}, "category": "SECURE_NOTE"},
                      {"id": "doc1", "vault": {"id": "vault1"}, "category": "DOCUMENT"}]))
elif call == ["item", "get"]:
    print(json.dumps({"fields": [{"id": "f1", "label": "GH_TOKEN", "value": "not-a-real-secret"},
                                 {"id": "f2", "label": "GIT_USER_NAME", "value": "Some One"},
                                 {"id": "f3", "label": "notesPlain", "value": "not a variable"}]}))
elif call == ["document", "get"]:
    print("- a rule of this machine")
else:
    sys.exit("stand-in op: unknown call")
EOF
chmod +x "$box/op/op"
fetch() { env -i HOME="$box/vault" PATH="$box/op:$PATH" TERM=dumb OP_SERVICE_ACCOUNT_TOKEN=unused python3 "$box/copy/setup/from_1password.py"; }
fetch >/dev/null
fetched="$box/vault/.config/cornerstone/env"
grep -qxF 'GH_TOKEN=op://vault1/item1/f1' "$fetched" || fail "the env file has no reference by ID for a field of a tagged item"
if grep -rq 'not-a-real-secret' "$box/vault"; then fail "a secret value was written to disk"; fi
grep -qF 'a rule of this machine' "$box/vault/.config/cornerstone/rules.local.md" || fail "the rules document did not arrive"
[ "$(git config --file "$box/vault/.gitconfig.local" user.name)" = "Some One" ] || fail "the git name did not arrive"
[ -z "$(fetch)" ] || fail "a second fetch changed something"
printf 'GH_TOKEN=mine\n' >"$fetched"
fetch >/dev/null
[ "$(grep '^GH_TOKEN=' "$fetched")" = 'GH_TOKEN=mine' ] || fail "a line of yours did not win over the vault"
printf '# >>> from 1Password, rewritten by init.sh\nKEEP=me\n' >"$fetched"
if fetch >/dev/null 2>&1; then fail "a block without its end marker was rewritten"; fi
grep -qxF 'KEEP=me' "$fetched" || fail "a line of yours was lost with a broken block"
echo "PASS: one token brings references by ID, the rules file and the git name, and no value reaches the disk"

# What each client would send a model, caught by a server on this machine: no account, no tokens.
have=()
for client in claude codex agy; do
  if command -v "$client" >/dev/null 2>&1; then have+=("$client"); fi
done
if [ "${#have[@]}" -gt 0 ]; then
  fresh="$box/fresh"
  mkdir -p "$fresh/.config/cornerstone" "$box/empty"
  printf '## This machine\n\n- A rule that stays on this machine.\n' >"$fresh/.config/cornerstone/rules.local.md"
  env -i HOME="$fresh" PATH="$PATH" TERM=dumb bash "$box/copy/process/install.sh" >/dev/null
  python3 "$box/copy/delivery.py" --home "$fresh" || fail "a client does not receive what was installed"
  # The check has to fail for each client where nothing is installed, or its pass means nothing.
  code=0
  none="$(python3 "$box/copy/delivery.py" --home "$box/empty" 2>&1)" || code=$?
  [ "$code" = 1 ] || fail "with nothing installed the delivery check exits $code, not 1"
  for client in "${have[@]}"; do
    grep -qE "^$client +rule-lines 0/[0-9]+ .*skills-described 0/" <<<"$none" ||
      fail "$client gets rules or skills with nothing installed: its check cannot fail"
  done
  echo "PASS: each installed client receives the rules and skills, and an empty HOME gives it none"
else
  echo "SKIPPED: claude, codex and agy not installed"
fi

# Everything above ran with a cleared environment. Say so where this shell is not like that.
for name in CLAUDE_CONFIG_DIR CODEX_HOME; do
  if [ -n "${!name:-}" ]; then
    echo "NOTE: $name is set here, so clients in this shell read ${!name}, which was not checked"
  fi
done
