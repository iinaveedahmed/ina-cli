# Tests for podmon. podman is stubbed with a fish function (type -q sees it).
register_coverage podmon

# The stubs force the CLI path: a real API socket on the test machine would
# otherwise be used instead of the stubbed podman.
function _podmon_no_api
    function _podmon_api
        return 7
    end
end

function _podmon_stub_podman
    _podmon_no_api
    function podman
        switch $argv[1]
            case ps
                echo 'web|running|nginx:latest|Up 2 hours'
                echo 'db|exited|postgres:16|Exited (0) 3 hours ago'
            case logs
                # Like podman with one container: no name prefix, -t adds a timestamp.
                echo '2026-01-01T00:00:00Z web started'
                echo '2026-01-01T00:00:01Z ERROR: db unreachable'
            case stats
                echo '{"Name":"web","CPU":12.5,"CPUNano":5000000000,"MemUsage":104857600,"MemLimit":1073741824,"MemPerc":9.7,"Network":{"eth0":{"RxBytes":1048576,"TxBytes":2097152}},"PIDs":7}'
        end
    end
end

# podmon --once output with colour escapes stripped, as one string.
function _podmon_plain
    string join ' ' -- (podmon --once $argv 2>&1 | string replace -ra '\e\[[0-9;?]*[A-Za-z]' '')
end

function test_podmon_defined_with_description
    source configs/functions/podmon.fish
    assert_defined podmon
    assert_has_description podmon
end

function test_podmon_once_shows_running_only
    source configs/functions/podmon.fish
    _podmon_stub_podman
    set -l out (_podmon_plain)
    assert_contains "$out" web
    assert_contains "$out" running
    assert_not_contains "$out" exited
end

function test_podmon_once_all_includes_stopped
    source configs/functions/podmon.fish
    _podmon_stub_podman
    set -l out (_podmon_plain --all)
    assert_contains "$out" db
    assert_contains "$out" exited
    assert_contains "$out" "showing all"
end

function test_podmon_once_shows_per_container_stats
    source configs/functions/podmon.fish
    _podmon_stub_podman
    set -l out (_podmon_plain)
    assert_contains "$out" 12.5%
    assert_contains "$out" "100.0 MiB"
    assert_contains "$out" "limit 1.00 GiB (9.70%)"
    assert_not_contains "$out" "NET"
end

function test_podmon_once_shows_combined_totals
    source configs/functions/podmon.fish
    _podmon_stub_podman
    set -l out (_podmon_plain)
    assert_contains "$out" "1 running"
    assert_contains "$out" "containers 1"
    assert_contains "$out" "pids 7"
end

function test_podmon_once_draws_graphs
    source configs/functions/podmon.fish
    _podmon_stub_podman
    set -l out (_podmon_plain)
    assert_match '[▁▂▃▄▅▆▇█]' "$out"
end

function test_podmon_enter_execs_shell
    source configs/functions/podmon.fish
    set -l body (functions podmon | string collect)
    assert_contains "$body" "podman exec -it"
    assert_contains "$body" "case enter"
end

function test_podmon_rejects_unknown_option
    source configs/functions/podmon.fish
    _podmon_stub_podman
    podmon --bogus >/dev/null 2>&1
    assert_status 2 $status "unknown option should exit 2"
end

function test_podmon_help_lists_keys
    source configs/functions/podmon.fish
    set -l out (podmon --help 2>&1)
    assert_contains "$out" "enter shell"
    assert_contains "$out" "s start/stop"
    assert_contains "$out" "--once"
end

function test_podmon_humanizes_bytes
    source configs/functions/podmon.fish
    assert_eq "1.0 MiB" (_podmon_hum 1048576)
    assert_eq "2.00 GiB" (_podmon_hum 2147483648)
    assert_eq - (_podmon_hum "")
end

function test_podmon_sparkline_scales_and_pads
    source configs/functions/podmon.fish
    assert_eq " ▁▅█" (_podmon_spark 10 4 0 5 10)
    assert_eq "▁█" (_podmon_spark 10 2 0 0 10)
    assert_eq "▅▅▅" (_podmon_rspark 3 50 50 50)
end

