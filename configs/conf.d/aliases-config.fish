# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Config Management Aliases
# ================================================================

alias fishconf="code ~/.config/fish/config.fish"
alias kittyconf="code ~/.config/kitty/kitty.conf"
alias starshipconf="code ~/.config/starship.toml"
# Fully restart the shell so config.fish AND conf.d/*.fish re-run
# (sourcing config.fish alone does NOT reload conf.d, so PATH/env edits are missed)
alias reload="exec fish"
