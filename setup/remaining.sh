#!/usr/bin/env bash
# What only a person can still do. Looks, and changes nothing.
set -uo pipefail
config="${XDG_CONFIG_HOME:-$HOME/.config}/cornerstone"
export PATH="$HOME/.local/bin:$PATH"
left=()
if [ -z "${OP_SERVICE_ACCOUNT_TOKEN:-}" ] && [ ! -s "$config/op-token" ]; then
  left+=("if you use 1Password: run 'bash init.sh' in a terminal and paste a service account token")
elif [ ! -s "$config/op-token" ]; then
  left+=("the 1Password token came from your environment and is not saved; to keep it here: env -u OP_SERVICE_ACCOUNT_TOKEN bash init.sh, then paste it")
elif command -v op >/dev/null 2>&1 && ! OP_SERVICE_ACCOUNT_TOKEN="$(<"$config/op-token")" op whoami >/dev/null 2>&1; then
  left+=("1Password did not accept the kept token, or could not be reached; if it is wrong: delete $config/op-token, then: env -u OP_SERVICE_ACCOUNT_TOKEN bash init.sh")
fi
if command -v claude >/dev/null 2>&1 && ! grep -qs '^CLAUDE_CODE_OAUTH_TOKEN=' "$config/env" && ! claude auth status >/dev/null 2>&1; then
  left+=("sign in to Claude Code: claude auth login")
fi
if command -v codex >/dev/null 2>&1 && ! codex login status >/dev/null 2>&1; then
  left+=("sign in to Codex: codex login --device-auth")
fi
if command -v agy >/dev/null 2>&1; then
  left+=("sign in to Antigravity, unless you already have: agy login --no-browser")
fi
if [ "$(uname -s)" = Darwin ] || [ -n "$(ls /usr/share/xsessions/*.desktop /usr/share/wayland-sessions/*.desktop 2>/dev/null)" ]; then
  left+=("the desktop apps, the first time: log out and in again, open them and sign in; what with-env sets does not reach them")
fi
if [ -z "$(git config --global --includes user.email 2>/dev/null)" ] && ! grep -qs '^GIT_AUTHOR_EMAIL=' "$config/env"; then
  left+=("git name and email in ~/.gitconfig.local")
fi
echo
if [ "${#left[@]}" = 0 ]; then
  echo "Nothing is left to do by hand. Open a new terminal."
else
  echo "Left to do by hand, then open a new terminal:"
  printf '  - %s\n' "${left[@]}"
fi
