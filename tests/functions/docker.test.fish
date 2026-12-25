# Tests for docker helper functions. docker/bash are mocked.
register_coverage drmall dstopall ds

function test_drmall_removes_containers
    source configs/functions/drmall.fish
    mock docker
    drmall >/dev/null 2>&1
    assert_mock_called docker "rm"
end

function test_dstopall_stops_containers
    source configs/functions/dstopall.fish
    mock docker
    dstopall >/dev/null 2>&1
    assert_mock_called docker "stop"
end

function test_ds_errors_without_dockered_dir
    source configs/functions/ds.fish
    # Point HOME at an empty dir so ~/dockered is absent.
    set -e INA_DOCKERED_DIR
    set -l home (with_tmpdir)
    set -lx HOME $home
    set -l out (ds ps 2>&1)
    assert_contains "$out" "dockered directory not found"
end

function test_ds_lists_services
    source configs/functions/ds.fish
    set -l home (with_tmpdir)
    set -lx HOME $home
    command mkdir -p $home/dockered/mysql
    set -lx INA_DOCKERED_DIR $home/elsewhere
    command mkdir -p $home/elsewhere/redis $home/elsewhere/mysql
    set -l out (ds ps 2>&1)
    assert_contains "$out" mysql
    assert_contains "$out" redis
end

function test_ds_unknown_service_fails
    source configs/functions/ds.fish
    set -l home (with_tmpdir)
    set -lx HOME $home
    command mkdir -p $home/dockered
    ds nonexistent >/dev/null 2>&1
    assert_status 1 $status "unknown service should fail"
end
