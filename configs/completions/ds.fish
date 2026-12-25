# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# Completions for ds function
complete -c ds -f

function __ds_services
    set -l d $HOME/dockered
    set -q INA_DOCKERED_DIR; and set d $INA_DOCKERED_DIR
    for dir in $d/*/
        basename $dir
    end
end

# First argument: services, ps, or -s
complete -c ds -n 'test (count (commandline -opc)) -eq 1' \
    -a '(__ds_services)'
complete -c ds -n 'test (count (commandline -opc)) -eq 1' -a 'ps' -d 'List services'
complete -c ds -n 'test (count (commandline -opc)) -eq 1' -a '-s' -d 'Stop all services'

# Subsequent arguments: more services or -s flag
complete -c ds -n 'test (count (commandline -opc)) -ge 2; and not contains -- ps (commandline -opc)' \
    -a '(__ds_services)'
complete -c ds -n 'test (count (commandline -opc)) -ge 2; and not contains -- -s (commandline -opc); and not contains -- ps (commandline -opc)' \
    -a '-s' -d 'Stop services'
