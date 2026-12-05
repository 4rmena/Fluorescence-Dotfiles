export STARSHIP_CONFIG="$HOME/.config/starship/starship.toml"
eval "$(starship init zsh)"

source "$ZDOTDIR/ff.zsh"

# --- history & options ---
HISTFILE="$ZDOTDIR/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000
setopt HIST_IGNORE_DUPS HIST_IGNORE_SPACE SHARE_HISTORY EXTENDED_HISTORY
setopt AUTO_CD CORRECT

# --- completion (must come before fzf/zoxide) ---
autoload -Uz compinit && compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
source /usr/share/zsh/plugins/fzf-tab/fzf-tab.plugin.zsh # use the path printed above
zstyle ':fzf-tab:*' fzf-flags --color=bw

# --- clear ---
clear() {
  kitten icat --clear --silent 2>/dev/null   # remove leftover images
  printf '\e[H\e[2J\e[3J'                    # home, clear screen, clear scrollback
}
clear-all() { zle -I; clear; zle reset-prompt }
zle -N clear-all
bindkey '^L' clear-all

# --- tools ---
source <(fzf --zsh)          # Ctrl+R fuzzy history, Ctrl+T file picker
eval "$(zoxide init zsh)"    # `z folder` jumps to frequently used directories

alias ls='eza --icons --group-directories-first'
alias ll='eza -l --icons --git'
alias cat='bat --paging=never --theme=ansi'

# --- plugins (syntax-highlighting must stay last) ---
source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#555555'

source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
ZSH_HIGHLIGHT_STYLES[command]='fg=#ffffff'
ZSH_HIGHLIGHT_STYLES[builtin]='fg=#ffffff'
ZSH_HIGHLIGHT_STYLES[alias]='fg=#ffffff'
ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=#9a9a9a,underline'
ZSH_HIGHLIGHT_STYLES[path]='fg=#d0d0d0,underline'
ZSH_HIGHLIGHT_STYLES[arg0]='fg=#ffffff'

# --- editor ---
export EDITOR=nvim VISUAL=nvim
alias vim=nvim

# --- safer delete ---
alias rm='trash-put'
alias trash-list='trash-list'
alias trash-restore='trash-restore'