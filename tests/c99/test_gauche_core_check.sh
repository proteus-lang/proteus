#!/usr/bin/env bash
# =======================================================================
# Issue #1242: Gauche 0.9.15 Phase G3 Core 51-Suite Verification Harness
# Verifies Gauche-0.9.15.tgz SHA-256, builds all 91 core TUs with
# bin/proteus-cc, links gosh-proteus + C test binaries against libgc_pic.a,
# and executes ALL 51 `make -C src check` suites (0 skips, fail-closed).
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

GAUCHE_VER="0.9.15"
GAUCHE_SHA256="3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783"
THIRD_PARTY_DIR="$ROOT_DIR/build/third_party"
TARBALL_PATH="$THIRD_PARTY_DIR/Gauche-${GAUCHE_VER}.tgz"
G_TOP_SRC="${GAUCHE_SRC_DIR:-$THIRD_PARTY_DIR/Gauche-${GAUCHE_VER}}"
G_SRC="$G_TOP_SRC/src"
G_GC_SRC="$G_TOP_SRC/gc/include"
G_GCC_DIR="$ROOT_DIR/build/gauche_gcc_min"
G_BLD="$G_GCC_DIR/src"
G_GC_BLD="$G_GCC_DIR/gc/include"

CC_BIN="$ROOT_DIR/bin/proteus-cc"
if [ ! -x "$CC_BIN" ]; then
  echo "ERROR: $CC_BIN not found or not executable; run 'make proteus-cc' first." >&2
  exit 1
fi

echo "========================================================================"
echo " Gauche ${GAUCHE_VER} Phase G3 Core 51-Suite Check Harness (Issue #1242)"
echo "========================================================================"

# -----------------------------------------------------------------------
# 1. Verify Gauche-0.9.15.tgz SHA-256 & Source Tree (CWE-494 / CWE-22)
# -----------------------------------------------------------------------
if [ -f "$TARBALL_PATH" ]; then
  ACTUAL_SHA256="$(sha256sum "$TARBALL_PATH" | awk '{print $1}')"
  if [ "$ACTUAL_SHA256" != "$GAUCHE_SHA256" ]; then
    echo "ERROR: SHA-256 mismatch for $TARBALL_PATH!" >&2
    echo "       Expected: $GAUCHE_SHA256" >&2
    echo "       Actual:   $ACTUAL_SHA256" >&2
    exit 1
  fi
  echo "  [PASS] Verified SHA-256 digest of Gauche-${GAUCHE_VER}.tgz ($ACTUAL_SHA256)"
  if [ ! -f "$G_SRC/vm.c" ]; then
    if tar -tzf "$TARBALL_PATH" | grep -E '(^/|^\.\./|/\.\./|/\.\.$)'; then
      echo "ERROR: Unsafe path entry (CWE-22) detected in $TARBALL_PATH!" >&2
      exit 1
    fi
    tar --no-same-owner -xzf "$TARBALL_PATH" -C "$THIRD_PARTY_DIR"
    echo "  [PASS] Extracted Gauche-${GAUCHE_VER} cleanly (CWE-22 check passed)"
  fi
fi

if [ ! -f "$G_SRC/vm.c" ]; then
  echo "ERROR: Gauche source tree missing at $G_SRC" >&2
  exit 1
fi
if [ ! -f "$G_BLD/libgc_pic.a" ] || [ ! -f "$G_BLD/Makefile" ]; then
  echo "ERROR: GCC baseline build missing at $G_BLD (need libgc_pic.a & configured headers)" >&2
  exit 1
fi

# Ensure out-of-tree build directory has ../test symlink (required by load2.scm & text.scm)
if [ ! -e "$G_GCC_DIR/test" ]; then
  ln -s "$G_TOP_SRC/test" "$G_GCC_DIR/test"
  echo "  [INFO] Linked $G_GCC_DIR/test -> $G_TOP_SRC/test"
fi

# -----------------------------------------------------------------------
# 2. Compile All 91 Core TUs with bin/proteus-cc
# -----------------------------------------------------------------------
G3_OUT="$ROOT_DIR/build/gauche_proteus_g3/src"
mkdir -p "$G3_OUT"

