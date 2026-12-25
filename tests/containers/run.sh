#!/usr/bin/env bash
# ==============================================================================
# End-to-end install test in clean containers (podman, or docker).
#
#   tests/containers/run.sh                 # arch, ubuntu, debian
#   tests/containers/run.sh ubuntu          # just one
#   KEEP_LOGS=1 tests/containers/run.sh     # keep per-distro logs
#
# In each image: create a normal user with passwordless sudo, run the real
# installer non-interactively with every component (tools + font included),
# then check the result as that user: fish >= 4, tools on PATH, ina-cli
# commands, the repo's test suite, and finally that uninstall cleans up.
# Needs network access (package mirrors, GitHub for the font).
# ==============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ENGINE="$(command -v podman || command -v docker || true)"
[ -n "$ENGINE" ] || { echo "podman or docker is required" >&2; exit 1; }

declare -A IMAGES=(
    [arch]="docker.io/library/archlinux:latest"
    [ubuntu]="docker.io/library/ubuntu:24.04"
    [debian]="docker.io/library/debian:12"
)
declare -A PREP=(
    [arch]="pacman -Syu --noconfirm --needed sudo git >/dev/null"
    [ubuntu]="apt-get update -q >/dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -q sudo git ca-certificates curl >/dev/null"
    [debian]="apt-get update -q >/dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -q sudo git ca-certificates curl >/dev/null"
)

targets=("$@")
[ ${#targets[@]} -eq 0 ] && targets=(arch ubuntu debian)

LOGDIR="$(mktemp -d)"
G=$'\033[32m'; R=$'\033[31m'; D=$'\033[2m'; N=$'\033[0m'

# Runs inside the container as root.
read -r -d '' SCRIPT <<'EOS'
set -euo pipefail
eval "$PREP"
useradd -m -s /bin/bash tester
echo 'tester ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/tester
cp -r /src /home/tester/ina-cli
chown -R tester: /home/tester/ina-cli
cd /home/tester

echo "=== install"
su tester -c 'INA_PODMAN_MEMORY=4G INA_PODMAN_CPUS=0 bash ina-cli/install.sh --yes --all'

echo "=== verify"
su tester -c 'bash -s' <<'EOV'
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
fail() { echo "FAIL: $*"; exit 1; }
major=$(fish --version | sed -E 's/.*version ([0-9]+).*/\1/')
[ "$major" -ge 4 ] || fail "fish $major < 4"
echo "fish $(fish --version)"
# Packaged on every supported distro (eza, glow, … aren't on Debian 12).
for t in git curl jq rg fd bat fzf zoxide; do
    command -v "$t" >/dev/null || fail "$t not installed"
done
for t in eza sd delta glow starship kitty; do
    command -v "$t" >/dev/null || echo "optional, not installed here: $t"
done
echo "tools ok"
for f in ai explain ina-cli ina-doctor podmon; do
    fish -ic "functions -q $f" || fail "function missing: $f"
done
test -f ~/.config/fish/conf.d/01-ssh-agent.fish || fail "ssh agent component (--all)"
fish -ic 'ina-cli version' | grep -q 'ina-cli' || fail "ina-cli version"
fish -ic 'echo $INA_CLI_DIR' | grep -q "$HOME/ina-cli" || fail "INA_CLI_DIR"
test -f ~/.config/kitty/kitty.conf || fail "kitty config"
test -f ~/.config/starship.toml || fail "starship config"
man -w ina-cli >/dev/null 2>&1 || test -f ~/.local/share/man/man1/ina-cli.1 || fail "man page"
ls ~/.local/share/fonts/JetBrainsMonoNerdFont/*.ttf >/dev/null 2>&1 || fail "font not downloaded"
fc-list | grep "JetBrainsMono Nerd Font" >/dev/null || fail "font not in fontconfig"
echo "font ok"
bash ~/ina-cli/scripts/install.sh --check >/dev/null || fail "drift right after install"
echo "=== test suite"
cd ~/ina-cli && ./tests/run.sh >/tmp/suite.log 2>&1 || { grep -E -B1 -A3 "✗" /tmp/suite.log | sed "s/\x1b\[[0-9;]*m//g" | head -80; fail "test suite"; }
grep -E 'Tests:' /tmp/suite.log
echo "=== uninstall"
bash ~/ina-cli/scripts/install.sh --uninstall --yes
test ! -f ~/.config/fish/functions/ina-cli.fish || fail "uninstall left files"
test -f ~/.config/ina-cli/local.fish || fail "uninstall removed local.fish"
echo "ALL OK"
EOV
EOS

overall=0
for t in "${targets[@]}"; do
    img="${IMAGES[$t]:-}"
    [ -n "$img" ] || { echo "unknown target: $t" >&2; overall=1; continue; }
    log="$LOGDIR/$t.log"
    printf '  %-8s %s%s%s … ' "$t" "$D" "$img" "$N"
    start=$(date +%s)
    if "$ENGINE" run --rm -e PREP="${PREP[$t]}" -v "$ROOT:/src:ro,Z" "$img" bash -c "$SCRIPT" >"$log" 2>&1 \
        && grep -q "ALL OK" "$log"; then
        printf '%spass%s %s(%ss)%s\n' "$G" "$N" "$D" "$(( $(date +%s) - start ))" "$N"
    else
        printf '%sFAIL%s (log: %s)\n' "$R" "$N" "$log"
        tail -n 25 "$log" | sed 's/^/      /'
        overall=1
    fi
done

[ "${KEEP_LOGS:-0}" = 1 ] || [ "$overall" -ne 0 ] || rm -rf "$LOGDIR"
[ "$overall" -eq 0 ] || echo "  logs: $LOGDIR"
exit "$overall"
