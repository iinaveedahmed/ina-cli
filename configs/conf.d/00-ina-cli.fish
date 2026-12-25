# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# ina-cli bootstrap: repo location + your personal overrides
# ================================================================
# env.fish is written by the installer (sets INA_CLI_DIR).
# local.fish is YOURS: aliases, SSH key names, extra PATH entries. ina-cli
# never overwrites it. It loads early (after 00-environment) so variables it
# sets, like INA_SSH_KEYS, are seen by the rest of conf.d. To override an
# ina-cli alias, use a late file such as ~/.config/fish/conf.d/zz-mine.fish.

set -l ina_home $HOME/.config/ina-cli
test -f $ina_home/env.fish; and source $ina_home/env.fish
set -q INA_CLI_DIR; or set -gx INA_CLI_DIR $HOME/.local/share/ina-cli
test -f $ina_home/local.fish; and source $ina_home/local.fish

# Starship prompt, when installed (config: ~/.config/starship.toml).
if status is-interactive; and command -v starship >/dev/null 2>&1
    starship init fish | source
end