LIBGAUCHE_TUS=(
  box core vm compaux macro connection code class dispatch error execenv prof
  collection boolean char string list hash dws32hash dwsiphash treemap bits
  native port write read vector weak symbol gloc compare regexp signal
  parameter module proc memo mmap net netaddr netdb number bignum load lazy
  repl autoloads system mutex thread threadlocal compile
  libalpha libbool libbox libchar libcode libcmp libdict libeval libexc libfmt
  libio liblazy liblist libmacbase libmacro libmemo libmisc libmod libnative
  libnet libnum libobj libomega libparam libproc librx libsrfis libstr libsym
  libsys libthr libtype libvec
)
EXTRA_TUS=(main test-vmstack test-arith test-extra libextra gauche-config)
ALL_TUS=("${LIBGAUCHE_TUS[@]}" "${EXTRA_TUS[@]}")

REBUILD_GAUCHE_G3="${REBUILD_GAUCHE_G3:-0}"
TIMEOUT_SEC="${GAUCHE_TU_TIMEOUT:-120}"

TO_BUILD=()
BUILD_COMPILE_ALONE=0
for name in "${ALL_TUS[@]}"; do
  obj="$G3_OUT/$name.o"
  if [ "$REBUILD_GAUCHE_G3" = "1" ] || [ ! -s "$obj" ] || [ "$CC_BIN" -nt "$obj" ]; then
    if [ "$name" = "compile" ]; then
      BUILD_COMPILE_ALONE=1
    else
      TO_BUILD+=("$name")
    fi
  fi
done

if [ -z "${JOBS:-}" ]; then
  CPU_JOBS="$(nproc 2>/dev/null || echo 4)"
  if [ -r /proc/meminfo ]; then
    MEM_AVAIL_KB="$(awk '/^MemAvailable:/ {print $2; exit}' /proc/meminfo 2>/dev/null || echo 0)"
    MEM_JOBS=$(( MEM_AVAIL_KB / (1200 * 1024) ))
    [ "$MEM_JOBS" -lt 1 ] && MEM_JOBS=1
    [ "$MEM_JOBS" -lt "$CPU_JOBS" ] && JOBS="$MEM_JOBS" || JOBS="$CPU_JOBS"
  else
    JOBS="$CPU_JOBS"
  fi
fi
[ "$JOBS" -lt 1 ] && JOBS=1
[ "$JOBS" -gt 6 ] && JOBS=6

