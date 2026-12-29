#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR"

TMP_DIR="$ROOT_DIR/build/tests/test_c99_sra_e2e_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

CC_BIN="$ROOT_DIR/bin/proteus-cc"
GCC_BIN="${CC:-gcc}"

cat <<'EOF' > "$TMP_DIR/sra_test.c"
#include <stdio.h>
#include <string.h>
#include <setjmp.h>

struct Pair { int x; int y; long z; };
struct Outer { struct Pair inner; int tag; };
union Pun { long l; int i; };
struct Bits { unsigned int a : 5; unsigned int b : 11; int c; };

__attribute__((noinline))
long loop_struct(int n, int init) {
    struct Pair p = { init, 1, 0 };
    for (int i = 0; i < n; i++) {
        p.x += i;
        p.y += 2;
        p.z += (long)p.x + (long)p.y;
    }
    return p.z;
}

__attribute__((noinline))
long nested_loop_struct(int n) {
    struct Outer o;
    o.inner.x = 1;
    o.inner.y = 2;
    o.inner.z = 0;
    o.tag = 3;
    for (int i = 0; i < n; i++) {
        o.inner.x += 1;
        o.inner.y += i;
        o.inner.z += (long)o.inner.x + (long)o.inner.y + o.tag;
    }
    return o.inner.z;
}

__attribute__((noinline))
void mutate_ptr(struct Pair *p) { p->x += 100; p->z += p->x; }

__attribute__((noinline))
long escaped_struct(int n) {
    struct Pair p = { 1, 2, 3 };
    for (int i = 0; i < n; i++) {
        mutate_ptr(&p);
    }
    return p.x + p.y + p.z;
}

__attribute__((noinline))
long union_pun_struct(int n) {
    union Pun u;
    u.l = 0;
    for (int i = 0; i < n; i++) {
        u.i += 3;
        u.l += 0x100000000L;
    }
    return u.l + u.i;
}

__attribute__((noinline))
long bitfield_struct(int n) {
    struct Bits b = { 1, 2, 0 };
    for (int i = 0; i < n; i++) {
        b.a = (unsigned int)((b.a + i) & 31);
        b.b = (unsigned int)((b.b + 3) & 2047);
        b.c += (int)(b.a + b.b);
    }
    return b.c + (int)b.a + (int)b.b;
}

__attribute__((noinline))
long memcpy_struct(int n) {
    struct Pair src = { 4, 5, 6 };
    struct Pair dst = { 0, 0, 0 };
    memcpy(&dst, &src, sizeof(dst));
    for (int i = 0; i < n; i++) {
        dst.x += 1;
        dst.z += dst.x;
    }
    return dst.x + dst.y + dst.z;
}

__attribute__((noinline))
long setjmp_struct(int flag) {
    jmp_buf env;
    volatile int x = 1;
    struct Pair p = { 10, 20, 30 };
    if (setjmp(env) == 0) {
        p.x += flag;
        x = 2;
        longjmp(env, 1);
    }
    return p.x + p.y + p.z + x;
}

int main(void) {
    long r1 = loop_struct(20, 5);
    long r2 = nested_loop_struct(15);
    long r3 = escaped_struct(4);
    long r4 = union_pun_struct(5);
    long r5 = bitfield_struct(12);
    long r6 = memcpy_struct(7);
    long r7 = setjmp_struct(9);
    printf("%ld,%ld,%ld,%ld,%ld,%ld,%ld\n", r1, r2, r3, r4, r5, r6, r7);
    return 0;
}
EOF

echo "=== Running C99 Local Struct SRA E2E & Stack Load/Store Reduction (#1298) ==="
"$GCC_BIN" -std=c99 -O0 "$TMP_DIR/sra_test.c" -o "$TMP_DIR/sra_gcc0"
"$GCC_BIN" -std=c99 -O2 "$TMP_DIR/sra_test.c" -o "$TMP_DIR/sra_gcc2"
"$CC_BIN" -O0 "$TMP_DIR/sra_test.c" -o "$TMP_DIR/sra_o0"
"$CC_BIN" -O2 -S "$TMP_DIR/sra_test.c" -o "$TMP_DIR/sra_o2.s"
"$CC_BIN" -O2 "$TMP_DIR/sra_test.c" -o "$TMP_DIR/sra_o2"

EXP0="$("$TMP_DIR/sra_gcc0")"
EXP2="$("$TMP_DIR/sra_gcc2")"
GOT_O0="$("$TMP_DIR/sra_o0")"
GOT_O2="$("$TMP_DIR/sra_o2")"
echo "  gcc -O0: $EXP0"
echo "  gcc -O2: $EXP2"
echo "  -O0:     $GOT_O0"
echo "  -O2:     $GOT_O2"
# Defined functions r1..r6 must match GCC -O2 identically.
EXP2_DEF="${EXP2%,*}"
GOT_O0_DEF="${GOT_O0%,*}"
GOT_O2_DEF="${GOT_O2%,*}"
test "$EXP2_DEF" = "$GOT_O0_DEF"
test "$EXP2_DEF" = "$GOT_O2_DEF"
# All 7 (incl. setjmp_struct whose non-volatile p.x is indeterminate under C99 §7.13.2.1p3
# when promoted, so GCC -O2 yields 62 while Fail-Closed stack layout yields 71) must match gcc -O0.
test "$EXP0" = "$GOT_O0"
test "$EXP0" = "$GOT_O2"
echo "  [PASS] GCC -O2 parity (r1..r6) & Fail-Closed setjmp parity vs GCC -O0 (r1..r7)"

# Measure [rsp - ...] load/store count inside loop_struct's hot loop body
LOOP_RSP_COUNT="$(python3 - "$TMP_DIR/sra_o2.s" <<'PY'
import sys
lines = open(sys.argv[1]).read().splitlines()
in_fn = False
in_loop = False
cnt = 0
for l in lines:
    if l.startswith("loop_struct:"): in_fn = True; continue
    if in_fn and l.strip() == "ret": break
    if in_fn and l.startswith(".L_c99_li_"): in_loop = True; continue
    if in_loop and l.startswith(".L_c99_for_e_"): break
    if in_loop and "[rsp -" in l:
        cnt += 1
print(cnt)
PY
)"
echo "  [MEASURE] loop_struct hot-loop [rsp - ...] instructions under -O2: $LOOP_RSP_COUNT (baseline before #1298: 6)"
if [ "$LOOP_RSP_COUNT" -ge 6 ]; then
  echo "  [FAIL] Expected C99 SRA to reduce loop_struct hot-loop [rsp - ...] count below 6 (got $LOOP_RSP_COUNT)"
  exit 1
fi
echo "  [PASS] C99 SRA reduced loop_struct hot-loop [rsp - ...] instructions: 6 -> $LOOP_RSP_COUNT"
