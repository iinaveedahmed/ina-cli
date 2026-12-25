#!/usr/bin/env fish
# ==============================================================================
# Coverage gate.
#
# Enforces two invariants so a new function/alias can never ship untested or
# undocumented:
#
#   1. TEST coverage   — every public function (configs/functions/*.fish) and
#      every alias (configs/conf.d/aliases-*.fish + functions defined there) is
#      named in a `register_coverage` declaration somewhere under tests/.
#   2. DOC coverage    — every one of those names appears in man/ina-cli.1.
#
# Both are FATAL: exit 1 lists exactly what is missing and where to fix it.
#
# Private helpers (names starting with "_") and Fish event/title hooks are
# excluded via IGNORE below — they are implementation details, not user-facing
# commands. Add genuinely-internal names there with a justifying comment.
# ==============================================================================

set -l here (status dirname)
set -l project (path dirname $here)

set -l fn_dir   $project/configs/functions
set -l confd    $project/configs/conf.d
set -l manpage  $project/man/ina-cli.1

# Names intentionally exempt from test+doc coverage (internal / non-user-facing).
set -l IGNORE \
    __fish_command_not_found_handler fish_title fish_user_key_bindings \
    start_agent __ina_ssh_keys __ina_ssh_add_keys __ina_ssh_agent_init \
    __loadtest_parse_curl \
    __loadtest_seconds \
    __gcom_ai __gbr_list \
    __loadtest_cmp_run __loadtest_cmp_seconds __loadtest_cmp_table \
    _bwu_store \
    _podmon_hum _podmon_field _podmon_sum _podmon_max \
    _podmon_spark _podmon_rspark _podmon_level _podmon_logs \
    _podmon_label _podmon_logcolor _podmon_clogs \
    _podmon_fmtlogs _podmon_bg _podmon_api \
    _podmon_usage _podmon_users _podmon_can_remove _podmon_res_rows \
    _podmon_confirm _podmon_resources    # podmon's private stat/format/graph helpers

# ------------------------------------------------------------------------------
# 1. Discover the user-facing surface.
# ------------------------------------------------------------------------------
set -l surface

# Functions: one `function NAME` per file in configs/functions/.
for f in $fn_dir/*.fish
    for name in (string match -rg '^function +([A-Za-z0-9_-]+)' < $f)
        set -a surface $name
    end
end

# Aliases + inline functions declared in conf.d/aliases-*.fish
for f in $confd/aliases-*.fish
    for name in (string match -rg '^ *alias +([A-Za-z0-9_-]+)=' < $f)
        set -a surface $name
    end
    for name in (string match -rg '^function +([A-Za-z0-9_-]+)' < $f)
        set -a surface $name
    end
end

# AI subsystem public commands declared in conf.d/ai.fish
for f in $confd/ai.fish
    for name in (string match -rg '^function +([A-Za-z0-9_-]+)' < $f)
        string match -q '_*' -- $name; and continue
        set -a surface $name
    end
end

# De-dupe and drop ignored names.
set -l public
for name in $surface
    contains -- $name $IGNORE; and continue
    contains -- $name $public; and continue
    set -a public $name
end

# ------------------------------------------------------------------------------
# 2. Collect every register_coverage token across the test files.
# ------------------------------------------------------------------------------
set -l registered
for tf in (command find $here -name '*.test.fish')
    # Source the file in a clean subshell with a register_coverage stub that just
    # echoes its args. This parses multi-line (`\`-continued) declarations
    # natively; test_* bodies are defined but never executed.
    for t in (fish --no-config -c "function register_coverage; printf '%s\n' \$argv; end; source $tf 2>/dev/null")
        test -n "$t"; and set -a registered $t
    end
end

# ------------------------------------------------------------------------------
# 3. Report.
# ------------------------------------------------------------------------------
set -l untested
set -l undocumented
set -l mantext (cat $manpage)

for name in $public
    contains -- $name $registered; or set -a untested $name
    if not string match -q "*$name*" -- "$mantext"
        set -a undocumented $name
    end
end

set -l fail 0

echo "Coverage: "(count $public)" public functions/aliases"

if test (count $untested) -gt 0
    set fail 1
    set_color red; echo "✗ Untested (no register_coverage in tests/):"; set_color normal
    for n in $untested
        echo "    $n"
    end
    set_color yellow
    echo "  → add a test in tests/functions/ or tests/aliases/ and call: register_coverage $untested"
    set_color normal
else
    set_color green; echo "✓ every public function/alias is registered in a test"; set_color normal
end

if test (count $undocumented) -gt 0
    set fail 1
    set_color red; echo "✗ Undocumented (not found in man/ina-cli.1):"; set_color normal
    for n in $undocumented
        echo "    $n"
    end
    set_color yellow; echo "  → document these in man/ina-cli.1, then: ./scripts/install.sh --man-only"; set_color normal
else
    set_color green; echo "✓ every public function/alias is documented in the man page"; set_color normal
end

# docs/FUNCTIONS.md / docs/ALIAS.md are generated from configs/ + the man page.
if command -q python3
    if python3 -I $project/scripts/gen-docs.py --check
        set_color green; echo "✓ docs/FUNCTIONS.md and docs/ALIAS.md are up to date"; set_color normal
    else
        set fail 1
        set_color yellow; echo "  → run: scripts/gen-docs.py"; set_color normal
    end
else
    echo "· python3 not found: skipped the docs/FUNCTIONS.md / docs/ALIAS.md check"
end

exit $fail
