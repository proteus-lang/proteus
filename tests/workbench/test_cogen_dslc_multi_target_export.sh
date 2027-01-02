#!/bin/sh
# =======================================================================
# E2E Test Suite: Direct Cogen <dsl>c Multi-Backend Export Factory (#1366)
# Verifies mini_rulesc & cti_qlc export to:
#   elf | shared (Python ctypes) | c-lib (GCC) | wasm & wasm-via-c (Node.js)
#   | scheme-lib (proteus-vm & gosh -r7)
# with 100% result parity vs Now interpreter, plus CWE-20/22 negatives.
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
PROTEUS_COGEN="${PROTEUS_COGEN_BIN:-./bin/proteus-cogen}"
PROTEUS_VM="${PROTEUS_VM_BIN:-./bin/proteus-vm}"
TMP_DIR="build/tests/test_cogen_dslc_multi_target_export_e2e"

mkdir -p "$TMP_DIR"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

check_now_exit() {
  interp="$1"; gram="$2"; rule="$3"; exp="$4"; shift 4
  set +e
  "$PROTEUS" run "$interp" --grammar "$gram" --input "$rule" -- "$@" >/dev/null 2>&1
  got="$?"
  set -e
  if [ "$got" -ne "$exp" ]; then
    echo "FAIL: Now interpreter ($rule $*) expected $exp, got $got" >&2
    exit 1
  fi
}

echo "=== [1/5] mini_rulesc multi-backend export E2E parity ==="
MR_INTERP="examples/dsl/mini_rules/rules_interp.scm"
MR_GRAM="examples/dsl/mini_rules/rules.peg"
MR_RULE="examples/dsl/mini_rules/sample.rules"

# Verify Now interpreter ground truth
check_now_exit "$MR_INTERP" "$MR_GRAM" "$MR_RULE" 2 503 250 443 1
check_now_exit "$MR_INTERP" "$MR_GRAM" "$MR_RULE" 1 200 50 22 1
check_now_exit "$MR_INTERP" "$MR_GRAM" "$MR_RULE" 0 200 50 443 1
check_now_exit "$MR_INTERP" "$MR_GRAM" "$MR_RULE" 2 500 201 22 0

# Generate standalone mini_rulesc
"$PROTEUS_COGEN" --interpreter "$MR_INTERP" --grammar "$MR_GRAM" -o "$TMP_DIR/mini_rulesc" >/dev/null
test -x "$TMP_DIR/mini_rulesc"

# 1a. ELF target
"$TMP_DIR/mini_rulesc" "$MR_RULE" --target=elf --dce-output -o "$TMP_DIR/mr_bin"
for spec in "503:250:443:1:2" "200:50:22:1:1" "200:50:443:1:0" "500:201:22:0:2"; do
  IFS=: read -r a b c d exp <<EOF
$spec
EOF
  got=$("$TMP_DIR/mr_bin" "$a" "$b" "$c" "$d")
  test "$got" = "$exp" || { echo "FAIL: mr_bin ($a $b $c $d)=$got != $exp" >&2; exit 1; }
done
echo "  [PASS] mini_rulesc --target=elf (4/4)"

# 1b. shared (.so) -> Python ctypes
"$TMP_DIR/mini_rulesc" "$MR_RULE" --target=shared --module-name mini_rules --dce-output -o "$TMP_DIR/libmini_rules.so"
test -s "$TMP_DIR/libmini_rules.so"
python3 - "$TMP_DIR/libmini_rules.so" <<'PY'
import ctypes, sys
lib = ctypes.CDLL(sys.argv[1])
lib.mini_rules_ctx_create.argtypes = [ctypes.c_size_t, ctypes.c_uint64]
lib.mini_rules_ctx_create.restype = ctypes.c_void_p
lib.mini_rules_ctx_destroy.argtypes = [ctypes.c_void_p]
lib.mini_rules_ctx_destroy.restype = None
fn = lib.mini_rules_eval_rule
fn.argtypes = [ctypes.c_void_p] + [ctypes.c_int64] * 4
fn.restype = ctypes.c_int64
ctx = lib.mini_rules_ctx_create(65536, 1000)
assert ctx, "ctx_create failed"
try:
    cases = [(503, 250, 443, 1, 2), (200, 50, 22, 1, 1), (200, 50, 443, 1, 0), (500, 201, 22, 0, 2)]
    for a, b, c, d, exp in cases:
        got = fn(ctx, a, b, c, d)
        assert got == exp, f"shared mini_rules({a},{b},{c},{d})={got} != {exp}"
