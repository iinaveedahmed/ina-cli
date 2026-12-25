#!/usr/bin/env bash
# ina-cli bootstrap installer.
#
#   curl -fsSL https://raw.githubusercontent.com/iinaveedahmed/ina-cli/master/install.sh | bash
#
# Clones (or updates) ina-cli into $INA_CLI_DIR (default ~/.local/share/ina-cli)
# and runs its interactive installer. Arguments are passed through, e.g.
#   curl -fsSL …/install.sh | bash -s -- --yes --all
# Run from inside a clone, it just runs that clone's installer.
set -euo pipefail

# Everything runs inside main(), called on the last line, so a download cut
# short by the network runs nothing at all.
main() {
    local REPO_URL here DEST
    REPO_URL="${INA_CLI_REPO:-https://github.com/iinaveedahmed/ina-cli.git}"
    DEST="${INA_CLI_DIR:-$HOME/.local/share/ina-cli}"

    here=""
    if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
        here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    fi
    if [ -n "$here" ] && [ -f "$here/scripts/install.sh" ]; then
        exec bash "$here/scripts/install.sh" "$@"
    fi

    if ! command -v git >/dev/null 2>&1; then
        echo "ina-cli needs git to download itself. Install it first:" >&2
        echo "  Arch: sudo pacman -S git   Debian/Ubuntu: sudo apt install git   macOS: xcode-select --install" >&2
        exit 1
    fi

    if [ -d "$DEST/.git" ]; then
        echo "Updating ina-cli in $DEST"
        git -C "$DEST" pull --ff-only --quiet
    else
        echo "Downloading ina-cli into $DEST"
        mkdir -p "$(dirname "$DEST")"
        git clone --depth 1 --quiet "$REPO_URL" "$DEST"
    fi

    # Piped through curl, our stdin is the script itself: hand the installer the
    # terminal so its menus and questions work.
    if [ ! -t 0 ] && { exec 3</dev/tty; } 2>/dev/null; then
        exec 3<&-
        exec bash "$DEST/scripts/install.sh" "$@" </dev/tty
    fi
    exec bash "$DEST/scripts/install.sh" "$@"
}

main "$@"
