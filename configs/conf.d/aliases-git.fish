# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Git Shortcuts
# ================================================================

if command -v git >/dev/null 2>&1
    alias g="git"
    alias gs="git status"
    alias gc="git commit -m"
    alias gup="git pull --rebase --autostash"
    alias gl="git log --oneline --graph --all -20"
end
