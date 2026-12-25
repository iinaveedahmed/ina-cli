# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Environment Variables & PATH
# ================================================================

# Homebrew — guarded: the install may be absent or the brew symlink dangling.
# User-level binaries (the installer links fd/bat and puts starship here).
test -d "$HOME/.local/bin"; and fish_add_path -g "$HOME/.local/bin"

# macOS man doesn't search ~/.local/share/man on its own. The trailing empty
# element keeps the system default search path.
if test (uname) = Darwin; and test -d "$HOME/.local/share/man"
    contains -- "$HOME/.local/share/man" $MANPATH; or set -gx MANPATH "$HOME/.local/share/man" $MANPATH ""
end

# macOS Homebrew (Apple Silicon, then Intel).
for b in /opt/homebrew/bin/brew /usr/local/bin/brew
    if test (uname) = Darwin; and test -x $b
        eval ($b shellenv)
        break
    end
end

if test -x /home/linuxbrew/.linuxbrew/bin/brew
    eval (/home/linuxbrew/.linuxbrew/bin/brew shellenv)
    # Let system tools (e.g. /usr/bin/python3) take precedence over Homebrew.
    # brew shellenv prepends linuxbrew to PATH; move it to the end so /usr/bin wins.
    # Homebrew stays fully usable via `brew` and by explicit path.
    for d in /home/linuxbrew/.linuxbrew/sbin /home/linuxbrew/.linuxbrew/bin
        if set -l i (contains -i -- $d $PATH)
            set -e PATH[$i]
            set -a PATH $d
        end
    end
end

# npm global prefix (user-owned, avoids sudo for `npm install -g`; see ~/.npmrc)
test -d "$HOME/.npm-global/bin"; and fish_add_path "$HOME/.npm-global/bin"

# Additional PATH entries

# mise — single version manager for node, python and terraform.
# Replaces the previous nvm + pyenv setup; its shims must come before the
# distro packages (nodejs/npm arrive as a dependency of code/zed).
if command -v mise >/dev/null 2>&1
    mise activate fish | source
end

# zoxide — frecency-ranked jumps: `z proj` cds to the best match, `zi` picks
# with fzf. Adds z/zi only; plain `cd` is untouched.
if command -v zoxide >/dev/null 2>&1
    zoxide init fish | source
end

# direnv — load/unload a project's .envrc on cd (each .envrc needs `direnv allow`).
if command -v direnv >/dev/null 2>&1
    direnv hook fish | source
end

# pnpm global CLIs (`pnpm add -g …`). pnpm 11+ keeps them in $PNPM_HOME/bin and
# refuses global installs until that dir is on PATH. Appended so mise's
# node/pnpm still win. `pnpm setup` can't do this for fish: it edits $SHELL's rc.
if test -d "$HOME/.local/share/pnpm"
    set -gx PNPM_HOME "$HOME/.local/share/pnpm"
    fish_add_path -P -a "$PNPM_HOME/bin"
end

# Custom PATH additions from user config
test -f "$HOME/.config/path.rc" && source "$HOME/.config/path.rc"
