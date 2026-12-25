# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Terraform Shortcuts
# ================================================================

if command -v terraprism >/dev/null 2>&1
    alias tf="terraprism"
    alias tfplan="terraprism plan -lock=false"
    complete -c terraprism -w terraform
    complete -c terraprism -n "__fish_use_subcommand" -a history -d "View and manage plan/apply history"
    complete -c terraprism -n "__fish_use_subcommand" -a upgrade -d "Upgrade terraprism to latest release"
else if command -v terraform >/dev/null 2>&1
    alias tf="terraform"
    alias tfplan="terraform plan --lock=false"
end

