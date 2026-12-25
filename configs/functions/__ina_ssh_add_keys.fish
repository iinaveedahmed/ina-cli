# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function __ina_ssh_add_keys --description 'Add your SSH keys (INA_SSH_KEYS or every ~/.ssh key with a .pub) to the agent'
    for key in (__ina_ssh_keys)
        test -f $key; and ssh-add $key >/dev/null 2>&1
    end
end
