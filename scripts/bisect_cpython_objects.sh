#!/usr/bin/env bash
# scripts/bisect_cpython_objects.sh
# Binary-search bisector over CPython 3.12 libpython3.12.a object files (.o)
# to pinpoint the exact Proteus-compiled translation unit responsible for any
# differential test failure or crash in <= ceil(log2(N)) (<= 8) relink steps.
#
# Security controls:
#   - CWE-78: strict whitelist validation on test module names, script paths,
#             library flags, and object names (no eval / shell expansion)
#   - CWE-22: rejects path traversal (`..`) in custom script/object arguments
#   - CWE-400: per-run timeout + isolated temporary workspace cleaned via trap
#
# Usage:
#   scripts/bisect_cpython_objects.sh \
#       --gcc-dir build/cpython312_gcc_tier1 \
#       --pcc-dir build/cpython312_proteus_tier1 \
#       --test test_long [--timeout 60] [--json report.json]
#
#   scripts/bisect_cpython_objects.sh --self-test \
#       [--gcc-dir build/cpython312_gcc_tier1] \
#       [--pcc-dir build/cpython312_proteus_tier1]

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GCC_DIR="$ROOT/build/cpython312_gcc_tier1"
PCC_DIR="$ROOT/build/cpython312_proteus_tier1"
SRC_DIR="$ROOT/build/third_party/Python-3.12.12"
TEST_SPEC=""
TIMEOUT_SEC=60
JSON_OUT=""
SELF_TEST=0
INJECT_OBJ="getversion.o"

usage() {
  cat <<'EOF'
Usage: scripts/bisect_cpython_objects.sh [OPTIONS]
  --gcc-dir <dir>        GCC CPython build directory (default: build/cpython312_gcc_tier1)
  --pcc-dir <dir>        Proteus CPython build directory (default: build/cpython312_proteus_tier1)
  --test <mod|file.py>   Official Lib/test module name (e.g. test_long) or .py script path
  --timeout <sec>        Per-run execution timeout in seconds (default: 60)
  --json <path>          Write structured JSON bisect result to <path>
  --self-test            Run real ELF relink fault-injection self-test (expects <= 8 steps)
  -h, --help             Show this help message
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --gcc-dir)
      [ $# -ge 2 ] || { echo "[FAIL] --gcc-dir requires an argument" >&2; exit 2; }
      GCC_DIR="$2"; shift 2 ;;
    --pcc-dir)
      [ $# -ge 2 ] || { echo "[FAIL] --pcc-dir requires an argument" >&2; exit 2; }
      PCC_DIR="$2"; shift 2 ;;
    --test)
      [ $# -ge 2 ] || { echo "[FAIL] --test requires an argument" >&2; exit 2; }
      TEST_SPEC="$2"; shift 2 ;;
    --timeout)
      [ $# -ge 2 ] || { echo "[FAIL] --timeout requires an argument" >&2; exit 2; }
      TIMEOUT_SEC="$2"; shift 2 ;;
    --json)
      [ $# -ge 2 ] || { echo "[FAIL] --json requires an argument" >&2; exit 2; }
      JSON_OUT="$2"; shift 2 ;;
    --self-test)
      SELF_TEST=1; shift ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "[FAIL] Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

# Validate numeric timeout (CWE-20)
if ! [[ "$TIMEOUT_SEC" =~ ^[0-9]+$ ]] || [ "$TIMEOUT_SEC" -lt 1 ] || [ "$TIMEOUT_SEC" -gt 600 ]; then
  echo "[FAIL] Invalid --timeout (expected 1..600): $TIMEOUT_SEC" >&2
  exit 2
fi

