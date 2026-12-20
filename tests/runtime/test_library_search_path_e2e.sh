#!/usr/bin/env bash
set -euo pipefail

# End-to-End Verification Suite for Issue #1148:
# - 5-tier search precedence (-I > PROTEUS_LIB_PATH > ./ & ./lib/ > <exe>/../lib/proteus & $PROTEUS_PREFIX/lib/proteus > -A)
# - Absolute-path .sld (include "impl.scm") and legal (include "../../core/...")
# - CWE-22 rejections: root-floor escape (..), leading /, backslash \
# - CWE-400 PROTEUS_LIB_PATH 64-entry cap
# - -X frozen-modules=off|on and PROTEUS_FROZEN_MODULES=0|1 across all 5 interpreter modes + AOT
# - DESTDIR/PREFIX make install out-of-repo smoke test (from /tmp)

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
PROTEUS_BIN="$ROOT_DIR/bin/proteus"
CNG_BIN="$ROOT_DIR/bin/proteus-cng"
VM_BIN="$ROOT_DIR/bin/proteus-vm"
AOT_BIN="$ROOT_DIR/build/proteus-modular"

TMPDIR_BASE="$(mktemp -d /tmp/proteus_test_1148.XXXXXX)"
cleanup() {
  rm -rf "$TMPDIR_BASE"
}
trap cleanup EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

run_expect_eq() {
  local label="$1"
  local expected="$2"
  shift 2
  local out
  out="$("$@" 2>&1 | tail -n 1)" || fail "$label (exit non-zero): $out"
  if [ "$out" != "$expected" ]; then
    fail "$label: expected='$expected' actual='$out'"
  fi
  echo "  [PASS] $label -> $out"
}

run_expect_fail_cwe22() {
  local label="$1"
  shift
  local out rc
  set +e
  out="$("$@" 2>&1)"
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then
    fail "$label: expected non-zero exit (CWE-22), got 0 (out=$out)"
  fi
  if ! echo "$out" | grep -qi "CWE-22\|traversal\|rejected\|invalid include"; then
    fail "$label: expected CWE-22 error message, got: $out"
  fi
  echo "  [PASS] $label -> rejected (rc=$rc)"
}

make_tag_lib() {
  local root="$1"
  local tag="$2"
  mkdir -p "$root/test1148"
  cat > "$root/test1148/prec.sld" <<EOF
(define-library (test1148 prec)
  (export prec-tag)
  (import (scheme base))
  (begin
    (define (prec-tag) "$tag")))
EOF
}

echo "=== [1/6] 5-Tier Search Precedence (-I > PROTEUS_LIB_PATH > CWD > \$PROTEUS_PREFIX/lib/proteus > -A) ==="
T1="$TMPDIR_BASE/t1_I"
T2="$TMPDIR_BASE/t2_env"
T3="$TMPDIR_BASE/t3_cwd"
T4="$TMPDIR_BASE/t4_prefix"
T5="$TMPDIR_BASE/t5_A"
make_tag_lib "$T1" "TIER1_I"
make_tag_lib "$T2" "TIER2_ENV"
make_tag_lib "$T3/lib" "TIER3_CWD"
make_tag_lib "$T4/lib/proteus" "TIER4_PREFIX"
make_tag_lib "$T5" "TIER5_A"

PROG_PREC='(import (scheme base) (scheme write) (test1148 prec)) (display (prec-tag)) (newline)'
for mode_cmd in \
  "$PROTEUS_BIN --mode=tiered" \
  "$PROTEUS_BIN --mode=trace" \
  "$PROTEUS_BIN --mode=eval" \
  "$CNG_BIN" \
  "$VM_BIN"; do
  # shellcheck disable=SC2086
  run_expect_eq "precedence Tier1 -I ($mode_cmd)" "TIER1_I" \
    bash -c "cd '$T3' && PROTEUS_LIB_PATH='$T2' PROTEUS_PREFIX='$T4' $mode_cmd -I '$T1' -A '$T5' -e '$PROG_PREC'"
  # shellcheck disable=SC2086
  run_expect_eq "precedence Tier2 ENV ($mode_cmd)" "TIER2_ENV" \
    bash -c "cd '$T3' && PROTEUS_LIB_PATH='$T2' PROTEUS_PREFIX='$T4' $mode_cmd -A '$T5' -e '$PROG_PREC'"
  # shellcheck disable=SC2086
  run_expect_eq "precedence Tier3 CWD ($mode_cmd)" "TIER3_CWD" \
    bash -c "cd '$T3' && PROTEUS_PREFIX='$T4' $mode_cmd -A '$T5' -e '$PROG_PREC'"
  # shellcheck disable=SC2086
  run_expect_eq "precedence Tier4 PREFIX ($mode_cmd)" "TIER4_PREFIX" \
    bash -c "cd '$TMPDIR_BASE' && PROTEUS_PREFIX='$T4' $mode_cmd -A '$T5' -e '$PROG_PREC'"
  # shellcheck disable=SC2086
  run_expect_eq "precedence Tier5 -A ($mode_cmd)" "TIER5_A" \
    bash -c "cd '$TMPDIR_BASE' && PROTEUS_PREFIX='$TMPDIR_BASE/no_prefix' $mode_cmd -A '$T5' -e '$PROG_PREC'"
