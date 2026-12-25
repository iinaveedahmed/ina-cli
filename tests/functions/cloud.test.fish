# Tests for AWS + Terraform functions. The external CLIs are mocked.
register_coverage awsp tfw tfviz

function test_awsp_switches_profile
    source configs/functions/awsp.fish
    mock aws
    awsp staging >/dev/null 2>&1
    assert_eq staging "$AWS_PROFILE" "AWS_PROFILE should be set"
end

function test_awsp_lists_without_arg
    source configs/functions/awsp.fish
    mock aws default
    awsp >/dev/null 2>&1
    assert_mock_called aws "configure list-profiles"
end

function test_tfw_lists_without_arg
    source configs/functions/tfw.fish
    mock terraform
    tfw >/dev/null 2>&1
    assert_mock_called terraform "workspace list"
end

function test_tfw_selects_with_arg
    source configs/functions/tfw.fish
    mock terraform
    tfw prod >/dev/null 2>&1
    assert_mock_called terraform "workspace select prod"
end

function test_tfviz_structure
    # tfviz spins up a Docker container and a browser, and its guards use
    # `command -v` (which resolves real binaries, not mocks), so it is verified
    # structurally rather than executed.
    source configs/functions/tfviz.fish
    assert_defined tfviz
    assert_has_description tfviz
    set -l body (functions tfviz | string collect)
    assert_contains "$body" "terraform is not installed" "guards on terraform"
    assert_contains "$body" "docker (or podman) is not installed" "guards on a container engine"
    assert_contains "$body" ".terraform" "checks for an initialized dir"
    assert_contains "$body" "im2nguyen/rover" "runs the Rover image"
end
