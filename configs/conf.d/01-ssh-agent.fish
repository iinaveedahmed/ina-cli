# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# SSH agent (optional "SSH agent" component of the installer)
# ================================================================
# Interactive shells only. If an agent is already reachable (macOS Keychain,
# gnome-keyring, systemd ssh-agent.socket, `ssh -A` forwarding) it is reused
# and only gets your keys when it has none. Otherwise ina-cli starts its own
# agent and remembers it in ~/.ssh/agent.env for the next shell.
# Which keys: INA_SSH_KEYS (set it in ~/.config/ina-cli/local.fish), else
# every ~/.ssh key that has a matching .pub.

set -gx SSH_ENV "$HOME/.ssh/agent.env"

function __ina_ssh_agent_init --description 'Reuse or start an ssh-agent and load your keys'
    # No ~/.ssh yet (fresh account): nothing to load.
    test -d ~/.ssh; or return

    # 1. Reuse a running agent. ssh-add -l: 0 = has keys, 1 = empty, 2 = no agent.
    if set -q SSH_AUTH_SOCK; and test -n "$SSH_AUTH_SOCK"
        ssh-add -l >/dev/null 2>&1
        switch $status
            case 0
                return
            case 1
                __ina_ssh_add_keys
                return
        end
    end

    # 2. Our own agent from an earlier shell.
    if test -f $SSH_ENV
        source $SSH_ENV >/dev/null
        # A corrupt env file can leave the PID empty or non-numeric.
        if string match -qr '^[0-9]+$' -- "$SSH_AGENT_PID"
            and command ps -p $SSH_AGENT_PID >/dev/null 2>&1
            return
        end
    end

    # 3. Start one.
    start_agent >/dev/null 2>&1
end

status is-interactive; and __ina_ssh_agent_init
