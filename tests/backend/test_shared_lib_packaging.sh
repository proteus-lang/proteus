#!/bin/sh
# =======================================================================
# E2E Test Suite: Cross-OS Shared Library (.so/.dylib/.dll) &
# CMake / pkg-config Export Packaging (Issue #1326)
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
MODULAR="./build/proteus-modular"
SRC="examples/export/discount_rules.scm"
TMP_DIR="$(mktemp -d /tmp/proteus_pkg_1326.XXXXXX)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

mkdir -p "$TMP_DIR/linux" "$TMP_DIR/win" "$TMP_DIR/mac" "$TMP_DIR/infer" "$TMP_DIR/consumer"

echo "=== [1/6] Linux .so real build + SONAME + version script + nm -D hygiene ==="
"$PROTEUS" export --target=shared --target-os=linux --emit-build-files=cmake,pkgconfig \
  --module-name discount -o "$TMP_DIR/linux/libdiscount.so" "$SRC"

test -s "$TMP_DIR/linux/libdiscount.so"
test -L "$TMP_DIR/linux/libdiscount.so.0"
test -s "$TMP_DIR/linux/libdiscount.h"
test -s "$TMP_DIR/linux/libdiscount.map"
test -s "$TMP_DIR/linux/ProteusDiscountConfig.cmake"
test -s "$TMP_DIR/linux/discount.pc"

READELF_OUT="$(readelf -d "$TMP_DIR/linux/libdiscount.so")"
echo "$READELF_OUT" | grep -q "SONAME.*\[libdiscount\.so\.0\]" || {
  echo "FAIL: missing SONAME libdiscount.so.0 in readelf -d:" >&2
  echo "$READELF_OUT" >&2
  exit 1
}

grep -q "global:" "$TMP_DIR/linux/libdiscount.map"
grep -q "local:" "$TMP_DIR/linux/libdiscount.map"
grep -q "discount_eval_discount;" "$TMP_DIR/linux/libdiscount.map"
grep -q "discount_ctx_create;" "$TMP_DIR/linux/libdiscount.map"

SYMS="$(nm -D --defined-only "$TMP_DIR/linux/libdiscount.so" | awk '{print $3}' | grep -v '^_' || true)"
BAD_SYMS="$(echo "$SYMS" | grep -v '^discount_' | grep -v '^$' || true)"
if [ -n "$BAD_SYMS" ]; then
  echo "FAIL: leaked non-discount dynamic symbols in libdiscount.so:" >&2
  echo "$BAD_SYMS" >&2
  exit 1
fi
echo "  [PASS] Linux .so SONAME, .map version script, symlink, and nm -D hygiene verified"

echo "=== [2/6] External consumer C99 build/run from generated .pc & CMake config ==="
grep -q "add_library(Proteus::discount SHARED IMPORTED)" "$TMP_DIR/linux/ProteusDiscountConfig.cmake"
grep -q 'INTERFACE_INCLUDE_DIRECTORIES "${CMAKE_CURRENT_LIST_DIR}"' "$TMP_DIR/linux/ProteusDiscountConfig.cmake"
grep -q 'IMPORTED_LOCATION "${CMAKE_CURRENT_LIST_DIR}/libdiscount.so"' "$TMP_DIR/linux/ProteusDiscountConfig.cmake"
grep -q 'IMPORTED_SONAME "libdiscount.so.0"' "$TMP_DIR/linux/ProteusDiscountConfig.cmake"
if grep -q "$TMP_DIR" "$TMP_DIR/linux/ProteusDiscountConfig.cmake"; then
  echo "FAIL: CMake config must be relocatable (no absolute temp path)" >&2
  exit 1
fi
if grep -q "$TMP_DIR" "$TMP_DIR/linux/discount.pc"; then
  echo "FAIL: pkg-config .pc must be relocatable (no absolute temp path)" >&2
  exit 1
fi
grep -q '^Name: discount$' "$TMP_DIR/linux/discount.pc"
grep -q '^Libs: -L\${libdir} -ldiscount$' "$TMP_DIR/linux/discount.pc"
grep -q '^Libs.private: -lm$' "$TMP_DIR/linux/discount.pc"
grep -q '^Cflags: -I\${includedir}$' "$TMP_DIR/linux/discount.pc"

