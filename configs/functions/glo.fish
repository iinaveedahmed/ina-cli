# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function glo --description 'Interactive git log browser (fzf + delta)'
    if contains -- -h $argv; or contains -- --help $argv
        echo "Usage: glo [git-log-args...] [-- paths...]"
        echo
        echo "Browse commits in fzf with a live preview of each commit (via delta if installed)."
        echo "Arguments are passed straight to 'git log'. Enter prints the selected hash(es),"
        echo "so glo composes with other commands, e.g. git cherry-pick (glo)."
        echo
        echo "Examples:"
        echo "  glo                      all commits on the current branch"
        echo "  glo --all                commits on every branch"
        echo "  glo main..feature        commits on feature not yet in main"
        echo "  glo --author=alice       filter by author"
        echo "  glo -- configs/          commits touching a path (preview limited to it)"
        echo
        echo "Shortcuts:"
        echo "  Up/Down, Ctrl-J/K     move between commits"
        echo "  Tab / Shift-Tab       select/deselect commit (multi-select)"
        echo "  Enter                 print selected hash(es) and quit"
        echo "  Ctrl-O                open full commit(s) in a pager"
        echo "  Ctrl-Y                copy selected hash(es) to the clipboard"
        echo "  Alt-S                 preview: files changed (stat)"
        echo "  Alt-P                 preview: full patch (default)"
        echo "  Ctrl-/                cycle preview: right / bottom / hidden"
        echo "  Shift-Up/Down         scroll preview by line"
        echo "  Ctrl-F / Ctrl-B       scroll preview by page"
        echo "  Esc / Ctrl-C          quit"
        return 0
    end

    if not command -v fzf >/dev/null 2>&1
        echo "glo: fzf is not installed" >&2
        return 1
    end

    set -l root (command git rev-parse --show-toplevel 2>/dev/null)
    or begin
        echo "glo: not inside a git repository" >&2
        return 1
    end

    # Paths after `--` also limit what the preview shows.
    set -l paths
    set -l sep (contains -i -- -- $argv)
    and set paths $argv[(math $sep + 1)..-1]

    # fzf runs bindings through `sh -c`, so quote everything POSIX-style.
    set -l q_root "'"(string replace -a "'" "'\\''" -- $root)"'"
    set -l q_paths
    for p in $paths
        set -a q_paths "'"(string replace -a "'" "'\\''" -- $p)"'"
    end
    set -l git "git -C $q_root"
    set -l limit
    test (count $q_paths) -gt 0; and set limit "-- $q_paths"

    set -l patch_cmd "$git show --color=always {1} $limit"
    set -l stat_cmd "$git show --color=always --stat --format=fuller {1} $limit"
    set -l pager_cmd "$git show --color=always {+1} $limit | less -R"
    if command -v delta >/dev/null 2>&1
        set patch_cmd "$patch_cmd | delta --paging=never --width=\$FZF_PREVIEW_COLUMNS"
        set pager_cmd "$git show --color=always {+1} $limit | delta --paging=always"
    end

    set -l copy_bind
    for c in wl-copy 'xclip -selection clipboard' 'xsel --clipboard --input' pbcopy
        if command -v (string split ' ' -- $c)[1] >/dev/null 2>&1
            set copy_bind --bind "ctrl-y:execute-silent(printf '%s\n' {+1} | $c)"
            break
        end
    end

    set -l format '%C(yellow)%h%C(reset) %C(green)%ad%C(reset) %s %C(blue)<%an>%C(reset)%C(auto)%d%C(reset)'
    set -l selected (command git -C $root log --color=always --date=short --format=$format $argv \
        | fzf --multi --ansi --no-sort --with-shell 'sh -c' \
        --prompt 'glo> ' \
        --header 'Enter print hash · Ctrl-O pager · Ctrl-Y copy · Alt-S/P stat/patch · glo --help' \
        --preview $patch_cmd \
        --preview-window 'right,60%,border-left' \
        --bind "ctrl-o:execute($pager_cmd)" \
        --bind "alt-s:change-preview($stat_cmd)" \
        --bind "alt-p:change-preview($patch_cmd)" \
        --bind "ctrl-/:change-preview-window(bottom,60%,border-top|hidden|)" \
        --bind "ctrl-f:preview-page-down,ctrl-b:preview-page-up" \
        $copy_bind)
    or return 0

    for line in $selected
        string split -f1 ' ' -- $line
    end
end
