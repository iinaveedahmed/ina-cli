# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Bitwarden CLI session
# ================================================================
# Reuse the session saved by `bwu` so bw stays unlocked across shells.
if status is-interactive; and not set -q BW_SESSION
    and command -v bw >/dev/null 2>&1; and command -v secret-tool >/dev/null 2>&1
    set -l _bw_session (secret-tool lookup service bw-session 2>/dev/null)
    test -n "$_bw_session"; and set -gx BW_SESSION $_bw_session
end
