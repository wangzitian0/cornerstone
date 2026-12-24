# Oh My Zsh and the helper functions. zshrc sources this first.
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="robbyrussell"
plugins=(git zsh-autosuggestions zsh-syntax-highlighting)
[ -f "$ZSH/oh-my-zsh.sh" ] && source "$ZSH/oh-my-zsh.sh"

# Add minutes to a clock time.
_shift_hhmm() {
    if [[ $# -ne 2 || ! "$1" =~ '^[0-9]{1,2}:[0-9]{2}$' ]]; then
        echo "Usage: _shift_hhmm <HH:MM> <minutes>"
        return 1
    fi

    local hour="${1%%:*}"
    local minute="${1#*:}"
    local total=$((10#$hour * 60 + 10#$minute + $2))
    total=$(((total % 1440 + 1440) % 1440))
    printf "%02d:%02d\n" $((total / 60)) $((total % 60))
}

p8() {
    _shift_hhmm "$1" 510
}

p9() {
    _shift_hhmm "$1" 570
}

# Unix time to a UTC date, BSD or GNU date.
tt() {
    if [ $# -eq 1 ]; then
        timestamp=$1
        if date -u -r "$timestamp" "+%Y年%m月%d日 %H:%M:%S" >/dev/null 2>&1; then
            date -u -r "$timestamp" "+%Y年%m月%d日 %H:%M:%S"
        else
            date -u -d "@$timestamp" "+%Y年%m月%d日 %H:%M:%S"
        fi
    else
        echo "Usage: tt <timestamp>"
    fi
}
