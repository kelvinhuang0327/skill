#!/usr/bin/env bash
set -euo pipefail

readonly RUNNER_CONTRACT_REPOSITORY_ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
readonly RUNNER_CONTRACT_SOURCE="${RUNNER_CONTRACT_REPOSITORY_ROOT}/run-tests.sh"
readonly RUNNER_CONTRACT_TEMP_PARENT="$(cd -P "${TMPDIR:-/tmp}" && pwd -P)"
readonly RUNNER_CONTRACT_SCRATCH="$(mktemp -d "${RUNNER_CONTRACT_TEMP_PARENT%/}/fable-runner-contract.XXXXXX")"

runner_contract_fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

runner_contract_cleanup() {
  case "${RUNNER_CONTRACT_SCRATCH:-}" in
    "${RUNNER_CONTRACT_TEMP_PARENT%/}"/fable-runner-contract.*)
      rm -rf -- "$RUNNER_CONTRACT_SCRATCH"
      ;;
    *)
      printf 'REFUSED_CLEANUP_OUTSIDE_TEST_PREFIX: %s\n' "${RUNNER_CONTRACT_SCRATCH:-}" >&2
      return 1
      ;;
  esac
}
trap runner_contract_cleanup EXIT

runner_contract_fixture() {
  local name="$1"
  local repository="${RUNNER_CONTRACT_SCRATCH}/${name}"
  mkdir -p "${repository}/fable-method/test" "${repository}/fable-judge/test"
  cp -- "$RUNNER_CONTRACT_SOURCE" "${repository}/run-tests.sh"
  printf '%s\n' "$repository"
}

runner_contract_add_pass_tests() {
  local repository="$1"
  cat > "${repository}/fable-method/test/test_method_ok.sh" <<'TEST'
#!/usr/bin/env bash
exit 0
TEST
  cat > "${repository}/fable-judge/test/test_judge_ok.sh" <<'TEST'
#!/usr/bin/env bash
exit 0
TEST
}

runner_contract_expect_failure() {
  local runner="$1"
  local temp_root="$2"
  local log="$3"
  local expected="$4"
  local extra_path="${5:-}"
  local status=0
  if PATH="${extra_path:+$extra_path:}$PATH" TMPDIR="$temp_root" LANG=en_US.UTF-8 bash "$runner" >"$log" 2>&1; then
    runner_contract_fail "runner unexpectedly passed: $expected"
  else
    status=$?
  fi
  [[ "$status" -ne 0 ]] || runner_contract_fail "runner returned zero: $expected"
  rg -F "$expected" "$log" >/dev/null || runner_contract_fail "runner failure omitted reason: $expected"
}

runner_contract_expect_exit() {
  local runner="$1"
  local temp_root="$2"
  local log="$3"
  local expected_status="$4"
  local expected_output="$5"
  local status=0
  if TMPDIR="$temp_root" LANG=en_US.UTF-8 bash "$runner" >"$log" 2>&1; then
    status=0
  else
    status=$?
  fi
  [[ "$status" -eq "$expected_status" ]] || runner_contract_fail \
    "runner exit status was $status, expected $expected_status: $expected_output"
  grep -F "$expected_output" "$log" >/dev/null || runner_contract_fail \
    "runner failure omitted test label: $expected_output"
}

readonly RUNNER_CONTRACT_SUCCESS="$(runner_contract_fixture success with spaces)"
runner_contract_add_pass_tests "$RUNNER_CONTRACT_SUCCESS"
mkdir -p "${RUNNER_CONTRACT_SCRATCH}/safe temp parent"
if ! TMPDIR="${RUNNER_CONTRACT_SCRATCH}/safe temp parent" LANG=en_US.UTF-8 bash "${RUNNER_CONTRACT_SUCCESS}/run-tests.sh" >"${RUNNER_CONTRACT_SCRATCH}/success.log" 2>&1; then
  runner_contract_fail "valid fixture runner failed: $(cat "${RUNNER_CONTRACT_SCRATCH}/success.log")"
fi
rg -F 'TEST_FILES_TOTAL=2' "${RUNNER_CONTRACT_SCRATCH}/success.log" >/dev/null || runner_contract_fail 'valid fixture did not find both suites'
rg -F 'TEST_FILES_PASSED=2' "${RUNNER_CONTRACT_SCRATCH}/success.log" >/dev/null || runner_contract_fail 'valid fixture did not pass both suites'
rg -F 'TEST_FILES_SKIPPED=0' "${RUNNER_CONTRACT_SCRATCH}/success.log" >/dev/null || runner_contract_fail 'valid fixture reported skipped tests'
printf 'PASS: supported suites run from a TMPDIR containing spaces\n'

