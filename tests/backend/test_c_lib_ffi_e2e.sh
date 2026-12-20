#!/bin/sh
# =======================================================================
# E2E Test Suite: C ABI Library Export & 3-Language FFI (#1138)
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
SRC="examples/export/discount_rules.scm"
TMP_DIR="$(mktemp -d /tmp/proteus_ffi_1138.XXXXXX)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "=== [1/6] --target=c-lib emits .c + .h without main() ==="
"$PROTEUS" export --target=c-lib --module-name discount -o "$TMP_DIR/libdiscount_static" "$SRC"
test -s "$TMP_DIR/libdiscount_static.c"
test -s "$TMP_DIR/libdiscount_static.h"
if grep -qE "^int main\(" "$TMP_DIR/libdiscount_static.c"; then
  echo "FAIL: c-lib output must not define main()" >&2
  exit 1
fi
grep -q "PROTEUS_MOD_DISCOUNT_H" "$TMP_DIR/libdiscount_static.h"
grep -q 'extern "C"' "$TMP_DIR/libdiscount_static.h"
echo "  [PASS] c-lib generated clean .c + .h (no main)"

echo "=== [2/6] --target=shared emits .so with hidden internal symbols ==="
"$PROTEUS" export --target=shared --module-name discount -o "$TMP_DIR/libdiscount.so" "$SRC"
test -s "$TMP_DIR/libdiscount.so"
test -s "$TMP_DIR/libdiscount.h"
SYMS="$(nm -D --defined-only "$TMP_DIR/libdiscount.so" | awk '{print $3}' | grep -v '^_' || true)"
BAD_SYMS="$(echo "$SYMS" | grep -v '^discount_' | grep -v '^$' || true)"
if [ -n "$BAD_SYMS" ]; then
  echo "FAIL: leaked non-discount dynamic symbols:" >&2
  echo "$BAD_SYMS" >&2
  exit 1
fi
echo "  [PASS] nm -D symbol hygiene clean (only discount_* exported)"

echo "=== [3/6] Python ctypes FFI E2E ==="
python3 examples/export/python/test_ffi.py "$TMP_DIR/libdiscount.so"

echo "=== [4/6] Go cgo FFI E2E ==="
cp examples/export/go/main.go "$TMP_DIR/main.go"
(cd "$TMP_DIR" && printf 'module proteus_ffi_go\ngo 1.21\n' > go.mod && CGO_ENABLED=1 LD_LIBRARY_PATH="$TMP_DIR" go run main.go)

echo "=== [5/6] Rust extern \"C\" FFI E2E ==="
rustc -O examples/export/rust/main.rs -L "$TMP_DIR" -ldiscount -C "link-arg=-Wl,-rpath,$TMP_DIR" -o "$TMP_DIR/rust_ffi_bin"
"$TMP_DIR/rust_ffi_bin"

echo "=== [6/6] Direct build/proteus-modular --target=shared parity ==="
./build/proteus-modular --target=shared --module-name discount -o "$TMP_DIR/libdiscount2.so" "$SRC"
test -s "$TMP_DIR/libdiscount2.so"
python3 examples/export/python/test_ffi.py "$TMP_DIR/libdiscount2.so"

echo "PASS: test_c_lib_ffi_e2e (all 6 groups verified)"
