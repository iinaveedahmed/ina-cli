# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function install-deb --description "Convert and install a .deb package using debtap"
    # Check if a file was provided
    if test (count $argv) -lt 1
        echo "Usage: install-deb <filename.deb>"
        return 1
    end

    # Check if debtap is installed
    if not command -v debtap > /dev/null
        echo "debtap not found. Installing via paru..."
        paru -S debtap
        or return 1
    end

    set deb_file $argv[1]

    # Check if the .deb file exists
    if not test -f "$deb_file"
        echo "Error: File '$deb_file' not found."
        return 1
    end

    # 1. Update debtap database if it's older than 7 days (prevents errors)
    # This ensures dependency mapping is current
    echo "Checking debtap database status..."
    sudo debtap -u

    # 2. Run debtap in 'quiet' mode to bypass manual questions (-q)
    echo "Converting $deb_file to Arch package..."
    # Backdated: file times tick coarsely, and -newer means strictly newer.
    set -l marker (mktemp)
    touch -d '1 second ago' $marker
    debtap -q $deb_file
    set -l st $status

    # 3. Take only a package written by this conversion: an older .pkg.tar.zst
    # left in the folder must never be installed in its place.
    set pkg_file (find . -maxdepth 1 -name '*.pkg.tar.zst' -newer $marker -printf '%T@ %p\n' 2>/dev/null \
        | sort -rn | head -n 1 | string replace -r '^\S+ ' '')
    rm -f $marker
    if test $st -ne 0
        echo "Conversion failed: debtap exited with status $st."
        return 1
    end

    if test -n "$pkg_file" -a -f "$pkg_file"
        echo "Installing $pkg_file..."
        sudo pacman -U "$pkg_file"

        # 4. Optional: Cleanup
        echo "Cleaning up..."
        rm "$pkg_file"
    else
        echo "Conversion failed. No .pkg.tar.zst file found."
        return 1
    end
end
