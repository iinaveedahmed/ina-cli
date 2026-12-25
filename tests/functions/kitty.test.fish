# Tests for kitty helper functions. The kitten remote-control CLI is mocked.
register_coverage tabcolor ksession

function test_tabcolor_explicit_color
    source configs/functions/tabcolor.fish
    set -lx KITTY_WINDOW_ID 1
    mock kitten
    tabcolor '#ff0000'
    assert_mock_called kitten "set-tab-color"
    assert_mock_called kitten "active_bg=#ff0000"
end

function test_tabcolor_random_without_arg
    source configs/functions/tabcolor.fish
    set -lx KITTY_WINDOW_ID 1
    mock kitten
    tabcolor
    # Random pick still results in a concrete hex accent being applied.
    assert_mock_called kitten "active_bg=#"
end

function test_tabcolor_reset
    source configs/functions/tabcolor.fish
    set -lx KITTY_WINDOW_ID 1
    mock kitten
    tabcolor reset
    assert_mock_called kitten "active_bg=NONE"
end

function test_tabcolor_match_passthrough
    source configs/functions/tabcolor.fish
    set -lx KITTY_WINDOW_ID 1
    mock kitten
    tabcolor -m state:focused '#00ff00'
    assert_mock_called kitten "--match state:focused"
    assert_mock_called kitten "active_bg=#00ff00"
end

function test_tabcolor_outside_kitty_fails
    # Run in a clean fish with the kitty env stripped (the suite itself may be
    # running inside kitty).
    set -l out (env -u KITTY_WINDOW_ID -u KITTY_LISTEN_ON fish --no-config -c \
        'source configs/functions/tabcolor.fish; tabcolor' 2>&1)
    assert_contains "$out" "not running inside kitty"
end

# ksession: kitten is replaced by a fake that writes a session file the way
# kitty does, with window 5 (the caller) running `ksession save` and window 6
# running nvim.
function __ksession_env
    source configs/functions/ksession.fish
    set -l d (with_tmpdir)
    set -gx HOME $d
    set -gx KITTY_WINDOW_ID 5
    function kitten
        printf '%s\n' "kitten $argv" >>$_MOCK_LOG
        test "$argv[3]" = save_as_session; or return 0
        printf '%s\n' new_tab 'cd /a' \
            'launch \'kitty-unserialize-data={"id": 5, "cmd_at_shell_startup": "ksession save work"}\'' \
            new_tab 'cd /b' \
            'launch \'kitty-unserialize-data={"id": 6, "cmd_at_shell_startup": "nvim \\"x y\\""}\'' >$argv[-1]
    end
    echo $d
end

function test_ksession_save_drops_own_command_keeps_others
    set -l d (__ksession_env)
    set -l out (ksession save work)
    assert_status 0 $status
    assert_contains "$out" "saved 'work' (2 tab(s))"
    assert_mock_called kitten "action save_as_session --save-only --use-foreground-process $d/.local/share/kitty/sessions/work.kitty-session"
    set -l f $d/.local/share/kitty/sessions/work.kitty-session
    assert_contains (cat $f | string collect) '{"id": 5}'
    assert_contains (cat $f | string collect) '"cmd_at_shell_startup": "nvim \"x y\""'
    assert_not_contains (cat $f | string collect) "ksession save"
end

function test_ksession_list_and_rm
    set -l d (__ksession_env)
    ksession save work >/dev/null
    assert_match '^work +2 tab\(s\)  saved ' (ksession list)
    ksession rm work >/dev/null
    assert_status 0 $status
    assert_contains (ksession list) "no saved sessions"
    ksession rm work 2>/dev/null
    assert_status 1 $status
end

function test_ksession_load_and_close
    set -l d (__ksession_env)
    ksession load
    assert_mock_called kitten "action goto_session $d/.local/share/kitty/sessions"
    ksession save work >/dev/null
    ksession load work
    assert_mock_called kitten "action goto_session $d/.local/share/kitty/sessions/work.kitty-session"
    ksession load nope 2>/dev/null
    assert_status 1 $status
    ksession close
    assert_mock_called kitten "action close_session ."
    ksession close work
    assert_mock_called kitten "action close_session $d/.local/share/kitty/sessions/work.kitty-session"
end

function test_ksession_rejects_bad_input
    set -l d (__ksession_env)
    ksession save 2>/dev/null
    assert_status 1 $status
    ksession save a/b 2>/dev/null
    assert_status 1 $status
    ksession bogus 2>/dev/null
    assert_status 1 $status
    set -e KITTY_WINDOW_ID
    set -l out (ksession save work 2>&1)
    assert_status 1 $status
    assert_contains "$out" "inside a kitty window"
    assert_mock_not_called kitten
end
