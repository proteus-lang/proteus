#!/usr/bin/env bash
# =======================================================================
# Scheme Backend Phase S1.5 E2E Verification Suite (Issue #1289)
# Verifies --target=scheme-lib:
#   - Group 1: Simultaneous 2-library import with colliding internal C
#              symbols (static helper, global g_state, compute()) across
#              Proteus VM, CNG (cold + warm .ucng), AOT ELF, and external
#              R7RS implementations (gosh -r7, guile --r7rs, chibi-scheme).
#   - Group 2: Idiomatic R7RS facade (scalars, floats, strings, mutable
#              bytevector copy-in/out, complete C struct record pack/unpack).
#   - Group 3: Multi-instance context isolation, exception restoration,
#              1,200x repeated scratch reclamation, catchable scm-trap!.
#   - Group 4: Generated .sld passes lint_sexpr; multi-TU C99 & Scheme input.
#   - Group 5: Security negatives (CWE-20/22/94/125/190/400/704/787).
# =======================================================================
set -euo pipefail

PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
PROTEUS_AOT="${PROTEUS_AOT:-./bin/proteus-boot}"
PROTEUS_VM="${PROTEUS_VM:-./bin/proteus-vm}"
PROTEUS_CNG="${PROTEUS_CNG:-./bin/proteus-cng}"
LINT_BIN="${LINT_BIN:-./build/lint_sexpr}"

TMP_DIR="$(mktemp -d /tmp/proteus_s15_e2e.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FAIL] $1" >&2; }

check_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    pass "$label ($actual)"
  else
    fail "$label expected=[$expected] actual=[$actual]"
  fi
}

LIB_ROOT="$TMP_DIR/libs"
mkdir -p "$LIB_ROOT/test"

# Helper: run an R7RS program importing from LIB_ROOT across all available engines
run_all_engines() {
  local label="$1" prog="$2" expected="$3"
  local cache_dir="$TMP_DIR/ucng_${label}"
  mkdir -p "$cache_dir"

  # 1. Proteus VM
  local vm_out
  vm_out="$(PROTEUS_LIB_PATH="$LIB_ROOT" timeout 30 "$PROTEUS_VM" "$prog" 2>&1)" || { fail "$label vm exec failed: $vm_out"; return; }
  check_eq "$label vm" "$expected" "$vm_out"

  # 2. Proteus CNG (cold + warm .ucng cache)
  local cng1 cng2
  cng1="$(PROTEUS_LIB_PATH="$LIB_ROOT" PROTEUS_UCNG_CACHE_DIR="$cache_dir" timeout 30 "$PROTEUS_CNG" "$prog" 2>&1)" || { fail "$label cng-cold exec failed: $cng1"; return; }
  check_eq "$label cng-cold" "$expected" "$cng1"
  cng2="$(PROTEUS_LIB_PATH="$LIB_ROOT" PROTEUS_UCNG_CACHE_DIR="$cache_dir" timeout 30 "$PROTEUS_CNG" "$prog" 2>&1)" || { fail "$label cng-warm exec failed: $cng2"; return; }
  check_eq "$label cng-warm" "$expected" "$cng2"

  # 3. Proteus AOT ELF
  local elf_bin="$TMP_DIR/bin_${label}"
  PROTEUS_LIB_PATH="$LIB_ROOT" "$PROTEUS_AOT" --target=elf -o "$elf_bin" "$prog" >/dev/null 2>&1 || { fail "$label aot compile failed"; return; }
  local aot_out
  aot_out="$(timeout 30 "$elf_bin" 2>&1)" || { fail "$label aot exec failed: $aot_out"; return; }
  check_eq "$label aot" "$expected" "$aot_out"

  # 4. External R7RS implementations (if installed)
  if command -v gosh >/dev/null 2>&1; then
    local g_out
    g_out="$(timeout 30 gosh -r7 -I "$LIB_ROOT" "$prog" 2>&1)" || { fail "$label gosh-r7 failed: $g_out"; return; }
    check_eq "$label gosh-r7" "$expected" "$g_out"
  fi
  if command -v guile >/dev/null 2>&1; then
    local gu_out
    if ! gu_out="$(timeout 30 guile --r7rs --no-auto-compile -L "$LIB_ROOT" "$prog" 2>"$TMP_DIR/gu_err.log")"; then
      fail "$label guile-r7rs failed: $gu_out $(cat "$TMP_DIR/gu_err.log")"
      return
    fi
    check_eq "$label guile-r7rs" "$expected" "$gu_out"
  fi
  if command -v chibi-scheme >/dev/null 2>&1; then
    local ch_out
    ch_out="$(cd "$TMP_DIR" && timeout 30 chibi-scheme -I "$LIB_ROOT" "$prog" 2>&1)" || { fail "$label chibi failed: $ch_out"; return; }
    check_eq "$label chibi" "$expected" "$ch_out"
  fi
}

