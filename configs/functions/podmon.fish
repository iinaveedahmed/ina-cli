# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function _podmon_hum --description 'Format a byte count as MiB or GiB'
    if test -z "$argv[1]"
        printf '%s' -
        return
    end
    set -l b (math -s0 "$argv[1]")
    if test $b -ge 1073741824
        printf '%.2f GiB' (math "$b / 1073741824")
    else
        printf '%.1f MiB' (math "$b / 1048576")
    end
end

function _podmon_field --description 'Print one numeric JSON field from a podman stats line: LINE KEY'
    # Builtins only (no `| head`): this runs dozens of times per frame.
    set -l r (string match -rg -- "\"$argv[2]\":([0-9.eE+-]+)" $argv[1])
    set -q r[1]; and echo $r[1]
end

function _podmon_label --description 'Value of a com.docker.compose.* label from a podman Labels string: LABELS KEY'
    set -l k (string escape --style=regex -- com.docker.compose.$argv[2])
    set -l r (string match -rg -- '(?:^|[ ,\[])'"$k"'[=:]([^, \]]+)' $argv[1])
    set -q r[1]; and echo $r[1]
end

function _podmon_sum --description 'Print the sum of the numeric arguments (0 if none)'
    set -l total 0
    for v in $argv
        set total (math "$total + $v")
    end
    echo $total
end

function _podmon_max --description 'Print the largest of FLOOR and the numeric arguments: FLOOR VALUES...'
    set -l m $argv[1]
    for v in $argv[2..-1]
        set m (math "max($m, $v)")
    end
    echo $m
end

function _podmon_spark --description 'Sparkline of the newest WIDTH values scaled LO..MAX: [--lo LO] MAX WIDTH VALUES...'
    set -l lo 0
    if test "$argv[1]" = --lo
        set lo $argv[2]
        set -e argv[1..2]
    end
    set -l max $argv[1]
    set -l width $argv[2]
    set -l vals $argv[3..-1]
    set -l ticks ▁ ▂ ▃ ▄ ▅ ▆ ▇ █
    set -l n (count $vals)
    if test $n -gt $width
        set vals $vals[(math $n - $width + 1)..-1]
        set n $width
    end
    set -l span (math "max($max - $lo, 0.000001)")
    set -l out ""
    if test $n -lt $width
        set out (string repeat -n (math $width - $n) ' ')
    end
    for v in $vals
        set -l idx (math "min(7, max(0, round(($v - $lo) / $span * 7))) + 1")
        set out "$out$ticks[$idx]"
    end
    printf '%s' $out
end

function _podmon_rspark --description 'Sparkline scaled to the visible window min..max, so steady values sit mid-height: WIDTH VALUES...'
    set -l width $argv[1]
    set -l vals $argv[2..-1]
    set -l n (count $vals)
    test $n -gt $width; and set vals $vals[(math $n - $width + 1)..-1]
    if not set -q vals[1]
        string repeat -n $width ' '
        return
    end
    set -l lo $vals[1]
    set -l hi $vals[1]
    for v in $vals
        set lo (math "min($lo, $v)")
        set hi (math "max($hi, $v)")
    end
    # Pad the range so a flat line renders mid-height and noise stays small.
    set -l pad (math "max(max(($hi - $lo) * 0.25, $hi * 0.02), 1)")
    _podmon_spark --lo (math "max(0, $lo - $pad)") (math "$hi + $pad") $width $vals
end

function _podmon_level --description 'Color name for a percentage: green, yellow (>=50) or red (>=80)'
    set -l p (math -s0 "$argv[1]")
    if test $p -ge 80
        echo red
    else if test $p -ge 50
        echo yellow
    else
        echo green
    end
end

function _podmon_logcolor --description 'Color escape for a log line: red for errors, yellow for warnings, else nothing'
    if string match -qri 'error|fatal|panic|exception|fail' -- $argv[1]
        set_color red
    else if string match -qri warn -- $argv[1]
        set_color yellow
    end
end

function _podmon_fmtlogs --description 'Format "NAME TIMESTAMP message" lines from stdin: merge by time, wrap to WIDTH, keep the last HEIGHT; one container gets no label column: WIDTH HEIGHT NAME:LABEL...'
    set -l width $argv[1]
    set -l height $argv[2]
    test $height -gt 0; or return
    set -l pairs $argv[3..-1]
    set -l palette cyan magenta blue green yellow brcyan brmagenta brblue brgreen
    set -l cnames
    set -l labels
    set -l lw 0
    for pair in $pairs
        set -l nl (string split -m1 ':' -- $pair)
        set -a cnames $nl[1]
        set -a labels $nl[2]
        set lw (math "min(14, max($lw, "(string length -- $nl[2])"))")
    end
    set -l single 0
    if test (count $cnames) -eq 1
        set single 1
        set lw 0
    end

    # "NAME TIMESTAMP message" -> "TIMESTAMP<tab>LABELINDEX<tab>message"
    # Command substitutions don't see a function's stdin; the read builtin does.
    read -z -l blob
    set -l merged
    # Logs are untrusted: after dropping colour codes, strip every remaining C0/C1
    # control character so OSC (clipboard, title) and other escapes can't reach
    # the terminal.
    for line in (string split -n \n -- $blob | string replace -ra '\e\[[0-9;?]*[A-Za-z]' '' \
            | string replace -a \t '    ' | string replace -ra '[\x00-\x08\x0b-\x1f\x7f\x{80}-\x{9f}]' '')
        if test $single = 1
            # podman omits the -n name prefix when given one container.
            set -l p (string split -m1 ' ' -- $line)
            set -a merged "$p[1]"\t1\t"$p[2]"
        else
            set -l p (string split -m2 ' ' -- $line)
            set -l j (contains -i -- $p[1] $cnames); or continue
            set -a merged "$p[2]"\t$j\t"$p[3]"
        end
    end
    set -q merged[1]; or return
    set merged (printf '%s\n' $merged | sort -s -t \t -k1,1 | tail -n $height)

    set -l N (set_color normal)
    set -l mw $width
    test $single = 1; or set mw (math "max(10, $width - $lw - 3)")
    set -l blank (string repeat -n (math "max(1, $lw)") ' ')
    set -l out
    for e in $merged
        set -l f (string split -m2 \t -- $e)
        set -l j $f[2]
        set -l msg $f[3]
        # Capture first: an empty command substitution would swallow the line.
        set -l mcol (_podmon_logcolor $msg)
        set -l prefix ""
        if test $single = 0
            set -l col $palette[(math "($j - 1) % "(count $palette)" + 1")]
            set prefix (set_color $col)(string pad -r -w $lw -- (string shorten -m $lw -- $labels[$j]))$N" │ "
        end
        while true
            set -a out "$prefix$mcol"(string sub -l $mw -- $msg)$N
            set msg (string sub -s (math $mw + 1) -- $msg)
            test $single = 1; or set prefix "$blank │ "
            test -n "$msg"; or break
        end
    end
    printf '%s\n' $out[(math "max(1, "(count $out)" - $height + 1)")..-1]
