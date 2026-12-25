# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# SSH Aliases
# ================================================================

alias ssh-add-all="ssh-add (__ina_ssh_keys)"
alias ssh-list="ssh-add -l"
alias ssh-clear="ssh-add -D"
alias ssh-restart='rm -f ~/.ssh/agent.env; and start_agent; and echo "✓ SSH agent restarted"'
