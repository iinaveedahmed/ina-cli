# Tests for the ina-cli management command and the installer it drives.
register_coverage ina-cli

# with_tmpdir cd's away and that sticks between tests: pin the repo root now.
set -g __repo_root (pwd)

function test_ina_cli_help
    source $__repo_root/configs/functions/ina-cli.fish
    set -l out (ina-cli help)
    assert_status 0 $status
    assert_contains "$out" "update"
    assert_contains "$out" "uninstall"
    assert_contains "$out" "local.fish"
end

function test_ina_cli_dir_and_version_use_ina_cli_dir
    source $__repo_root/configs/functions/ina-cli.fish
    set -l d (with_tmpdir)
    echo 9.9.9 >$d/VERSION
    set -gx INA_CLI_DIR $d
    assert_eq $d (ina-cli dir)
    assert_contains (ina-cli version) "ina-cli 9.9.9"
end

# ina-cli prompt prints only the snippet between the markers of the real file.
function test_ina_cli_prompt_prints_only_the_snippet
    source $__repo_root/configs/functions/ina-cli.fish
    set -gx INA_CLI_DIR $__repo_root
    set -l out (ina-cli prompt | string collect)
    assert_status 0 $status
    assert_contains "$out" "## Shell tools: use the modern ones"
    assert_contains "$out" "| `grep` | `rg` |"
    assert_not_contains "$out" "prompt:start" "markers must be stripped"
    assert_not_contains "$out" "Where to put it" "the page around the snippet must be left out"
end

function test_ina_cli_maps_commands_to_installer_flags
    source $__repo_root/configs/functions/ina-cli.fish
    set -l d (with_tmpdir)
    mkdir -p $d/scripts
    touch $d/scripts/install.sh
    set -gx INA_CLI_DIR $d
    mock bash
    ina-cli update
    ina-cli uninstall
    ina-cli check
    ina-cli tools
    ina-cli install --all
    assert_mock_called bash "$d/scripts/install.sh --update"
    assert_mock_called bash "$d/scripts/install.sh --uninstall"
    assert_mock_called bash "$d/scripts/install.sh --check"
    assert_mock_called bash "$d/scripts/install.sh --check-tools"
    assert_mock_called bash "$d/scripts/install.sh --all"
    functions -e bash   # the mock would leak into later tests
end

function test_ina_cli_errors_without_installer_or_unknown_command
    source $__repo_root/configs/functions/ina-cli.fish
    set -gx INA_CLI_DIR (with_tmpdir)/nowhere
    set -l err (ina-cli update 2>&1)
    assert_status 1 $status
    assert_contains "$err" "installer not found"
    set -l err (ina-cli bogus 2>&1)
    assert_status 1 $status
end

function test_ina_cli_doctor_delegates
    source $__repo_root/configs/functions/ina-cli.fish
    mock ina-doctor
    ina-cli doctor
    assert_mock_called ina-doctor
end

# --- start_agent: key selection --------------------------------------------------

function __agent_home
    set -l d (with_tmpdir)
    set -gx HOME $d
    mkdir -p $d/.ssh
    touch $d/.ssh/id_ed25519 $d/.ssh/id_ed25519.pub $d/.ssh/work $d/.ssh/work.pub $d/.ssh/known_hosts
    set -gx SSH_ENV $d/.ssh/agent.env
    function ssh-agent; echo "set -gx SSH_AUTH_SOCK /tmp/x;"; end
    echo $d
end

function test_start_agent_loads_every_key_with_a_pub
    source $__repo_root/configs/functions/start_agent.fish
    source $__repo_root/configs/functions/__ina_ssh_add_keys.fish
    source $__repo_root/configs/functions/__ina_ssh_keys.fish
    set -l d (__agent_home)
    set -e INA_SSH_KEYS
    mock ssh-add
    start_agent
    assert_mock_called ssh-add "$d/.ssh/id_ed25519"
    assert_mock_called ssh-add "$d/.ssh/work"
    assert_not_contains (mock_calls ssh-add | string collect) known_hosts
end

function test_start_agent_honours_ina_ssh_keys
    source $__repo_root/configs/functions/start_agent.fish
    source $__repo_root/configs/functions/__ina_ssh_add_keys.fish
    source $__repo_root/configs/functions/__ina_ssh_keys.fish
    set -l d (__agent_home)
    set -gx INA_SSH_KEYS work
    mock ssh-add
    start_agent
    assert_mock_called ssh-add "$d/.ssh/work"
    assert_not_contains (mock_calls ssh-add | string collect) id_ed25519 "INA_SSH_KEYS limits the keys"
end

