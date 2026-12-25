# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function myip --description 'Get public IP address and copy to clipboard'
    set ip (curl -s checkip.amazonaws.com)
    if test -n "$ip"
        echo $ip
        command -v wl-copy >/dev/null 2>&1; and echo $ip | wl-copy
    else
        echo "Failed to retrieve IP address" >&2
        return 1
    end
end
