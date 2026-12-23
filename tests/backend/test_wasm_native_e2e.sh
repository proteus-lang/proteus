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

echo "=== [4/4] Native Wasm32 copying GC, cooperative guard/raise & symtab (PATH=/nonexistent) ==="
cat >"$TMP_DIR/gc_exn_sym.scm" <<'EOF'
(!gc hybrid)
(define (tak x y z)
  (if (<= x y)
      z
      (tak (tak (- x 1) y z)
           (tak (- y 1) z x)
           (tak (- z 1) x y))))
(define (churn n acc)
  (if (= n 0)
      acc
      (let ((p (cons n (cons (+ n 1) '()))))
        (churn (- n 1) (+ acc (car p))))))
(define (boom)
  (raise 'outer))
(let* ((tak-res (tak 12 6 0))
       (churn-sum (churn 80000 0))
       (exn-res (guard (e ((eq? e 'outer) 77) (else 0))
                  (guard (e2 ((eq? e2 'inner) 1))
                    (boom))))
       (sym-ok (if (eq? 'proteus-wasm-ok 'proteus-wasm-ok) 1 0)))
  (if (and (= tak-res 1) (= churn-sum 3200040000) (= exn-res 77) (= sym-ok 1))
      42
      (+ (* tak-res 1000) (+ (* exn-res 10) sym-ok))))
EOF
PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/gc_exn_sym.wasm" "$TMP_DIR/gc_exn_sym.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const bytes = fs.readFileSync(process.argv[1]);
assert.ok(WebAssembly.validate(bytes), "gc_exn_sym.wasm must pass WebAssembly.validate");
const mod = await WebAssembly.compile(bytes);
const host = createProteusHost();
const inst = await WebAssembly.instantiate(mod, host.imports);
host.setMemory(inst.exports.memory);
const res = inst.exports.proteus_main();
assert.equal(res, 42n, `expected 42n (GC+exn+symtab), got ${res}`);
const pages = inst.exports.memory.buffer.byteLength / 65536;
assert.ok(pages <= 2048, `memory pages ${pages} exceeded 128 MiB cap (CWE-400)`);
const dv = new DataView(inst.exports.memory.buffer);
const mem = new Uint8Array(inst.exports.memory.buffer);
const symPtr = Number(dv.getBigUint64(0x41720, true));
const symCount = Number(dv.getBigUint64(0x41728, true));
assert.ok(symPtr >= 0x42000 && symCount > 0, `invalid proteus_symtab_bounds: ptr=${symPtr}, count=${symCount}`);
let found = false;
for (let i = 0; i < symCount; i++) {
  const sAddr = Number(dv.getBigUint64(symPtr + i * 16 + 8, true));
  let end = sAddr;
  while (end < mem.length && mem[end] !== 0) end++;
  const name = new TextDecoder().decode(mem.subarray(sAddr, end));
  if (name === "outer") { found = true; break; }
}
assert.ok(found, "outer missing from proteus_symtab_bounds");
console.log(`  [PASS] gc_exn_sym.wasm (${bytes.length} B, pages=${pages}, symtab=${symCount}, tak/churn/guard/symtab=OK)`);
' "$TMP_DIR/gc_exn_sym.wasm"

# CLI zero-toolchain canonical lib/core stdlib tree-shaker verification (Issue #1197)
cat >"$TMP_DIR/r7rs_shaker.scm" <<'EOF'
(define nums (list 1 2 3 4 5 6 7 8 9 10))
(define evens (filter even? nums))
(define squares (map (lambda (x) (* x x)) evens))
(define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))
(define joined (append (list 1 2) (list 3) (list 4 5)))
(if (and (= total 220)
         (= (length joined) 5)
         (string=? (symbol->string 'proteus-ssot) "proteus-ssot"))
    total
    -1)
EOF
PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/r7rs_shaker.wasm" "$TMP_DIR/r7rs_shaker.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const bytes = fs.readFileSync(process.argv[1]);
assert.ok(WebAssembly.validate(bytes), "r7rs_shaker.wasm must validate");
const mod = await WebAssembly.compile(bytes);
const host = createProteusHost();
const inst = await WebAssembly.instantiate(mod, host.imports);
host.setMemory(inst.exports.memory);
const res = inst.exports.proteus_main();
assert.equal(res, 220n, `expected 220n from CLI tree-shaken R7RS Wasm, got ${res}`);
console.log(`  [PASS] r7rs_shaker.wasm (${bytes.length} B, filter/even?/map/fold-left/3-arg append/symbol->string=220)`);
' "$TMP_DIR/r7rs_shaker.wasm"

echo "PASS: test_wasm_native_e2e (all 4 groups verified)"