finally:
    lib.mini_rules_ctx_destroy(ctx)
print("  [PASS] mini_rulesc --target=shared -> Python ctypes (4/4)")
PY

# 1c. c-lib -> GCC harness
"$TMP_DIR/mini_rulesc" "$MR_RULE" --target=c-lib --module-name mini_rules --dce-output -o "$TMP_DIR/libmini_rules_static"
test -s "$TMP_DIR/libmini_rules_static.c"
test -s "$TMP_DIR/libmini_rules_static.h"
cat > "$TMP_DIR/mr_harness.c" <<'EOF'
#include <stdio.h>
#include <stdint.h>
#include "libmini_rules_static.h"
int main(void) {
  proteus_ctx_t *ctx = mini_rules_ctx_create(65536, 1000);
  if (!ctx) return 10;
  int rc = 0;
  if (mini_rules_eval_rule(ctx, 503, 250, 443, 1) != 2) rc = 1;
  else if (mini_rules_eval_rule(ctx, 200, 50, 22, 1) != 1) rc = 2;
  else if (mini_rules_eval_rule(ctx, 200, 50, 443, 1) != 0) rc = 3;
  else if (mini_rules_eval_rule(ctx, 500, 201, 22, 0) != 2) rc = 4;
  mini_rules_ctx_destroy(ctx);
  return rc;
}
EOF
gcc -O2 "$TMP_DIR/mr_harness.c" "$TMP_DIR/libmini_rules_static.c" -I "$TMP_DIR" -o "$TMP_DIR/mr_clib_bin"
"$TMP_DIR/mr_clib_bin"
echo "  [PASS] mini_rulesc --target=c-lib -> GCC harness (4/4)"

# 1d. wasm & wasm-via-c -> Node.js (0 imports)
"$TMP_DIR/mini_rulesc" "$MR_RULE" --target=wasm --module-name mini_rules --dce-output -o "$TMP_DIR/mini_rules.wasm"
"$TMP_DIR/mini_rulesc" "$MR_RULE" --target=wasm-via-c --module-name mini_rules --dce-output -o "$TMP_DIR/mini_rules_c.wasm"
node - "$TMP_DIR/mini_rules.wasm" "$TMP_DIR/mini_rules_c.wasm" <<'JS'
const fs = require("fs");
const cases = [
  [503, 250, 443, 1, 2],
  [200, 50, 22, 1, 1],
  [200, 50, 443, 1, 0],
  [500, 201, 22, 0, 2],
];
(async () => {
  for (const [label, path] of [["wasm", process.argv[2]], ["wasm-via-c", process.argv[3]]]) {
    const bytes = fs.readFileSync(path);
    const mod = await WebAssembly.compile(bytes);
    const imports = WebAssembly.Module.imports(mod);
    if (imports.length !== 0) {
      throw new Error(`${label}: expected 0 imports, got ${imports.length}`);
    }
    const inst = await WebAssembly.instantiate(mod, {});
    const ctx = inst.exports.mini_rules_ctx_create(65536, 1000n);
    if (!ctx) throw new Error(`${label}: ctx_create failed`);
    const fn = inst.exports.mini_rules_eval_rule;
    try {
      for (const [a, b, c, d, exp] of cases) {
        const got = Number(fn(ctx, BigInt(a), BigInt(b), BigInt(c), BigInt(d)));
        if (got !== exp) throw new Error(`${label}: (${a},${b},${c},${d})=${got} != ${exp}`);
      }
    } finally {
      inst.exports.mini_rules_ctx_destroy(ctx);
    }
    console.log(`  [PASS] mini_rulesc --target=${label} -> Node.js Wasm (${bytes.length} B, 0 imports, 4/4)`);
  }
})().catch((e) => { console.error(e); process.exit(1); });
JS