# Resolve relative build dirs against ROOT
case "$GCC_DIR" in /*) ;; *) GCC_DIR="$ROOT/$GCC_DIR" ;; esac
case "$PCC_DIR" in /*) ;; *) PCC_DIR="$ROOT/$PCC_DIR" ;; esac

# Fallback for --self-test when tier1 builds haven't been created yet
if [ "$SELF_TEST" = "1" ] && [ ! -f "$GCC_DIR/libpython3.12.a" ]; then
  if [ -f "$ROOT/build/cpython312_gcc_p4/libpython3.12.a" ] && [ -f "$ROOT/build/cpython312_proteus_p4/libpython3.12.a" ]; then
    GCC_DIR="$ROOT/build/cpython312_gcc_p4"
    PCC_DIR="$ROOT/build/cpython312_proteus_p4"
  elif [ -f "$ROOT/build/cpython312_gcc_p3/libpython3.12.a" ] && [ -f "$ROOT/build/cpython312_proteus/libpython3.12.a" ]; then
    GCC_DIR="$ROOT/build/cpython312_gcc_p3"
    PCC_DIR="$ROOT/build/cpython312_proteus"
  fi
fi

[ -f "$GCC_DIR/libpython3.12.a" ] || { echo "[FAIL] Missing GCC archive: $GCC_DIR/libpython3.12.a" >&2; exit 1; }
[ -f "$PCC_DIR/libpython3.12.a" ] || { echo "[FAIL] Missing Proteus archive: $PCC_DIR/libpython3.12.a" >&2; exit 1; }
[ -f "$GCC_DIR/Programs/python.o" ] || { echo "[FAIL] Missing $GCC_DIR/Programs/python.o" >&2; exit 1; }
[ -f "$PCC_DIR/Programs/python.o" ] || { echo "[FAIL] Missing $PCC_DIR/Programs/python.o" >&2; exit 1; }

TEST_KIND=""
if [ "$SELF_TEST" = "0" ]; then
  [ -n "$TEST_SPEC" ] || { echo "[FAIL] --test is required (unless --self-test is passed)" >&2; exit 2; }
  if [[ "$TEST_SPEC" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    TEST_KIND="module"
  else
    # Validate custom script path (CWE-22 / CWE-78)
    if [[ "$TEST_SPEC" == *".."* ]] || [[ ! "$TEST_SPEC" =~ ^[A-Za-z0-9_./-]+$ ]]; then
      echo "[FAIL] Unsafe --test path rejected (CWE-22/CWE-78): $TEST_SPEC" >&2
      exit 2
    fi
    if [ ! -f "$TEST_SPEC" ]; then
      echo "[FAIL] Test script not found: $TEST_SPEC" >&2
      exit 1
    fi
    TEST_KIND="script"
  fi
else
  TEST_KIND="self-test"
  TEST_SPEC="self-test:$INJECT_OBJ"
fi

TMP_BASE="$ROOT/build/tests/bisect_cpython"
mkdir -p "$TMP_BASE"
TMP="$(mktemp -d "$TMP_BASE/run.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/gcc_objs" "$TMP/pcc_objs" "$TMP/run" "$TMP/test_tmp"

# Symlink build-tree metadata so hybrid binary discovers Lib/ & _sysconfigdata
for meta in pybuilddir.txt build Makefile; do
  if [ -e "$PCC_DIR/$meta" ]; then
    ln -s "$PCC_DIR/$meta" "$TMP/run/$meta"
  elif [ -e "$GCC_DIR/$meta" ]; then
    ln -s "$GCC_DIR/$meta" "$TMP/run/$meta"
  fi
done

# Collect & verify archive member lists (CWE-22 / CWE-78 whitelist)
mapfile -t GCC_MEMBERS < <(ar t "$GCC_DIR/libpython3.12.a")
mapfile -t PCC_MEMBERS < <(ar t "$PCC_DIR/libpython3.12.a")

if [ "${#GCC_MEMBERS[@]}" -ne "${#PCC_MEMBERS[@]}" ]; then
  echo "[FAIL] Archive object count mismatch: gcc=${#GCC_MEMBERS[@]} proteus=${#PCC_MEMBERS[@]}" >&2
  exit 1
fi

for i in "${!GCC_MEMBERS[@]}"; do
  m="${GCC_MEMBERS[$i]}"
  p="${PCC_MEMBERS[$i]}"
  if [ "$m" != "$p" ]; then
    echo "[FAIL] Archive member mismatch at index $i: gcc=$m proteus=$p" >&2
    exit 1
  fi
  if [[ ! "$m" =~ ^[A-Za-z0-9_.-]+\.o$ ]] || [[ "$m" == *".."* ]]; then
    echo "[FAIL] Unsafe archive member name rejected (CWE-22): $m" >&2
    exit 1
  fi
done

# Extract both archives into isolated directories
(cd "$TMP/gcc_objs" && ar x "$GCC_DIR/libpython3.12.a")
(cd "$TMP/pcc_objs" && ar x "$PCC_DIR/libpython3.12.a")

# Check for duplicate member basenames (defensive)
if [ "$(printf '%s\n' "${GCC_MEMBERS[@]}" | sort -u | wc -l)" -ne "${#GCC_MEMBERS[@]}" ]; then
  echo "[FAIL] Duplicate member basenames detected in libpython3.12.a" >&2
  exit 1
fi

# Include Programs/python.o as well so faults in main entrypoint are also bisectable
cp "$GCC_DIR/Programs/python.o" "$TMP/gcc_objs/__main_python.o"
cp "$PCC_DIR/Programs/python.o" "$TMP/pcc_objs/__main_python.o"
ALL_OBJS=("__main_python.o" "${GCC_MEMBERS[@]}")
N="${#ALL_OBJS[@]}"

# Collect safe -l* linker flags from Makefile (always including -ldl -lm)
LINK_LIBS=("-ldl" "-lm")
if [ -f "$PCC_DIR/Makefile" ]; then
  while IFS= read -r tok; do
    if [[ "$tok" =~ ^-l[A-Za-z0-9_+-]+$ ]]; then
      seen=0
      for existing in "${LINK_LIBS[@]}"; do
        [ "$existing" = "$tok" ] && { seen=1; break; }
      done
      [ "$seen" = "0" ] && LINK_LIBS+=("$tok")
    fi
  done < <(
    grep -E '^(LIBS|SYSLIBS|MODULE_[A-Z0-9_]+_LDFLAGS)=' "$PCC_DIR/Makefile" \
      | grep -oE -- '-l[A-Za-z0-9_+-]+' || true
  )
fi

# In --self-test mode, inject a real deterministic fault into one extracted Proteus .o
if [ "$SELF_TEST" = "1" ]; then
  cat > "$TMP/injected_getversion.c" <<'EOF'
unsigned long Py_Version = 0x030c0cf0UL;
void _Py_InitVersion(void) {}
const char *Py_GetVersion(void) {
    return "3.12.12-BISECT-INJECTED-FAULT";
}
EOF
  gcc -O2 -c "$TMP/injected_getversion.c" -o "$TMP/pcc_objs/$INJECT_OBJ"
  cat > "$TMP/selftest_check.py" <<'EOF'
import sys
if "BISECT-INJECTED-FAULT" in sys.version:
    sys.stderr.write("FAULT_TRIGGERED: " + sys.version + "\n")
    sys.exit(42)
sys.exit(0)
EOF
fi

link_hybrid_prefix() {
  # Links objects [0, k) from pcc_objs and [k, N) from gcc_objs
  local k="$1"
  local out="$TMP/run/python_hybrid"
  local obj_args=()
  local idx
  for ((idx = 0; idx < N; idx++)); do
    local name="${ALL_OBJS[$idx]}"
    if [ "$idx" -lt "$k" ]; then
      obj_args+=("$TMP/pcc_objs/$name")
    else
      obj_args+=("$TMP/gcc_objs/$name")
    fi
  done
  gcc -no-pie -Xlinker -export-dynamic -o "$out" "${obj_args[@]}" "${LINK_LIBS[@]}"
}

link_hybrid_single() {
  # Links ONLY object target_idx from pcc_objs and all other N-1 from gcc_objs
  local target_idx="$1"
  local out="$TMP/run/python_hybrid"
  local obj_args=()
  local idx
  for ((idx = 0; idx < N; idx++)); do
    local name="${ALL_OBJS[$idx]}"
    if [ "$idx" -eq "$target_idx" ]; then
      obj_args+=("$TMP/pcc_objs/$name")
    else
      obj_args+=("$TMP/gcc_objs/$name")
    fi
  done
  gcc -no-pie -Xlinker -export-dynamic -o "$out" "${obj_args[@]}" "${LINK_LIBS[@]}"
}

run_test_on_hybrid() {
  local pybin="$TMP/run/python_hybrid"
  local step_tmp="$TMP/test_tmp/step_$$"
  rm -rf "$step_tmp"
  mkdir -p "$step_tmp"
  local rc=0
  case "$TEST_KIND" in
    self-test)
      timeout --kill-after=3 "$TIMEOUT_SEC" "$pybin" -B "$TMP/selftest_check.py" >/dev/null 2>&1 || rc=$?
      ;;
    module)
      timeout --kill-after=3 "$TIMEOUT_SEC" "$pybin" -B -m test -u none --timeout="$TIMEOUT_SEC" --tempdir="$step_tmp" "$TEST_SPEC" >/dev/null 2>&1 || rc=$?
      ;;
    script)
      timeout --kill-after=3 "$TIMEOUT_SEC" "$pybin" -B "$TEST_SPEC" >/dev/null 2>&1 || rc=$?
      ;;
  esac
  rm -rf "$step_tmp"
  return "$rc"
}

resolve_source_path() {
  local obj_base="$1"
  if [ "$obj_base" = "__main_python.o" ]; then
    echo "Programs/python.c"
    return
  fi
  local rel_o
  rel_o="$(cd "$PCC_DIR" && find Objects Python Parser Modules Programs -maxdepth 4 -name "$obj_base" 2>/dev/null | head -n 1 || true)"
  if [ -n "$rel_o" ]; then
    local cand_c="${rel_o%.o}.c"
    if [ -f "$SRC_DIR/$cand_c" ]; then
      echo "$cand_c"
      return
    fi
    local cand_s="${rel_o%.o}.S"
    if [ -f "$SRC_DIR/$cand_s" ]; then
      echo "$cand_s"
      return
    fi
    echo "$rel_o"
    return
  fi
  echo "$obj_base"
}

echo "=== [CPython Object Bisector (Issue #1321)] ==="
echo "  GCC_DIR : $GCC_DIR"
echo "  PCC_DIR : $PCC_DIR"
echo "  Objects : $N (1 main + ${#GCC_MEMBERS[@]} libpython3.12.a)"
echo "  Test    : $TEST_SPEC ($TEST_KIND)"

# Boundary Check 1: all-GCC (k=0) must PASS
link_hybrid_prefix 0
if ! run_test_on_hybrid; then
  echo "[FAIL] Boundary check failed: all-GCC baseline (k=0) FAILED on $TEST_SPEC" >&2
  exit 1
fi
echo "  [BOUNDARY] k=0 (all GCC): PASS"

# Boundary Check 2: all-Proteus (k=N) must FAIL
link_hybrid_prefix "$N"
if run_test_on_hybrid; then
  echo "[FAIL] Boundary check failed: all-Proteus (k=$N) PASSED on $TEST_SPEC (nothing to bisect)" >&2
  exit 1
fi
echo "  [BOUNDARY] k=$N (all Proteus): FAIL"

# Standard binary search: invariant hybrid(lo)=PASS, hybrid(hi)=FAIL
lo=0
hi="$N"
steps=0
while [ $((hi - lo)) -gt 1 ]; do
  mid=$(( (lo + hi) / 2 ))
  steps=$((steps + 1))
  link_hybrid_prefix "$mid"
  if run_test_on_hybrid; then
    echo "  [STEP $steps] k=$mid [$lo..$hi): PASS -> narrow to [$mid..$hi)"
    lo="$mid"
  else
    echo "  [STEP $steps] k=$mid [$lo..$hi): FAIL -> narrow to [$lo..$mid)"
    hi="$mid"
  fi
done

CULPRIT_IDX="$lo"
CULPRIT_OBJ="${ALL_OBJS[$CULPRIT_IDX]}"
CULPRIT_SRC="$(resolve_source_path "$CULPRIT_OBJ")"

# Single-object confirmation check
link_hybrid_single "$CULPRIT_IDX"
SINGLE_CONFIRMED="false"
if ! run_test_on_hybrid; then
  SINGLE_CONFIRMED="true"
fi

echo ""
echo "=== [BISECT RESULT] ==="
echo "  Culprit index    : $CULPRIT_IDX / $N"
echo "  Culprit object   : $CULPRIT_OBJ"
echo "  Source path      : $CULPRIT_SRC"
echo "  Bisect steps     : $steps (theoretical max ceil(log2($N)))"
echo "  Single-TU repro  : $SINGLE_CONFIRMED"
echo "  Repro command    : make -C $PCC_DIR ${CULPRIT_SRC%.c}.o"

if [ -n "$JSON_OUT" ]; then
  mkdir -p "$(dirname "$JSON_OUT")"
  python3 - "$JSON_OUT" "$TEST_SPEC" "$TEST_KIND" "$N" "$steps" "$CULPRIT_IDX" "$CULPRIT_OBJ" "$CULPRIT_SRC" "$SINGLE_CONFIRMED" "$GCC_DIR" "$PCC_DIR" <<'PY'
import json, sys
out, test_spec, test_kind, n, steps, idx, obj, src, single, gdir, pdir = sys.argv[1:]
payload = {
    "test": test_spec,
    "test_kind": test_kind,
    "total_objects": int(n),
    "bisect_steps": int(steps),
    "culprit_index": int(idx),
    "culprit_object": obj,
    "culprit_source": src,
    "confirmed_single_culprit": (single == "true"),
    "gcc_dir": gdir,
    "pcc_dir": pdir,
}
with open(out, "w", encoding="utf-8") as f:
    json.dump(payload, f, indent=2)
    f.write("\n")
PY
fi

if [ "$SELF_TEST" = "1" ]; then
  if [ "$CULPRIT_OBJ" != "$INJECT_OBJ" ]; then
    echo "[FAIL] Self-test expected culprit '$INJECT_OBJ', got '$CULPRIT_OBJ'" >&2
    exit 1
  fi
  if [ "$steps" -gt 8 ]; then
    echo "[FAIL] Self-test expected <= 8 bisect steps, took $steps" >&2
    exit 1
  fi
  if [ "$SINGLE_CONFIRMED" != "true" ]; then
    echo "[FAIL] Self-test expected single-object confirmation = true" >&2
    exit 1
  fi
  echo "[PASS] Self-test converged to '$CULPRIT_OBJ' ($CULPRIT_SRC) in $steps steps (<= 8) with single-TU confirmation!"
fi
