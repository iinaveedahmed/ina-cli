# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# AWS CLI Shortcuts
# ================================================================

if command -v aws >/dev/null 2>&1
    alias awswho="aws sts get-caller-identity"
end
