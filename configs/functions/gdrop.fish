# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function gdrop --description 'Drop uncommitted git changes (all, or by file/path/wildcard) after confirming'
    set -l dry_run 0
    set -l specs
    for a in $argv
        switch $a
            case -h --help
                echo "Usage: gdrop [-n|--dry-run] [file|path|'wildcard'...]"
                echo
                echo "Discard uncommitted changes: staged and unstaged edits are reverted to HEAD,"
                echo "and untracked files are deleted (ignored files are kept). Shows the affected"
                echo "files, then asks what to do:"
                echo "  s   stash the changes instead (recoverable with: git stash pop --index)"
                echo "  y   drop them permanently (cannot be undone)"
                echo "  N   abort, the default"
                echo
                echo "With no arguments, drops ALL changes in the repository. Otherwise only files"
                echo "matching the given files, directories and wildcards (any mix) are dropped."
                echo "Quote wildcards so git matches them, including deleted files and subfolders."
                echo
                echo "Examples:"
                echo "  gdrop                     everything in the repo"
                echo "  gdrop README.md           one file"
                echo "  gdrop src/                everything under src/"
                echo "  gdrop '*.log'             every .log file, in any folder"
                echo "  gdrop src/ '*.md' a.txt   mix of paths, wildcards and files"
                echo "  gdrop -n src/             preview only, drop nothing"
                echo
                echo "Options:"
                echo "  -n, --dry-run   show what would be dropped, then exit"
                echo "  -h, --help      show this help"
                return 0
            case -n --dry-run
                set dry_run 1
            case '*'
                set -a specs $a
        end
    end

    command git rev-parse --show-toplevel >/dev/null 2>&1
    or begin
        echo "gdrop: not inside a git repository" >&2
        return 1
    end
    command git rev-parse --verify -q HEAD >/dev/null
    or begin
        echo "gdrop: repository has no commits yet" >&2
        return 1
    end

    # ':/' is the repo root, so "no arguments" means the whole repo even from a subfolder.
    test (count $specs) -eq 0; and set specs ':/'

    set -l listing (command git -c color.status=always status --short --untracked-files=all -- $specs)
    if test (count $listing) -eq 0
        echo "gdrop: nothing to drop"
        return 0
    end

    if test "$specs" = ':/'
        echo "Uncommitted changes in the whole repository:"
    else
        echo "Uncommitted changes matching: $specs"
    end
    printf '  %s\n' $listing
    set -l untracked (string match -r -- '^\?\? ' (command git status --short --untracked-files=all -- $specs))
    echo
    set_color --bold red
    echo "WARNING: "(count $listing)" file(s) will be reset to HEAD, including "(count $untracked)" untracked file(s) that will be DELETED."
    echo "This cannot be undone. Choose s to stash them instead."
    set_color normal

    if test $dry_run -eq 1
        echo "(dry run: nothing dropped)"
        return 0
    end

    read -l -P 'Drop these changes? s = stash, y = drop permanently [s/y/N] ' answer
    switch (string lower -- "$answer")
        case s stash
            command git stash push -q --include-untracked -m "gdrop: $specs" -- $specs
            or return 1
            echo "gdrop: stashed "(count $listing)" file(s) as stash@{0}; restore with: git stash pop --index"
            return 0
        case y yes
            # fall through to the permanent drop below
        case '*'
            echo "gdrop: aborted, nothing dropped"
            return 1
    end

    # Tracked changes: restore exactly the changed paths (root-relative, taken
    # literally) so pathspecs that only match untracked files don't error.
    set -l root (command git rev-parse --show-toplevel)
    set -l tracked (command git diff HEAD --no-renames --name-only -z -- $specs | string split0)
    if test (count $tracked) -gt 0
        printf '%s\0' $tracked | GIT_LITERAL_PATHSPECS=1 command git -C $root restore \
            --source=HEAD --staged --worktree --pathspec-from-file=- --pathspec-file-nul
        or return 1
    end

    # Untracked files (never ignored ones), including now-empty folders.
    command git clean -fdq -- $specs
    or return 1

    echo "gdrop: dropped "(count $listing)" file(s)"
end
