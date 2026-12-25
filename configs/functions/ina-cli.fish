# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function ina-cli --description 'Manage ina-cli: update, uninstall, check, doctor, tools, help'
    set -l repo $HOME/.local/share/ina-cli
    set -q INA_CLI_DIR; and set repo $INA_CLI_DIR
    set -l installer $repo/scripts/install.sh

    switch "$argv[1]"
        case '' help -h --help
            echo "Usage: ina-cli <command>"
            echo
            echo "  update      pull the latest ina-cli and redeploy your components"
            echo "  install     re-run the interactive installer (add/remove components)"
            echo "  uninstall   remove ina-cli's files and put back the originals"
            echo "  check       compare deployed configs with the repo"
            echo "  doctor      health check (tools, AI keys, SSH, git)"
            echo "  tools       list optional tools that are missing"
            echo "  version     show the installed version"
            echo "  docs        open the manual (man ina-cli)"
            echo "  dir         print the repo path"
            echo "  prompt      print the AI-assistant snippet (docs/PROMPT.md), e.g."
            echo "              ina-cli prompt >> ~/.claude/CLAUDE.md"
            echo
            echo "Your own settings: ~/.config/ina-cli/local.fish"
            return 0
        case dir
            echo $repo
            return 0
        case version
            set -l v (command cat $repo/VERSION 2>/dev/null; or echo unknown)
            echo "ina-cli $v ($repo)"
            return 0
        case docs
            man ina-cli
            return
        case doctor
            ina-doctor $argv[2..-1]
            return
        case prompt
            set -l f $repo/docs/PROMPT.md
            if not test -f $f
                echo "ina-cli: $f not found (set INA_CLI_DIR)" >&2
                return 1
            end
            # Only the block between the markers: ready to append to an
            # assistant's instructions file.
            set -l inside 0
            while read -l line
                switch $line
                    case '<!-- prompt:start -->'
                        set inside 1
                    case '<!-- prompt:end -->'
                        set inside 0
                    case '*'
                        test $inside -eq 1; and printf '%s\n' $line
                end
            end <$f
            return 0
    end

    if not test -f $installer
        echo "ina-cli: installer not found at $installer (set INA_CLI_DIR)" >&2
        return 1
    end

    switch "$argv[1]"
        case update
            bash $installer --update $argv[2..-1]
        case install
            bash $installer $argv[2..-1]
        case uninstall
            bash $installer --uninstall $argv[2..-1]
        case check
            bash $installer --check $argv[2..-1]
        case tools
            bash $installer --check-tools $argv[2..-1]
        case '*'
            echo "ina-cli: unknown command '$argv[1]' (try: ina-cli help)" >&2
            return 1
    end
end
