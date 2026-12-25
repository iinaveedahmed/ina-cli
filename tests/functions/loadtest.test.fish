# Tests for loadtest. k6 is mocked so no real load test runs; the curl parser
# (__loadtest_parse_curl) uses real python3 + mktemp. Input is fed on stdin (the piped/non-tty branch).
register_coverage loadtest

# loadtest guards with `command -v k6`, which only sees real executables, not
# fish mocks. Put a stub k6 on PATH so the guard passes on machines without k6;
# each test's `mock k6` function still intercepts the actual calls.
set -g __k6_stub_dir (command mktemp -d)
printf '#!/bin/sh\nexit 0\n' >$__k6_stub_dir/k6
chmod +x $__k6_stub_dir/k6
set -gx PATH $__k6_stub_dir $PATH

function test_loadtest_help_lists_usage
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    set -l out (loadtest --help 2>&1)
    assert_contains "$out" "load-test any curl"
    assert_contains "$out" "--concurrent"
    assert_contains "$out" "--max-time"
end

function test_loadtest_is_defined_and_described
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    assert_defined loadtest
    assert_has_description loadtest
end

function test_loadtest_rejects_non_curl_input
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    echo "this is not a request" | loadtest >/dev/null 2>&1
    assert_status 1 $status "non-curl input should return 1"
    assert_mock_not_called k6
end

function test_loadtest_rejects_bad_concurrent
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    printf '%s' "curl http://ex.test" | loadtest -c abc >/dev/null 2>&1
    assert_status 2 $status "non-numeric --concurrent should return 2"
end

function test_loadtest_rejects_bad_max_time
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    printf '%s' "curl http://ex.test" | loadtest -m 1minute >/dev/null 2>&1
    assert_status 2 $status "unparseable --max-time should return 2"
end

function test_loadtest_parses_get_and_invokes_k6
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    set -l out (printf '%s' "curl 'http://ex.test/api' -H 'accept: text/plain'" | loadtest -c 3 -t 2s 2>&1)
    assert_mock_called k6 run
    assert_contains "$out" "GET http://ex.test/api"
    assert_contains "$out" "3 VUs"
    assert_contains "$out" ramped
end

function test_loadtest_infers_post_from_body
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    set -l out (printf '%s' "curl http://ex.test/submit --data-raw '{\"a\":1}'" | loadtest -t 1s 2>&1)
    assert_contains "$out" "POST http://ex.test/submit"
    assert_contains "$out" "body "
end

function test_loadtest_count_mode
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    set -l out (printf '%s' "curl http://ex.test/x" | loadtest -n 50 -c 5 2>&1)
    assert_mock_called k6 run
    assert_contains "$out" "50 requests"
    assert_contains "$out" "5 VUs"
end

function test_loadtest_no_ramp_is_constant
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    set -l out (printf '%s' "curl http://ex.test/x" | loadtest --no-ramp -t 1s 2>&1)
    assert_contains "$out" constant
end

function test_loadtest_seconds_parses_durations
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    assert_eq 30 (__loadtest_seconds 30s)
    assert_eq 120 (__loadtest_seconds 2m)
    assert_eq 3600 (__loadtest_seconds 1h)
    assert_eq 90 (__loadtest_seconds 1m30s)
    assert_eq 45 (__loadtest_seconds 45)
end

function test_loadtest_never_executes_the_pasted_text
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    set -l marker (command mktemp -u)
    for evil in "curl http://ex.test/\$(touch $marker)" "curl http://ex.test; touch $marker" "curl \"http://ex.test/`touch $marker`\""
        set -l out (printf '%s' $evil | loadtest -t 1s 2>&1)
        assert_contains "$out" "shell"
    end
    test -e $marker; assert_status 1 $status "pasted text must not run"
    assert_mock_not_called k6
end

function test_loadtest_parses_ansi_c_quotes_and_basic_auth
    source configs/functions/loadtest.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    set -l out (printf '%s' "curl \$'http://ex.test/it\\'s' -u bob:pw -X PUT" | loadtest -t 1s 2>&1)
    assert_contains "$out" "PUT http://ex.test/it's"
end