# 1e. scheme-lib -> proteus-vm & gosh -r7
mkdir -p "$TMP_DIR/slib/demo"
"$TMP_DIR/mini_rulesc" "$MR_RULE" --target=scheme-lib --scheme-lib-name demo.mini_rules --dce-output -o "$TMP_DIR/slib/demo/mini_rules.sld"
cat > "$TMP_DIR/test_mr_slib.scm" <<'EOF'
(import (scheme base) (scheme write) (scheme process-context) (demo mini_rules))
(if (and (= (eval-rule 503 250 443 1) 2)
         (= (eval-rule 200 50 22 1) 1)
         (= (eval-rule 200 50 443 1) 0)
         (= (eval-rule 500 201 22 0) 2))
    (begin (display "MR_SLIB_OK\n") (exit 0))
    (begin (display "MR_SLIB_FAIL\n") (exit 1)))
EOF
"$PROTEUS_VM" -I "$TMP_DIR/slib" "$TMP_DIR/test_mr_slib.scm" | grep -q "MR_SLIB_OK"
gosh -r7 -I "$TMP_DIR/slib" "$TMP_DIR/test_mr_slib.scm" | grep -q "MR_SLIB_OK"
echo "  [PASS] mini_rulesc --target=scheme-lib -> proteus-vm & gosh -r7 (4/4)"

echo "=== [2/5] cti_qlc (examples/dsl/cti_ql/) multi-backend export E2E parity ==="
CQ_INTERP="examples/dsl/cti_ql/cti_ql_interp.scm"
CQ_GRAM="examples/dsl/cti_ql/cti_ql.peg"
CQ_RULE="examples/dsl/cti_ql/sample.ctiql"

# Verify Now interpreter & --specialize
check_now_exit "$CQ_INTERP" "$CQ_GRAM" "$CQ_RULE" 2 90 1 443 0
check_now_exit "$CQ_INTERP" "$CQ_GRAM" "$CQ_RULE" 1 40 0 22 7
check_now_exit "$CQ_INTERP" "$CQ_GRAM" "$CQ_RULE" 0 30 1 443 1
check_now_exit "$CQ_INTERP" "$CQ_GRAM" "$CQ_RULE" 2 80 1 80 0
"$PROTEUS" run "$CQ_INTERP" --grammar "$CQ_GRAM" --input "$CQ_RULE" --specialize >/dev/null

"$PROTEUS_COGEN" --interpreter "$CQ_INTERP" --grammar "$CQ_GRAM" -o "$TMP_DIR/cti_qlc" >/dev/null
test -x "$TMP_DIR/cti_qlc"

"$TMP_DIR/cti_qlc" "$CQ_RULE" --target=elf -o "$TMP_DIR/cq_bin"
for spec in "90:1:443:0:2" "40:0:22:7:1" "30:1:443:1:0" "80:1:80:0:2"; do
  IFS=: read -r a b c d exp <<EOF
$spec
EOF
  got=$("$TMP_DIR/cq_bin" "$a" "$b" "$c" "$d")
  test "$got" = "$exp" || { echo "FAIL: cq_bin ($a $b $c $d)=$got != $exp" >&2; exit 1; }
done

