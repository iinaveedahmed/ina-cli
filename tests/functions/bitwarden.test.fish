# Tests for bwu. bw and secret-tool are shadowed with functions; bwu checks them
# with `type -q`, which sees functions, so the mocks drive it.
register_coverage bwu

function _bw_status_mock --argument-names state
    echo "function bw
        printf '%s\n' \"bw \$argv\" >> \$_MOCK_LOG
        switch \$argv[1]
            case status; echo '{\"userEmail\":\"me@x\",\"status\":\"$state\"}'
            case unlock; echo SESSIONKEY
        end
    end" | source
end

function test_bwu_defined_and_described
    source configs/functions/bwu.fish
    assert_defined bwu
    assert_has_description bwu
end

function test_bwu_unlocks_and_stores_session
    source configs/functions/bwu.fish
    _bw_status_mock locked
    mock secret-tool
    set -e BW_SESSION
    bwu >/dev/null 2>&1
    assert_mock_called bw "unlock --raw"
    assert_eq SESSIONKEY "$BW_SESSION" "BW_SESSION should be exported"
    assert_mock_called secret-tool "store --label=Bitwarden CLI session service bw-session"
end

function test_bwu_skips_unlock_when_already_unlocked
    source configs/functions/bwu.fish
    _bw_status_mock unlocked
    mock secret-tool
    set -gx BW_SESSION EXISTING
    bwu >/dev/null 2>&1
    assert_status 0 $status
    assert_eq 0 (count (mock_calls bw | string match '*unlock*')) "should not prompt to unlock again"
    assert_mock_called secret-tool store
end

function test_bwu_requires_login
    source configs/functions/bwu.fish
    _bw_status_mock unauthenticated
    mock secret-tool
    set -l out (bwu 2>&1)
    assert_status 1 $status
    assert_contains "$out" "bw login"
end

function test_bwu_forget_locks_and_clears_keyring
    source configs/functions/bwu.fish
    _bw_status_mock unlocked
    mock secret-tool
    set -gx BW_SESSION EXISTING
    bwu --forget >/dev/null 2>&1
    assert_mock_called bw lock
    assert_mock_called secret-tool "clear service bw-session"
    assert_eq 0 (set -q BW_SESSION; and echo 1; or echo 0) "BW_SESSION should be erased"
end

function test_bitwarden_loader_reads_keyring
    set -l body (cat configs/conf.d/bitwarden.fish | string collect)
    assert_contains "$body" "secret-tool lookup service bw-session"
    assert_contains "$body" "set -gx BW_SESSION"
end
