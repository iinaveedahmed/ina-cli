# Changelog

All notable changes are listed here. Versions follow [semver](https://semver.org).

## 1.0.0

First public release.

- **Installer** (`install.sh`, curl one-liner or clone) for Arch-based Linux,
  Debian/Ubuntu and macOS: component checklist (fish, AI helpers, SSH agent,
  starship, kitty, podman limits), an overview of 22 CLI tools with a
  picker for the missing ones, eight popular Nerd Fonts to choose from,
  per-file backups (symlink-safe), optional `chsh` to fish, `--yes` mode.
- **`ina-cli`** command: `update`, `install`, `uninstall`, `check`, `doctor`,
  `tools`, `docs`, `version`.
- **AI helpers**: `ai` (one command; accept onto the prompt, execute or
  ignore), `explain`, `ai-bench`, `ai-backend`, `Ctrl+G` / `Ctrl+Insert`,
  `gcom --ai`; Anthropic, Gemini and OpenAI with automatic fallback. Typo
  suggestions are opt-in (`AI_CNF_ENABLE`).
- **90+ fish functions and aliases**: git (`gcom`, `gbr`, `glo`, `gdiff`, …),
  containers (`podmon` dashboard, `ds`), system (`sysupdate`, `port`,
  `killport`, …), load testing (`loadtest`, `loadtest-cmp`), AWS/Terraform,
  kitty (`ksession`, `tabcolor`), modern tool aliases.
- **SSH agent** (opt-in): reuses an existing agent, loads your keys.
- **Personal settings** in `~/.config/ina-cli/local.fish`, never overwritten.
- `man ina-cli` (F1 in kitty) documents everything; docs/FUNCTIONS.md
  and docs/ALIAS.md are generated quick references; docs/PROMPT.md (and
  `ina-cli prompt`) teaches AI coding assistants to use the modern tools; a fish test suite with a
  coverage gate and container install tests run in CI.
