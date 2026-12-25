# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function awsp --description 'AWS profile switcher'
    if test -z "$argv[1]"
        echo "Current profile: "(set -q AWS_PROFILE && echo $AWS_PROFILE || echo "default")
        echo "Available profiles:"
        aws configure list-profiles
    else
        set -gx AWS_PROFILE $argv[1]
        echo "✓ Switched to profile: $argv[1]"
    end
end
