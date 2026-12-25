# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function __fish_command_not_found_handler --on-event fish_command_not_found --description 'Open .md/.txt in glow; offer an AI command suggestion'
    set -l cmd $argv[1]

    # 1. Readable .md/.txt file -> render in glow (if installed)
    if command -v glow >/dev/null 2>&1; and test -r "$cmd"; and string match -qr '\.(md|txt)$' "$cmd"
        glow "$cmd"
        return 0
    end

    # 2. Standard "unknown command" message
    echo "fish: Unknown command: $cmd" >&2

    # 3. Interactive AI "did you mean" suggestion. OPT-IN: it sends the
    #    mistyped command line to your AI provider, so it is off until you run
    #        set -U AI_CNF_ENABLE 1        (set -e -U AI_CNF_ENABLE to stop)
    #    Only when a backend is already cached (so a typo never triggers a
    #    full benchmark) and never inside scripts.
    if status is-interactive; and set -q AI_CNF_ENABLE; and not set -q AI_CNF_DISABLE; and functions -q __ai_dispatch; and test -f "$__ai_cache"
        # 3s cap: a typo must never stall the prompt waiting on the backend.
        set -l sugg (__ai_dispatch "An unknown shell command was entered: '$argv'. If this is a typo or there is a clearly intended command, output ONLY the corrected command line and nothing else. If unsure, output nothing." 3 2>/dev/null | string collect | string trim)
        if test -n "$sugg"
            set_color brblack; echo -n "  💡 did you mean: "
            set_color cyan; echo $sugg; set_color normal
        end
    end

    return 127
end
