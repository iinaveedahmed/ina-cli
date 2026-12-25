# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function gcnb --description 'Create and checkout git branch'
    if test (count $argv) -ne 1; or test -z "$argv[1]"
        echo "Usage: gcnb <branch-name>" >&2
        return 1
    end
    git checkout -b $argv[1]
    and git push -u origin $argv[1]
end
