# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# AI assistant backend — auto-selects the FASTEST available CLI/model
# ================================================================
# Probes the installed AI CLIs (claude / agy / copilot), benchmarks
# their response time, and caches the fastest provider+model. The `ai`
# and `explain` helpers then dispatch to that winner.
#
#   ai <request|typo>   -> one shell command, then accept / execute / ignore
#   explain <cmd|q>     -> explain a command or answer a question
#   ai-bench [--quiet]  -> (re)run the benchmark and cache the winner
#   ai-backend          -> print the currently selected provider/model
#
# Selection metric: pure response time (lowest wall-clock latency wins).
# The cache auto-refreshes monthly (see __ai_refresh_days).
#
# Candidate fast models — edit freely. Format: provider:model
# Each candidate is probed independently; missing CLIs / unauthenticated
# providers / invalid models are skipped automatically.
#
# Providers:
#   claude      -> claude-code CLI    (`claude -p --model <alias>`)
#   gemini-api  -> Gemini REST API    (curl, needs $GEMINI_API_KEY; sub-second,
#                                       no Node startup tax — usually fastest)
#   openai-api  -> OpenAI REST API    (curl, needs $OPENAI_API_KEY; fast REST,
#                                       sub-second response for gpt-4o-mini)
#   anthropic-api -> Anthropic Messages API (curl, needs $ANTHROPIC_API_KEY;
#                                       API credit, not the claude CLI login)
#   agy         -> Antigravity CLI    (`agy -p`; agentic, no API key needed)
#   copilot     -> GitHub Copilot CLI (`copilot -p -s`)
#
# NOTE: model tokens must be space-free. For agy use a model ID from
# `agy models` (e.g. gemini-3.8-flash-low), or `default` to let agy choose.
# Set your own list in ~/.config/ina-cli/local.fish (loaded before this file)
# and it is kept: set -g __ai_candidates openai-api:gpt-4o-mini …
set -q __ai_candidates; or set -g __ai_candidates \
    gemini-api:gemini-2.5-flash-lite \
    gemini-api:gemini-2.5-flash \
    openai-api:gpt-4o-mini \
    anthropic-api:claude-haiku-5-5 \
    anthropic-api:claude-sonnet-5-5

# CLI backends are off: REST APIs answer in ~1s, the CLIs in 5-15s (agy needs
# 10-15s and always hit the probe timeout), so they never won and made every
# ai-bench as slow as the slowest one. Uncomment to benchmark them again.
# set -a __ai_candidates \
#     claude:haiku \
#     agy:gemini-3.8-flash-low \
#     copilot:auto

set -g __ai_cache        "$HOME/.cache/ina-cli/ai-backend"
set -g __ai_refresh_days 30
set -g __ai_probe        "Reply with only this single word: pong"
set -g __ai_timeout      45
set -g __ai_probe_timeout 10

# Notable CLIs (beyond coreutils defaults) advertised to the model so
# it suggests commands using what's actually installed. Filtered against PATH
# at first use, so listing a tool you don't have is harmless. Edit freely.
set -g __ai_known_tools \
    eza rg fd sd bat dust procs btm jq delta hyperfine tokei fzf zoxide glow ox \
    git gh docker podman podman-compose kubectl terraform aws \
    node npm php python3 pyenv cargo go \
    starship kitty curl wl-copy wl-paste ssh rsync \
    pacman paru yay flatpak

# Portable helpers: macOS has no `timeout` (Homebrew coreutils names it
# gtimeout) and BSD date has no %N.
function __ai_timeout --description 'Run a command with a time limit: timeout, gtimeout, or none'
    set -l secs $argv[1]
    if command -q timeout
        command timeout $secs $argv[2..-1]
    else if command -q gtimeout
        command gtimeout $secs $argv[2..-1]
    else
        command $argv[2..-1]
    end
end

function __ai_ms --description 'Milliseconds since the epoch (seconds × 1000 where date lacks %N)'
    set -l t (command date +%s%3N 2>/dev/null)
    if string match -qr '^[0-9]+$' -- "$t"
        echo $t
    else
        math (command date +%s) \* 1000
    end
end

# ----------------------------------------------------------------
# Low-level: run one provider+model with a prompt (stdout = answer).
# stderr is discarded so unauth/error noise doesn't pollute results.
# ----------------------------------------------------------------
# POST a JSON body to a REST API without exposing secrets or the prompt in
# curl's argv (readable by any local process via ps or /proc/<pid>/cmdline,
# and capped at 128 KB per argument). Header lines come in on stdin, one per
# line; the body goes through a private temp file. stdout = response body.
function __ai_post_json --argument-names timeout url body
    set -l f (command mktemp)
    or return 1
    printf '%s' $body >$f
    __ai_timeout $timeout curl -sS --max-time $timeout $url -H @- --data-binary @$f 2>/dev/null
    set -l st $pipestatus[1]
    command rm -f $f
    return $st
end

