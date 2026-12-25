# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function drmall --description 'Remove all Docker containers'
    docker rm (docker ps -aq) 2>/dev/null || echo "No containers to remove"
end
