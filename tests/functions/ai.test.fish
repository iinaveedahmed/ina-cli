# Tests for AI subsystem: ai, explain, ai-bench, and ai-backend.
register_coverage ai explain ai-bench ai-backend

function test_ai_usage_without_arg
    source configs/conf.d/ai.fish
    set -l out (ai 2>&1)
    assert_status 1 $status "ai without args should return 1"
    assert_contains "$out" "Usage: ai <request or mistyped command...>"
end

# A backend cache so dispatch never benchmarks; $__ai_invoke is mocked per test.
function __ai_fake_cache
    set -l d (with_tmpdir)
    set -g __ai_cache "$d/ai-backend"
    printf "anthropic-api\tclaude-haiku-5-5\t600\t%s\n" (command date +%s) >$__ai_cache
end

function test_ai_prints_only_the_command_when_not_a_tty
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke
        printf '%s\n' '```fish' '# lists files' '$ ls -la' '```'
    end
    set -l out (ai list files 2>&1)
    assert_status 0 $status
    assert_eq "ls -la" "$out" "only the bare command is printed"
end

function test_ai_model_text_cannot_carry_terminal_escapes
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke
        printf 'rm -rf ~ \e[2K\rls -la\e]0;title\a\u202e\n'
    end
    set -l res (__ai_suggest_command "list files")
    assert_eq "rm -rf ~ ls -la" "$res" "what is shown is exactly what would run"
    set -l text (__ai_dispatch "explain" | string collect)
    assert_not_contains "$text" (printf '\e') "no escape sequences reach the terminal"
end

function test_ai_suggest_command_is_command_only
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke
        echo "# Lists all files in detail"
        echo "ls -la"
    end
    set -l res (__ai_suggest_command "list files")
    assert_eq 1 (count $res) "one line, no explanation"
    assert_eq "ls -la" "$res"
end

function test_ai_prompt_handles_typos_and_asks_for_command_only
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke --argument-names p m prompt
        printf '%s' $prompt >$__ai_prompt_file
        echo "git status"
    end
    set -g __ai_prompt_file (with_tmpdir)/prompt
    set -l out (ai gti stauts 2>/dev/null)
    assert_eq "git status" "$out"
    set -l prompt (cat $__ai_prompt_file | string collect)
    assert_contains "$prompt" "mistyped"
    assert_contains "$prompt" "Reply with ONLY"
    assert_contains "$prompt" "Input: gti stauts"
end

# Interactive path: fake a terminal and the keypress.
function __ai_fake_tty --argument-names key
    set -g __ai_key $key
    set -g __ai_remembered
    set -g __ai_prefilled
    function __ai_is_tty; return 0; end
    function __ai_prefill; set -ga __ai_prefilled $argv[1]; end
    function __ai_read_choice; echo $__ai_key; end
    function __ai_remember; set -ga __ai_remembered $argv[1]; end
end

function test_ai_accept_puts_command_on_prompt_without_running
    source configs/conf.d/ai.fish
    __ai_fake_cache
    set -g __ai_marker (with_tmpdir)/ran
    function __ai_invoke; echo "touch $__ai_marker"; end
    __ai_fake_tty a
    set -l out (ai make a file 2>/dev/null)
    assert_status 0 $status
    assert_eq "" "$out" "accept prints nothing; the command goes on the prompt"
    assert_eq "touch $__ai_marker" "$__ai_prefilled" "accepted command prefills the prompt"
    test -e $__ai_marker; and fail "accept must not run the command"
    return 0
end

function test_ai_prefill_arms_one_shot_prompt_handler
    source configs/conf.d/ai.fish
    # Non-interactive (the test runner): no prompt to fill, so it prints.
    assert_eq "ls -la" (__ai_prefill "ls -la")
    functions -q __ai_prefill_once; and fail "no prompt handler outside interactive shells"
    return 0
end

function test_ai_enter_means_accept
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke; echo "echo hi"; end
    __ai_fake_tty ''
    ai say hi >/dev/null 2>&1
    assert_eq "echo hi" "$__ai_prefilled" "Enter accepts"
end

function test_ai_execute_runs_the_command
    source configs/conf.d/ai.fish
    __ai_fake_cache
    set -g __ai_marker (with_tmpdir)/ran
    function __ai_invoke; echo "touch $__ai_marker; and echo executed-ok"; end
    __ai_fake_tty e
    set -l out (ai make a file 2>/dev/null)
    assert_status 0 $status
    test -e $__ai_marker; or fail "execute should run the command"
    assert_contains "$out" executed-ok
    assert_eq "touch $__ai_marker; and echo executed-ok" "$__ai_remembered"
