# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# Enhanced which command that shows aliases, functions, and executables
function which --description 'Show what a command is: alias, function, builtin or executable'
    if test (count $argv) -eq 0
        echo "Usage: which command [command...]"
        return 1
    end

    for cmd in $argv
        set -l type_output (type -a $cmd 2>/dev/null)

        if test -z "$type_output"
            echo "$cmd: not found" >&2
            continue
        end

        # Parse type output
        set -l first_line (echo $type_output | head -n 1)

        if string match -q "*is a function*" $first_line
            # It's a function - show source file and definition with syntax highlighting
            set -l func_file (functions --details $cmd)

            # Show source file if available
            if test -n "$func_file" -a "$func_file" != "-"
                set_color yellow
                echo "$func_file"
                set_color normal
            else
                # Try to find where it's defined by checking the function output
                set -l func_def (functions $cmd)
                if string match -q "*Defined via*source*" $func_def
                    set_color yellow
                    echo "(defined via source, check ~/.config/fish/config.fish)"
                    set_color normal
                end
            end

            # Get function body without metadata/comments
            set -l func_body (functions $cmd | string match -rv '^# ')

            if type -q bat
                echo $func_body | bat --language=fish --style=plain --paging=never --color=always
            else
                echo $func_body | fish_indent --ansi
            end

        else if string match -q "*is /*" $first_line
            # It's an executable - show the path
            set -l exe_path (string replace -r "^$cmd is " "" $first_line)
            set_color blue
            echo "$exe_path"
            set_color normal

        else
            # Fallback - just show type output
            echo $type_output
        end

        # Show all other locations if multiple exist
        set -l all_lines (echo $type_output | tail -n +2)
        if test -n "$all_lines"
            echo $all_lines | while read -l line
                if string match -q "*is /*" $line
                    set -l path (string replace -r "^$cmd is " "" $line)
                    echo "  also: $path"
                end
            end
        end
    end
end
