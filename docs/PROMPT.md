# Teach your AI coding assistant to use the modern tools

ina-cli aliases `grep`, `find`, `cat`, … to modern tools, but **only in your
interactive fish shell**. AI coding assistants (Claude Code, Codex,
Antigravity, …) run commands in their own non-interactive shell, so they keep
reaching for the old tools. Paste the block below into your assistant's
permanent instructions and it will use the modern ones by name.

## Where to put it

| Assistant | Global (all projects) | One project |
|---|---|---|
| **Claude Code** | `~/.claude/CLAUDE.md` | `CLAUDE.md` in the repo |
| **Codex CLI** | `~/.codex/AGENTS.md` | `AGENTS.md` in the repo |
| **Antigravity / Gemini CLI** | `~/.gemini/GEMINI.md` (Antigravity: also Customizations → Rules) | `GEMINI.md` in the repo |
| **Others** (Cursor, Copilot, …) | their global rules / custom instructions | `AGENTS.md` in the repo |

`ina-cli prompt` prints just the block below, so with ina-cli installed:

```fish
ina-cli prompt >> ~/.claude/CLAUDE.md     # Claude Code
ina-cli prompt >> ~/.codex/AGENTS.md      # Codex
ina-cli prompt >> ~/.gemini/GEMINI.md     # Antigravity / Gemini CLI
```

Or copy it from this page.

Only tools you actually have are worth listing: `ina-cli tools` shows what's
installed. Delete rows for tools you don't use.

## The prompt

<!-- prompt:start -->
## Shell tools: use the modern ones

My shell aliases these legacy commands to modern tools, but the aliases don't
apply in your shell. When the modern tool is installed (check with
`command -v`), call it by name and use **its own** syntax: these are not
flag-compatible drop-ins. Fall back to the legacy tool only if the modern one
is missing.

| Instead of | Use | Notes |
|---|---|---|
| `grep` | `rg` | respects `.gitignore`; `-uu` to include ignored/hidden files; `-F` for literal text |
| `find` | `fd` | regex by default (`-g` for globs); skips hidden/ignored files (`-H -I` to include) |
| `sed` | `sd` | `sd 'from' 'to' file` edits in place, no `-i`; `-F` for literal strings; regex captures are `$1` |
| `cat` | `bat --paging=never` (or `bat -pp`) | never let it page |
| `ls` | `eza` | `eza -la --git`, `eza --tree --level=2` |
| `du` | `dust` | |
| `ps` | `procs` | |
| `top` / `htop` | `btm` | interactive TUI: don't run it; use `procs` for a snapshot |
| `diff` (git) | `git diff` already pages through `delta` | use `git --no-pager diff` when you need plain output |
| `cd` + search | `zoxide query <name>` | to find a directory I visit often |

Also:

- Pipe JSON through `jq` and print only the fields you need.
- Never start an interactive or paging program (`btm`, `less`, `fzf`, `vim`,
  `bat` without `--paging=never`): you can't drive it and it will hang.
- To find code, pick by what you know: `rg` for text, the language server for
  a symbol's definition or references.
<!-- prompt:end -->

## Why not just make the aliases global?

The aliases are deliberately interactive-only: scripts, and tools that shell
out, expect the real `grep` and `sed` with their usual flags. Telling the
assistant directly keeps both working.
