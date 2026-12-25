# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function gcom --description 'Git commit with conventional commits (or --ai to draft the message)'
    switch "$argv[1]"
        case -h --help
            echo "Usage: gcom <type> <message...>"
            echo "       gcom --ai [type]"
            echo
            echo "  gcom feat add login page    commits \"feat: add login page\""
            echo "  gcom --ai                   AI drafts a Conventional Commit message from the"
            echo "                              staged diff, then asks before committing"
            echo "  gcom --ai fix               same, but the message must use type \"fix\""
            echo
            echo "With --ai you choose: y commit · e edit in \$EDITOR first · r regenerate · N cancel"
            return 0
        case --ai
            __gcom_ai $argv[2]
            return
    end

    if test (count $argv) -lt 2
        echo "Usage: gcom <type> <message...>   (or: gcom --ai, gcom --help)" >&2
        return 1
    end
    set type $argv[1]
    set -e argv[1]
    git commit -m "$type: $argv"
end

function __gcom_ai --argument-names type_hint
    if not functions -q __ai_dispatch
        echo "gcom: AI helpers not loaded (conf.d/ai.fish)" >&2
        return 1
    end
    command git rev-parse --git-dir >/dev/null 2>&1
    or begin
        echo "gcom: not inside a git repository" >&2
        return 1
    end
    if command git diff --cached --quiet
        echo "gcom: nothing staged — git add the changes to commit first" >&2
        return 1
    end

    # Cap the diff so large changes stay within the model's prompt budget.
    set -l max 12000
    set -l diff (command git diff --cached --no-color --no-ext-diff | string collect)
    set -l note
    if test (string length -- "$diff") -gt $max
        set diff (string sub -l $max -- "$diff")
        set note "(diff truncated to $max characters; rely on the file summary for the rest)"
    end
    set -l stat (command git diff --cached --stat --no-color | string collect)
    set -l subjects (command git log -5 --format='%s' 2>/dev/null | string collect)

    set -l type_rule "Pick the type that fits best: feat, fix, docs, style, refactor, perf, test, chore."
    test -n "$type_hint"; and set type_rule "The type MUST be \"$type_hint\"."

    set -l prompt "Write a git commit message for the staged changes below.

Rules:
- Conventional Commits subject: <type>(<scope>): <summary>
- $type_rule
- Scope is the affected area, one short lowercase word. Summary in imperative mood, no trailing period, whole subject at most 72 characters.
- Then a blank line and a body of 1-4 short lines explaining WHY the change was made, not a list of what changed.
- Output ONLY the commit message: no code fences, no quotes, no commentary.

Recent subjects in this repo (match their style):
$subjects

Files changed:
$stat

Diff $note:
$diff"

    set -l tmp (command mktemp)
    while true
        echo "gcom: drafting commit message…" >&2
        set -l msg (__ai_dispatch "$prompt" | string collect)
        if test -z "$msg"
            command rm -f $tmp
            return 1
        end
        # Drop code fences and surrounding blank lines models sometimes add.
        set msg (string split \n -- $msg | string match -rv '^\s*```' | string collect | string trim | string split \n)
        printf '%s\n' $msg >$tmp

        echo
        set_color --bold; printf '%s\n' $msg[1]; set_color normal
        printf '%s\n' $msg[2..-1]
        echo
        read -l -P 'Commit with this message? y = commit, e = edit, r = regenerate [y/e/r/N] ' answer
        switch (string lower -- "$answer")
            case y yes
                command git commit -F $tmp
                set -l st $status
                command rm -f $tmp
                return $st
            case e edit
                command git commit -e -F $tmp
                set -l st $status
                command rm -f $tmp
                return $st
            case r regenerate
                continue
            case '*'
                echo "gcom: cancelled, nothing committed"
                command rm -f $tmp
                return 1
        end
    end
end