function __ai_invoke --argument-names provider model prompt timeout
    # stdout = answer. stderr is left intact so callers can diagnose
    # failures (rate limits, auth, bad model); dispatch silences it.
    # stdin from /dev/null so a CLI in -p mode never blocks reading the TTY.
    # Optional 4th arg overrides the wall-clock timeout (defaults to global).
    test -n "$timeout"; or set timeout $__ai_timeout
    switch $provider
        case claude
            __ai_timeout $timeout claude -p "$prompt" --model $model </dev/null
        case gemini-api
            # Direct Gemini REST API via curl — bypasses any gemini CLI.
            set -q GEMINI_API_KEY; or begin
                echo "GEMINI_API_KEY not set" >&2
                return 1
            end
            # Prompt goes to jq on stdin (-Rs = whole input as one string), not argv.
            set -l body (printf '%s' $prompt | jq -Rsc '{contents:[{parts:[{text:.}]}], generationConfig:{temperature:0.0, maxOutputTokens:2048}}')
            set -l resp (printf '%s\n' "x-goog-api-key: $GEMINI_API_KEY" "Content-Type: application/json" \
                | __ai_post_json $timeout "https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent" $body \
                | string collect)
            set -l text (printf '%s' $resp | jq -r '[.candidates[]?.content?.parts[]?.text] | join("")' 2>/dev/null)
            if test -z "$text"
                printf '%s' $resp | jq -r '.error.message // "empty response from Gemini API"' >&2
                return 1
            end
            printf '%s\n' $text
        case anthropic-api
            # Direct Anthropic Messages API via curl (uses ANTHROPIC_API_KEY and
            # its credit — unlike the `claude` CLI). API version 2026-10-21
            # rejects temperature/top_p/top_k, so none are sent; low effort keeps
            # these short shell answers fast.
            set -q ANTHROPIC_API_KEY; or begin
                echo "ANTHROPIC_API_KEY not set" >&2
                return 1
            end
            set -l body (printf '%s' $prompt | jq -Rsc --arg m "$model" \
                '{model: $m, max_tokens: 2048, output_config: {effort: "low"}, messages: [{role: "user", content: .}]}')
            set -l resp (printf '%s\n' "x-api-key: $ANTHROPIC_API_KEY" "anthropic-version: 2026-10-21" "Content-Type: application/json" \
                | __ai_post_json $timeout "https://api.anthropic.com/v1/messages" $body \
                | string collect)
            # A refusal is HTTP 200 with stop_reason "refusal": treat it as a
            # failure so dispatch falls back to the next backend.
            if test "$(printf '%s' $resp | jq -r '.stop_reason // ""' 2>/dev/null)" = refusal
                echo "Anthropic API declined the request (refusal)" >&2
                return 1
            end
            set -l text (printf '%s' $resp | jq -r '[.content[]? | select(.type == "text") | .text] | join("")' 2>/dev/null)
            if test -z "$text"
                printf '%s' $resp | jq -r '.error.message // "empty response from Anthropic API"' >&2
                return 1
            end
            printf '%s\n' $text
        case openai-api
            # Direct OpenAI REST API via curl — sub-second, no CLI overhead.
            set -q OPENAI_API_KEY; or begin
                echo "OPENAI_API_KEY not set" >&2
                return 1
            end
            set -l body (printf '%s' $prompt | jq -Rsc --arg m "$model" \
                '{model: $m, messages: [{role: "user", content: .}], temperature: 0.0, max_tokens: 2048}')
            set -l resp (printf '%s\n' "Authorization: Bearer $OPENAI_API_KEY" "Content-Type: application/json" \
                | __ai_post_json $timeout "https://api.openai.com/v1/chat/completions" $body \
                | string collect)
            set -l text (printf '%s' $resp | jq -r '.choices[0]?.message?.content // ""' 2>/dev/null)
            if test -z "$text"
                printf '%s' $resp | jq -r '.error.message // "empty response from OpenAI API"' >&2
                return 1
            end
            printf '%s\n' $text
        case agy
            # Antigravity CLI (agentic); -p prints one non-interactive answer.
            # "default" => let agy pick its model (its display names have spaces,
            # which would corrupt the space-delimited backend cache).
            if test "$model" = default
                __ai_timeout $timeout agy -p "$prompt" --disable-slash-commands </dev/null
            else
                __ai_timeout $timeout agy -p "$prompt" --model "$model" --disable-slash-commands </dev/null
            end
        case copilot
            __ai_timeout $timeout copilot -p "$prompt" -s --no-color --model $model </dev/null
        case '*'
            return 1
    end
end

# Is a provider runnable on this machine?
function __ai_available --argument-names provider
    switch $provider
        case gemini-api
            command -v curl >/dev/null 2>&1; and command -v jq >/dev/null 2>&1; and set -q GEMINI_API_KEY
        case openai-api
            command -v curl >/dev/null 2>&1; and command -v jq >/dev/null 2>&1; and set -q OPENAI_API_KEY
        case anthropic-api
            command -v curl >/dev/null 2>&1; and command -v jq >/dev/null 2>&1; and set -q ANTHROPIC_API_KEY
        case '*'
            command -v $provider >/dev/null 2>&1
    end
end

# Is a provider a CLI binary (vs direct REST API)?
function __ai_is_cli --argument-names provider
    if string match -qr -- '-api$' "$provider"
        return 1
    end
    return 0
end

# Check if CLI tools should be skipped based on environment
function __ai_cli_disabled
    if set -q AI_DISABLE_CLI; and test "$AI_DISABLE_CLI" = "1" -o "$AI_DISABLE_CLI" = "true"
        return 0
    end
    return 1
end