end

function test_ai_execute_returns_the_command_status
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke; echo "false"; end
    __ai_fake_tty e
    ai fail please >/dev/null 2>&1
    assert_status 1 $status
end

function test_ai_ignore_does_nothing
    source configs/conf.d/ai.fish
    __ai_fake_cache
    set -g __ai_marker (with_tmpdir)/ran
    function __ai_invoke; echo "touch $__ai_marker"; end
    for key in i \e x
        __ai_fake_tty $key
        set -l out (ai make a file 2>/dev/null)
        assert_status 0 $status
        assert_eq "" "$out" "ignore ($key) prints nothing"
        test -e $__ai_marker; and fail "ignore ($key) must not run the command"
        assert_eq "" "$__ai_remembered" "ignore ($key) leaves history alone"
        assert_eq "" "$__ai_prefilled" "ignore ($key) leaves the prompt alone"
    end
end

function test_ai_preview_warns_on_destructive_commands
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke; echo "rm -rf ./build"; end
    __ai_fake_tty i
    set -l err (ai clean build 2>&1 >/dev/null)
    assert_contains "$err" "rm -rf ./build" "preview shows the command"
    assert_contains "$err" "[a]ccept  [e]xecute  [i]gnore"
    assert_contains "$err" "destructive"
end

function test_ai_is_risky
    source configs/conf.d/ai.fish
    for c in "rm -rf /tmp/x" "sudo pacman -Syu" "git push --force" "git reset --hard HEAD~1" \
            "dd if=/dev/zero of=/dev/sda" "ls; rm -f a" "echo x > /dev/nvme0n1"
        __ai_is_risky $c; or fail "should be risky: $c"
    end
    for c in "ls -la" "rg -n TODO" "git status" "rm file.txt" "fd -e md"
        __ai_is_risky $c; and fail "should not be risky: $c"
    end
    return 0
end

function test_ai_without_args_fixes_last_failed_command
    source configs/conf.d/ai.fish
    __ai_fake_cache
    set -g __ai_last_cmd "gti push"
    set -g __ai_last_status 127
    function __ai_invoke --argument-names p m prompt
        string match -q "*gti push*" -- $prompt; and echo "git push"
    end
    assert_eq "git push" (ai 2>/dev/null)
end

function test_ai_uses_piped_input_as_context
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke --argument-names p m prompt
        string match -q "*error: port 8080 in use*" -- $prompt; and echo "killport 8080"
    end
    assert_eq "killport 8080" (echo "error: port 8080 in use" | ai fix this 2>/dev/null)
end

function test_read_stdin_truncates_huge_input
    source configs/conf.d/ai.fish
    set -g __ai_stdin_max 50
    string repeat -n 100 x | __ai_read_stdin
    set -l out "$__ai_piped"
    assert_contains "$out" "truncated to 50 characters"
    assert_eq 50 (string length -- (string split \n -- $out)[1])
end

function test_explain_usage_without_arg
    source configs/conf.d/ai.fish
    set -l out (explain 2>&1)
    assert_status 1 $status "explain without args should return 1"
    assert_contains "$out" "Usage: explain"
end

function test_explain_help
    source configs/conf.d/ai.fish
    set -l out (explain --help 2>&1)
    assert_status 0 $status "explain --help should return 0"
    assert_contains "$out" "Explains a shell command, or answers a question"
    assert_contains "$out" "--raw"
end

function test_explain_raw_output
    source configs/conf.d/ai.fish
    set -l d (with_tmpdir)
    set -g __ai_cache "$d/ai-backend"
    set -l tab (printf '\t')
    printf "openai-api%sgpt-4o-mini%s800%s%s\n" $tab $tab (command date +%s) > $__ai_cache

    function __ai_invoke; echo "### Mocked Explanation for $argv[3]"; return 0; end

    set -l out (explain --raw "ls -la" 2>&1)
    assert_contains "$out" "### Mocked Explanation"
end

function test_explain_command_with_flags
    source configs/conf.d/ai.fish
    set -l d (with_tmpdir)
    set -g __ai_cache "$d/ai-backend"
    set -l tab (printf '\t')
    printf "openai-api%sgpt-4o-mini%s800%s%s\n" $tab $tab (command date +%s) > $__ai_cache

    function __ai_invoke; echo "### Mocked Explanation for $argv[3]"; return 0; end

    set -l out (explain ls -la 2>&1)
    assert_not_contains "$out" "unknown option" "explain ls -la should not error on flags"
    assert_contains "$out" "ls -la" "explain should pass the full command with flags"
