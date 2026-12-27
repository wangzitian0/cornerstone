#!/usr/bin/env bash
# Prove that this repository works on its own: copy it, install into an empty HOME, check what each client would read.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
box="$(cd "$(mktemp -d)" && pwd -P)"
server=""
trap '[ -z "$server" ] || kill "$server" 2>/dev/null || true; rm -rf "$box"' EXIT
cp -R "$here" "$box/copy"
rm -rf "$box/copy/.git"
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
reads() { # reads <path under HOME> <path under the folder>: a file of yours that reads the shared one
  if [ -L "$box/home/$1" ] || ! grep -qF -- "$box/copy/$2" "$box/home/$1"; then fail "$1 under HOME does not read $2"; fi
}
copied() { # copied <path under HOME> <path under the folder>
  if [ -L "$box/home/$1" ] || ! cmp -s "$box/home/$1" "$box/copy/$2"; then fail "$1 under HOME is not a copy of $2"; fi
}
reads .zshenv setup/zsh/zshenv
reads .zshrc setup/zsh/zshrc
reads .gitconfig setup/git/gitconfig
reads .ssh/config setup/ssh/config
reads .claude/CLAUDE.md process/PRINCIPLES.md
copied .codex/AGENTS.md process/PRINCIPLES.md
copied .gemini/GEMINI.md process/PRINCIPLES.md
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
  clean bash "$box/copy/setup/install.sh" --skip-packages >/dev/null
  clean bash "$box/copy/process/install.sh" >/dev/null
}
shared=(setup/zsh/zshenv setup/zsh/zshrc setup/git/gitconfig setup/ssh/config process/PRINCIPLES.md)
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
copied .codex/AGENTS.md process/PRINCIPLES.md
echo "PASS: what tools write into your files stays out of the folder, and is kept"

# A machine set up by an earlier version holds links where the files are now.
for pair in .zshrc:setup/zsh/zshrc .zshenv:setup/zsh/zshenv .gitconfig:setup/git/gitconfig \
  .ssh/config:setup/ssh/config .claude/CLAUDE.md:process/PRINCIPLES.md .codex/AGENTS.md:process/PRINCIPLES.md; do
  ln -sfn "$box/copy/${pair#*:}" "$box/home/${pair%%:*}"
done
install_again
reads .zshrc setup/zsh/zshrc
reads .gitconfig setup/git/gitconfig
reads .claude/CLAUDE.md process/PRINCIPLES.md
copied .codex/AGENTS.md process/PRINCIPLES.md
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

if command -v claude >/dev/null 2>&1; then
  # The initialize request lists skills and commands without calling a model.
  out="$(printf '%s\n' '{"type":"control_request","request_id":"1","request":{"subtype":"initialize"}}' |
    (cd "$box/home" && clean ${limit:+"$limit" 60} claude -p --input-format stream-json --output-format stream-json --verbose) 2>/dev/null || true)"
  for skill_dir in "$box/copy/process/skills"/*/; do
    skill="$(basename "$skill_dir")"
    grep -q "\"name\":\"$skill\"" <<<"$out" || fail "Claude Code does not list the skill $skill"
  done
  echo "PASS: Claude Code lists all skills"

  # What it would send a model, caught by a server here: no account and no model call.
  python3 - "$box/request" >"$box/port" <<'PY' &
import gzip, http.server, sys


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("content-length") or 0))
        if self.headers.get("content-encoding") == "gzip":
            body = gzip.decompress(body)
        with open(sys.argv[1], "ab") as out:
            out.write(body)
        self.do_GET()

    def do_GET(self):
        self.send_response(400)
        self.send_header("content-length", "0")
        self.end_headers()

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
print(server.server_address[1], flush=True)
server.serve_forever()
PY
  server=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$box/port" ] && break; sleep 1; done
  (cd "$box/home" && clean ANTHROPIC_BASE_URL="http://127.0.0.1:$(cat "$box/port")" ANTHROPIC_API_KEY=unused \
    CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 ${limit:+"$limit" 90} claude -p hi </dev/null >/dev/null 2>&1) || true
  heading="$(grep -m1 '^## ' "$box/copy/process/PRINCIPLES.md")"
  grep -qF -- "$heading" "$box/request" 2>/dev/null || fail "Claude Code does not load the principles"
  echo "PASS: Claude Code loads the principles"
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
  echo "SKIPPED: agy is installed, but this script has no offline check of its skills or principles yet"
else
  echo "SKIPPED: agy not installed"
fi

# The optional gate: what it blocks and passes, then that each client takes it as a plugin.
clean python3 "$box/copy/gate/test_gate.py" >"$box/gate.log" 2>&1 || { cat "$box/gate.log" >&2; fail "the gate's tests"; }
echo "PASS: the gate blocks and passes what its tests say"
if command -v claude >/dev/null 2>&1; then
  clean claude plugin marketplace add "$box/copy" >/dev/null || fail "Claude Code does not read the marketplace"
  clean claude plugin install gate@cornerstone >/dev/null || fail "Claude Code does not install the gate"
  grep -q PreToolUse <<<"$(clean claude plugin details gate@cornerstone)" || fail "Claude Code does not see the gate's hook"
  echo "PASS: Claude Code installs the gate plugin with its hook"
else
  echo "SKIPPED: gate plugin in Claude Code (claude not installed)"
fi
if command -v codex >/dev/null 2>&1; then
  clean codex plugin marketplace add "$box/copy" >/dev/null 2>&1 || fail "Codex does not read the marketplace"
  clean codex plugin add gate@cornerstone >/dev/null 2>&1 || fail "Codex does not install the gate"
  grep -qE '^gate@cornerstone +installed, enabled' <<<"$(clean codex plugin list 2>/dev/null)" || fail "Codex does not enable the gate"
  echo "PASS: Codex installs the gate plugin (its hook runs once you trust it)"
else
  echo "SKIPPED: gate plugin in Codex (codex not installed)"
fi
if command -v agy >/dev/null 2>&1; then
  grep -q cornerstone-gate <<<"$(clean agy plugin install "$box/copy/gate" 2>&1)" || fail "Antigravity does not take the gate's hook"
  echo "PASS: Antigravity installs the gate plugin with its hook"
else
  echo "SKIPPED: gate plugin in Antigravity (agy not installed)"
fi

# Everything above ran with a cleared environment. Say so where this shell is not like that.
for name in CLAUDE_CONFIG_DIR CODEX_HOME; do
  if [ -n "${!name:-}" ]; then
    echo "NOTE: $name is set here, so clients in this shell read ${!name}, which was not checked"
  fi
done