# ----------------------------------------------------------------
# Probe a single candidate provider+model in the background.
# Output format: <provider>\t<model>\t<status:ok|skip|fail>\t<ms>\t<detail>
# ----------------------------------------------------------------
function __ai_probe_candidate --argument-names provider model out_file
    if not __ai_available $provider
        printf "%s\t%s\tskip\t0\tunavailable\n" $provider $model > $out_file
        return
    end

    set -l errf (command mktemp)
    set -l t0 (__ai_ms)
    set -l out (__ai_invoke $provider $model "$__ai_probe" $__ai_probe_timeout 2>$errf | string collect)
    set -l t1 (__ai_ms)
    set -l ms (math $t1 - $t0)

    if test -z "$out"; or not string match -qi "*pong*" -- "$out"
        set -l reason (command head -n1 $errf | string trim | string sub -l 60)
        if test -z "$reason" -a -n "$out"
            set reason (string trim -- $out | command head -n1 | string sub -l 60)
        end
        if test $ms -ge (math "$__ai_probe_timeout * 1000")
            set reason "timed out after $__ai_probe_timeout""s"
        else if test -z "$reason"
            set reason "invalid probe response (expected 'pong')"
        end
        command rm -f $errf
        printf "%s\t%s\tfail\t%s\t%s\n" $provider $model $ms "$reason" > $out_file
        return
    end
    command rm -f $errf
    printf "%s\t%s\tok\t%s\t%s\n" $provider $model $ms "$ms ms" > $out_file
end

# ----------------------------------------------------------------
# Benchmark candidate backends concurrently and cache a ranked priority list.
# Options:
#   --no-cli / --api-only  Skip CLI-based providers (only benchmark direct REST APIs)
#   --with-cli / --all     Include CLI-based providers even if AI_DISABLE_CLI is set
#   --quiet                Suppress console table (used by auto-refresh)
# ----------------------------------------------------------------
function ai-bench --description 'Benchmark AI providers in parallel and cache the ranked priority list'
    set -l quiet 0
    contains -- --quiet $argv; and set quiet 1

    set -l no_cli 0
    __ai_cli_disabled; and set no_cli 1
    contains -- --no-cli $argv; and set no_cli 1
    contains -- --api-only $argv; and set no_cli 1
    contains -- --with-cli $argv; and set no_cli 0
    contains -- --all $argv; and set no_cli 0

    command mkdir -p (dirname $__ai_cache)

    # fish runs a backgrounded *function* in the foreground, so `probe &` would
    # probe one candidate after another. Each probe gets its own fish process
    # instead, fed the function definitions it needs.
    set -l script (functions __ai_available __ai_is_cli __ai_cli_disabled __ai_post_json \
            __ai_invoke __ai_probe_candidate | string collect)
    set script "$script
set -g __ai_probe "(string escape -- $__ai_probe)"
set -g __ai_probe_timeout $__ai_probe_timeout
set -g __ai_timeout $__ai_timeout
__ai_probe_candidate \$argv[1] \$argv[2] \$argv[3].part
command mv \$argv[3].part \$argv[3]"

    set -l tmpdir (command mktemp -d)
    set -l pids
    set -l files
    set -l names
    set -l idx 1

    for cand in $__ai_candidates
        set -l parts (string split -m1 ':' $cand)
        set -l provider $parts[1]
        set -l model $parts[2]

        if test $no_cli -eq 1; and __ai_is_cli $provider
            continue
        end

        set -l out_file "$tmpdir/$idx.txt"
        set -a files $out_file
        set -a names "$provider/$model"
        set idx (math $idx + 1)

        command fish --no-config -c $script $provider $model $out_file </dev/null &
        set -a pids $last_pid
    end

    test $quiet -eq 0; and printf "%-15s %-24s %s\n" PROVIDER MODEL RESULT

    # Report each result as soon as its probe finishes (fastest first); on a
    # terminal a status line shows what is still running.
    set -l live 0
    test $quiet -eq 0; and isatty stderr; and set live 1
    set -l ok_records
    set -l done
    set -l t0 (__ai_ms)
    set -l deadline (math "($__ai_probe_timeout + 5) * 1000")
    while test (count $done) -lt (count $files)
        set -l elapsed (math (__ai_ms) - $t0)
        for i in (seq (count $files))
            contains -- $i $done; and continue
            set -l f $files[$i]
            if not test -f $f
                test $elapsed -lt $deadline; and continue
                printf "%s\t%s\tfail\t0\tno result (probe crashed)\n" (string split -m1 / -- $names[$i]) >$f
            end
            set -a done $i
            set -l fields (string split \t -- (command cat $f))
            test (count $fields) -ge 5; or continue
            set -l provider $fields[1]
            set -l model $fields[2]
            set -l status_type $fields[3]
            set -l ms $fields[4]
            set -l detail $fields[5]
            test $live -eq 1; and printf '\r\e[K' >&2

            switch $status_type
                case ok
                    test $quiet -eq 0; and printf "  %-13s %-24s %s ms\n" $provider $model $ms
                    set -a ok_records (printf "%s\t%s\t%s" $provider $model $ms)
                case skip
                    test $quiet -eq 0; and printf "  %-13s %-24s %s\n" $provider $model "skip ($detail)"
                case fail
                    test $quiet -eq 0; and printf "  %-13s %-24s %s\n" $provider $model "FAIL: $detail"
            end
        end
        test (count $done) -lt (count $files); or break
        if test $live -eq 1
            set -l waiting
            for i in (seq (count $files))
                contains -- $i $done; or set -a waiting $names[$i]
            end
            set -l spin (string sub -s (math -s0 "floor($elapsed / 100) % 4 + 1") -l 1 -- '|/-\\')
            printf '\r\e[K  %s %s/%s done · %ss · waiting: %s' $spin (count $done) (count $files) \
                (math -s1 "$elapsed / 1000") (string join ', ' -- $waiting | string shorten -m 60) >&2
        end
        command sleep 0.1
    end
    test $live -eq 1; and printf '\r\e[K' >&2
    wait $pids 2>/dev/null

    command rm -rf $tmpdir

    if test (count $ok_records) -eq 0
        test $quiet -eq 0; and echo "ai-bench: no working AI backend found (install/authenticate a CLI or set API keys)" >&2
        return 1
    end

    # Sort working backends in ascending order of latency
    set -l sorted (printf "%s\n" $ok_records | command sort -t\t -k3,3n)

    # Save full priority list to cache: line 1 is winner, subsequent lines are fallbacks
    set -l now (command date +%s)
    command rm -f $__ai_cache
    for rec in $sorted
        set -l f (string split \t $rec)
        printf "%s\t%s\t%s\t%s\n" $f[1] $f[2] $f[3] $now >> $__ai_cache
    end

    if test $quiet -eq 0
        set -l top (string split \t $sorted[1])
        echo ""
        echo "→ Winner: $top[1] / $top[2] ($top[3] ms)  [priority list cached: "(count $sorted)" backends]"
    end
