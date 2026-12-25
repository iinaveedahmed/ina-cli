# ina-cli

[![version](https://img.shields.io/badge/version-1.0.0-cba6f7?logo=semver&logoColor=white)](CHANGELOG.md)
[![license: MIT](https://img.shields.io/badge/license-MIT-89b4fa?logo=opensourceinitiative&logoColor=white)](LICENSE)
[![Linux](https://img.shields.io/badge/platform-Linux-f9e2af?logo=linux&logoColor=white)](#install)
[![macOS](https://img.shields.io/badge/platform-macOS-f9e2af?logo=apple&logoColor=white)](#install)
[![Bash 3.2+](https://img.shields.io/badge/Bash-3.2%2B-fab387?logo=gnubash&logoColor=white)](scripts/install.sh)
[![tests](https://img.shields.io/github/actions/workflow/status/iinaveedahmed/ina-cli/test.yml?branch=master&label=tests&logo=githubactions&logoColor=white)](https://github.com/iinaveedahmed/ina-cli/actions/workflows/test.yml)

**A batteries-included fish shell setup.** AI that turns plain English into
one shell command, a live podman dashboard, fzf + delta git browsers, modern
CLI tools wired in, 90+ functions and aliases, a full man page, and an
installer that backs up everything it touches. Optional kitty and starship
configs to match.

![ai, z, ls and jq in one session](docs/images/tour.png)

```bash
curl -fsSL https://raw.githubusercontent.com/iinaveedahmed/ina-cli/master/install.sh | bash
```

**[Website](https://iinaveedahmed.github.io/ina-cli/)** · Arch-based Linux, Debian/Ubuntu and macOS · fish 4+ · [all functions](docs/FUNCTIONS.md) ·
[all aliases](docs/ALIAS.md) · `man ina-cli`

## Highlights

### 🤖 AI in your shell, with any provider

`ai` turns a request or a mistyped command into **exactly one command**, shows
it, and waits for one key: **a**ccept puts it on your prompt to edit, **e**xecute
runs it, **i**gnore drops it. `explain` answers questions and breaks down
commands, rendered as markdown. Set keys for Gemini, OpenAI and/or Anthropic:
ina-cli benchmarks them, uses the fastest and falls back to the next if one
fails. [How it works](#ai-helpers)

![explain breaking down a tar command](docs/images/explain.png)

### 📦 podmon: a live dashboard for podman

CPU and memory graphs per container and per compose project, live logs, and
one-key shell, start/stop, restart and remove. Tab switches to images, volumes
and networks, with safe cleanup.

![podmon showing a compose project with four containers](docs/images/podmon.png)

### 🌿 Git, browsable

`glo` browses history and `gdiff` your uncommitted changes, both in fzf with
delta-highlighted previews (stage, unstage and edit from `gdiff`). Plus `gcom`
for Conventional Commits (`gcom --ai` drafts the message), `gbr` to switch
branches, `gdrop` to discard changes safely.

| `glo` | `gdiff` |
|---|---|
| ![glo: commit list with a diff preview](docs/images/glo.png) | ![gdiff: changed files with a diff preview](docs/images/gdiff.png) |

### ⚡ Modern tools, already wired in

In your interactive shell `ls` is eza, `grep` is rg, `find` is fd, `cat` is
bat, `du` is dust, `ps` is procs and `top` is btm, each only when installed
(`command grep` reaches the original). `z` jumps to directories you use, and
Ctrl+R / Ctrl+T search history and files with fzf.

### 🧰 An installer that asks first

Pick components, see which of 22 CLI tools you have and install the missing
ones with your package manager, choose from eight free Nerd Fonts, and get a
backup of every file it replaces. `ina-cli uninstall` puts everything back.

![the installer: components, tool overview and font picker](docs/images/installer.png)

### 📖 Everything documented

`man ina-cli`, or **F1** in kitty, covers every function, alias and key
binding with examples. A coverage check in the tests fails if anything is
undocumented.

![man ina-cli open at the AI section](docs/images/help.png)

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/iinaveedahmed/ina-cli/master/install.sh | bash
```

or

```bash
git clone https://github.com/iinaveedahmed/ina-cli ~/.local/share/ina-cli
~/.local/share/ina-cli/install.sh
```

Needs `bash`, `git` and `curl` (the AI helpers also use `jq`). ina-cli needs
**fish 4+**; on Debian/Ubuntu with fish 3.x the installer can add fish's
official repository. Then start a new shell (`exec fish`).

The installer walks you through five steps:

1. **Components**: fish (always) and AI helpers are on by default; the SSH
   agent, starship, kitty and podman resource limits are opt-in.
2. **CLI tools**: shows every tool ina-cli can use, and installs the missing
   ones you tick with pacman, apt or brew. All optional: a feature whose tool
   is missing simply stays off.
3. **Fonts**: JetBrainsMono, FiraCode, Cascadia Code, Hack, Meslo, Source Code
   Pro, Iosevka or Ubuntu Mono (all free Nerd Fonts). With kitty selected it can
   set your pick as kitty's font.
4. **Configs**: backs up every file it would replace (a symlink stays a
   symlink), then deploys. It never touches your `config.fish`.
5. **Done**: optionally makes fish your login shell.

Non-interactive: `install.sh --yes` (defaults), `--all`, or
`--components ai,ssh,starship,kitty,podman`. All options: `install.sh --help`.

<details>
<summary><b>What the installer may change outside your home folder</b></summary>

Each of these is shown before it happens, and asked about unless you pass `--yes`:

- **sudo** to install the CLI tools you tick (pacman/apt), only if any are missing.
- **Debian/Ubuntu with fish 3.x:** adds fish's official apt source (the
  `ppa:fish-shell/release-4` PPA on Ubuntu, the openSUSE Build Service repo on
  Debian, its key pinned to that source only). With `--yes` this happens
  without a question, because ina-cli needs fish 4.
- **starship**, where the distro doesn't package it: runs the official
  `starship.rs` install script into `~/.local/bin`.
- **Login shell:** `chsh`, plus adding fish to `/etc/shells` if missing (asks
  for your password; never with `--yes` unless you add `--default-shell`).

Everything else goes into your home folder: `~/.config/fish`, `~/.config/kitty`,
`~/.config/starship.toml`, `~/.config/systemd/user` (podman limits), fonts and
the man page under `~/.local/share`.

</details>

## Manage it

```fish
ina-cli update      # git pull + redeploy your components
ina-cli install     # re-run the installer to add/remove components
ina-cli uninstall   # remove ina-cli's files, put back the originals it replaced
ina-cli check       # deployed files vs the repo
ina-cli doctor      # health check: tools, AI keys, SSH agent, git
```

## Make it yours

ina-cli never overwrites these:

| File | For |
|---|---|
| `~/.config/ina-cli/local.fish` | your aliases, PATH, env vars: `INA_SSH_KEYS`, `INA_WEATHER_CITY`, AI candidates, … |
| `~/.config/kitty/local.conf` | kitty font, size and key overrides |
| `~/.config/fish/conf.d/zz-*.fish` | overriding an ina-cli alias or function |

## AI helpers

Set one or more API keys (universal variables persist across shells):

```fish
set -Ux GEMINI_API_KEY …
set -Ux OPENAI_API_KEY …
set -Ux ANTHROPIC_API_KEY …
```

| Command | What it does |
|---|---|
| `ai <request or typo>` | one shell command; preview, then **a**ccept (onto your prompt), **e**xecute or **i**gnore. No args: fix the last failed command |
| `explain <command or question>` | explanation or answer, rendered markdown; piped input is context |
| `Ctrl+Insert` | rewrite what you typed into a command |
| `Ctrl+G` | on an empty prompt: fix the last failed command |
| `gcom --ai` | draft a commit message from the staged diff |
| unknown command | `💡 did you mean: …`. **Off by default**; turn on with `set -U AI_CNF_ENABLE 1` (see Privacy) |

Calls go straight to the providers' REST APIs; keys and prompts are sent via
stdin and temp files, never on the command line.

<details>
<summary><b>Several providers, fastest first</b></summary>

You don't pick a provider: ina-cli does. Set as many keys as you like and it
benchmarks every available model in parallel, then ranks them by response time.
`ai` and `explain` use the fastest; if it errors or times out, the next one in
the ranking answers instead, so one provider having a bad day doesn't stop you.

- The first `ai` call runs the benchmark for you; the ranking is cached and
  refreshed every 30 days. Run `ai-bench` any time to re-rank (e.g. after
  adding a key).
- Default candidates: Gemini 2.5 Flash-Lite / Flash, GPT-4o mini, Claude Haiku
  and Sonnet. Models whose key isn't set are skipped.
- The Claude Code, GitHub Copilot and Antigravity CLIs work too, but take
  5-15 s per answer against about 1 s for the APIs, so they're left out by
  default.

```fish
ai-bench                                  # time every backend, rank fastest-first
ai-backend                                # the current ranking
ai-backend list                           # every candidate and whether it's available
ai-backend set openai-api gpt-4o-mini     # pin one to the top, ignoring speed
ai-backend reset                          # forget the ranking; re-benchmark next time
```

Your own candidate list goes in `~/.config/ina-cli/local.fish`:

```fish
set -g __ai_candidates gemini-api:gemini-2.5-flash openai-api:gpt-4o-mini claude:haiku
```

</details>

<details>
<summary><b>Privacy: what is sent, and to whom</b></summary>

Nothing leaves your machine until you set an API key (or have a supported AI
CLI logged in). After that, text goes to whichever provider you configured:
Anthropic, Google (Gemini) or OpenAI. Only when you ask:

| You run | What is sent |
|---|---|
| `ai …` / `explain …` | what you typed, plus anything you pipe in |
| `ai` (no args), `Ctrl+G` | the last failed command line |
| `Ctrl+Insert` | what's on your prompt |
| `gcom --ai` | the staged git diff (capped in size) |
| unknown command, if `AI_CNF_ENABLE` is set | the mistyped command line, arguments included |
| every request | your OS name, terminal and which CLI tools are installed, so commands fit your system |

No telemetry; ina-cli itself collects nothing. Your provider's data policy
applies to what you send.

</details>

### Using an AI coding assistant?

The modern-tool aliases only apply in your interactive shell, not in the
shell Claude Code, Codex or Antigravity run commands in. `ina-cli prompt`
prints a ready-made block for their permanent instructions
([docs/PROMPT.md](docs/PROMPT.md)) so they use `rg`, `fd`, `bat`, … by name:

```fish
ina-cli prompt >> ~/.claude/CLAUDE.md
```

## What's inside

- **Git**: `gcom` (Conventional Commits), `gacp`, `gcnb`, `gbr` / `glo` /
  `gdiff` (fzf + delta browsers), `gdrop`
- **Containers**: `podmon` (live CPU/memory graphs, logs, shell, start/stop, image
  and volume cleanup), `ds`, `dstopall`, `drmall`, docker/podman aliases
- **System**: `sysupdate` (every package manager, optional cleanup/reboot),
  `port`, `killport`, `extract`, `myip`, `mkcd`, `ff`, `fdir`, `dotenv`
- **Load testing**: `loadtest` / `loadtest-cmp` (k6 from a pasted curl command)
- **Cloud**: `awsp`, `tfw`, `tfviz`, AWS and Terraform aliases
- **Kitty**: `ksession` (save/restore sessions), `tabcolor`, F1 opens the manual
- **Modern tools**: `ls`→eza, `grep`→rg, `find`→fd, `cat`→bat, `du`→dust,
  `ps`→procs, `top`→btm (only when installed; `command ls` gets the original)
- **SSH** (opt-in component): starts an agent or reuses the one you already
  have (Keychain, gnome-keyring, `ssh -A`), loads your keys, `ssh-*` helpers

Every function: [docs/FUNCTIONS.md](docs/FUNCTIONS.md) · every alias:
[docs/ALIAS.md](docs/ALIAS.md) · everything with examples: `man ina-cli` (F1 in
kitty).

## Development

```bash
./tests/run.sh               # fish test suite + coverage gate (every public
                             # function/alias needs a test and a man entry)
tests/containers/run.sh      # real installs in clean Arch/Ubuntu/Debian containers
git config core.hooksPath .githooks   # run the tests before each commit
```

| Path | What |
|---|---|
| `configs/` | everything that gets deployed (fish, kitty, starship, systemd) |
| `scripts/install.sh` | the installer · `install.sh` is the curl bootstrap |
| `man/ina-cli.1` | the manual |
| `docs/` | function and alias lists (generated), AI-assistant prompt, screenshots |
| `tests/` | fish test suite and container install tests |

See [CONTRIBUTING](.github/CONTRIBUTING.md) · [Security](.github/SECURITY.md) ·
[Changelog](CHANGELOG.md).

## License

[MIT](LICENSE). Bundled third-party work (the Catppuccin colour themes) is
credited in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
