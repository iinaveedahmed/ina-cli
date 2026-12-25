# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function fish_user_key_bindings --description 'Custom key bindings (AI helpers)'
    # fzf: Ctrl+R history, Ctrl+T files, Alt+C cd. Newer fzf ships its own
    # fish integration; older distro packages ship fzf_key_bindings.
    if functions -q fzf_key_bindings
        fzf_key_bindings
    else if command -v fzf >/dev/null 2>&1; and fzf --fish >/dev/null 2>&1
        fzf --fish | source
    end

    # AI integrations (conf.d/ai.fish; skipped if the AI component isn't installed).
    #   Ctrl+Insert : rewrite the current prompt (natural language) as a command
    #   Ctrl+G      : on an empty prompt, suggest a fix for the last failed command
    #                 (on a non-empty prompt it cancels the line, like a normal Ctrl+G)
    if functions -q _ai_inline_command
        bind ctrl-insert _ai_inline_command
        bind ctrl-g _ai_fix
    end
end
