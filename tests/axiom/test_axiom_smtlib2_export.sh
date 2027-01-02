#!/bin/sh
# E2E & optional external SMT solver cross-check harness (Issue #1360)
set -eu

PASS=0
FAIL=0
TMPDIR="build/tests/test_axiom_smtlib2_e2e"
mkdir -p "$TMPDIR"
cleanup() {
  rm -rf "$TMPDIR"
}
trap cleanup EXIT

ok() {
  PASS=$((PASS + 1))
  echo "  [PASS] $1"
}

ng() {
  FAIL=$((FAIL + 1))
  echo "  [FAIL] $1"
}

echo "=== [E2E Test Suite: SMT-LIB2 QF_BV/QF_ABV Exporter & Cross-Check (#1360)] ==="

cat > "$TMPDIR/bv_valid.scm" << 'EOF'
(equiv-bundle
  (:fn add0_bv)
  (:orig ((%mov %rax %rdi) (%add %rax 0) (%ret)))
  (:opt  ((%mov %rax %rdi) (%ret)))
  (:obs-regs (%rax)))
EOF

cat > "$TMPDIR/bv_xor_add.scm" << 'EOF'
(equiv-bundle
  (:fn xor_add_bv)
  (:orig ((%mov %rax %rdi) (%add %rax %rsi) (%ret)))
  (:opt  ((%mov %rax %rdi) (%xor %rax %rsi) (%mov %r10 %rdi) (%and %r10 %rsi) (%shl %r10 1) (%add %rax %r10) (%ret)))
  (:obs-regs (%rax)))
EOF

cat > "$TMPDIR/bv_invalid.scm" << 'EOF'
(equiv-bundle
  (:fn bad_xor_add)
  (:orig ((%mov %rax %rdi) (%add %rax %rsi) (%ret)))
  (:opt  ((%mov %rax %rdi) (%xor %rax %rsi) (%ret)))
  (:obs-regs (%rax)))
EOF

cat > "$TMPDIR/abv_valid.scm" << 'EOF'
(equiv-bundle
  (:fn abv_store_load)
  (:orig ((%store (%mem %rdi 0) %rsi) (%load %rax (%mem %rdi 0)) (%ret)))
  (:opt  ((%store (%mem %rdi 0) %rsi) (%mov %rax %rsi) (%ret)))
  (:obs-regs (%rax)))
EOF

# 1. QF_BV emission + byte determinism via --verify-equiv --emit-smt2
if bin/proteus verify --verify-equiv "$TMPDIR/bv_valid.scm" --emit-smt2 "$TMPDIR/bv1.smt2" > /dev/null 2> "$TMPDIR/e1.err" \
   && bin/proteus verify --verify-equiv "$TMPDIR/bv_valid.scm" --emit-smt2 "$TMPDIR/bv2.smt2" > /dev/null 2> "$TMPDIR/e2.err"; then
  if cmp -s "$TMPDIR/bv1.smt2" "$TMPDIR/bv2.smt2"; then
    ok "1.1 QF_BV SMT-LIB2 export is byte-for-byte deterministic"
  else
    ng "1.1 QF_BV SMT-LIB2 export differed between runs"
  fi
  if grep -q "(set-logic QF_BV)" "$TMPDIR/bv1.smt2" && grep -q "(check-sat)" "$TMPDIR/bv1.smt2" && grep -q "(exit)" "$TMPDIR/bv1.smt2"; then
    ok "1.2 QF_BV SMT-LIB2 contains set-logic/check-sat/exit"
  else
    ng "1.2 QF_BV SMT-LIB2 missing required commands"
  fi
else
  ng "1.1 bin/proteus verify --verify-equiv --emit-smt2 failed: $(cat "$TMPDIR/e1.err")"
fi

# 2. Standalone QF_ABV emission
if bin/proteus verify --emit-smt2 "$TMPDIR/abv.smt2" "$TMPDIR/abv_valid.scm" > /dev/null 2> "$TMPDIR/abv.err"; then
  if grep -q "(set-logic QF_ABV)" "$TMPDIR/abv.smt2" && grep -q "(Array (_ BitVec 64) (_ BitVec 64))" "$TMPDIR/abv.smt2"; then
    ok "2.1 QF_ABV SMT-LIB2 contains Array sort and QF_ABV logic"
  else
    ng "2.1 QF_ABV SMT-LIB2 missing expected Array/QF_ABV declarations"
  fi
else
  ng "2.1 bin/proteus verify --emit-smt2 standalone failed: $(cat "$TMPDIR/abv.err")"
fi

# Also emit invalid BV VC for optional external solver cross-check
bin/proteus verify --emit-smt2 "$TMPDIR/bv_bad.smt2" "$TMPDIR/bv_invalid.scm" > /dev/null 2>&1 || true

# 3. CWE-22 path traversal rejection on CLI
rm -f "../evil_1360.smt2"
if bin/proteus verify --emit-smt2 "../evil_1360.smt2" "$TMPDIR/bv_valid.scm" > /dev/null 2> "$TMPDIR/cwe22.err"; then
  ng "3.1 bin/proteus verify accepted traversal path ../evil_1360.smt2"
else
  if [ ! -f "../evil_1360.smt2" ]; then
    ok "3.1 CWE-22 traversal path rejected and file not created"
  else
    ng "3.1 traversal file was created despite error"
    rm -f "../evil_1360.smt2"
  fi
fi

# 4. Optional external solver cross-check (zero mandatory dependency)
SOLVER=""
if command -v z3 > /dev/null 2>&1; then
  SOLVER="z3"
elif command -v bitwuzla > /dev/null 2>&1; then
  SOLVER="bitwuzla"
fi

if [ -n "$SOLVER" ]; then
  R_OK=$("$SOLVER" "$TMPDIR/bv1.smt2" | head -n 1 | tr -d '\r')
  R_BAD=$("$SOLVER" "$TMPDIR/bv_bad.smt2" | head -n 1 | tr -d '\r')
  R_ABV=$("$SOLVER" "$TMPDIR/abv.smt2" | head -n 1 | tr -d '\r')
  if [ "$R_OK" = "unsat" ] && [ "$R_BAD" = "sat" ] && [ "$R_ABV" = "unsat" ]; then
    ok "4.1 external solver ($SOLVER) cross-check matches bv_solver (unsat/sat/unsat)"
  else
    ng "4.1 external solver ($SOLVER) mismatch: ok=$R_OK bad=$R_BAD abv=$R_ABV"
  fi
else
  echo "  [SKIP] 4.1 no external SMT solver (z3/bitwuzla) on PATH; zero-external-dep mode OK"
fi

echo "=== Summary: $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