"$TMP_DIR/cti_qlc" "$CQ_RULE" --target=shared --module-name cti_ql --dce-output -o "$TMP_DIR/libcti_ql.so"
python3 - "$TMP_DIR/libcti_ql.so" <<'PY'
import ctypes, sys
lib = ctypes.CDLL(sys.argv[1])
lib.cti_ql_ctx_create.argtypes = [ctypes.c_size_t, ctypes.c_uint64]
lib.cti_ql_ctx_create.restype = ctypes.c_void_p
lib.cti_ql_ctx_destroy.argtypes = [ctypes.c_void_p]
lib.cti_ql_ctx_destroy.restype = None
fn = lib.cti_ql_eval_rule
fn.argtypes = [ctypes.c_void_p] + [ctypes.c_int64] * 4
fn.restype = ctypes.c_int64
ctx = lib.cti_ql_ctx_create(65536, 1000)
assert ctx, "ctx_create failed"
try:
    cases = [(90, 1, 443, 0, 2), (40, 0, 22, 7, 1), (30, 1, 443, 1, 0), (80, 1, 80, 0, 2)]
    for a, b, c, d, exp in cases:
        got = fn(ctx, a, b, c, d)
        assert got == exp, f"shared cti_ql({a},{b},{c},{d})={got} != {exp}"
finally:
    lib.cti_ql_ctx_destroy(ctx)
print("  [PASS] cti_qlc --target=shared -> Python ctypes (4/4)")
PY

"$TMP_DIR/cti_qlc" "$CQ_RULE" --target=wasm --module-name cti_ql --dce-output -o "$TMP_DIR/cti_ql.wasm"
"$TMP_DIR/cti_qlc" "$CQ_RULE" --target=wasm-via-c --module-name cti_ql --dce-output -o "$TMP_DIR/cti_ql_c.wasm"
node - "$TMP_DIR/cti_ql.wasm" "$TMP_DIR/cti_ql_c.wasm" <<'JS'
const fs = require("fs");
const cases = [[90, 1, 443, 0, 2], [40, 0, 22, 7, 1], [30, 1, 443, 1, 0], [80, 1, 80, 0, 2]];
(async () => {
  for (const [label, path] of [["wasm", process.argv[2]], ["wasm-via-c", process.argv[3]]]) {
    const { instance: inst } = await WebAssembly.instantiate(fs.readFileSync(path), {});
    const ctx = inst.exports.cti_ql_ctx_create(65536, 1000n);
    if (!ctx) throw new Error(`cti_ql ${label}: ctx_create failed`);
    const fn = inst.exports.cti_ql_eval_rule;
    try {
      for (const [a, b, c, d, exp] of cases) {
        const got = Number(fn(ctx, BigInt(a), BigInt(b), BigInt(c), BigInt(d)));
        if (got !== exp) throw new Error(`cti_ql ${label}: (${a},${b},${c},${d})=${got} != ${exp}`);
      }
    } finally {
      inst.exports.cti_ql_ctx_destroy(ctx);
    }
    console.log(`  [PASS] cti_qlc --target=${label} -> Node.js Wasm (4/4)`);
  }
})().catch((e) => { console.error(e); process.exit(1); });
JS

"$TMP_DIR/cti_qlc" "$CQ_RULE" --target=scheme-lib --scheme-lib-name demo.cti_ql --dce-output -o "$TMP_DIR/slib/demo/cti_ql.sld"
cat > "$TMP_DIR/test_cq_slib.scm" <<'EOF'
(import (scheme base) (scheme write) (scheme process-context) (demo cti_ql))
(if (and (= (eval-rule 90 1 443 0) 2)
         (= (eval-rule 40 0 22 7) 1)
         (= (eval-rule 30 1 443 1) 0)
         (= (eval-rule 80 1 80 0) 2))
    (begin (display "CQ_SLIB_OK\n") (exit 0))
    (begin (display "CQ_SLIB_FAIL\n") (exit 1)))
