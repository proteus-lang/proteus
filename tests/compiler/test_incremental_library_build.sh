#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR"

COMPILER="${PROTEUS_COMPILER:-$ROOT_DIR/build/proteus-modular}"
PROTEUS_BIN="${PROTEUS_BIN:-$ROOT_DIR/bin/proteus}"

if [ ! -x "$COMPILER" ]; then
  echo "ERROR: compiler not found: $COMPILER" >&2
  exit 1
fi
if [ ! -x "$PROTEUS_BIN" ]; then
  echo "ERROR: proteus binary not found: $PROTEUS_BIN" >&2
  exit 1
fi

TMP="$(mktemp -d /tmp/proteus_incr_1146.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

CACHE="$TMP/cache"
PROJ="$TMP/proj"
mkdir -p "$PROJ/my"

echo "=== [test_incremental_library_build] Diamond DAG & Incremental Build Suite (#1146) ==="

# Include helper for (my lib-a)
cat > "$PROJ/my/lib_a_consts.scm" <<'EOF'
(define base-offset 10)
EOF

# Library A: value export (renamed), private helper used by exported macro,
# record type, mutable init state, and (include ...)
cat > "$PROJ/my/lib-a.sld" <<'EOF'
(define-library (my lib-a)
  (export
    (rename a-compute compute-a)
    a-inc-macro
    make-pt pt? pt-x pt-y
    a-init-log
    record-init!)
  (import (scheme base))
  (include "lib_a_consts.scm")
  (begin
    (define *init-log* (make-vector 1 '()))
    (define (record-init! tag)
      (vector-set! *init-log* 0 (cons tag (vector-ref *init-log* 0))))
    (define (a-init-log)
      (reverse (vector-ref *init-log* 0)))
    (record-init! 'a)
    (define (private-add x y) (+ x y))
    (define (a-compute x) (private-add x base-offset))
    (define-syntax a-inc-macro
      (syntax-rules ()
        ((_ v) (+ v 1))))
    (define-record-type <pt>
      (make-pt x y)
      pt?
      (x pt-x)
      (y pt-y))))
EOF

# Library B: depends on (my lib-a) using prefix + rename
cat > "$PROJ/my/lib-b.sld" <<'EOF'
(define-library (my lib-b)
  (export b-val)
  (import (scheme base)
          (only (my lib-a) compute-a a-inc-macro make-pt pt-x pt-y record-init!))
  (begin
    (record-init! 'b)
    (define (b-val n)
      (let ((p (make-pt (compute-a n) (a-inc-macro n))))
        (+ (pt-x p) (pt-y p))))))
EOF

# Library C: depends on (my lib-a) using prefix
cat > "$PROJ/my/lib-c.sld" <<'EOF'
(define-library (my lib-c)
  (export c-val)
  (import (scheme base)
          (prefix (my lib-a) a:))
  (begin
    (a:record-init! 'c)
    (define (c-val n)
      (* (a:compute-a n) 2))))
EOF

# Main app: imports B, C, and A (diamond DAG)
cat > "$PROJ/app.scm" <<'EOF'
(import (scheme base)
        (scheme write)
        (my lib-a)
        (my lib-b)
        (my lib-c))

(display "B=") (display (b-val 5))
(display " C=") (display (c-val 5))
(display " M=") (display (a-inc-macro 41))
(display " PT=") (display (pt? (make-pt 1 2)))
(display " INIT=") (display (a-init-log))
(newline)
EOF

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" != "$actual" ]; then
    echo "FAIL: $label" >&2
    echo "  expected: $expected" >&2
    echo "  actual:   $actual" >&2
    exit 1
  fi
  echo "  [PASS] $label"
}

assert_contains() {
  local label="$1" needle="$2" haystack="$3"
  if ! printf '%s' "$haystack" | grep -qF "$needle"; then
    echo "FAIL: $label (missing '$needle')" >&2
    echo "  output: $haystack" >&2
    exit 1
  fi
  echo "  [PASS] $label"
}

# 1. Monolithic baseline vs incremental cold build parity
"$COMPILER" --target=elf --no-incremental -I "$PROJ" -o "$TMP/app_mono" "$PROJ/app.scm"
OUT_MONO="$("$TMP/app_mono")"

ERR1="$("$COMPILER" --target=elf --incremental --cache-dir "$CACHE" --build-stats -I "$PROJ" -o "$TMP/app_incr" "$PROJ/app.scm" 2>&1)"
OUT_INCR="$("$TMP/app_incr")"

assert_eq "1.1 mono == incremental output" "$OUT_MONO" "$OUT_INCR"
assert_eq "1.2 expected computed values" "B=21 C=30 M=42 PT=#t INIT=(a b c)" "$OUT_INCR"
assert_contains "1.3 cold stats (libs=3 compiled=3 cached=0)" "[incremental] libs=3 compiled=3 cached=0 early-cutoff=0" "$ERR1"

# 1b. Unified `proteus build` subcommand uses incremental by default
CACHE_CLI="$TMP/cache_cli"
ERR_CLI="$("$PROTEUS_BIN" build --cache-dir "$CACHE_CLI" --build-stats -I "$PROJ" -o "$TMP/app_cli" "$PROJ/app.scm" 2>&1)"
OUT_CLI="$("$TMP/app_cli")"
assert_eq "1.4 proteus build output parity" "$OUT_MONO" "$OUT_CLI"
assert_contains "1.5 proteus build default incremental" "[incremental] libs=3 compiled=3 cached=0 early-cutoff=0" "$ERR_CLI"

# 2. Warm cache hit (0 recompiles)
ERR2="$("$COMPILER" --target=elf --incremental --cache-dir "$CACHE" --build-stats -I "$PROJ" -o "$TMP/app_incr2" "$PROJ/app.scm" 2>&1)"
OUT_INCR2="$("$TMP/app_incr2")"
assert_eq "2.1 warm cache output" "$OUT_MONO" "$OUT_INCR2"
assert_contains "2.2 warm cache stats (compiled=0 cached=3)" "[incremental] libs=3 compiled=0 cached=3 early-cutoff=0" "$ERR2"

# 3. Body-only edit in (my lib-a) -> Early Cutoff (only lib-a recompiles!)
sed -i 's/(private-add x base-offset)/(private-add (+ x 100) base-offset)/' "$PROJ/my/lib-a.sld"
ERR3="$("$COMPILER" --target=elf --incremental --cache-dir "$CACHE" --build-stats -I "$PROJ" -o "$TMP/app_incr3" "$PROJ/app.scm" 2>&1)"
OUT_INCR3="$("$TMP/app_incr3")"
assert_eq "3.1 body-only edit updated output" "B=121 C=230 M=42 PT=#t INIT=(a b c)" "$OUT_INCR3"
assert_contains "3.2 early cutoff stats (compiled=1 cached=2 early-cutoff=2)" "[incremental] libs=3 compiled=1 cached=2 early-cutoff=2" "$ERR3"

# 4. Included helper file change invalidates (my lib-a) with Early Cutoff on downstream
sed -i 's/(define base-offset 10)/(define base-offset 20)/' "$PROJ/my/lib_a_consts.scm"
ERR4="$("$COMPILER" --target=elf --incremental --cache-dir "$CACHE" --build-stats -I "$PROJ" -o "$TMP/app_incr4" "$PROJ/app.scm" 2>&1)"
OUT_INCR4="$("$TMP/app_incr4")"
assert_eq "4.1 include change updated output" "B=131 C=250 M=42 PT=#t INIT=(a b c)" "$OUT_INCR4"
assert_contains "4.2 include change rebuilds lib-a only" "[incremental] libs=3 compiled=1 cached=2 early-cutoff=2" "$ERR4"

# 5. Exported macro change in (my lib-a) invalidates downstream lib-b & lib-c
sed -i 's/((_ v) (+ v 1))/((_ v) (+ v 2))/' "$PROJ/my/lib-a.sld"
ERR5="$("$COMPILER" --target=elf --incremental --cache-dir "$CACHE" --build-stats -I "$PROJ" -o "$TMP/app_incr5" "$PROJ/app.scm" 2>&1)"
OUT_INCR5="$("$TMP/app_incr5")"
assert_eq "5.1 macro change updated output" "B=132 C=250 M=43 PT=#t INIT=(a b c)" "$OUT_INCR5"
assert_contains "5.2 macro change cascades (compiled=3 cached=0)" "[incremental] libs=3 compiled=3 cached=0 early-cutoff=0" "$ERR5"

# 6. Cache corruption auto-recovery (corrupt .o and .sbi)
OBJ_A="$(ls "$CACHE"/*lib-a*.o | head -n 1)"
SBI_A="$(ls "$CACHE"/*lib-a*.sbi | head -n 1)"
printf 'CORRUPT!' >> "$OBJ_A"
ERR6A="$("$COMPILER" --target=elf --incremental --cache-dir "$CACHE" --build-stats -I "$PROJ" -o "$TMP/app_incr6a" "$PROJ/app.scm" 2>&1)"
OUT_INCR6A="$("$TMP/app_incr6a")"
assert_eq "6.1 corrupted .o auto-recovered" "B=132 C=250 M=43 PT=#t INIT=(a b c)" "$OUT_INCR6A"
assert_contains "6.2 corrupted .o triggers rebuild" "compiled=1" "$ERR6A"

printf 'BAD' > "$SBI_A"
ERR6B="$("$COMPILER" --target=elf --incremental --cache-dir "$CACHE" --build-stats -I "$PROJ" -o "$TMP/app_incr6b" "$PROJ/app.scm" 2>&1)"
OUT_INCR6B="$("$TMP/app_incr6b")"
assert_eq "6.3 corrupted .sbi auto-recovered" "B=132 C=250 M=43 PT=#t INIT=(a b c)" "$OUT_INCR6B"
assert_contains "6.4 corrupted .sbi triggers rebuild" "compiled=1" "$ERR6B"

# 7. Circular import rejection (R7RS §5.6.1)
CYC="$TMP/cyc"
mkdir -p "$CYC/cyc"
cat > "$CYC/cyc/x.sld" <<'EOF'
(define-library (cyc x)
  (export fx)
  (import (scheme base) (cyc y))
  (begin (define (fx n) (fy n))))
EOF
cat > "$CYC/cyc/y.sld" <<'EOF'
(define-library (cyc y)
  (export fy)
  (import (scheme base) (cyc x))
  (begin (define (fy n) (fx n))))
EOF
cat > "$CYC/main.scm" <<'EOF'
(import (scheme base) (cyc x))
(fx 1)
EOF
if CYC_ERR="$("$COMPILER" --target=elf --incremental --cache-dir "$TMP/cyc_cache" -I "$CYC" -o "$TMP/cyc_bin" "$CYC/main.scm" 2>&1)"; then
  echo "FAIL: 7.1 circular import should have failed" >&2
  exit 1
fi
assert_contains "7.1 circular import diagnostic" "[R7RS §5.6.1] circular library import detected" "$CYC_ERR"

# 8. CWE-22 unsafe --cache-dir rejection
if "$COMPILER" --target=elf --incremental --cache-dir "$TMP/../../escape_1146" -I "$PROJ" -o "$TMP/bad_bin" "$PROJ/app.scm" >/dev/null 2>&1; then
  echo "FAIL: 8.1 unsafe --cache-dir should have been rejected (CWE-22)" >&2
  exit 1
fi
echo "  [PASS] 8.1 unsafe --cache-dir rejected (CWE-22)"

# 9. Zero external user libraries: no cache dir created, runs cleanly
ZERO_CACHE="$TMP/zero_cache_must_not_exist"
cat > "$TMP/simple.scm" <<'EOF'
(import (scheme base) (scheme write))
(display (+ 40 2))
(newline)
EOF
"$COMPILER" --target=elf --incremental --cache-dir "$ZERO_CACHE" -o "$TMP/simple_bin" "$TMP/simple.scm"
OUT_SIMPLE="$("$TMP/simple_bin")"
assert_eq "9.1 zero-lib output" "42" "$OUT_SIMPLE"
if [ -d "$ZERO_CACHE" ]; then
  echo "FAIL: 9.2 cache dir should not be created when 0 external user libs exist" >&2
  exit 1
fi
echo "  [PASS] 9.2 zero-lib skips cache dir creation"

# 10. Exported macro calling unexported private helper in (my priv)
PRIV="$TMP/priv"
mkdir -p "$PRIV/my"
cat > "$PRIV/my/priv.sld" <<'EOF'
(define-library (my priv)
  (export priv-inc)
  (import (scheme base))
  (begin
    (define (secret-add x y) (+ x y))
    (define-syntax priv-inc
      (syntax-rules ()
        ((_ v) (secret-add v 1))))))
EOF
cat > "$PRIV/main.scm" <<'EOF'
(import (scheme base) (scheme write) (my priv))
(display (priv-inc 41))
(newline)
EOF
"$COMPILER" --target=elf --incremental --cache-dir "$TMP/priv_cache" -I "$PRIV" -o "$TMP/priv_bin" "$PRIV/main.scm"
OUT_PRIV="$("$TMP/priv_bin")"
assert_eq "10.1 exported macro calling private helper" "42" "$OUT_PRIV"

echo "PASS: test_incremental_library_build (all 10 groups)"