done

# AOT precedence verification
cat > "$TMPDIR_BASE/prec_main.scm" <<'EOF'
(import (scheme base) (scheme write) (test1148 prec))
(display (prec-tag))
(newline)
EOF
AOT_PREC_BIN="$TMPDIR_BASE/prec_aot"
PROTEUS_STDLIB="$ROOT_DIR/build/proteus_stdlib.o" \
PROTEUS_STDLIB_GC="$ROOT_DIR/build/proteus_stdlib_gc.o" \
PROTEUS_STDLIB_MACROS="$ROOT_DIR/lib/core/stdlib_macros.scm" \
PROTEUS_LIB_PATH="$T2" PROTEUS_PREFIX="$T4" \
  "$AOT_BIN" -I "$T1" -A "$T5" --target=elf -o "$AOT_PREC_BIN" "$TMPDIR_BASE/prec_main.scm"
run_expect_eq "precedence AOT Tier1 -I" "TIER1_I" "$AOT_PREC_BIN"

PROTEUS_STDLIB="$ROOT_DIR/build/proteus_stdlib.o" \
PROTEUS_STDLIB_GC="$ROOT_DIR/build/proteus_stdlib_gc.o" \
PROTEUS_STDLIB_MACROS="$ROOT_DIR/lib/core/stdlib_macros.scm" \
PROTEUS_LIB_PATH="$T2" PROTEUS_PREFIX="$T4" \
  "$AOT_BIN" -A "$T5" --target=elf -o "$AOT_PREC_BIN" "$TMPDIR_BASE/prec_main.scm"
run_expect_eq "precedence AOT Tier2 ENV" "TIER2_ENV" "$AOT_PREC_BIN"

echo "=== [2/6] Absolute-path .sld (include \"impl.scm\") & legal (include \"../../core/...\") ==="
ABS_ROOT="$TMPDIR_BASE/abs_lib_root"
mkdir -p "$ABS_ROOT/core" "$ABS_ROOT/pkg/sub"
cat > "$ABS_ROOT/core/helper1148.scm" <<'EOF'
(define (core-helper-val) 1000)
EOF
cat > "$ABS_ROOT/pkg/sub/impl1148.scm" <<'EOF'
(define (local-impl-val) 148)
EOF
cat > "$ABS_ROOT/pkg/sub/mod.sld" <<'EOF'
(define-library (pkg sub mod)
  (export combined-val)
  (import (scheme base))
  (include "../../core/helper1148.scm")
  (include "impl1148.scm")
  (begin
    (define (combined-val) (+ (core-helper-val) (local-impl-val)))))
EOF
PROG_ABS='(import (scheme base) (scheme write) (pkg sub mod)) (display (combined-val)) (newline)'
for mode_cmd in \
  "$PROTEUS_BIN --mode=tiered" \
  "$PROTEUS_BIN --mode=trace" \
  "$PROTEUS_BIN --mode=eval" \
  "$CNG_BIN" \
  "$VM_BIN"; do
  # shellcheck disable=SC2086
  run_expect_eq "abs include + legal ../../core ($mode_cmd)" "1148" \
    bash -c "cd /tmp && PROTEUS_LIB_PATH='$ABS_ROOT' $mode_cmd -e '$PROG_ABS'"
done