if [ "${#TO_BUILD[@]}" -gt 0 ] || [ "$BUILD_COMPILE_ALONE" -eq 1 ]; then
  echo "  [INFO] Compiling $(( ${#TO_BUILD[@]} + BUILD_COMPILE_ALONE ))/${#ALL_TUS[@]} Gauche core TUs with proteus-cc (JOBS=$JOBS) ..."
  T_C0="$(date +%s)"
  PIDS=()
  SHARD_LOGS=()
  for ((s = 0; s < JOBS; s++)); do
    SHARD_TUS=()
    for ((i = s; i < ${#TO_BUILD[@]}; i += JOBS)); do
      SHARD_TUS+=("${TO_BUILD[$i]}")
    done
    if [ "${#SHARD_TUS[@]}" -gt 0 ]; then
      SLOG="$G3_OUT/shard_${s}.log"
      SHARD_LOGS+=("$SLOG")
      (
        set -uo pipefail
        for name in "${SHARD_TUS[@]}"; do
          src="$G_SRC/$name.c"
          if [ ! -f "$src" ]; then
            src="$G_BLD/$name.c"
          fi
          out="$G3_OUT/$name.o"
          rm -f "$out"
          extra_flags=()
          if [ "$name" = "vm" ]; then
            extra_flags+=("-Ddispatch_table=vminsn_offsets")
          fi
          if timeout "$TIMEOUT_SEC" "$CC_BIN" -DHAVE_CONFIG_H -DGC_BUILTIN_ATOMIC \
            "${extra_flags[@]}" \
            -I"$G_SRC" -I"$G_BLD" -I"$G_GC_SRC" -I"$G_GC_BLD" \
            -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include \
            -c "$src" -o "$out" && [ -s "$out" ]; then
            echo "PASS $name"
          else
            rc=$?
            echo "FAIL $name (rc=$rc)"
            exit "$rc"
          fi
        done
      ) > "$SLOG" 2>&1 &
      PIDS+=("$!")
    fi
  done

  BUILD_FAIL=0
  for idx in "${!PIDS[@]}"; do
    if ! wait "${PIDS[$idx]}"; then
      echo "ERROR: Gauche G3 compile shard $idx failed:" >&2
      cat "${SHARD_LOGS[$idx]}" >&2 || true
      BUILD_FAIL=1
    fi
  done
  if [ "$BUILD_FAIL" -ne 0 ]; then
    exit 1
  fi

  # compile.c is a giant TU (~5.7 MB .o); build alone with raised stack limit to avoid contention/OOM
  if [ "$BUILD_COMPILE_ALONE" -eq 1 ]; then
    echo "  [INFO] Compiling giant TU compile.c standalone (ulimit -s 8192) ..."
    rm -f "$G3_OUT/compile.o"
    (
      ulimit -s 8192
      timeout "${GAUCHE_COMPILE_TU_TIMEOUT:-180}" "$CC_BIN" -DHAVE_CONFIG_H -DGC_BUILTIN_ATOMIC \
        -I"$G_SRC" -I"$G_BLD" -I"$G_GC_SRC" -I"$G_GC_BLD" \
        -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include \
        -c "$G_SRC/compile.c" -o "$G3_OUT/compile.o"
    )
    test -s "$G3_OUT/compile.o"
    echo "  [PASS] Compiled compile.c ($(stat -c%s "$G3_OUT/compile.o")B)"
  fi

  T_C1="$(date +%s)"
  echo "  [PASS] Compiled $(( ${#TO_BUILD[@]} + BUILD_COMPILE_ALONE )) TUs in $((T_C1 - T_C0))s (total ${#ALL_TUS[@]} objects ready)"
else
  echo "  [INFO] All ${#ALL_TUS[@]} Gauche G3 objects are up-to-date vs $CC_BIN"
fi

# -----------------------------------------------------------------------
# 3. Archive libgauche-static.a & Link gosh-proteus + C Test Binaries
# -----------------------------------------------------------------------
LIB_OBJS=()
for name in "${LIBGAUCHE_TUS[@]}"; do
  LIB_OBJS+=("$G3_OUT/$name.o")
done
rm -f "$G3_OUT/libgauche-static.a"
ar rcsD "$G3_OUT/libgauche-static.a" "${LIB_OBJS[@]}"

LIBS=(-lcrypt -lrt -lm -lpthread -ldl)
cc -rdynamic "$G3_OUT/main.o" "$G3_OUT/libgauche-static.a" "$G_BLD/libgc_pic.a" "${LIBS[@]}" \
  -o "$G3_OUT/gosh-proteus"
cc -rdynamic "$G3_OUT/test-vmstack.o" "$G3_OUT/libgauche-static.a" "$G_BLD/libgc_pic.a" "${LIBS[@]}" \
  -o "$G3_OUT/test-vmstack-proteus"
cc -rdynamic "$G3_OUT/test-arith.o" "$G3_OUT/libgauche-static.a" "$G_BLD/libgc_pic.a" "${LIBS[@]}" \
  -o "$G3_OUT/test-arith-proteus"
cc -rdynamic "$G3_OUT/test-extra.o" "$G3_OUT/libextra.o" "$G3_OUT/libgauche-static.a" "$G_BLD/libgc_pic.a" "${LIBS[@]}" \
  -o "$G3_OUT/test-extra-proteus"

# Place gosh-proteus alongside GCC baseline src/ so -ftest resolves ../lib and ../test identically
cp -f "$G3_OUT/gosh-proteus" "$G_BLD/gosh-proteus"
echo "  [PASS] Linked gosh-proteus ($(stat -c%s "$G3_OUT/gosh-proteus")B), test-vmstack, test-arith, test-extra"

# -----------------------------------------------------------------------
# 4. Run ALL 51 Core Check Suites (0 Skips, Classification Log)
# -----------------------------------------------------------------------
CHECK_LOG="$ROOT_DIR/build/gauche_g3_check.log"
TEST_RECORD="$ROOT_DIR/build/gauche_g3_test.record"
SUITE_LOGDIR="$ROOT_DIR/build/gauche_g3_suite_logs"
rm -rf "$CHECK_LOG" "$TEST_RECORD" "$SUITE_LOGDIR"
mkdir -p "$SUITE_LOGDIR"
: > "$CHECK_LOG"

PASS=0
FAIL=0
CRASH=0
TOTAL=0

run_suite() {
  local label="$1"
  shift
  local out="$SUITE_LOGDIR/$(echo "$label" | tr '/ ()' '____').log"
  TOTAL=$((TOTAL + 1))
  set +e
  (
    cd "$G_BLD"
    GAUCHE_TEST_RECORD_FILE="$TEST_RECORD" top_srcdir="$G_TOP_SRC" timeout 60 "$@"
  ) > "$out" 2>&1
  local rc=$?
  set -e
  {
    echo "=== SUITE [$label] rc=$rc ==="
    cat "$out"
  } >> "$CHECK_LOG"

  if [ "$rc" -ne 0 ]; then
    echo "  [CRASH] rc=$rc : $label"
    tail -n 5 "$out" | sed 's/^/          /'
    CRASH=$((CRASH + 1))
  elif grep -qE '^failed\.|^ERROR:|discrepancies found' "$out"; then
    echo "  [FAIL]  $label"
    grep -E 'failed\.|^ERROR:|discrepancies found' "$out" | head -n 5 | sed 's/^/          /'
    FAIL=$((FAIL + 1))
  else
    PASS=$((PASS + 1))
  fi
}

T_S0="$(date +%s)"
# 1-2. C unit tests
run_suite "test-vmstack" "$G3_OUT/test-vmstack-proteus"
run_suite "test-arith" "$G3_OUT/test-arith-proteus"

# 3-48. All 46 Scheme core suites from test/TESTS
while IFS= read -r tf; do
  [ -z "$tf" ] && continue
  run_suite "$tf" "$G3_OUT/gosh-proteus" -ftest -I"$G_TOP_SRC/test" "$tf"
done < "$G_TOP_SRC/test/TESTS"

# 49. C API extra test
run_suite "capi.scm (test-extra)" "$G3_OUT/test-extra-proteus" "$G_TOP_SRC/test/capi.scm"

# 50-51. symcase.scm (case-sensitive & case-fold)
run_suite "symcase.scm (#f)" "$G3_OUT/gosh-proteus" -ftest -e "(define *case-fold* #f)" "$G_TOP_SRC/test/symcase.scm"
run_suite "symcase.scm (#t)" "$G3_OUT/gosh-proteus" -ftest -fcase-fold -e "(define *case-fold* #t)" "$G_TOP_SRC/test/symcase.scm"
T_S1="$(date +%s)"

echo "------------------------------------------------------------------------"
echo " [SUMMARY] Gauche G3 Core Check: PASS=$PASS/$TOTAL FAIL=$FAIL CRASH=$CRASH SKIP=0 (${T_S1} - ${T_S0} = $((T_S1 - T_S0))s)"
if [ -f "$TEST_RECORD" ]; then
  echo " [RECORD]  $(cat "$TEST_RECORD")"
fi
echo " [LOG]     $CHECK_LOG"
echo "------------------------------------------------------------------------"

if [ "$TOTAL" -ne 51 ]; then
  echo "ERROR: Expected 51 suites, executed $TOTAL!" >&2
  exit 1
fi
if [ "$FAIL" -ne 0 ] || [ "$CRASH" -ne 0 ]; then
  echo "ERROR: Gauche G3 core check failed ($FAIL fail, $CRASH crash)." >&2
  exit 1
fi

# Verify Gauche's own test-summary-check exits 0
(
  cd "$G_BLD"
  GAUCHE_TEST_RECORD_FILE="$TEST_RECORD" \
    "$G3_OUT/gosh-proteus" -ftest -ugauche.test -Etest-summary-check -Eexit
)
echo "  [PASS] test-summary-check exited 0 (51/51 suites, 0 fail, 0 crash, 0 skip)"
