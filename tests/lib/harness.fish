# ==============================================================================
# ina-cli test harness — assertions, command mocks, coverage registration.
#
# Sourced by tests/lib/run_file.fish before each *.test.fish file. Test files
# define `test_*` functions and call `register_coverage <name>...` at the top
# level to declare which documented functions/aliases they exercise.
#
# This file is pure Fish so the same code runs identically in CI and in an
# interactive shell (`fish tests/lib/run_file.fish tests/functions/git.test.fish`).
# ==============================================================================

# Per-test failure counter (reset by the runner before each test_* function).
set -g _T_FAIL 0
# Names registered for coverage in the currently-sourced file (informational;
# the authoritative coverage check parses the files textually in coverage.fish).
set -g _T_COVERS

# ------------------------------------------------------------------------------
# Coverage registration. A no-op at runtime beyond bookkeeping — its real job is
# to be greppable by tests/coverage.fish. Put one near the top of every test
# file: `register_coverage gacp gcom gcnb`.
# ------------------------------------------------------------------------------
function register_coverage
    set -a _T_COVERS $argv
end

# ------------------------------------------------------------------------------
# Assertions. Each prints a diagnostic and bumps $_T_FAIL on failure; the runner
# treats a test as failed when $_T_FAIL > 0 after it returns.
# ------------------------------------------------------------------------------
function fail --description 'Record an unconditional failure'
    set -g _T_FAIL (math $_T_FAIL + 1)
    set_color red; echo "      ✗ $argv"; set_color normal
end

function assert_eq --description 'assert_eq EXPECTED ACTUAL [MESSAGE]'
    set -l expected $argv[1]
    set -l actual $argv[2]
    set -l msg $argv[3..-1]
    test -n "$msg"; or set msg "values differ"
    if test "$expected" = "$actual"
        return 0
    end
    fail "$msg: expected [$expected], got [$actual]"
end

function assert_neq --description 'assert_neq UNEXPECTED ACTUAL [MESSAGE]'
    set -l unexpected $argv[1]
    set -l actual $argv[2]
    set -l msg $argv[3..-1]
    test -n "$msg"; or set msg "value should differ"
    if test "$unexpected" != "$actual"
        return 0
    end
    fail "$msg: both equal [$actual]"
end

function assert_contains --description 'assert_contains HAYSTACK NEEDLE [MESSAGE]'
    set -l haystack $argv[1]
    set -l needle $argv[2]
    set -l msg $argv[3..-1]
    test -n "$msg"; or set msg "substring not found"
    if string match -q "*$needle*" -- "$haystack"
        return 0
    end
    fail "$msg: [$needle] not in [$haystack]"
end

function assert_not_contains --description 'assert_not_contains HAYSTACK NEEDLE [MESSAGE]'
    set -l haystack $argv[1]
    set -l needle $argv[2]
    set -l msg $argv[3..-1]
    test -n "$msg"; or set msg "substring unexpectedly present"
    if string match -q "*$needle*" -- "$haystack"
        fail "$msg: [$needle] found in [$haystack]"
    end
end

function assert_match --description 'assert_match REGEX STRING [MESSAGE]'
    set -l regex $argv[1]
    set -l str $argv[2]
    set -l msg $argv[3..-1]
    test -n "$msg"; or set msg "regex did not match"
    if string match -qr -- "$regex" "$str"
        return 0
    end
    fail "$msg: /$regex/ did not match [$str]"
end

function assert_status --description 'assert_status EXPECTED ACTUAL [MESSAGE]'
    set -l expected $argv[1]
    set -l actual $argv[2]
    set -l msg $argv[3..-1]
    test -n "$msg"; or set msg "exit status differs"
    assert_eq "$expected" "$actual" "$msg"
end

function assert_defined --description 'assert_defined FUNCNAME [MESSAGE]'
    set -l name $argv[1]
    set -l msg $argv[2..-1]
    test -n "$msg"; or set msg "function not defined"
    if functions -q $name
        return 0
    end
    fail "$msg: [$name]"
