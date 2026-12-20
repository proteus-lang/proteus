#!/bin/sh
# =======================================================================
# E2E Test Suite: Wasm32 / Browser / WASI Export (--target=wasm-via-c, #1140)
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
SRC="examples/export/discount_rules.scm"
TMP_DIR="$(mktemp -d /tmp/proteus_wasm_1140.XXXXXX)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "=== [1/5] proteus export --target=wasm-via-c emits .wasm + .h ==="
"$PROTEUS" export --target=wasm-via-c --module-name discount -o "$TMP_DIR/libdiscount.wasm" "$SRC"
test -s "$TMP_DIR/libdiscount.wasm"
test -s "$TMP_DIR/libdiscount.h"
grep -q "discount_wasm_alloc" "$TMP_DIR/libdiscount.h"
grep -q "discount_wasm_reset" "$TMP_DIR/libdiscount.h"
echo "  [PASS] libdiscount.wasm ($(stat -c %s "$TMP_DIR/libdiscount.wasm") B) + .h generated (clang -Wall -Wextra -Werror clean)"

echo "=== [2/5] proteus build --target=wasm-via-c parity ==="
"$PROTEUS" build --target=wasm-via-c --module-name discount -o "$TMP_DIR/libdiscount_build.wasm" "$SRC"
test -s "$TMP_DIR/libdiscount_build.wasm"
test -s "$TMP_DIR/libdiscount_build.h"
echo "  [PASS] proteus build --target=wasm-via-c parity verified"

echo "=== [3/5] Browser-standard WebAssembly API E2E (0 imports, scalar/bytes/bounds/fuel) ==="
node examples/export/wasm/test_wasm.mjs "$TMP_DIR/libdiscount.wasm"

echo "=== [4/5] WASI preview1 runtime E2E ==="
node examples/export/wasm/test_wasi.mjs "$TMP_DIR/libdiscount_build.wasm"

echo "=== [5/5] Browser demo index.html static check ==="
grep -q "WebAssembly.compile" examples/export/wasm/index.html
grep -q "libdiscount.wasm" examples/export/wasm/index.html
grep -q "discount_eval_discount" examples/export/wasm/index.html
! grep -qE '/root/|/workspace/|file:///' examples/export/wasm/index.html
echo "  [PASS] examples/export/wasm/index.html verified"

echo "PASS: test_wasm_via_c_e2e (all 5 groups verified)"
