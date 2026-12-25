# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# PHP & Composer Shortcuts
# ================================================================

if command -v php >/dev/null 2>&1
    alias phpunit="./vendor/bin/phpunit"
    alias art="php artisan"
    alias artisan="php artisan"
end