cat > "$TMPDIR_BASE/abs_main.scm" <<'EOF'
(import (scheme base) (scheme write) (pkg sub mod))
(display (combined-val))
(newline)
EOF
PROTEUS_STDLIB="$ROOT_DIR/build/proteus_stdlib.o" \
PROTEUS_STDLIB_GC="$ROOT_DIR/build/proteus_stdlib_gc.o" \
PROTEUS_STDLIB_MACROS="$ROOT_DIR/lib/core/stdlib_macros.scm" \
  bash -c "cd /tmp && PROTEUS_LIB_PATH='$ABS_ROOT' '$AOT_BIN' --target=elf -o '$TMPDIR_BASE/abs_aot' '$TMPDIR_BASE/abs_main.scm'"
run_expect_eq "abs include + legal ../../core (AOT)" "1148" "$TMPDIR_BASE/abs_aot"

echo "=== [3/6] CWE-22 Rejections (root-floor escape, absolute include, backslash) ==="
EVIL_ROOT="$TMPDIR_BASE/evil_root"
mkdir -p "$EVIL_ROOT/sub"
cat > "$TMPDIR_BASE/outside_secret.scm" <<'EOF'
(define (secret) "LEAKED")
EOF
cat > "$EVIL_ROOT/sub/escape.sld" <<'EOF'
(define-library (sub escape)
  (export secret)
  (import (scheme base))
  (include "../../outside_secret.scm"))
EOF
cat > "$EVIL_ROOT/sub/absinc.sld" <<'EOF'
(define-library (sub absinc)
  (export secret)
  (import (scheme base))
  (include "/etc/passwd"))
EOF
cat > "$EVIL_ROOT/sub/bsinc.sld" <<'EOF'
(define-library (sub bsinc)
  (export secret)
  (import (scheme base))
  (include "sub\\evil.scm"))
EOF

run_expect_fail_cwe22 "CWE-22 root-floor escape (VM)" \
  bash -c "cd /tmp && PROTEUS_LIB_PATH='$EVIL_ROOT' '$VM_BIN' -e '(import (scheme base) (sub escape)) (secret)'"
run_expect_fail_cwe22 "CWE-22 root-floor escape (tiered)" \
  bash -c "cd /tmp && PROTEUS_LIB_PATH='$EVIL_ROOT' '$PROTEUS_BIN' --mode=tiered -e '(import (scheme base) (sub escape)) (secret)'"
run_expect_fail_cwe22 "CWE-22 absolute include (VM)" \
  bash -c "cd /tmp && PROTEUS_LIB_PATH='$EVIL_ROOT' '$VM_BIN' -e '(import (scheme base) (sub absinc)) (secret)'"
run_expect_fail_cwe22 "CWE-22 backslash include (VM)" \
  bash -c "cd /tmp && PROTEUS_LIB_PATH='$EVIL_ROOT' '$VM_BIN' -e '(import (scheme base) (sub bsinc)) (secret)'"

cat > "$TMPDIR_BASE/evil_escape_main.scm" <<'EOF'
(import (scheme base) (sub escape))
(display (secret))
EOF
cat > "$TMPDIR_BASE/evil_abs_main.scm" <<'EOF'
(import (scheme base) (sub absinc))
(display (secret))
EOF
cat > "$TMPDIR_BASE/evil_bs_main.scm" <<'EOF'
(import (scheme base) (sub bsinc))
(display (secret))
EOF
run_expect_fail_cwe22 "CWE-22 root-floor escape (AOT)" \
  env PROTEUS_STDLIB="$ROOT_DIR/build/proteus_stdlib.o" \
      PROTEUS_STDLIB_GC="$ROOT_DIR/build/proteus_stdlib_gc.o" \
      PROTEUS_STDLIB_MACROS="$ROOT_DIR/lib/core/stdlib_macros.scm" \
      PROTEUS_LIB_PATH="$EVIL_ROOT" \
      "$AOT_BIN" --target=elf -o "$TMPDIR_BASE/evil_out1" "$TMPDIR_BASE/evil_escape_main.scm"
run_expect_fail_cwe22 "CWE-22 absolute include (AOT)" \
  env PROTEUS_STDLIB="$ROOT_DIR/build/proteus_stdlib.o" \
      PROTEUS_STDLIB_GC="$ROOT_DIR/build/proteus_stdlib_gc.o" \
      PROTEUS_STDLIB_MACROS="$ROOT_DIR/lib/core/stdlib_macros.scm" \
      PROTEUS_LIB_PATH="$EVIL_ROOT" \
      "$AOT_BIN" --target=elf -o "$TMPDIR_BASE/evil_out2" "$TMPDIR_BASE/evil_abs_main.scm"
