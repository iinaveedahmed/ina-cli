# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function ksession --description 'Save, restore, list, close and delete kitty sessions'
    set -l dir $HOME/.local/share/kitty/sessions
    set -l cmd $argv[1]
    set -l name $argv[2]

    switch "$cmd"
        case '' -h --help help
            echo "Usage: ksession <command> [name]"
            echo
            echo "  save <name>     save all kitty windows, tabs, splits, folders and running"
            echo "                  programs as a session (replaces one with the same name)"
            echo "  load [name]     restore a session; without a name, pick one from a list"
            echo "  list            list saved sessions"
            echo "  close [name]    close a session's windows; without a name, the current one"
            echo "  rm <name>       delete a saved session file"
            echo
            echo "Keys in kitty: F7 then s = save · F7 then r = restore · F7 then x = close"
            echo "Sessions live in $dir"
            test -n "$cmd"
            return
        case list ls
            set -l files $dir/*.kitty-session
            if test (count $files) -eq 0
                echo "ksession: no saved sessions (save one with: ksession save <name>)"
                return 0
            end
            for f in $files
                set -l tabs (string match -r '^new_tab' <$f | count)
                printf '%-20s %s tab(s)  saved %s\n' (path change-extension '' (path basename $f)) $tabs \
                    (command date -r $f '+%Y-%m-%d %H:%M')
            end
            return 0
        case rm delete
            if test -z "$name"
                echo "Usage: ksession rm <name>" >&2
                return 1
            end
            set -l f $dir/$name.kitty-session
            if not test -f $f
                echo "ksession: no session named '$name'" >&2
                return 1
            end
            command rm -- $f
            echo "ksession: deleted '$name'"
            return 0
        case save load restore close
            # handled below; these need a running kitty
        case '*'
            echo "ksession: unknown command '$cmd' (see: ksession --help)" >&2
            return 1
    end

    if not set -q KITTY_WINDOW_ID
        echo "ksession: run this inside a kitty window" >&2
        return 1
    end

    switch $cmd
        case save
            if test -z "$name"; or string match -q '*/*' -- $name
                echo "Usage: ksession save <name>   (a plain name, no slashes)" >&2
                return 1
            end
            set -l f $dir/$name.kitty-session
            command mkdir -p $dir
            kitten @ action save_as_session --save-only --use-foreground-process $f
            or return 1
            if not test -f $f
                echo "ksession: kitty did not write $f" >&2
                return 1
            end
            # This window is busy running `ksession save` right now; don't save
            # that as its program, or restoring would run it again.
            set -l lines (string replace -r \
                '(kitty-unserialize-data=\{"id": '$KITTY_WINDOW_ID'), "cmd_at_shell_startup": "(?:[^"\\\\]|\\\\.)*"' \
                '$1' <$f)
            printf '%s\n' $lines >$f
            echo "ksession: saved '$name' ("(string match -r '^new_tab' <$f | count)" tab(s))"
        case load restore
            if test -z "$name"
                kitten @ action goto_session $dir
                return
            end
            set -l f $dir/$name.kitty-session
            if not test -f $f
                echo "ksession: no session named '$name' (see: ksession list)" >&2
                return 1
            end
            kitten @ action goto_session $f
        case close
            if test -z "$name"
                kitten @ action close_session .
            else if test -f $dir/$name.kitty-session
                kitten @ action close_session $dir/$name.kitty-session
            else
                kitten @ action close_session $name
            end
    end
end
