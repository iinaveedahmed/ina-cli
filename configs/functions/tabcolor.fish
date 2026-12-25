# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function tabcolor --description 'Color the current kitty tab (random if no color given; "reset" to clear)'
    # Needs kitty remote control (allow_remote_control yes in kitty.conf).
    if not set -q KITTY_WINDOW_ID; and not set -q KITTY_LISTEN_ON
        echo "tabcolor: not running inside kitty" >&2
        return 1
    end

    # -m/--match TAB_MATCH: target another tab (default: the tab we run in).
    # Used by the Ctrl+Alt+] binding, which runs in a background process and
    # therefore has no tab of its own.
    set -l match
    if contains -- "$argv[1]" -m --match
        if test -z "$argv[2]"
            echo "tabcolor: $argv[1] needs a tab match expression" >&2
            return 1
        end
        set match --match $argv[2]
        set -e argv[1 2]
    end

    set -l color $argv[1]
    switch "$color"
        case reset none
            kitten @ set-tab-color $match \
                active_bg=NONE inactive_bg=NONE active_fg=NONE inactive_fg=NONE
            return
        case ''
            # No color given: pick a random accent from the theme palette.
            set -l palette \
                '#f38ba8' '#fab387' '#f9e2af' '#a6e3a1' \
                '#94e2d5' '#89b4fa' '#b4befe' '#cba6f7'
            set color $palette[(random 1 (count $palette))]
    end

    # Same bg on active/inactive keeps the tab identifiable either way;
    # dark fg stays readable on all palette accents.
    kitten @ set-tab-color $match \
        active_bg=$color inactive_bg=$color \
        active_fg='#11111b' inactive_fg='#1e1e2e'
end
