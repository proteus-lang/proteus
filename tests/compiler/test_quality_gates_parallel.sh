#!/usr/bin/env bash
# ==============================================================================
# Regression Test: Parallel Quality Gates, Dedup & Staged Bootstrap (#1400)
# Verifies:
#   1. Shell syntax checks (sh -n / bash -n) for .githooks/pre-commit & bootstrap.sh
#   2. make -n test_fast default (SKIP_STATIC_GATES=0) keeps all static gates + core + -j
#   3. SKIP_STATIC_GATES=1 make -n test_fast drops duplicate static gates, keeps check_scheme_no_diff + core
#   4. PRECOMMIT_JOBS CWE-78 / CWE-400 validation & clamping via --print-jobs
#   5. Fail-closed parallel wait aggregation (1 failing job out of 3 fails overall, all logs kept)
#   6. Makefile PROTEUS_BOOT?= override & mk/build.mk INTERP_COMPILER_DEP wiring
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR"

PASS=0
TOTAL=0

check() {
  local name="$1"
  shift
  TOTAL=$((TOTAL + 1))
  if "$@"; then
    echo "  [PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name" >&2
    exit 1
  fi
}

assert_eq() {
  local name="$1"
  local expected="$2"
  local actual="$3"
  TOTAL=$((TOTAL + 1))
  if [ "$expected" = "$actual" ]; then
    echo "  [PASS] $name ($actual)"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name: expected='$expected' actual='$actual'" >&2
    exit 1
  fi
}

echo "=== [test_quality_gates_parallel] Verifying Issue #1400 ==="

# 1. Shell syntax checks
check "sh -n .githooks/pre-commit" sh -n .githooks/pre-commit
check "bash -n .githooks/pre-commit" bash -n .githooks/pre-commit
check "bash -n bootstrap.sh" bash -n bootstrap.sh
check "bash -n tests/compiler/test_quality_gates_parallel.sh" bash -n tests/compiler/test_quality_gates_parallel.sh
check "bash -n scripts/lint_dockerfile.sh" bash -n scripts/lint_dockerfile.sh
check "bash -n tests/compiler/test_lint_dockerfile.sh" bash -n tests/compiler/test_lint_dockerfile.sh
check "pre-commit runs test_lint_dockerfile" grep -q 'test_lint_dockerfile' .githooks/pre-commit
check "pre-commit enforces --require-tracked" grep -q -- '--require-tracked' .githooks/pre-commit
TOTAL=$((TOTAL + 1))
if sed -n '/Gate] 2\/3/,/Gate] 3\/3/p' .githooks/pre-commit | grep -q '|| true'; then
  echo "  [FAIL] pre-commit Gate 2/3 must not swallow build errors with '|| true'" >&2
  exit 1
else
  echo "  [PASS] pre-commit Gate 2/3 has zero '|| true' error swallowing"
  PASS=$((PASS + 1))
fi
check "mk/test_compiler.mk defines ci_preflight" grep -q '^ci_preflight:' mk/test_compiler.mk

# Guard: Zero-Gauche CI job targets must not invoke unguarded $(RUN_SCHEME) (Issue #1424)
TOTAL=$((TOTAL + 1))
if python3 - <<'PY'
import glob, re, sys, yaml

with open(".github/workflows/ci.yml", "r", encoding="utf-8") as fh:
    doc = yaml.safe_load(fh)
job = doc["jobs"]["zero-gauche-static-bootstrap-and-core"]
targets = []
for step in job.get("steps", []):
    run = step.get("run", "")
    for line in run.splitlines():
        m = re.search(r"USE_GOSH=0\s+make\b(.*)", line)
        if not m:
            continue
        for tok in m.group(1).split():
            if tok.startswith("-") or "=" in tok:
                continue
            targets.append(tok)

recipes = {}
for mk in sorted(glob.glob("mk/*.mk")):
    cur = None
    with open(mk, "r", encoding="utf-8") as fh:
        for ln, raw in enumerate(fh, 1):
            m = re.match(r"^([a-zA-Z0-9_.-]+):", raw)
            if m:
                cur = m.group(1)
                recipes.setdefault(cur, [])
            elif cur and raw.startswith("\t"):
                recipes[cur].append((mk, ln, raw.rstrip()))
            elif raw.strip() and not raw.startswith("#"):
                cur = None

