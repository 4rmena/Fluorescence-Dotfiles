if status is-login
    if test -z "$WAYLAND_DISPLAY" -a "$XDG_VTNR" = 1
	exec start-hyprland > /dev/null 2>&1
    end
end

if status is-interactive

    set -g fish_greeting
	
    alias clear="printf '\033[2J\033[3J\033[1;1H'"

    # Direnv + Zoxide
    command -v direnv &> /dev/null && direnv hook fish | source
    command -v zoxide &> /dev/null && zoxide init fish --cmd cd | source

    # Better ls
    command -v eza &> /dev/null && alias ls='eza --icons=auto'

    # Abbrs
    abbr gd 'git diff'
    abbr ga 'git add .'
    abbr gc 'git commit -am'
    abbr gl 'git log'
    abbr gs 'git status'
    abbr gst 'git stash'
    abbr gsp 'git stash pop'
    abbr gp 'git push'
    abbr gpl 'git pull'
    abbr gsw 'git switch'
    abbr gsm 'git switch main'
    abbr gb 'git branch'
    abbr gbd 'git branch -d'
    abbr gco 'git checkout'
    abbr gsh 'git show'

    abbr l 'ls'
    abbr ll 'ls -l'
    abbr la 'ls -a'
    abbr lla 'ls -la'

    # Ensure local bin is in PATH for this shell instance if UWSM hasn't loaded it yet
    fish_add_path /home/zenlytic/.local/bin

    # Initialize Oh My Posh for Fish
    oh-my-posh init fish --config ~/.config/oh-my-posh/my_custom_theme.omp.json | source

end
