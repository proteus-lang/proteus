#!/usr/bin/env bash
# =======================================================================
# E2E Regression Suite for Issue #1302:
#   - 47-bit prime polynomial symbol hash (all 29 legacy DJB2 collisions)
#   - Cross-engine runtime roundtrip (AOT ELF, VM, CNG, C backend)
#   - Layer 4 standalone static audit (verify_symtab_collisions.py)
# =======================================================================
set -euo pipefail

PROTEUS_AOT="${PROTEUS_AOT:-./bin/proteus-boot}"
PROTEUS_VM="${PROTEUS_VM:-./bin/proteus-vm}"
PROTEUS_CNG="${PROTEUS_CNG:-./bin/proteus-cng}"
PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
PROTEUS_FULL="${PROTEUS_FULL:-./bin/proteus}"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_symhash_XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0
check() {
  local label="$1"
  shift
  if "$@"; then
    PASS=$((PASS + 1))
    echo "  [PASS] $label"
  else
    FAIL=$((FAIL + 1))
    echo "  [FAIL] $label" >&2
  fi
}

PROG="$TMP_DIR/symhash_pairs.scm"
cat > "$PROG" <<'EOF'
(import (scheme base) (scheme write))

(define pairs
  (list
    (list '_r 'a0 "_r" "a0")
    (list 'as 'c1 "as" "c1")
    (list 'at 'c2 "at" "c2")
    (list 'bs 'd1 "bs" "d1")
    (list 'bt 'd2 "bt" "d2")
    (list 'bv 'd4 "bv" "d4")
    (list 'bx 'd6 "bx" "d6")
    (list 'cl 'e* "cl" "e*")
    (list 'cs 'e1 "cs" "e1")
    (list 'cu 'e3 "cu" "e3")
    (list 'gt 'i2 "gt" "i2")
    (list 'js 'l1 "js" "l1")
    (list 'jt 'l2 "jt" "l2")
    (list 'ns 'p1 "ns" "p1")
    (list 'ps 'r1 "ps" "r1")
    (list 'rt 't2 "rt" "t2")
    (list 'sz 'u8 "sz" "u8")
    (list 'tu 'v3 "tu" "v3")
    (list 'uv 'w4 "uv" "w4")
    (list 'vl 'x* "vl" "x*")
    (list 'vr 'x0 "vr" "x0")
    (list 'vs 'x1 "vs" "x1")
    (list 'xs 'z1 "xs" "z1")
    (list '%dx '%f6 "%dx" "%f6")
    (list 'bsr 'd30 "bsr" "d30")
    (list 'bss 'd31 "bss" "d31")
    (list 'dst 'f32 "dst" "f32")
    (list 'str 'u40 "str" "u40")
    (list 'movsxd-half 'sixth "movsxd-half" "sixth")))

(let loop ((ps pairs) (ok 0))
  (if (null? ps)
      (begin
        (display "SYMHASH_OK=")
        (display ok)
        (newline))
      (let* ((p (car ps))
             (sa (car p))
             (sb (cadr p))
             (stra (caddr p))
             (strb (cadddr p))
             (da (string->symbol stra))
             (db (string->symbol strb)))
        (if (and (not (eq? sa sb))
                 (eq? sa da)
                 (eq? sb db)
                 (not (eq? da db))
                 (string=? (symbol->string sa) stra)
                 (string=? (symbol->string sb) strb)
                 (string=? (symbol->string da) stra)
                 (string=? (symbol->string db) strb)
                 (memq da (list sa))
                 (memq db (list sb))
                 (not (memq da (list sb))))
            (loop (cdr ps) (+ ok 1))
            (begin
              (display "SYMHASH_MISMATCH=")
              (display stra)
              (display ",")
              (display strb)
              (newline)
              (error "symbol collision mismatch" p))))))
EOF

echo "=== [1/3] Layer 4 self-test & binary symtab audit ==="
check "verify_symtab_collisions.py --self-test" python3 scripts/verify_symtab_collisions.py --self-test
if compgen -G "build/stage3_*.o" >/dev/null; then
  check "audit build/stage3_*.o (0 collisions + canonical 47-bit)" python3 scripts/verify_symtab_collisions.py build/stage3_*.o
