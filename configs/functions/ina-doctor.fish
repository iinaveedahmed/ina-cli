# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function ina-doctor --description 'Check the ina-cli setup: repo, deployed configs, man page, tools, AI, SSH, git'
    if contains -- -h $argv; or contains -- --help $argv
        echo "Usage: ina-doctor"
        echo
        echo "Read-only health check of the ina-cli setup: repository state, drift between"
        echo "the repo and ~/.config, man page, core tools, AI backend keys and cache, SSH"
        echo "agent and git pager. Prints ✓ ok, ! warning, ✗ problem; exits 1 on any problem."
        echo
        echo "The repository path comes from \$INA_CLI_DIR (set by the installer; default ~/.local/share/ina-cli)."
        return 0
    end

    set -l repo $HOME/.local/share/ina-cli
    set -q INA_CLI_DIR; and set repo $INA_CLI_DIR
    set -l cfg $HOME/.config
    set -l good (set_color green)"  ✓"(set_color normal)
    set -l warn (set_color yellow)"  !"(set_color normal)
    set -l bad (set_color red)"  ✗"(set_color normal)
    set -l warnings 0
    set -l problems 0

    # --- Repository ---------------------------------------------------------
    set_color --bold; echo Repository; set_color normal
    if not test -d $repo/configs
        echo "$bad repository not found at $repo (set INA_CLI_DIR)"
        echo
        echo (set_color red)"1 problem"(set_color normal)
        return 1
    end
    echo "$good $repo"
    if command -v git >/dev/null 2>&1
        set -l dirty (command git -C $repo status --porcelain 2>/dev/null)
        if test (count $dirty) -gt 0
            echo "$warn "(count $dirty)" uncommitted change(s) (git -C $repo status)"
            set warnings (math $warnings + 1)
        else
            echo "$good working tree clean"
        end
        set -l ahead (command git -C $repo rev-list --count '@{u}..HEAD' 2>/dev/null)
        if test -n "$ahead"; and test $ahead -gt 0
            echo "$warn $ahead commit(s) not pushed"
            set warnings (math $warnings + 1)
        end
    end

    # --- Drift: repo configs vs ~/.config -------------------------------------
    echo
    set_color --bold; echo "Deployed configs"; set_color normal
    set -l pairs \
        $repo/configs/conf.d $cfg/fish/conf.d \
        $repo/configs/functions $cfg/fish/functions \
        $repo/configs/completions $cfg/fish/completions
    set -l differ
    set -l missing
    for i in (seq 1 2 (count $pairs))
        set -l src $pairs[$i]
        set -l dst $pairs[(math $i + 1)]
        test -d $src; or continue
        for f in $src/*
            test -f $f; or continue
            set -l target $dst/(path basename $f)
            if not test -f $target
                set -a missing (string replace $repo/configs/ '' -- $f)
            else if test (command cksum <$f) != (command cksum <$target)
                set -a differ (string replace $repo/configs/ '' -- $f)
            end
        end
    end
    for pair in kitty.conf:kitty/kitty.conf \
            current-theme.conf:kitty/current-theme.conf starship.toml:starship.toml
        set -l p (string split : -- $pair)
        test -f $repo/configs/$p[1]; or continue
        if not test -f $cfg/$p[2]
            set -a missing $p[1]
        else if test (command cksum <$repo/configs/$p[1]) != (command cksum <$cfg/$p[2])
            set -a differ $p[1]
        end
    end
    if test (count $differ) -eq 0 -a (count $missing) -eq 0
        echo "$good ~/.config matches the repository"
    end
    if test (count $differ) -gt 0
        echo "$warn "(count $differ)" file(s) differ from ~/.config: "(string join ', ' -- $differ)
        echo "      compare: ./scripts/install.sh --check"
        set warnings (math $warnings + 1)
    end
    if test (count $missing) -gt 0
        echo "$warn "(count $missing)" file(s) not deployed: "(string join ', ' -- $missing)
        set warnings (math $warnings + 1)
    end

    # --- Man page -------------------------------------------------------------
    set -l man_dst $HOME/.local/share/man/man1/ina-cli.1
    if not test -f $man_dst
        echo "$bad man page not installed: ./scripts/install.sh --man-only"
        set problems (math $problems + 1)
    else if test (command cksum <$repo/man/ina-cli.1) != (command cksum <$man_dst)
        echo "$warn man page is out of date: ./scripts/install.sh --man-only"
        set warnings (math $warnings + 1)
    else
        echo "$good man page installed and current"
    end

    # --- Tools ----------------------------------------------------------------
    echo
    set_color --bold; echo Tools; set_color normal
    set -l core git curl jq fzf lsof
    set -l nice delta starship eza rg fd bat zoxide mise
    set -l lacking_core
    set -l lacking_nice
    for t in $core
        command -v $t >/dev/null 2>&1; or set -a lacking_core $t
    end
    for t in $nice
        command -v $t >/dev/null 2>&1; or set -a lacking_nice $t
    end
    if test (count $lacking_core) -gt 0
        echo "$bad missing core tools: $lacking_core"
        set problems (math $problems + 1)
    else
        echo "$good core tools: $core"
    end
    if test (count $lacking_nice) -gt 0
        echo "$warn missing optional tools: $lacking_nice"
        set warnings (math $warnings + 1)
    else
        echo "$good modern tools: $nice"
    end
    echo "      full list: ./scripts/install.sh --check-tools"

    # --- AI backend -----------------------------------------------------------
    echo
    set_color --bold; echo "AI backend"; set_color normal
    set -l keys
    for k in ANTHROPIC_API_KEY GEMINI_API_KEY OPENAI_API_KEY
        set -q $k; and test -n "$$k"; and set -a keys $k
    end
    if test (count $keys) -eq 0
        echo "$bad no API key set (ANTHROPIC_API_KEY, GEMINI_API_KEY or OPENAI_API_KEY)"
        set problems (math $problems + 1)
    else
        echo "$good API keys: $keys"
    end
    set -l cache $HOME/.cache/ina-cli/ai-backend
    set -q __ai_cache; and set cache $__ai_cache
    if not test -s $cache
        echo "$warn no benchmark cached yet: run ai-bench"
        set warnings (math $warnings + 1)
    else
        set -l top (string split \t -- (command head -n1 $cache))
        set -l days (math -s0 "($(command date +%s) - $top[4]) / 86400")
        echo "$good primary: $top[1] / $top[2] ($top[3] ms, benchmarked $days day(s) ago)"
        if test $days -ge 30
            echo "$warn benchmark is over 30 days old: run ai-bench"
            set warnings (math $warnings + 1)
        end
    end

    # --- SSH agent ------------------------------------------------------------
    echo
    set_color --bold; echo "SSH agent"; set_color normal
    if not command -v ssh-add >/dev/null 2>&1
        echo "$warn ssh-add not installed"
        set warnings (math $warnings + 1)
    else
        set -l loaded (command ssh-add -l 2>/dev/null)
        switch $status
            case 0
                echo "$good agent running, "(count $loaded)" key(s) loaded"
            case 1
                echo "$warn agent running but no keys loaded: start_agent"
                set warnings (math $warnings + 1)
            case '*'
                echo "$bad no SSH agent reachable (SSH_AUTH_SOCK=$SSH_AUTH_SOCK): start_agent"
                set problems (math $problems + 1)
        end
    end

    # --- Git ------------------------------------------------------------------
    if command -v git >/dev/null 2>&1
        echo
        set_color --bold; echo Git; set_color normal
        set -l pager (command git config --global core.pager)
        if string match -q '*delta*' -- "$pager"
            echo "$good pager: delta"
        else
            echo "$warn pager is '$pager', expected delta: git config --global core.pager delta"
            set warnings (math $warnings + 1)
        end
    end

    echo
    if test $problems -gt 0
        echo (set_color red)"$problems problem(s), $warnings warning(s)"(set_color normal)
        return 1
    else if test $warnings -gt 0
        echo (set_color yellow)"No problems, $warnings warning(s)"(set_color normal)
    else
        echo (set_color green)"All good"(set_color normal)
    end
end
