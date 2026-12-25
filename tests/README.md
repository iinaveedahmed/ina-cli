# ina-cli test suite

Tests for every Fish **function** and **alias** documented in `man/ina-cli.1`,
plus a **coverage gate** that makes it impossible to ship a new
function/alias/tool without a test and a man-page entry.

## Running

```bash
./tests/run.sh                 # all tests + coverage gate
./tests/run.sh --no-coverage   # tests only
./tests/run.sh functions/git   # only files matching a substring

./scripts/install.sh --test    # same thing, via the installer
```

Requires `fish`. Everything is pure Fish + Bash — no plugins.

## Layout

```
tests/
├── run.sh                  # Bash orchestrator: runs each *.test.fish, then the gate
├── coverage.fish           # coverage gate (test + man-page coverage)
├── lib/
│   ├── harness.fish        # assertions, command mocks, register_coverage, sandbox
│   └── run_file.fish       # runs ONE test file in an isolated fish process
├── functions/*.test.fish   # tests for configs/functions/*.fish
└── aliases/*.test.fish     # tests for configs/conf.d/aliases-*.fish
```

Each `*.test.fish` file is run in its own `fish` process, so mocks and helper
functions never leak between files.

## Writing a test

A test file declares the names it covers with `register_coverage`, then defines
one or more `test_*` functions. Each `test_*` is run with a fresh mock log and a
zeroed failure counter; it fails if any assertion fails or it returns non-zero.

```fish
# tests/functions/git.test.fish
register_coverage gacp

function test_gacp_adds_commits_pushes
    source configs/functions/gacp.fish   # paths are relative to the repo root
    mock git                             # shadow `git`, record its calls
    gacp "my message" >/dev/null 2>&1
    assert_mock_called git "commit -m my message"
end
```

### Assertions

`assert_eq` · `assert_neq` · `assert_contains` · `assert_not_contains` ·
`assert_match` (regex) · `assert_status` · `assert_defined` ·
`assert_has_description` · `assert_alias` · `fail`

### Mocking external commands

`mock NAME [STDOUT_LINE…]` shadows a command with a function that logs each call
and optionally echoes output. `mock_fail NAME CODE` makes it exit non-zero.
Inspect with `assert_mock_called NAME SUBSTRING` / `assert_mock_not_called NAME`.

> **Gotcha:** Fish's `command -v` resolves *real binaries on PATH*, not mocked
> functions. A function guarded by `command -v tool` (e.g. `tfviz`, `sysupdate`)
> can't be driven by a mock — test those **structurally** instead (assert the
> function is defined, described, and its body contains the key logic).

### Sandboxing

`with_tmpdir` makes and enters a throwaway directory (auto-removed after the
test). Override `HOME` with `set -lx HOME …` to redirect `~`-based lookups.

## The coverage gate

`coverage.fish` discovers the user-facing surface — every `function NAME` in
`configs/functions/` and every `alias NAME=`/`function NAME` in
`configs/conf.d/aliases-*.fish` — then fails if any name is **not**:

1. registered via `register_coverage` in some test, **and**
2. present in `man/ina-cli.1`.

Genuinely-internal names (private `_`-prefixed helpers,
Fish event/title hooks) are listed in `IGNORE` at the top of `coverage.fish`.

So adding a new function/alias forces you to: write a test, register it, and
document it — or the suite goes red.

## Enforcing on commit

```bash
git config core.hooksPath .githooks    # once per clone
```

`.githooks/pre-commit` runs `tests/run.sh` before every commit
(`git commit --no-verify` to skip).
