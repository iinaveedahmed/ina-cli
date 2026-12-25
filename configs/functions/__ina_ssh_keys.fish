# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# Private keys to load into the agent (used by start_agent and ssh-add-all):
# the names in $INA_SSH_KEYS (files under ~/.ssh, set in
# ~/.config/ina-cli/local.fish), or else every key that has a matching .pub.
function __ina_ssh_keys --description 'List the SSH private keys ina-cli loads'
    if set -q INA_SSH_KEYS
        for k in $INA_SSH_KEYS
            test -f ~/.ssh/$k; and echo ~/.ssh/$k
        end
        return 0
    end
    for pub in ~/.ssh/*.pub
        set -l key (string replace -r '\.pub$' '' -- $pub)
        test -f $key; and echo $key
    end
    return 0
end