end

# ----------------------------------------------------------------
# Returns all working backends in ranked priority order.
# Each entry is "<provider>\t<model>".
# ----------------------------------------------------------------
function __ai_backends
    set -l need_refresh 0
    if not test -f $__ai_cache
        set need_refresh 1
    else
        set -l age (math (command date +%s) - (path mtime $__ai_cache))
        if test $age -gt (math "$__ai_refresh_days * 86400")
            set need_refresh 1
        end
    end

    if test $need_refresh -eq 1
        echo "ai: benchmarking backends (first run / monthly refresh)…" >&2
        ai-bench --quiet
    end

    test -f $__ai_cache; or return 1

    for line in (command cat $__ai_cache)
        set -l f (string split \t $line)
        test (count $f) -lt 2; and set f (string split ' ' $line)
        test (count $f) -ge 2; or continue
        printf "%s\t%s\n" $f[1] $f[2]
    end
end

# Backwards compatibility helper
function __ai_backend
    set -l backends (__ai_backends)
    test (count $backends) -gt 0; or return 1
    echo $backends[1]
end

# ----------------------------------------------------------------
# Show, set, list, or manage the active AI backends and priority chain.
# ----------------------------------------------------------------
function ai-backend --description 'Show, set, list, or manage the active AI backends'
    set -l subcmd $argv[1]

    switch "$subcmd"
        case set pin
            if test (count $argv) -lt 3
                echo "Usage: ai-backend set <provider> <model>"
                echo "Example: ai-backend set openai-api gpt-4o-mini"
                return 1
            end
            set -l p $argv[2]
            set -l m (string join ' ' -- $argv[3..-1])
            if not __ai_available $p
                echo "Warning: provider '$p' does not appear available on this system." >&2
            end

            # Read existing backends to keep them as fallbacks
            set -l remaining
            if test -f $__ai_cache
                for line in (command cat $__ai_cache)
                    set -l f (string split \t $line)
                    test (count $f) -lt 2; and set f (string split ' ' $line)
                    test (count $f) -ge 2; or continue
                    if test "$f[1]" != "$p" -o "$f[2]" != "$m"
                        set -a remaining "$line"
                    end
                end
            end

            command mkdir -p (dirname $__ai_cache)
            set -l now (command date +%s)
            printf "%s\t%s\t0\t%s\n" $p "$m" $now > $__ai_cache
            for rem in $remaining
                printf "%s\n" $rem >> $__ai_cache
            end
            echo "✓ Pinned AI backend: $p / $m (placed at top of priority fallback chain)"

        case priority fallbacks
            if not test -f $__ai_cache
                echo "No backend cached yet — run: ai-bench"
                return 1
            end
            echo "Active Priority Fallback Chain:"
            set -l idx 1
            for line in (command cat $__ai_cache)
                set -l f (string split \t $line)
                test (count $f) -lt 2; and set f (string split ' ' $line)
                test (count $f) -ge 2; or continue
                set -l ms_str "$f[3] ms"
                test "$f[3]" = "0"; and set ms_str "pinned"
                if test $idx -eq 1
                    printf "  %d. %-13s %-24s (%s) [PRIMARY]\n" $idx $f[1] $f[2] $ms_str
                else
                    printf "  %d. %-13s %-24s (%s) [FALLBACK]\n" $idx $f[1] $f[2] $ms_str
                end
                set idx (math $idx + 1)
            end

        case list ls
            set -l no_cli 0
            __ai_cli_disabled; and set no_cli 1
            contains -- --no-cli $argv; and set no_cli 1
            contains -- --api-only $argv; and set no_cli 1
            contains -- --with-cli $argv; and set no_cli 0
            contains -- --all $argv; and set no_cli 0

            echo "Configured AI candidates:"
            test $no_cli -eq 1; and echo "  (CLI tools disabled via AI_DISABLE_CLI or --no-cli)"

            set -l active_p ""
            set -l active_m ""
            if test -f $__ai_cache
                set -l raw (command head -n1 $__ai_cache)
                set -l fields (string split \t $raw)
                test (count $fields) -lt 2; and set fields (string split ' ' $raw)
                set active_p $fields[1]
                set active_m $fields[2]
            end

            for cand in $__ai_candidates
                set -l parts (string split -m1 ':' $cand)
                set -l p $parts[1]
                set -l m $parts[2]

                if test $no_cli -eq 1; and __ai_is_cli $p
                    continue
                end

                set -l status_text "available"
                if not __ai_available $p
                    set status_text "unavailable"
                end

                if test "$p" = "$active_p" -a "$m" = "$active_m"
                    printf "  * %-13s %-24s [ACTIVE]\n" $p $m
                else
                    printf "    %-13s %-24s (%s)\n" $p $m $status_text
                end
            end

        case disable-cli
            set -Ux AI_DISABLE_CLI 1
            echo "✓ CLI tools disabled (AI_DISABLE_CLI=1)."
            echo "Only direct REST APIs (gemini-api, openai-api, anthropic-api) will be benchmarked and used."
            echo "Run 'ai-bench' to refresh the priority list with API-only models."

        case enable-cli
            set -Ue AI_DISABLE_CLI 2>/dev/null
            set -e AI_DISABLE_CLI 2>/dev/null  # also any global/exported copy
            echo "✓ CLI tools enabled (AI_DISABLE_CLI removed)."
            echo "Run 'ai-bench' to benchmark all providers."

        case reset clear
            command rm -f $__ai_cache
            echo "✓ AI backend cache cleared."
            echo "Running fresh benchmark..."
            ai-bench

        case -h --help help
            echo "Usage: ai-backend [COMMAND]"
            echo ""
            echo "Commands:"
            echo "  (no args)               Show active provider, stats, and fallback chain"
            echo "  priority                Show full ranked priority fallback chain"
            echo "  set <provider> <model>  Manually pin provider at top of priority chain"
            echo "  list [--no-cli]         List configured candidates and availability"
            echo "  disable-cli             Disable CLI tools (use only direct REST APIs)"
            echo "  enable-cli              Re-enable CLI tools in benchmark and dispatch"
            echo "  reset                   Clear cache and run fresh benchmark"

        case '*'
            if test (count $argv) -gt 0
                echo "Unknown subcommand: $subcmd"
                echo "Run 'ai-backend --help' for usage."
                return 1
            end

            if not test -f $__ai_cache
                echo "No backend cached yet — run: ai-bench"
                return 1
            end
            set -l raw (command head -n1 $__ai_cache)
            set -l f (string split \t $raw)
            test (count $f) -lt 4; and set f (string split ' ' $raw)
            echo "provider: $f[1]"
            echo "model:    $f[2]"
            if test "$f[3]" = "0"
                echo "latency:  pinned (manual)"
            else
                echo "latency:  $f[3] ms"
            end
            echo "selected: "(command date -d @$f[4] '+%Y-%m-%d %H:%M')

            set -l lines (command cat $__ai_cache)
            if test (count $lines) -gt 1
                echo ""
                echo "Priority Fallback Chain:"
                set -l idx 1
                for line in $lines
                    set -l row (string split \t $line)
                    test (count $row) -lt 2; and set row (string split ' ' $line)
                    test (count $row) -ge 2; or continue
                    set -l ms_str "$row[3] ms"
                    test "$row[3]" = "0"; and set ms_str "pinned"
                    if test $idx -eq 1
                        printf "  %d. %-13s %-24s (%s) [PRIMARY]\n" $idx $row[1] $row[2] $ms_str
                    else
                        printf "  %d. %-13s %-24s (%s) [FALLBACK]\n" $idx $row[1] $row[2] $ms_str
                    end
                    set idx (math $idx + 1)
                end
            end
    end
