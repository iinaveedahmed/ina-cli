# Tests for every documented alias. Each test sources its conf.d file and uses
# assert_alias, which tolerates a guarded alias being absent ONLY when its guard
# tool is genuinely not installed — so the suite passes on any machine while
# still catching a guard that silently never fires.
register_coverage awswho \
    fishconf kittyconf starshipconf reload \
    docker docker-compose dcrebuild dclean dcleanall dnuke \
    g gs gc gup gl \
    grep find sed cat du ps top htop \
    npd npg npr \
    phpunit art artisan \
    projects \
    ssh-add-all ssh-list ssh-clear ssh-restart \
    tf tfplan \
    ls ll la lt clip bpaste localip zed \
    ports meminfo cpuinfo diskspace speedtest sysinfo weather

function test_aws_aliases
    source configs/conf.d/aliases-aws.fish
    assert_alias awswho "get-caller-identity" aws
end

function test_config_aliases
    source configs/conf.d/aliases-config.fish
    assert_alias fishconf "config.fish"
    assert_alias kittyconf "kitty.conf"
    assert_alias starshipconf "starship.toml"
    assert_alias reload "exec fish"
end

function test_docker_aliases
    source configs/conf.d/aliases-docker.fish
    assert_alias dclean "system prune" podman
    assert_alias dcleanall "prune -a" podman
    assert_alias dnuke "volumes" podman
    assert_alias dcrebuild "docker-compose" podman
    # The engine fallbacks only exist when the real binary is absent.
    if not command -v docker >/dev/null 2>&1
        assert_alias docker podman podman
    end
    if not command -v docker-compose >/dev/null 2>&1
        assert_alias docker-compose "podman-compose" podman-compose
    end
end

function test_git_aliases
    source configs/conf.d/aliases-git.fish
    assert_alias g git git
    assert_alias gs "git status" git
    assert_alias gc "git commit" git
    assert_alias gup "pull --rebase" git
    assert_alias gl "log --oneline" git
end

function test_modern_tool_aliases
    source configs/conf.d/aliases-modern-tools.fish
    assert_alias grep rg rg
    assert_alias find fd fd
    assert_alias sed sd sd
    assert_alias cat bat bat
    assert_alias du dust dust
    assert_alias ps procs procs
    assert_alias top btm btm
    assert_alias htop btm btm
end

function test_node_aliases
    source configs/conf.d/aliases-node.fish
    assert_alias npd "install --save-dev" npm
    assert_alias npg "install -g" npm
    assert_alias npr "npm run" npm
end

function test_php_aliases
    source configs/conf.d/aliases-php.fish
    assert_alias phpunit phpunit php
    assert_alias art "artisan" php
    assert_alias artisan "php artisan" php
end

function test_project_aliases
    source configs/conf.d/aliases-projects.fish
    assert_alias projects "cd"
end

function test_ssh_aliases
    source configs/conf.d/aliases-ssh.fish
    assert_alias ssh-add-all "ssh-add"
    assert_alias ssh-list "ssh-add -l"
    assert_alias ssh-clear "ssh-add -D"
    assert_alias ssh-restart "agent"
end

function test_terraform_aliases
    source configs/conf.d/aliases-terraform.fish
    if command -v terraprism >/dev/null 2>&1
        assert_alias tf terraprism terraprism
        assert_alias tfplan "plan" terraprism
    else
        assert_alias tf terraform terraform
        assert_alias tfplan "plan" terraform
    end
end

function test_utility_aliases
    source configs/conf.d/aliases-utilities.fish
    assert_alias ls eza eza
    assert_alias ll eza eza
    assert_alias la eza eza
    assert_alias lt tree eza
    assert_alias clip "wl-copy" wl-copy
    assert_alias bpaste "wl-paste" wl-copy
    assert_alias localip inet
    assert_alias zed zeditor zeditor
    assert_alias ports "ss -tulanp"
    assert_alias meminfo "free -h"
    assert_alias cpuinfo lscpu
    assert_alias diskspace "df -h"
    assert_alias speedtest "speedtest-cli"
    assert_alias sysinfo "Memory"
    assert_defined weather
    assert_has_description weather
end

# weather: an explicit city wins, then INA_WEATHER_CITY, else no city at all
# (wttr.in uses your IP) — never a hard-coded place.
function test_weather_city_resolution
    mock curl
    set -lx INA_WEATHER_CITY New York
    weather
    assert_mock_called curl "wttr.in/New+York"
    weather paris
    assert_mock_called curl "wttr.in/paris"
    set -e INA_WEATHER_CITY
    weather
    assert_mock_called curl "wttr.in/"
end
