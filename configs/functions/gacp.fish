# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function gacp --description 'Quick git add, commit, push'
    if test (count $argv) -ne 1; or test -z "$argv[1]"
        echo "Usage: gacp \"commit message\"" >&2
        return 1
    end
    git add .
    and git commit -m "$argv[1]"
    and git push
end