bad = []
for t in targets:
    if t in ("jit", "cng", "vm", "proteus-cc"):
        continue
    guarded = False
    for mk, ln, txt in recipes.get(t, []):
        if "VERIFY_GOSH_COMPAT" in txt or "USE_GOSH" in txt:
            guarded = True
        if "$(RUN_SCHEME)" in txt and not guarded:
            bad.append(f"{mk}:{ln} target '{t}': {txt.strip()}")
        if txt.strip() == "fi":
            guarded = False

if bad:
    for b in bad:
        print(f"  [FAIL] unguarded RUN_SCHEME in Zero-Gauche CI job: {b}", file=sys.stderr)
    sys.exit(1)
PY
then
  echo "  [PASS] Zero-Gauche CI job targets contain zero unguarded RUN_SCHEME calls"
  PASS=$((PASS + 1))
else
  exit 1
fi

# 2. make -n test_fast (default: SKIP_STATIC_GATES=0)
DRY_DEFAULT="$(make --no-print-directory -n test_fast)"
check "default test_fast uses -j" grep -qE -- '-j[0-9]+' <<< "$DRY_DEFAULT"
check "default test_fast sets SKIP_PER_TEST_LINT=1" grep -q 'SKIP_PER_TEST_LINT=1' <<< "$DRY_DEFAULT"
for tgt in verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers \
           test_verify_module_headers test_r7rs_traceability verify_wasm_stubs_parity \
           test_fast_c99_units test_fast_scheme_units check_scheme_no_diff \
           test_c99_pch_opt_sh test_c99_e2e_sh test_in_memory_pipeline_sh test_runtime; do
  check "default test_fast includes $tgt" grep -qE "(^|[[:space:]])${tgt}([[:space:]]|$)" <<< "$DRY_DEFAULT"
done

# 3. SKIP_STATIC_GATES=1 make -n test_fast (deduplicated mode)
DRY_SKIP="$(SKIP_STATIC_GATES=1 make --no-print-directory -n test_fast)"
check "skip test_fast uses -j" grep -qE -- '-j[0-9]+' <<< "$DRY_SKIP"
PHASE2_SKIP="$(printf '%s\n' "$DRY_SKIP" | grep -m1 'SKIP_PER_TEST_LINT=1')"
check "SKIP_STATIC_GATES=1 Phase 2 invocation captured" test -n "$PHASE2_SKIP"
for dup in verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers \
           test_verify_module_headers test_r7rs_traceability verify_wasm_stubs_parity; do
  TOTAL=$((TOTAL + 1))
  if grep -qE "(^|[[:space:]])${dup}([[:space:]]|$)" <<< "$PHASE2_SKIP"; then
    echo "  [FAIL] SKIP_STATIC_GATES=1 Phase 2 should omit duplicate gate: $dup" >&2
    exit 1
  else
    echo "  [PASS] SKIP_STATIC_GATES=1 Phase 2 omits $dup"
    PASS=$((PASS + 1))
  fi
done
for req in test_fast_c99_units test_fast_scheme_units check_scheme_no_diff \
           test_c99_pch_opt_sh test_c99_e2e_sh test_in_memory_pipeline_sh test_runtime; do
  check "SKIP_STATIC_GATES=1 retains $req" grep -qE "(^|[[:space:]])${req}([[:space:]]|$)" <<< "$PHASE2_SKIP"
done
for suite in test_c99_pch_and_opt.scm test_c99_e2e_hello.scm test_c99_int_lowering.scm \
             test_all_passes_only.scm test_passes.scm test_in_memory_pipeline.scm; do
  check "test_fast CoW shards retain $suite" grep -qF "$suite" mk/test_suites.mk
done