end

# ----------------------------------------------------------------
# Dispatch a prompt through the priority fallback chain.
# Tries the fastest working backend; if it fails, falls back to the next.
# ----------------------------------------------------------------
function __ai_dispatch --argument-names prompt timeout
    set -l backends (__ai_backends)
    if test (count $backends) -eq 0
        echo "Error: no AI backend available. Run ai-bench after configuring keys or CLIs." >&2
        return 1
    end

    set -l num_backends (count $backends)
    set -l idx 1

    for backend in $backends
        set -l b (string split \t $backend)
        set -l provider $b[1]
        set -l model $b[2]

        set -l out (__ai_invoke $provider $model "$prompt" $timeout 2>/dev/null | string collect)
        if test $pipestatus[1] -eq 0 -a -n "$out"
            # Model text is untrusted: drop escape sequences, other control
            # characters (newline and tab are kept) and zero-width/bidi marks,
            # so nothing it prints can restyle, move or hide text in your terminal.
            set out (string replace -ra -- '\e\[[0-9;?]*[ -/]*[@-~]|\e\][^\a\e]*(\a|\e\\\\)?|[\x00-\x08\x0b-\x1f\x7f\x{80}-\x{9f}\x{200b}-\x{200f}\x{202a}-\x{202e}\x{2060}-\x{2069}\x{feff}]' '' $out)
            printf '%s\n' $out
            return 0
        end

        # Current backend produced no output or errored out; fallback to next
        if test $idx -lt $num_backends
            set -l next_b (string split \t $backends[(math $idx + 1)])
            echo "ai: '$provider/$model' failed; falling back to '$next_b[1]/$next_b[2]'..." >&2
        end
        set idx (math $idx + 1)
    end

    echo "Error: all AI backends in priority fallback chain failed." >&2
    return 1
