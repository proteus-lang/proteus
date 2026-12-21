#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: Native Wasm32 Host-Abstracted Target (--target=wasm-js),
# Pure-Scheme WAT Preview (--emit-wat), & JS Host Shim (Issue #1188)
# =======================================================================
set -euo pipefail

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
TEST_MJS="examples/export/wasm/test_wasm_js.mjs"
MR_INTERP="examples/dsl/mini_rules/rules_interp.scm"
MR_GRAM="examples/dsl/mini_rules/rules.peg"
MR_SAMPLE="examples/dsl/mini_rules/sample.rules"
TMP_DIR="$(mktemp -d /tmp/proteus_wasm_js_1188.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "=== [1/4] Zero-toolchain --target=wasm-js & --target=wasm32-js build ==="
cat >"$TMP_DIR/basic.scm" <<'EOF'
(define (sum-to n)
  (let loop ((i 0) (acc 0))
    (if (> i n) acc (loop (+ i 1) (+ acc i)))))
(let ((s (sum-to 10)))
  (display "sum=") (display s) (newline)
  (display "add=") (display (+ 1 1)) (newline)
  (display "neg=") (display (- 0 7)) (newline)
  s)
EOF

PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/basic.wasm" --emit-wat "$TMP_DIR/basic.wat" "$TMP_DIR/basic.scm"
PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" build --target=wasm32-js -o "$TMP_DIR/basic32.wasm" --emit-wat="$TMP_DIR/basic32.wat" "$TMP_DIR/basic.scm"
cmp -s "$TMP_DIR/basic.wasm" "$TMP_DIR/basic32.wasm"
cmp -s "$TMP_DIR/basic.wat" "$TMP_DIR/basic32.wat"

# Confirm 0-import --target=wasm remains strictly zero-import
PATH=/nonexistent PROTEUS_WASM_CC=/nonexistent PROTEUS_WASM_LD=/nonexistent \
  "$PROTEUS" build --target=wasm -o "$TMP_DIR/standalone.wasm" -e '(+ 1 1)'
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const bytes = fs.readFileSync(process.argv[1]);
assert.ok(WebAssembly.validate(bytes));
const mod = await WebAssembly.compile(bytes);
assert.equal(WebAssembly.Module.imports(mod).length, 0);
const inst = await WebAssembly.instantiate(mod, {});
assert.equal(inst.exports.proteus_main(), 2n);
console.log(`  [PASS] standalone --target=wasm remains 0-import (${bytes.length} B)`);
' "$TMP_DIR/standalone.wasm"

echo "=== [2/4] Node.js host shim execution & bounds verification ==="
node "$TEST_MJS" basic "$TMP_DIR/basic.wasm"

cat >"$TMP_DIR/stdin.scm" <<'EOF'
(let* ((p (peek-char))
       (c1 (read-char))
       (c2 (read-char)))
  (write-char p)
  (write-char #\:)
  (write-char c1)
  (write-char #\:)
  (write-char c2)
  (newline)
  (+ (char->integer c1) (char->integer c2)))
EOF
PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/stdin.wasm" "$TMP_DIR/stdin.scm"
node "$TEST_MJS" stdin "$TMP_DIR/stdin.wasm"

cat >"$TMP_DIR/syscall_ok.scm" <<'EOF'
(let ((buf (make-bytevector 16 0)))
  (bytevector-u8-set! buf 0 83)
  (bytevector-u8-set! buf 1 89)
  (bytevector-u8-set! buf 2 83)
  (%raw-syscall (%to-raw 1) (%to-raw 1) (%ptr-add (%ptr-untag buf) 8) (%to-raw 3) 0 0 0)
  (let ((ts (make-bytevector 16 0)))
    (%to-fixnum (%raw-syscall (%to-raw 228) (%to-raw 1) (%ptr-add (%ptr-untag ts) 8) 0 0 0 0))))
EOF
PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/syscall_ok.wasm" "$TMP_DIR/syscall_ok.scm"
node "$TEST_MJS" syscall "$TMP_DIR/syscall_ok.wasm"

PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/syscall_trap.wasm" \
  -e '(%raw-syscall (%to-raw 999) 0 0 0 0 0 0)'
node "$TEST_MJS" trap "$TMP_DIR/syscall_trap.wasm"

# mini_rules exported under --target=wasm-js
"$PROTEUS" cogen "$MR_INTERP" --grammar "$MR_GRAM" --input "$MR_SAMPLE" \
  --module-name mini_rules --target=wasm-js --emit-embedded-package "$TMP_DIR/mr_pkg"
node "$TEST_MJS" mini_rules "$TMP_DIR/mr_pkg/mini_rules.wasm"

node "$TEST_MJS" host-bounds "$TMP_DIR/basic.wasm"

echo "=== [3/4] Pure-Scheme WAT preview parity & CWE-22 guards ==="
for tok in \
  "(module" \
  '(import "env" "proteus_host_write"' \
  '(import "env" "proteus_host_read"' \
  '(import "env" "proteus_host_clock_ns"' \
  '(import "env" "proteus_host_io"' \
  "(memory (;0;) 32)" \
  '(export "memory" (memory 0))' \
  '(export "scheme_entry" (func ' \
  '(export "proteus_main" (func ' \
  "(func (;"; do
  grep -Fq "$tok" "$TMP_DIR/basic.wat" || {
    echo "FAIL: basic.wat missing expected token: $tok" >&2
    exit 1
  }
done

# Standalone -o out.wat (zero external tools)
PATH=/nonexistent "$PROTEUS" build -o "$TMP_DIR/standalone.wat" -e '(+ 1 1)'
grep -Fq "(module" "$TMP_DIR/standalone.wat"
grep -Fq '(export "proteus_main" (func ' "$TMP_DIR/standalone.wat"
if grep -Fq "(import " "$TMP_DIR/standalone.wat"; then
  echo "FAIL: standalone.wat must not contain imports" >&2
  exit 1
fi
echo "  [PASS] WAT preview matches binary imports/exports ($(wc -l < "$TMP_DIR/basic.wat") lines)"

# CWE-22 traversal guards on -o and --emit-wat
if "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/../evil_1188.wasm" -e '42' >/dev/null 2>&1; then
  echo "FAIL: unsafe -o path was not rejected" >&2
  exit 1
fi
if "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/ok.wasm" --emit-wat "$TMP_DIR/../evil_1188.wat" -e '42' >/dev/null 2>&1; then
  echo "FAIL: unsafe --emit-wat path was not rejected" >&2
  exit 1
fi
echo "  [PASS] CWE-22 unsafe -o / --emit-wat paths rejected"

echo "=== [4/4] Fail-closed rejection of I/O & syscall in 0-import --target=wasm ==="
if PATH=/nonexistent "$PROTEUS" build --target=wasm -o "$TMP_DIR/bad_sys.wasm" \
  -e '(%raw-syscall 1 1 0 0 0 0 0)' >/dev/null 2>&1; then
  echo "FAIL: standalone --target=wasm must reject %syscall" >&2
  exit 1
fi
if PATH=/nonexistent "$PROTEUS" build --target=wasm -o "$TMP_DIR/bad_io.wasm" \
  -e '(write-char #\A)' >/dev/null 2>&1; then
  echo "FAIL: standalone --target=wasm must reject %c-call I/O" >&2
  exit 1
fi
echo "  [PASS] standalone --target=wasm rejects %syscall and %c-call fail-closed"

echo "PASS: test_wasm_js_e2e (all 4 groups verified)"
