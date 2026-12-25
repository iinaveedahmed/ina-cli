# Tests for the git workflow functions. git is mocked so nothing touches a repo.
register_coverage gacp gcom gcnb gdiff glo gdrop gbr

function test_gacp_adds_commits_pushes
    source configs/functions/gacp.fish
    mock git
    gacp "my message" >/dev/null 2>&1
    assert_mock_called git "add ."
    assert_mock_called git "commit -m my message"
    assert_mock_called git push
end

function test_gacp_requires_a_message
    source configs/functions/gacp.fish
    mock git
    set -l out (gacp 2>&1)
    assert_status 1 $status
    assert_contains "$out" "Usage: gacp"
    assert_mock_not_called git
end

function test_gacp_stops_when_commit_fails
    source configs/functions/gacp.fish
    function git
        printf '%s\n' "git $argv" >>$_MOCK_LOG
        test "$argv[1]" != commit
    end
    gacp "msg" >/dev/null 2>&1
    assert_status 1 $status
    test -z "$(mock_calls git | string match '*push*')"; or fail "gacp pushed after a failed commit"
end

function test_gcnb_requires_one_branch_name
    source configs/functions/gcnb.fish
    mock git
    gcnb >/dev/null 2>&1
    assert_status 1 $status
    gcnb a b >/dev/null 2>&1
    assert_status 1 $status
    assert_mock_not_called git
end

function test_gcnb_skips_push_when_checkout_fails
    source configs/functions/gcnb.fish
    mock_fail git 128
    gcnb taken >/dev/null 2>&1
    assert_status 128 $status
    assert_eq 1 (count (mock_calls git)) "only the checkout should run"
end

function test_gcom_requires_type_and_message
    source configs/functions/gcom.fish
    mock git
    set -l out (gcom feat 2>&1)
    assert_status 1 $status
    assert_contains "$out" "Usage: gcom"
    assert_mock_not_called git
end

function test_gcom_builds_conventional_message
    source configs/functions/gcom.fish
    mock git
    gcom feat add new feature >/dev/null 2>&1
    assert_mock_called git "commit -m feat: add new feature"
end

function test_gcnb_creates_and_pushes_branch
    source configs/functions/gcnb.fish
    mock git
    gcnb my-branch >/dev/null 2>&1
    assert_mock_called git "checkout -b my-branch"
    assert_mock_called git "push -u origin my-branch"
end

# gdiff uses real git in a throwaway repo; fzf and the editor are mocked.
function __gdiff_repo
    command git init -q .
    printf 'a\n' >a.txt
    printf 'b\n' >b.txt
    command git add .
    # Repo-local identity: CI machines and fresh containers have no global one,
    # and later commits in these tests (gcom) need it too.
    command git config user.email t@t
    command git config user.name t
    command git commit -qm init
end

function test_gdiff_help_lists_all_shortcuts
    source configs/functions/gdiff.fish
    set -l out (gdiff --help)
    assert_status 0 $status
    for key in Enter Ctrl-S Alt-S Alt-D Ctrl-/ Ctrl-A Tab Ctrl-F Ctrl-R Esc
        assert_contains "$out" $key
    end
    assert_eq "$out" (gdiff -h | string join ' ')
end

# glo/gdiff check `command -v fzf` (real executables only) before anything
# else. A stub on PATH lets the "outside a repo" checks run where fzf is missing.
function _with_fzf_stub
    set -l d (command mktemp -d)
    printf '#!/bin/sh\nexit 0\n' >$d/fzf
    chmod +x $d/fzf
    set -gx PATH $d $PATH
end

function test_gdiff_outside_repo_errors
    source configs/functions/gdiff.fish
    _with_fzf_stub
    with_tmpdir >/dev/null
    set -l err (gdiff 2>&1)
    assert_status 1 $status
    assert_contains "$err" "not inside a git repository"
end

function test_gdiff_no_changes
    source configs/functions/gdiff.fish
    with_tmpdir >/dev/null
    __gdiff_repo
    mock fzf
    assert_contains (gdiff) "no changes"
    assert_mock_not_called fzf
end

function test_gdiff_opens_selection_in_editor
    command -v fzf >/dev/null 2>&1; or return 0   # guard needs the real binary
    source configs/functions/gdiff.fish
    with_tmpdir >/dev/null
    __gdiff_repo
    printf 'b2\n' >>b.txt
    set -l root (pwd -P)
    mock fzf b.txt
    mock myeditor
    set -lx VISUAL myeditor
    gdiff HEAD -- b.txt >/dev/null 2>&1
    assert_mock_called fzf "--preview"
    assert_mock_called fzf "diff --color=always 'HEAD' '--' 'b.txt' -- {}"
    assert_mock_called fzf "ctrl-s:execute-silent("
    assert_mock_called myeditor "$root/b.txt"