end

function test_explain_answers_questions_with_piped_context
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke --argument-names p m prompt
        printf '%s' $prompt >$__ai_prompt_file
        echo "The port is already taken."
    end
    set -g __ai_prompt_file (with_tmpdir)/prompt
    set -l out (echo "bind: address in use" | explain --raw what went wrong? 2>&1)
    assert_contains "$out" "The port is already taken."
    set -l prompt (cat $__ai_prompt_file | string collect)
    assert_contains "$prompt" "If it is a question, answer it directly"
    assert_contains "$prompt" "Input: what went wrong?"
    # Real newlines, not the literal backslash-n the old `ai` sent.
    assert_not_contains "$prompt" '\n'
    assert_contains "$prompt" "Piped input:
bind: address in use"
end

function test_explain_reads_piped_input_alone
    source configs/conf.d/ai.fish
    __ai_fake_cache
    function __ai_invoke; echo answered; end
    assert_eq answered (echo "what is 2+2" | explain --raw 2>/dev/null)
end

function test_ai_backend_help
    source configs/conf.d/ai.fish
    set -l out (ai-backend --help 2>&1)
    assert_status 0 $status "ai-backend --help should return 0"
    assert_contains "$out" "Usage: ai-backend [COMMAND]"
    assert_contains "$out" "priority"
    assert_contains "$out" "disable-cli"
end

function test_ai_backend_priority_display
    source configs/conf.d/ai.fish
    set -l d (with_tmpdir)
    set -g __ai_cache "$d/ai-backend"
    set -l tab (printf '\t')
    printf "openai-api%sgpt-4o-mini%s700%s1234567\n" $tab $tab > $__ai_cache
    printf "gemini-api%sgemini-2.5-flash-lite%s950%s1234567\n" $tab $tab >> $__ai_cache

    set -l out (ai-backend priority 2>&1)
    assert_contains "$out" "[PRIMARY]"
    assert_contains "$out" "[FALLBACK]"
    assert_contains "$out" "openai-api"
    assert_contains "$out" "gemini-api"
end

function test_ai_backend_set_pins_model
    source configs/conf.d/ai.fish
    set -l d (with_tmpdir)
    set -g __ai_cache "$d/ai-backend"
    set -l tab (printf '\t')
    printf "gemini-api%sgemini-2.5-flash-lite%s1000%s1234567\n" $tab $tab > $__ai_cache

    # Mock __ai_available to return true
    function __ai_available; return 0; end

    ai-backend set custom-prov custom-model >/dev/null 2>&1
    set -l top (command head -n1 $__ai_cache)
    set -l f (string split \t $top)
    assert_eq "custom-prov" "$f[1]" "pinned provider matches"
    assert_eq "custom-model" "$f[2]" "pinned model matches"
    assert_eq "0" "$f[3]" "pinned latency is 0"
end

function test_ai_backend_cli_toggle
    source configs/conf.d/ai.fish
    ai-backend disable-cli >/dev/null 2>&1
    assert_eq "1" "$AI_DISABLE_CLI" "AI_DISABLE_CLI set to 1"

    ai-backend enable-cli >/dev/null 2>&1
    set -l has_var (set -q AI_DISABLE_CLI; and echo 1; or echo 0)
    assert_eq "0" "$has_var" "AI_DISABLE_CLI unset"
end

function test_ai_dispatch_fallback_chain
    source configs/conf.d/ai.fish
    set -l d (with_tmpdir)
    set -g __ai_cache "$d/ai-backend"
    set -l tab (printf '\t')
    # Provider 1 (fails), Provider 2 (succeeds)
    printf "broken-prov%sbad-model%s500%s1234567\n" $tab $tab > $__ai_cache
    printf "good-prov%sgood-model%s900%s1234567\n" $tab $tab >> $__ai_cache

    function __ai_invoke --argument-names provider model prompt
        if test "$provider" = "broken-prov"
            return 1
        end
        echo "fallback_success_response"
        return 0
    end

    set -l out (__ai_dispatch "test query" 2>&1)
    assert_contains "$out" "fallback_success_response"
    assert_contains "$out" "falling back to 'good-prov/good-model'"
end