end

function _podmon_clogs --description 'Merged logs of containers, last HEIGHT screen lines at WIDTH: WIDTH HEIGHT NAME:LABEL...'
    set -l names (string split -f1 ':' -- $argv[3..-1])
    podman logs -n -t --tail $argv[2] $names 2>/dev/null | _podmon_fmtlogs $argv
end

function _podmon_logs --description 'Last HEIGHT screen lines of one container log, wrapped to WIDTH and coloured: NAME WIDTH HEIGHT'
    _podmon_clogs $argv[2] $argv[3] $argv[1]:$argv[1]
end

function _podmon_bg --description 'Run CMD in the background writing to FILE until process OWNER exits; prints a watcher pid to kill: OWNER FILE CMD...'
    # Backgrounded inside sh, not as a fish job: no job notices on the TUI, and
    # the watcher reaps CMD if podmon dies without cleaning up.
    command sh -c '
        owner=$1; out=$2; shift 2
        (
            "$@" >"$out" 2>/dev/null </dev/null &
            child=$!
            trap "kill \$child 2>/dev/null; exit 0" TERM
            while kill -0 "$owner" 2>/dev/null && kill -0 "$child" 2>/dev/null; do sleep 1; done
            kill "$child" 2>/dev/null
        ) >/dev/null 2>&1 </dev/null &
        echo $!
    ' sh $argv
end

function _podmon_api --description 'GET a libpod API path over the podman socket: SOCKET PATH'
    command curl -fsS --max-time 5 --unix-socket $argv[1] "http://d/v5.0.0/libpod/$argv[2]" 2>/dev/null
end

function _podmon_usage --description 'One line per container: "NAME|STATE|IMAGE_ID|VOLUME,...|NETWORK,..."'
    set -l ids (podman ps -aq 2>/dev/null)
    set -q ids[1]; or return 0
    podman container inspect --format '{{.Name}}|{{.State.Status}}|{{.Image}}|{{range .Mounts}}{{.Name}},{{end}}|{{range $k, $v := .NetworkSettings.Networks}}{{$k}},{{end}}' $ids 2>/dev/null
end

function _podmon_users --description 'Containers using a resource, as "NAME STATE" lines: KIND(images|volumes|networks) KEY USAGE_LINES...'
    set -l kind $argv[1]
    set -l key $argv[2]
    for line in $argv[3..-1]
        set -l f (string split '|' -- $line)
        test (count $f) -ge 5; or continue
        set -l hit 0
        switch $kind
            case images
                test "$f[3]" = "$key"; and set hit 1
            case volumes
                contains -- "$key" (string split -n ',' -- $f[4]); and set hit 1
            case networks
                contains -- "$key" (string split -n ',' -- $f[5]); and set hit 1
        end
        test $hit = 1; and echo "$f[1] $f[2]"
    end
end

function _podmon_can_remove --description 'Succeed if no container uses a resource, else print why not: KIND KEY LABEL USAGE_LINES...'
    set -l us (_podmon_users $argv[1] $argv[2] $argv[4..-1])
    set -l running
    set -q us[1]; and set running (string match -r '^.+(?= running$)' -- $us)
    if set -q running[1]
        echo "won't remove $argv[3]: used by running "(string join ', ' -- $running)" — stop it first"
        return 1
    else if set -q us[1]
        echo "won't remove $argv[3]: used by stopped "(string join ', ' -- (string replace -r ' \S+$' '' -- $us))" — remove those first"
        return 1
    else if test $argv[1] = networks; and test "$argv[2]" = podman
        echo "won't remove the default podman network"
        return 1
    end
end

function _podmon_res_rows --description 'Rows "KEY|NAME|SIZE|INFO" of one resource kind: images, volumes or networks'
    switch $argv[1]
        case images
            for l in (podman images --no-trunc --format '{{.ID}}|{{.Repository}}:{{.Tag}}|{{.Size}}|{{.CreatedSince}}' 2>/dev/null)
                string replace -r '^sha256:' '' -- $l | string replace '|<none>:<none>|' '|<none>|'
            end
        case volumes
            # Sizes come from the volume section of `podman system df -v`.
            set -l sizes
            set -l in 0
            for l in (podman system df -v 2>/dev/null)
                if string match -q 'Local Volumes*' -- $l
                    set in 1
                    continue
                end
                test $in = 1; or continue
                set -l w (string split -n ' ' -- $l)
                test (count $w) -eq 3; and test "$w[1]" != VOLUME; and set -a sizes "$w[1]=$w[3]"
            end
            for l in (podman volume ls --format '{{.Name}}|{{.Driver}}' 2>/dev/null)
                set -l f (string split '|' -- $l)
                set -l s (string match -- "$f[1]=*" $sizes)
                if set -q s[1]
                    set s (string replace -- "$f[1]=" '' $s[1])
                else
                    set s -
                end
                echo "$f[1]|$f[1]|$s|$f[2]"
            end
        case networks
            for l in (podman network ls --format '{{.Name}}|{{.Driver}}|{{range .Subnets}}{{.Subnet}} {{end}}' 2>/dev/null)
                set -l f (string split '|' -- $l)
                echo "$f[1]|$f[1]|-|$f[2] "(string trim -- "$f[3]")
            end
    end
end

function _podmon_confirm --description 'Ask "PROMPT [y/N]" on the cooked terminal, succeed on y: TTY_STATE TICK PROMPT'
    test -n "$argv[1]"; and stty $argv[1]
    printf '\e[?25h'
    read -P "$argv[3] [y/N] " -l ans
    printf '\e[?25l'
    stty -icanon -echo -isig min 0 time $argv[2]
    string match -qi y -- "$ans"
end

