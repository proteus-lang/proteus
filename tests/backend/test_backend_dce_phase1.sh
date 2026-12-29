#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 1 Test Suite (Issue #1308)
# Tests:
#   1. R7RS Scheme (--target=scheme / scheme-high) size reduction & parity
#      across Proteus VM/CNG/AOT and external R7RS (gosh/guile/chibi).
#   2. External library (--target=scheme-lib --dce-output) unused static
#      helper / runtime helper elimination and cross-engine parity.
#   3. Layer A inter-procedural LIR DCE (dead function, unused string,
#      unreachable CFG block) across scheme / c / x86-64 / aarch64.
#   4. Fail-Closed negatives & safety guards:
#      - Function pointer / qsort callback preservation
#      - Static data (reloc ...) target preservation
#      - -c / --shared public symbol preservation (no main)
#      - %inline-asm Fail-Closed full retention
#      - Fixnum overflow / bignum promotion slow-path preservation
# =======================================================================
set -euo pipefail

BOOT="${PROTEUS_BOOT:-./bin/proteus-boot}"
PCC="${PROTEUS_CC:-./bin/proteus-cc}"
PVM="${PROTEUS_VM:-./bin/proteus-vm}"
PCNG="${PROTEUS_CNG:-./bin/proteus-cng}"

TMP_DIR="$(mktemp -d /tmp/proteus_dce_p1.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

ok()   { PASS=$((PASS + 1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FAIL] $1" >&2; }

check_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    ok "$label"
  else
    fail "$label (got='$got' want='$want')"
  fi
}

check_contains() {
  local label="$1" file="$2" pat="$3"
  if grep -qF "$pat" "$file"; then
    ok "$label"
  else
    fail "$label (missing '$pat' in $file)"
  fi
}

check_absent() {
  local label="$1" file="$2" pat="$3"
  if ! grep -qF "$pat" "$file"; then
    ok "$label"
  else
    fail "$label (unexpected '$pat' in $file)"
  fi
}

run_scheme_engines() {
  local label="$1" scm="$2" expected="$3"
  local out_vm
  out_vm="$(PROTEUS_PRINT_RESULT=1 "$PVM" "$scm" 2>/dev/null || true)"
  check_eq "$label (proteus-vm)" "$out_vm" "$expected"

  if command -v gosh >/dev/null 2>&1; then
    local out_gosh
    out_gosh="$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$scm" 2>/dev/null || true)"
    check_eq "$label (gosh -r7)" "$out_gosh" "$expected"
  fi
  if command -v guile >/dev/null 2>&1; then
    local out_guile
    out_guile="$(PROTEUS_PRINT_RESULT=1 guile --r7rs --no-auto-compile "$scm" 2>/dev/null || true)"
    check_eq "$label (guile --r7rs)" "$out_guile" "$expected"
  fi
  if command -v chibi-scheme >/dev/null 2>&1; then
    local out_chibi
    out_chibi="$(cd "$TMP_DIR" && PROTEUS_PRINT_RESULT=1 chibi-scheme "$scm" 2>/dev/null || true)"
    check_eq "$label (chibi-scheme)" "$out_chibi" "$expected"
  fi
}

echo "=== [1/4] R7RS Scheme (--target=scheme / scheme-high) size reduction & parity ==="

cat <<'EOF' > "$TMP_DIR/min_add.scm"
(+ 1 2)
EOF
"$BOOT" --target=scheme "$TMP_DIR/min_add.scm" -o "$TMP_DIR/min_off.scm"
"$BOOT" --target=scheme --dce-output "$TMP_DIR/min_add.scm" -o "$TMP_DIR/min_on.scm"
python3 - "$TMP_DIR/min_off.scm" "$TMP_DIR/min_on.scm" <<'PY'
import sys
off_s = open(sys.argv[1]).read()
on_s  = open(sys.argv[2]).read()
off_rt = off_s.find("(define (scm-init-memory!)")
on_rt  = on_s.find("(define (scm-init-memory!)")
if on_rt < 0:
    on_rt = on_s.find("(define (fn___scheme_entry")
