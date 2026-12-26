#!/usr/bin/env bash
set -euo pipefail

readonly REPOSITORY_ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
readonly TEST_ROOT_INPUT="${TMPDIR:-/tmp}"
readonly TEST_TMP_PARENT="$(cd -P "$TEST_ROOT_INPUT" && pwd -P)"
TASK_SCRATCH_ROOT="$(mktemp -d "${TEST_TMP_PARENT%/}/fable-method-tests.XXXXXX")"
TASK_SCRATCH_ROOT="$(cd -P "$TASK_SCRATCH_ROOT" && pwd -P)"

case "$TASK_SCRATCH_ROOT" in
  "${TEST_TMP_PARENT%/}"/fable-method-tests.*) ;;
  *) printf 'refusing unexpected test scratch root: %s\n' "$TASK_SCRATCH_ROOT" >&2; exit 1 ;;
esac
case "$TASK_SCRATCH_ROOT" in
  "$REPOSITORY_ROOT"/*) printf 'test scratch root is inside the repository: %s\n' "$TASK_SCRATCH_ROOT" >&2; exit 1 ;;
esac

cleanup() {
  case "${TASK_SCRATCH_ROOT:-}" in
    "${TEST_TMP_PARENT%/}"/fable-method-tests.*) rm -rf -- "$TASK_SCRATCH_ROOT" ;;
    *) printf 'refusing to clean unexpected test scratch root: %s\n' "${TASK_SCRATCH_ROOT:-}" >&2; return 1 ;;
  esac
}
trap cleanup EXIT

mkdir -p "$TASK_SCRATCH_ROOT/device-anchor"
export LANG=en_US.UTF-8
export TMPDIR="$TASK_SCRATCH_ROOT"
export FABLE_TEST_SCRATCH_ROOT="$TASK_SCRATCH_ROOT"
export FABLE_DEVICE_ANCHOR_EVIDENCE_ROOT="$TASK_SCRATCH_ROOT"
export FABLE_DEVICE_ANCHOR_TEST_ROOT="$TASK_SCRATCH_ROOT/device-anchor"

readonly HOST_OS="$(uname -s)"
test_files=0
passed_files=0
skipped_files=0

run_file() {
  local label="$1"
  shift
  printf '\n=== RUN %s ===\n' "$label"
  if "$@"; then
    passed_files=$((passed_files + 1))
    printf '=== PASS %s ===\n' "$label"
  else
    local result=$?
    printf '=== FAIL %s (exit %s) ===\n' "$label" "$result" >&2
    return "$result"
  fi
}

for test_file in "$REPOSITORY_ROOT"/fable-method/test/test_* "$REPOSITORY_ROOT"/fable-judge/test/test_*; do
  [[ -f "$test_file" ]] || continue
  test_files=$((test_files + 1))

  if [[ "$HOST_OS" != Darwin ]]; then
    case "$test_file" in
      "$REPOSITORY_ROOT/fable-method/test/test_activate_live.sh"|\
      "$REPOSITORY_ROOT/fable-method/test/test_activate_live_pycache.sh"|\
      "$REPOSITORY_ROOT/fable-method/test/test_activate_live_runtime_guard_r1.rb")
        skipped_files=$((skipped_files + 1))
        printf '=== SKIP %s: macOS-only live-activation integration test; requires /usr/bin/lockf and Darwin filesystem semantics ===\n' "$test_file"
        continue
        ;;
      "$REPOSITORY_ROOT/fable-method/test/test_auto_worktree_reclaim_v1.py")
        skipped_files=$((skipped_files + 1))
        printf '=== SKIP %s: macOS-only runtime ownership integration test; requires launchd scheduler inspection unavailable on Ubuntu ===\n' "$test_file"
        continue
        ;;
    esac
  fi

  case "$test_file" in
    *.rb) run_file "$test_file" ruby "$test_file" ;;
    *.py) run_file "$test_file" python3 -B "$test_file" ;;
    *.sh) run_file "$test_file" bash "$test_file" ;;
    *) printf 'no test runner for %s\n' "$test_file" >&2; exit 2 ;;
  esac
done

printf '\nTEST_FILES_TOTAL=%s\nTEST_FILES_PASSED=%s\nTEST_FILES_SKIPPED=%s\n' \
  "$test_files" "$passed_files" "$skipped_files"
