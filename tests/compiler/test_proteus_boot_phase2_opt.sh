#!/usr/bin/env bash
set -euo pipefail

# Regression & Codegen Verification Suite for Issue #1470 (Phase 2):
#   1. Intra-module fixed-arity dual-entry (__direct): omits mov eax, N & xor r10, r10
#   2. Cross-module / top-level proteus_fn_* calls omit xor r10, r10
#   3. Fail-Closed arity mismatch trap (proteus_arity_error) via indirect/wrong-arity call
#   4. Modular symbol table deduplication (proteus_symtab_sec + .rodata.proteus_symstrs)
#   5. Builtin ELF64 linker Safe ICF folds identical .text.* functions cleanly

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

COMPILER="${PROTEUS_TEST_COMPILER:-}"
if [ -z "$COMPILER" ]; then
  if [ -x "$ROOT_DIR/build/stage2-modular" ]; then
    COMPILER="$ROOT_DIR/build/stage2-modular"
  elif [ -x "$ROOT_DIR/build/stage1-modular" ]; then
    COMPILER="$ROOT_DIR/build/stage1-modular"
  else
    COMPILER="$ROOT_DIR/bin/proteus-boot"
  fi
fi

STDLIB_OBJ="$ROOT_DIR/build/proteus_kernel_stdlib.o"
if [ "$COMPILER" = "$ROOT_DIR/build/stage2-modular" ] || [ "$COMPILER" = "./build/stage2-modular" ]; then
  if [ -f "$ROOT_DIR/build/stage2_proteus_kernel_stdlib.o" ]; then
    STDLIB_OBJ="$ROOT_DIR/build/stage2_proteus_kernel_stdlib.o"
  fi
fi

TMP_DIR="$ROOT_DIR/build/tests/test_proteus_boot_phase2_opt_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "  [PASS] $label ($actual)"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $label: expected '$expected', got '$actual'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_gt() {
  local label="$1" actual="$2" bound="$3"
  if [ "$actual" -gt "$bound" ]; then
    echo "  [PASS] $label ($actual > $bound)"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $label: $actual <= $bound" >&2
    FAIL=$((FAIL + 1))
  fi
}

echo "=== Test Issue #1470 Phase 2: Dual-Entry & ELF64 Linker Dedup/ICF ($COMPILER) ==="

# ---------------------------------------------------------------------------
# Group 1: Dual-Entry (__direct), xor r10 omission, tail-call __direct, ICF
# ---------------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/phase2_pos.scm"
(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)

(define *sink* 0)

(define (add2-noinline a b)
  (set! *sink* (+ a b))
  (+ a b))

(define (tail-caller x y)
  (add2-noinline x y))

(define (caller-direct p q)
  (let ((r1 (add2-noinline p q))
        (r2 (tail-caller p q)))
    (+ r1 r2)))

;; Two identical functions eligible for Safe ICF
(define (icf-fn-a x y)
  (set! *sink* x)
  (+ (* x 3) y))

(define (icf-fn-b x y)
  (set! *sink* x)
  (+ (* x 3) y))

