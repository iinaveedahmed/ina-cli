# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# ================================================================
# Docker/Podman Shortcuts
# ================================================================

# Engine selection: use the real docker/docker-compose when installed,
# otherwise fall back to podman/podman-compose transparently.
if not command -v docker >/dev/null 2>&1; and command -v podman >/dev/null 2>&1
    alias docker='podman'
end

if not command -v docker-compose >/dev/null 2>&1; and command -v podman-compose >/dev/null 2>&1
    alias docker-compose='podman-compose'
end

if command -v docker >/dev/null 2>&1; or command -v podman >/dev/null 2>&1
    # These say `docker`/`docker-compose` and resolve through the fallback
    # aliases above when only podman is installed.
    alias dcrebuild='docker-compose down && docker-compose up -d --build'
    alias dclean='docker system prune -f'
    alias dcleanall='docker system prune -a -f'
    alias dnuke='docker system prune -a -f --volumes'
end
