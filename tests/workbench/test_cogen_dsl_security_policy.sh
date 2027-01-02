#!/usr/bin/env bash
set -euo pipefail

# E2E Test Suite: Direct Cogen Auto-Synthesized DSL Security Passes (#1368)
# Isolated under build/tests/test_cogen_dsl_security_policy_e2e (#1314)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROTEUS_COGEN="${PROTEUS_COGEN_BIN:-./bin/proteus-cogen}"
TMP_DIR="build/tests/test_cogen_dsl_security_policy_e2e"

rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

cat > "$TMP_DIR/secret.peg" <<'EOF'
rule = ws expr ws end
expr = add
add  = ident (ws ("+" / "-" / "^") ws ident)*
EOF

cat > "$TMP_DIR/secret_interp.scm" <<'EOF'
(define-dsl-policy secret-cmp-policy
  (:secret-fields key_a key_b)
  (:require-const-time #t)
  (:max-fuel 100)
  (:forbid-unbounded-loops #t)
  (:forbid-heap-alloc #t))
(define (eval-secret-cmp x) x)
EOF

echo "=== [1/4] Synthesize hardened secret_cmpc with baked-in policy ==="
"$PROTEUS_COGEN" --interpreter "$TMP_DIR/secret_interp.scm" --grammar "$TMP_DIR/secret.peg" -o "$TMP_DIR/secret_cmpc" >/dev/null
test -x "$TMP_DIR/secret_cmpc"
echo "  [PASS] secret_cmpc generated"

echo "=== [2/4] Fail-Closed rejections (AXIOM-SEC-003, FUEL, HEAP, POLICY-LOCKED) ==="
check_reject() {
  local label="$1"
  local guest_src="$2"
  local exp_code="$3"
  local extra_flags="${4:-}"
  printf '%s\n' "$guest_src" > "$TMP_DIR/bad.dsl"
  set +e
  "$TMP_DIR/secret_cmpc" "$TMP_DIR/bad.dsl" --diag-format=sexpr $extra_flags -o "$TMP_DIR/bad.out" \
    >"$TMP_DIR/bad.stdout" 2>"$TMP_DIR/bad.stderr"
  rc=$?
  set -e
  if [ "$rc" -ne 2 ]; then
    echo "FAIL: '$label' expected exit 2, got $rc: $(cat "$TMP_DIR/bad.stderr")" >&2
    exit 1
  fi
  if ! grep -qF "$exp_code" "$TMP_DIR/bad.stderr"; then
    echo "FAIL: '$label' missing '$exp_code': $(cat "$TMP_DIR/bad.stderr")" >&2
    exit 1
  fi
  if ! grep -qF "(dual-span" "$TMP_DIR/bad.stderr"; then
    echo "FAIL: '$label' missing (dual-span: $(cat "$TMP_DIR/bad.stderr")" >&2
    exit 1
  fi
  echo "  [PASS] Rejected $label ($exp_code + dual-span)"
}

check_reject "secret branch (infix elf)"       "key_a == key_b ? 1 : 0"     "AXIOM-SEC-003" "--target=elf"
check_reject "secret branch (infix shared)"    "key_a == key_b ? 1 : 0"     "AXIOM-SEC-003" "--target=shared"
check_reject "secret branch (infix scheme-lib)" "key_a == key_b ? 1 : 0"    "AXIOM-SEC-003" "--target=scheme-lib"
check_reject "secret branch (sexpr if)"        "(if (- key_a key_b) 0 1)"   "AXIOM-SEC-003" "--target=elf"
check_reject "secret table index"              "(table-ref sbox key_a)"     "AXIOM-SEC-003" "--target=elf"
check_reject "unbounded loop (while)"          "(while 1 (+ key_a 1))"      "COGEN-FUEL-EXCEEDED" "--target=elf"
check_reject "heap alloc (cons)"               "(cons key_a key_b)"         "COGEN-HEAP-FORBIDDEN" "--target=elf"
check_reject "bypass --no-security-policy"     "key_a ^ key_b"              "COGEN-POLICY-LOCKED" "--no-security-policy"
check_reject "bypass --unsafe"                 "key_a ^ key_b"              "COGEN-POLICY-LOCKED" "--unsafe"
check_reject "bypass --skip-const-time"        "key_a ^ key_b"              "COGEN-POLICY-LOCKED" "--skip-const-time"
check_reject "bypass --no-fuel"                "key_a ^ key_b"              "COGEN-POLICY-LOCKED" "--no-fuel"

echo "=== [3/4] Branchless constant-time comparison compiles & executes (ELF + shared) ==="
printf '%s\n' "key_a ^ key_b" > "$TMP_DIR/ct_infix.dsl"
printf '%s\n' "(bxor key_a key_b)" > "$TMP_DIR/ct_sexpr.dsl"

"$TMP_DIR/secret_cmpc" "$TMP_DIR/ct_infix.dsl" --target=elf -o "$TMP_DIR/ct_infix_bin"
test "$("$TMP_DIR/ct_infix_bin" 42 42)" = "0"
test "$("$TMP_DIR/ct_infix_bin" 42 99)" = "73"

"$TMP_DIR/secret_cmpc" "$TMP_DIR/ct_sexpr.dsl" --target=elf -o "$TMP_DIR/ct_sexpr_bin"
test "$("$TMP_DIR/ct_sexpr_bin" 42 42)" = "0"
test "$("$TMP_DIR/ct_sexpr_bin" 42 99)" = "73"

"$TMP_DIR/secret_cmpc" "$TMP_DIR/ct_infix.dsl" --target=shared --module-name secret_cmp -o "$TMP_DIR/libsecret_cmp.so"
python3 - "$TMP_DIR/libsecret_cmp.so" <<'PY'
import ctypes, sys
lib = ctypes.CDLL(sys.argv[1])
lib.secret_cmp_ctx_create.argtypes = [ctypes.c_size_t, ctypes.c_uint64]
lib.secret_cmp_ctx_create.restype = ctypes.c_void_p
lib.secret_cmp_ctx_destroy.argtypes = [ctypes.c_void_p]
lib.secret_cmp_ctx_destroy.restype = None
fn = lib.secret_cmp_eval_rule
fn.argtypes = [ctypes.c_void_p, ctypes.c_int64, ctypes.c_int64]
fn.restype = ctypes.c_int64
ctx = lib.secret_cmp_ctx_create(65536, 1000)
assert ctx
try:
    assert fn(ctx, 42, 42) == 0
    assert fn(ctx, 42, 99) == 73
finally:
    lib.secret_cmp_ctx_destroy(ctx)
PY
echo "  [PASS] Branchless CT infix & sexpr matched ELF and shared (.so) Python ctypes"

echo "=== [4/4] proteus-cogen rejects invalid define-dsl-policy (CWE-20) ==="
cat > "$TMP_DIR/bad_policy_interp.scm" <<'EOF'
(define-dsl-policy broken (:bogus-flag 123))
(define (eval-x x) x)
EOF
set +e
"$PROTEUS_COGEN" --interpreter "$TMP_DIR/bad_policy_interp.scm" --grammar "$TMP_DIR/secret.peg" -o "$TMP_DIR/should_fail" \
  >"$TMP_DIR/bp.stdout" 2>"$TMP_DIR/bp.stderr"
bp_rc=$?
set -e
if [ "$bp_rc" -eq 0 ] || ! grep -qF "COGEN-INVALID-POLICY" "$TMP_DIR/bp.stderr"; then
  echo "FAIL: invalid policy should fail with COGEN-INVALID-POLICY (rc=$bp_rc): $(cat "$TMP_DIR/bp.stderr")" >&2
  exit 1
fi
echo "  [PASS] Invalid policy rejected at cogen time (COGEN-INVALID-POLICY)"

echo "[PASS] test_cogen_dsl_security_policy (all 4 E2E groups passed)"