cat > "$TMP_DIR/consumer/host_app.c" << 'EOF'
#include <stdio.h>
#include "libdiscount.h"
int main(void) {
    proteus_ctx_t *ctx = discount_ctx_create(65536, 1000);
    if (!ctx) return 1;
    int64_t v2 = discount_eval_discount(ctx, 2, 1000);
    int64_t v1 = discount_eval_discount(ctx, 1, 1000);
    int64_t bad = discount_eval_discount(NULL, 2, 1000);
    discount_ctx_destroy(ctx);
    if (v2 != 800 || v1 != 900 || bad != PROTEUS_ERR_INVALID_ARG) {
        fprintf(stderr, "FAIL: v2=%lld v1=%lld bad=%lld\n",
                (long long)v2, (long long)v1, (long long)bad);
        return 2;
    }
    return 0;
}
EOF

if command -v pkg-config >/dev/null 2>&1; then
  PC_CFLAGS="$(PKG_CONFIG_PATH="$TMP_DIR/linux" pkg-config --cflags discount)"
  PC_LIBS="$(PKG_CONFIG_PATH="$TMP_DIR/linux" pkg-config --libs discount)"
else
  PC_DIR="$TMP_DIR/linux"
  PC_CFLAGS="$(sed -n 's/^Cflags: //p' "$TMP_DIR/linux/discount.pc" | sed "s|\${includedir}|$PC_DIR|g")"
  PC_LIBS="$(sed -n 's/^Libs: //p' "$TMP_DIR/linux/discount.pc" | sed "s|\${libdir}|$PC_DIR|g")"
fi

# shellcheck disable=SC2086
gcc -O2 -std=c99 $PC_CFLAGS "$TMP_DIR/consumer/host_app.c" $PC_LIBS \
  "-Wl,-rpath,$TMP_DIR/linux" -o "$TMP_DIR/consumer/host_app"
"$TMP_DIR/consumer/host_app"

if command -v cmake >/dev/null 2>&1; then
  mkdir -p "$TMP_DIR/cmake_consumer/build"
  cat > "$TMP_DIR/cmake_consumer/CMakeLists.txt" << 'EOF'
cmake_minimum_required(VERSION 3.16)
project(proteus_consumer C)
find_package(ProteusDiscount REQUIRED CONFIG)
add_executable(host_app ../consumer/host_app.c)
target_link_libraries(host_app PRIVATE Proteus::discount)
set_target_properties(host_app PROPERTIES BUILD_RPATH "$<TARGET_FILE_DIR:Proteus::discount>")
EOF
  cmake -S "$TMP_DIR/cmake_consumer" -B "$TMP_DIR/cmake_consumer/build" \
    -DCMAKE_PREFIX_PATH="$TMP_DIR/linux" \
    -DProteusDiscount_DIR="$TMP_DIR/linux" >/dev/null
  cmake --build "$TMP_DIR/cmake_consumer/build" >/dev/null
  "$TMP_DIR/cmake_consumer/build/host_app"
  echo "  [PASS] External CMake + pkg-config consumer build/run passed"
else
  echo "  [PASS] External pkg-config/Make consumer build/run passed (cmake binary absent; config structure verified)"
fi

echo "=== [3/6] Windows .dll mock argv + header macro + MinGW PE32+ cross-build ==="
cat > "$TMP_DIR/mock_cc.sh" << 'EOF'
#!/bin/sh
OUT=""
printf '%s\n' "$@" > "$MOCK_ARGV_FILE"
PREV=""
for a in "$@"; do
  if [ "$PREV" = "-o" ]; then
    OUT="$a"
  fi
  PREV="$a"
done
if [ -n "$OUT" ]; then
  printf 'STUB' > "$OUT"
fi
exit 0
EOF
chmod +x "$TMP_DIR/mock_cc.sh"

MOCK_ARGV_FILE="$TMP_DIR/win_argv.txt" \
  PROTEUS_CC_HOST="$TMP_DIR/mock_cc.sh" \
  "$PROTEUS" export --target=shared --emit-build-files=cmake,pkgconfig \
  --module-name discount -o "$TMP_DIR/win/mock_discount.dll" "$SRC"