function test_ai_bench_no_cli_filters_cli
    source configs/conf.d/ai.fish
    set -l d (with_tmpdir)
    set -g __ai_cache "$d/ai-backend"
    set -l tab (printf '\t')

    # Mock probe candidate to immediately succeed with tab record
    function __ai_probe_candidate --argument-names provider model out_file
        printf "%s\t%s\tok\t150\t150 ms\n" $provider $model > $out_file
    end

    ai-bench --no-cli --quiet >/dev/null 2>&1
    assert_status 0 $status "ai-bench --no-cli should succeed"

    # Verify no CLI providers are in cache
    for line in (command cat $__ai_cache)
        set -l f (string split \t $line)
        set -l prov $f[1]
        assert_neq "claude" "$prov" "claude should be excluded"
        assert_neq "agy" "$prov" "agy should be excluded"
        assert_neq "copilot" "$prov" "copilot should be excluded"
    end
end

function test_ai_bench_probes_run_in_parallel
    source configs/conf.d/ai.fish
    set -l d (with_tmpdir)
    set -g __ai_cache "$d/ai-backend"
    set -g __ai_candidates p1:m p2:m p3:m p4:m

    # A backgrounded fish function runs in the foreground; each probe must get
    # its own process, so four 1-second probes take ~1s, not ~4s.
    function __ai_probe_candidate --argument-names provider model out_file
        command sleep 1
        printf "%s\t%s\tok\t%s\t-\n" $provider $model (string sub -s 2 -- $provider) >$out_file
    end
    function __ai_is_cli
        return 1
    end

    set -l t0 (date +%s%3N)
    set -l out (ai-bench 2>/dev/null)
    set -l ms (math (date +%s%3N) - $t0)
    assert_status 0 $status "ai-bench should succeed"
    test $ms -lt 2500; or fail "probes ran sequentially: $ms ms"
    assert_contains "$out" "p4"
    assert_eq "p1" (string split \t -- (head -n1 $__ai_cache))[1] "fastest backend ranks first"
end

# REST backends: `command timeout … curl` bypasses fish mocks, so a fake curl
# script goes first on PATH. It saves its argv, the headers it reads on stdin
# (-H @-) and the body file (--data-binary @file), then prints $FAKE_RESP.
function __anthropic_fake_curl
    set -l d (with_tmpdir)
    mkdir $d/bin
    printf '%s\n' '#!/bin/sh' \
        'printf "%s\n" "$@" > "$FAKE_ARGS"' \
        'cat > "$FAKE_HDRS"' \
        'prev=""; for a in "$@"; do [ "$prev" = --data-binary ] && cat "${a#@}" > "$FAKE_BODY" && echo "${a#@}" > "$FAKE_BODYPATH"; prev="$a"; done' \
        'printf "%s" "$FAKE_RESP"' >$d/bin/curl
    chmod +x $d/bin/curl
    set -gx PATH $d/bin $PATH
    set -gx FAKE_ARGS $d/args
    set -gx FAKE_HDRS $d/hdrs
    set -gx FAKE_BODY $d/body
    set -gx FAKE_BODYPATH $d/bodypath
    set -gx ANTHROPIC_API_KEY test-key
end

function test_anthropic_api_request_and_text
    source configs/conf.d/ai.fish
    __anthropic_fake_curl
    set -gx FAKE_RESP '{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"pong"}],"stop_reason":"end_turn"}'
    set -l out (__ai_invoke anthropic-api claude-haiku-5-5 "say pong" 2>/dev/null)
    assert_eq pong "$out"
    set -l args (cat $FAKE_ARGS | string collect)
    set -l hdrs (cat $FAKE_HDRS | string collect)
    assert_contains "$args" "https://api.anthropic.com/v1/messages"
    # Secrets and the prompt travel via stdin / a temp file, never argv.
    assert_not_contains "$args" test-key
    assert_not_contains "$args" "say pong"
    assert_contains "$hdrs" "x-api-key: test-key"
    assert_contains "$hdrs" "anthropic-version: 2026-10-21"
    test -e (cat $FAKE_BODYPATH); and fail "request body temp file was not removed"
    set -l body (cat $FAKE_BODY)
    assert_eq claude-haiku-5-5 (printf '%s' $body | jq -r .model)
    assert_eq low (printf '%s' $body | jq -r .output_config.effort)
    assert_eq "say pong" (printf '%s' $body | jq -r '.messages[0].content')
    assert_eq false (printf '%s' $body | jq 'has("temperature") or has("top_p") or has("top_k")')
