#!/usr/bin/env bash
# ==============================================================================
# E2E Test Suite: Unified Native Wasm Backend & Builtin Linker (Issue #1418)
# Verifies ZERO clang / wasm-ld / ld.lld / gcc / cc / ld invocations across:
#   [1/5] -o out.wasm extension inference (plain + define-export)
#   [2/5] --target=wasm / wasm-via-c / wasm-js / wasm-js-via-c + -ENOSYS vs trap
#         + --emit-wat + (!emit-host-exports #t)
#   [3/5] --emit-bindings=python,rust,go,cpp & --emit-attestation parity
#   [4/5] Reproducible determinism (byte-for-byte identical)
#   [5/5] Fail-Closed security checks (CWE-22 paths & non-whitelisted imports)
# ==============================================================================
set -euo pipefail

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
DISC_SRC="examples/export/discount_rules.scm"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_wasm_unified_1418.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

MASK_BIN="$TMP_DIR/mask_bin"
mkdir -p "$MASK_BIN" "$TMP_DIR/g1" "$TMP_DIR/g2" "$TMP_DIR/g3" "$TMP_DIR/g4" "$TMP_DIR/g5"
for tool in clang wasm-ld ld.lld gcc cc ld; do
  cat > "$MASK_BIN/$tool" <<EOF
#!/bin/sh
echo "FORBIDDEN EXTERNAL TOOL INVOKED: $tool \$*" >&2
exit 99
EOF
  chmod +x "$MASK_BIN/$tool"
done

export PATH="$MASK_BIN:$PATH"
export PROTEUS_WASM_CC=/nonexistent
export PROTEUS_WASM_LD=/nonexistent

echo "=== [1/5] -o out.wasm extension inference (zero clang/wasm-ld) ==="
"$PROTEUS" build -o "$TMP_DIR/g1/plain.wasm" -e '(+ 20 22)'
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const bytes = fs.readFileSync(process.argv[1]);
assert.ok(WebAssembly.validate(bytes));
const mod = await WebAssembly.compile(bytes);
assert.equal(WebAssembly.Module.imports(mod).length, 0);
const inst = await WebAssembly.instantiate(mod, {});
assert.equal(inst.exports.proteus_main(), 42n);
console.log(`  [PASS] plain.wasm inferred as native 0-import wasm (${bytes.length} B)`);
' "$TMP_DIR/g1/plain.wasm"

"$PROTEUS" export --module-name discount -o "$TMP_DIR/g1/libdiscount.wasm" "$DISC_SRC"
test -s "$TMP_DIR/g1/libdiscount.h"
node examples/export/wasm/test_wasm.mjs "$TMP_DIR/g1/libdiscount.wasm"

echo "=== [2/5] --target=wasm / wasm-via-c / wasm-js / wasm-js-via-c parity ==="
"$PROTEUS" export --target=wasm --module-name discount -o "$TMP_DIR/g2/w_native.wasm" --emit-wat "$TMP_DIR/g2/w_native.wat" "$DISC_SRC"
"$PROTEUS" export --target=wasm-via-c --module-name discount -o "$TMP_DIR/g2/w_alias.wasm" --emit-wat "$TMP_DIR/g2/w_alias.wat" "$DISC_SRC"
cmp -s "$TMP_DIR/g2/w_native.wasm" "$TMP_DIR/g2/w_alias.wasm"
cmp -s "$TMP_DIR/g2/w_native.wat" "$TMP_DIR/g2/w_alias.wat"
cmp -s "$TMP_DIR/g2/w_native.h" "$TMP_DIR/g2/w_alias.h"
echo "  [PASS] --target=wasm and --target=wasm-via-c emit identical .wasm/.wat/.h"

# Unknown syscall: wasm-js traps, wasm-js-via-c returns -38 (-ENOSYS)
cat > "$TMP_DIR/g2/unk_sys.scm" <<'EOF'
(%to-fixnum (%raw-syscall (%to-raw 999) 0 0 0 0 0 0))
EOF
"$PROTEUS" build --target=wasm-js -o "$TMP_DIR/g2/js_trap.wasm" "$TMP_DIR/g2/unk_sys.scm"
"$PROTEUS" build --target=wasm-js-via-c -o "$TMP_DIR/g2/js_enosys.wasm" "$TMP_DIR/g2/unk_sys.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const mTrap = await WebAssembly.compile(fs.readFileSync(process.argv[1]));
const hTrap = createProteusHost();
const iTrap = await WebAssembly.instantiate(mTrap, hTrap.imports);
hTrap.setMemory(iTrap.exports.memory);
assert.throws(() => iTrap.exports.proteus_main(), WebAssembly.RuntimeError);

const mEnosys = await WebAssembly.compile(fs.readFileSync(process.argv[2]));
const hEnosys = createProteusHost();
const iEnosys = await WebAssembly.instantiate(mEnosys, hEnosys.imports);
hEnosys.setMemory(iEnosys.exports.memory);
assert.equal(iEnosys.exports.proteus_main(), -38n);
console.log("  [PASS] wasm-js traps & wasm-js-via-c returns -38 (-ENOSYS)");
' "$TMP_DIR/g2/js_trap.wasm" "$TMP_DIR/g2/js_enosys.wasm"