end

# ----------------------------------------------------------------
# Build (and memoize) the "what's installed" context for the model.
# Lists the tools from $__ai_known_tools that are actually on PATH, plus
# the interactive aliases that shadow legacy commands (so suggestions run
# correctly in this shell). Computed once per shell.
# ----------------------------------------------------------------
function __ai_tool_context
    set -q __ai_tools_cache; and echo "$__ai_tools_cache"; and return
    set -l present
    for t in $__ai_known_tools
        command -v $t >/dev/null 2>&1; and set -a present $t
    end
    # Describe the real machine so suggestions fit it (distro, terminal).
    set -l os Linux
    if test (uname) = Darwin
        set os "macOS "(command sw_vers -productVersion 2>/dev/null)
    else if test -r /etc/os-release
        set -l pretty (string match -r '^PRETTY_NAME="?([^"]*)"?' </etc/os-release)[2]
        test -n "$pretty"; and set os $pretty
    end
    set -l term ""
    set -q KITTY_WINDOW_ID; and set term ", kitty terminal"
    set -l ctx "Environment: $os, fish shell$term."
    test -n "$present"; and set ctx "$ctx Installed CLI tools (prefer these when they fit): "(string join ", " -- $present)"."
    # Package management: pick the AUR helper that's actually installed (some
    # distros ship paru, others yay) so install/search/remove suggestions are runnable.
    set -l aur
    command -v paru >/dev/null 2>&1; and set aur paru
    test -z "$aur"; and command -v yay >/dev/null 2>&1; and set aur yay
    if test -n "$aur"
        set ctx "$ctx Package management: use '$aur -S <pkg>' to install (handles official repos AND the AUR, no sudo needed), '$aur -Ss <term>' to search, '$aur -R <pkg>' to remove. Do NOT suggest other AUR helpers."
    else if command -v pacman >/dev/null 2>&1
        set ctx "$ctx Package management: use 'sudo pacman -S <pkg>' to install, 'pacman -Ss <term>' to search. No AUR helper is installed."
    else if command -v apt-get >/dev/null 2>&1
        set ctx "$ctx Package management: use 'sudo apt install <pkg>' to install, 'apt search <term>' to search. On Debian/Ubuntu, fd and bat may be installed as fdfind and batcat."
    else if command -v brew >/dev/null 2>&1
        set ctx "$ctx Package management: use 'brew install <pkg>' (no sudo), 'brew search <term>' to search."
    end
    # Modern-tool aliases active in interactive fish (these change syntax):
    set -l amap
    command -v eza >/dev/null 2>&1;   and set -a amap "ls=eza"
    command -v rg >/dev/null 2>&1;    and set -a amap "grep=rg"
    command -v fd >/dev/null 2>&1;    and set -a amap "find=fd"
    command -v sd >/dev/null 2>&1;    and set -a amap "sed=sd"
    command -v bat >/dev/null 2>&1;   and set -a amap "cat=bat"
    command -v dust >/dev/null 2>&1;  and set -a amap "du=dust"
    command -v procs >/dev/null 2>&1; and set -a amap "ps=procs"
    command -v btm >/dev/null 2>&1;   and set -a amap "top/htop=btm"
    test -n "$amap"; and set ctx "$ctx Note: these legacy names are aliased ("(string join ", " -- $amap)"); use the modern tool's native syntax, or prefix with 'command' for the original."
    set -g __ai_tools_cache "$ctx"
    echo "$ctx"
end

# ----------------------------------------------------------------
# Natural language OR a mistyped/broken command -> ONE runnable command.
# stdout = the bare command line (no explanation, no fences).
# Used by `ai`, Ctrl+Insert and Ctrl+G.
# ----------------------------------------------------------------
function __ai_suggest_command --argument-names q context
    set -l ctx (__ai_tool_context)
    set -l prompt "$ctx
The input below is either a natural-language request or a mistyped/broken shell command.
Reply with ONLY the single fish shell command that does what was meant: one line,
no explanation, no comments, no markdown fences. If it is a typo, give the corrected command.

Input: $q"
    test -n "$context"; and set prompt "$prompt

Context (piped input):
$context"
    set -l res (__ai_dispatch "$prompt" | string collect)
    test -n "$res"; or return 1

    # First line that is real code: skip fences, comments and blank lines,
    # and drop a leading "$ " prompt marker some models add.
    for l in (string split \n -- $res)
        set l (string trim -- $l)
        test -n "$l"; or continue
        string match -q '```*' -- $l; and continue
        string match -q '#*' -- $l; and continue
        set l (string replace -r '^\$\s+' '' -- $l)
        # Refuse control, zero-width and bidi characters: they could make the
        # preview show something other than what would run.
        string match -qr -- '[\x00-\x08\x0a-\x1f\x7f\x{80}-\x{9f}\x{200b}-\x{200f}\x{202a}-\x{202e}\x{2060}-\x{2069}\x{feff}]' $l; and return 1
        printf '%s\n' $l
        return 0
    end
    return 1
