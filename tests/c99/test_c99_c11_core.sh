#!/usr/bin/env bash
# ==============================================================================
# Proteus C11 Core Syntax & Semantics E2E Suite (Issue #1257)
# Verifies native x86-64 compilation, execution, ELF sh_addralign, and Fail-Closed
# CLI rejections under -std=c11 / -std=gnu11 / -std=c99 / -std=c89.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(dirname "$(dirname "$SCRIPT_DIR")")"
ROOT_DIR="$(dirname "$PROTEUS_DIR")"
BUILD_DIR="$PROTEUS_DIR/build/test_c99_c11_core_$$"
DRIVER_RUNNER="$PROTEUS_DIR/build/c_driver_runner.scm"

if [ -x "$ROOT_DIR/.venv/bin/python" ]; then
    PYTHON="$ROOT_DIR/.venv/bin/python"
else
    PYTHON="python3"
fi

run_ucc() {
    if [ "${USE_GOSH:-0}" = "1" ] && command -v gosh >/dev/null 2>&1; then
        gosh -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I "$PROTEUS_DIR" -I "$ROOT_DIR" "$DRIVER_RUNNER" "$@"
    else
        PYTHONPATH="$ROOT_DIR" "$PYTHON" -m ilisp "$DRIVER_RUNNER" -- "$@"
    fi
}

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
trap 'rm -rf "$BUILD_DIR"' EXIT

PASS_COUNT=0

assert_ok() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        echo "  [PASS] $label"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  [FAIL] $label"
        "$@" || true
        exit 1
    fi
}

assert_fail() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        echo "  [FAIL] $label (expected non-zero exit)"
        exit 1
    else
        echo "  [PASS] $label"
        PASS_COUNT=$((PASS_COUNT + 1))
    fi
}

echo "========================================================================"
echo " Starting C11 Core Syntax & Semantics E2E Suite (Issue #1257)"
echo "========================================================================"

cat > "$BUILD_DIR/c11_e2e.c" << 'EOF'
#include <assert.h>
#include <stdalign.h>
#include <stdint.h>
#include <stdnoreturn.h>

typedef int wchar_t;
typedef uint16_t char16_t;
typedef uint32_t char32_t;

#if __STDC_VERSION__ != 201112L
#error "expected C11 __STDC_VERSION__"
#endif
#if !defined(__STDC_NO_THREADS__) || __STDC_NO_THREADS__ != 1
#error "expected __STDC_NO_THREADS__ == 1"
#endif
#if defined(__STDC_NO_VLA__)
#error "expected VLA enabled"
#endif
#if !defined(__has_builtin) || !__has_builtin(__builtin_expect) || __has_builtin(__no_such_builtin)
#error "bad __has_builtin"
#endif
#if !defined(__has_attribute) || !__has_attribute(__noreturn__) || __has_attribute(no_such_attr)
#error "bad __has_attribute"
#endif
#if !defined(__has_feature) || !__has_feature(c_static_assert) || __has_feature(c_thread_local)
#error "bad __has_feature"
#endif

static_assert(sizeof(wchar_t) == 4, "LP64 wchar_t");
_Static_assert(sizeof(L"abc") == 16, "wide literal sizeof");
_Static_assert(alignof(L"abc") == 4, "wide literal alignof");
_Static_assert(sizeof(u8"abc") == 4, "u8 literal sizeof");
_Static_assert(sizeof(u"\U0001F600") == 6, "u16 surrogate pair");
_Static_assert(sizeof(U"ab") == 12, "u32 literal sizeof");

typedef int my_int;
typedef int my_int;

alignas(64) int g_data_64 = 42;
alignas(64) int g_bss_64;

struct AlignedS {
    char c;
    alignas(32) int x;
};
_Static_assert(sizeof(struct AlignedS) == 64, "struct AlignedS size");
_Static_assert(alignof(struct AlignedS) == 32, "struct AlignedS align");

