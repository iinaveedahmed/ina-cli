#!/usr/bin/env bash
# ==============================================================================
# ina-cli test runner
# ==============================================================================
# Runs every tests/**/*.test.fish file (each in an isolated Fish process), then
# the coverage gate. Exits non-zero if any test fails or any documented
# function/alias lacks a test.
#
#   ./tests/run.sh                 # run everything
#   ./tests/run.sh --no-coverage   # tests only, skip the coverage gate
#   ./tests/run.sh functions/git   # run only matching test files (substring)
# ==============================================================================
set -uo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$TESTS_DIR")"
cd "$PROJECT_DIR" || exit 1

if ! command -v fish >/dev/null 2>&1; then
    echo -e "${RED}✗ fish is not installed — the test suite requires Fish shell${NC}" >&2
    exit 1
fi

run_coverage=true
filter=""
for arg in "$@"; do
    case "$arg" in
        --no-coverage) run_coverage=false ;;
        --help|-h)
            sed -n '3,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *) filter="$arg" ;;
    esac
done

echo -e "${BLUE}=================================${NC}"
echo -e "${BLUE}ina-cli test suite${NC}"
echo -e "${BLUE}=================================${NC}"

# Collect test files (sorted, deterministic).
mapfile -t files < <(find "$TESTS_DIR" -name '*.test.fish' | sort)
if [ -n "$filter" ]; then
    mapfile -t files < <(printf '%s\n' "${files[@]}" | grep -- "$filter" || true)
fi

if [ "${#files[@]}" -eq 0 ]; then
    echo -e "${YELLOW}ℹ no test files matched${NC}"
    exit 0
fi

total_pass=0
total_fail=0
failed_files=()

# Each file runs in its own clean fish (--no-config skips the ~120ms interactive
# config load and its cd hooks; stdin is /dev/null so a stray prompt can't hang).
# Files run in parallel; reports are printed in order afterwards.
out_dir="$(mktemp -d)"
trap 'rm -rf "$out_dir"' EXIT
for i in "${!files[@]}"; do
    fish --no-config "$TESTS_DIR/lib/run_file.fish" "${files[$i]}" \
        >"$out_dir/$i" 2>&1 </dev/null &
done
wait

for i in "${!files[@]}"; do
    f="${files[$i]}"
    output="$(cat "$out_dir/$i")"
    # Echo everything except the machine-readable RESULT line.
    echo "$output" | grep -v '^RESULT ' || true
    result_line="$(echo "$output" | grep '^RESULT ' | tail -n1)"
    p="$(echo "$result_line" | awk '{print $2}')"
    q="$(echo "$result_line" | awk '{print $3}')"
    total_pass=$((total_pass + ${p:-0}))
    total_fail=$((total_fail + ${q:-0}))
    if [ "${q:-1}" != "0" ]; then
        failed_files+=("$(basename "$f")")
    fi
done

echo ""
echo -e "${BLUE}---------------------------------${NC}"
echo -e "Tests:  ${GREEN}${total_pass} passed${NC}, ${RED}${total_fail} failed${NC}"

cov_status=0
if [ "$run_coverage" = true ]; then
    echo -e "${BLUE}---------------------------------${NC}"
    fish --no-config "$TESTS_DIR/coverage.fish" </dev/null
    cov_status=$?
fi

echo -e "${BLUE}=================================${NC}"
if [ "$total_fail" -eq 0 ] && [ "$cov_status" -eq 0 ]; then
    echo -e "${GREEN}✓ all checks passed${NC}"
    exit 0
else
    if [ "${#failed_files[@]}" -gt 0 ]; then
        echo -e "${RED}✗ failing files: ${failed_files[*]}${NC}"
    fi
    [ "$cov_status" -ne 0 ] && echo -e "${RED}✗ coverage gate failed${NC}"
    exit 1
fi