assert off_rt > 0 and on_rt > 0
red = (off_rt - on_rt) * 100.0 / off_rt
print(f"  [INFO] min_add runtime header: {off_rt} B -> {on_rt} B (-{red:.1f}%)")
assert red >= 65.0, f"expected >= 65% runtime header reduction, got {red:.1f}%"
PY
ok "min_add runtime header reduced >= 65%"
run_scheme_engines "min_add dce" "$TMP_DIR/min_on.scm" "3"

cat <<'EOF' > "$TMP_DIR/fib_io.scm"
(define (dead_unused_fn x) (+ (* x 3) 7))
(define (fib n)
  (if (<= n 1)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))
(display "1 + 1 = ")
(display (+ 1 1))
(newline)
(display "fib(10) = ")
(display (fib 10))
(newline)
(fib 10)
EOF

"$BOOT" --allow-extern --target=scheme "$TMP_DIR/fib_io.scm" -o "$TMP_DIR/fib_off.scm"
"$BOOT" --allow-extern --target=scheme --dce-output "$TMP_DIR/fib_io.scm" -o "$TMP_DIR/fib_on.scm"
python3 - "$TMP_DIR/fib_off.scm" "$TMP_DIR/fib_on.scm" <<'PY'
import sys
off_s = open(sys.argv[1]).read()
on_s  = open(sys.argv[2]).read()
off_rt = off_s.find("(define s_")
on_rt  = on_s.find("(define s_")
rt_red = (off_rt - on_rt) * 100.0 / off_rt
tot_red = (len(off_s) - len(on_s)) * 100.0 / len(off_s)
print(f"  [INFO] fib_io runtime header: {off_rt} B -> {on_rt} B (-{rt_red:.1f}%), total: {len(off_s)} B -> {len(on_s)} B (-{tot_red:.1f}%)")
assert rt_red >= 25.0, f"expected >= 25% runtime header reduction on fib_io, got {rt_red:.1f}%"
assert len(on_s) < len(off_s), f"expected total reduction, got {len(on_s)} >= {len(off_s)}"
PY
ok "fib_io total size reduced substantially"

for dead_helper in scm-idiv64 scm-irem64 scm-udiv64 scm-urem64 scm-load-s16 scm-load-s8 scm-store-u16! scm-alloc! scm-c-puts scm-c-putchar scm-proteus-write-char scm-proteus-write-string scm-proteus-write-u8; do
  check_absent "fib_io drops unused $dead_helper" "$TMP_DIR/fib_on.scm" "(define ($dead_helper "
done
check_contains "fib_io OFF had dead_unused_fn" "$TMP_DIR/fib_off.scm" "fn_proteus_fn_dead_unused_fn"
check_absent   "fib_io ON drops dead_unused_fn" "$TMP_DIR/fib_on.scm" "fn_proteus_fn_dead_unused_fn"
expected_fib=$'1 + 1 = 2\nfib(10) = 55\n55'
run_scheme_engines "fib_io dce" "$TMP_DIR/fib_on.scm" "$expected_fib"

