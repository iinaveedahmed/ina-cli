# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function port --description 'Check what is running on a port'
    if test -z "$argv[1]"
        echo "Usage: port <port-number>"
    else
        lsof -i :$argv[1]
    end
end
