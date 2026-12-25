# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Utility Aliases
# ================================================================

# Modern ls replacement with eza (shows icons, bold permissions)
if command -v eza >/dev/null 2>&1
    alias ls="eza --icons --group-directories-first"
    alias ll="eza --icons --group-directories-first --long --header --git"
    alias la="eza --icons --group-directories-first --long --header --git --all"
    alias lt="eza --icons --group-directories-first --tree --level=2"
end

# Clipboard (Wayland — wl-clipboard)
if command -v wl-copy >/dev/null 2>&1
    alias clip="wl-copy"
    alias bpaste="wl-paste"
end
alias localip="ip -4 addr show | command grep -oP '(?<=inet\\s)\\d+(\\.\\d+){3}' | command grep -v 127.0.0.1"

# Editor — Zed (Arch/CachyOS package ships the CLI as `zeditor`; expose it as `zed`)
if command -v zeditor >/dev/null 2>&1
    alias zed="zeditor"
end

# System info
alias ports="ss -tulanp"
alias meminfo="free -h"
alias cpuinfo="lscpu"
alias diskspace="df -h"
function weather --description 'Show the weather (a city, else $INA_WEATHER_CITY, else your location)'
    set -l location $argv
    test -z "$location"; and set -q INA_WEATHER_CITY; and set location $INA_WEATHER_CITY
    # No city: wttr.in guesses from your IP address.
    # wttr.in wants spaces as + in the path
    curl -s "wttr.in/"(string join '+' $location)
end
alias speedtest="curl -s https://raw.githubusercontent.com/sivel/speedtest-cli/master/speedtest.py | python3 -"
alias sysinfo="echo 'CPU:' && lscpu | command grep 'Model name' && echo 'Memory:' && free -h | command grep Mem && echo 'Disk:' && df -h /"