end

function assert_has_description --description 'assert_has_description FUNCNAME — fish --description set'
    set -l name $argv[1]
    if not functions -q $name
        fail "function [$name] not defined (cannot check description)"
        return
    end
    set -l desc (functions $name | string match -r -- "--description '([^']+)'")
    if test -z "$desc"
        # Some functions use double quotes or none; accept either.
        set desc (functions $name | string match -r -- '--description')
    end
    if test -z "$desc"
        fail "function [$name] has no --description"
    end
end

# ------------------------------------------------------------------------------
# Command mocking. `mock NAME [STDOUT_LINE ...]` shadows a command with a Fish
# function that appends "NAME <args>" to $_MOCK_LOG and echoes any extra args as
# stdout lines. Because Fish `command -v`/dispatch both resolve functions, this
# transparently intercepts external tools (git, docker, aws, curl, ...).
# ------------------------------------------------------------------------------
function mock --description 'mock NAME [STDOUT_LINE ...] — shadow a command, log calls'
    set -l name $argv[1]
    set -l stdout_lines $argv[2..-1]
    set -l body "printf '%s\\n' \"$name \$argv\" >> \$_MOCK_LOG"
    for line in $stdout_lines
        set body "$body; printf '%s\\n' "(string escape -- $line)
    end
    echo "function $name; $body; end" | source
end

function mock_fail --description 'mock_fail NAME CODE — shadow a command that exits CODE'
    set -l name $argv[1]
    set -l code $argv[2]
    test -n "$code"; or set code 1
    echo "function $name; printf '%s\\n' \"$name \$argv\" >> \$_MOCK_LOG; return $code; end" | source
end

function mock_calls --description 'mock_calls NAME — print recorded invocations of NAME'
    test -f "$_MOCK_LOG"; or return 0
    string match -- "$argv[1] *" <$_MOCK_LOG
end

function assert_mock_called --description 'assert_mock_called NAME SUBSTRING — a logged call of NAME contains SUBSTRING'
    set -l name $argv[1]
    set -l needle $argv[2..-1]
    set -l calls (mock_calls $name)
    if test -z "$calls"
        fail "expected [$name] to be called (no calls recorded)"
        return
    end
    if test -z "$needle"
        return 0
    end
    if string match -q "*$needle*" -- "$calls"
        return 0
    end
    fail "expected a [$name] call containing [$needle]; got: $calls"
end

function assert_mock_not_called --description 'assert_mock_not_called NAME'
    set -l calls (mock_calls $argv[1])
    if test -n "$calls"
        fail "expected [$argv[1]] NOT to be called; got: $calls"
    end
end

# Truncate the mock log (called by the runner before each test).
function reset_mocks
    test -n "$_MOCK_LOG"; and echo -n "" >$_MOCK_LOG
end

function assert_alias --description 'assert_alias NAME [EXPECTED_SUBSTR] [GUARD_TOOL] — alias defined & maps correctly'
    set -l name $argv[1]
    set -l expected $argv[2]
    set -l guard $argv[3]
    if functions -q $name
        if test -n "$expected"
            set -l body (functions $name)
            if not string match -q "*$expected*" -- "$body"
                fail "alias [$name] should expand to contain [$expected]"
            end
        end
    else
        if test -n "$guard"; and command -v $guard >/dev/null 2>&1
            fail "alias [$name] missing although guard tool [$guard] is installed"
        else if test -z "$guard"
            fail "alias [$name] is not defined"
        end
        # guard tool absent → alias legitimately skipped, not a failure.
    end
end

# ------------------------------------------------------------------------------
# Sandbox helpers. `with_tmpdir` makes a scratch dir, cd's into it, and returns
# its path; the runner removes it after each test via $_T_TMPDIRS bookkeeping.
# ------------------------------------------------------------------------------
function with_tmpdir --description 'Create + enter a throwaway directory; echoes its path'
    set -l d (command mktemp -d)
    set -ga _T_TMPDIRS $d
    cd $d
    echo $d
end