fi
for bin in "$PROTEUS_FULL" "$PROTEUS_CC" "$PROTEUS_VM" "$PROTEUS_CNG"; do
  if [ -x "$bin" ]; then
    check "audit $bin (0 collisions + canonical 47-bit)" python3 scripts/verify_symtab_collisions.py "$bin"
  fi
done

echo "=== [2/3] Cross-engine runtime roundtrip (29 legacy DJB2 collision pairs) ==="
vm_out="$("$PROTEUS_VM" "$PROG" 2>&1)"
check "proteus-vm SYMHASH_OK=29" test "$vm_out" = "SYMHASH_OK=29"

cng_out="$("$PROTEUS_CNG" "$PROG" 2>&1)"
check "proteus-cng SYMHASH_OK=29" test "$cng_out" = "SYMHASH_OK=29"

"$PROTEUS_AOT" "$PROG" -o "$TMP_DIR/symhash_aot" >/dev/null 2>&1
aot_out="$("$TMP_DIR/symhash_aot" 2>&1)"
check "proteus-boot AOT ELF SYMHASH_OK=29" test "$aot_out" = "SYMHASH_OK=29"
if [ -f "build/proteus_stdlib_gc.o" ]; then
  check "audit build/proteus_stdlib_gc.o (0 collisions + canonical 47-bit)" python3 scripts/verify_symtab_collisions.py build/proteus_stdlib_gc.o
fi

if [ -x "$PROTEUS_CC" ]; then
  "$PROTEUS_CC" "$PROG" -o "$TMP_DIR/symhash_cc_elf" >/dev/null 2>&1
  cc_elf_out="$("$TMP_DIR/symhash_cc_elf" 2>&1)"
  check "proteus-cc --target=elf SYMHASH_OK=29" test "$cc_elf_out" = "SYMHASH_OK=29"

  PROG_C="$TMP_DIR/symhash_c_pairs.scm"
  cat > "$PROG_C" <<'CEOF'
(define (chk a b) (if (eq? a b) 0 1))
(let ((s1 (+ (+ (+ (chk '_r 'a0) (chk 'as 'c1)) (+ (chk 'at 'c2) (chk 'bs 'd1)))
             (+ (+ (chk 'bt 'd2) (chk 'bv 'd4)) (+ (chk 'bx 'd6) (chk 'cl 'e*)))))
      (s2 (+ (+ (+ (chk 'cs 'e1) (chk 'cu 'e3)) (+ (chk 'gt 'i2) (chk 'js 'l1)))
             (+ (+ (chk 'jt 'l2) (chk 'ns 'p1)) (+ (chk 'ps 'r1) (chk 'rt 't2)))))
      (s3 (+ (+ (+ (chk 'sz 'u8) (chk 'tu 'v3)) (+ (chk 'uv 'w4) (chk 'vl 'x*)))
             (+ (+ (chk 'vr 'x0) (chk 'vs 'x1)) (+ (chk 'xs 'z1) (chk '%dx '%f6)))))
      (s4 (+ (+ (+ (chk 'bsr 'd30) (chk 'bss 'd31)) (+ (chk 'dst 'f32) (chk 'str 'u40)))
             (chk 'movsxd-half 'sixth))))
  (+ (+ s1 s2) (+ s3 s4)))
CEOF
  "$PROTEUS_AOT" -c "$PROG_C" -o "$TMP_DIR/symhash_c_pairs.o" >/dev/null 2>&1
  check "audit symhash_c_pairs.o (0 collisions + canonical 47-bit)" python3 scripts/verify_symtab_collisions.py "$TMP_DIR/symhash_c_pairs.o"
  "$PROTEUS_AOT" --target=c "$PROG_C" -o "$TMP_DIR/symhash_c.c" >/dev/null 2>&1
  if command -v gcc >/dev/null 2>&1; then
    gcc -O2 "$TMP_DIR/symhash_c.c" -o "$TMP_DIR/symhash_c_bin" -lm -lpthread >/dev/null 2>&1
    c_out="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/symhash_c_bin" 2>&1)"
    check "portable C backend + gcc 29/29 distinct" test "$c_out" = "29"
  fi
fi

echo "=== [3/3] Summary: ${PASS} PASS, ${FAIL} FAIL ==="
[ "$FAIL" -eq 0 ]
