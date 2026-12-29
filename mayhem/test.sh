#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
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

# Upstream's own fixtures (test/tool-roundtrip.c, test/vdb.c), built by build.sh with normal flags.
# tool-roundtrip drives every provider (OpenAI, Ollama, Anthropic, Gemini, Vertex) against canned replies
# and asserts on the requests, the parsed answers and the tool-call round trips; it prints its sentinel only
# after the last assertion. vdb asserts search ranking and prints "<N> checks, 0 failures".
B="$SRC/mayhem/build/test"
for t in tool-roundtrip vdb; do
  [ -x "$B/$t" ] || { echo "missing $B/$t: mayhem/build.sh did not build it" >&2; emit_ctrf "r2ai-fixtures" 0 1 0; exit 1; }
done

passed=0; failed=0
out=$(cd "$SRC/mayhem/build/test" && ./tool-roundtrip 2>&1); rc=$?
echo "$out" | tail -5
if [ "$rc" -eq 0 ] && [ "$(echo "$out" | tail -n1)" = "Tool round-trip fixtures passed" ]; then passed=$((passed+1)); else failed=$((failed+1)); fi

out=$(cd "$SRC/mayhem/build/test" && ./vdb 2>&1); rc=$?
echo "$out" | tail -5
checks=$(echo "$out" | sed -n 's/^\([0-9][0-9]*\) checks, 0 failures$/\1/p')
if [ "$rc" -eq 0 ] && [ -n "$checks" ] && [ "$checks" -ge 10 ]; then passed=$((passed+1)); else failed=$((failed+1)); fi

# Upstream's test/acp.py (local stdio ACP agent) and test/local.py (local fixture HTTP server), run against the
# real r2ai binary and plugin library (build.sh step 5) with an `r2` that loads the plugin. No credentials, no
# network beyond 127.0.0.1. Each prints its own sentinel only after its last assertion.
R2S=/opt/toolchains/deps/radare2-git7d535e4-shared
for f in "$B/../bin/r2ai" "$B/../bin/r2ai.so" "$R2S/bin/r2"; do
  [ -e "$f" ] || { echo "missing $f: mayhem/build.sh did not build it" >&2; emit_ctrf "r2ai-fixtures" "$passed" $((failed+1)) 0; exit 1; }
done
export PATH="$R2S/bin:$PATH" LD_LIBRARY_PATH="$R2S/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export HOME="$(mktemp -d)"
for py in acp local; do
  want=; [ "$py" = local ] && want='Local provider checks passed'   # acp.py asserts and exits non-zero, prints no banner
  out=$(timeout 300 python3 "$SRC/test/$py.py" "$B/../bin/r2ai" "$B/../bin/r2ai.so" 2>&1); rc=$?
  echo "$out" | tail -5
  if [ "$rc" -eq 0 ] && { [ -z "$want" ] || [ "$(echo "$out" | tail -n1)" = "$want" ]; }; then passed=$((passed+1)); else failed=$((failed+1)); fi
done

emit_ctrf "r2ai-fixtures" "$passed" "$failed" 0
