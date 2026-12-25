# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function tfw --description 'Terraform workspace switcher'
    if test -z "$argv[1]"
        terraform workspace list
    else
        terraform workspace select $argv[1]
    end
end
