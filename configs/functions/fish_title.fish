# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function fish_title --description 'Set terminal title with Nerd Font icons'
    set -l title ""

    # Check if we're in SSH session
    if set -q SSH_CONNECTION; or set -q SSH_TTY
        # Show hostname for remote sessions (Nerd Font server icon)
        set title "󰒋 "(hostname)
    else if git rev-parse --is-inside-work-tree >/dev/null 2>&1
        # We're in a git repository, show project icon and repo name (Nerd Font git branch)
        set -l repo_name (basename (git rev-parse --show-toplevel))
        set title " $repo_name"
    else
        # Show current directory name (Nerd Font folder icon)
        set title " "(basename (pwd))
    end

    # Return the title (Fish will handle the escape codes)
    echo $title
end