end

function test_glo_help_lists_all_shortcuts
    source configs/functions/glo.fish
    set -l out (glo --help)
    assert_status 0 $status
    for key in Enter Ctrl-O Ctrl-Y Alt-S Alt-P Ctrl-/ Tab Ctrl-F Esc
        assert_contains "$out" $key
    end
end

function test_glo_outside_repo_errors
    source configs/functions/glo.fish
    _with_fzf_stub
    with_tmpdir >/dev/null
    set -l err (glo 2>&1)
    assert_status 1 $status
    assert_contains "$err" "not inside a git repository"
end

function test_glo_prints_selected_hash_and_limits_preview_to_paths
    command -v fzf >/dev/null 2>&1; or return 0   # guard needs the real binary
    source configs/functions/glo.fish
    with_tmpdir >/dev/null
    __gdiff_repo
    set -l hash (command git log -1 --format=%h)
    mock fzf "$hash 2026-01-01 init <t>"
    assert_eq (glo -- a.txt) $hash
    assert_mock_called fzf "show --color=always {1} -- 'a.txt'"
    assert_mock_called fzf "alt-s:change-preview("
end

# gdrop runs against a real throwaway repo with a mix of change types.
function __gdrop_repo
    command git init -q .
    mkdir -p src docs
    for f in a.txt src/x.ts src/y.ts docs/r.md top.md
        echo 1 >$f
    end
    echo '*.log' >.gitignore
    command git add .
    command git -c user.email=t@t -c user.name=t commit -qm init
    echo 2 >>a.txt
    echo 2 >>src/x.ts
    echo 2 >>docs/r.md
    echo 2 >>top.md
    echo n >src/new.ts
    command git add src/new.ts
    command git rm -q src/y.ts
    echo u >docs/u.md
    echo keep >debug.log
end

function __gdrop_status
    command git status --short --untracked-files=all | string trim
end

function test_gdrop_help_lists_usage_and_options
    source configs/functions/gdrop.fish
    set -l out (gdrop --help)
    assert_status 0 $status
    for s in 'Usage: gdrop' --dry-run wildcard 'cannot be undone' 'git stash pop --index'
        assert_contains "$out" $s
    end
end

function test_gdrop_outside_repo_errors
    source configs/functions/gdrop.fish
    with_tmpdir >/dev/null
    set -l err (gdrop 2>&1)
    assert_status 1 $status
    assert_contains "$err" "not inside a git repository"
end

function test_gdrop_nothing_to_drop
    source configs/functions/gdrop.fish
    with_tmpdir >/dev/null
    __gdrop_repo
    command git reset -q --hard
    command git clean -fdq
    assert_contains (gdrop </dev/null) "nothing to drop"
end

function test_gdrop_dry_run_and_decline_keep_changes
    source configs/functions/gdrop.fish
    with_tmpdir >/dev/null
    __gdrop_repo
    set -l before (__gdrop_status)
    set -l out (gdrop -n </dev/null)
    assert_contains "$out" "dry run"
    assert_contains "$out" WARNING
    assert_eq "$before" "$(__gdrop_status | string join " ")"
    echo n | gdrop >/dev/null
    assert_status 1 $status
    assert_eq "$before" "$(__gdrop_status | string join " ")"
end

function test_gdrop_path_and_wildcard_drop_only_matches
    source configs/functions/gdrop.fish
    with_tmpdir >/dev/null
    __gdrop_repo
    echo y | gdrop src/ '*.md' >/dev/null
    assert_eq (__gdrop_status) "M a.txt"
    assert_eq (cat src/y.ts) 1              # staged delete restored
    test -e src/new.ts; and fail "staged new file should be removed"
    test -e docs/u.md; and fail "untracked match should be deleted"
    test -e debug.log; or fail "ignored file must be kept"
end

function test_gdrop_no_args_drops_whole_repo_from_subfolder
    source configs/functions/gdrop.fish
    with_tmpdir >/dev/null
    __gdrop_repo
    cd src
    echo y | gdrop >/dev/null
    assert_eq "$(__gdrop_status)" ""
    test -e ../debug.log; or fail "ignored file must be kept"
end

function test_gdrop_stash_option_is_recoverable
    source configs/functions/gdrop.fish
    with_tmpdir >/dev/null
    __gdrop_repo
    set -l before (__gdrop_status | string join ' ')
    set -l out (echo s | gdrop src/ '*.md')
    assert_status 0 $status
    assert_contains "$out" "git stash pop --index"
    assert_eq (__gdrop_status) "M a.txt"
    assert_match 'gdrop: src/ \*\.md' (command git stash list)
    command git stash pop -q --index
    assert_eq "$before" "$(__gdrop_status | string join ' ')"
