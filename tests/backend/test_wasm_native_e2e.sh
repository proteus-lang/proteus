#!/bin/sh
# =======================================================================
# E2E Test Suite: Native Wasm32 Backend (--target=wasm) &
# Zero-libc Embedded Cogen DSL Package (--emit-embedded-package, #1141)
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
DISC_SRC="examples/export/discount_rules.scm"
MR_INTERP="examples/dsl/mini_rules/rules_interp.scm"
MR_GRAM="examples/dsl/mini_rules/rules.peg"
MR_SAMPLE="examples/dsl/mini_rules/sample.rules"
TMP_DIR="$(mktemp -d /tmp/proteus_wasm_native_1141.XXXXXX)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "=== [1/3] Zero-toolchain native Wasm32 build (PATH=/nonexistent) ==="
PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" build --target=wasm -o "$TMP_DIR/loop.wasm" \
  -e '(let loop ((i 0) (acc 0)) (if (>= i 100) acc (loop (+ i 1) (+ acc i))))'
test -s "$TMP_DIR/loop.wasm"

PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" build --target=wasm32 -o "$TMP_DIR/loop32.wasm" \
  -e '(let loop ((i 0) (acc 0)) (if (>= i 100) acc (loop (+ i 1) (+ acc i))))'
cmp -s "$TMP_DIR/loop.wasm" "$TMP_DIR/loop32.wasm"

# Compare against native ELF output
"$PROTEUS" build --target=elf -o "$TMP_DIR/loop.elf" \
  -e '(let loop ((i 0) (acc 0)) (if (>= i 100) acc (loop (+ i 1) (+ acc i))))'
elf_out="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/loop.elf")"

node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const bytes = fs.readFileSync(process.argv[1]);
assert.ok(WebAssembly.validate(bytes), "loop.wasm must pass WebAssembly.validate");
const mod = await WebAssembly.compile(bytes);
assert.equal(WebAssembly.Module.imports(mod).length, 0, "must have 0 imports");
const inst = await WebAssembly.instantiate(mod, {});
const res = inst.exports.proteus_main();
assert.equal(res, 4950n, `expected 4950n, got ${res}`);
assert.equal(String(res), process.argv[2], "must match native ELF output");
console.log(`  [PASS] loop.wasm (${bytes.length} B, 0 imports, proteus_main=${res}, matches ELF=${process.argv[2]})`);
' "$TMP_DIR/loop.wasm" "$elf_out"

# Security check: CWE-22 path traversal rejected
if "$PROTEUS" build --target=wasm -o "$TMP_DIR/../evil_1141.wasm" -e '42' >/dev/null 2>&1; then
  echo "FAIL: unsafe output path was not rejected" >&2
  exit 1
fi
echo "  [PASS] CWE-22 unsafe output path rejected"

echo "=== [2/3] 1:1 ABI parity: --target=wasm vs --target=wasm-via-c (discount_rules.scm) ==="
PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" export --target=wasm --module-name discount -o "$TMP_DIR/libdiscount.wasm" "$DISC_SRC"
test -s "$TMP_DIR/libdiscount.wasm"
test -s "$TMP_DIR/libdiscount.h"
grep -q "discount_wasm_alloc" "$TMP_DIR/libdiscount.h"
grep -q "discount_eval_discount" "$TMP_DIR/libdiscount.h"

PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" build --target=wasm --module-name discount -o "$TMP_DIR/libdiscount_build.wasm" "$DISC_SRC"
cmp -s "$TMP_DIR/libdiscount.wasm" "$TMP_DIR/libdiscount_build.wasm"

node examples/export/wasm/test_wasm.mjs "$TMP_DIR/libdiscount.wasm"
node examples/export/wasm/test_wasi.mjs "$TMP_DIR/libdiscount.wasm"

# Security boundary check: negative alloc returns 0
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const bytes = fs.readFileSync(process.argv[1]);
const mod = await WebAssembly.compile(bytes);
const inst = await WebAssembly.instantiate(mod, {});
assert.equal(inst.exports.discount_wasm_alloc(-1), 0, "negative size must return NULL");
assert.equal(inst.exports.discount_wasm_alloc(300000), 0, "oversize alloc must return NULL");
console.log(`  [PASS] libdiscount.wasm native (${bytes.length} B) bounds checks verified`);
' "$TMP_DIR/libdiscount.wasm"

echo "=== [3/3] --emit-embedded-package E2E (mini_rules: Now vs ELF vs Wasm32 parity) ==="
PKG_DIR="$TMP_DIR/mini_rules_pkg"
"$PROTEUS" cogen "$MR_INTERP" --grammar "$MR_GRAM" --input "$MR_SAMPLE" \
  --module-name mini_rules --emit-embedded-package "$PKG_DIR"
for f in mini_rules_residual.scm mini_rules.elf mini_rules.wasm mini_rules.h package.sexp; do
  test -s "$PKG_DIR/$f"
done
grep -q "proteus-embedded-package" "$PKG_DIR/package.sexp"
grep -q "mini_rules_eval_rule" "$PKG_DIR/package.sexp"

# Verify parity across Now interpreter, Zero-libc ELF, and native Wasm32
check_case() {
  s="$1"; l="$2"; p="$3"; ext="$4"; exp="$5"
  set +e
  "$PROTEUS" run "$MR_INTERP" --grammar "$MR_GRAM" --input "$MR_SAMPLE" -- "$s" "$l" "$p" "$ext"
  now_rc=$?
  "$PKG_DIR/mini_rules.elf" "$s" "$l" "$p" "$ext"
  elf_rc=$?
  set -e
  if [ "$now_rc" -ne "$exp" ] || [ "$elf_rc" -ne "$exp" ]; then
    echo "FAIL: case ($s $l $p $ext) expected=$exp now=$now_rc elf=$elf_rc" >&2
    exit 1
  fi
}

check_case 503 250 443 1 2
check_case 200 10  22  1 1
check_case 200 10  443 0 0
check_case 500 201 80  0 2
check_case 499 250 22  0 0

node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const bytes = fs.readFileSync(process.argv[1]);
assert.ok(WebAssembly.validate(bytes), "mini_rules.wasm must validate");
const mod = await WebAssembly.compile(bytes);
assert.equal(WebAssembly.Module.imports(mod).length, 0, "mini_rules.wasm must have 0 imports");
const inst = await WebAssembly.instantiate(mod, {});
const ex = inst.exports;
const ctx = ex.mini_rules_ctx_create(8192, 1000n);
assert.ok(ctx !== 0);
const cases = [
  [503n, 250n, 443n, 1n, 2n],
  [200n, 10n,  22n,  1n, 1n],
  [200n, 10n,  443n, 0n, 0n],
  [500n, 201n, 80n,  0n, 2n],
  [499n, 250n, 22n,  0n, 0n],
];
for (const [s, l, p, e, exp] of cases) {
  const got = ex.mini_rules_eval_rule(ctx, s, l, p, e);
  assert.equal(got, exp, `case (${s},${l},${p},${e}): expected ${exp}, got ${got}`);
}
console.log(`  [PASS] mini_rules_pkg Now == ELF == Wasm32 (${bytes.length} B, 5/5 cases)`);
' "$PKG_DIR/mini_rules.wasm"

echo "PASS: test_wasm_native_e2e (all 3 groups verified)"
