# INA.CLI — read before editing any ina-cli config

The ina-cli files under `~/.config/` (fish conf.d/functions/completions,
`kitty.conf`, `starship.toml`, this file) are **deployed copies**.
`ina-cli update` overwrites them, so a change made here is lost.
This applies to humans **and** AI assistants.

## Want to change something? Use your own files

| What                                 | Where                                     |
|--------------------------------------|-------------------------------------------|
| Aliases, PATH, env vars, SSH key list | `~/.config/ina-cli/local.fish`           |
| Override an ina-cli alias/function    | `~/.config/fish/conf.d/zz-mine.fish`     |
| Kitty font, size, keys                | `~/.config/kitty/local.conf`             |

ina-cli creates `local.fish` once and never overwrites or deletes these files.
Run `exec fish` to apply fish changes. `man ina-cli` → *Personal settings*
lists the variables you can set.

## Changing ina-cli itself

The repo lives at:

```
@INA_CLI_DIR@
```

1. Edit the file in the repo (`configs/…`), not the copy under `~/.config/`.
2. Run the tests: `./tests/run.sh`
3. Deploy: `./scripts/install.sh --configs-only` (any of your own files it
   replaces for the first time are backed up in `~/.config/ina-cli/backups/`).

If you edited a deployed copy by mistake, copy it back into the repo before
deploying. `ina-cli check` shows drift between the repo and `~/.config/`.

## File mapping (repo → deployed)

| Repo source                  | Deployed copy                          |
|------------------------------|----------------------------------------|
| `configs/conf.d/*.fish`      | `~/.config/fish/conf.d/*.fish`         |
| `configs/functions/*.fish`   | `~/.config/fish/functions/*.fish`      |
| `configs/completions/*.fish` | `~/.config/fish/completions/*.fish`    |
| `configs/kitty.conf`         | `~/.config/kitty/kitty.conf`           |
| `configs/current-theme.conf` | `~/.config/kitty/current-theme.conf`   |
| `configs/starship.toml`      | `~/.config/starship.toml`              |
| `configs/INA.CLI.md`         | `~/.config/INA.CLI.md` (this file)     |

## Docs

- `man ina-cli` (or **F1** in Kitty): every command
- `.github/CONTRIBUTING.md` in the repo: how to change ina-cli and run its tests
