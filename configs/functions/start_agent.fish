# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function start_agent --description 'Start an ssh-agent for ina-cli and load your keys'
    eval (ssh-agent -c) >/dev/null
    echo "setenv SSH_AUTH_SOCK $SSH_AUTH_SOCK;" >$SSH_ENV
    echo "setenv SSH_AGENT_PID $SSH_AGENT_PID;" >>$SSH_ENV
    chmod 600 $SSH_ENV
    __ina_ssh_add_keys
end