readonly RUNNER_CONTRACT_MISSING="$(runner_contract_fixture missing-judge)"
runner_contract_add_pass_tests "$RUNNER_CONTRACT_MISSING"
rm -r -- "${RUNNER_CONTRACT_MISSING}/fable-judge/test"
runner_contract_expect_failure "${RUNNER_CONTRACT_MISSING}/run-tests.sh" "${RUNNER_CONTRACT_SCRATCH}/safe temp parent" \
  "${RUNNER_CONTRACT_SCRATCH}/missing.log" 'required test directory is missing'
printf 'PASS: missing required suite fails before execution\n'

readonly RUNNER_CONTRACT_EMPTY="$(runner_contract_fixture empty-judge)"
runner_contract_add_pass_tests "$RUNNER_CONTRACT_EMPTY"
rm -- "${RUNNER_CONTRACT_EMPTY}/fable-judge/test/test_judge_ok.sh"
runner_contract_expect_failure "${RUNNER_CONTRACT_EMPTY}/run-tests.sh" "${RUNNER_CONTRACT_SCRATCH}/safe temp parent" \
  "${RUNNER_CONTRACT_SCRATCH}/empty.log" 'test directory has no runnable test files'
printf 'PASS: empty required suite fails before execution\n'

readonly RUNNER_CONTRACT_UNKNOWN="$(runner_contract_fixture unknown-format)"
runner_contract_add_pass_tests "$RUNNER_CONTRACT_UNKNOWN"
cat > "${RUNNER_CONTRACT_UNKNOWN}/fable-method/test/test_unknown.txt" <<'TEST'
not an executable test format
TEST
runner_contract_expect_failure "${RUNNER_CONTRACT_UNKNOWN}/run-tests.sh" "${RUNNER_CONTRACT_SCRATCH}/safe temp parent" \
  "${RUNNER_CONTRACT_SCRATCH}/unknown.log" 'no supported runner for test file'
printf 'PASS: unknown test format fails before execution\n'

readonly RUNNER_CONTRACT_INSIDE="$(runner_contract_fixture tmpdir-inside-repository)"
runner_contract_add_pass_tests "$RUNNER_CONTRACT_INSIDE"
runner_contract_expect_failure "${RUNNER_CONTRACT_INSIDE}/run-tests.sh" "$RUNNER_CONTRACT_INSIDE" \
  "${RUNNER_CONTRACT_SCRATCH}/inside.log" 'canonical TMPDIR is inside the repository'
if find "$RUNNER_CONTRACT_INSIDE" -maxdepth 1 -type d -name 'fable-method-tests.*' -print -quit | rg -q .; then
  runner_contract_fail 'runner created a scratch directory inside the repository before refusing TMPDIR'
fi
printf 'PASS: repository TMPDIR is rejected before creating task scratch\n'

readonly RUNNER_CONTRACT_SYMLINK="${RUNNER_CONTRACT_SCRATCH}/tmp-symlink-to-repository"
ln -s "$RUNNER_CONTRACT_INSIDE" "$RUNNER_CONTRACT_SYMLINK"
runner_contract_expect_failure "${RUNNER_CONTRACT_INSIDE}/run-tests.sh" "$RUNNER_CONTRACT_SYMLINK" \
  "${RUNNER_CONTRACT_SCRATCH}/symlink.log" 'canonical TMPDIR is inside the repository'
if find "$RUNNER_CONTRACT_INSIDE" -maxdepth 1 -type d -name 'fable-method-tests.*' -print -quit | rg -q .; then
  runner_contract_fail 'symlinked repository TMPDIR created task scratch before refusal'
fi
printf 'PASS: symlink TMPDIR resolving inside repository is rejected before creation\n'

runner_contract_expect_failure "${RUNNER_CONTRACT_SUCCESS}/run-tests.sh" "${RUNNER_CONTRACT_SCRATCH}/missing-parent" \
  "${RUNNER_CONTRACT_SCRATCH}/missing-tmpdir.log" 'TMPDIR is missing or cannot be canonicalized'
printf 'PASS: missing TMPDIR fails without creating a replacement parent\n'

