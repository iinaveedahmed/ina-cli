# Tests for ina-doctor. HOME and INA_CLI_DIR point at throwaway directories so
# the real setup is never read.
register_coverage ina-doctor

# A fake repo at $d/repo plus a matching ~/.config under $d.
function __doctor_env
    set -l d (with_tmpdir)
    mkdir -p $d/repo/configs/functions $d/repo/configs/conf.d $d/repo/man \
        $d/.config/fish/functions $d/.config/fish/conf.d $d/.local/share/man/man1
    echo 'function a; end' >$d/repo/configs/functions/a.fish
    echo 'set -g b 1' >$d/repo/configs/conf.d/b.fish
    echo '.TH INA-CLI 1' >$d/repo/man/ina-cli.1
    cp $d/repo/configs/functions/a.fish $d/.config/fish/functions/
    cp $d/repo/configs/conf.d/b.fish $d/.config/fish/conf.d/
    cp $d/repo/man/ina-cli.1 $d/.local/share/man/man1/
    set -gx HOME $d
    set -gx INA_CLI_DIR $d/repo
    set -eg __ai_cache
    for k in ANTHROPIC_API_KEY GEMINI_API_KEY OPENAI_API_KEY
        set -eg $k
    end
    echo $d
end

function test_ina_doctor_help
    source configs/functions/ina-doctor.fish
    set -l out (ina-doctor --help)
    assert_status 0 $status
    assert_contains "$out" "Usage: ina-doctor"
end

function test_ina_doctor_fails_without_repo
    source configs/functions/ina-doctor.fish
    set -l d (with_tmpdir)
    set -lx INA_CLI_DIR $d/nope
    set -l out (ina-doctor 2>&1)
    assert_status 1 $status
    assert_contains "$out" "repository not found"
end

function test_ina_doctor_clean_setup_and_stale_ai_cache
    source configs/functions/ina-doctor.fish
    set -l d (__doctor_env)
    set -gx ANTHROPIC_API_KEY k
    mkdir -p $d/.cache/ina-cli
    printf 'anthropic-api\tclaude-haiku-5-5\t900\t%s\n' (math (date +%s) - 40 \* 86400) >$d/.cache/ina-cli/ai-backend
    set -l out (ina-doctor 2>&1 | string collect)
    assert_contains "$out" "~/.config matches the repository"
    assert_contains "$out" "man page installed and current"
    assert_contains "$out" "API keys: ANTHROPIC_API_KEY"
    assert_contains "$out" "benchmarked 40 day(s) ago"
    assert_contains "$out" "over 30 days old"
end

function test_ina_doctor_reports_drift_missing_files_man_and_keys
    source configs/functions/ina-doctor.fish
    set -l d (__doctor_env)
    echo changed >>$d/.config/fish/functions/a.fish
    rm $d/.config/fish/conf.d/b.fish $d/.local/share/man/man1/ina-cli.1
    set -l out (ina-doctor 2>&1 | string collect)
    assert_eq 1 $pipestatus[1] "problems must exit 1"
    assert_contains "$out" "1 file(s) differ from ~/.config: functions/a.fish"
    assert_contains "$out" "1 file(s) not deployed: conf.d/b.fish"
    assert_contains "$out" "man page not installed"
    assert_contains "$out" "no API key set"
    assert_contains "$out" "no benchmark cached yet"
end

function test_ina_doctor_flags_outdated_man_page
    source configs/functions/ina-doctor.fish
    set -l d (__doctor_env)
    echo '.SH NEW' >>$d/repo/man/ina-cli.1
    set -l out (ina-doctor 2>&1 | string collect)
    assert_contains "$out" "man page is out of date"
end