# --- installer: real run against a throwaway HOME ---------------------------------

function __installer_run --argument-names home
    set -l root $__repo_root
    env HOME=$home NO_COLOR=1 bash $root/scripts/install.sh $argv[2..-1] </dev/null 2>&1
end

function test_installer_deploys_selected_components_and_records_manifest
    set -l home (with_tmpdir)
    set -l out (__installer_run $home --yes --no-tools --no-fonts --components ai,starship | string collect)
    assert_status 0 $status
    assert_contains "$out" "ina-cli is ready"
    test -f $home/.config/fish/conf.d/ai.fish; or fail "ai.fish deployed"
    test -f $home/.config/fish/functions/ina-cli.fish; or fail "functions deployed"
    test -f $home/.config/starship.toml; or fail "starship deployed"
    test -f $home/.config/kitty/kitty.conf; and fail "kitty not selected"
    test -f $home/.local/share/man/man1/ina-cli.1; or fail "man page deployed"
    assert_contains (cat $home/.config/ina-cli/env.fish | string collect) "set -gx INA_CLI_DIR '$__repo_root'"
    assert_contains (cat $home/.config/INA.CLI.md | string collect) $__repo_root "INA.CLI.md is rendered"
    test -f $home/.config/ina-cli/local.fish; or fail "local.fish created"
    assert_contains (cat $home/.config/ina-cli/install.state | string collect) "components=fish,ai,starship"
    rg -qxF $home/.config/fish/conf.d/ai.fish $home/.config/ina-cli/manifest; or fail "manifest lists ai.fish"
    return 0
end

function test_installer_uninstall_restores_backup_and_keeps_local_fish
    set -l home (with_tmpdir)
    mkdir -p $home/.config
    echo "my own prompt" >$home/.config/starship.toml
    __installer_run $home --yes --no-tools --no-fonts --components starship >/dev/null
    assert_neq "my own prompt" (cat $home/.config/starship.toml) "starship.toml replaced"
    echo "alias mine=true" >>$home/.config/ina-cli/local.fish

    set -l out (__installer_run $home --uninstall --yes | string collect)
    assert_status 0 $status
    assert_contains "$out" "restored 1 from backup"
    assert_eq "my own prompt" (cat $home/.config/starship.toml) "user's file is back"
    test -f $home/.config/fish/functions/ina-cli.fish; and fail "ina-cli files removed"
    test -f $home/.config/ina-cli/manifest; and fail "manifest removed"
    assert_contains (cat $home/.config/ina-cli/local.fish | string collect) "alias mine=true" "local.fish kept"
    return 0
end

function test_installer_reinstall_is_idempotent_and_check_passes
    set -l home (with_tmpdir)
    __installer_run $home --yes --no-tools --no-fonts >/dev/null
    set -l n1 (count (cat $home/.config/ina-cli/manifest))
    __installer_run $home --yes --no-tools --no-fonts >/dev/null
    assert_eq $n1 (count (cat $home/.config/ina-cli/manifest)) "manifest has no duplicates"
    test -d $home/.config/ina-cli/backups; and fail "nothing pre-existing, so no backup"
    __installer_run $home --check >/dev/null
    assert_status 0 $status "fresh install has no drift"
    echo "# edited" >>$home/.config/fish/functions/mkcd.fish
    set -l out (__installer_run $home --check)
    assert_status 1 $status
    assert_contains "$out" "differs: ~/.config/fish/functions/mkcd.fish"
    return 0
end

function test_installer_podman_limits_are_rendered
    set -l home (with_tmpdir)
    # podman needs systemctl; fake one so the component is offered.
    mkdir -p $home/bin
    printf '#!/bin/sh\nexit 0\n' >$home/bin/systemctl
    chmod +x $home/bin/systemctl
    env PATH=(string join : $home/bin $PATH) INA_PODMAN_MEMORY=4G INA_PODMAN_CPUS=12-19 \
        HOME=$home NO_COLOR=1 bash $__repo_root/scripts/install.sh --yes --no-tools --no-fonts --components podman </dev/null >/dev/null 2>&1
    set -l f $home/.config/systemd/user/user.slice.d/50-podman-limits.conf
    test -f $f; or begin; fail "drop-in deployed"; return; end
    assert_contains (cat $f | string collect) "MemoryHigh=4G"
    assert_contains (cat $f | string collect) "AllowedCPUs=12-19"
    assert_not_contains (cat $f | string collect) "@"
end

function test_installer_help_lists_options
    set -l out (bash $__repo_root/scripts/install.sh --help | string collect)
    assert_contains "$out" "--uninstall"
    assert_contains "$out" "--components"
end