static int side_effect = 0;
static int bump(void) { side_effect += 1; return 1; }

static int take_wstr(const wchar_t *s) {
    return s[0] + s[1] + s[2] + s[3];
}

extern void exit(int);
noreturn void my_die(void) { exit(99); }

int main(void) {
    alignas(32) int local_32 = 11;
    alignas(64) int local_64 = 22;
    struct AlignedS local_s;
    local_s.c = 1;
    local_s.x = 55;
    static alignas(64) int s_local_64 = 33;
    int u = 1, U = 2, L = 3, u8 = 4;

    if (((uintptr_t)&g_data_64 % 64) != 0) return 1;
    if (((uintptr_t)&g_bss_64 % 64) != 0) return 2;
    if (((uintptr_t)&local_32 % 32) != 0) return 3;
    if (((uintptr_t)&local_64 % 64) != 0) return 4;
    if (((uintptr_t)&s_local_64 % 64) != 0) return 5;
    if (((uintptr_t)&local_s % 32) != 0 || ((uintptr_t)&local_s.x % 32) != 0 || local_s.x != 55) return 18;
    if (local_32 + local_64 + s_local_64 != 66) return 6;
    if (g_data_64 != 42 || g_bss_64 != 0) return 7;

    int g1 = _Generic(bump(), int: 10, default: 20);
    if (g1 != 10 || side_effect != 0) return 8;

    const wchar_t *ws = L"AB" "C";
    if (take_wstr(ws) != ('A' + 'B' + 'C')) return 9;
    if (((uintptr_t)ws % 4) != 0) return 10;

    const char16_t *u16 = u"A\U0001F600";
    if (u16[0] != 'A' || u16[1] != 0xD83D || u16[2] != 0xDE00 || u16[3] != 0) return 11;
    if (((uintptr_t)u16 % 2) != 0) return 12;

    const char32_t *u32 = U"Z\U0001F600";
    if (u32[0] != 'Z' || u32[1] != 0x1F600 || u32[2] != 0) return 13;

    wchar_t wa[] = L"hi";
    if (wa[0] != 'h' || wa[1] != 'i' || wa[2] != 0) return 14;

    char16_t sa[] = u"xy";
    if (sa[0] != 'x' || sa[1] != 'y' || sa[2] != 0) return 15;

    if (u'A' != 65 || U'\U0001F600' != 0x1F600 || L'Z' != 90) return 16;
    if (u + U + L + u8 != 10) return 17;

    return 0;
}
EOF

# 1. Compile object file & check ELF sh_addralign >= 64
assert_ok "Compile c11_e2e.c (-std=c11 -c)" run_ucc -std=c11 -c "$BUILD_DIR/c11_e2e.c" -o "$BUILD_DIR/c11_e2e.o"
if command -v readelf >/dev/null 2>&1; then
    DATA_ALIGN=$(readelf -S -W "$BUILD_DIR/c11_e2e.o" | awk '{for(i=1;i<=NF;i++) if($i==".data"){print $NF; exit}}')
    BSS_ALIGN=$(readelf -S -W "$BUILD_DIR/c11_e2e.o" | awk '{for(i=1;i<=NF;i++) if($i==".bss"){print $NF; exit}}')
    RODATA_ALIGN=$(readelf -S -W "$BUILD_DIR/c11_e2e.o" | awk '{for(i=1;i<=NF;i++) if($i==".rodata"){print $NF; exit}}')
    if [ "${DATA_ALIGN:-0}" -ge 64 ] && [ "${BSS_ALIGN:-0}" -ge 64 ] && [ "${RODATA_ALIGN:-0}" -ge 4 ]; then
        echo "  [PASS] ELF .rodata/.data/.bss sh_addralign (rodata=$RODATA_ALIGN, data=$DATA_ALIGN, bss=$BSS_ALIGN)"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  [FAIL] ELF .rodata/.data/.bss sh_addralign (rodata=${RODATA_ALIGN:-?}, data=${DATA_ALIGN:-?}, bss=${BSS_ALIGN:-?})"
        readelf -S -W "$BUILD_DIR/c11_e2e.o"
        exit 1
    fi