# Host Export Table ((!emit-host-exports #t))
cat > "$TMP_DIR/g2/hexp.scm" <<'EOF'
(!emit-host-exports #t)
(define (my-helper x) (+ x 1))
(let* ((bp (%get-hexp-bounds))
       (tbl (%raw-load bp 0))
       (cnt (%to-fixnum (%raw-load bp 8)))
       (ht (%get-host-export-table))
       (ht-cnt (%to-fixnum (%raw-load ht 0)))
       (name0 (if (> cnt 0) (%raw-load tbl 0) 0))
       (fn0 (if (> cnt 0) (%raw-load tbl 8) 0)))
  (display "cnt=") (display cnt) (newline)
  (if (and (> cnt 0) (= cnt ht-cnt) (not (= name0 0)) (not (= fn0 0)))
      (my-helper cnt)
      -1))
EOF
"$PROTEUS" build --target=wasm-js-via-c -o "$TMP_DIR/g2/hexp.wasm" "$TMP_DIR/g2/hexp.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const mod = await WebAssembly.compile(fs.readFileSync(process.argv[1]));
const h = createProteusHost();
const inst = await WebAssembly.instantiate(mod, h.imports);
h.setMemory(inst.exports.memory);
const r = inst.exports.proteus_main();
assert.ok(r > 1n, `expected cnt+1 > 1, got ${r}`);
console.log(`  [PASS] (!emit-host-exports #t) native Wasm table verified (count=${r - 1n})`);
' "$TMP_DIR/g2/hexp.wasm"

echo "=== [3/5] --emit-bindings & --emit-attestation parity ==="
"$PROTEUS" export --target=wasm --self-sast --verify-proofs --emit-attestation \
  --emit-bindings=python,rust,go,cpp --bindings-dir="$TMP_DIR/g3/bindings_native" \
  --module-name discount -o "$TMP_DIR/g3/discount_native.wasm" "$DISC_SRC"
"$PROTEUS" verify-attestation "$TMP_DIR/g3/discount_native.wasm" "$TMP_DIR/g3/discount.proteus-attestation.json"

"$PROTEUS" export --target=wasm-via-c --self-sast --verify-proofs --emit-attestation \
  --emit-bindings=python,rust,go,cpp --bindings-dir="$TMP_DIR/g3/bindings_alias" \
  --module-name discount -o "$TMP_DIR/g3/discount_alias.wasm" "$DISC_SRC"
for rel in python/discount.py rust/discount-sys/Cargo.toml go/discount.go cpp/discount.hpp; do
  test -s "$TMP_DIR/g3/bindings_native/$rel"
  test -s "$TMP_DIR/g3/bindings_alias/$rel"
done
echo "  [PASS] --emit-bindings (4 languages) & --emit-attestation verified on native wasm"

echo "=== [4/5] Reproducible determinism ==="
"$PROTEUS" export --target=wasm --module-name discount -o "$TMP_DIR/g4/run1.wasm" "$DISC_SRC"
"$PROTEUS" export --target=wasm --module-name discount -o "$TMP_DIR/g4/run2.wasm" "$DISC_SRC"
"$PROTEUS" export --target=wasm-via-c --module-name discount -o "$TMP_DIR/g4/run3.wasm" "$DISC_SRC"
cmp -s "$TMP_DIR/g4/run1.wasm" "$TMP_DIR/g4/run2.wasm"
cmp -s "$TMP_DIR/g4/run1.wasm" "$TMP_DIR/g4/run3.wasm"
echo "  [PASS] 3 independent builds byte-for-byte identical"

echo "=== [5/5] Fail-Closed security checks (CWE-22 & non-whitelisted imports) ==="
if "$PROTEUS" build --target=wasm -o "$TMP_DIR/g5/../evil.wasm" -e '42' >/dev/null 2>&1; then
  echo "FAIL: CWE-22 -o path accepted" >&2; exit 1
fi
if "$PROTEUS" build --target=wasm -o "$TMP_DIR/g5/ok.wasm" --emit-wat "$TMP_DIR/g5/../evil.wat" -e '42' >/dev/null 2>&1; then
  echo "FAIL: CWE-22 --emit-wat path accepted" >&2; exit 1
fi
if "$PROTEUS" export --target=wasm --emit-bindings=python --bindings-dir="$TMP_DIR/g5/../evil_b" --module-name discount -o "$TMP_DIR/g5/b.wasm" "$DISC_SRC" >/dev/null 2>&1; then
  echo "FAIL: CWE-22 --bindings-dir path accepted" >&2; exit 1
fi

node --input-type=module -e '
import fs from "node:fs";
const out = process.argv[1];
const uleb = (n) => {
  const b = [];
  do { let x = n & 0x7f; n >>>= 7; if (n) x |= 0x80; b.push(x); } while (n);
  return b;
};
const str = (s) => { const bs = Buffer.from(s, "utf8"); return [...uleb(bs.length), ...bs]; };
const sec = (id, payload) => [id, ...uleb(payload.length), ...payload];
const typeSec = sec(1, [1, 0x60, 0, 1, 0x7f]);
const impSec = sec(2, [1, ...str("env"), ...str("evil_import"), 0x00, 0x00]);
const funcSec = sec(3, [1, 0x00]);
const expSec = sec(7, [1, ...str("run"), 0x00, 0x01]);
const codeBody = [0x00, 0x10, 0x00, 0x0b];
const codeSec = sec(10, [1, ...uleb(codeBody.length), ...codeBody]);
const linkSec = sec(0, [...str("linking"), 0x02]);
fs.writeFileSync(out, Buffer.from([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00, ...typeSec, ...impSec, ...funcSec, ...expSec, ...codeSec, ...linkSec]));
' "$TMP_DIR/g5/evil_imp.o"
for mode in standalone wasm-js; do
  if "$PROTEUS" -e "(wasm-link-object-file-opts! \"$TMP_DIR/g5/evil_imp.o\" \"$TMP_DIR/g5/evil_${mode}.wasm\" '${mode})" >/dev/null 2>&1; then
    echo "FAIL: env.evil_import accepted in mode=${mode}" >&2; exit 1
  fi
done
echo "  [PASS] CWE-22 paths & env.evil_import rejected Fail-Closed"

echo "PASS: test_wasm_unified_zero_clang (all 5 groups verified)"
