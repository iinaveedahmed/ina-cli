# Tests for file/directory functions.
register_coverage mkcd extract fdir ff dotenv

function test_mkcd_requires_one_directory
    source configs/functions/mkcd.fish
    set -l before (pwd)
    mkcd >/dev/null 2>&1
    assert_status 1 $status
    assert_eq "$before" (pwd) "mkcd without args must not change directory"
end

function test_mkcd_creates_and_enters
    source configs/functions/mkcd.fish
    with_tmpdir >/dev/null
    mkcd a/b/c >/dev/null
    assert_match 'a/b/c$' (pwd) "mkcd should cd into the new directory"
    test -d (pwd); and return 0
    fail "mkcd directory does not exist"
end

function test_extract_rejects_missing_file
    source configs/functions/extract.fish
    with_tmpdir >/dev/null
    set -l out (extract nope.zip 2>&1)
    assert_contains "$out" "is not a valid file"
end

function test_extract_dispatches_by_extension
    source configs/functions/extract.fish
    with_tmpdir >/dev/null
    command touch archive.tar
    mock tar
    extract archive.tar >/dev/null 2>&1
    assert_mock_called tar "archive.tar"
end

function test_extract_unknown_extension
    source configs/functions/extract.fish
    with_tmpdir >/dev/null
    command touch mystery.xyz
    set -l out (extract mystery.xyz 2>&1)
    assert_contains "$out" "cannot be extracted"
end

function test_fdir_finds_directory
    source configs/functions/fdir.fish
    with_tmpdir >/dev/null
    command mkdir -p findme-dir/nested
    set -l out (fdir findme 2>&1)
    assert_contains "$out" "findme-dir"
end

function test_ff_finds_file
    source configs/functions/ff.fish
    with_tmpdir >/dev/null
    command touch target-file.txt
    set -l out (ff target-file 2>&1)
    assert_contains "$out" "target-file.txt"
end

function test_dotenv_loads_vars
    source configs/functions/dotenv.fish
    with_tmpdir >/dev/null
    printf '%s\n' '# a comment' 'FOO=bar' 'export BAZ="qux"' >.env
    set -e FOO; set -e BAZ
    set -l out (dotenv 2>&1)
    assert_eq bar "$FOO" "FOO should be loaded"
    assert_eq qux "$BAZ" "BAZ should be unquoted and loaded"
    assert_contains "$out" "Loaded 2 vars"
end

function test_dotenv_missing_file_fails
    source configs/functions/dotenv.fish
    with_tmpdir >/dev/null
    dotenv .does-not-exist >/dev/null 2>&1
    assert_status 1 $status "missing env file should return 1"
end

function test_dotenv_skips_invalid_names
    source configs/functions/dotenv.fish
    with_tmpdir >/dev/null
    printf '%s\n' '1BAD=x' 'GOOD=y' >.env
    set -e GOOD
    set -l out (dotenv 2>&1)
    assert_contains "$out" "skipping invalid name"
    assert_eq y "$GOOD" "valid name still loaded"
end