grep -qx -- "-shared" "$TMP_DIR/win_argv.txt"
grep -qx -- "-DPROTEUS_BUILD_DLL" "$TMP_DIR/win_argv.txt"
grep -q -- "^-Wl,--out-implib,$TMP_DIR/win/mock_discount\.dll\.a$" "$TMP_DIR/win_argv.txt"
grep -q -- "^-Wl,--output-def,$TMP_DIR/win/mock_discount\.def$" "$TMP_DIR/win_argv.txt"
if grep -qx -- "-fPIC" "$TMP_DIR/win_argv.txt"; then
  echo "FAIL: Windows .dll argv must not contain -fPIC" >&2
  exit 1
fi
if grep -qx -- "-lm" "$TMP_DIR/win_argv.txt"; then
  echo "FAIL: Windows .dll argv must not contain -lm" >&2
  exit 1
fi
grep -q 'IMPORTED_IMPLIB "${CMAKE_CURRENT_LIST_DIR}/mock_discount.dll.a"' "$TMP_DIR/win/ProteusDiscountConfig.cmake"
grep -q '#    ifdef PROTEUS_BUILD_DLL' "$TMP_DIR/win/mock_discount.h"
grep -q '__declspec(dllexport)' "$TMP_DIR/win/mock_discount.h"
grep -q '__declspec(dllimport)' "$TMP_DIR/win/mock_discount.h"

if [ -x /usr/bin/x86_64-w64-mingw32-gcc ]; then
  PROTEUS_CC_HOST=/usr/bin/x86_64-w64-mingw32-gcc \
    "$PROTEUS" export --target=shared --emit-build-files=cmake,pkgconfig \
    --module-name discount -o "$TMP_DIR/win/libdiscount.dll" "$SRC"
  test -s "$TMP_DIR/win/libdiscount.dll"
  test -s "$TMP_DIR/win/libdiscount.dll.a"
  test -s "$TMP_DIR/win/libdiscount.def"
  head -c 2 "$TMP_DIR/win/libdiscount.dll" | grep -q "^MZ$" || {
    echo "FAIL: libdiscount.dll does not start with PE/MZ magic" >&2
    exit 1
  }
  grep -q "discount_eval_discount" "$TMP_DIR/win/libdiscount.def"
  grep -q "discount_ctx_create" "$TMP_DIR/win/libdiscount.def"
  grep -q 'IMPORTED_IMPLIB "${CMAKE_CURRENT_LIST_DIR}/libdiscount.dll.a"' "$TMP_DIR/win/ProteusDiscountConfig.cmake"
  # Compile & link a Windows PE consumer WITHOUT -DPROTEUS_BUILD_DLL to prove dllimport works
  /usr/bin/x86_64-w64-mingw32-gcc -O2 -std=c99 \
    -I"$TMP_DIR/win" "$TMP_DIR/consumer/host_app.c" \
    "$TMP_DIR/win/libdiscount.dll.a" -o "$TMP_DIR/win/host_app.exe"
  test -s "$TMP_DIR/win/host_app.exe"
  echo "  [PASS] Windows PE32+ .dll + .dll.a + .def + dllimport consumer verified (MinGW)"
else
  echo "  [PASS] Windows .dll mock argv + header + CMake verified (mingw32-gcc absent)"
fi

echo "=== [4/6] macOS .dylib mock argv (@rpath, -dynamiclib, zero -shared/-Wl,-soname) ==="
MOCK_ARGV_FILE="$TMP_DIR/mac_argv.txt" \
  PROTEUS_CC_HOST="$TMP_DIR/mock_cc.sh" \
  "$PROTEUS" export --target=shared --emit-build-files=cmake,pkgconfig \
  --module-name discount -o "$TMP_DIR/mac/libdiscount.dylib" "$SRC"

grep -qx -- "-dynamiclib" "$TMP_DIR/mac_argv.txt"
grep -qx -- "-fvisibility=hidden" "$TMP_DIR/mac_argv.txt"
grep -qx -- "-install_name" "$TMP_DIR/mac_argv.txt"
grep -qx -- "@rpath/libdiscount.dylib" "$TMP_DIR/mac_argv.txt"
if grep -qx -- "-shared" "$TMP_DIR/mac_argv.txt"; then
  echo "FAIL: macOS .dylib argv must not contain -shared" >&2
  exit 1
fi
if grep -q -- "^-Wl,-soname" "$TMP_DIR/mac_argv.txt"; then
  echo "FAIL: macOS .dylib argv must not contain -Wl,-soname" >&2
  exit 1
fi
if grep -qx -- "-lm" "$TMP_DIR/mac_argv.txt"; then
  echo "FAIL: macOS .dylib argv must not contain -lm" >&2
  exit 1
