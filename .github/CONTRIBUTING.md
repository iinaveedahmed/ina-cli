# Contributing

Thanks for helping! Bug reports, fixes and new functions are all welcome.

## Set up

```bash
git clone https://github.com/iinaveedahmed/ina-cli && cd ina-cli
git config core.hooksPath .githooks   # run the tests before each commit
```

You need fish 4+. To try your changes in your own shell:

```bash
./scripts/install.sh --configs-only   # deploy the repo's configs to ~/.config
exec fish
```

## How the repo is laid out

| Path | What |
|---|---|
| `configs/conf.d/` | fish files loaded at startup (`00-` first); aliases live in `aliases-*.fish` |
| `configs/functions/` | one fish function per file |
| `configs/completions/` | fish completions |
| `configs/kitty.conf`, `starship.toml`, … | the other configs |
| `man/ina-cli.1` | the man page (groff): the user documentation |
| `scripts/install.sh` | the installer (must stay bash 3.2-compatible for macOS) |
| `install.sh` | the curl bootstrap |
| `tests/` | fish test suite; `tests/containers/` real installs in containers |

## Rules that CI enforces

- **Every public function and alias has a test and a man-page entry.**
  `./tests/run.sh` runs the suite and a coverage gate that fails otherwise.
  See [tests/README.md](../tests/README.md) for the harness and mocking.
- **External tools are optional.** Guard anything that needs a tool:
  `if command -v tool >/dev/null 2>&1 … end`. A missing tool must never print
  errors at shell startup.
- **The installer passes ShellCheck** (`shellcheck -S warning`) and works on
  bash 3.2: no associative arrays, `mapfile`, namerefs or `${var,,}`, and no
  GNU-only flags (`sed -i`, `stat -c`, `date +%N`) without a fallback.

- **docs/FUNCTIONS.md and docs/ALIAS.md are generated.** After adding or changing a
  function, alias or its man entry, run `scripts/gen-docs.py`; the coverage
  gate fails while they're out of date.

## Before you open a pull request

```bash
./tests/run.sh                          # unit tests + coverage gate
tests/containers/run.sh arch ubuntu debian   # if you touched the installer (podman or docker)
groff -man -ww -z man/ina-cli.1         # if you touched the man page
```

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org)
(`feat(git): …`, `fix(installer): …`). Keep each commit to one change.
