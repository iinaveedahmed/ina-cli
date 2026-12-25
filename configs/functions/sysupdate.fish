# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function sysupdate --description 'Update all package managers, run optional cleanup, and optionally reboot/shutdown'
    # Parse arguments
    set -l auto_reboot 0
    set -l auto_shutdown 0
    set -l force_cleanup 0
    set -l no_cleanup 0
    for arg in $argv
        switch $arg
            case -r
                set auto_reboot 1
            case -s
                set auto_shutdown 1
            case --f -f
                set force_cleanup 1
            case --nc
                set no_cleanup 1
            case '*'
                echo "Unknown option: $arg"
                echo "Usage: sysupdate [-r|-s] [--f] [--nc]"
                echo "  -r    reboot after updating (no prompt)"
                echo "  -s    shutdown after updating (no prompt)"
                echo "  --f   force cleanup without asking"
                echo "  --nc  skip cleanup entirely"
                return 1
        end
    end

    echo "=================================="
    echo "System Update - All Package Managers"
    echo "=================================="
    echo ""

    # Prime sudo once up front and keep the timestamp fresh in the background,
    # so long updates don't re-prompt for a password mid-run or at the end
    set -l sudo_keepalive_pid
    if command -v sudo >/dev/null 2>&1
        sudo -v; or return 1
        # The loop ends on its own when this shell exits, when sudo stops
        # answering, or after 4 hours; and right after this command finishes
        # (also if you press Ctrl+C), via the one-shot fish_postexec handler.
        fish -c 'set -l stop (math (date +%s) + 14400)
            while kill -0 $argv[1] 2>/dev/null; and test (date +%s) -lt $stop
                sudo -n true 2>/dev/null; or exit
                sleep 60
            end' $fish_pid &
        set sudo_keepalive_pid $last_pid
        disown $sudo_keepalive_pid 2>/dev/null
        set -g __sysupdate_keepalive_pid $sudo_keepalive_pid
        function __sysupdate_keepalive_stop --on-event fish_postexec
            set -q __sysupdate_keepalive_pid; and kill $__sysupdate_keepalive_pid 2>/dev/null
            set -e __sysupdate_keepalive_pid
            functions -e __sysupdate_keepalive_stop
        end
    end

    # Update CachyOS/Arch packages
    # Use AUR helper if available (handles both official repos + AUR)
    # Otherwise fall back to pacman (official repos only)
    if command -v yay >/dev/null 2>&1
        echo ">>> Updating CachyOS/Arch + AUR packages (yay)..."
        yay -Syu --noconfirm
        if test $status -eq 0
            echo "✓ System packages updated"
        else
            echo "✗ System update failed"
            test -n "$sudo_keepalive_pid"; and kill $sudo_keepalive_pid 2>/dev/null
            return 1
        end
        echo ""
    else if command -v paru >/dev/null 2>&1
        echo ">>> Updating CachyOS/Arch + AUR packages (paru)..."
        paru -Syu --noconfirm
        if test $status -eq 0
            echo "✓ System packages updated"
        else
            echo "✗ System update failed"
            test -n "$sudo_keepalive_pid"; and kill $sudo_keepalive_pid 2>/dev/null
            return 1
        end
        echo ""
    else if command -v pacman >/dev/null 2>&1
        echo ">>> Updating CachyOS/Arch packages (pacman)..."
        sudo pacman -Syu --noconfirm
        if test $status -eq 0
            echo "✓ System packages updated"
        else
            echo "✗ System update failed"
            test -n "$sudo_keepalive_pid"; and kill $sudo_keepalive_pid 2>/dev/null
            return 1
        end
        echo ""
    end

    # Update Flatpak packages
    if command -v flatpak >/dev/null 2>&1
        echo ">>> Updating Flatpak packages..."
        flatpak update -y
        if test $status -eq 0
            echo "✓ Flatpak packages updated"
        else
            echo "✗ Flatpak update failed"
        end
        echo ""
    end

    # Update Homebrew packages
    if command -v brew >/dev/null 2>&1
        echo ">>> Updating Homebrew packages..."
        brew update && brew upgrade && brew cleanup
        if test $status -eq 0
            echo "✓ Homebrew packages updated"
        else
            echo "✗ Homebrew update failed"
        end
        echo ""
    end

    # Update firmware (UEFI, device firmware, etc.)
    if command -v fwupdmgr >/dev/null 2>&1
        echo ">>> Checking for firmware updates..."
        fwupdmgr refresh --force >/dev/null 2>&1
        fwupdmgr update -y
        if test $status -eq 0
            echo "✓ Firmware checked/updated"
        else
            echo "✗ Firmware update failed (or no updates available)"
        end
        echo ""
    end

    # Cleanup (skipped with --nc; runs without prompts with --f)
    if test $no_cleanup -eq 0
        echo "=================================="
        echo "Cleanup"
        echo "=================================="
        echo ""

        # --- Packages: orphans + old pacman cache ---
        if command -v pacman >/dev/null 2>&1
            set -l run_step $force_cleanup
            if test $force_cleanup -eq 0
                read -P "Clean packages (orphans + old pacman cache)? [y/N] " -n 1 ans
                echo ""
                string match -qir '^y' -- "$ans"; and set run_step 1
            end
            if test $run_step -eq 1
                set -l orphans (pacman -Qtdq 2>/dev/null)
                if test (count $orphans) -gt 0
                    echo ">>> Removing "(count $orphans)" orphaned package(s)..."
                    sudo pacman -Rns --noconfirm $orphans
                else
                    echo ">>> No orphaned packages"
                end
                if command -v paccache >/dev/null 2>&1
                    echo ">>> Trimming pacman cache (keeping 2 versions)..."
                    sudo paccache -rk2
                end
                echo "✓ Package cleanup done"
                echo ""
            end
        end

        # --- Docker: dangling images, stopped containers, unused networks ---
        if command -v docker >/dev/null 2>&1
            set -l run_step $force_cleanup
            if test $force_cleanup -eq 0
                read -P "Clean Docker (stopped containers, dangling images, unused networks)? [y/N] " -n 1 ans
                echo ""
                string match -qir '^y' -- "$ans"; and set run_step 1
            end
            if test $run_step -eq 1
                echo ">>> Pruning Docker..."
                docker system prune -f
                echo "✓ Docker cleanup done"
                echo ""
            end
        end

        # --- Node: package manager caches ---
        if command -v npm >/dev/null 2>&1; or command -v pnpm >/dev/null 2>&1; or command -v yarn >/dev/null 2>&1
            set -l run_step $force_cleanup
            if test $force_cleanup -eq 0
                read -P "Clean Node caches (npm/pnpm/yarn)? [y/N] " -n 1 ans
                echo ""
                string match -qir '^y' -- "$ans"; and set run_step 1
            end
            if test $run_step -eq 1
                if command -v npm >/dev/null 2>&1
                    echo ">>> Cleaning npm cache..."
                    npm cache clean --force 2>/dev/null
                end
                if command -v pnpm >/dev/null 2>&1
                    echo ">>> Pruning pnpm store..."
                    pnpm store prune 2>/dev/null
                end
                if command -v yarn >/dev/null 2>&1
                    echo ">>> Cleaning yarn cache..."
                    yarn cache clean 2>/dev/null
                end
                echo "✓ Node cache cleanup done"
                echo ""
            end
        end

        # --- Temp files: apply systemd-tmpfiles aging rules ---
        if command -v systemd-tmpfiles >/dev/null 2>&1
            set -l run_step $force_cleanup
            if test $force_cleanup -eq 0
                read -P "Clean temp files (systemd-tmpfiles aging rules)? [y/N] " -n 1 ans
                echo ""
                string match -qir '^y' -- "$ans"; and set run_step 1
            end
            if test $run_step -eq 1
                echo ">>> Cleaning temp files..."
                sudo systemd-tmpfiles --clean
                echo "✓ Temp cleanup done"
                echo ""
            end
        end
    end

    echo "=================================="
    echo "All updates completed!"
    echo "=================================="
    echo ""

    # Stop the sudo keepalive; power actions below use systemctl (no sudo needed)
    test -n "$sudo_keepalive_pid"; and kill $sudo_keepalive_pid 2>/dev/null

    # Handle reboot/shutdown behavior
    if test $auto_shutdown -eq 1
        echo "System will SHUTDOWN in 5 seconds..."
        echo "Press Ctrl+C to cancel"
        sleep 5
        systemctl poweroff
    else if test $auto_reboot -eq 1
        echo "System will REBOOT in 5 seconds..."
        echo "Press Ctrl+C to cancel"
        sleep 5
        systemctl reboot
    else
        # Ask user what they want to do
        echo "What would you like to do?"
        echo "  [r] Reboot"
        echo "  [s] Shutdown"
        echo "  [n] Do nothing (default)"
        read -P "Choice (r/s/n): " -n 1 choice
        echo ""

        switch $choice
            case r R
                echo "System will REBOOT in 5 seconds..."
                echo "Press Ctrl+C to cancel"
                sleep 5
                systemctl reboot
            case s S
                echo "System will SHUTDOWN in 5 seconds..."
                echo "Press Ctrl+C to cancel"
                sleep 5
                systemctl poweroff
            case '*'
                echo "No action taken. System will remain running."
        end
    end
end