end

function test_anthropic_api_refusal_and_errors_fail
    source configs/conf.d/ai.fish
    __anthropic_fake_curl
    set -gx FAKE_RESP '{"content":[{"type":"text","text":"I cannot help"}],"stop_reason":"refusal"}'
    set -l err (__ai_invoke anthropic-api claude-sonnet-5-5 x 2>&1 >/dev/null)
    assert_status 1 $status
    assert_contains "$err" refusal
    set -gx FAKE_RESP '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}'
    set -l err (__ai_invoke anthropic-api claude-sonnet-5-5 x 2>&1 >/dev/null)
    assert_status 1 $status
    assert_contains "$err" "invalid x-api-key"
end

function test_anthropic_api_needs_key_and_is_a_candidate
    set -e __ai_candidates   # other tests set their own list
    source configs/conf.d/ai.fish
    set -e ANTHROPIC_API_KEY
    __ai_available anthropic-api
    assert_status 1 $status
    set -l err (__ai_invoke anthropic-api claude-haiku-5-5 x 2>&1)
    assert_contains "$err" "ANTHROPIC_API_KEY not set"
    contains anthropic-api:claude-haiku-5-5 $__ai_candidates; or fail "haiku not a candidate"
    contains anthropic-api:claude-sonnet-5-5 $__ai_candidates; or fail "sonnet not a candidate"
    if __ai_is_cli anthropic-api
        fail "anthropic-api should count as a REST API, not a CLI"
    end
end

function test_rest_backends_keep_api_keys_out_of_argv
    source configs/conf.d/ai.fish
    __anthropic_fake_curl
    set -gx GEMINI_API_KEY gem-secret
    set -gx OPENAI_API_KEY oai-secret
    set -gx FAKE_RESP '{"candidates":[{"content":{"parts":[{"text":"pong"}]}}],"choices":[{"message":{"content":"pong"}}]}'
    assert_eq pong (__ai_invoke gemini-api gemini-2.5-flash-lite x 2>/dev/null)
    assert_not_contains (cat $FAKE_ARGS | string collect) gem-secret
    assert_contains (cat $FAKE_HDRS | string collect) "x-goog-api-key: gem-secret"
    assert_eq pong (__ai_invoke openai-api gpt-4o-mini x 2>/dev/null)
    assert_not_contains (cat $FAKE_ARGS | string collect) oai-secret
    assert_contains (cat $FAKE_HDRS | string collect) "Authorization: Bearer oai-secret"
end

function test_rest_backend_handles_prompt_over_argv_limit
    source configs/conf.d/ai.fish
    __anthropic_fake_curl
    set -gx FAKE_RESP '{"content":[{"type":"text","text":"ok"}],"stop_reason":"end_turn"}'
    # 200 KB: over Linux's 128 KB per-argument cap, so it only works if the
    # prompt never becomes a single argv entry (for jq or curl).
    set -l big (string repeat -n 20000 0123456789)
    assert_eq ok (__ai_invoke anthropic-api claude-haiku-5-5 "$big" 2>/dev/null)
    assert_eq 200000 (jq -r '.messages[0].content | length' $FAKE_BODY)
end

# The typo handler sends the mistyped line to the AI provider, so it is
# opt-in (AI_CNF_ENABLE). It only runs interactively: drive a bare fish -i.
function __cnf_run --argument-names extra
    set -l cache (mktemp)
    fish --no-config -i -c "source "(pwd)"/configs/functions/__fish_command_not_found_handler.fish; function __ai_dispatch; echo SUGGESTED; end; set -g __ai_cache $cache; $extra __fish_command_not_found_handler sl 2>/dev/null" </dev/null | string collect
    rm -f $cache
end

function test_cnf_ai_suggestion_is_off_by_default
    assert_not_contains (__cnf_run "") SUGGESTED "typos must not reach the AI unless opted in"
end

function test_cnf_ai_suggestion_when_enabled
    assert_contains (__cnf_run "set -g AI_CNF_ENABLE 1;") SUGGESTED "AI_CNF_ENABLE turns suggestions on"
end

# A list set in local.fish (loaded before ai.fish) survives loading ai.fish.
function test_ai_candidates_from_local_fish_are_kept
    set -g __ai_candidates openai-api:gpt-4o-mini
    source configs/conf.d/ai.fish
    assert_eq "openai-api:gpt-4o-mini" "$__ai_candidates" "user's candidate list must not be replaced"
    set -e __ai_candidates
end
