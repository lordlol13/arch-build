#
# ~/.bashrc
#

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

export EDITOR="nvim"
export VISUAL="nvim"
export PATH="/home/aloha/.local/bin:$PATH"

# TokyoNight colored minimal prompt (0ms overhead)
PS1='\[\e[1;34m\]\w\[\e[0m\] \[\e[1;35m\]❯\[\e[0m\] '

# Fast CLI Replacements (with safe fallbacks)
if command -v eza >/dev/null 2>&1; then
    alias ls='eza --icons=auto --group-directories-first'
    alias ll='eza -lh --icons=auto --group-directories-first --git'
    alias la='eza -lah --icons=auto --group-directories-first --git'
    alias lt='eza --tree --level=2 --icons=auto'
else
    alias ls='ls --color=auto'
    alias ll='ls -lh --color=auto'
    alias la='ls -lah --color=auto'
fi

if command -v bat >/dev/null 2>&1; then
    alias cat='bat --paging=never --style=plain'
    export MANPAGER="sh -c 'col -bx | bat -l man -p'"
    export MANROFFOPT="-c"
fi

alias grep='grep --color=auto'

# Yazi shell wrapper (`y` changes working directory on exit)
function y() {
    local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
    yazi "$@" --cwd-file="$tmp"
    if cwd="$(command cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
        builtin cd -- "$cwd"
    fi
    rm -f -- "$tmp"
}

# Fast cd using fd (finds and jumps to folder by name, excluding cache)
function fcd() {
    if [ -z "$1" ]; then
        echo "Usage: fcd <folder_name>"
        return 1
    fi
    local dir
    dir=$(fd -t d -H -E .cache -E .git "$1" "$HOME" 2>/dev/null | head -n 1)
    if [ -n "$dir" ]; then
        cd "$dir"
    else
        echo "No folder matching '$1' found"
        return 1
    fi
}

# Obsidian & Notes shortcuts
alias notes='cd ~/Notes && ls'
alias obs='obsidian >/dev/null 2>&1 & disown'
alias wall='set-video-wallpaper'

# Enhanced Bash History & Navigation Quality
HISTCONTROL=ignoreboth:erasedups
HISTSIZE=10000
HISTFILESIZE=20000
shopt -s histappend checkwinsize autocd

# FZF TokyoNight Theme & Keybindings (Ctrl+R history, Ctrl+T files)
if command -v fzf >/dev/null 2>&1; then
    export FZF_DEFAULT_OPTS="--height 45% --layout=reverse --border=rounded \
        --color=bg+:#24283b,bg:#1a1b26,spinner:#7dcfff,hl:#7aa2f7 \
        --color=fg:#c0caf5,header:#bb9af7,info:#e0af68,pointer:#7dcfff \
        --color=marker:#9ece6a,fg+:#c0caf5,prompt:#7aa2f7,hl+:#7dcfff \
        --color=border:#414868"
    eval "$(fzf --bash 2>/dev/null)"
fi

# Initialize zoxide (`z` smart directory jumper)
if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init bash)"
fi
