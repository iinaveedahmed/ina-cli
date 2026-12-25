# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# Unlock the Bitwarden CLI once and keep the session key in the system keyring
# (KWallet via Secret Service, unlocked at login). conf.d/bitwarden.fish loads it
# into every new shell, so the vault stays unlocked until `bwu --forget`.
function bwu --description 'Unlock Bitwarden CLI once and remember the session in the keyring'
    if not type -q bw
        echo "bwu: bw (bitwarden-cli) is not installed" >&2
        return 1
    end

    if test "$argv[1]" = --forget
        type -q secret-tool; and secret-tool clear service bw-session 2>/dev/null
        set -e BW_SESSION
        bw lock >/dev/null 2>&1
        echo "Bitwarden locked and session removed from the keyring"
        return 0
    end

    set -l state (bw status 2>/dev/null | string match -rg '"status":"([a-z]+)"')
    switch "$state"
        case unauthenticated
            echo "bwu: not logged in — run: bw login" >&2
            return 1
        case unlocked
            # Already usable; make sure the keyring has this session too.
            _bwu_store "$BW_SESSION"
            echo "Bitwarden already unlocked"
            return 0
    end

    set -l session (bw unlock --raw)
    or return 1
    if test -z "$session"
        echo "bwu: unlock returned no session key" >&2
        return 1
    end
    set -gx BW_SESSION $session
    _bwu_store $session
    echo "Bitwarden unlocked; new shells will reuse this session"
end

function _bwu_store --description 'Save a Bitwarden session key in the keyring'
    test -n "$argv[1]"; or return 0
    if not type -q secret-tool
        echo "bwu: secret-tool not found — session only lasts for this shell" >&2
        return 1
    end
    printf '%s' $argv[1] | secret-tool store --label='Bitwarden CLI session' service bw-session
end
