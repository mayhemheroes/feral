#!/usr/bin/env bash
#
# mayhem/test.sh — RUN Feral's upstream functional test suite (the .fer scripts under tests/,
# driven by utils/testdir.fer). Each test asserts behavior via std/assert (assert.eq/lt/... which
# abort with a non-zero exit on mismatch), so a program neutered to exit(0) runs NO assertions and
# the suite reports 0 tests -> this oracle FAILS. Built by mayhem/build.sh (clean build-test tree).
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
cd "${SRC:-/mayhem}"

FERAL="build-test/bin/feral"
[ -x "$FERAL" ] || { echo "test runner missing: $FERAL (build.sh should have produced it)" >&2; exit 1; }

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# Run the whole tests/ directory. testdir.fer prints a final summary:
#   total: N, passed: P, failed: F, time: ... ms
# and exits with the number of failed tests.
out="$("$FERAL" utils/testdir.fer tests 2>&1)"; run_rc=$?
# strip ANSI colour codes
clean="$(printf '%s' "$out" | sed -E 's/\x1b\[[0-9;]*m//g')"
printf '%s\n' "$clean" | tail -5

summary="$(printf '%s\n' "$clean" | grep -oE 'total: [0-9]+, passed: [0-9]+, failed: [0-9]+' | tail -1)"
if [ -z "$summary" ]; then
  echo "test.sh: could not find test summary in runner output (interpreter did not run the suite)" >&2
  emit_ctrf "feral-testdir" 0 1
  exit 1
fi
total=$(printf '%s' "$summary"  | sed -E 's/.*total: ([0-9]+).*/\1/')
passed=$(printf '%s' "$summary" | sed -E 's/.*passed: ([0-9]+).*/\1/')
failed=$(printf '%s' "$summary" | sed -E 's/.*failed: ([0-9]+).*/\1/')

# Guard against a neutered interpreter that "passes" by running nothing.
if [ "$total" -eq 0 ]; then
  echo "test.sh: suite ran 0 tests — interpreter did not execute the test scripts" >&2
  emit_ctrf "feral-testdir" 0 1
  exit 1
fi

emit_ctrf "feral-testdir" "$passed" "$failed"
