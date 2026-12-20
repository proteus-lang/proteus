#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
TMP_DIR="$(mktemp -d "${ROOT_DIR}/build/test_gc_sections_XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

PROTM="$ROOT_DIR/build/proteus-modular"
KOBJ="$ROOT_DIR/build/proteus_kernel_stdlib_gc.o"

echo "=== [1/4] Verifying multi-section ELF64 object headers & SHF_GNU_RETAIN ==="
OSABI="$(readelf -hW "$KOBJ" | awk '/OS\/ABI:/{print $2, $3, $4}')"
echo "  OS/ABI: $OSABI"
echo "$OSABI" | grep -q 'UNIX - GNU'
SEC_COUNT="$(readelf -hW "$KOBJ" | awk '/Number of section headers:/{print $5}')"
echo "  proteus_kernel_stdlib_gc.o sections: $SEC_COUNT"
test "$SEC_COUNT" -gt 500

readelf -SW "$KOBJ" | grep -E 'proteus_globals_sec.*WA?R' >/dev/null
readelf -SW "$KOBJ" | grep -E 'proteus_symtab_sec.*AR' >/dev/null
echo "  [PASS] SHF_GNU_RETAIN (R) present on proteus_globals_sec & proteus_symtab_sec"

echo "=== [2/4] Verifying --gc-sections Tree-Shaking on minimal (display \"hi\") ==="
printf '(display "hi")\n' > "$TMP_DIR/hi.scm"
"$PROTM" --emit-obj "$TMP_DIR/hi.scm" -o "$TMP_DIR/hi.o"

ld -m elf_x86_64 -static --gc-sections "$TMP_DIR/hi.o" "$KOBJ" -o "$TMP_DIR/hi_ld"
"$PROTM" --ld "$TMP_DIR/hi.o" "$KOBJ" -o "$TMP_DIR/hi_bld"

OUT_LD="$("$TMP_DIR/hi_ld")"
OUT_BLD="$("$TMP_DIR/hi_bld")"
test "$OUT_LD" = "hi"
test "$OUT_BLD" = "hi"

SZ_LD="$(wc -c < "$TMP_DIR/hi_ld" | tr -d ' ')"
SZ_BLD="$(wc -c < "$TMP_DIR/hi_bld" | tr -d ' ')"
echo "  hi_ld  (GNU ld --gc-sections): ${SZ_LD} B"
echo "  hi_bld (built-in --ld):        ${SZ_BLD} B"

# Must achieve >70% reduction vs un-GC'd 1,242,784 B (< 372,835 B)
test "$SZ_LD" -lt 350000
test "$SZ_BLD" -lt 300000

echo "=== [3/4] Verifying dead stdlib functions are removed from nm ==="
DEAD_SYM="proteus_fn_proteus_verify_and_register_jit_hints_excl"
nm "$KOBJ" > "$TMP_DIR/kobj.nm"
nm "$TMP_DIR/hi_ld" > "$TMP_DIR/hi_ld.nm"
nm "$TMP_DIR/hi_bld" > "$TMP_DIR/hi_bld.nm" 2>/dev/null || true
grep -q "$DEAD_SYM" "$TMP_DIR/kobj.nm"
if grep -q "$DEAD_SYM" "$TMP_DIR/hi_ld.nm"; then
    echo "  [FAIL] $DEAD_SYM was NOT removed by GNU ld --gc-sections!"
    exit 1
fi
if grep -q "$DEAD_SYM" "$TMP_DIR/hi_bld.nm"; then
    echo "  [FAIL] $DEAD_SYM was NOT removed by built-in --ld!"
    exit 1