EOF
"$PROTEUS_VM" -I "$TMP_DIR/slib" "$TMP_DIR/test_cq_slib.scm" | grep -q "CQ_SLIB_OK"
gosh -r7 -I "$TMP_DIR/slib" "$TMP_DIR/test_cq_slib.scm" | grep -q "CQ_SLIB_OK"
echo "  [PASS] cti_qlc --target=elf & scheme-lib -> proteus-vm & gosh -r7 (4/4)"

echo "=== [3/5] AND/OR keyword syntax & --stream-cps vs --no-stream-cps parity ==="
printf "(cve_score >= 80 AND is_external == 1) OR (failed_logins >= 10) ? 2 : 0\n" > "$TMP_DIR/kw.ctiql"
"$TMP_DIR/cti_qlc" "$TMP_DIR/kw.ctiql" --target=scheme-lib --scheme-lib-name demo.kw_s --stream-cps -o "$TMP_DIR/slib/demo/kw_s.sld"
"$TMP_DIR/cti_qlc" "$TMP_DIR/kw.ctiql" --target=scheme-lib --scheme-lib-name demo.kw_n --no-stream-cps -o "$TMP_DIR/slib/demo/kw_n.sld"
cat > "$TMP_DIR/test_kw.scm" <<'EOF'
(import (scheme base) (scheme write) (prefix (demo kw_s) s-) (prefix (demo kw_n) n-))
(if (and (= (s-eval-rule 85 1 0) 2) (= (n-eval-rule 85 1 0) 2)
         (= (s-eval-rule 10 0 12) 2) (= (n-eval-rule 10 0 12) 2)
         (= (s-eval-rule 10 0 2) 0)  (= (n-eval-rule 10 0 2) 0))
    (display "KW_PARITY_OK\n")
    (exit 1))
EOF
"$PROTEUS_VM" -I "$TMP_DIR/slib" "$TMP_DIR/test_kw.scm" | grep -q "KW_PARITY_OK"
echo "  [PASS] AND/OR keywords match under --stream-cps and --no-stream-cps"

echo "=== [4/5] CWE-20 / CWE-22 Fail-Closed negative CLI tests ==="
check_neg() {
  expected_code="$1"; shift
  set +e
  "$TMP_DIR/mini_rulesc" "$MR_RULE" "$@" >/dev/null 2>"$TMP_DIR/neg.err"
  rc="$?"
  set -e
  if [ "$rc" -ne 1 ]; then
    echo "FAIL: expected exit=1 for '$*', got $rc" >&2
    cat "$TMP_DIR/neg.err" >&2
    exit 1
  fi
  grep -q "$expected_code" "$TMP_DIR/neg.err" || {
    echo "FAIL: missing $expected_code for '$*':" >&2
    cat "$TMP_DIR/neg.err" >&2
    exit 1
  }
}
check_neg "COGEN-INVALID-TARGET" --target=bogus -o "$TMP_DIR/bad"
check_neg "COGEN-INVALID-ARG" --target=shared --module-name=123bad -o "$TMP_DIR/bad.so"
check_neg "COGEN-INVALID-ARG" --target=shared --module-name="a;id" -o "$TMP_DIR/bad.so"
check_neg "COGEN-INVALID-ARG" --target=scheme-lib --scheme-lib-name=../evil -o "$TMP_DIR/bad.sld"
check_neg "COGEN-UNSAFE-PATH" --target=shared --module-name ok -o "../escape.so"
echo "  [PASS] all 5 CWE-20/CWE-22 negative tests rejected with exit=1"

echo "=== [5/5] Documentation relative-link hygiene ==="
for doc in examples/dsl/mini_rules/README.md examples/dsl/cti_ql/README.md; do
  test -s "$doc"
  if grep -nE "/root/|/workspace/|file:///" "$doc"; then
    echo "FAIL: absolute path detected in $doc" >&2
    exit 1
  fi
done
echo "  [PASS] examples/dsl/mini_rules & cti_ql READMEs clean (relative links only)"

echo "PASS: test_cogen_dslc_multi_target_export E2E (all 5 groups verified)"
