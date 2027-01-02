#!/bin/sh
# E2E test suite for autonomous superoptimizer CLI (proteus --superopt, Issue #1361)
set -eu

PASS=0
FAIL=0
TMPDIR="build/tests/test_axiom_superopt_loop_e2e"
mkdir -p "$TMPDIR"
cleanup() {
  rm -rf "$TMPDIR" build/superopt_tmp_req.scm build/superopt_tmp_resp.scm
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

echo "=== [E2E Test Suite: Autonomous Superopt CLI --superopt (#1361)] ==="

cat > "$TMPDIR/hot_add2.scm" << 'EOF'
(hot-lir-functions
  (function (name hot_add2)
            (insts ((%label L0) (%mov %rax %rdi) (%add %rax %rsi) (%return)))))
EOF

cat > "$TMPDIR/hot_mul2.scm" << 'EOF'
(hot-lir-functions
  (function (name hot_mul2)
            (insts ((%mov %rax %rdi) (%imul %rax 2) (%return)))))
EOF

cat > "$TMPDIR/mock_ai_proposer.sh" << 'EOF'
#!/bin/sh
set -eu
REQ="$1"
RESP="$2"
if grep -q "last-diagnostic #f" "$REQ"; then
  # Round 0: intentionally submit wrong candidate (xor != add on carry/overflow)
  cat > "$RESP" << 'OUT'
((%label R0) (%mov %rax %rdi) (%xor %rax %rsi) (%return))
OUT
else
  # Round 1: verify counterexample feedback arrived, then submit valid equivalent patch + equiv-proof
  if grep -q "AXIOM-EQUIV-CEX" "$REQ" && grep -q "counterexample" "$REQ"; then
    cat > "$RESP" << 'OUT'
(candidate
  ((%label R0) (%mov %rax %rdi) (%xor %rax %rsi) (%mov %r10 %rdi) (%and %r10 %rsi) (%shl %r10 1) (%add %rax %r10) (%return))
  (equiv-proof
    (target-fn "hot_add2")
    (matching-points ((L0 R0) (relation (equal-machine-state? L R))))
    (obs-spec sysv-amd64-obs)))
OUT
  else
    exit 3
  fi
fi
EOF
chmod +x "$TMPDIR/mock_ai_proposer.sh"

# 1. Live mock AI proposer: buggy round 0 -> CEX feedback -> repaired round 1 -> verified patch
if bin/proteus superopt --fn hot_add2 --in-lir "$TMPDIR/hot_add2.scm" \
     --proposer-cmd "$TMPDIR/mock_ai_proposer.sh" \
     --out-patch "$TMPDIR/repaired_patch.scm" --max-rounds 4 2> "$TMPDIR/e1.err"; then
  if [ -f "$TMPDIR/repaired_patch.scm" ] && grep -q "rounds=2" "$TMPDIR/e1.err"; then
    ok "1.1 mock AI proposer self-repaired on round 2 using CEX feedback"
  else
    ng "1.1 missing repaired patch or unexpected round count: $(cat "$TMPDIR/e1.err")"
  fi
else
  ng "1.1 bin/proteus superopt with mock AI proposer failed: $(cat "$TMPDIR/e1.err")"
fi

# 2. Built-in enumerative superoptimizer (no external proposer)
if bin/proteus superopt --fn hot_mul2 --in-lir "$TMPDIR/hot_mul2.scm" \
     --out-patch "$TMPDIR/mul2_patch.scm" 2> "$TMPDIR/e2.err"; then
  if [ -f "$TMPDIR/mul2_patch.scm" ] && grep -q "%shl" "$TMPDIR/mul2_patch.scm"; then
    ok "2.1 builtin superopt reduced imul 2 -> shl 1 and saved verified patch"
  else
    ng "2.1 mul2_patch.scm missing %shl: $(cat "$TMPDIR/mul2_patch.scm" 2>/dev/null || echo missing)"
  fi
else
  ng "2.1 builtin bin/proteus superopt failed: $(cat "$TMPDIR/e2.err")"
fi

# 3. Security negative CLI tests (CWE-78 / CWE-22 / CWE-400)
if bin/proteus superopt --fn hot_mul2 --in-lir "$TMPDIR/hot_mul2.scm" --proposer-cmd "/bin/sh;id" --out-patch "$TMPDIR/p1.scm" 2> "$TMPDIR/s1.err"; then
  ng "3.1 accepted CWE-78 proposer cmd injection"
else
  ok "3.1 rejected CWE-78 proposer cmd injection"
fi

rm -f "../evil_1361.scm"
if bin/proteus superopt --fn hot_mul2 --in-lir "$TMPDIR/hot_mul2.scm" --out-patch "../evil_1361.scm" 2> "$TMPDIR/s2.err"; then
  ng "3.2 accepted CWE-22 traversal --out-patch"
else
  if [ ! -f "../evil_1361.scm" ]; then
    ok "3.2 rejected CWE-22 traversal --out-patch without creating file"
  else
    ng "3.2 created traversal file despite rejection"
    rm -f "../evil_1361.scm"
  fi
fi

if bin/proteus superopt --fn hot_mul2 --in-lir "$TMPDIR/hot_mul2.scm" --max-rounds 999 2> "$TMPDIR/s3.err"; then
  ng "3.3 accepted CWE-400 --max-rounds 999"
else
  ok "3.3 rejected CWE-400 --max-rounds 999"
fi

echo "=== Summary: $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