# 4. PRECOMMIT_JOBS CWE-78 / CWE-400 validation
DEF_JOBS="$(env -u PRECOMMIT_JOBS sh .githooks/pre-commit --print-jobs)"
check "default PRECOMMIT_JOBS in [1,4]" test "$DEF_JOBS" -ge 1 -a "$DEF_JOBS" -le 4
assert_eq "PRECOMMIT_JOBS=0 clamps to 1" "1" "$(PRECOMMIT_JOBS=0 sh .githooks/pre-commit --print-jobs)"
assert_eq "PRECOMMIT_JOBS=008 parses to 8" "8" "$(PRECOMMIT_JOBS=008 sh .githooks/pre-commit --print-jobs)"
assert_eq "PRECOMMIT_JOBS=9999 clamps to 16" "16" "$(PRECOMMIT_JOBS=9999 sh .githooks/pre-commit --print-jobs)"
assert_eq "PRECOMMIT_JOBS=99999999999999999999 clamps to 16" "16" "$(PRECOMMIT_JOBS=99999999999999999999 sh .githooks/pre-commit --print-jobs)"
assert_eq "PRECOMMIT_JOBS=-3 falls back to default" "$DEF_JOBS" "$(PRECOMMIT_JOBS=-3 sh .githooks/pre-commit --print-jobs)"
assert_eq "PRECOMMIT_JOBS=abc falls back to default" "$DEF_JOBS" "$(PRECOMMIT_JOBS=abc sh .githooks/pre-commit --print-jobs)"

SENTINEL="/tmp/proteus_cwe78_1400_$$"
rm -f "$SENTINEL"
INJ_VAL="$(PRECOMMIT_JOBS="2; touch $SENTINEL" sh .githooks/pre-commit --print-jobs)"
assert_eq "PRECOMMIT_JOBS injection falls back to default" "$DEF_JOBS" "$INJ_VAL"
TOTAL=$((TOTAL + 1))
if [ -e "$SENTINEL" ]; then
  rm -f "$SENTINEL"
  echo "  [FAIL] CWE-78 sentinel file was created!" >&2
  exit 1
else
  echo "  [PASS] CWE-78 sentinel not created"
  PASS=$((PASS + 1))
fi

# 5. Fail-closed parallel wait aggregation check (POSIX sh semantics)
TMP_FC="$(mktemp -d "${TMPDIR:-/tmp}/proteus_fc_1400.XXXXXX")"
trap 'rm -rf "$TMP_FC"' EXIT
set +e
sh -c '
  set -eu
  d="$1"
  (echo ok1 >"$d/1.log"; exit 0) & p1=$!
  (echo fail2 >"$d/2.log"; exit 1) & p2=$!
  (echo ok3 >"$d/3.log"; exit 0) & p3=$!
  rc=0
  if ! wait "$p1"; then rc=1; fi
  if ! wait "$p2"; then rc=1; fi
  if ! wait "$p3"; then rc=1; fi
  [ -s "$d/1.log" ] && [ -s "$d/2.log" ] && [ -s "$d/3.log" ]
  exit "$rc"
' _ "$TMP_FC"
fc_rc=$?
set -e
assert_eq "fail-closed parallel wait returns non-zero on 1/3 failure" "1" "$fc_rc"
check "fail-closed captured log 1" grep -q '^ok1$' "$TMP_FC/1.log"
check "fail-closed captured log 2" grep -q '^fail2$' "$TMP_FC/2.log"
check "fail-closed captured log 3" grep -q '^ok3$' "$TMP_FC/3.log"

# 6. PROTEUS_BOOT?= override, INTERP_COMPILER_DEP wiring, LPT ordering & quick object reuse
check "Makefile allows PROTEUS_BOOT override" grep -q '^PROTEUS_BOOT ?= bin/proteus-boot' Makefile
check "mk/build.mk defines INTERP_COMPILER_DEP" grep -q '^INTERP_COMPILER_DEP :=' mk/build.mk
INTERP_DEP_REFS="$(grep -c '\$(INTERP_COMPILER_DEP)' mk/build.mk)"
assert_eq "mk/build.mk wires INTERP_COMPILER_DEP (1 def + 7 rules = 7 refs)" "7" "$INTERP_DEP_REFS"
check "TEST_FAST_CORE_TARGETS uses LPT (starts with test_fast_c99_units)" grep -q '^TEST_FAST_CORE_TARGETS = test_fast_c99_units ' mk/test_suites.mk
check "bootstrap.sh --quick reuses stage1 module objects" grep -q 'stage1_\${mod}\.o' bootstrap.sh

echo "=== [PASS] test_quality_gates_parallel: ${PASS}/${TOTAL} checks passed ==="