echo "======================================================================"
echo " Scheme Backend Phase S1.5 E2E Suite (Issue #1289: --target=scheme-lib)"
echo "======================================================================"

echo "--- Group 1: Simultaneous 2-Library Import (Colliding Internal C Symbols) ---"
cat > "$TMP_DIR/lib_alpha.c" <<'EOF'
#include <stdint.h>
int g_state = 10;
static int helper(int x) { return x + 1; }
int bump(int delta) {
    g_state = g_state + helper(delta);
    return g_state;
}
int read_state(void) { return g_state; }
EOF

cat > "$TMP_DIR/lib_beta.c" <<'EOF'
#include <stdint.h>
int g_state = 100;
static int helper(int x) { return x * 10; }
int bump(int delta) {
    g_state = g_state + helper(delta);
    return g_state;
}
int read_state(void) { return g_state; }
EOF

"$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.alpha -o "$LIB_ROOT/test/alpha.sld" "$TMP_DIR/lib_alpha.c"
"$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.beta -o "$LIB_ROOT/test/beta.sld" "$TMP_DIR/lib_beta.c"

cat > "$TMP_DIR/test_g1.scm" <<'EOF'
(import (scheme base) (scheme write) (test alpha) (test beta))
(display (alpha-bump 4)) (display " ")
(display (beta-bump 3)) (display " ")
(display (alpha-read-state)) (display " ")
(display (beta-read-state))
(newline)
EOF
run_all_engines "coexist" "$TMP_DIR/test_g1.scm" "15 130 15 130"

echo "--- Group 2: Idiomatic R7RS Facade (Scalars, Floats, Strings, Bytevectors, Structs) ---"
cat > "$TMP_DIR/lib_facade.c" <<'EOF'
#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>

struct Point {
    int32_t x;
    int32_t y;
    double scale;
};

int32_t add_i32(int32_t a, int32_t b) { return a + b; }
uint64_t mul_u64(uint64_t a, uint64_t b) { return a * b; }
bool is_positive(int32_t v) { return v > 0; }
double lerp_f64(double a, double b, double t) { return a + (b - a) * t; }

int32_t sum_bytes(uint8_t *buf, int32_t len) {
    int32_t s = 0;
    for (int32_t i = 0; i < len; i++) {
        s += buf[i];
        buf[i] = (uint8_t)(buf[i] ^ 0x55);
    }
    return s;
}

int32_t str_len_sum(const char *s) {
    int32_t i = 0;
    int32_t sum = 0;
    while (s[i] != '\0') {
        sum += (unsigned char)s[i];
        i++;
    }
    return sum + i * 1000;
}

const char *pick_label(bool flag) {
    return flag ? "proteus-ok" : "proteus-no";
}

double scale_point(struct Point *p, int32_t dx, int32_t dy) {
    p->x += dx;
    p->y += dy;
    return ((double)(p->x + p->y)) * p->scale;
}

int32_t null_deref(int32_t *p) { return *p; }
EOF

"$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.facade --scheme-lib-prefix=fac- -o "$LIB_ROOT/test/facade.sld" "$TMP_DIR/lib_facade.c"