end

# Does a command look destructive? Only drives a warning in the preview.
function __ai_is_risky --argument-names cmd
    string match -qr -- '(^|[;&|(]\s*)(sudo|doas|rm\s+-\S*[rf]|dd\s|mkfs|shred|wipefs|fdisk|parted|chmod\s+-R|chown\s+-R|kill(all)?\s+-9|git\s+(push\s.*(-f\b|--force)|reset\s+--hard|clean\s+-\S*f)|podman\s+system\s+(prune|reset)|docker\s+system\s+prune)|>\s*/dev/(sd|nvme)|:\(\)\s*\{' "$cmd"
end

# Seams kept tiny so tests can replace them.
function __ai_is_tty
    isatty stdout; and test -r /dev/tty
end

function __ai_read_choice
    # One keypress straight from the terminal, so it works even when stdin
    # is a pipe (`cat err.log | ai fix this`). Ctrl+C / EOF -> ignore.
    set -l key
    # Failure must map to ignore, never to '' (which means Enter = accept).
    read -n 1 -s -P '' key </dev/tty 2>/dev/null; or begin
        echo i
        return 1
    end
    string lower -- "$key"
end

function __ai_remember --argument-names cmd
    # Put the command in history so ↑ recalls it.
    history append -- $cmd 2>/dev/null
end

# Put a command on the NEXT prompt's command line, cursor at the end, ready to
# edit or run. A running function can't touch the command line (the prompt
# isn't drawn yet), so a one-shot fish_prompt handler does it once the prompt
# is up. Outside an interactive shell there is no prompt: just print it.
function __ai_prefill --argument-names cmd
    if not status is-interactive
        printf '%s\n' $cmd
        return
    end
    set -g __ai_prefill_cmd $cmd
    function __ai_prefill_once --on-event fish_prompt
        functions -e __ai_prefill_once
        commandline -r -- $__ai_prefill_cmd
        commandline -C (string length -- "$__ai_prefill_cmd")
        set -e __ai_prefill_cmd
    end
end

# Render markdown for a human; plain text when piped or with --raw.
function __ai_render --argument-names raw text
    if test "$raw" = 1; or not isatty stdout
        printf '%s\n' $text
    else if command -v glow >/dev/null 2>&1
        printf '%s\n' $text | command glow -s dark - 2>/dev/null; or printf '%s\n' $text
    else if command -v bat >/dev/null 2>&1
        printf '%s\n' $text | command bat -l markdown --style=plain --paging=never 2>/dev/null; or printf '%s\n' $text
    else
        printf '%s\n' $text
    end
end

# Read piped stdin (if any) into $__ai_piped, capped so a huge log can't blow
# the model's context window. It sets a variable instead of printing because a
# command substitution `(…)` never receives the caller's stdin in fish.
set -g __ai_stdin_max 100000
function __ai_read_stdin
    set -g __ai_piped ''
    isatty stdin; and return 0
    set -l data
    read -z data
    set data (string trim -r -- "$data" | string collect)
    if test (string length -- "$data") -gt $__ai_stdin_max
        set data (string sub -l $__ai_stdin_max -- "$data" | string collect)
        set data "$data
[... input truncated to $__ai_stdin_max characters ...]"
    end
    set -g __ai_piped $data
end

# ----------------------------------------------------------------
# User-facing helpers (provider-agnostic).
#   ai <request | typo>     -> one command, then [a]ccept / [e]xecute / [i]gnore
#   explain <cmd | question> -> an explanation or an answer, rendered markdown
# ----------------------------------------------------------------
function ai --description 'AI: turn a request or mistyped command into one command (accept/execute/ignore)'
    switch "$argv[1]"
        case -h --help
            echo "Usage: ai <request or mistyped command...>"
            echo ""
            echo "Turns plain English, or a mistyped command, into ONE shell command and"
            echo "previews it. Then press:"
            echo "  a / Enter   accept   put the command on your prompt, ready to edit or run"
            echo "  e           execute  run it now"
            echo "  i / Esc     ignore   do nothing"
            echo ""
            echo "With no arguments, fixes the last command that failed."
            echo "When stdout is not a terminal, just prints the command."
            echo ""
            echo "Examples:"
            echo "  ai find files over 1GB in my home"
            echo "  ai gti stauts"
            echo "  cat build.log | ai fix this error"
            echo ""
            echo "For explanations and questions use: explain <command or question>"
            return 0
    end

    set -l q (string join ' ' -- $argv)
    __ai_read_stdin
    set -l piped "$__ai_piped"

    # Bare `ai` right after a failure: fix that command.
    if test -z "$q" -a -z "$piped"; and set -q __ai_last_status; and test "$__ai_last_status" != 0
        set q "This command failed with exit code $__ai_last_status, give the corrected command: $__ai_last_cmd"
    end

    if test -z "$q" -a -z "$piped"
        echo "Usage: ai <request or mistyped command...>" >&2
        echo "Run 'ai --help' for details, or 'explain' for answers." >&2
        return 1
    end
    test -z "$q"; and set q "Do what the piped input asks for."

    set -l cmd (__ai_suggest_command "$q" "$piped")
    if test -z "$cmd"
        echo "ai: no command suggested" >&2
        return 1
    end

    # Not a terminal (piped/captured): the command itself is the output.
    if not __ai_is_tty
        printf '%s\n' $cmd
        return 0
    end

    # Preview + choice. UI goes to stderr; only the accepted command hits stdout.
    echo >&2
    set_color --bold cyan >&2; printf '  ❯ %s\n' $cmd >&2; set_color normal >&2
    if __ai_is_risky "$cmd"
        set_color red >&2; printf '  ⚠ looks destructive, read it before executing\n' >&2; set_color normal >&2
    end
    set_color brblack >&2
    printf '  [a]ccept  [e]xecute  [i]gnore ' >&2
    set_color normal >&2

    set -l choice (__ai_read_choice)
    printf '\r\e[K' >&2

    switch "$choice"
        case a ''
            # '' is Enter. Not run: it waits on the next prompt for the user.
            __ai_prefill "$cmd"
            return 0
        case e
            __ai_remember "$cmd"
            set_color brblack >&2; printf '  running…\n' >&2; set_color normal >&2
            eval $cmd
            return $status
        case '*'
            # i, Esc, Ctrl+C or anything else: do nothing.
            return 0
    end