function test_podmon_once_shows_log_column_when_wide
    source configs/functions/podmon.fish
    _podmon_stub_podman
    set -lx COLUMNS 160
    set -l out (_podmon_plain)
    assert_contains "$out" "Logs · web"
    assert_contains "$out" "web started"
    assert_contains "$out" "ERROR: db unreachable"
end

function test_podmon_once_hides_log_column_when_narrow
    source configs/functions/podmon.fish
    _podmon_stub_podman
    set -lx COLUMNS 100
    set -l out (_podmon_plain)
    assert_not_contains "$out" "Logs ·"
end

function test_podmon_logs_wrap_and_colour_errors
    source configs/functions/podmon.fish
    _podmon_stub_podman
    set -l lines (_podmon_logs web 5 10)
    assert_eq "web s" (string replace -ra '\e\[[0-9;]*m' '' -- $lines[1])
    assert_contains (string join ' ' -- $lines) (set_color red)
end

function test_podmon_starts_in_fast_refresh
    source configs/functions/podmon.fish
    _podmon_stub_podman
    assert_contains (_podmon_plain) "0.5s active"
end

# A compose project "shop" (api + db) plus nothing else.
function _podmon_stub_compose
    _podmon_no_api
    function podman
        switch $argv[1]
            case ps
                if contains -- --filter $argv
                    echo shop_api_1
                    echo shop_db_1
                    return
                end
                echo 'shop_api_1|running|api:1|Up 1 hour|com.docker.compose.project=shop,com.docker.compose.project.working_dir=/srv/shop,com.docker.compose.service=api'
                echo 'shop_db_1|running|postgres:16|Up 1 hour|com.docker.compose.project=shop,com.docker.compose.service=db'
            case stats
                echo '{"Name":"shop_api_1","CPU":2,"MemUsage":1048576,"MemLimit":1073741824,"MemPerc":0.1,"PIDs":3}'
                echo '{"Name":"shop_db_1","CPU":3,"MemUsage":2097152,"MemLimit":1073741824,"MemPerc":0.2,"PIDs":4}'
            case logs
                # Like podman: -n prefixes each line with the container name.
                set -l pre ""
                for c in (string match -v -- '-*' $argv[2..-1] | string match -rv '^[0-9]+$')
                    contains -- -n $argv; and set pre "$c "
                    switch $c
                        case shop_api_1
                            echo $pre'2026-01-01T00:00:00Z api first'
                            echo $pre'2026-01-01T00:00:02Z api second'
                        case shop_db_1
                            echo $pre'2026-01-01T00:00:01Z db middle'
                    end
                end
        end
    end
end

function test_podmon_compose_groups_services
    source configs/functions/podmon.fish
    _podmon_stub_compose
    set -l out (_podmon_plain)
    assert_contains "$out" "▾ shop"
    assert_contains "$out" "2/2 up"
    assert_contains "$out" "├ api"
    assert_contains "$out" "└ db"
    assert_contains "$out" "compose projects 1"
    assert_contains "$out" "dir /srv/shop"
end

function test_podmon_compose_sums_project_stats
    source configs/functions/podmon.fish
    _podmon_stub_compose
    set -l out (_podmon_plain)
    assert_contains "$out" "5.0%"
    assert_contains "$out" "3.0 MiB"
    assert_contains "$out" "pids 7"
end

function test_podmon_compose_merges_logs_by_time
    source configs/functions/podmon.fish
    _podmon_stub_compose
    set -lx COLUMNS 160
    set -l out (_podmon_plain)
    assert_contains "$out" "Logs · shop · 2 services"
    assert_match 'api +│ api first.*db +│ db middle.*api +│ api second' "$out"
end

function test_podmon_label_parses_both_formats
    source configs/functions/podmon.fish
    set -l flat 'x=1,com.docker.compose.project=shop,com.docker.compose.project.working_dir=/srv/shop'
    assert_eq shop (_podmon_label $flat project)
    assert_eq /srv/shop (_podmon_label $flat project.working_dir)
    assert_eq db (_podmon_label 'map[com.docker.compose.service:db foo:bar]' service)
    assert_eq "" "$(_podmon_label 'foo=bar' project)"
end

