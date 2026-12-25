# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function tfviz --description 'Visualize Terraform plan with Rover'
    if not command -v terraform >/dev/null 2>&1
        echo "Error: terraform is not installed" >&2
        return 1
    end

    # Prefer docker; fall back to podman.
    set -l engine docker
    if not command -v docker >/dev/null 2>&1
        if command -v podman >/dev/null 2>&1
            set engine podman
        else
            echo "Error: docker (or podman) is not installed" >&2
            return 1
        end
    end

    if not test -d .terraform
        echo "Error: not a terraform-initialized directory (missing .terraform/)" >&2
        echo "Run 'terraform init' first" >&2
        return 1
    end

    set -l planfile tfplan
    set -l extra_args

    # If first arg is an existing file, use it as plan file; otherwise treat all args as terraform plan args
    if test (count $argv) -gt 0; and test -f $argv[1]
        set planfile $argv[1]
    else
        set extra_args $argv
    end

    # Run terraform plan (always re-run if extra args provided)
    if not test -f $planfile; or test (count $extra_args) -gt 0
        echo "==> Running terraform plan -lock=false -out=$planfile $extra_args ..."
        terraform plan -lock=false -out=$planfile $extra_args
        if not test -f $planfile
            echo "Error: terraform plan failed (no $planfile created)" >&2
            return 1
        end
    end

    if not test -f $planfile
        echo "Error: plan file '$planfile' not found" >&2
        return 1
    end

    # Convert binary plan to JSON
    echo "==> Generating tfplan.json from $planfile ..."
    terraform show -json $planfile 2>/dev/null >tfplan.json
    if not test -s tfplan.json
        echo "Error: failed to generate tfplan.json" >&2
        return 1
    end
    echo "==> tfplan.json generated"

    # Open browser after a short delay to let the container start
    echo "==> Starting Rover on http://localhost:9000 ..."
    fish -c 'sleep 2; xdg-open http://localhost:9000 2>/dev/null' &
    $engine run --rm -it -p 9000:9000 -v (pwd)/tfplan.json:/src/plan.json im2nguyen/rover:latest -planJSONPath=plan.json
end
