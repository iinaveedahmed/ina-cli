#!/usr/bin/env fish
# ==============================================================================
# Runs a single *.test.fish file in an isolated Fish process and prints a
# TAP-ish report plus a machine-readable `RESULT <pass> <fail>` summary line.
# Invoked once per file by tests/run.sh so mocks/functions never leak between
# files.
#
#   fish tests/lib/run_file.fish tests/functions/git.test.fish
# ==============================================================================

set -l here (status dirname)
source $here/harness.fish

set -l file $argv[1]
if test -z "$file"; or not test -f "$file"
    echo "run_file: test file not found: $file" >&2
    exit 2
end

# Per-process scratch + mock log.
set -g _MOCK_LOG (command mktemp)
# conf.d aliases (find=fd, grep=rg, …) are active even in script sessions;
# tests must reach the real tools, so neutralize the shadowing aliases here.
for _a in find grep sed cat du ps top htop ls ll la lt
    functions -q $_a; and functions -e $_a
end
set -g _T_TMPDIRS

# Snapshot the functions that existed before sourcing so we can discover the
# test_* functions the file defines.
set -l before (functions -n | string split ", ")
source $file
or begin
    echo "run_file: failed to source $file" >&2
    exit 2
end
set -l after (functions -n | string split ", ")

set -l tests
for fn in $after
    if string match -q 'test_*' -- $fn; and not contains -- $fn $before
        set -a tests $fn
    end
end

set -l rel (string replace (pwd)/ "" $file)
set_color --bold; echo "▶ $rel"; set_color normal

set -l pass 0
set -l fail 0
for t in (string split " " -- "$tests" | sort)
    test -n "$t"; or continue
    set -g _T_FAIL 0
    reset_mocks
    set -l start_dir (pwd)

    # Run the test; an uncaught error (non-zero return / abort) counts as a fail.
    $t
    or set -g _T_FAIL (math $_T_FAIL + 1)

    # Restore cwd and clean up any tmpdirs the test created.
    cd $start_dir
    for d in $_T_TMPDIRS
        string match -q '/tmp/*' -- $d; and rm -rf $d
    end
    set -g _T_TMPDIRS

    set -l label (string replace 'test_' '' $t | string replace -a '_' ' ')
    if test $_T_FAIL -eq 0
        set pass (math $pass + 1)
        set_color green; echo -n "  ✓ $label"; set_color normal; echo
    else
        set fail (math $fail + 1)
        set_color red; echo -n "  ✗ $label"; set_color normal; echo
    end
end

rm -f $_MOCK_LOG
echo "RESULT $pass $fail"
test $fail -eq 0
