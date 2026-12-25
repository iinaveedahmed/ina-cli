# Tests for network functions. lsof/xargs/curl/wl-copy are mocked.
register_coverage killport port myip

function test_killport_usage_without_arg
    source configs/functions/killport.fish
    set -l out (killport 2>&1)
    assert_contains "$out" "Usage: killport"
end

function test_killport_kills_with_arg
    source configs/functions/killport.fish
    mock lsof 4242
    mock kill
    set -l out (killport 8080 2>&1)
    assert_status 0 $status
    assert_mock_called lsof "8080"
    assert_mock_called kill "-9 4242"
    assert_contains "$out" "Killed process on port 8080 (PID 4242)"
end

function test_killport_rejects_non_numeric_port
    source configs/functions/killport.fish
    mock lsof
    set -l out (killport abc 2>&1)
    assert_status 1 $status
    assert_contains "$out" "Usage: killport"
    assert_mock_not_called lsof
end

function test_killport_fails_when_nothing_listens
    source configs/functions/killport.fish
    mock lsof
    mock kill
    set -l out (killport 8080 2>&1)
    assert_status 1 $status
    assert_contains "$out" "no process is listening on port 8080"
    assert_mock_not_called kill
end

function test_killport_fails_when_kill_fails
    source configs/functions/killport.fish
    mock lsof 4242
    mock_fail kill 1
    set -l out (killport 8080 2>&1)
    assert_status 1 $status
    assert_contains "$out" "could not kill"
    assert_not_contains "$out" "Killed"
end

function test_port_usage_without_arg
    source configs/functions/port.fish
    set -l out (port 2>&1)
    assert_contains "$out" "Usage: port"
end

function test_port_queries_lsof
    source configs/functions/port.fish
    mock lsof
    port 3000 >/dev/null 2>&1
    assert_mock_called lsof "3000"
end

function test_myip_prints_ip
    source configs/functions/myip.fish
    mock curl 203.0.113.7
    set -l out (myip 2>&1)
    assert_contains "$out" "203.0.113.7"
end

function test_myip_fails_when_no_ip
    source configs/functions/myip.fish
    mock curl
    myip >/dev/null 2>&1
    assert_status 1 $status "empty curl response should return 1"
end
