# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Node/NPM Shortcuts
# ================================================================

if command -v npm >/dev/null 2>&1
    alias npd="npm install --save-dev"
    alias npg="npm install -g"
    alias npr="npm run"
end
