# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function gdiff --description 'Interactive git diff browser (fzf + delta)'
    if contains -- -h $argv; or contains -- --help $argv
        echo "Usage: gdiff [git-diff-args...]"
        echo
        echo "Browse changed files in fzf with a live diff preview (via delta if installed)."
        echo "Arguments are passed straight to 'git diff'."
        echo
        echo "Examples:"
        echo "  gdiff                 unstaged changes"
        echo "  gdiff --staged        staged changes"
        echo "  gdiff main            working tree vs main"
        echo "  gdiff HEAD~3          last 3 commits + working tree"
        echo "  gdiff main...feature  what feature adds since branching from main"
        echo
        echo "Shortcuts:"
        echo "  Up/Down, Ctrl-J/K     move between files"
        echo "  Tab / Shift-Tab       select/deselect file (multi-select)"
        echo "  Ctrl-A                toggle select all"
        echo "  Enter                 open selected file(s) in \$EDITOR"
        echo "  Ctrl-S                stage selected file(s)   (git add)"
        echo "  Alt-S                 unstage selected file(s) (git restore --staged)"
        echo "  Alt-D                 view full diff of selected file(s) in a pager"
        echo "  Ctrl-/                cycle preview: right / bottom / hidden"
        echo "  Shift-Up/Down         scroll preview by line"
        echo "  Ctrl-F / Ctrl-B       scroll preview by page"
        echo "  Ctrl-R                reload file list"
        echo "  Esc / Ctrl-C          quit"
        return 0
    end

    if not command -v fzf >/dev/null 2>&1
        echo "gdiff: fzf is not installed" >&2
        return 1
    end

    set -l root (command git rev-parse --show-toplevel 2>/dev/null)
    or begin
        echo "gdiff: not inside a git repository" >&2
        return 1
    end

    # fzf runs bindings through `sh -c`, so quote everything POSIX-style.
    set -l q_root "'"(string replace -a "'" "'\\''" -- $root)"'"
    set -l q_args
    for a in $argv
        set -a q_args "'"(string replace -a "'" "'\\''" -- $a)"'"
    end
    set -l git "git -C $q_root"
    set -l list_cmd "$git diff --name-only $q_args"

    set -l preview_cmd "$git diff --color=always $q_args -- {}"
    set -l pager_cmd "$git diff --color=always $q_args -- {+} | less -R"
    if command -v delta >/dev/null 2>&1
        set preview_cmd "$preview_cmd | delta --paging=never --width=\$FZF_PREVIEW_COLUMNS"
        set pager_cmd "$git diff --color=always $q_args -- {+} | delta --paging=always"
    end

    set -l files (command git -C $root diff --name-only $argv)
    or return 1
    if test (count $files) -eq 0
        echo "gdiff: no changes"
        return 0
    end

    set -l selected (printf '%s\n' $files | fzf --multi --ansi --with-shell 'sh -c' \
        --prompt 'gdiff> ' \
        --header 'Enter edit · Ctrl-S stage · Alt-S unstage · Alt-D pager · Ctrl-/ preview · gdiff --help' \
        --preview $preview_cmd \
        --preview-window 'right,65%,border-left' \
        --bind "ctrl-a:toggle-all" \
        --bind "ctrl-s:execute-silent($git add -- {+})+deselect-all+reload($list_cmd)" \
        --bind "alt-s:execute-silent($git restore --staged -- {+})+deselect-all+reload($list_cmd)" \
        --bind "alt-d:execute($pager_cmd)" \
        --bind "ctrl-r:reload($list_cmd)" \
        --bind "ctrl-/:change-preview-window(bottom,60%,border-top|hidden|)" \
        --bind "ctrl-f:preview-page-down,ctrl-b:preview-page-up")
    or return 0

    set -l editor $VISUAL
    test -n "$editor"; or set editor $EDITOR
    test -n "$editor"; or set editor vi
    # $editor may carry flags (e.g. "code --wait"), so split it into words.
    set -l editor_cmd (string split ' ' -- $editor)
    $editor_cmd $root/$selected
end