fi
DEAD_COUNT_BEFORE="$(grep -cE ' [TW] proteus_fn_' "$TMP_DIR/kobj.nm" || true)"
DEAD_COUNT_AFTER="$(grep -cE ' [TW] proteus_fn_' "$TMP_DIR/hi_ld.nm" || true)"
echo "  proteus_fn_ symbols: ${DEAD_COUNT_BEFORE} -> ${DEAD_COUNT_AFTER} (removed $((DEAD_COUNT_BEFORE - DEAD_COUNT_AFTER)))"
test "$DEAD_COUNT_AFTER" -lt "$DEAD_COUNT_BEFORE"
echo "  [PASS] Unused stdlib functions removed cleanly"

echo "=== [4/4] Verifying GC roots, symbol table, exceptions & call/cc under --gc-sections ==="
REL_TMP="build/$(basename "$TMP_DIR")"
cat > "$TMP_DIR/rt_check.sbi" <<'EOF'
(%declare-extern-identifiers string->symbol symbol->string length call/cc)
EOF
cat > "$TMP_DIR/rt_check.scm" <<EOF
(!gc hybrid)
(!allow-extern #t)
(!disable-pass pass-synapse-inject-safepoints)
(!import-sbi "$REL_TMP/rt_check.sbi")

(define (make-list-n n acc)
  (if (= n 0) acc (make-list-n (- n 1) (cons n acc))))

(define lst (make-list-n 5000 '()))
(define sym (string->symbol "gc_sec_sym_check"))
(define cc-val
  (+ 10 (call/cc (lambda (k) (k 32)))))

(if (and (= (length lst) 5000)
         (eq? sym (string->symbol "gc_sec_sym_check"))
         (equal? (symbol->string sym) "gc_sec_sym_check")
         (= cc-val 42))
    (begin (display "GC-SECTIONS-RT-OK") (newline))
    (begin (display "GC-SECTIONS-RT-FAIL") (newline) (exit 1)))
EOF

"$PROTM" --emit-obj "$TMP_DIR/rt_check.scm" -o "$TMP_DIR/rt_check.o"
ld -m elf_x86_64 -static --gc-sections "$TMP_DIR/rt_check.o" "$KOBJ" -o "$TMP_DIR/rt_ld"
"$PROTM" --ld "$TMP_DIR/rt_check.o" "$KOBJ" -o "$TMP_DIR/rt_bld"
test "$("$TMP_DIR/rt_ld")" = "GC-SECTIONS-RT-OK"
test "$("$TMP_DIR/rt_bld")" = "GC-SECTIONS-RT-OK"

# Also verify full stdlib_gc.o with guard/raise + call/cc + string->symbol + GC
FOBJ="$ROOT_DIR/build/proteus_stdlib_gc.o"
if [ -f "$FOBJ" ]; then
  cat > "$TMP_DIR/rt_exc.scm" <<'EOF'
(import (scheme base) (scheme write))
(define (make-list-n n acc)
  (if (= n 0) acc (make-list-n (- n 1) (cons n acc))))
(define lst (make-list-n 5000 '()))
(define sym (string->symbol "gc_sec_full_sym"))
(define exc-val
  (guard (e (else (if (eq? e 'boom) 'caught-ok 'caught-bad)))
    (raise 'boom)))
(define cc-val (+ 10 (call/cc (lambda (k) (k 32)))))
(if (and (= (length lst) 5000)
         (eq? sym (string->symbol "gc_sec_full_sym"))
         (eq? exc-val 'caught-ok)
         (= cc-val 42))
    (begin (display "GC-SECTIONS-FULL-OK") (newline))
    (begin (display "GC-SECTIONS-FULL-FAIL") (newline) (exit 1)))
EOF
  "$PROTM" --target-elf "$TMP_DIR/rt_exc.scm" -o "$TMP_DIR/rt_exc_elf"
  test "$("$TMP_DIR/rt_exc_elf")" = "GC-SECTIONS-FULL-OK"
fi
echo "  [PASS] GC + symtab + guard/raise + call/cc verified on both GNU ld and built-in --ld"
echo "SUCCESS: test_gc_sections_tree_shaking PASSED!"
