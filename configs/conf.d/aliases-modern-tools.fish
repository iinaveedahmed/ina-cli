# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Modern CLI Tool Aliases
# ================================================================
# Shadow legacy commands with modern Rust replacements when present.
# Each alias is guarded so it only activates if the tool is installed.
#
# NOTE: These are NOT flag-compatible drop-ins. rg/fd/sd/dust/procs use
# different argument syntax than grep/find/sed/du/ps. Pasted commands and
# old flags may behave differently. Aliases apply to interactive fish only,
# never to scripts. Use `command grep` (etc.) to reach the original tool.

# rg over grep
if command -v rg >/dev/null 2>&1
    alias grep="rg"
end

# fd over find
if command -v fd >/dev/null 2>&1
    alias find="fd"
end

# sd over sed
if command -v sd >/dev/null 2>&1
    alias sed="sd"
end

# bat over cat (--paging=never keeps it cat-like; bat already acts plain when piped)
if command -v bat >/dev/null 2>&1
    alias cat="bat --paging=never"
end

# dust over du
if command -v dust >/dev/null 2>&1
    alias du="dust"
end

# procs over ps
if command -v procs >/dev/null 2>&1
    alias ps="procs"
end

# btm over top / htop
if command -v btm >/dev/null 2>&1
    alias top="btm"
    alias htop="btm"
end

# Standalone tools (jq, delta, hyperfine, tokei) replace nothing — no alias.
# delta is wired in via git config (core.pager), not a shell alias.

# ----------------------------------------------------------------
# Startup notification: say once which modern tools are missing (their
# legacy commands stay unaliased). Repeats only when that list changes, so
# someone who skipped tools on purpose isn't nagged on every shell.
# ----------------------------------------------------------------
if status is-interactive
    set -l _missing
    for _tool in rg fd sd bat dust procs btm jq delta hyperfine tokei
        if not command -v $_tool >/dev/null 2>&1
            set -a _missing $_tool
        end
    end
    if test (count $_missing) -gt 0; and test "$_missing" != "$__ina_missing_warned"
        echo "⚠ ina-cli: modern CLI tools not installed: $_missing" >&2
        echo "  (legacy commands are NOT aliased for these; see: ina-cli tools)" >&2
    end
    set -U __ina_missing_warned $_missing
    set -e _missing
    set -e _tool
end
