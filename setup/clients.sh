#!/usr/bin/env bash
# The three agent command line clients, each from its vendor's installer, only when missing.
# Programs only: signing in comes later. They keep themselves up to date, so none is pinned.
#   --missing  only name the missing ones
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=SCRIPTDIR/../lib.sh
. "$here/../lib.sh"

# On PATH, or where the vendors' installers put their programs.
have() { command -v "$1" >/dev/null 2>&1 || [ -x "$HOME/.local/bin/$1" ]; }

# On macOS the Codex CLI ships inside the ChatGPT app: it is linked, and no installer runs for it.
codex_app="/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"

if [ "${1:-}" = --missing ]; then
  for client in claude codex agy; do have "$client" || echo "$client"; done
  exit 0
fi

vendor_installs() {
  export PATH="$HOME/.local/bin:$PATH"                                  # where they install
  unset CLAUDE_CONFIG_DIR CODEX_HOME XDG_CONFIG_HOME XDG_DATA_HOME ZDOTDIR # keep installs and rc edits in real HOME
  unset OP_SERVICE_ACCOUNT_TOKEN                                           # no installer needs it
  if ! have claude; then
    echo "installing Claude Code"
    curl -fsSL https://claude.ai/install.sh | bash
  fi
  if ! have codex; then
    echo "installing Codex CLI"
    curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh
  fi
  if ! have agy; then
    echo "installing Antigravity CLI"
    curl -fsSL https://antigravity.google/cli/install.sh | bash
  fi
}

if ! have codex && [ -x "$codex_app" ]; then link "$codex_app" "$HOME/.local/bin/codex"; fi
keep_start_files vendor_installs