cat <<'EOF' > "$TMP_DIR/fib_pure.scm"
(define (dead_pure_fn x) (* x 9))
(define (fib n)
  (if (<= n 1)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF
"$BOOT" --target=scheme-high "$TMP_DIR/fib_pure.scm" -o "$TMP_DIR/fib_hi_off.scm"
"$BOOT" --target=scheme-high --dce-output "$TMP_DIR/fib_pure.scm" -o "$TMP_DIR/fib_hi_on.scm"
off_hi=$(wc -c < "$TMP_DIR/fib_hi_off.scm")
on_hi=$(wc -c < "$TMP_DIR/fib_hi_on.scm")
echo "  [INFO] fib_pure scheme-high: ${off_hi} B -> ${on_hi} B"
if [ "$on_hi" -lt "$off_hi" ]; then ok "scheme-high output shrunk"; else fail "scheme-high did not shrink ($on_hi >= $off_hi)"; fi
check_absent "scheme-high ON drops dead_pure_fn" "$TMP_DIR/fib_hi_on.scm" "fn_proteus_fn_dead_pure_fn"
run_scheme_engines "fib_pure scheme-high dce" "$TMP_DIR/fib_hi_on.scm" "55"

echo "=== [2/4] External library (--target=scheme-lib --dce-output) ==="
cat <<'EOF' > "$TMP_DIR/mylib.c"
#include <stdint.h>
static const char *unused_msg = "NEVER_USED_LIB_STRING";
static int32_t unused_static_helper(int32_t x) {
    return x * 13 + (int32_t)unused_msg[0];
}
int32_t lib_add_mul(int32_t a, int32_t b) {
    return a * 10 + b;
}
EOF
"$PCC" --target=scheme-lib --scheme-lib-name=test.dce_mylib --scheme-lib-prefix=mylib- "$TMP_DIR/mylib.c" -o "$TMP_DIR/mylib_off.sld"
"$PCC" --target=scheme-lib --dce-output --scheme-lib-name=test.dce_mylib --scheme-lib-prefix=mylib- "$TMP_DIR/mylib.c" -o "$TMP_DIR/mylib_on.sld"
off_lib=$(wc -c < "$TMP_DIR/mylib_off.sld")
on_lib=$(wc -c < "$TMP_DIR/mylib_on.sld")
echo "  [INFO] scheme-lib: ${off_lib} B -> ${on_lib} B"
if [ "$on_lib" -lt "$off_lib" ]; then ok "scheme-lib output shrunk"; else fail "scheme-lib did not shrink ($on_lib >= $off_lib)"; fi
check_contains "scheme-lib OFF had unused_static_helper" "$TMP_DIR/mylib_off.sld" "fn_unused_static_helper"
check_absent   "scheme-lib ON drops unused_static_helper" "$TMP_DIR/mylib_on.sld" "fn_unused_static_helper"
check_absent   "scheme-lib ON drops scm-idiv64" "$TMP_DIR/mylib_on.sld" "(define (scm-idiv64 "
mkdir -p "$TMP_DIR/libpath/test"
cp "$TMP_DIR/mylib_on.sld" "$TMP_DIR/libpath/test/dce_mylib.sld"
cat <<'EOF' > "$TMP_DIR/use_mylib.scm"
(import (scheme base) (scheme write) (test dce_mylib))
(display (mylib-lib-add-mul 4 2))
(newline)
EOF
out_lib_vm="$(PROTEUS_LIB_PATH="$TMP_DIR/libpath" "$PVM" "$TMP_DIR/use_mylib.scm" 2>/dev/null | tail -n1 || true)"
check_eq "scheme-lib dce (proteus-vm)" "$out_lib_vm" "42"
out_lib_cng="$(PROTEUS_LIB_PATH="$TMP_DIR/libpath" PROTEUS_UCNG_CACHE_DIR="$TMP_DIR/ucng" "$PCNG" "$TMP_DIR/use_mylib.scm" 2>/dev/null | tail -n1 || true)"
check_eq "scheme-lib dce (proteus-cng)" "$out_lib_cng" "42"
if command -v gosh >/dev/null 2>&1; then
  out_lib_gosh="$(gosh -r7 -I "$TMP_DIR/libpath" "$TMP_DIR/use_mylib.scm" 2>/dev/null || true)"
  check_eq "scheme-lib dce (gosh -r7)" "$out_lib_gosh" "42"
fi
if command -v guile >/dev/null 2>&1; then
  out_lib_guile="$(guile --r7rs --no-auto-compile -L "$TMP_DIR/libpath" "$TMP_DIR/use_mylib.scm" 2>/dev/null || true)"
  check_eq "scheme-lib dce (guile --r7rs)" "$out_lib_guile" "42"
fi
if command -v chibi-scheme >/dev/null 2>&1; then
  out_lib_chibi="$(cd "$TMP_DIR" && chibi-scheme -I "$TMP_DIR/libpath" "$TMP_DIR/use_mylib.scm" 2>/dev/null || true)"
  check_eq "scheme-lib dce (chibi-scheme)" "$out_lib_chibi" "42"
fi

echo "=== [3/4] Layer A LIR DCE across backends (scheme / c / x86-64 / aarch64) ==="
cat <<'EOF' > "$TMP_DIR/dead_multi.c"
#include <stdio.h>
static const char *dead_str = "NEVER_REFERENCED_STR";
static int dead_fn(int x) { return x * 17 + (int)dead_str[0]; }
int main(void) {
    return 42;
}
EOF
# Also verify Phase A1 intra-function unreachable CFG block elimination on raw LIR
cat <<'EOF' > "$TMP_DIR/dead_blk.lir"
(%lir-program
  (strings ((.L_dead_str "DEAD_LIR_STR")))
  (stackmaps ())
  (%lir-functions
    (%lir-function dead_lir_fn (params ()) (frame-size 0)
      (body (%mov %ret 99) (%return)))
    (%lir-function live_lir_fn (params ()) (frame-size 0)
      (body
        (%mov %ret 42)
        (%return)
        (%label .L_unreachable_blk)
        (%direct-call dead_lir_fn 0)
        (%return))))
  (%lir-main (frame-size 0)
    (body
      (%direct-call live_lir_fn 0)
      (%return))))
EOF
for tgt in scheme c x86-64 aarch64; do
  if [ "$tgt" = "x86-64" ] || [ "$tgt" = "aarch64" ]; then
    "$BOOT" --target="$tgt" "$TMP_DIR/dead_blk.lir" -o "$TMP_DIR/dm_${tgt}_off.s"
    "$BOOT" --target="$tgt" --dce-output "$TMP_DIR/dead_blk.lir" -o "$TMP_DIR/dm_${tgt}_on.s"
    check_contains "LIR DCE $tgt OFF had dead_lir_fn" "$TMP_DIR/dm_${tgt}_off.s" "dead_lir_fn"
    check_absent   "LIR DCE $tgt ON drops dead_lir_fn" "$TMP_DIR/dm_${tgt}_on.s" "dead_lir_fn"
    check_absent   "LIR DCE $tgt ON drops L_unreachable_blk" "$TMP_DIR/dm_${tgt}_on.s" "unreachable_blk"
  elif [ "$tgt" = "c" ]; then
    "$PCC" -S --target=c "$TMP_DIR/dead_multi.c" -o "$TMP_DIR/dm_c_off.c"
    "$PCC" -S --target=c --dce-output "$TMP_DIR/dead_multi.c" -o "$TMP_DIR/dm_c_on.c"
    check_contains "LIR DCE c OFF had dead_fn" "$TMP_DIR/dm_c_off.c" "dead_fn"
    check_absent   "LIR DCE c ON drops dead_fn" "$TMP_DIR/dm_c_on.c" "dead_fn"
  else
    "$PCC" --target=scheme "$TMP_DIR/dead_multi.c" -o "$TMP_DIR/dm_scm_off.scm"
    "$PCC" --target=scheme --dce-output "$TMP_DIR/dead_multi.c" -o "$TMP_DIR/dm_scm_on.scm"
    check_contains "LIR DCE scheme OFF had dead_fn" "$TMP_DIR/dm_scm_off.scm" "fn_dead_fn"
    check_absent   "LIR DCE scheme ON drops dead_fn" "$TMP_DIR/dm_scm_on.scm" "fn_dead_fn"
    check_contains "LIR DCE scheme ON keeps live_main" "$TMP_DIR/dm_scm_on.scm" "fn_main"
  fi
done
# Verify compiled C executable runs with exit code 42
"$PCC" --dce-output -o "$TMP_DIR/dead_multi_bin" "$TMP_DIR/dead_multi.c"
set +e; "$TMP_DIR/dead_multi_bin"; rc=$?; set -e
check_eq "dead_multi native --dce-output exit 42" "$rc" "42"

"$BOOT" --target=scheme "$TMP_DIR/dead_blk.lir" -o "$TMP_DIR/db_off.scm"
"$BOOT" --target=scheme --dce-output "$TMP_DIR/dead_blk.lir" -o "$TMP_DIR/db_on.scm"
check_contains "LIR CFG OFF had L_unreachable_blk" "$TMP_DIR/db_off.scm" "unreachable_blk"
check_absent   "LIR CFG ON drops L_unreachable_blk" "$TMP_DIR/db_on.scm" "unreachable_blk"
check_absent   "LIR CFG ON transitively drops dead_lir_fn" "$TMP_DIR/db_on.scm" "fn_dead_lir_fn"
check_absent   "LIR CFG ON drops unused L_dead_str" "$TMP_DIR/db_on.scm" "L_dead_str"

echo "=== [4/4] Fail-Closed negative & boundary tests ==="
# 4a. Function pointer / qsort comparator callback preserved
cat <<'EOF' > "$TMP_DIR/qsort_cb.c"
#include <stdlib.h>
static int cmp_int(const void *a, const void *b) {
    int x = *(const int *)a;
    int y = *(const int *)b;
    return (x > y) - (x < y);
}
int main(void) {
    int arr[4] = {40, 10, 30, 20};
    qsort(arr, 4, sizeof(int), cmp_int);
    return arr[0];
}
EOF
"$PCC" --dce-output -o "$TMP_DIR/qsort_cb_bin" "$TMP_DIR/qsort_cb.c"
set +e; "$TMP_DIR/qsort_cb_bin"; rc=$?; set -e
check_eq "qsort callback preserved (--dce-output)" "$rc" "10"

# 4b. Static data (reloc ...) table referencing function & string
cat <<'EOF' > "$TMP_DIR/reloc_tbl.c"
typedef int (*fn_t)(void);
static int target_42(void) { return 42; }
static const char *tbl_msg = "RELOC_OK";
static const fn_t fns[1] = { target_42 };
static const char *msgs[1] = { "RELOC_OK" };
int main(void) {
    return (msgs[0][0] == 'R') ? fns[0]() : 1;
}
EOF
"$PCC" --dce-output -o "$TMP_DIR/reloc_tbl_bin" "$TMP_DIR/reloc_tbl.c"
set +e; "$TMP_DIR/reloc_tbl_bin"; rc=$?; set -e
check_eq "static reloc table target preserved (--dce-output)" "$rc" "42"

# 4c. Separate compilation (-c) and shared library (--shared) preserve public symbols without main
cat <<'EOF' > "$TMP_DIR/pub_only.c"
int public_api_fn(int x) { return x + 7; }
EOF
"$PCC" -c --dce-output "$TMP_DIR/pub_only.c" -o "$TMP_DIR/pub_only.o"
if nm "$TMP_DIR/pub_only.o" | grep -q " T public_api_fn"; then
  ok "-c --dce-output preserves public_api_fn"
else
  fail "-c --dce-output dropped public_api_fn"
fi
"$PCC" -fPIC -shared --dce-output "$TMP_DIR/pub_only.c" -o "$TMP_DIR/libpub.so"
if nm -D "$TMP_DIR/libpub.so" | grep -q " T public_api_fn"; then
  ok "--shared --dce-output preserves public_api_fn"
else
  fail "--shared --dce-output dropped public_api_fn"
fi

# 4d. %inline-asm triggers Fail-Closed retention in Layer A
cat <<'EOF' > "$TMP_DIR/with_asm.c"
static int asm_dead_keep(void) { return 33; }
int main(void) {
    int x = 0;
    __asm__ volatile ("mov $42, %0" : "=r"(x));
    return x;
}
EOF
"$PCC" -S --target=c --dce-output "$TMP_DIR/with_asm.c" -o "$TMP_DIR/with_asm.c.out"
check_contains "%inline-asm Fail-Closed keeps asm_dead_keep" "$TMP_DIR/with_asm.c.out" "asm_dead_keep"

# 4e. Fixnum overflow / bignum promotion slow-path preserved
cat <<'EOF' > "$TMP_DIR/ovf_check.scm"
(+ 4611686018427387903 1)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/ovf_check.scm" -o "$TMP_DIR/ovf_on.scm"
check_contains "overflow slow-path preserved in Scheme DCE" "$TMP_DIR/ovf_on.scm" "_slow_"

echo "Summary: PASS=$PASS FAIL=$FAIL"
if [ "$FAIL" -ne 0 ]; then
  exit 1
fi
echo "PASS: test_backend_dce_phase1"