fi
grep -q 'IMPORTED_LOCATION "${CMAKE_CURRENT_LIST_DIR}/libdiscount.dylib"' "$TMP_DIR/mac/ProteusDiscountConfig.cmake"
if grep -q 'IMPORTED_IMPLIB' "$TMP_DIR/mac/ProteusDiscountConfig.cmake"; then
  echo "FAIL: macOS CMake config must not emit IMPORTED_IMPLIB" >&2
  exit 1
fi
grep -q '^Libs: -L\${libdir} -ldiscount$' "$TMP_DIR/mac/discount.pc"

# Also check explicit --target-os=macos overrides non-.dylib filename extension
MOCK_ARGV_FILE="$TMP_DIR/mac_explicit_argv.txt" \
  PROTEUS_CC_HOST="$TMP_DIR/mock_cc.sh" \
  "$PROTEUS" export --target=shared --target-os=macos \
  --module-name discount -o "$TMP_DIR/mac/libdiscount_custom.bin" "$SRC"
grep -qx -- "-dynamiclib" "$TMP_DIR/mac_explicit_argv.txt"
grep -qx -- "@rpath/libdiscount.dylib" "$TMP_DIR/mac_explicit_argv.txt"
echo "  [PASS] macOS .dylib argv + auto-detect + explicit override + CMake/.pc verified"

echo "=== [5/6] Extension inference (.dll -> shared) via build/proteus-modular ==="
MOCK_ARGV_FILE="$TMP_DIR/infer_argv.txt" \
  PROTEUS_CC_HOST="$TMP_DIR/mock_cc.sh" \
  "$MODULAR" --module-name discount -o "$TMP_DIR/infer/libdiscount.dll" "$SRC"
grep -qx -- "-shared" "$TMP_DIR/infer_argv.txt"
grep -qx -- "-DPROTEUS_BUILD_DLL" "$TMP_DIR/infer_argv.txt"
echo "  [PASS] build/proteus-modular infers .dll -> shared/windows"

echo "=== [6/6] Security Fail-Closed negative tests (CWE-20, CWE-22, CWE-78) ==="
expect_fail() {
  LABEL="$1"
  PATTERN="$2"
  shift 2
  ERR_FILE="$TMP_DIR/neg_err.txt"
  if "$@" 2>"$ERR_FILE"; then
    echo "FAIL [$LABEL]: expected non-zero exit" >&2
    exit 1
  fi
  if [ -n "$PATTERN" ] && ! grep -q "$PATTERN" "$ERR_FILE"; then
    echo "FAIL [$LABEL]: expected pattern '$PATTERN' in stderr:" >&2
    cat "$ERR_FILE" >&2
    exit 1
  fi
}

expect_fail "bad-target-os" "CWE-20" \
  "$PROTEUS" export --target=shared --target-os=freebsd -o "$TMP_DIR/bad.so" "$SRC"
expect_fail "empty-target-os" "CWE-20" \
  "$PROTEUS" export --target=shared --target-os= -o "$TMP_DIR/bad.so" "$SRC"
expect_fail "bad-emit-build-files" "CWE-20" \
  "$PROTEUS" export --target=shared --emit-build-files=ninja -o "$TMP_DIR/bad.so" "$SRC"
expect_fail "trailing-comma-build-files" "CWE-20" \
  "$PROTEUS" export --target=shared --emit-build-files=cmake, -o "$TMP_DIR/bad.so" "$SRC"
expect_fail "cwe22-traversal" "CWE-22" \
  "$PROTEUS" export --target=shared -o "$TMP_DIR/../escape_1326.so" "$SRC"
test ! -e "$TMP_DIR/../escape_1326.so"

INJ_MARK="$TMP_DIR/cwe78_pwned"
expect_fail "cwe78-semicolon" "CWE-78" \
  "$PROTEUS" export --target=shared -o "$TMP_DIR/libbad;touch $INJ_MARK.so" "$SRC"
expect_fail "cwe78-cmdsubst" "CWE-78" \
  "$PROTEUS" export --target=shared -o "$TMP_DIR/lib\$(touch $INJ_MARK).so" "$SRC"
test ! -e "$INJ_MARK"
echo "  [PASS] CWE-20 / CWE-22 / CWE-78 negative tests rejected Fail-Closed"

echo "PASS: test_shared_lib_packaging (all 6 groups verified)"
