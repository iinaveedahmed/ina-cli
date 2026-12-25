# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function dotenv --description 'Load variables from .env file into environment'
    set -l envfile .env
    if test (count $argv) -gt 0
        set envfile $argv[1]
    end

    if not test -f $envfile
        echo "Error: $envfile not found" >&2
        return 1
    end

    set -l loaded 0
    for line in (command grep -v '^\s*#' $envfile | command grep -v '^\s*$')
        set -l parts (string split -m 1 '=' -- $line)
        test (count $parts) -eq 2; or continue

        # Key: drop an optional leading `export ` and surrounding whitespace.
        set -l key (string trim -- $parts[1] | string replace -r '^export\s+' '')
        # Value: trim whitespace, then strip one pair of matching surrounding quotes.
        set -l val (string trim -- $parts[2])
        if string match -qr '^".*"$' -- $val; or string match -qr "^'.*'\$" -- $val
            set val (string sub -s 2 -e -1 -- $val)
        end

        # Only set legal shell variable names; warn (don't abort) on the rest.
        if string match -qr '^[A-Za-z_][A-Za-z0-9_]*$' -- $key
            set -gx $key $val
            set loaded (math $loaded + 1)
        else
            echo "dotenv: skipping invalid name: $key" >&2
        end
    end

    echo "Loaded $loaded vars from $envfile"
end
