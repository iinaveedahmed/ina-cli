# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function ds --description 'Start/stop compose services kept in $INA_DOCKERED_DIR (default ~/dockered)'
    # One sub-directory per service, each with its own compose file.
    set -l dockered_dir "$HOME/dockered"
    set -q INA_DOCKERED_DIR; and set dockered_dir $INA_DOCKERED_DIR
    set -l stop 0
    set -l services

    if not test -d "$dockered_dir"
        echo "Error: dockered directory not found: $dockered_dir (set INA_DOCKERED_DIR)"
        return 1
    end

    # No arguments - show usage
    if test (count $argv) -eq 0
        echo "Usage: ds <service...>        Start services"
        echo "       ds <service...> -s     Stop services"
        echo "       ds -s                  Stop all services"
        echo "       ds ps                  List available services"
        echo ""
        echo "Available services:"
        for dir in $dockered_dir/*/
            basename $dir
        end
        return 0
    end

    # ds ps → list services
    if test "$argv[1]" = ps
        for dir in $dockered_dir/*/
            basename $dir
        end
        return 0
    end

    # Parse flags and service names
    for arg in $argv
        switch $arg
            case -s
                set stop 1
            case '-*'
                echo "Error: unknown option '$arg'"
                return 1
            case '*'
                set -a services $arg
        end
    end

    set -l action start
    test $stop -eq 1; and set action stop

    # ds -s with no services → stop all
    if test (count $services) -eq 0
        if test $stop -eq 1
            echo "Stopping all services..."
            echo ""
            set -l failed 0
            for dir in $dockered_dir/*/
                set -l name (basename $dir)
                if test -f "$dir/stop.sh"
                    echo ">>> Stopping $name..."
                    bash "$dir/stop.sh"
                    test $status -ne 0; and set failed 1
                    echo ""
                end
            end
            test $failed -eq 0; and echo "All services stopped."
            return $failed
        else
            echo "Error: specify a service name"
            echo ""
            echo "Available services:"
            for dir in $dockered_dir/*/
                basename $dir
            end
            return 1
        end
    end

    # Run action for each service
    set -l failed 0
    for service in $services
        set -l service_dir "$dockered_dir/$service"

        if not test -d "$service_dir"
            echo "Error: service '$service' not found"
            set failed 1
            continue
        end

        set -l script "$service_dir/$action.sh"

        if not test -f "$script"
            echo "Error: $action.sh not found for '$service'"
            set failed 1
            continue
        end

        bash "$script"
        test $status -ne 0; and set failed 1
    end
    return $failed
end