function test_podmon_refuses_to_remove_compose_project
    source configs/functions/podmon.fish
    set -l body (functions podmon | string collect)
    assert_contains "$body" "won't remove a whole compose project"
end

# API path: canned libpod JSON through the real jq program podmon uses.
function _podmon_stub_api
    function _podmon_api
        set -l now (date +%s)
        switch $argv[2]
            case _ping
                echo OK
            case 'containers/json*'
                switch "$_pm_api_case"
                    case solo
                        echo '[{"Names":["solo"],"State":"running","Image":"busybox","StartedAt":'(math $now - 3660)',"ExitedAt":0,"ExitCode":0,"Labels":null}]'
                        return
                    case old
                        echo '[{"Names":["old"],"State":"exited","Image":"busybox","StartedAt":0,"ExitedAt":'(math $now - 125)',"ExitCode":1,"Labels":null}]'
                        return
                end
                echo '[{"Names":["shop_api_1"],"State":"running","Image":"api:1","StartedAt":'(math $now - 3660)',"ExitedAt":0,"ExitCode":0,"Labels":{"com.docker.compose.project":"shop","com.docker.compose.service":"api"}},'
                echo '{"Names":["old"],"State":"exited","Image":"busybox","StartedAt":0,"ExitedAt":'(math $now - 125)',"ExitCode":1,"Labels":null}]'
            case 'containers/stats*'
                echo '{"Error":null,"Stats":[{"Name":"shop_api_1","CPU":4,"CPUNano":1,"MemUsage":1048576,"MemLimit":1073741824,"MemPerc":0.1,"PIDs":5}]}'
            case '*'
                return 22
        end
    end
    function podman
        return 0
    end
end

function test_podmon_uses_api_when_available
    source configs/functions/podmon.fish
    _podmon_stub_api
    if not type -q jq; or not type -q curl; or not type -q python3
        return 0  # needs curl+jq (and python3 to bind a socket); the CLI path is covered above
    end
    set -lx XDG_RUNTIME_DIR (with_tmpdir)
    # podmon only tries the API if the socket exists: bind a throwaway one.
    command mkdir -p $XDG_RUNTIME_DIR/podman
    command python3 -c "import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])" $XDG_RUNTIME_DIR/podman/podman.sock
    set -l out (_podmon_plain --all)
    assert_contains "$out" "· API"
    assert_contains "$out" "└ api" "compose labels from the API object"
    assert_contains "$out" "4.0%"
    # Status text is built in jq from StartedAt/ExitedAt (shown for the selected container).
    set -g _pm_api_case solo
    assert_contains (_podmon_plain) "status Up 1h 1m"
    set -g _pm_api_case old
    assert_contains (_podmon_plain --all) "status Exited (1) 2m ago"
    set -e _pm_api_case
end

function test_podmon_falls_back_to_cli
    source configs/functions/podmon.fish
    _podmon_stub_podman
    assert_contains (_podmon_plain) "· CLI"
end

function test_podmon_cleans_up_background_followers
    source configs/functions/podmon.fish
    set -l body (functions podmon | string collect)
    assert_contains "$body" "for pid in \$log_pid \$ev_pid"
    assert_contains "$body" "event=die"
    assert_not_contains "$body" "event=health_status"
end

function test_podmon_strips_terminal_escapes
    source configs/functions/podmon.fish
    _podmon_no_api
    function podman
        switch $argv[1]
            case ps
                printf '%s\n' 'evil|running|img'\e']2;pwned'\a'|Up|com.docker.compose.project=p'\e']52;c;eA=='\a
            case stats
                echo '{"Name":"evil","CPU":1,"MemUsage":1,"MemLimit":2,"MemPerc":1,"PIDs":1}'
            case logs
                printf '%s\n' '2026-01-01T00:00:00Z hi'\e']52;c;ZXZpbA=='\a' there'\u009b'2J'
        end
    end
    set -lx COLUMNS 160
    set -l raw (podmon --once 2>&1 | string collect)
    assert_not_contains "$raw" \e']' "no OSC sequence may reach the terminal"
    assert_not_contains "$raw" \a
    assert_not_contains "$raw" \u009b
    set -l logs (_podmon_logs evil 80 5 | string collect)
    assert_contains "$logs" "hi]52;c;ZXZpbA== there2J"