end

function explain --description 'AI: explain a command or answer a question (fastest backend)'
    set -l raw 0
    set -l parts
    for arg in $argv
        switch $arg
            case -h --help
                echo "Usage: explain [--raw] <command or question...>"
                echo ""
                echo "Explains a shell command, or answers a question, using the fastest"
                echo "AI backend. Output is rendered markdown (glow/bat) in a terminal."
                echo "Piped input is included as context."
                echo ""
                echo "Options:"
                echo "  --raw       Output raw markdown without formatting through glow or bat"
                echo "  -h, --help  Show this help message"
                echo ""
                echo "Examples:"
                echo "  explain tar -czf archive.tar.gz folder/"
                echo "  explain what is the difference between a hard and a soft link?"
                echo "  cat server.log | explain what error occurred here?"
                echo ""
                echo "To get a runnable command instead, use: ai <request>"
                return 0
            case --raw
                set raw 1
            case '*'
                set -a parts $arg
        end
    end

    set -l target (string join ' ' -- $parts)
    __ai_read_stdin
    set -l piped "$__ai_piped"
    if test -z "$target" -a -z "$piped"
        echo "Usage: explain [--raw] <command or question...>" >&2
        return 1
    end

    set -l ctx (__ai_tool_context)
    set -l prompt "$ctx
You are answering in a terminal. If the input is a shell command, explain what it
does and what each part and flag means. If it is a question, answer it directly.
Be concise; use short markdown (headings optional, code in fences).

Input: $target"
    test -n "$piped"; and set prompt "$prompt

Piped input:
$piped"

    set -l out (__ai_dispatch "$prompt" | string collect)
    test -n "$out"; or return 1
    __ai_render $raw "$out"
end

# ----------------------------------------------------------------
# Track interactive command executions for the AI fix helper (Ctrl+G).
# ----------------------------------------------------------------
function __ai_record_postexec --on-event fish_postexec --description 'Track last executed command and status for AI fix helper'
    set -g __ai_last_status $status
    set -g __ai_last_cmd $argv[1]
end

# ----------------------------------------------------------------
# Key-binding callbacks (wired up in fish_user_key_bindings).
#   Ctrl+Insert     -> rewrite the current buffer (NL) as a shell command
#   Ctrl+G (empty)  -> suggest a fix for the last failed command
# ----------------------------------------------------------------
function _ai_inline_command --description 'Rewrite the prompt buffer (NL) into a shell command with explanation'
    set -l q (commandline | string trim)
    test -z "$q"; and return

    # Provide immediate visual feedback while the model is thinking
    set_color --dim; echo -n " …thinking…"; set_color normal
    set -l cmd (__ai_suggest_command "$q")
    if test -n "$cmd"
        commandline -r -- $cmd
        commandline -C (string length -- "$cmd")
    else
        commandline -r -- $q
    end
    commandline -f repaint
end

function _ai_fix --description 'Ctrl+G: fix the last failed command when the prompt is empty'
    set -l buf (commandline | string trim)
    if test -n "$buf"
        commandline -f cancel-commandline   # non-empty line: behave like a cancel
        return
    end

    set -l last $__ai_last_cmd
    test -z "$last"; and set last $history[1]
    test -z "$last"; and return

    set -l st $__ai_last_status
    test -z "$st"; and set st 1

    # Provide immediate visual feedback while thinking
    set_color --dim; echo -n " …fixing ($last)…"; set_color normal

    set -l prompt
    if test "$st" != "0"
        set prompt "This shell command failed with exit code $st: $last . Give the corrected command."
    else
        set prompt "This shell command was executed: $last . Suggest a fix or improvement."
    end

    set -l fixed (__ai_suggest_command "$prompt")
    if test -n "$fixed"
        commandline -r -- $fixed
        commandline -C (string length -- "$fixed")
    else
        commandline -r -- ""
    end
    commandline -f repaint
end
