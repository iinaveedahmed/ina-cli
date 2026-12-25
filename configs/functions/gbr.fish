# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function gbr --description 'Interactive git branch switcher (fzf)'
    if contains -- -h $argv; or contains -- --help $argv
        echo "Usage: gbr"
        echo
        echo "Pick a branch in fzf: local branches (most recent first), then remote branches"
        echo "that have no local copy yet. The preview shows the branch's recent history."
        echo
        echo "Shortcuts:"
        echo "  Up/Down, Ctrl-J/K     move between branches"
        echo "  type                  filter by name or last commit subject"
        echo "  Enter                 switch to the branch (a remote one gets a local tracking branch)"
        echo "  Ctrl-N                create a new branch named after what you typed, and switch to it"
        echo "  Alt-D                 delete the local branch (only if fully merged: git branch -d)"
        echo "  Ctrl-/                cycle preview: right / bottom / hidden"
        echo "  Shift-Up/Down         scroll preview by line"
        echo "  Ctrl-F / Ctrl-B       scroll preview by page"
        echo "  Esc / Ctrl-C          quit"
        return 0
    end

    if not command -v fzf >/dev/null 2>&1
        echo "gbr: fzf is not installed" >&2
        return 1
    end
    command git rev-parse --git-dir >/dev/null 2>&1
    or begin
        echo "gbr: not inside a git repository" >&2
        return 1
    end

    # fzf runs bindings through `sh -c`; reloads re-source this file to rebuild the list.
    set -l self (functions --details gbr)
    set -l q_self "'"(string replace -a "'" "'\\''" -- $self)"'"
    set -l list_cmd "fish --no-config -c 'source '$q_self'; __gbr_list'"

    set -l out (__gbr_list | fzf --ansi --no-sort --delimiter \t \
        --with-shell 'sh -c' --prompt 'gbr> ' --print-query --expect ctrl-n \
        --header 'Enter switch · Ctrl-N new from query · Alt-D delete merged · gbr --help' \
        --preview 'git log --graph --oneline --decorate --color=always -40 {2}' \
        --preview-window 'right,55%,border-left' \
        --bind "alt-d:execute(git branch -d {2} </dev/null 2>&1 | head -3; sleep 1)+reload($list_cmd)" \
        --bind "ctrl-/:change-preview-window(bottom,50%,border-top|hidden|)" \
        --bind "ctrl-f:preview-page-down,ctrl-b:preview-page-up")
    # fzf exits 1 when nothing matches; that's still valid for Ctrl-N.
    test (count $out) -ge 2; or return 0

    set -l query $out[1]
    set -l key $out[2]
    if test "$key" = ctrl-n
        if test -z "$query"
            echo "gbr: type the new branch name first, then press Ctrl-N" >&2
            return 1
        end
        command git switch -c $query
        return
    end

    set -l line $out[3]
    test -n "$line"; or return 0
    set -l fields (string split \t -- $line)
    set -l name $fields[2]
    if test "$fields[3]" = remote
        # origin/feature -> local "feature" tracking the remote
        command git switch --track $name
    else
        command git switch $name
    end
end

# One branch per line: marker \t name \t kind \t age \t subject. Remote branches
# that already have a local copy are skipped.
function __gbr_list
    set -l locals (command git for-each-ref --format='%(refname:short)' refs/heads)
    command git for-each-ref --sort=-committerdate \
        --format='%(if)%(HEAD)%(then)*%(else) %(end)%09%(refname:short)%09local%09%(color:green)%(committerdate:relative)%(color:reset)%09%(subject)' \
        refs/heads
    for line in (command git for-each-ref --sort=-committerdate \
            --format='%(refname:short)%09%(refname:lstrip=3)%09%(color:green)%(committerdate:relative)%(color:reset)%09%(subject)' \
            refs/remotes)
        set -l f (string split \t -- $line)
        # skip origin/HEAD (short name is just "origin") and remotes we have locally
        test -n "$f[2]"; or continue
        test "$f[2]" = HEAD; and continue
        contains -- $f[2] $locals; and continue
        printf ' \t%s\tremote\t%s\t%s\n' $f[1] $f[3] $f[4]
    end
end
