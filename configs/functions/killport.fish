# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function killport --description 'Kill process on a port'
    if not string match -qr '^[0-9]+$' -- "$argv[1]"; or test (count $argv) -ne 1
        echo "Usage: killport <port-number>" >&2
        return 1
    end
    set -l port $argv[1]
    set -l pids (lsof -ti:$port)
    if test (count $pids) -eq 0
        echo "killport: no process is listening on port $port" >&2
        return 1
    end
    if not kill -9 $pids
        echo "killport: could not kill PID(s) $pids on port $port (try sudo)" >&2
        return 1
    end
    echo "✓ Killed process on port $port (PID $pids)"
end
