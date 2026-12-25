#!/usr/bin/env bash
# ==============================================================================
# ina-cli installer
# ==============================================================================
# Interactive by default: pick components, install missing CLI tools with your
# package manager, optionally download a Nerd Font, then deploy the configs
# (backing up anything it overwrites). Every installed file is recorded, so
# `--uninstall` puts your previous setup back.
#
# Runs on Arch-based Linux, Debian/Ubuntu and macOS. Written for bash 3.2
# (macOS's /bin/bash): no namerefs, associative arrays or mapfile.
#
#   ./scripts/install.sh              interactive install
#   ./scripts/install.sh --yes        non-interactive, recommended defaults
#   ./scripts/install.sh --help       every option
# ==============================================================================

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
CONFIGS_DIR="$PROJECT_DIR/configs"
MAN_SRC="$PROJECT_DIR/man/ina-cli.1"
VERSION="$(cat "$PROJECT_DIR/VERSION" 2>/dev/null || echo dev)"

# Install targets
FISH_DIR="$HOME/.config/fish"
KITTY_DIR="$HOME/.config/kitty"
STARSHIP_CONFIG="$HOME/.config/starship.toml"
MAN_DIR="$HOME/.local/share/man/man1"
SYSTEMD_USER_DIR="$HOME/.config/systemd/user"
APPLICATIONS_DIR="$HOME/.local/share/applications"
LOCAL_BIN="$HOME/.local/bin"
INA_HOME="$HOME/.config/ina-cli"
STATE_FILE="$INA_HOME/install.state"
MANIFEST="$INA_HOME/manifest"
LOG="$(mktemp "${TMPDIR:-/tmp}/ina-cli-install.XXXXXX")"

# ------------------------------------------------------------------------------
# Terminal + colours (Catppuccin-ish 256-colour palette)
# ------------------------------------------------------------------------------
TTY_IN=""
if [ -t 0 ]; then
    TTY_IN=/dev/stdin
elif { exec 3</dev/tty; } 2>/dev/null; then
    exec 3<&-
    TTY_IN=/dev/tty
fi

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'
    C_BLUE=$'\033[38;5;111m'; C_MAUVE=$'\033[38;5;183m'; C_TEAL=$'\033[38;5;116m'
    C_GREEN=$'\033[38;5;114m'; C_YELLOW=$'\033[38;5;222m'; C_RED=$'\033[38;5;210m'
    C_GREY=$'\033[38;5;245m'
    FANCY=1
else
    C_RESET=""; C_BOLD=""; C_BLUE=""; C_MAUVE=""; C_TEAL=""
    C_GREEN=""; C_YELLOW=""; C_RED=""; C_GREY=""
    FANCY=0
fi