run_expect_fail_cwe22 "CWE-22 backslash include (AOT)" \
  env PROTEUS_STDLIB="$ROOT_DIR/build/proteus_stdlib.o" \
      PROTEUS_STDLIB_GC="$ROOT_DIR/build/proteus_stdlib_gc.o" \
      PROTEUS_STDLIB_MACROS="$ROOT_DIR/lib/core/stdlib_macros.scm" \
      PROTEUS_LIB_PATH="$EVIL_ROOT" \
      "$AOT_BIN" --target=elf -o "$TMPDIR_BASE/evil_out3" "$TMPDIR_BASE/evil_bs_main.scm"

echo "=== [4/6] CWE-400 PROTEUS_LIB_PATH 64-entry cap ==="
CAP_DIR="$TMPDIR_BASE/cap64"
make_tag_lib "$CAP_DIR" "CAP_HIT"
DUMMIES_63=""
for i in $(seq 1 63); do
  DUMMIES_63="${DUMMIES_63}:$TMPDIR_BASE/dummy_$i"
done
PATH_64="${DUMMIES_63#:}:$CAP_DIR"
PATH_65="${DUMMIES_63#:}:$TMPDIR_BASE/dummy_64:$CAP_DIR"
run_expect_eq "CWE-400 64th entry allowed" "CAP_HIT" \
  bash -c "cd /tmp && PROTEUS_LIB_PATH='$PATH_64' PROTEUS_PREFIX='$TMPDIR_BASE/no_prefix' '$VM_BIN' -e '$PROG_PREC'"
set +e
cap_out="$(cd /tmp && PROTEUS_LIB_PATH="$PATH_65" PROTEUS_PREFIX="$TMPDIR_BASE/no_prefix" "$VM_BIN" -e "$PROG_PREC" 2>&1)"
cap_rc=$?
set -e
if [ "$cap_rc" -eq 0 ]; then
  fail "CWE-400 65th entry should NOT be searched (got: $cap_out)"
fi
echo "  [PASS] CWE-400 65th entry ignored (rc=$cap_rc)"

