# Tests for loadtest-cmp. k6 is mocked (it writes a canned summary export so the
# comparison table renders); the curl parser uses real bash. The two curls are
# fed on stdin as "curlA <blank> curlB <blank>".
register_coverage loadtest-cmp

# loadtest guards with `command -v k6`, which only sees real executables, not
# fish mocks. Put a stub k6 on PATH so the guard passes on machines without k6;
# each test's `mock k6` function still intercepts the actual calls.
set -g __k6_stub_dir (command mktemp -d)
printf '#!/bin/sh\nexit 0\n' >$__k6_stub_dir/k6
chmod +x $__k6_stub_dir/k6
set -gx PATH $__k6_stub_dir $PATH

# Mock k6 that writes a minimal but valid summary-export JSON to the --summary-export
# path, so __loadtest_cmp_table has something real to parse. p95 varies by port so
# A and B differ and a winner can be decided.
function _mock_k6_with_summary
    function k6
        set -l out
        for a in $argv
            set -l v (string replace -r '^--summary-export=' '' -- $a)
            test "$v" != "$a"; and set out $v
        end
        if test -n "$out"
            # infer a latency from the script's URL so A(8801) beats B(8802)
            set -l p95 5
            set -l scriptdir (dirname $argv[-1])
            if test -f $scriptdir/url; and string match -q '*8802*' <$scriptdir/url
                set p95 50
            end
            echo "{\"metrics\":{\"http_reqs\":{\"count\":1000,\"rate\":500.0},\"http_req_failed\":{\"value\":0,\"passes\":0,\"fails\":1000},\"http_req_duration\":{\"avg\":$p95,\"min\":1,\"med\":$p95,\"max\":$p95,\"p(90)\":$p95,\"p(95)\":$p95}}}" >$out
        end
        return 0
    end
end

function test_loadtest_cmp_help
    source configs/functions/loadtest-cmp.fish
    source configs/functions/__loadtest_parse_curl.fish
    set -l out (loadtest-cmp --help 2>&1)
    assert_contains "$out" "compare them side by side"
    assert_contains "$out" "curl A"
end

function test_loadtest_cmp_defined_and_described
    source configs/functions/loadtest-cmp.fish
    source configs/functions/__loadtest_parse_curl.fish
    assert_defined loadtest-cmp
    assert_has_description loadtest-cmp
end

function test_loadtest_cmp_rejects_bad_max_time
    source configs/functions/loadtest-cmp.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    printf '%s\n\n%s\n\n' "curl http://a.test" "curl http://b.test" | loadtest-cmp -m nope >/dev/null 2>&1
    assert_status 2 $status "unparseable --max-time should return 2"
end

function test_loadtest_cmp_rejects_empty_curl
    source configs/functions/loadtest-cmp.fish
    source configs/functions/__loadtest_parse_curl.fish
    mock k6
    # A is fine, B is blank
    printf '%s\n\n\n' "curl http://a.test" | loadtest-cmp >/dev/null 2>&1
    assert_status 1 $status "an empty curl B should return 1"
end

function test_loadtest_cmp_runs_both_and_compares
    source configs/functions/loadtest-cmp.fish
    source configs/functions/__loadtest_parse_curl.fish
    _mock_k6_with_summary
    set -l out (printf '%s\n\n%s\n\n' \
        "curl http://127.0.0.1:8801/api" \
        "curl http://127.0.0.1:8802/api" | loadtest-cmp -c 4 -t 2s 2>&1)
    assert_contains "$out" "stressing A"
    assert_contains "$out" "stressing B"
    assert_contains "$out" "latency p95"
    assert_contains "$out" "A wins"
    assert_contains "$out" "http://127.0.0.1:8801/api"
    assert_contains "$out" "http://127.0.0.1:8802/api"
end

function test_loadtest_cmp_seconds_parses_durations
    source configs/functions/loadtest-cmp.fish
    source configs/functions/__loadtest_parse_curl.fish
    assert_eq 30 (__loadtest_cmp_seconds 30s)
    assert_eq 120 (__loadtest_cmp_seconds 2m)
    assert_eq 90 (__loadtest_cmp_seconds 1m30s)
end
