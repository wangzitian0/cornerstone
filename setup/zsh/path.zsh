# Where programs are found. zshenv reads this for every zsh, and zprofile reads it once more:
# between the two, a login shell's system profile puts the system folders first (macOS does).
typeset -U path
export GOPATH="${GOPATH:-$HOME/go}"
for _hb in "${HOMEBREW_PREFIX:-}" /opt/homebrew /usr/local /home/linuxbrew/.linuxbrew; do
    [[ -n "$_hb" && -x "$_hb/bin/brew" ]] && break
    _hb=
done
export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:${_hb:+$_hb/bin:$_hb/sbin:$_hb/opt/go@1.22/bin:}$GOPATH/bin:$PATH"
unset _hb