fi

# 2. Link & execute (-std=c11)
assert_ok "Link c11_e2e.o" cc "$BUILD_DIR/c11_e2e.o" -o "$BUILD_DIR/c11_e2e"
assert_ok "Execute c11_e2e (-std=c11)" "$BUILD_DIR/c11_e2e"

# 3. Link & execute with -std=gnu11 -O2
assert_ok "Compile c11_e2e.c (-std=gnu11 -O2 -c)" run_ucc -std=gnu11 -O2 -c "$BUILD_DIR/c11_e2e.c" -o "$BUILD_DIR/c11_e2e_o2.o"
assert_ok "Link c11_e2e_o2.o" cc "$BUILD_DIR/c11_e2e_o2.o" -o "$BUILD_DIR/c11_e2e_o2"
assert_ok "Execute c11_e2e_o2 (-std=gnu11 -O2)" "$BUILD_DIR/c11_e2e_o2"

# 4. -std=c99 & -std=c89 mode checks
cat > "$BUILD_DIR/check_c99.c" << 'EOF'
#if __STDC_VERSION__ != 199901L || defined(__STDC_NO_THREADS__)
#error "bad c99 macros"
#endif
int main(void) { return 0; }
EOF
assert_ok "Compile check_c99.c (-std=c99 -c)" run_ucc -std=c99 -c "$BUILD_DIR/check_c99.c" -o "$BUILD_DIR/check_c99.o"

cat > "$BUILD_DIR/check_c89.c" << 'EOF'
#ifdef __STDC_VERSION__
#error "c89 must not define __STDC_VERSION__"
#endif
int main(void) { return 0; }
EOF
assert_ok "Compile check_c89.c (-std=c89 -c)" run_ucc -std=c89 -c "$BUILD_DIR/check_c89.c" -o "$BUILD_DIR/check_c89.o"

# 5. Fail-Closed negative CLI tests
printf '_Static_assert(0, "boom");\nint main(void){return 0;}\n' > "$BUILD_DIR/neg_sa.c"
assert_fail "Fail-Closed: _Static_assert(0)" run_ucc -std=c11 -c "$BUILD_DIR/neg_sa.c" -o "$BUILD_DIR/neg_sa.o"

printf '_Alignas(3) int x;\nint main(void){return 0;}\n' > "$BUILD_DIR/neg_al.c"
assert_fail "Fail-Closed: _Alignas(3)" run_ucc -std=c11 -c "$BUILD_DIR/neg_al.c" -o "$BUILD_DIR/neg_al.o"

printf 'int main(void){return _Generic(1, int: 1, int: 2);}\n' > "$BUILD_DIR/neg_gen.c"
assert_fail "Fail-Closed: _Generic dup type" run_ucc -std=c11 -c "$BUILD_DIR/neg_gen.c" -o "$BUILD_DIR/neg_gen.o"

printf 'typedef int T; typedef long T;\nint main(void){return 0;}\n' > "$BUILD_DIR/neg_td.c"
assert_fail "Fail-Closed: conflicting typedef" run_ucc -std=c11 -c "$BUILD_DIR/neg_td.c" -o "$BUILD_DIR/neg_td.o"

printf 'void *p = L"a" u"b";\nint main(void){return 0;}\n' > "$BUILD_DIR/neg_str.c"
assert_fail "Fail-Closed: incompatible string prefixes" run_ucc -std=c11 -c "$BUILD_DIR/neg_str.c" -o "$BUILD_DIR/neg_str.o"

echo "------------------------------------------------------------------------"
echo " [RESULT] C11 Core E2E & Fail-Closed Suite: $PASS_COUNT passed"
echo "------------------------------------------------------------------------"
