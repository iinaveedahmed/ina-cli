# Security

## Reporting a vulnerability

Please **don't open a public issue** for security problems. Use GitHub's
private reporting instead: the repository's **Security** tab → **Report a
vulnerability**. You'll get a reply within a week.

Examples worth reporting: the installer doing something it doesn't disclose,
a way for a crafted file name, command output or AI response to run a command
without your confirmation, or API keys ending up somewhere readable by others
(command lines, logs, world-readable files).

## How ina-cli handles sensitive things

- **API keys** are read from environment variables (`ANTHROPIC_API_KEY`,
  `GEMINI_API_KEY`, `OPENAI_API_KEY`) and passed to `curl` on stdin, never as
  command-line arguments. Prompts go through private temp files.
- **AI-suggested commands never run on their own.** `ai` previews the command
  and runs it only when you press `e`; destructive-looking commands get a
  warning. Typo suggestions only print text and are off by default.
- **What is sent to AI providers** is listed in the README (Privacy).
- **The installer** asks before using sudo, adding an apt source or changing
  your login shell (see the README), backs up every file it replaces, and
  records what it installed so `ina-cli uninstall` can undo it.

## Supported versions

Only the latest release gets fixes.