ok()    { printf '  %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn()  { printf '  %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
err()   { printf '  %s✗%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
info()  { printf '  %s•%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
note()  { printf '    %s%s%s\n' "$C_GREY" "$*" "$C_RESET"; }
die()   { err "$*"; exit 1; }
# Same content? cmp isn't always installed (minimal Arch has no diffutils).
same_file() {
    if command -v cmp >/dev/null 2>&1; then cmp -s "$1" "$2"
    else [ "$(cksum <"$1")" = "$(cksum <"$2")" ]; fi
}
tildify() { case "$1" in "$HOME"/*) printf '~%s' "${1#$HOME}" ;; *) printf '%s' "$1" ;; esac; }

banner() {
    [ "$QUIET" = 1 ] && return
    printf '\n'
    printf '   %s╻┏┓╻┏━┓   %s┏━╸╻  ╻%s\n' "$C_BLUE" "$C_MAUVE" "$C_RESET"
    printf '   %s┃┃┗┫┣━┫%s╺━╸%s┃  ┃  ┃%s\n' "$C_BLUE" "$C_GREY" "$C_MAUVE" "$C_RESET"
    printf '   %s╹╹ ╹╹ ╹   %s┗━╸┗━╸╹%s   %sv%s%s\n' "$C_BLUE" "$C_MAUVE" "$C_RESET" "$C_GREY" "$VERSION" "$C_RESET"
    printf '   %sfish · kitty · starship · AI helpers%s\n\n' "$C_GREY" "$C_RESET"
}

STEP=0
STEPS=5
step() {
    STEP=$((STEP + 1))
    printf '\n %s%s %s/%s %s %s%s%s\n' "$C_MAUVE" "$C_BOLD" "$STEP" "$STEPS" "$C_RESET" "$C_BOLD" "$*" "$C_RESET"
    printf ' %s%s%s\n' "$C_GREY" "────────────────────────────────────────────────────────" "$C_RESET"
}

# drain_tty: swallow keys typed right after a single-key answer (a habitual
# Enter after "y"), so they don't answer the next prompt. Waits up to 0.3s.
drain_tty() {
    local old
    old="$(stty -g <"$TTY_IN" 2>/dev/null)" || return 0
    stty -icanon -echo min 0 time 3 <"$TTY_IN" 2>/dev/null
    dd bs=256 count=1 <"$TTY_IN" >/dev/null 2>&1
    stty "$old" <"$TTY_IN" 2>/dev/null
    return 0
}

# ask_yn "Question" y|n  -> status 0 for yes. Non-interactive: the default.
ask_yn() {
    local q="$1" def="$2" key hint
    if [ "$ASSUME_YES" = 1 ] || [ -z "$TTY_IN" ]; then
        [ "$def" = y ]
        return
    fi
    [ "$def" = y ] && hint="Y/n" || hint="y/N"
    printf '  %s?%s %s %s[%s]%s ' "$C_TEAL" "$C_RESET" "$q" "$C_GREY" "$hint" "$C_RESET"
    IFS= read -rsn1 key <"$TTY_IN" || key=""
    [ -n "$key" ] && drain_tty
    case "$key" in
        y|Y) printf '%syes%s\n' "$C_GREEN" "$C_RESET"; return 0 ;;
        n|N) printf '%sno%s\n' "$C_GREY" "$C_RESET"; return 1 ;;
        *)   if [ "$def" = y ]; then printf '%syes%s\n' "$C_GREEN" "$C_RESET"; return 0
             else printf '%sno%s\n' "$C_GREY" "$C_RESET"; return 1; fi ;;
    esac
}

# ask_text "Question" "default" -> prints the answer on stdout.
ask_text() {
    local q="$1" def="$2" ans
    if [ "$ASSUME_YES" = 1 ] || [ -z "$TTY_IN" ]; then
        printf '%s' "$def"
        return
    fi
    printf '  %s?%s %s %s[%s]%s ' "$C_TEAL" "$C_RESET" "$q" "$C_GREY" "${def:-none}" "$C_RESET" >&2
    IFS= read -r ans <"$TTY_IN" || ans=""
    printf '%s' "${ans:-$def}"
}

# ------------------------------------------------------------------------------
# Checklist menu. Works on the global arrays M_LABEL, M_DESC, M_ON (1/0) and
# M_LOCK (1 = can't be unticked). Arrow keys / j k move, space toggles,
# a toggles all, enter confirms. Without a terminal it keeps the defaults.
# ------------------------------------------------------------------------------
menu() {
    local title="$1" n=${#M_LABEL[@]} cur=0 i key rest drawn=0 box lbl
    [ "$n" -eq 0 ] && return
    if [ "$ASSUME_YES" = 1 ] || [ -z "$TTY_IN" ]; then
        for ((i = 0; i < n; i++)); do
            [ "${M_ON[$i]}" = 1 ] && ok "${M_LABEL[$i]}" || note "· ${M_LABEL[$i]} (skipped)"
        done
        return
    fi
    if [ "$FANCY" = 0 ]; then menu_plain "$title"; return; fi
    printf '  %s%s%s\n  %s↑↓ move · space toggle · a all · enter confirm%s\n\n' "$C_BOLD" "$title" "$C_RESET" "$C_GREY" "$C_RESET"
    # A wrapped line would break the in-place redraw: fit each description to
    # the terminal width (4 indent + box + label column).
    local width dmax d
    width="$(tput cols 2>/dev/null || echo 80)"
    [ "$width" -gt 20 ] 2>/dev/null || width=80
    dmax=$((width - 36))
    [ "$dmax" -lt 10 ] && dmax=10
    for ((i = 0; i < n; i++)); do
        d="${M_DESC[$i]}"
        [ "${#d}" -gt "$dmax" ] && M_DESC[$i]="${d:0:$((dmax - 1))}…"
    done
    printf '\033[?25l'
    while true; do
        [ "$drawn" = 1 ] && printf '\033[%dA' "$n"
        for ((i = 0; i < n; i++)); do
            if [ "${M_ON[$i]}" = 1 ]; then box="${C_GREEN}[✓]${C_RESET}"; else box="${C_GREY}[ ]${C_RESET}"; fi
            lbl="${M_LABEL[$i]}"
            [ "${M_LOCK[$i]}" = 1 ] && lbl="$lbl ${C_GREY}(required)${C_RESET}"
            if [ "$i" -eq "$cur" ]; then
                printf '\033[2K  %s❯%s %s %s%-24s%s %s%s%s\n' "$C_MAUVE" "$C_RESET" "$box" "$C_BOLD" "${M_LABEL[$i]}" "$C_RESET" "$C_GREY" "${M_DESC[$i]}" "$C_RESET"
            else
                printf '\033[2K    %s %-24s %s%s%s\n' "$box" "${M_LABEL[$i]}" "$C_GREY" "${M_DESC[$i]}" "$C_RESET"
            fi
        done
        drawn=1
        IFS= read -rsn1 key <"$TTY_IN" || key=""
        if [ "$key" = $'\033' ]; then
            IFS= read -rsn2 -t 1 rest <"$TTY_IN" || rest=""
            case "$rest" in '[A') key=k ;; '[B') key=j ;; *) key="" ;; esac
        fi
        case "$key" in
            k) cur=$(( (cur - 1 + n) % n )) ;;
            j) cur=$(( (cur + 1) % n )) ;;
            ' ') [ "${M_LOCK[$cur]}" = 1 ] || M_ON[$cur]=$(( 1 - M_ON[$cur] )) ;;
            a) local all=1
               for ((i = 0; i < n; i++)); do [ "${M_ON[$i]}" = 1 ] || all=0; done
               for ((i = 0; i < n; i++)); do
                   [ "${M_LOCK[$i]}" = 1 ] && continue
                   M_ON[$i]=$(( 1 - all ))
               done ;;
            '') break ;;
        esac
    done
    printf '\033[?25h'
}

# menu_plain: the same checklist without cursor movement (NO_COLOR or a dumb
# terminal): numbered lines, type numbers to toggle, Enter alone to confirm.
menu_plain() {
    local title="$1" n=${#M_LABEL[@]} i line tok mark
    printf '  %s\n' "$title"
    while true; do
        for ((i = 0; i < n; i++)); do
            mark="[ ]"; [ "${M_ON[$i]}" = 1 ] && mark="[x]"
            printf '   %2d %s %-24s %s\n' "$((i + 1))" "$mark" "${M_LABEL[$i]}" "${M_DESC[$i]}"
        done
        printf '  Numbers to toggle (e.g. 2 4), a = all, Enter = confirm: '
        IFS= read -r line <"$TTY_IN" || line=""
        [ -z "$line" ] && break
        for tok in $line; do
            if [ "$tok" = a ]; then
                for ((i = 0; i < n; i++)); do [ "${M_LOCK[$i]}" = 1 ] || M_ON[$i]=1; done
            elif [ "$tok" -ge 1 ] 2>/dev/null && [ "$tok" -le "$n" ]; then
                i=$((tok - 1))
                [ "${M_LOCK[$i]}" = 1 ] || M_ON[$i]=$(( 1 - M_ON[$i] ))
            fi
        done
    done
}

# run_task "message" cmd args... : spinner while it runs, ✓/✗ after.
run_task() {
    local msg="$1"; shift
    printf '\n$ %s\n' "$*" >>"$LOG"
    if [ "$FANCY" = 0 ]; then
        if "$@" >>"$LOG" 2>&1; then ok "$msg"; return 0; fi
        err "$msg"; tail -n 5 "$LOG" | sed 's/^/      /' >&2; return 1
    fi
    "$@" >>"$LOG" 2>&1 </dev/null &
    local pid=$! i=0 rc
    local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
    printf '\033[?25l'
    while kill -0 "$pid" 2>/dev/null; do
        printf '\r  %s%s%s %s' "$C_BLUE" "${frames[$((i % 10))]}" "$C_RESET" "$msg"
        i=$((i + 1))
        sleep 0.1
    done
    wait "$pid"; rc=$?
    printf '\r\033[2K\033[?25h'
    if [ "$rc" -eq 0 ]; then ok "$msg"; return 0; fi
    err "$msg"
    tail -n 5 "$LOG" | sed 's/^/      /' >&2
    return "$rc"
}

trap '[ "$FANCY" = 1 ] && printf "\033[?25h"' EXIT
trap '[ "$FANCY" = 1 ] && printf "\033[?25h"; printf "\n"; err "Interrupted"; exit 130' INT

# ------------------------------------------------------------------------------
# Platform detection
# ------------------------------------------------------------------------------
OS=linux; DISTRO=unknown; DISTRO_NAME="Linux"; DISTRO_VER=""; PM=""
detect_platform() {
    if [ "$(uname -s)" = Darwin ]; then
        OS=macos; DISTRO=macos; DISTRO_NAME="macOS $(sw_vers -productVersion 2>/dev/null)"
        command -v brew >/dev/null 2>&1 && PM=brew
        return
    fi
    if [ -r /etc/os-release ]; then
        # Read it in a subshell: os-release defines VERSION, NAME, ID… which
        # would clobber our own variables.
        local id id_like
        DISTRO_NAME="$(. /etc/os-release; echo "${PRETTY_NAME:-Linux}")"
        DISTRO_VER="$(. /etc/os-release; echo "${VERSION_ID:-}")"
        id="$(. /etc/os-release; echo "${ID:-}")"
        id_like="$(. /etc/os-release; echo "${ID_LIKE:-}")"
        case " $id $id_like " in
            *" arch "*) DISTRO=arch ;;
            *" ubuntu "*) DISTRO=ubuntu ;;
            *" debian "*) DISTRO=debian ;;
        esac
        [ "$id" = ubuntu ] && DISTRO=ubuntu
        [ "$id" = debian ] && DISTRO=debian
    fi
    if command -v pacman >/dev/null 2>&1; then PM=pacman
    elif command -v apt-get >/dev/null 2>&1; then PM=apt
    elif command -v brew >/dev/null 2>&1; then PM=brew
    fi
}

SUDO=""
need_sudo() {
    [ "$PM" = brew ] && return 0
    if [ "$(id -u)" -eq 0 ]; then SUDO=""; return 0; fi
    command -v sudo >/dev/null 2>&1 || { warn "sudo not found; can't install packages"; return 1; }
    SUDO="sudo"
    sudo -n true 2>/dev/null && return 0
    [ -z "$TTY_IN" ] && { warn "sudo needs a password but there is no terminal"; return 1; }
    info "Installing the tools you pick needs sudo (your password, once):"
    sudo -v <"$TTY_IN"
}

# ------------------------------------------------------------------------------
# Components
# ------------------------------------------------------------------------------
COMP_IDS=(fish ai ssh starship kitty podman)
COMP_LABELS=("Fish shell" "AI helpers" "SSH agent" "Starship prompt" "Kitty terminal" "Podman limits")
COMP_DESCS=(
    "functions, aliases, completions, man page"
    "ai, explain, ai-bench, Ctrl+G fix (needs an API key)"
    "loads your keys at login · ⚠ takes over agent startup"
    "starship.toml, Catppuccin prompt"
    "kitty.conf, theme, F1 help"
    "systemd memory/CPU cap for rootless containers"
)
COMP_DEFAULT=(1 1 0 0 0 0)
SELECTED=""   # space-separated component ids

comp_available() {
    case "$1" in
        podman) [ "$OS" = linux ] && command -v systemctl >/dev/null 2>&1 ;;
        *) return 0 ;;
    esac
}
has_comp() { case " $SELECTED " in *" $1 "*) return 0 ;; esac; return 1; }

choose_components() {
    step "Components"
    if [ -n "$COMPONENTS_ARG" ]; then
        SELECTED="fish $(printf '%s' "$COMPONENTS_ARG" | tr ',' ' ')"
    elif [ "$ALL" = 1 ]; then
        SELECTED="${COMP_IDS[*]}"
    else
        M_LABEL=(); M_DESC=(); M_ON=(); M_LOCK=(); local ids=() i
        for ((i = 0; i < ${#COMP_IDS[@]}; i++)); do
            comp_available "${COMP_IDS[$i]}" || continue
            ids+=("${COMP_IDS[$i]}")
            M_LABEL+=("${COMP_LABELS[$i]}"); M_DESC+=("${COMP_DESCS[$i]}")
            M_ON+=("${COMP_DEFAULT[$i]}"); [ "${COMP_IDS[$i]}" = fish ] && M_LOCK+=(1) || M_LOCK+=(0)
        done
        menu "What should ina-cli set up?"
        SELECTED=""
        for ((i = 0; i < ${#ids[@]}; i++)); do
            [ "${M_ON[$i]}" = 1 ] && SELECTED="$SELECTED ${ids[$i]}"
        done
        return
    fi
    # Drop unknown/unavailable ids, de-duplicate, keep canonical order.
    local keep="" id
    for id in "${COMP_IDS[@]}"; do
        case " $SELECTED " in *" $id "*)
            if comp_available "$id"; then keep="$keep $id"; ok "$id"
            else warn "$id isn't available on $DISTRO_NAME, skipped"; fi ;;
        esac
    done
    SELECTED="$keep"
}

# ------------------------------------------------------------------------------
# CLI tools. One line per tool:
#   binary|group|why|pacman pkg|apt pkg|brew pkg|selected by default (1/0)
# "-" = not packaged there. group "comp:<id>" = only offered with that component.
# ------------------------------------------------------------------------------
TOOLS=(
    "fish|core|the shell everything is written for|fish|fish|fish|1"
    "git|core|git aliases and functions|git|git|git|1"
    "curl|core|AI backends, myip, downloads|curl|curl|curl|1"
    "jq|core|AI backends, JSON helpers|jq|jq|jq|1"
    "eza|modern|ls / ll / la / lt|eza|eza|eza|1"
    "rg|modern|grep alias (ripgrep)|ripgrep|ripgrep|ripgrep|1"
    "fd|modern|find alias|fd|fd-find|fd|1"
    "bat|modern|cat alias|bat|bat|bat|1"
    "sd|modern|sed alias|sd|sd|sd|1"
    "fzf|modern|Ctrl+R / Ctrl+T fuzzy finder|fzf|fzf|fzf|1"
    "zoxide|modern|smarter cd|zoxide|zoxide|zoxide|1"
    "delta|modern|git pager with syntax colours|git-delta|git-delta|git-delta|1"
    "glow|modern|markdown rendering (explain, .md files)|glow|-|glow|1"
    "dust|modern|du alias|dust|du-dust|dust|0"
    "procs|modern|ps alias|procs|-|procs|0"
    "btm|modern|top / htop alias (bottom)|bottom|-|bottom|0"
    "hyperfine|extra|command benchmarking|hyperfine|hyperfine|hyperfine|0"
    "tokei|extra|code statistics|tokei|-|tokei|0"
    "lsof|extra|port / killport|lsof|lsof|lsof|0"
    "unzip|extra|extract .zip|unzip|unzip|unzip|0"
    "7z|extra|extract .7z|7zip|7zip|sevenzip|0"
    "wl-copy|extra|Wayland clipboard (clip, myip)|wl-clipboard|wl-clipboard|-|0"
    "starship|comp:starship|the prompt itself|starship|-|starship|1"
    "kitty|comp:kitty|the terminal itself|kitty|kitty|--cask kitty|1"
    "podman|comp:podman|rootless containers|podman|podman|-|1"
)

pkg_for() {   # pkg_for <entry> -> package name for $PM, or "-"
    local pacman apt brew
    IFS='|' read -r _ _ _ pacman apt brew _ <<<"$1"
    case "$PM" in
        pacman) printf '%s' "$pacman" ;;
        apt) printf '%s' "$apt" ;;
        brew) printf '%s' "$brew" ;;
        *) printf '%s' "-" ;;
    esac
}

pkg_installable() {   # does the package manager actually offer it?
    local pkg="$1"
    [ "$pkg" = "-" ] && return 1
    case "$PM" in
        apt) apt-cache policy "$pkg" 2>/dev/null | grep 'Candidate: [0-9]' >/dev/null ;;
        pacman) pacman -Si "$pkg" >/dev/null 2>&1 ;;
        brew) return 0 ;;
        *) return 1 ;;
    esac
}

tool_present() {
    local bin="$1"
    command -v "$bin" >/dev/null 2>&1 && return 0
    # Debian/Ubuntu install these under another name (linked later).
    case "$bin" in
        fd) command -v fdfind >/dev/null 2>&1 ;;
        bat) command -v batcat >/dev/null 2>&1 ;;
        kitty) [ -d /Applications/kitty.app ] ;;
        *) return 1 ;;
    esac
}

pm_install() {   # pm_install <pkg>
    case "$PM" in
        pacman) $SUDO pacman -S --needed --noconfirm $1 ;;
        apt) $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -q $1 ;;
        brew) brew install $1 ;;
    esac
}

fish_major() {
    command -v fish >/dev/null 2>&1 || { echo 0; return; }
    fish --version 2>/dev/null | sed -E 's/.*version ([0-9]+).*/\1/'
}

# Debian 12 / Ubuntu 24.04 ship fish 3.x; ina-cli's key bindings need fish 4.
# Offer fish's official repo (Ubuntu PPA / openSUSE Build Service for Debian).
ensure_fish4_repo() {
    [ "$PM" = apt ] || return 0
    local cand
    cand="$(apt-cache policy fish 2>/dev/null | sed -n 's/.*Candidate: \([0-9]*\).*/\1/p' | head -n1)"
    [ "${cand:-0}" -ge 4 ] 2>/dev/null && return 0
    [ "$(fish_major)" -ge 4 ] && return 0
    warn "$DISTRO_NAME packages fish ${cand:-?}.x; ina-cli needs fish 4"
    note "This adds fish's own apt source (a third-party repository) to your system."
    ask_yn "Add fish's official release-4 repository?" y || return 0
    if [ "$DISTRO" = ubuntu ]; then
        run_task "Installing add-apt-repository" pm_install software-properties-common || return 1
        run_task "Adding ppa:fish-shell/release-4" $SUDO add-apt-repository -y ppa:fish-shell/release-4 || return 1
    else
        local v="${DISTRO_VER%%.*}" repo
        repo="https://download.opensuse.org/repositories/shells:/fish:/release:/4/Debian_${v}"
        run_task "Installing gnupg" pm_install "gnupg ca-certificates" || return 1
        run_task "Adding fish release-4 repository (Debian $v)" add_fish_obs_repo "$repo" || return 1
    fi
    run_task "Refreshing package lists" $SUDO apt-get update -q
}

# add_fish_obs_repo <url>: fetch the key to a temp file, refuse an empty one,
# and pin it to this source only (signed-by), not to every repository.
add_fish_obs_repo() {
    local repo="$1" tmp key=/etc/apt/keyrings/shells_fish_release_4.gpg
    tmp="$(mktemp)" || return 1
    if ! curl -fsSL "$repo/Release.key" -o "$tmp" || [ ! -s "$tmp" ]; then
        rm -f "$tmp"; echo "could not download $repo/Release.key"; return 1
    fi
    $SUDO install -d -m 0755 /etc/apt/keyrings &&
        gpg --dearmor <"$tmp" | $SUDO tee "$key" >/dev/null
    rm -f "$tmp"
    $SUDO test -s "$key" || { $SUDO rm -f "$key"; echo "key conversion failed"; return 1; }
    echo "deb [signed-by=$key] $repo/ /" | $SUDO tee /etc/apt/sources.list.d/shells_fish_release_4.list >/dev/null
}

# record_owned <path>: something the installer created outside deploy_file
# (e.g. a symlink), so uninstall removes it too.
record_owned() {
    mkdir -p "$INA_HOME"
    grep -qxF "$1" "$MANIFEST" 2>/dev/null || printf '%s\n' "$1" >>"$MANIFEST"
}

link_debian_names() {
    mkdir -p "$LOCAL_BIN"
    if ! command -v fd >/dev/null 2>&1 && command -v fdfind >/dev/null 2>&1; then
        ln -sf "$(command -v fdfind)" "$LOCAL_BIN/fd" && record_owned "$LOCAL_BIN/fd" && ok "linked fd → fdfind"
    fi
    if ! command -v bat >/dev/null 2>&1 && command -v batcat >/dev/null 2>&1; then
        ln -sf "$(command -v batcat)" "$LOCAL_BIN/bat" && record_owned "$LOCAL_BIN/bat" && ok "linked bat → batcat"
    fi
}

install_starship_script() {
    mkdir -p "$LOCAL_BIN"
    curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "$LOCAL_BIN"
}

install_tools() {
    step "CLI tools"
    if [ -z "$PM" ]; then
        if [ "$OS" = macos ]; then
            warn "Homebrew not found: install it from https://brew.sh, then re-run"
        else
            warn "No supported package manager (pacman, apt or brew) found"
        fi
        report_missing_tools
        return 0
    fi
    info "Package manager: ${C_BOLD}$PM${C_RESET}"
    printf '\n'; show_tool_overview; printf '\n'

    if [ "$NO_TOOLS" = 1 ]; then
        note "not installing anything (--no-tools); here's what's missing:"
        report_missing_tools
        return 0
    fi
    if ! any_tool_missing; then
        ok "Everything ina-cli uses is already installed"
        [ "$PM" = apt ] && link_debian_names
        return 0
    fi
    if [ "$PM" = apt ] || [ "$PM" = pacman ]; then
        need_sudo || { report_missing_tools; return 0; }
    fi
    if [ "$PM" = apt ]; then
        run_task "Refreshing package lists" $SUDO apt-get update -q || true
        ensure_fish4_repo || warn "couldn't add the fish 4 repository; continuing"
    fi

    # Which tools are missing, and which of those can we install?
    local entry bin group why def pkg comp
    local miss_bin=() miss_pkg=() miss_why=() miss_def=() unpackaged=()
    for entry in "${TOOLS[@]}"; do
        IFS='|' read -r bin group why _ _ _ def <<<"$entry"
        case "$group" in comp:*) comp="${group#comp:}"; has_comp "$comp" || continue ;; esac
        if [ "$bin" = fish ] && [ "$(fish_major)" -lt 4 ] && command -v fish >/dev/null 2>&1; then
            : # present but too old: offer the upgrade
        elif tool_present "$bin"; then
            continue
        fi
        pkg="$(pkg_for "$entry")"
        if [ "$bin" = starship ] && ! pkg_installable "$pkg"; then pkg="@starship-script"; fi
        if [ "$pkg" = "@starship-script" ] || pkg_installable "$pkg"; then
            miss_bin+=("$bin"); miss_pkg+=("$pkg"); miss_why+=("$why"); miss_def+=("$def")
        else
            unpackaged+=("$bin")
        fi
    done

    if [ ${#miss_bin[@]} -eq 0 ]; then
        ok "Everything ina-cli uses is already installed"
    else
        M_LABEL=(); M_DESC=(); M_ON=(); M_LOCK=()
        local i
        for ((i = 0; i < ${#miss_bin[@]}; i++)); do
            M_LABEL+=("${miss_bin[$i]}")
            if [ "${miss_pkg[$i]}" = "@starship-script" ]; then
                M_DESC+=("${miss_why[$i]}  · starship.rs installer")
            else
                M_DESC+=("${miss_why[$i]}  · $PM: ${miss_pkg[$i]}")
            fi
            M_ON+=("${miss_def[$i]}"); M_LOCK+=(0)
        done
        menu "Missing tools: pick what to install (all optional)"
        printf '\n'
        local failed=0
        for ((i = 0; i < ${#miss_bin[@]}; i++)); do
            [ "${M_ON[$i]}" = 1 ] || continue
            if [ "${miss_pkg[$i]}" = "@starship-script" ]; then
                run_task "starship (official installer)" install_starship_script || failed=$((failed + 1))
            else
                run_task "${miss_bin[$i]}  ${C_GREY}($PM: ${miss_pkg[$i]})${C_RESET}" pm_install "${miss_pkg[$i]}" || failed=$((failed + 1))
            fi
        done
        [ "$failed" -gt 0 ] && warn "$failed package(s) failed; details in $LOG"
    fi
    [ "$PM" = apt ] && link_debian_names
    if [ ${#unpackaged[@]} -gt 0 ]; then
        note "Not packaged for $PM (install by hand if you want them): ${unpackaged[*]}"
    fi
    if [ "$(fish_major)" -lt 4 ]; then
        warn "fish 4 or newer is required (found: $(fish --version 2>/dev/null || echo none))"
    fi
}

# show_tool_overview: every tool ina-cli knows about, grouped, ✓ installed / ✗ missing.
show_tool_overview() {
    local g label entry bin group why n line cell mark have=0 total=0
    for g in core modern extra comp; do
        case "$g" in
            core) label="core" ;; modern) label="modern" ;; extra) label="extras" ;; comp) label="components" ;;
        esac
        n=0; line=""
        for entry in "${TOOLS[@]}"; do
            IFS='|' read -r bin group why _ _ _ _ <<<"$entry"
            case "$group" in
                comp:*) [ "$g" = comp ] || continue; has_comp "${group#comp:}" || continue ;;
                *) [ "$group" = "$g" ] || continue ;;
            esac
            total=$((total + 1))
            if tool_present "$bin"; then mark="${C_GREEN}✓${C_RESET}"; have=$((have + 1))
            else mark="${C_RED}✗${C_RESET}"; fi
            cell="$(printf '%s %-10s' "$mark" "$bin")"
            line="$line$cell"; n=$((n + 1))
            if [ "$n" -eq 5 ]; then
                printf '  %s%-11s%s %s\n' "$C_GREY" "$label" "$C_RESET" "$line"
                label=""; line=""; n=0
            fi
        done
        [ -n "$line" ] && printf '  %s%-11s%s %s\n' "$C_GREY" "$label" "$C_RESET" "$line"
    done
    note "$have of $total installed"
}

# any_tool_missing: quick check (no package manager calls) before asking for sudo.
any_tool_missing() {
    local entry bin group
    [ "$(fish_major)" -lt 4 ] && return 0
    for entry in "${TOOLS[@]}"; do
        IFS='|' read -r bin group _ <<<"$entry"
        case "$group" in comp:*) has_comp "${group#comp:}" || continue ;; esac
        tool_present "$bin" || return 0
    done
    return 1
}

report_missing_tools() {
    local entry bin group why pkg missing=0
    for entry in "${TOOLS[@]}"; do
        IFS='|' read -r bin group why _ _ _ _ <<<"$entry"
        case "$group" in comp:*) [ -n "$SELECTED" ] && ! has_comp "${group#comp:}" && continue ;; esac
        tool_present "$bin" && continue
        pkg="$(pkg_for "$entry")"
        printf '  %s✗%s %-10s %s%s%s\n' "$C_RED" "$C_RESET" "$bin" "$C_GREY" "$why${pkg:+ · $PM: $pkg}" "$C_RESET"
        missing=$((missing + 1))
    done
    [ "$missing" -eq 0 ] && ok "All tools ina-cli can use are installed"
    note "Every tool is optional: a feature whose tool is missing simply stays off."
}

# ------------------------------------------------------------------------------
# Fonts
# ------------------------------------------------------------------------------
# Popular Nerd Fonts, all free (OFL or similar). One line per font:
#   archive | family name (as fontconfig/kitty know it) | Homebrew cask | why
# The archive name is the file on the Nerd Fonts release page.
FONTS=(
    "JetBrainsMono|JetBrainsMono Nerd Font|font-jetbrains-mono-nerd-font|ina-cli's default (kitty.conf)"
    "FiraCode|FiraCode Nerd Font|font-fira-code-nerd-font|ligatures; hugely popular"
    "CascadiaCode|CaskaydiaCove Nerd Font|font-caskaydia-cove-nerd-font|Microsoft's Cascadia Code"
    "Hack|Hack Nerd Font|font-hack-nerd-font|plain and very legible"
    "Meslo|MesloLGS Nerd Font|font-meslo-lg-nerd-font|Menlo-style; powerlevel10k's pick"
    "SourceCodePro|SauceCodePro Nerd Font|font-sauce-code-pro-nerd-font|Adobe Source Code Pro"
    "Iosevka|Iosevka Nerd Font|font-iosevka-nerd-font|narrow: more columns per screen"
    "UbuntuMono|UbuntuMono Nerd Font|font-ubuntu-mono-nerd-font|Ubuntu's terminal font"
)
FONT_NAME="JetBrainsMono Nerd Font"

# font_installed [family]: default ina-cli's font.
font_installed() {
    local fam="${1:-$FONT_NAME}" glob
    glob="$(printf '%s' "$fam" | tr -d ' ')"
    if [ "$OS" = macos ]; then
        ls "$HOME/Library/Fonts/$glob"* >/dev/null 2>&1 || ls "/Library/Fonts/$glob"* >/dev/null 2>&1
    else
        command -v fc-list >/dev/null 2>&1 && fc-list 2>/dev/null | grep -F "$fam" >/dev/null
    fi
}

# download_font <archive> <family> <cask>
download_font() {
    local archive="$1" fam="$2" cask="$3"
    if [ "$OS" = macos ] && [ "$PM" = brew ]; then
        brew install --cask "$cask"
        return
    fi
    local dest
    dest="$HOME/.local/share/fonts/$(printf '%s' "$fam" | tr -d ' ')"
    [ "$OS" = macos ] && dest="$HOME/Library/Fonts"
    local tmp; tmp="$(mktemp -d)"
    curl -fsSL -o "$tmp/f.tar.xz" "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$archive.tar.xz" &&
        mkdir -p "$dest" && tar -xJf "$tmp/f.tar.xz" -C "$dest" &&
        { command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$dest" || true; }
    local rc=$?
    rm -rf "$tmp"
    return $rc
}

# Unpacking needs xz; fc-cache comes with fontconfig. Desktops have both,
# minimal systems may not.
ensure_font_deps() {
    [ "$OS" = linux ] || return 0
    local need=""
    command -v xz >/dev/null 2>&1 || { [ "$PM" = apt ] && need="xz-utils" || need="xz"; }
    command -v fc-cache >/dev/null 2>&1 || need="$need fontconfig"
    [ -n "$need" ] || return 0
    { [ "$PM" = apt ] || [ "$PM" = pacman ]; } || return 0
    if [ -z "$SUDO" ] && [ "$(id -u)" -ne 0 ]; then need_sudo || return 0; fi
    run_task "Installing font tools ($need)" pm_install "$need" || true
}

install_fonts() {
    step "Fonts"
    if [ "$NO_FONTS" = 1 ]; then note "skipped (--no-fonts)"; return; fi
    note "Kitty, the prompt, eza and podmon use Nerd Font icons. All of these are free."
    local entry archive fam cask why i any_new=0
    local f_arch=() f_fam=() f_cask=()
    M_LABEL=(); M_DESC=(); M_ON=(); M_LOCK=()
    for entry in "${FONTS[@]}"; do
        IFS='|' read -r archive fam cask why <<<"$entry"
        f_arch+=("$archive"); f_fam+=("$fam"); f_cask+=("$cask")
        M_LABEL+=("$fam")
        if font_installed "$fam"; then
            M_DESC+=("installed"); M_ON+=(1); M_LOCK+=(1)
        else
            M_DESC+=("$why"); M_LOCK+=(0)
            # ina-cli's own font is ticked when kitty (which uses it) is chosen.
            if [ "$archive" = JetBrainsMono ] && has_comp kitty; then M_ON+=(1); else M_ON+=(0); fi
            any_new=1
        fi
    done
    if [ "$any_new" = 0 ]; then ok "All ${#FONTS[@]} fonts are already installed"; return; fi
    menu "Nerd Fonts to download (installed ones are ticked and fixed)"
    printf '\n'
    local chosen=() failed=0
    for ((i = 0; i < ${#FONTS[@]}; i++)); do
        [ "${M_ON[$i]}" = 1 ] && [ "${M_LOCK[$i]}" = 0 ] && chosen+=("$i")
    done
    if [ ${#chosen[@]} -eq 0 ]; then
        font_installed || note "no fonts downloaded; set your terminal to any Nerd Font for icons"
        return
    fi
    if [ "$OS" = macos ] && [ "$PM" != brew ] || [ "$OS" = linux ]; then
        command -v curl >/dev/null 2>&1 || { warn "curl is needed to download fonts"; return; }
    fi
    ensure_font_deps
    local got=()
    for i in "${chosen[@]}"; do
        if run_task "Downloading ${f_fam[$i]}" download_font "${f_arch[$i]}" "${f_fam[$i]}" "${f_cask[$i]}"; then
            got+=("${f_fam[$i]}")
        else
            failed=$((failed + 1))
        fi
    done
    [ "$failed" -gt 0 ] && warn "$failed font(s) failed; get them from https://www.nerdfonts.com"
    pick_kitty_font "${got[@]+"${got[@]}"}"
}

# pick_kitty_font <family...>: kitty.conf uses JetBrainsMono. If you just
# downloaded something else, offer to make kitty use it via local.conf (your
# file: ina-cli never overwrites it).
pick_kitty_font() {
    has_comp kitty || return 0
    local fam pick=""
    for fam in "$@"; do [ "$fam" = "$FONT_NAME" ] || { pick="$fam"; break; }; done
    [ -n "$pick" ] || return 0
    local conf="$KITTY_DIR/local.conf"
    if [ -f "$conf" ] && grep -E '^[[:space:]]*font_family' "$conf" >/dev/null; then
        note "kitty font already set in $(tildify "$conf"); left as is"
        return 0
    fi
    if ask_yn "Use $pick in kitty? (sets font_family in ~/.config/kitty/local.conf)" y; then
        mkdir -p "$KITTY_DIR"
        printf '# Added by the ina-cli installer; change it any time.\nfont_family %s\n' "$pick" >>"$conf"
        ok "kitty will use $pick (reload kitty: Ctrl+Shift+F5)"
    fi
}

# ------------------------------------------------------------------------------
# Deploy
# ------------------------------------------------------------------------------
# Originals of files ina-cli replaced, mirrored by path under $HOME. A file is
# backed up the first time ina-cli replaces it and never overwritten, however
# many runs later that happens; uninstall moves each one back.
BACKUP_DIR="$INA_HOME/backups/original"
exists() { [ -e "$1" ] || [ -L "$1" ]; }

# deploy_file <src> <dst> : back up a differing existing file, copy, record.
DEPLOYED=0; BACKED_UP=0; DEPLOYED_LIST=""
deploy_file() {
    local src="$1" dst="$2"
    local rel="${dst#"$HOME"/}"
    # Not ours (or replaced by a symlink since): keep the user's copy, even if
    # identical, so uninstall can put it back. cp -P keeps a symlink a symlink.
    if exists "$dst" && { [ -L "$dst" ] || ! grep -qxF "$dst" "$MANIFEST" 2>/dev/null; }; then
        if ! exists "$BACKUP_DIR/$rel"; then
            mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
            cp -pP "$dst" "$BACKUP_DIR/$rel"
            BACKED_UP=$((BACKED_UP + 1))
        fi
    fi
    # Never write through a symlink into someone's dotfiles repo.
    [ -L "$dst" ] && rm -f "$dst"
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    grep -qxF "$dst" "$MANIFEST" 2>/dev/null || printf '%s\n' "$dst" >>"$MANIFEST"
    [ -n "$DEPLOYED_LIST" ] && printf '%s\n' "$dst" >>"$DEPLOYED_LIST"
    DEPLOYED=$((DEPLOYED + 1))
}

# remove_owned <path>: delete a file ina-cli installed and move the user's
# original back if there is one. Prints "restored" when it did.
remove_owned() {
    local f="$1" rel="${1#"$HOME"/}"
    rm -f "$f"
    if exists "$BACKUP_DIR/$rel"; then
        mkdir -p "$(dirname "$f")"
        mv "$BACKUP_DIR/$rel" "$f" && echo restored
    fi
}

# prune_manifest: files from an earlier run that this run didn't deploy (a
# component you unticked, a file the repo dropped) are removed or restored.
prune_manifest() {
    local f keep pruned=0
    keep="$(mktemp)"
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        case "$f" in "$LOCAL_BIN"/*) echo "$f" >>"$keep"; continue ;; esac
        if grep -qxF "$f" "$DEPLOYED_LIST"; then echo "$f" >>"$keep"
        else remove_owned "$f" >/dev/null; pruned=$((pruned + 1)); fi
    done <"$MANIFEST"
    mv "$keep" "$MANIFEST"
    [ "$pruned" -gt 0 ] && note "$pruned file(s) no longer selected were removed"
    return 0
}

# sed_escape <text>: safe as the replacement side of s|...|...|.
sed_escape() { printf '%s' "$1" | sed -e 's/[\\|&]/\\&/g'; }

# deploy_rendered <src> <dst> sed-expr... : like deploy_file, after substitution.
deploy_rendered() {
    local src="$1" dst="$2"; shift 2
    local tmp; tmp="$(mktemp)"
    if ! sed "$@" "$src" >"$tmp"; then
        rm -f "$tmp"; err "couldn't render $(tildify "$dst")"; return 1
    fi
    deploy_file "$tmp" "$dst"
    rm -f "$tmp"
}

deploy_dir() {   # deploy_dir <srcdir> <dstdir> [skip-basename...]
    local src="$1" dstd="$2" f b; shift 2
    for f in "$src"/*; do
        [ -f "$f" ] || continue
        b="$(basename "$f")"
        case " $* " in *" $b "*) continue ;; esac
        deploy_file "$f" "$dstd/$b"
    done
}

valid_mem() { grep -Eq '^[0-9]+[KMGT]?$' <<<"$1"; }
valid_cpus() { [ -z "$1" ] || grep -Eq '^[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*$' <<<"$1"; }

state_get() { [ -f "$STATE_FILE" ] && sed -n "s/^$1=//p" "$STATE_FILE" | tail -n1; }

deploy() {
    step "Install configs"
    mkdir -p "$INA_HOME"
    touch "$MANIFEST"
    DEPLOYED_LIST="$(mktemp)"

    if has_comp fish; then
        deploy_dir "$CONFIGS_DIR/conf.d" "$FISH_DIR/conf.d" ai.fish 01-ssh-agent.fish
        deploy_dir "$CONFIGS_DIR/functions" "$FISH_DIR/functions"
        deploy_dir "$CONFIGS_DIR/completions" "$FISH_DIR/completions"
        deploy_file "$MAN_SRC" "$MAN_DIR/ina-cli.1"
        deploy_rendered "$CONFIGS_DIR/INA.CLI.md" "$HOME/.config/INA.CLI.md" -e "s|@INA_CLI_DIR@|$(sed_escape "$PROJECT_DIR")|g"
        ok "fish: conf.d, functions, completions, man page"
    fi
    if has_comp ai; then
        deploy_file "$CONFIGS_DIR/conf.d/ai.fish" "$FISH_DIR/conf.d/ai.fish"
        ok "AI helpers (ai, explain, ai-bench, ai-backend)"
    fi
    if has_comp ssh; then
        deploy_file "$CONFIGS_DIR/conf.d/01-ssh-agent.fish" "$FISH_DIR/conf.d/01-ssh-agent.fish"
        ok "SSH agent (reuses a running agent; keys from INA_SSH_KEYS or ~/.ssh/*.pub)"
    fi
    if has_comp starship; then
        deploy_file "$CONFIGS_DIR/starship.toml" "$STARSHIP_CONFIG"
        ok "starship.toml"
    fi
    if has_comp kitty; then
        deploy_file "$CONFIGS_DIR/kitty.conf" "$KITTY_DIR/kitty.conf"
        deploy_file "$CONFIGS_DIR/current-theme.conf" "$KITTY_DIR/current-theme.conf"
        if [ "$OS" = linux ]; then
            deploy_dir "$CONFIGS_DIR/applications" "$APPLICATIONS_DIR"
            command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPLICATIONS_DIR" >/dev/null 2>&1
        fi
        ok "kitty.conf + Catppuccin theme (personal tweaks: ~/.config/kitty/local.conf)"
    fi
    if has_comp podman; then
        local mem cpus line
        mem="${INA_PODMAN_MEMORY:-$(state_get podman_memory)}"
        cpus="${INA_PODMAN_CPUS-$(state_get podman_cpus)}"
        if [ -z "$mem" ] || { [ "$ASSUME_YES" = 0 ] && [ -z "${INA_PODMAN_MEMORY:-}" ]; }; then
            mem="$(ask_text "Soft memory cap for containers" "${mem:-8G}")"
            while ! valid_mem "$mem" && [ -n "$TTY_IN" ] && [ "$ASSUME_YES" = 0 ]; do
                warn "use a size like 8G, 512M or 16384M"
                mem="$(ask_text "Soft memory cap for containers" "8G")"
            done
            cpus="$(ask_text "Pin containers to CPUs, e.g. 12-19 (blank = all; see lscpu -e)" "$cpus")"
            while ! valid_cpus "$cpus" && [ -n "$TTY_IN" ] && [ "$ASSUME_YES" = 0 ]; do
                warn "use CPU numbers and ranges like 0-3 or 2,4,6-7, or leave it blank"
                cpus="$(ask_text "Pin containers to CPUs (blank = all)" "")"
            done
        fi
        valid_mem "$mem" || die "invalid podman memory cap: '$mem' (e.g. 8G)"
        valid_cpus "$cpus" || die "invalid podman CPU list: '$cpus' (e.g. 12-19)"
        line="# AllowedCPUs="
        [ -n "$cpus" ] && line="AllowedCPUs=$cpus"
        deploy_rendered "$CONFIGS_DIR/systemd/user/user.slice.d/50-podman-limits.conf" \
            "$SYSTEMD_USER_DIR/user.slice.d/50-podman-limits.conf" \
            -e "s|@MEMORY_HIGH@|$mem|" -e "s|@ALLOWED_CPUS_LINE@|$line|"
        systemctl --user daemon-reload >/dev/null 2>&1 || true
        ok "podman limits: MemoryHigh=$mem${cpus:+, AllowedCPUs=$cpus}"
        PODMAN_MEM="$mem"; PODMAN_CPUS="$cpus"
    fi

    # Where the repo lives (read by conf.d/00-ina-cli.fish, ina-cli, ina-doctor).
    local qdir; qdir="$(printf '%s' "$PROJECT_DIR" | sed -e "s/\\\\/\\\\\\\\/g" -e "s/'/\\\\'/g")"
    printf "# Written by the ina-cli installer.\nset -gx INA_CLI_DIR '%s'\n" "$qdir" >"$INA_HOME/env.fish"
    prune_manifest

    # Your personal file: created once, never overwritten or removed.
    if [ ! -f "$INA_HOME/local.fish" ]; then
        cp "$CONFIGS_DIR/local.fish.example" "$INA_HOME/local.fish"
        ok "created ~/.config/ina-cli/local.fish for your own aliases and settings"
    fi

    # Update the man database where man-db is used.
    command -v mandb >/dev/null 2>&1 && mandb -q "$HOME/.local/share/man" >/dev/null 2>&1 || true

    {
        echo "version=$VERSION"
        echo "repo=$PROJECT_DIR"
        echo "components=$(echo $SELECTED | tr ' ' ',')"
        echo "installed=$(date '+%Y-%m-%d %H:%M')"
        [ -n "${PODMAN_MEM:-}" ] && echo "podman_memory=$PODMAN_MEM"
        has_comp podman && echo "podman_cpus=${PODMAN_CPUS:-}"
        [ -d "$BACKUP_DIR" ] && echo "backup=$BACKUP_DIR"
    } >"$STATE_FILE.new"
    mv "$STATE_FILE.new" "$STATE_FILE"

    note "$DEPLOYED file(s) installed"
    [ "$BACKED_UP" -gt 0 ] && note "$BACKED_UP existing file(s) backed up to $(tildify "$BACKUP_DIR")"
    rm -f "$DEPLOYED_LIST"
    return 0
}

# ------------------------------------------------------------------------------
# Finish: default shell + next steps
# ------------------------------------------------------------------------------
# The account's login shell (what chsh changes), not $SHELL: $SHELL is inherited
# from whatever started the installer and can differ from the account setting.
login_shell() {
    local sh=""
    if command -v getent >/dev/null 2>&1; then
        sh="$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7)"
    elif command -v dscl >/dev/null 2>&1; then
        sh="$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}')"
    fi
    printf '%s' "${sh:-${SHELL:-sh}}"
}

finish() {
    step "Done"
    local fish_bin; fish_bin="$(command -v fish || true)"
    local cur_shell; cur_shell="$(basename "$(login_shell)")"
    if [ -z "$fish_bin" ]; then
        warn "fish isn't installed, so your login shell stays $cur_shell"
    elif [ "$cur_shell" = fish ]; then
        ok "fish is already your login shell"
    elif [ "$ASSUME_YES" = 1 ] && [ "$SET_SHELL" != 1 ]; then
        note "login shell left as $cur_shell; pass --default-shell to switch, or run: chsh -s $fish_bin"
    else
        info "ina-cli lives in fish; making it your login shell means every new terminal starts there."
        if [ "$SET_SHELL" = 1 ] || ask_yn "Make fish your default (login) shell?" y; then
            [ -z "$SUDO" ] && [ "$(id -u)" -ne 0 ] && SUDO=sudo
            grep -qx "$fish_bin" /etc/shells 2>/dev/null || echo "$fish_bin" | $SUDO tee -a /etc/shells >/dev/null
            if chsh -s "$fish_bin" <"${TTY_IN:-/dev/null}"; then ok "login shell is now fish (log out and back in)"
            else warn "chsh failed; run: chsh -s $fish_bin"; fi
        else
            note "kept $cur_shell; switch later with: chsh -s $fish_bin"
        fi
    fi
    printf '\n  %s%sina-cli is ready.%s\n\n' "$C_GREEN" "$C_BOLD" "$C_RESET"
    printf '  %sNext%s\n' "$C_BOLD" "$C_RESET"
    printf '    %sexec fish%s                  start a fresh shell\n' "$C_BLUE" "$C_RESET"
    printf '    %sman ina-cli%s                every command (F1 in kitty)\n' "$C_BLUE" "$C_RESET"
    if has_comp ai; then
        printf '    %sset -Ux ANTHROPIC_API_KEY …%s  or GEMINI_API_KEY / OPENAI_API_KEY, for ai/explain\n' "$C_BLUE" "$C_RESET"
    fi
    printf '    %s~/.config/ina-cli/local.fish%s  your own aliases and settings\n' "$C_BLUE" "$C_RESET"
    printf '    %sina-cli update%s · %sina-cli uninstall%s\n\n' "$C_BLUE" "$C_RESET" "$C_BLUE" "$C_RESET"
}

# ------------------------------------------------------------------------------
# Maintenance modes
# ------------------------------------------------------------------------------
uninstall() {
    banner
    [ -f "$MANIFEST" ] || die "ina-cli doesn't look installed (no $MANIFEST)"
    local count; count="$(grep -c . "$MANIFEST" || true)"
    local backup=""; [ -d "$BACKUP_DIR" ] && backup="$BACKUP_DIR"
    info "Removes $count installed file(s)${backup:+ and puts back the originals it replaced}."
    note "Your ~/.config/ina-cli/local.fish is kept."
    if [ "$ASSUME_YES" != 1 ]; then
        ask_yn "Uninstall ina-cli?" n || { info "Nothing changed."; exit 0; }
    fi
    local f removed=0 restored=0
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        removed=$((removed + 1))
        [ "$(remove_owned "$f")" = restored ] && restored=$((restored + 1))
    done <"$MANIFEST"
    # Drop now-empty backup folders.
    [ -d "$BACKUP_DIR" ] && find "$BACKUP_DIR" -depth -type d -empty -delete 2>/dev/null
    rmdir "$INA_HOME/backups" 2>/dev/null || true
    rm -f "$MANIFEST" "$STATE_FILE" "$INA_HOME/env.fish"
    command -v systemctl >/dev/null 2>&1 && systemctl --user daemon-reload >/dev/null 2>&1 || true
    ok "removed $removed file(s), restored $restored from backup"
    note "Repo left at $PROJECT_DIR (delete it if you like)."
}

update() {
    banner
    if [ -d "$PROJECT_DIR/.git" ]; then
        run_task "Pulling the latest ina-cli" git -C "$PROJECT_DIR" pull --ff-only || die "git pull failed (local changes?)"
    fi
    local comps; comps="$(state_get components)"
    [ -n "$comps" ] || comps="fish,ai"
    # Re-exec the (possibly updated) installer non-interactively.
    exec bash "$PROJECT_DIR/scripts/install.sh" --yes --quiet --no-tools --no-fonts --components "$comps"
}

check_drift() {
    banner
    [ -f "$MANIFEST" ] || die "ina-cli doesn't look installed (no $MANIFEST)"
    local f src differ=0 missing=0 rel
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        case "$f" in
            "$FISH_DIR"/conf.d/*) src="$CONFIGS_DIR/conf.d/$(basename "$f")" ;;
            "$FISH_DIR"/functions/*) src="$CONFIGS_DIR/functions/$(basename "$f")" ;;
            "$FISH_DIR"/completions/*) src="$CONFIGS_DIR/completions/$(basename "$f")" ;;
            "$KITTY_DIR"/*) src="$CONFIGS_DIR/$(basename "$f")" ;;
            "$STARSHIP_CONFIG") src="$CONFIGS_DIR/starship.toml" ;;
            "$MAN_DIR/ina-cli.1") src="$MAN_SRC" ;;
            "$APPLICATIONS_DIR"/*) src="$CONFIGS_DIR/applications/$(basename "$f")" ;;
            *) continue ;;   # rendered files (INA.CLI.md, systemd) are templated
        esac
        rel="$(tildify "$f")"
        if [ ! -f "$f" ]; then warn "missing: $rel"; missing=$((missing + 1))
        elif [ ! -f "$src" ]; then warn "no longer in the repo: $rel"; differ=$((differ + 1))
        elif ! same_file "$src" "$f"; then warn "differs: $rel"; differ=$((differ + 1)); fi
    done <"$MANIFEST"
    if [ $((differ + missing)) -eq 0 ]; then ok "Deployed files match the repo"; return 0; fi
    note "Copy live edits back into $PROJECT_DIR, or redeploy with: ina-cli update"
    return 1
}

show_help() {
    cat <<EOF
ina-cli installer v$VERSION

Usage: ./scripts/install.sh [OPTIONS]

Install (interactive unless --yes):
  -y, --yes             no questions; recommended defaults. On Debian/Ubuntu
                        with fish 3.x this adds fish's official apt source
  --all                 every component available on this system
  --components LIST     comma-separated: ai,ssh,starship,kitty,podman (fish is always in)
  --no-tools            don't install CLI tools (still lists what's missing)
  --default-shell       make fish the login shell without asking (asked by default; off with --yes)
  --no-fonts            skip the Nerd Fonts step
  --configs-only        deploy configs only (same components as last time)
  --man-only            install the man page only
  --quiet               no banner

Maintenance:
  --update              git pull, then redeploy the installed components
  --uninstall           remove installed files, put back the originals they replaced
  --check               compare deployed files with the repo
  --check-tools         list which optional tools are missing
  --test                run the test suite
  -h, --help            this help

Environment:
  INA_PODMAN_MEMORY, INA_PODMAN_CPUS   podman limits without prompting
  NO_COLOR=1                           plain output

Repo: $PROJECT_DIR
EOF
}

# ------------------------------------------------------------------------------
# Main
# ------------------------------------------------------------------------------
ASSUME_YES=0; ALL=0; SET_SHELL=0; NO_TOOLS=0; NO_FONTS=0; QUIET=0; COMPONENTS_ARG=""; MODE=install
while [ $# -gt 0 ]; do
    case "$1" in
        -y|--yes) ASSUME_YES=1 ;;
        --all) ALL=1 ;;
        --components) shift; COMPONENTS_ARG="${1:-}" ;;
        --components=*) COMPONENTS_ARG="${1#*=}" ;;
        --no-tools) NO_TOOLS=1 ;;
        --default-shell) SET_SHELL=1 ;;
        --no-fonts) NO_FONTS=1 ;;
        --quiet) QUIET=1 ;;
        --configs-only) MODE=configs ;;
        --man-only) MODE="man" ;;
        --update) MODE=update ;;
        --uninstall) MODE=uninstall ;;
        --check) MODE=check ;;
        --check-tools) MODE=tools ;;
        --test) MODE="test" ;;
        --force) ;;   # accepted for compatibility; drift no longer blocks
        -h|--help) show_help; exit 0 ;;
        *) err "Unknown option: $1"; echo; show_help; exit 1 ;;
    esac
    shift
done

detect_platform

case "$MODE" in
    uninstall) uninstall; exit $? ;;
    update) update ;;
    check) check_drift; exit $? ;;
    test) exec "$PROJECT_DIR/tests/run.sh" ;;
    tools) banner; step "CLI tools"; report_missing_tools; exit 0 ;;
    man)
        mkdir -p "$INA_HOME"; touch "$MANIFEST"
        deploy_file "$MAN_SRC" "$MAN_DIR/ina-cli.1"
        command -v mandb >/dev/null 2>&1 && mandb -q "$HOME/.local/share/man" >/dev/null 2>&1 || true
        ok "man page installed: man ina-cli"
        exit 0 ;;
    configs)
        ASSUME_YES=1; QUIET=1; STEPS=1
        comps="$(state_get components)"
        SELECTED="$(echo "${COMPONENTS_ARG:-${comps:-fish,ai,starship,kitty}}" | tr ',' ' ')"
        case " $SELECTED " in *" fish "*) ;; *) SELECTED="fish $SELECTED" ;; esac
        deploy
        exit 0 ;;
esac

banner
info "System: ${C_BOLD}$DISTRO_NAME${C_RESET}   Repo: $(tildify "$PROJECT_DIR")"
case "$DISTRO" in
    arch|debian|ubuntu|macos) ;;
    *) warn "Untested system: configs will install, tool installs may not work" ;;
esac

choose_components
install_tools
install_fonts
deploy
finish
rm -f "$LOG"