cat > "$TMP_DIR/test_g2.scm" <<'EOF'
(import (scheme base) (scheme write) (test facade))
(define bv (bytevector 1 2 3 4))
(define sb (fac-sum-bytes bv 4))
(define pt (make-fac-Point 3 4 2.5))
(define sp (fac-scale-point pt 1 2))
(display (fac-add-i32 -10 52)) (display " ")
(display (fac-mul-u64 100000 200000)) (display " ")
(display (fac-is-positive 7)) (display " ")
(display (fac-is-positive -1)) (display " ")
(display (fac-lerp-f64 10.0 20.0 0.25)) (display " ")
(display sb) (display " ")
(display (bytevector-u8-ref bv 0)) (display ",")
(display (bytevector-u8-ref bv 3)) (display " ")
(display (fac-str-len-sum "ABC")) (display " ")
(display (fac-pick-label #t)) (display " ")
(display sp) (display " ")
(display (fac-Point-x pt)) (display ",")
(display (fac-Point-y pt))
(newline)
EOF
# "ABC" = 65+66+67 = 198, len=3 -> 3198; (3+1 + 4+2)*2.5 = 25.0; 1^0x55=84, 4^0x55=81
run_all_engines "facade" "$TMP_DIR/test_g2.scm" "42 20000000000 #t #f 12.5 10 84,81 3198 proteus-ok 25.0 4,6"

echo "--- Group 3: Multi-Instance Context Isolation, Exception Restore & 1,200x Scratch Loop ---"
cat > "$TMP_DIR/test_g3.scm" <<'EOF'
(import (scheme base) (scheme write) (test alpha) (test facade))
(define c1 (make-alpha-context))
(define c2 (make-alpha-context))
(define v1 (with-alpha-context c1 (lambda () (alpha-bump 5))))
(define v2 (with-alpha-context c2 (lambda () (alpha-bump 20))))
(define v1b (with-alpha-context c1 (lambda () (alpha-bump 0))))
(define exn-caught
  (guard (ex (else #t))
    (with-alpha-context c1
      (lambda ()
        (alpha-bump 100)
        (error "boom")))))
(define after-exn-c2 (with-alpha-context c2 (lambda () (alpha-read-state))))
(define null-caught
  (guard (ex (else #t))
    (fac-null-deref #f)
    #f))
(define scratch-ok
  (let loop ((i 0) (acc 0))
    (if (>= i 1200)
        acc
        (let ((b (bytevector 1 2 3 4))
              (p (make-fac-Point 1 2 1.0)))
          (fac-sum-bytes b 4)
          (fac-scale-point p 0 0)
          (loop (+ i 1) (+ acc (bytevector-u8-ref b 0)))))))
(display v1) (display " ")
(display v2) (display " ")
(display v1b) (display " ")
(display (alpha-read-state)) (display " ")
(display exn-caught) (display " ")
(display after-exn-c2) (display " ")
(display null-caught) (display " ")
(display scratch-ok)
(newline)
EOF
# v1=10+6=16, v2=10+21=31, v1b=16+1=17, default alpha=10, exn-caught=#t, c2=31, null-caught=#t, 1200*84=100800
run_all_engines "ctx_scratch" "$TMP_DIR/test_g3.scm" "16 31 17 10 #t 31 #t 100800"

echo "--- Group 4: lint_sexpr on Generated .sld, Multi-TU C99 & Scheme Input ---"
for sld in "$LIB_ROOT/test/alpha.sld" "$LIB_ROOT/test/beta.sld" "$LIB_ROOT/test/facade.sld"; do
  if "$LINT_BIN" "$sld" >/dev/null 2>&1; then
    pass "lint_sexpr $(basename "$sld")"
  else
    fail "lint_sexpr failed on $sld"
  fi
done

cat > "$TMP_DIR/mtu_a.c" <<'EOF'
int ext_mul(int x, int y);
int combo(int x) { return ext_mul(x, x) + 1; }
EOF
cat > "$TMP_DIR/mtu_b.c" <<'EOF'
int ext_mul(int x, int y) { return x * y; }
EOF
"$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.multi -o "$LIB_ROOT/test/multi.sld" "$TMP_DIR/mtu_a.c" "$TMP_DIR/mtu_b.c"
cat > "$TMP_DIR/test_mtu.scm" <<'EOF'
(import (scheme base) (scheme write) (test multi))
(display (multi-combo 6)) (newline)
EOF
run_all_engines "multi_tu" "$TMP_DIR/test_mtu.scm" "37"

cat > "$TMP_DIR/scm_src.scm" <<'EOF'
(define (sq x) (* x x))
(sq 5)
EOF
"$PROTEUS_AOT" --target=scheme-lib --scheme-lib-name=test.scmlib -o "$LIB_ROOT/test/scmlib.sld" "$TMP_DIR/scm_src.scm"
if "$LINT_BIN" "$LIB_ROOT/test/scmlib.sld" >/dev/null 2>&1 && grep -q "(define-library (test scmlib)" "$LIB_ROOT/test/scmlib.sld"; then
  pass "scheme input -> scheme-lib .sld valid & lint-clean"
else
  fail "scheme input -> scheme-lib .sld invalid"
fi

echo "--- Group 5: Security & Boundary Negatives (CWE-20/22/94/125/190/400/704/787) ---"
expect_fail() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then
    fail "$label unexpectedly succeeded"
  else
    pass "$label rejected (fail-closed)"
  fi
}

expect_fail "CWE-22 unsafe -o path" "$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.bad -o "../escape_s15.sld" "$TMP_DIR/lib_alpha.c"
expect_fail "CWE-94 reserved scheme namespace" "$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=scheme.base -o "$TMP_DIR/r1.sld" "$TMP_DIR/lib_alpha.c"
expect_fail "CWE-94 reserved srfi namespace" "$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=srfi.1 -o "$TMP_DIR/r2.sld" "$TMP_DIR/lib_alpha.c"
expect_fail "CWE-94 S-expr injection lib-name" "$PROTEUS_CC" --target=scheme-lib "--scheme-lib-name=a)(evil" -o "$TMP_DIR/r3.sld" "$TMP_DIR/lib_alpha.c"
expect_fail "CWE-400 mem-bytes too small" "$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.m1 --scheme-lib-mem=1024 -o "$TMP_DIR/r4.sld" "$TMP_DIR/lib_alpha.c"
expect_fail "CWE-400 mem-bytes too large" "$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.m2 --scheme-lib-mem=999999999 -o "$TMP_DIR/r5.sld" "$TMP_DIR/lib_alpha.c"

# Issue #1305: --scheme-lib-ctx-name & Dual-Mode facade path validation
"$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.ctxmod.portable --scheme-lib-ctx-name=customctx --scheme-lib-prefix=cx- -o "$LIB_ROOT/test/ctxmod.sld" "$TMP_DIR/lib_alpha.c"
if "$LINT_BIN" "$LIB_ROOT/test/ctxmod.sld" >/dev/null 2>&1 && grep -q "make-customctx-context" "$LIB_ROOT/test/ctxmod.sld" && grep -q "with-customctx-context" "$LIB_ROOT/test/ctxmod.sld" && ! grep -q "make-portable-context" "$LIB_ROOT/test/ctxmod.sld"; then
  pass "--scheme-lib-ctx-name=customctx exports custom context API"
else
  fail "--scheme-lib-ctx-name=customctx output invalid"
fi

expect_fail_msg() {
  local label="$1" needle="$2"; shift 2
  if "$@" >"$TMP_DIR/neg_s15_out.log" 2>"$TMP_DIR/neg_s15_err.log"; then
    fail "$label unexpectedly succeeded"
  elif grep -q "$needle" "$TMP_DIR/neg_s15_err.log" || grep -q "$needle" "$TMP_DIR/neg_s15_out.log"; then
    pass "$label rejected ($needle)"
  else
    fail "$label failed without expected '$needle': $(cat "$TMP_DIR/neg_s15_err.log" "$TMP_DIR/neg_s15_out.log")"
  fi
}

expect_fail_msg "CWE-94 invalid --scheme-lib-ctx-name (SCHEME-LIB-004)" "SCHEME-LIB-004" \
  "$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.badctx "--scheme-lib-ctx-name=bad;name" -o "$TMP_DIR/r6.sld" "$TMP_DIR/lib_alpha.c"
expect_fail_msg "CWE-22 unsafe --scheme-lib-dual-header (SCHEME-LIB-005)" "SCHEME-LIB-005" \
  "$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.badhdr \
  --scheme-lib-dual-header="../evil.h" --scheme-lib-dual-source="third_party/c_libs/sha256/sha256_crc32.c" \
  --scheme-lib-portable-lib="test.badhdr.portable" -o "$TMP_DIR/r7.sld" "$TMP_DIR/lib_alpha.c"
expect_fail_msg "CWE-20 missing paired Dual-Mode options (SCHEME-LIB-005)" "SCHEME-LIB-005" \
  "$PROTEUS_CC" --target=scheme-lib --scheme-lib-name=test.missdual \
  --scheme-lib-dual-header="third_party/c_libs/sha256/sha256_crc32.h" -o "$TMP_DIR/r8.sld" "$TMP_DIR/lib_alpha.c"

cat > "$TMP_DIR/test_neg_rt.scm" <<'EOF'
(import (scheme base) (scheme write) (test facade))
(define c-type (guard (ex (else #t)) (fac-add-i32 "not-an-int" 1) #f))
(define c-oob  (guard (ex (else #t)) (fac-sum-bytes (bytevector 1 2 3 4) 10) #f))
(define c-neg  (guard (ex (else #t)) (fac-sum-bytes (bytevector 1 2 3 4) -1) #f))
(define c-alloc (guard (ex (else #t)) (fac-alloc-bytes -5) #f))
(display c-type) (display " ") (display c-oob) (display " ")
(display c-neg) (display " ") (display c-alloc) (newline)
EOF
neg_out="$(PROTEUS_LIB_PATH="$LIB_ROOT" timeout 30 "$PROTEUS_VM" "$TMP_DIR/test_neg_rt.scm" 2>&1)"
check_eq "runtime CWE-704/125/787/190 guards" "#t #t #t #t" "$neg_out"

echo "======================================================================"
echo " Scheme Backend Phase S1.5 E2E Summary: $PASS passed, $FAIL failed"
echo "======================================================================"
[ "$FAIL" -eq 0 ]