end

# ---- resources screen: images, volumes, networks ---------------------------
set -g _pm_usage \
    'web|running|img1|data,|appnet,' \
    'old|exited|img2|cache,|appnet,'

function _podmon_stub_resources
    _podmon_no_api
    function podman
        switch "$argv[1] $argv[2]"
            case 'ps -aq'
                echo c1
                echo c2
            case 'container inspect'
                printf '%s\n' $_pm_usage
            case 'images *'
                echo 'sha256:img1|nginx:latest|180 MB|2 days ago'
                echo 'sha256:img2|postgres:16|400 MB|3 weeks ago'
                echo 'sha256:img3|<none>:<none>|90 MB|5 weeks ago'
            case 'system df'
                echo 'Local Volumes space usage:'
                echo ''
                echo 'VOLUME NAME   LINKS   SIZE'
                echo 'data          1       2.5GB'
                echo 'cache         1       10MB'
                echo 'spare         0       89B'
            case 'volume ls'
                echo 'data|local'
                echo 'cache|local'
                echo 'spare|local'
            case 'network ls'
                echo 'appnet|bridge|10.89.0.0/24 '
                echo 'podman|bridge|10.88.0.0/16 '
        end
    end
end

function _podmon_res_plain
    string join ' ' -- (_podmon_resources --once $argv 2>&1 | string replace -ra '\e\[[0-9;?]*[A-Za-z]' '')
end

function test_podmon_users_matches_images_volumes_networks
    source configs/functions/podmon.fish
    assert_eq 'web running' (_podmon_users images img1 $_pm_usage)
    assert_eq 'old exited' (_podmon_users volumes cache $_pm_usage)
    assert_eq 2 (count (_podmon_users networks appnet $_pm_usage))
    assert_eq 0 (count (_podmon_users volumes spare $_pm_usage))
end

function test_podmon_can_remove_refuses_running_and_stopped_users
    source configs/functions/podmon.fish
    set -l why (_podmon_can_remove images img1 nginx:latest $_pm_usage)
    assert_status 1 $status
    assert_contains "$why" "used by running web"
    set why (_podmon_can_remove volumes cache cache $_pm_usage)
    assert_status 1 $status
    assert_contains "$why" "used by stopped old"
    _podmon_can_remove volumes spare spare $_pm_usage
    assert_status 0 $status
    set why (_podmon_can_remove networks podman podman)
    assert_status 1 $status
    assert_contains "$why" "default podman network"
end

function test_podmon_resources_images_view
    source configs/functions/podmon.fish
    _podmon_stub_resources
    set -l out (_podmon_res_plain --view images)
    assert_contains "$out" "nginx:latest"
    assert_contains "$out" "1 running"
    assert_contains "$out" "1 stopped"
    assert_contains "$out" dangling
    assert_contains "$out" "Images (3)"
    assert_contains "$out" "can't be removed"
end

function test_podmon_resources_volumes_view_shows_sizes
    source configs/functions/podmon.fish
    _podmon_stub_resources
    set -l out (_podmon_res_plain --view volumes)
    assert_contains "$out" "2.5GB"
    assert_contains "$out" unused
    assert_contains "$out" "Volumes (3)"
end

function test_podmon_resources_networks_view
    source configs/functions/podmon.fish
    _podmon_stub_resources
    set -l out (_podmon_res_plain --view networks)
    assert_contains "$out" "10.89.0.0/24"
    assert_contains "$out" "1 running, 1 stopped"
end

function test_podmon_resources_flag_once
    source configs/functions/podmon.fish
    _podmon_stub_resources
    set -l out (string join ' ' -- (podmon --once --resources | string replace -ra '\e\[[0-9;?]*[A-Za-z]' ''))
    assert_contains "$out" "podmon · Images"
end

function test_podmon_resources_rejects_unknown_view
    source configs/functions/podmon.fish
    _podmon_resources --once --view pods 2>/dev/null
    assert_status 2 $status
end

function test_podmon_never_force_removes
    source configs/functions/podmon.fish
    set -l body (functions podmon _podmon_resources | string collect)
    assert_not_contains "$body" "rm -f"
    assert_contains "$body" "won't remove running"
end
