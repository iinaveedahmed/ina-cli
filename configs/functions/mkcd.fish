# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function mkcd --description 'Create a directory and cd into it'
    if test (count $argv) -ne 1; or test -z "$argv[1]"
        echo "Usage: mkcd <directory>" >&2
        return 1
    end
    mkdir -p -- $argv[1] && cd -- $argv[1]
end
