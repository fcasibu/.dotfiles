fish_add_path --path "$HOME/.local/bin"

if not set -q EDITOR; and command -q nvim
    set -gx EDITOR nvim
    set -gx VISUAL nvim
end

status is-interactive; or return

if test -r "$HOME/.secrets"
    source "$HOME/.secrets"
end

set -g fish_greeting
set -g fish_transient_prompt 1

fish_vi_key_bindings

if command -q eza
    alias ls 'eza --icons'
    abbr --add tree 'eza --tree --icons'
end

abbr --add a 'ls -A'
abbr --add l 'ls -lahF'
abbr --add ll 'ls -lhF'
abbr --add la 'ls -lAhF'

if command -q nvim
    abbr --add nv nvim
    abbr --add v nvim
    abbr --add vim nvim
end

if command -q bat
    abbr --add cat bat
end

abbr --add grep 'grep --color=auto'
abbr --add g git
abbr --add gst 'git status'
abbr --add gp 'git push'
abbr --add gl 'git pull'
abbr --add gc 'git commit'
abbr --add gca 'git commit --amend'
abbr --add gco 'git checkout'
abbr --add gb 'git branch'
abbr --add gd 'git diff'
abbr --add grb 'git rebase'

if command -q zoxide
    zoxide init fish | source
end

if command -q fzf
    if functions -q fzf_key_bindings
        fzf_key_bindings
    else
        fzf --fish | source
    end
end

if command -q starship
    starship init fish | source
end