end

# gcom --ai: __ai_dispatch is stubbed; it records the prompt and returns a
# fenced draft (models sometimes add fences) that gcom must clean up.
function __gcom_ai_repo
    __gdiff_repo
    printf 'b2\n' >>b.txt
    command git add b.txt
    function __ai_dispatch
        printf '%s' $argv[1] >prompt.txt
        printf '```\nfix(core): handle empty input\n\nAvoids a crash on blank files.\n```\n'
    end
end

function test_gcom_ai_commits_cleaned_message_on_yes
    source configs/functions/gcom.fish
    with_tmpdir >/dev/null
    __gcom_ai_repo
    echo y | gcom --ai >/dev/null 2>&1
    assert_status 0 $status
    assert_eq (command git log -1 --format=%s) "fix(core): handle empty input"
    assert_eq "$(command git log -1 --format=%b | string collect | string trim)" "Avoids a crash on blank files."
    assert_contains (cat prompt.txt | string collect) "+b2"
end

function test_gcom_ai_type_hint_reaches_prompt
    source configs/functions/gcom.fish
    with_tmpdir >/dev/null
    __gcom_ai_repo
    echo n | gcom --ai docs >/dev/null 2>&1
    assert_contains (cat prompt.txt | string collect) 'The type MUST be "docs"'
end

function test_gcom_ai_cancel_and_nothing_staged
    source configs/functions/gcom.fish
    with_tmpdir >/dev/null
    __gcom_ai_repo
    set -l head (command git rev-parse HEAD)
    echo n | gcom --ai >/dev/null 2>&1
    assert_status 1 $status
    assert_eq (command git rev-parse HEAD) $head
    command git reset -q
    set -l err (gcom --ai 2>&1 </dev/null)
    assert_status 1 $status
    assert_contains "$err" "nothing staged"
end

function test_gcom_help
    source configs/functions/gcom.fish
    set -l out (gcom --help)
    assert_contains "$out" "gcom --ai [type]"
    assert_contains "$out" "e edit"
end

# gbr: a real clone with a remote-only branch; fzf is mocked to return
# --print-query / --expect output (query, key, selected line).
function __gbr_repo
    mkdir up
    command git -C up init -q -b main
    echo 1 >up/f
    command git -C up add f
    command git -C up -c user.email=t@t -c user.name=t commit -qm init
    command git -C up branch feature/remote-only
    command git -C up branch shared
    command git clone -q up br
    cd br
    command git branch -q shared origin/shared
end

function test_gbr_list_hides_remotes_with_local_copies
    source configs/functions/gbr.fish
    with_tmpdir >/dev/null
    __gbr_repo
    set -l names (__gbr_list | string replace -ra '\e\[[0-9;]*m' '' | string split -f2 \t)
    assert_eq "$names" "main shared origin/feature/remote-only"
    assert_match '^\*' (__gbr_list)[1]
end

function test_gbr_enter_switches_and_tracks_remote
    command -v fzf >/dev/null 2>&1; or return 0   # guard needs the real binary
    source configs/functions/gbr.fish
    with_tmpdir >/dev/null
    __gbr_repo
    mock fzf "" "" " "\t"origin/feature/remote-only"\t"remote"\t"now"\t"init"
    gbr >/dev/null 2>&1
    assert_eq (command git branch --show-current) feature/remote-only
    assert_eq (command git rev-parse --abbrev-ref '@{u}') origin/feature/remote-only
    mock fzf "" "" " "\t"shared"\t"local"\t"now"\t"init"
    gbr >/dev/null 2>&1
    assert_eq (command git branch --show-current) shared
end

function test_gbr_ctrl_n_creates_branch_from_query
    command -v fzf >/dev/null 2>&1; or return 0
    source configs/functions/gbr.fish
    with_tmpdir >/dev/null
    __gbr_repo
    mock fzf new-thing ctrl-n
    gbr >/dev/null 2>&1
    assert_eq (command git branch --show-current) new-thing
    mock fzf "" ctrl-n
    set -l err (gbr 2>&1)
    assert_status 1 $status
    assert_contains "$err" "type the new branch name first"
end

function test_gbr_help_lists_shortcuts
    source configs/functions/gbr.fish
    set -l out (gbr --help)
    for key in Enter Ctrl-N Alt-D Ctrl-/ Ctrl-F Esc
        assert_contains "$out" $key
    end
end
