# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function ssh --description 'ssh wrapper: forces TERM=xterm-256color for remote compatibility'
    set -lx TERM xterm-256color
    command ssh $argv
end