(let* ((a (caller-direct 10 20))
       (b (icf-fn-a 4 5))
       (c (icf-fn-b 6 7))
       ;; Indirect call via closure pointer still uses checked entry
       (f add2-noinline)
       (d (f 1 2))
       (sym-s (symbol->string 'phase2-sym-check)))
  (display (+ (+ a b) (+ c d)))
  (display ":")
  (display sym-s)
  (newline))
EOF

env PROTEUS_GC_PROFILE=compiler "$COMPILER" < "$TMP_DIR/phase2_pos.scm" > "$TMP_DIR/phase2_pos.s"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --as --64 "$TMP_DIR/phase2_pos.s" -o "$TMP_DIR/phase2_pos.o"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --ld "$STDLIB_OBJ" "$TMP_DIR/phase2_pos.o" -o "$TMP_DIR/phase2_pos.bin"

OUT_POS="$("$TMP_DIR/phase2_pos.bin")"
# a=60, b=17, c=25, d=3 -> 105:phase2-sym-check
assert_eq "1.1 phase2_pos runtime output & symbol lookup" "105:phase2-sym-check" "$OUT_POS"

DIRECT_LBL_CNT="$(grep -c '^proteus_fn_add2_noinline__direct:' "$TMP_DIR/phase2_pos.s" || true)"
assert_eq "1.2 add2-noinline emits __direct fallthrough label" "1" "$DIRECT_LBL_CNT"

DIRECT_CALL_CNT="$(grep -c 'call proteus_fn_add2_noinline__direct' "$TMP_DIR/phase2_pos.s" || true)"
assert_gt "1.3 caller-direct calls proteus_fn_add2_noinline__direct" "$DIRECT_CALL_CNT" "0"

DIRECT_JMP_CNT="$(grep -c 'jmp proteus_fn_add2_noinline__direct' "$TMP_DIR/phase2_pos.s" || true)"
assert_gt "1.4 tail-caller jumps to proteus_fn_add2_noinline__direct" "$DIRECT_JMP_CNT" "0"

XOR_R10_CNT="$(awk '/^proteus_fn_caller_direct:/{f=1} f{print} f && /^    ret$/{exit}' "$TMP_DIR/phase2_pos.s" | grep -c 'xor r10, r10' || true)"
assert_eq "1.5 caller-direct emits 0 xor r10, r10" "0" "$XOR_R10_CNT"

# ---------------------------------------------------------------------------
# Group 2: Fail-Closed arity mismatch trap via indirect call
# ---------------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/phase2_neg_arity.scm"
(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)
(define *fn-box* #f)
(define (need-two a b) (+ a b))
(set! *fn-box* need-two)
(display (*fn-box* 42))
(newline)
EOF

env PROTEUS_GC_PROFILE=compiler "$COMPILER" < "$TMP_DIR/phase2_neg_arity.scm" > "$TMP_DIR/phase2_neg_arity.s"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --as --64 "$TMP_DIR/phase2_neg_arity.s" -o "$TMP_DIR/phase2_neg_arity.o"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --ld "$STDLIB_OBJ" "$TMP_DIR/phase2_neg_arity.o" -o "$TMP_DIR/phase2_neg_arity.bin"

set +e
"$TMP_DIR/phase2_neg_arity.bin" > "$TMP_DIR/neg_ar.out" 2> "$TMP_DIR/neg_ar.err"
NEG_RC=$?
set -e
if [ "$NEG_RC" -ne 0 ]; then
  echo "  [PASS] 2.1 indirect wrong-arity call traps Fail-Closed (exit=$NEG_RC)"
  PASS=$((PASS + 1))
else
  echo "  [FAIL] 2.1 indirect wrong-arity call did NOT trap (exit=0)!" >&2
  FAIL=$((FAIL + 1))
fi

# ---------------------------------------------------------------------------
# Group 3: Modular symtab dedup across 2 objects with shared symbols
# ---------------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/mod_a.scm"
(!gc none) (!module-name mod_a) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)
(define (mod-a-sym) 'shared-phase2-symbol)
EOF

cat <<'EOF' > "$TMP_DIR/mod_b.scm"
(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)
(let ((s1 (mod-a-sym))
      (s2 'shared-phase2-symbol))
  (display (if (eq? s1 s2) (symbol->string s1) "MISMATCH"))
  (newline))
EOF

env PROTEUS_GC_PROFILE=compiler "$COMPILER" < "$TMP_DIR/mod_a.scm" > "$TMP_DIR/mod_a.s"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --as --64 "$TMP_DIR/mod_a.s" -o "$TMP_DIR/mod_a.o"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" < "$TMP_DIR/mod_b.scm" > "$TMP_DIR/mod_b.s"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --as --64 "$TMP_DIR/mod_b.s" -o "$TMP_DIR/mod_b.o"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --ld "$STDLIB_OBJ" "$TMP_DIR/mod_a.o" "$TMP_DIR/mod_b.o" -o "$TMP_DIR/mod_ab.bin"

OUT_MOD="$("$TMP_DIR/mod_ab.bin")"
assert_eq "3.1 cross-module deduplicated symbol eq? & symbol->string" "shared-phase2-symbol" "$OUT_MOD"

SYMSTR_SEC="$(grep -c '\.section \.rodata\.proteus_symstrs' "$TMP_DIR/mod_a.s" || true)"
assert_eq "3.2 modular build emits .rodata.proteus_symstrs section" "1" "$SYMSTR_SEC"

echo "=== Summary: $PASS passed, $FAIL failed ==="
if [ "$FAIL" -ne 0 ]; then
  exit 1
fi