function podmon --description 'Live terminal dashboard for Podman containers and compose projects: CPU/memory graphs, live logs, shell/start/stop/restart/remove; Tab for images, volumes and networks'
    set -l once 0
    set -l show_all 0
    set -l sel_id
    set -l collapsed
    set -l msg
    set -l keep -120  # history length, as a negative index
    set -l h_cpu
    set -l h_mem
    set -l prev_t
    set -l last_key (date +%s.%N)
    set -l tick 5  # read timeout in tenths of a second
    set -l tick_label
    # Data is fetched on refresh ticks and after actions; navigation keys only
    # re-render from these cached copies, so they respond instantly.
    set -l need_fetch 1
    set -l ps_lines
    set -l stat_lines
    set -l log_cache
    set -l log_id
    set -l log_file
    set -l log_pid   # watcher of a `podman logs -f` follower
    set -l log_size -1
    set -l ev_pid    # watcher of a `podman events` stream
    set -l ev_size 0
    set -l ps_time 0
    set -l ps_gen 0
    set -l force_ps 1
    set -l last_frame
    set -l start_view

    for arg in $argv
        switch $arg
            case --once
                set once 1
            case -a --all
                set show_all 1
            case -r --resources
                set start_view images
            case -h --help
                echo "usage: podmon [--once] [-a|--all] [-r|--resources]"
                echo "keys: enter shell (or fold a compose project)  j/k or arrows move  s start/stop  r restart  d remove (stopped only)  l full logs  a all/running  tab images/volumes/networks  q quit"
                echo "resources (tab, or 2/3/4): enter inspect  d remove (unused only)  p prune unused  u pull image  r refresh  c/1/esc back to containers"
                return 0
            case '*'
                echo "podmon: unknown option: $arg" >&2
                return 2
        end
    end

    if not type -q podman
        echo "podmon: podman is not installed" >&2
        return 1
    end

    if test $once = 1; and test -n "$start_view"
        _podmon_resources --once --view $start_view
        return
    end

    set -l tty_state
    if test $once = 0
        if not isatty stdin
            echo "podmon: needs an interactive terminal (use --once for a snapshot)" >&2
            return 1
        end
        set tty_state (stty -g)
        # Single-key reads that give up after $tick tenths, so the view refreshes itself.
        stty -icanon -echo -isig min 0 time $tick
        # Alternate screen + hidden cursor; restored on exit.
        printf '\e[?1049h\e[?25l'
    end

    set -l tmpd (mktemp -d)

    # Prefer the API socket: no podman process per call (about 4x faster under
    # load). Fall back to the CLI when the socket, curl or jq is missing.
    set -l sock $XDG_RUNTIME_DIR/podman/podman.sock
    set -l use_api 0
    if test -S "$sock"; and type -q curl; and type -q jq
        _podmon_api $sock _ping >/dev/null; and set use_api 1
    end
    # Same "NAME|STATE|IMAGE|STATUS|LABELS" rows as `podman ps --format`; the
    # API leaves Status empty, so build "Up 3h 2m" / "Exited (0) 5m ago" here.
    set -l jq_ps 'def dur: floor as $s | if $s < 60 then "\($s)s" elif $s < 3600 then "\($s/60|floor)m" elif $s < 86400 then "\($s/3600|floor)h \($s%3600/60|floor)m" else "\($s/86400|floor)d \($s%86400/3600|floor)h" end;
        .[] | [.Names[0], .State, .Image,
          (if .State == "running" then "Up " + (now - .StartedAt | dur)
           elif .ExitedAt > 0 then "Exited (\(.ExitCode)) " + (now - .ExitedAt | dur) + " ago"
           else .State end),
          ((.Labels // {}) | to_entries | map("\(.key)=\(.value)") | join(","))]
        | map(tostring | gsub("[\\u0000-\\u001f\\u007f-\\u009f|]"; "?")) | join("|")'

    # Lifecycle events (not the constant health_status ones) tell us when the
    # container list changed, so it is not re-listed on every tick.
    if test $once = 0
        set ev_pid (_podmon_bg $fish_pid $tmpd/events podman events --filter type=container \
            --filter event=create --filter event=start --filter event=stop --filter event=die \
            --filter event=restart --filter event=remove --filter event=pause --filter event=unpause \
            --format '{{.Status}}')
    end

    while true
        set -l now (date +%s.%N)
        set -l fetched 0
        if test $need_fetch = 1
            set -l evs (test -f $tmpd/events; and command wc -c <$tmpd/events | string trim; or echo 0)
            set -l refresh_ps 0
            if test $force_ps = 1; or test "$evs" != "$ev_size"; or test (math -s0 "$now - $ps_time") -ge 30
                set refresh_ps 1
            end

            if test $use_api = 1
                set -l ok 1
                if test $refresh_ps = 1
                    set -l raw (_podmon_api $sock 'containers/json?all=true' | string collect); or set ok 0
                    test $ok = 1; and set ps_lines (printf '%s' $raw | jq -r $jq_ps)
                end
                if test $ok = 1
                    set -l raw (_podmon_api $sock 'containers/stats?stream=false' | string collect); or set ok 0
                    test $ok = 1; and set stat_lines (printf '%s' $raw | jq -c '.Stats[]?')
                end
                if test $ok = 0
                    set use_api 0
                    set refresh_ps 1
                    set msg "podman API socket unavailable — using the podman CLI"
                end
            end
            if test $use_api = 0
                # ps and stats in parallel: each is a full podman startup.
                if test $refresh_ps = 1
                    podman ps -a --format '{{.Names}}|{{.State}}|{{.Image}}|{{.Status}}|{{json .Labels}}' >$tmpd/ps 2>/dev/null &
                end
                podman stats --no-stream --format '{{json .}}' >$tmpd/stats 2>/dev/null &
                wait
                # Labels come JSON-quoted, so a newline inside one can't fake a row.
                test $refresh_ps = 1; and set ps_lines (string match -r '.+' <$tmpd/ps | string replace -r '\|"(.*)"$' '|$1')
                set stat_lines (string match -r '.+' <$tmpd/stats)
            end
            if test $refresh_ps = 1
                # Names, images, status and labels come from images we don't
                # control: replace control characters before they are rendered.
                set ps_lines (string replace -ra '[\x00-\x1f\x7f\x{80}-\x{9f}]' '?' -- $ps_lines)
                # Only real changes (events, actions) restart the log follower,
                # not the periodic uptime refresh.
                if test $force_ps = 1; or test "$evs" != "$ev_size"
                    set ps_gen (math $ps_gen + 1)
                end
                set ps_time $now
                set ev_size $evs
                set force_ps 0
            end
            set fetched 1
        end

        # ---- screen size and layout -----------------------------------------
        set -l cols 120
        set -l rows 40
        if test $once = 0
            set -l size (stty size 2>/dev/null | string split ' ')
            if set -q size[2]
                set rows $size[1]
                set cols $size[2]
            end
        else
            set -q COLUMNS; and test "$COLUMNS" -gt 0; and set cols $COLUMNS
            set -q LINES; and test "$LINES" -gt 0; and set rows $LINES
        end
        test $cols -lt 80; and set cols 80
        test $rows -lt 20; and set rows 20

        set -l lw $cols  # left (dashboard) width
        set -l rw 0      # right (log) width
        if test $cols -ge 130
            set lw (math "max(80, floor($cols * 0.55))")
            set rw (math "$cols - $lw - 2")
        end
        set -l body_h (math "$rows - 3")  # title + keys + message lines
        set -l gw (math "max(16, $lw - 22)")
        set -l sw (math "max(6, min(30, floor(($lw - 64) / 2)))")

        # ---- per-container stats and history --------------------------------
        set -l dt 0
        test -n "$prev_t"; and set dt (math "$now - $prev_t")
        set -l t_cpu 0
        set -l t_mem (_podmon_sum (for s in $stat_lines; _podmon_field $s MemUsage; end))
        set -l t_pids (_podmon_sum (for s in $stat_lines; _podmon_field $s PIDs; end))
        set -l n_running (count $stat_lines)

        set -l names
        set -l keys
        set -l states
        set -l images
        set -l uptimes
        set -l projs
        set -l svcs
        set -l dirs
        set -l cpus
        set -l mems
        set -l mperc
        set -l limits
        set -l pidl
        set -l all_projs  # compose project of every container, shown or not
        set -l all_states
        for line in $ps_lines
            set -l f (string split -m4 '|' -- $line)
            test (count $f) -ge 4; or continue
            set -l labels "$f[5]"
            set -l proj (_podmon_label $labels project)
            set -a all_projs "$proj"
            set -a all_states $f[2]
            set -l st (string match -- "*\"Name\":\"$f[1]\"*" $stat_lines)
            set -l k (string escape --style=var -- $f[1])

            # Keep history for every running container, shown or not.
            set -l c 0
            set -l m 0
            if test -n "$st"
                set m (_podmon_field $st MemUsage)
                set -l lc _pml_cpu_$k  # last computed CPU, reused between fetches
                if test $fetched = 0; and set -q $lc
                    set c $$lc
                else
                    # podman's CPU field is the average since start; use the
                    # CPUNano delta between samples for current usage instead.
                    set c (_podmon_field $st CPU)
                    set -l cn (_podmon_field $st CPUNano)
                    set -l cv _pmp_cpu_$k
                    if test (math -s0 "$dt * 1000") -gt 0; and set -q $cv; and test -n "$cn"
                        set c (math "max(0, ($cn - $$cv) / ($dt * 10000000))")
                    end
                    test -n "$cn"; and set $cv $cn
                    set $lc $c
                end
                set t_cpu (math "$t_cpu + $c")
            end
            if test -n "$st"; and test $fetched = 1
                for pair in cpu:$c mem:$m
                    set -l kv (string split ':' -- $pair)
                    set -l hv _pmh_$kv[1]_$k
                    set -a $hv $kv[2]
                    set -l tmp $$hv
                    set $hv $tmp[$keep..-1]
                end
            end

            if test $show_all = 0; and test "$f[2]" != running
                continue
            end
            set -l svc (_podmon_label $labels service)
            test -n "$svc"; or set svc $f[1]
            set -a names $f[1]
            set -a keys $k
            set -a states $f[2]
            set -a images $f[3]
            set -a uptimes $f[4]
            set -a projs "$proj"
            set -a svcs $svc
            set -a dirs "$(_podmon_label $labels project.working_dir)"
            if test -n "$st"
                set -a cpus $c
                set -a mems $m
                set -a mperc (_podmon_field $st MemPerc)
                set -a limits (_podmon_field $st MemLimit)
                set -a pidl (_podmon_field $st PIDs)
            else
                for lst in cpus mems mperc limits pidl
                    set -a $lst -
                end
            end
        end
        if test $fetched = 1
            set prev_t $now
            set -a h_cpu $t_cpu
            set -a h_mem $t_mem
            set h_cpu $h_cpu[$keep..-1]
            set h_mem $h_mem[$keep..-1]
        end

        # ---- compose projects: aggregates and history ------------------------
        set -l plist
        for p in $projs
            test -n "$p"; and not contains -- $p $plist; and set -a plist $p
        end
        set -l p_up
        set -l p_total
        set -l p_cpu
        set -l p_mem
        set -l p_pids
        set -l p_keys
        set -l p_dirs
        for p in $plist
            set -l up 0
            set -l total 0
            for i in (seq (count $all_projs))
                test "$all_projs[$i]" = $p; or continue
                set total (math $total + 1)
                test $all_states[$i] = running; and set up (math $up + 1)
            end
            set -l c 0
            set -l m 0
            set -l pp 0
            set -l d ""
            for i in (seq (count $names))
                test "$projs[$i]" = $p; or continue
                test -z "$d"; and set d $dirs[$i]
                test "$cpus[$i]" = -; and continue
                set c (math "$c + $cpus[$i]")
                set m (math "$m + $mems[$i]")
                set pp (math "$pp + $pidl[$i]")
            end
            set -l pk (string escape --style=var -- $p)
            for pair in cpu:$c mem:$m
                test $fetched = 1; or break
                set -l kv (string split ':' -- $pair)
                set -l hv _pmh_p$kv[1]_$pk
                set -a $hv $kv[2]
                set -l tmp $$hv
                set $hv $tmp[$keep..-1]
            end
            set -a p_up $up
            set -a p_total $total
            set -a p_cpu $c
            set -a p_mem $m
            set -a p_pids $pp
            set -a p_keys $pk
            set -a p_dirs "$d"
        end

        # ---- visible items: project rows, their services, then standalone ----
        set -l itype  # p (project) or c (container)
        set -l iref   # index into plist or names
        set -l iid    # stable id used to keep the selection
        for j in (seq (count $plist))
            set -a itype p
            set -a iref $j
            set -a iid p:$plist[$j]
            contains -- $plist[$j] $collapsed; and continue
            for i in (seq (count $names))
                test "$projs[$i]" = $plist[$j]; or continue
                set -a itype c
                set -a iref $i
                set -a iid c:$names[$i]
            end
        end
        for i in (seq (count $names))
            test -z "$projs[$i]"; or continue
            set -a itype c
            set -a iref $i
            set -a iid c:$names[$i]
        end

        set -l n (count $iid)
        set -l sel (contains -i -- "$sel_id" $iid; or echo 1)
        test $sel -gt $n; and set sel $n
        test $sel -lt 1; and set sel 1
        test $n -gt 0; and set sel_id $iid[$sel]

        # ---- adaptive refresh ------------------------------------------------
        # Fast right after a keypress, medium while containers are busy, slow when idle.
        set -l want 30
        set tick_label "3s idle"
        if test (math -s0 "($now - $last_key) * 1000") -lt 15000
            set want 5
            set tick_label "0.5s active"
        else if test (math -s0 "$t_cpu") -ge 5
            set want 10
            set tick_label "1s busy"
        end
        if test $want != $tick
            set tick $want
            test $once = 0; and stty time $tick
        end

        # ---- left column: dashboard -----------------------------------------
        set -l N (set_color normal)
        set -l B (set_color --bold)
        set -l DIM (set_color brblack)
        set -l L

        set -a L "$B Overview $N$DIM"(string repeat -n (math $lw - 11) ─)$N
        set -a L "  CPU   "(set_color (_podmon_level $t_cpu))(_podmon_spark (_podmon_max 10 $h_cpu) $gw $h_cpu)$N"  "(printf '%.1f%%' $t_cpu)
        set -a L "  MEM   "(set_color magenta)(_podmon_rspark $gw $h_mem)$N"  "(_podmon_hum $t_mem)
        set -a L "  $DIM""containers$N $n_running   $DIM""compose projects$N "(count $plist)"   $DIM""pids$N $t_pids"
        set -a L ""

        set -a L "$B Containers $N$DIM"(string repeat -n (math $lw - 13) ─)$N
        set -a L $DIM(printf '  %-24s %-8s %7s %s %10s %s %5s' NAME STATE CPU (string pad -r -w $sw history) MEM (string pad -r -w $sw history) PIDS)$N
        if test $n -gt 0
            for r in (seq $n)
                set -l mark "  "
                test $r -eq $sel; and set mark (set_color --bold yellow)"▶ "$N
                set -l nm
                set -l stxt
                set -l cpu_v -
                set -l mem_v -
                set -l pid_v -
                set -l hc
                set -l hm
                if test $itype[$r] = p
                    set -l j $iref[$r]
                    set -l fold ▾
                    contains -- $plist[$j] $collapsed; and set fold ▸
                    set nm (set_color --bold cyan)(string pad -r -w 24 -- (string shorten -m 24 -- "$fold $plist[$j]"))$N
                    set -l scol green
                    test $p_up[$j] -lt $p_total[$j]; and set scol yellow
                    test $p_up[$j] -eq 0; and set scol red
                    set stxt (set_color $scol)(string pad -r -w 8 -- "$p_up[$j]/$p_total[$j] up")$N
                    if test $p_up[$j] -gt 0
                        set cpu_v $p_cpu[$j]
                        set mem_v $p_mem[$j]
                        set pid_v $p_pids[$j]
                        set hc _pmh_pcpu_$p_keys[$j]
                        set hm _pmh_pmem_$p_keys[$j]
                    end
                else
                    set -l i $iref[$r]
                    set -l label $names[$i]
                    if test -n "$projs[$i]"
                        set -l branch ├
                        set -l next (math $r + 1)
                        if not set -q itype[$next]; or test $itype[$next] = p; or test "$projs[$iref[$next]]" != "$projs[$i]"
                            set branch └
                        end
                        set label "  $branch $svcs[$i]"
                    end
                    set nm (string pad -r -w 24 -- (string shorten -m 24 -- $label))
                    test $r -eq $sel; and set nm $B(set_color yellow)$nm$N
                    set -l scol yellow
                    test $states[$i] = running; and set scol green
                    test $states[$i] = exited; and set scol red
                    set stxt (set_color $scol)(string pad -r -w 8 -- (string shorten -m 8 -- $states[$i]))$N
                    if test "$cpus[$i]" != -
                        set cpu_v $cpus[$i]
                        set mem_v $mems[$i]
                        set pid_v $pidl[$i]
                        set hc _pmh_cpu_$keys[$i]
                        set hm _pmh_mem_$keys[$i]
                    end
                end
                if test "$cpu_v" = -
                    set -a L "$mark$nm $stxt "(printf '%7s %s %10s %s %5s' - (string pad -r -w $sw '') - (string pad -r -w $sw '') -)
                    continue
                end
                set -l ccol (_podmon_level $cpu_v)
                set -l cpu_txt (set_color $ccol)(printf '%7s' (printf '%.1f%%' $cpu_v))$N
                set -l cg (set_color $ccol)(_podmon_spark (_podmon_max 5 $$hc) $sw $$hc)$N
                set -l mg (set_color magenta)(_podmon_rspark $sw $$hm)$N
                set -a L "$mark$nm $stxt $cpu_txt $cg "(printf '%10s' (_podmon_hum $mem_v))" $mg "(printf '%5s' $pid_v)
            end
        else
            set -a L "  $DIM(no containers"(test $show_all = 1; or echo " running")")$N"
        end
        set -a L ""

        # ---- selected item: detail panel and log source ----------------------
        set -l log_head
        set -l log_pairs  # NAME:LABEL for a compose project, else empty
        set -l log_name   # single container
        if test $n -gt 0
            if test $itype[$sel] = p
                set -l j $iref[$sel]
                set -l p $plist[$j]
                set -l head " $p · compose "
                set -a L "$B$head$N$DIM"(string repeat -n (math "max(1, $lw - 1 - "(string length -V -- $head)")") ─)$N
                test -n "$p_dirs[$j]"; and set -a L "  $DIM""dir$N "(string shorten -m (math $lw - 8) -- $p_dirs[$j])
                set -a L "  $DIM""services$N $p_up[$j]/$p_total[$j] running"
                if test $p_up[$j] -gt 0
                    set -l hc _pmh_pcpu_$p_keys[$j]
                    set -l hm _pmh_pmem_$p_keys[$j]
                    set -a L "  CPU   "(set_color (_podmon_level $p_cpu[$j]))(_podmon_spark (_podmon_max 5 $$hc) $gw $$hc)$N"  "(printf '%.1f%%' $p_cpu[$j])
                    set -a L "  MEM   "(set_color magenta)(_podmon_rspark $gw $$hm)$N"  "(_podmon_hum $p_mem[$j])
                    set -a L "  $DIM""pids$N $p_pids[$j]"
                else
                    set -a L "  $DIM""not running — press s to start$N"
                end
                for i in (seq (count $names))
                    test "$projs[$i]" = $p; and set -a log_pairs "$names[$i]:$svcs[$i]"
                end
                set log_head " Logs · $p · "(count $log_pairs)" services "
            else
                set -l i $iref[$sel]
                set -l head " $names[$i] "
                set -a L "$B$head$N$DIM"(string repeat -n (math "max(1, $lw - 1 - "(string length -V -- $head)")") ─)$N
                test -n "$projs[$i]"; and set -a L "  $DIM""compose$N $projs[$i] / $svcs[$i]"
                set -a L "  $DIM""image$N "(string shorten -m (math $lw - 10) -- $images[$i])
                set -a L "  $DIM""status$N $uptimes[$i]"
                if test "$cpus[$i]" != -
                    set -l hc _pmh_cpu_$keys[$i]
                    set -l hm _pmh_mem_$keys[$i]
                    set -a L "  CPU   "(set_color (_podmon_level $cpus[$i]))(_podmon_spark (_podmon_max 5 $$hc) $gw $$hc)$N"  "(printf '%.1f%%' $cpus[$i])
                    set -a L "  MEM   "(set_color magenta)(_podmon_rspark $gw $$hm)$N"  "(_podmon_hum $mems[$i])
                    set -a L "  $DIM""limit$N "(_podmon_hum $limits[$i])" ("(printf '%.2f%%' $mperc[$i])")   $DIM""pids$N $pidl[$i]"
                else
                    set -a L "  $DIM""not running — press s to start$N"
                end
                set log_name $names[$i]
                set log_head " Logs · $names[$i] "
            end
        end

        # ---- right column: logs of the selected container or project ---------
        set -l R
        if test $rw -gt 0
            test -n "$log_head"; or set log_head " Logs "
            set -a R "$B"(string shorten -m $rw -- $log_head)"$N$DIM"(string repeat -n (math "max(1, $rw - "(string length -V -- $log_head)")") ─)$N
            set -l lp $log_pairs
            test -n "$log_name"; and set lp $log_name:$log_name
            set -l lh (math $body_h - 1)
            if test $once = 1
                set -q lp[1]; and set log_cache (_podmon_clogs $rw $lh $lp)
            else
                # Live: one `podman logs -f` follower per selection, restarted
                # when the selection, size or container list changes. Lines are
                # re-formatted only when the follower's file has grown.
                set -l want_id "$sel_id|$rw|$body_h|$lp|$ps_gen"
                if test "$want_id" != "$log_id"
                    test -n "$log_pid"; and kill $log_pid 2>/dev/null
                    set log_pid
                    set log_cache
                    set log_size -1
                    if set -q lp[1]
                        set log_file $tmpd/log.(random)
                        set log_pid (_podmon_bg $fish_pid $log_file podman logs -f -n -t --tail $lh (string split -f1 ':' -- $lp))
                        # Give the backlog a moment so the first frame isn't empty.
                        for i in 1 2 3 4
                            test -s $log_file; and break
                            sleep 0.05
                        end
                    end
                    set log_id $want_id
                end
                if test -n "$log_pid"
                    set -l s (test -f $log_file; and command wc -c <$log_file | string trim; or echo 0)
                    if test "$s" != "$log_size"
                        set log_cache (tail -n (math "$lh * 4") $log_file | _podmon_fmtlogs $rw $lh $lp)
                        set log_size $s
                    end
                end
            end
            set -a R $log_cache
        end

        # ---- compose frame --------------------------------------------------
        set -l mode running
        test $show_all = 1; and set mode all
        # Minute resolution, so an idle frame can be identical and skipped.
        set -l src CLI
        test $use_api = 1; and set src API
        set -l title " podmon · $(date +%H:%M) · $n_running running · showing $mode · ⟳ $tick_label · $src"
        set -l frame (set_color --reverse cyan)(string pad -r -w $cols -- (string shorten -m $cols -- $title))$N

        set -l sep "$DIM│$N "
        for i in (seq $body_h)
            set -l left ""
            set -q L[$i]; and set left $L[$i]
            if test $rw -gt 0
                set -l gap (math "$lw - "(string length -V -- $left))
                test $gap -gt 0; and set left "$left"(string repeat -n $gap ' ')
                set -l right ""
                set -q R[$i]; and set right $R[$i]
                set -a frame "$left$sep$right"
            else
                set -a frame $left
            end
        end

        set -l K (set_color --bold cyan)
        set -a frame " $K⏎$N shell/fold  $K↑↓$N/$K""j k$N move  $K""s$N start/stop  $K""r$N restart  $K""d$N remove  $K""l$N full logs  $K""a$N all/running  $K⇥$N images/volumes/networks  $K""q$N quit"
        set -a frame " "(set_color yellow)"$msg"$N

        if test $once = 1
            printf '%s\n' $frame
            break
        end
        # Skip identical frames: no terminal work while nothing changes.
        set -l frame_str (string join \n -- $frame | string collect)
        if test "$frame_str" != "$last_frame"
            # Exactly $rows lines, the last without a newline, so the screen never scrolls.
            printf '\e[H'
            printf '%s\e[K\n' $frame[1..-2]
            printf '%s\e[K' $frame[-1]
            printf '\e[J'
            set last_frame $frame_str
        end

        # ---- input ----------------------------------------------------------
        set -l code
        if test -n "$start_view"
            set code 09  # --resources: open the resources screen right away
            set start_view
        else
            set code (dd bs=1 count=1 2>/dev/null | od -An -tx1 | string trim)
        end
        set -l key
        switch "$code"
            case ''
                # timeout: just refresh
            case 09
                set key tab
            case 0a 0d
                set key enter
            case 03
                set key q
            case 1b
                set -l rest (dd bs=1 count=2 2>/dev/null | od -An -tx1 | string replace -a ' ' '')
                switch "$rest"
                    case 5b41
                        set key k
                    case 5b42
                        set key j
                end
            case '*'
                set key (printf "\x$code")
        end
        # A timeout means "refresh"; keys re-render from cached data unless
        # they change something (actions below set need_fetch back to 1).
        if test -n "$code"
            set last_key (date +%s.%N)
            set need_fetch 0
        else
            set need_fetch 1
        end

        # What the keys act on: one container, or every container of a project.
        set -l is_proj 0
        set -l target
        set -l members
        if test $n -gt 0
            if test $itype[$sel] = p
                set is_proj 1
                set target $plist[$iref[$sel]]
                # Members (incl. stopped ones) are looked up only for s/r below.
                if contains -- "$key" s r
                    set members (podman ps -a --filter label=com.docker.compose.project=$target --format '{{.Names}}' 2>/dev/null)
                end
            else
                set target $names[$iref[$sel]]
                set members $target
            end
        end

        set msg
        switch "$key"
            case tab 2 3 4
                set -l rv images
                test "$key" = 3; and set rv volumes
                test "$key" = 4; and set rv networks
                _podmon_resources --view $rv -- $tty_state; or break
                stty -icanon -echo -isig min 0 time $tick
                set last_key (date +%s.%N)
                set need_fetch 1
                set force_ps 1
                set last_frame
            case j
                test $sel -lt $n; and set sel_id $iid[(math $sel + 1)]
            case k
                test $sel -gt 1; and set sel_id $iid[(math $sel - 1)]
            case enter
                if test $is_proj = 1
                    if contains -- $target $collapsed
                        set -e collapsed[(contains -i -- $target $collapsed)]
                    else
                        set -a collapsed $target
                    end
                else if test -n "$target"
                    if test $states[$iref[$sel]] = running
                        stty $tty_state
                        printf '\e[?25h\e[?1049l'
                        set_color --bold cyan
                        echo "podmon: shell in $target — type exit to return"
                        set_color normal
                        podman exec -it $target sh -c 'if command -v bash >/dev/null 2>&1; then exec bash; else exec sh; fi'
                        printf '\e[?1049h\e[?25l'
                        stty -icanon -echo -isig min 0 time $tick
                        set last_key (date +%s.%N)
                        set need_fetch 1
                        set force_ps 1
                        set last_frame
                        set msg "back from $target"
                    else
                        set msg "$target is not running (s to start)"
                    end
                end
            case s
                if set -q members[1]
                    set need_fetch 1
                    set force_ps 1
                    set -l running 0
                    if test $is_proj = 1
                        test $p_up[$iref[$sel]] -gt 0; and set running 1
                    else
                        test $states[$iref[$sel]] = running; and set running 1
                    end
                    if test $running = 1
                        podman stop $members >/dev/null 2>&1; and set msg "stopped $target"; or set msg "stop failed: $target"
                    else
                        podman start $members >/dev/null 2>&1; and set msg "started $target"; or set msg "start failed: $target"
                    end
                end
            case r
                if set -q members[1]
                    set need_fetch 1
                    set force_ps 1
                    podman restart $members >/dev/null 2>&1; and set msg "restarted $target"; or set msg "restart failed: $target"
                end
            case d
                if test $is_proj = 1
                    set msg "won't remove a whole compose project — select a service, or use podman-compose down"
                else if test -n "$target"
                    # Never remove a running container: re-check its state now,
                    # since it may have started since the last refresh.
                    set -l st (podman container inspect --format '{{.State.Status}}' $target 2>/dev/null)
                    if test "$st" = running; or test "$states[$iref[$sel]]" = running
                        set msg "won't remove running $target — stop it first (s)"
                    else if _podmon_confirm "$tty_state" $tick "remove $target?"
                        podman rm $target >/dev/null 2>&1; and set msg "removed $target"; or set msg "remove failed: $target"
                    else
                        set msg "remove cancelled"
                    end
                    set need_fetch 1
                    set force_ps 1
                    set last_frame
                end
            case l
                if test -n "$target"
                    stty $tty_state
                    if set -q log_pairs[1]
                        _podmon_clogs 1000 300 $log_pairs | less -R
                    else
                        podman logs --tail 300 $target 2>&1 | less -R
                    end
                    stty -icanon -echo -isig min 0 time $tick
                    set need_fetch 1
                    set last_frame
                end
            case a
                set show_all (math 1 - $show_all)
            case q
                break
        end
    end

    # Stop the background followers (their watchers also exit with podmon).
    for pid in $log_pid $ev_pid
        kill $pid 2>/dev/null
    end
    command rm -rf $tmpd
    if test $once = 0
        stty $tty_state
        printf '\e[?25h\e[?1049l'
    end
end

function _podmon_resources --description 'podmon screen for images, volumes and networks: [--once] [--view images|volumes|networks] [-- TTY_STATE]; returns 1 when the user quits podmon'
    argparse once 'view=' -- $argv; or return 2
    set -l views images volumes networks
    set -l titles Images Volumes Networks
    set -l once 0
    set -q _flag_once; and set once 1
    set -l v 1
    if set -q _flag_view
        set v (contains -i -- $_flag_view $views)
        or begin
            echo "podmon: unknown view: $_flag_view" >&2
            return 2
        end
    end
    set -l tty_state $argv[1]
    set -l tick 50  # refresh every 5s while idle
    set -l sel_keys '' '' ''
    set -l msg
    set -l need_fetch 1
    set -l last_frame
    set -l usage
    set -l r_images
    set -l r_volumes
    set -l r_networks
    set -l ctl '[\x00-\x1f\x7f\x{80}-\x{9f}]'
    test $once = 0; and stty -icanon -echo -isig min 0 time $tick

    while true
        if test $need_fetch = 1
            # Names and labels come from images we don't control: replace
            # control characters before they are rendered.
            set usage (_podmon_usage | string replace -ra $ctl '?')
            set r_images (_podmon_res_rows images | string replace -ra $ctl '?')
            set r_volumes (_podmon_res_rows volumes | string replace -ra $ctl '?')
            set r_networks (_podmon_res_rows networks | string replace -ra $ctl '?')
            set need_fetch 0
        end
        set -l kind $views[$v]
        set -l rv r_$kind
        set -l rows $$rv

        # ---- per-row usage --------------------------------------------------
        set -l keys
        set -l names
        set -l sizes
        set -l infos
        set -l nrun  # running containers using the row
        set -l nall  # all containers using the row
        set -l who   # "name (state), ..."
        for row in $rows
            set -l f (string split -m3 '|' -- $row)
            test (count $f) -ge 4; or continue
            set -a keys $f[1]
            set -a names $f[2]
            set -a sizes $f[3]
            set -a infos $f[4]
            set -l us (_podmon_users $kind $f[1] $usage)
            if set -q us[1]
                set -a nrun (count (string match -- '* running' $us))
                set -a nall (count $us)
                set -a who (string join ', ' -- (string replace -r '^(.*) (\S+)$' '$1 ($2)' -- $us))
            else
                set -a nrun 0
                set -a nall 0
                set -a who ''
            end
        end
        set -l n (count $keys)
        set -l sel (contains -i -- "$sel_keys[$v]" $keys; or echo 1)
        test $sel -gt $n; and set sel $n
        test $n -gt 0; and set sel_keys[$v] $keys[$sel]

        # ---- screen size ----------------------------------------------------
        set -l cols 120
        set -l lines 40
        if test $once = 0
            set -l size (stty size 2>/dev/null | string split ' ')
            if set -q size[2]
                set lines $size[1]
                set cols $size[2]
            end
        else
            set -q COLUMNS; and test "$COLUMNS" -gt 0; and set cols $COLUMNS
            set -q LINES; and test "$LINES" -gt 0; and set lines $LINES
        end
        test $cols -lt 80; and set cols 80
        test $lines -lt 20; and set lines 20

        set -l N (set_color normal)
        set -l B (set_color --bold)
        set -l DIM (set_color brblack)
        set -l nw (math "max(24, $cols - 62)")  # name column width
        set -l body_h (math "$lines - 3")
        set -l detail_h 6
        set -l list_h (math "$body_h - 4 - $detail_h")

        # ---- tabs and list --------------------------------------------------
        set -l L
        set -l tabs " $DIM""1 Containers$N"
        for j in 1 2 3
            set -l rj r_$views[$j]
            set -l label "$(math $j + 1) $titles[$j] ("(count $$rj)")"
            if test $j = $v
                set tabs "$tabs   "(set_color --bold --reverse yellow)" $label "$N
            else
                set tabs "$tabs   $DIM$label$N"
            end
        end
        set -a L $tabs
        set -a L ""
        set -l info_h DRIVER
        test $kind = images; and set info_h CREATED
        set -a L $DIM(printf '  %-*s %10s  %-22s %s' $nw NAME SIZE $info_h 'USED BY')$N
        set -l top 1
        test $sel -gt $list_h; and set top (math "$sel - $list_h + 1")
        if test $n -eq 0
            set -a L "  $DIM(no "(string lower $titles[$v])")$N"
        else
            for r in (seq $top (math "min($n, $top + $list_h - 1)"))
                set -l mark "  "
                set -l nm (string pad -r -w $nw -- (string shorten -m $nw -- $names[$r]))
                if test $r -eq $sel
                    set mark (set_color --bold yellow)"▶ "$N
                    set nm $B(set_color yellow)$nm$N
                end
                set -l use
                if test $nrun[$r] -gt 0
                    set use (set_color green)"$nrun[$r] running"$N
                    set -l stopped (math $nall[$r] - $nrun[$r])
                    test $stopped -gt 0; and set use "$use$DIM, $stopped stopped$N"
                else if test $nall[$r] -gt 0
                    set use (set_color yellow)"$nall[$r] stopped"$N
                else if test "$names[$r]" = '<none>'
                    set use "$DIM""dangling$N"
                else
                    set use "$DIM""unused$N"
                end
                set -a L "$mark$nm "(printf '%10s  ' $sizes[$r])(string pad -r -w 22 -- (string shorten -m 22 -- $infos[$r]))" $use"
            end
        end
        while test (count $L) -lt (math "$body_h - $detail_h")
            set -a L ""
        end

        # ---- detail of the selection ----------------------------------------
        if test $n -gt 0
            set -l head " $names[$sel] "
            set -a L "$B"(string shorten -m (math $cols - 2) -- $head)"$N$DIM"(string repeat -n (math "max(1, $cols - 1 - "(string length -V -- (string shorten -m (math $cols - 2) -- $head))")") ─)$N
            set -l id $keys[$sel]
            test $kind = images; and set id (string sub -l 12 -- $id)
            set -a L "  $DIM""id$N $id   $DIM""size$N $sizes[$sel]   $DIM"(string lower $info_h)"$N $infos[$sel]"
            if test -n "$who[$sel]"
                set -a L "  $DIM""used by$N "(string shorten -m (math $cols - 12) -- $who[$sel])
            else
                set -a L "  $DIM""used by$N none"
            end
            if test $nrun[$sel] -gt 0
                set -a L "  "(set_color red)"in use by a running container — can't be removed (stop it first)"$N
            else if test $nall[$sel] -gt 0
                set -a L "  "(set_color yellow)"used by stopped containers — remove those first"$N
            else if test $kind = networks; and test "$keys[$sel]" = podman
                set -a L "  $DIM""default network — can't be removed$N"
            else
                set -a L "  "(set_color green)"not in use — d removes it"$N
            end
        end

        # ---- frame ----------------------------------------------------------
        set -l title " podmon · $titles[$v] · $(date +%H:%M) · $n items"
        set -l frame (set_color --reverse cyan)(string pad -r -w $cols -- (string shorten -m $cols -- $title))$N
        for i in (seq $body_h)
            set -l line ""
            set -q L[$i]; and set line $L[$i]
            set -a frame $line
        end
        set -l K (set_color --bold cyan)
        set -l keyline " $K⇥$N/$K←→$N views  $K↑↓$N/$K""j k$N move  $K⏎$N inspect  $K""d$N remove  $K""p$N prune unused"
        test $kind = images; and set keyline "$keyline  $K""u$N pull"
        set -a frame "$keyline  $K""r$N refresh  $K""c$N containers  $K""q$N quit"
        set -a frame " "(set_color yellow)"$msg"$N

        if test $once = 1
            printf '%s\n' $frame
            return 0
        end
        set -l frame_str (string join \n -- $frame | string collect)
        if test "$frame_str" != "$last_frame"
            printf '\e[H'
            printf '%s\e[K\n' $frame[1..-2]
            printf '%s\e[K' $frame[-1]
            printf '\e[J'
            set last_frame $frame_str
        end

        # ---- input ----------------------------------------------------------
        set -l code (dd bs=1 count=1 2>/dev/null | od -An -tx1 | string trim)
        set -l key
        switch "$code"
            case ''
                set need_fetch 1
            case 09
                set key next
            case 0a 0d
                set key enter
            case 03
                set key q
            case 1b
                set -l rest (dd bs=1 count=2 2>/dev/null | od -An -tx1 | string replace -a ' ' '')
                switch "$rest"
                    case 5b41
                        set key k
                    case 5b42
                        set key j
                    case 5b43
                        set key next
                    case 5b44 5b5a
                        set key prev
                    case ''
                        set key c
                end
            case '*'
                set key (printf "\x$code")
        end

        set msg
        set -l target
        set -l label
        if test $n -gt 0
            set target $keys[$sel]
            set label $names[$sel]
        end
        switch "$key"
            case j
                test $sel -lt $n; and set sel_keys[$v] $keys[(math $sel + 1)]
            case k
                test $sel -gt 1; and set sel_keys[$v] $keys[(math $sel - 1)]
            case next
                test $v -eq 3; and return 0
                set v (math $v + 1)
            case prev
                test $v -eq 1; and return 0
                set v (math $v - 1)
            case 1 c
                return 0
            case 2 3 4
                set v (math $key - 1)
            case q
                return 1
            case r
                set need_fetch 1
            case enter
                if test -n "$target"
                    stty $tty_state
                    podman (string replace -r 's$' '' -- $kind) inspect $target 2>&1 | less -R
                    stty -icanon -echo -isig min 0 time $tick
                    set last_frame
                end
            case d
                test -n "$target"; or continue
                # Re-check usage now: a container may have started since the last refresh.
                set -l why (_podmon_can_remove $kind $target $label (_podmon_usage))
                if set -q why[1]
                    set msg $why
                else
                    # A tagged image is untagged by name, so other tags of the same image stay.
                    set -l ref $target
                    test $kind = images; and test "$label" != '<none>'; and set ref $label
                    set -l what (string replace -r 's$' '' -- $kind)
                    set -l warn
                    test $kind = volumes; and set warn " — its data ($sizes[$sel]) is deleted"
                    if _podmon_confirm "$tty_state" $tick "remove $what $label$warn?"
                        set -l err (podman $what rm $ref 2>&1)
                        and set msg "removed $what $label"
                        or set msg "remove failed: "(string shorten -m 100 -- "$err[-1]")
                    else
                        set msg "remove cancelled"
                    end
                    set need_fetch 1
                end
                set last_frame
            case p
                # podman's prune only removes what no container (running or
                # stopped) uses; the count shown is from the same rule.
                set -l cnt 0
                for r in (seq $n)
                    test $nall[$r] -eq 0; or continue
                    test $kind = images; and test "$names[$r]" != '<none>'; and continue
                    test $kind = networks; and test "$keys[$r]" = podman; and continue
                    set cnt (math $cnt + 1)
                end
                set -l what (string replace -r 's$' '' -- $kind)
                set -l desc "$cnt unused $kind"
                test $kind = images; and set desc "$cnt dangling images"
                if test $cnt -eq 0
                    set msg "nothing to prune"
                else if _podmon_confirm "$tty_state" $tick "prune $desc"(test $kind = volumes; and echo " (their data is deleted)")"?"
                    set -l err (podman $what prune -f 2>&1)
                    and set msg "pruned $desc"
                    or set msg "prune failed: "(string shorten -m 100 -- "$err[-1]")
                    set need_fetch 1
                else
                    set msg "prune cancelled"
                end
                set last_frame
            case u
                if test $kind = images; and test -n "$target"
                    if test "$label" = '<none>'
                        set msg "a dangling image has no name to pull"
                    else
                        stty $tty_state
                        printf '\e[?25h\e[?1049l'
                        podman pull $label
                        read -P "press Enter to return to podmon " -l _
                        printf '\e[?1049h\e[?25l'
                        stty -icanon -echo -isig min 0 time $tick
                        set need_fetch 1
                        set last_frame
                    end
                end
        end
    end
end
