# Tests for system functions. sysupdate/ssh run real, irreversible commands, so
# they are checked structurally (defined, described, expected logic present)
# rather than executed.
register_coverage which ssh sysupdate

function test_which_usage_without_arg
    source configs/functions/which.fish
    which >/dev/null 2>&1
    assert_status 1 $status "which with no args should return 1"
end

function test_which_reports_not_found
    source configs/functions/which.fish
    set -l out (which __definitely_not_a_real_command__ 2>&1)
    assert_contains "$out" "not found"
end

function test_which_describes_a_function
    source configs/functions/which.fish
    function _wt_sample; echo hi; end
    set -l out (which _wt_sample 2>&1)
    assert_contains "$out" _wt_sample
end

function test_ssh_forces_term
    source configs/functions/ssh.fish
    assert_defined ssh
    assert_has_description ssh
    assert_contains (functions ssh | string collect) "xterm-256color" "ssh wrapper should force TERM"
end

function test_sysupdate_defined_and_covers_package_managers
    source configs/functions/sysupdate.fish
    assert_defined sysupdate
    assert_has_description sysupdate
    set -l body (functions sysupdate)
    assert_contains "$body" pacman "sysupdate should handle pacman"
    assert_contains "$body" flatpak "sysupdate should handle flatpak"
    assert_contains "$body" brew "sysupdate should handle homebrew"
end

function test_sysupdate_covers_cleanup_targets
    source configs/functions/sysupdate.fish
    set -l body (functions sysupdate | string collect)
    assert_contains "$body" "--nc" "sysupdate should support --nc (no cleanup)"
    assert_contains "$body" "--f" "sysupdate should support --f (force cleanup)"
    assert_contains "$body" "pacman -Qtdq" "cleanup should remove orphaned packages"
    assert_contains "$body" "docker system prune" "cleanup should prune docker"
    assert_contains "$body" "npm cache clean" "cleanup should clean node caches"
    assert_contains "$body" "systemd-tmpfiles" "cleanup should clean temp files"
end

function test_sysupdate_power_actions_avoid_sudo
    source configs/functions/sysupdate.fish
    set -l body (functions sysupdate | string collect)
    assert_contains "$body" "sudo -v" "sysupdate should prime sudo up front"
    assert_contains "$body" "systemctl reboot" "reboot should use systemctl (no password via logind)"
    assert_contains "$body" "systemctl poweroff" "shutdown should use systemctl (no password via logind)"
    assert_not_contains "$body" "sudo reboot" "reboot must not require sudo at the end"
    assert_not_contains "$body" "sudo shutdown" "shutdown must not require sudo at the end"
end

function test_sysupdate_rejects_unknown_option
    source configs/functions/sysupdate.fish
    set -l out (sysupdate --bogus 2>&1)
    assert_status 1 $status "sysupdate should reject unknown options"
    assert_contains "$out" "Usage" "sysupdate should print usage on bad option"
end

# conf.d/01-ssh-agent.fish. Sourcing it in a (non-interactive) test does
# nothing; the tests call __ina_ssh_agent_init directly.
function test_ssh_agent_does_nothing_when_not_interactive
    set -l conf (pwd)/configs/conf.d/01-ssh-agent.fish
    set -l d (with_tmpdir)
    mkdir $d/.ssh
    set -lx HOME $d
    set -e SSH_AUTH_SOCK
    mock start_agent
    source $conf
    assert_mock_not_called start_agent
end

# A corrupt agent.env must restart the agent, not hand garbage to `ps -p`.
function test_ssh_agent_restarts_on_non_numeric_pid
    set -l conf (pwd)/configs/conf.d/01-ssh-agent.fish
    set -l d (with_tmpdir)
    mkdir $d/.ssh
    set -lx HOME $d
    set -e SSH_AUTH_SOCK
    source $conf
    echo "setenv SSH_AGENT_PID $fish_pid,1;" >$d/.ssh/agent.env
    mock start_agent
    __ina_ssh_agent_init
    assert_mock_called start_agent
end

function test_ssh_agent_keeps_its_running_agent
    set -l conf (pwd)/configs/conf.d/01-ssh-agent.fish
    set -l d (with_tmpdir)
    mkdir $d/.ssh
    set -lx HOME $d
    set -e SSH_AUTH_SOCK
    source $conf
    echo "setenv SSH_AGENT_PID $fish_pid;" >$d/.ssh/agent.env
    mock start_agent
    __ina_ssh_agent_init
    assert_mock_not_called start_agent
end

# Keychain / gnome-keyring / ssh -A: reuse, never replace.
function test_ssh_agent_reuses_an_agent_that_has_keys
    set -l conf (pwd)/configs/conf.d/01-ssh-agent.fish
    set -l d (with_tmpdir)
    mkdir $d/.ssh
    set -lx HOME $d
    source $conf
    set -lx SSH_AUTH_SOCK /run/user/1/keyring/ssh
    mock ssh-add
    mock start_agent
    mock __ina_ssh_add_keys
    __ina_ssh_agent_init
    assert_mock_not_called start_agent
    assert_mock_not_called __ina_ssh_add_keys
end

function test_ssh_agent_loads_keys_into_an_empty_existing_agent
    set -l conf (pwd)/configs/conf.d/01-ssh-agent.fish
    set -l d (with_tmpdir)
    mkdir $d/.ssh
    set -lx HOME $d
    source $conf
    set -lx SSH_AUTH_SOCK /run/user/1/keyring/ssh
    mock_fail ssh-add 1
    mock start_agent
    mock __ina_ssh_add_keys
    __ina_ssh_agent_init
    assert_mock_not_called start_agent
    assert_mock_called __ina_ssh_add_keys
end

function test_ssh_agent_starts_its_own_when_the_socket_is_dead
    set -l conf (pwd)/configs/conf.d/01-ssh-agent.fish
    set -l d (with_tmpdir)
    mkdir $d/.ssh
    set -lx HOME $d
    source $conf
    set -lx SSH_AUTH_SOCK /nonexistent
    mock_fail ssh-add 2
    mock start_agent
    __ina_ssh_agent_init
    assert_mock_called start_agent
end

# conf.d/deb.fish: only a package written by this debtap run may be installed.
function __deb_setup --argument-names creates
    source configs/conf.d/deb.fish
    with_tmpdir >/dev/null
    touch app.deb
    touch -d '2020-01-01' stale.pkg.tar.zst
    mock paru
    mock sudo
    if test "$creates" = yes
        function debtap
            printf '%s\n' "debtap $argv" >>$_MOCK_LOG
            touch fresh.pkg.tar.zst
        end
    else
        mock debtap
    end
end

function test_install_deb_ignores_stale_package
    __deb_setup no
    set -l out (install-deb app.deb 2>&1)
    assert_status 1 $status
    assert_contains "$out" "No .pkg.tar.zst file found"
    test -z "$(mock_calls sudo | string match '*pacman*')"; or fail "installed a stale package"
    test -f stale.pkg.tar.zst; or fail "stale package should be left alone"
end

function test_install_deb_installs_fresh_package
    __deb_setup yes
    install-deb app.deb >/dev/null 2>&1
    assert_status 0 $status
    assert_mock_called sudo "pacman -U ./fresh.pkg.tar.zst"
    test -f fresh.pkg.tar.zst; and fail "fresh package should be cleaned up"
    test -f stale.pkg.tar.zst; or fail "stale package should be left alone"
end

function test_install_deb_stops_when_debtap_fails
    __deb_setup no
    mock_fail debtap 2
    set -l out (install-deb app.deb 2>&1)
    assert_status 1 $status
    assert_contains "$out" "debtap exited with status 2"
end