readonly RUNNER_CONTRACT_ALL_SKIPPED="$(runner_contract_fixture all-skipped)"
cp -- "$RUNNER_CONTRACT_SOURCE" "${RUNNER_CONTRACT_ALL_SKIPPED}/run-tests.sh"
cat > "${RUNNER_CONTRACT_ALL_SKIPPED}/fable-method/test/test_activate_live.sh" <<'TEST'
#!/usr/bin/env bash
exit 0
TEST
cat > "${RUNNER_CONTRACT_ALL_SKIPPED}/fable-judge/test/test_fci01_simulated_skip.rb" <<'TEST'
exit 0
TEST
python3 - "${RUNNER_CONTRACT_ALL_SKIPPED}/run-tests.sh" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
needle = '      "$REPOSITORY_ROOT/fable-method/test/test_activate_live_runtime_guard_r1.rb")\n'
replacement = (
    '      "$REPOSITORY_ROOT/fable-method/test/test_activate_live_runtime_guard_r1.rb"|\\\n'
    '      "$REPOSITORY_ROOT/fable-judge/test/test_fci01_simulated_skip.rb")\n'
)
if source.count(needle) != 1:
    raise SystemExit('could not safely add fixture-only second platform skip')
path.write_text(source.replace(needle, replacement))
PY
mkdir -p "${RUNNER_CONTRACT_SCRATCH}/fake-bin"
cat > "${RUNNER_CONTRACT_SCRATCH}/fake-bin/uname" <<'TEST'
#!/usr/bin/env bash
printf 'Linux\n'
TEST
chmod +x "${RUNNER_CONTRACT_SCRATCH}/fake-bin/uname"
runner_contract_expect_failure "${RUNNER_CONTRACT_ALL_SKIPPED}/run-tests.sh" "${RUNNER_CONTRACT_SCRATCH}/safe temp parent" \
  "${RUNNER_CONTRACT_SCRATCH}/all-skipped.log" 'all discovered test files were skipped' \
  "${RUNNER_CONTRACT_SCRATCH}/fake-bin"
rg -F 'TEST_FILES_TOTAL=2' "${RUNNER_CONTRACT_SCRATCH}/all-skipped.log" >/dev/null || runner_contract_fail 'all-skipped case did not discover both files'
rg -F 'TEST_FILES_PASSED=0' "${RUNNER_CONTRACT_SCRATCH}/all-skipped.log" >/dev/null || runner_contract_fail 'all-skipped case has an unexpected pass'
rg -F 'TEST_FILES_SKIPPED=2' "${RUNNER_CONTRACT_SCRATCH}/all-skipped.log" >/dev/null || runner_contract_fail 'all-skipped case count is incorrect'
printf 'PASS: all-skipped suite fails and reports exact totals\n'

readonly RUNNER_CONTRACT_METHOD_FAILURE="$(runner_contract_fixture method-test-failure)"
runner_contract_add_pass_tests "$RUNNER_CONTRACT_METHOD_FAILURE"
cat > "${RUNNER_CONTRACT_METHOD_FAILURE}/fable-method/test/test_method_failure.sh" <<'TEST'
#!/usr/bin/env bash
printf 'method fixture failed\n' >&2
exit 17
TEST
runner_contract_expect_exit "${RUNNER_CONTRACT_METHOD_FAILURE}/run-tests.sh" \
  "${RUNNER_CONTRACT_SCRATCH}/safe temp parent" "${RUNNER_CONTRACT_SCRATCH}/method-failure.log" 17 \
  "=== FAIL ${RUNNER_CONTRACT_METHOD_FAILURE}/fable-method/test/test_method_failure.sh (exit 17) ==="
printf 'PASS: Method test failures propagate with their exit status\n'

readonly RUNNER_CONTRACT_JUDGE_FAILURE="$(runner_contract_fixture judge-test-failure)"
runner_contract_add_pass_tests "$RUNNER_CONTRACT_JUDGE_FAILURE"
cat > "${RUNNER_CONTRACT_JUDGE_FAILURE}/fable-judge/test/test_judge_failure.sh" <<'TEST'
#!/usr/bin/env bash
printf 'Judge fixture failed\n' >&2
exit 23
TEST
runner_contract_expect_exit "${RUNNER_CONTRACT_JUDGE_FAILURE}/run-tests.sh" \
  "${RUNNER_CONTRACT_SCRATCH}/safe temp parent" "${RUNNER_CONTRACT_SCRATCH}/judge-failure.log" 23 \
  "=== FAIL ${RUNNER_CONTRACT_JUDGE_FAILURE}/fable-judge/test/test_judge_failure.sh (exit 23) ==="
printf 'PASS: Judge test failures propagate with their exit status\n'