echo "=== [5/6] -X frozen-modules=off|on & PROTEUS_FROZEN_MODULES=0|1 ==="
SHADOW_DIR="$TMPDIR_BASE/shadow_srfi"
mkdir -p "$SHADOW_DIR/srfi"
cat > "$SHADOW_DIR/srfi/111.sld" <<'EOF'
(define-library (srfi 111)
  (export box box? unbox set-box!)
  (import (scheme base))
  (begin
    (define (box x) (list 'shadow-1148 x))
    (define (box? x) (and (pair? x) (eq? (car x) 'shadow-1148)))
    (define (unbox b) (cadr b))
    (define (set-box! b v) (set-car! (cdr b) v))))
EOF
PROG_SHADOW='(import (scheme base) (scheme write) (srfi 111)) (display (box 7)) (newline)'
PROG_SHADOW_TAG='(import (scheme base) (scheme write) (srfi 111)) (display (car (box 7))) (newline)'

# Default frozen=on must use built-in box (%box, not shadow-1148)
run_expect_eq "frozen=on default keeps builtin srfi-111" "%box" \
  "$VM_BIN" -I "$SHADOW_DIR" -e "$PROG_SHADOW_TAG"

# All 5 interpreter modes with -X frozen-modules=off
for mode_cmd in \
  "$PROTEUS_BIN --mode=tiered" \
  "$PROTEUS_BIN --mode=trace" \
  "$PROTEUS_BIN --mode=eval" \
  "$CNG_BIN" \
  "$VM_BIN"; do
  # shellcheck disable=SC2086
  run_expect_eq "-X frozen-modules=off ($mode_cmd)" "(shadow-1148 7)" \
    $mode_cmd -I "$SHADOW_DIR" -X frozen-modules=off -e "$PROG_SHADOW"
done

# Env var PROTEUS_FROZEN_MODULES=0 and CLI override -X frozen-modules=on
run_expect_eq "PROTEUS_FROZEN_MODULES=0 loads shadow" "(shadow-1148 7)" \
  env PROTEUS_FROZEN_MODULES=0 "$VM_BIN" -I "$SHADOW_DIR" -e "$PROG_SHADOW"
run_expect_eq "-X frozen-modules=on overrides env=0" "%box" \
  env PROTEUS_FROZEN_MODULES=0 "$VM_BIN" -I "$SHADOW_DIR" -X frozen-modules=on -e "$PROG_SHADOW_TAG"

# Unknown -X option must fail cleanly
set +e
badx_out="$("$VM_BIN" -X unknown-opt=1 -e '42' 2>&1)"
badx_rc=$?
set -e
if [ "$badx_rc" -eq 0 ]; then
  fail "unknown -X option should fail (got: $badx_out)"
fi
echo "  [PASS] unknown -X rejected (rc=$badx_rc)"

# AOT with -X frozen-modules=off
cat > "$TMPDIR_BASE/shadow_main.scm" <<'EOF'
(import (scheme base) (scheme write) (srfi 111))
(display (box 7))
(newline)
EOF
PROTEUS_STDLIB="$ROOT_DIR/build/proteus_stdlib.o" \
PROTEUS_STDLIB_GC="$ROOT_DIR/build/proteus_stdlib_gc.o" \
PROTEUS_STDLIB_MACROS="$ROOT_DIR/lib/core/stdlib_macros.scm" \
  "$AOT_BIN" -I "$SHADOW_DIR" -X frozen-modules=off --target=elf -o "$TMPDIR_BASE/shadow_aot" "$TMPDIR_BASE/shadow_main.scm"
run_expect_eq "AOT -X frozen-modules=off loads shadow" "(shadow-1148 7)" "$TMPDIR_BASE/shadow_aot"

echo "=== [6/6] make install (DESTDIR/PREFIX) out-of-repo smoke test ==="
INST_DIR="$TMPDIR_BASE/inst"
make -C "$ROOT_DIR" --no-print-directory DESTDIR="$INST_DIR" PREFIX="/usr/local" PROTEUS_STATIC_EMBED=0 install >/dev/null
INST_BIN="$INST_DIR/usr/local/bin/proteus"
INST_CNG="$INST_DIR/usr/local/bin/proteus-cng"
INST_VM="$INST_DIR/usr/local/bin/proteus-vm"
test -x "$INST_BIN" || fail "installed proteus missing"
test -L "$INST_CNG" || fail "installed proteus-cng symlink missing"
test -x "$INST_VM" || fail "installed proteus-vm missing"
test -f "$INST_DIR/usr/local/lib/proteus/srfi/160/internal.sld" || fail "installed srfi/160/internal.sld missing"
test -f "$INST_DIR/usr/local/lib/proteus/core/homovector.scm" || fail "installed core/homovector.scm missing"

# Run from /tmp (completely outside the git repo!) testing:
# (1) (srfi 160 u8) -> legal (include "../../core/homovector.scm") under <exe>/../lib/proteus
# (2) (srfi 28) with -X frozen-modules=off -> "lib/" prefix fallback under <exe>/../lib/proteus
for b in "$INST_BIN" "$INST_CNG" "$INST_VM"; do
  run_expect_eq "installed $(basename "$b") from /tmp: (srfi 160 u8)" "20" \
    bash -c "cd /tmp && '$b' -e '(import (scheme base) (scheme write) (srfi 160 u8)) (display (u8vector-ref (u8vector 10 20 30) 1)) (newline)'"
  run_expect_eq "installed $(basename "$b") from /tmp: (srfi 28) lib/ fallback" "ok=42" \
    bash -c "cd /tmp && '$b' -X frozen-modules=off -e '(import (scheme base) (scheme write) (srfi 28)) (display (format \"ok=~a\" 42)) (newline)'"
done

# Verify PROTEUS_STATIC_EMBED=1 makefile parameter is accepted cleanly
make -C "$ROOT_DIR" --no-print-directory DESTDIR="$TMPDIR_BASE/inst_static" PREFIX="/usr/local" PROTEUS_STATIC_EMBED=1 install >/dev/null
test -x "$TMPDIR_BASE/inst_static/usr/local/bin/proteus" || fail "PROTEUS_STATIC_EMBED=1 install failed"
echo "  [PASS] PROTEUS_STATIC_EMBED=1 install parameter accepted"

echo "PASS: test_library_search_path_e2e.sh (all 6 sections)"
