#!/usr/bin/env bash
# Automated GCC vs Proteus C99 ABI & GNU Attribute Audit Suite (Issue #1282)
# Covers:
#   Group 1: packed / aligned(N) / nested / union / bitfield sizeof, _Alignof, offsetof parity with GCC
#   Group 2: CPython tracemalloc_frame (12 B) mixed-link GCC .o <-> Proteus .o (ptr & by-value)
#   Group 3: System header ABI audit (struct rlimit, struct stat, struct timespec, pthread_mutex_t)
#   Group 4: ELF visibility (STV_*), constructor/destructor priority order, cleanup(fn), static FAM
#   Group 5: Extended inline asm (%[name], "[name]", =&r, cc/memory, %=, %b/%w/%k/%q, rm/ri rvalues)
#   Group 6: CWE-20 negative diagnostics (Fail-Closed)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PCC="${PROTEUS_CC:-$ROOT/bin/proteus-cc}"
CC="${CC:-gcc}"
READELF="${READELF:-readelf}"
WORK="$ROOT/build/test_c99_gcc_abi_audit"

rm -rf "$WORK"
mkdir -p "$WORK"
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0

pass() {
    PASS=$((PASS + 1))
    echo "[PASS] $1"
}

fail() {
    FAIL=$((FAIL + 1))
    echo "[FAIL] $1" >&2
    if [[ $# -ge 2 && -f "$2" ]]; then
        sed -n '1,40p' "$2" >&2
    fi
}

run_pcc() {
    env -u PROTEUS_GC_PROFILE "$PCC" "$@"
}

# ==============================================================================
# Group 1: packed / aligned(N) / nested / union / bitfield layout parity vs GCC
# ==============================================================================
cat > "$WORK/g1_layout.c" <<'EOF'
#include <stdio.h>
#include <stdint.h>
#include <stddef.h>

struct __attribute__((packed)) tracemalloc_frame {
    uintptr_t filename;
    unsigned int lineno;
};

struct tracemalloc_frame_post {
    uintptr_t filename;
    unsigned int lineno;
} __attribute__((packed));

typedef struct {
    char a;
    int b;
    short c;
} __attribute__((packed)) PackedTypedef;

struct FieldPacked {
    char a;
    int b __attribute__((packed));
    char c;
    double d __attribute__((packed));
};

struct AlignedStruct {
    char a;
    int b;
} __attribute__((aligned(32)));

struct AlignedNoArg {
    char a;
} __attribute__((aligned));

struct AlignedExpr {
    char a;
} __attribute__((aligned(2 * 8)));

struct PackedAndAligned {
    char a;
    int b;
    char c;
} __attribute__((packed, aligned(8)));

struct FieldAligned {
    char a;
    int b __attribute__((aligned(16)));
    char c;
};

struct PackedFieldAligned {
    char a;
    int b __attribute__((packed, aligned(2)));
    char c;
} __attribute__((packed));

struct NestedOuterUnpacked {
    char tag;
    struct tracemalloc_frame frame;
    char tail;
};

struct __attribute__((packed)) NestedOuterPacked {
    char tag;
    struct tracemalloc_frame frame;
    int x;
};

union __attribute__((packed)) PackedUnion {
    char a;
    int b;
    uint64_t c;
};

union AlignedUnion {
    char a;
    int b;
} __attribute__((aligned(16)));

struct __attribute__((packed)) PBF {
    uint8_t a : 3;
    uint32_t b : 20;
    uint8_t c : 1;
};

struct __attribute__((packed)) PBF0 {
    uint8_t a : 3;
    uint32_t : 0;
    uint8_t b : 2;
};

struct __attribute__((packed)) PBF2 {
    uint8_t a : 5;
    uint16_t b : 12;
};

struct __attribute__((packed)) PBF64 {
    uint8_t tag : 3;
    uint64_t val : 64;
    uint8_t end : 1;
};

struct __attribute__((aligned(16))) LocAlignedCheck {
    int x;
};

int main(void) {
    printf("tm=%zu,%zu,%zu,%zu\n",
           sizeof(struct tracemalloc_frame), _Alignof(struct tracemalloc_frame),
           offsetof(struct tracemalloc_frame, filename), offsetof(struct tracemalloc_frame, lineno));
    printf("tmp=%zu,%zu,%zu,%zu\n",
           sizeof(struct tracemalloc_frame_post), _Alignof(struct tracemalloc_frame_post),
           offsetof(struct tracemalloc_frame_post, filename), offsetof(struct tracemalloc_frame_post, lineno));
    printf("ptd=%zu,%zu,%zu,%zu,%zu\n",
           sizeof(PackedTypedef), _Alignof(PackedTypedef),
           offsetof(PackedTypedef, a), offsetof(PackedTypedef, b), offsetof(PackedTypedef, c));
    printf("fp=%zu,%zu,%zu,%zu,%zu,%zu\n",
           sizeof(struct FieldPacked), _Alignof(struct FieldPacked),
           offsetof(struct FieldPacked, a), offsetof(struct FieldPacked, b),
           offsetof(struct FieldPacked, c), offsetof(struct FieldPacked, d));
    printf("as=%zu,%zu,%zu,%zu\n",
           sizeof(struct AlignedStruct), _Alignof(struct AlignedStruct),
           offsetof(struct AlignedStruct, a), offsetof(struct AlignedStruct, b));
    printf("ana=%zu,%zu\n", sizeof(struct AlignedNoArg), _Alignof(struct AlignedNoArg));
    printf("aex=%zu,%zu\n", sizeof(struct AlignedExpr), _Alignof(struct AlignedExpr));
    printf("pa=%zu,%zu,%zu,%zu,%zu\n",
           sizeof(struct PackedAndAligned), _Alignof(struct PackedAndAligned),
           offsetof(struct PackedAndAligned, a), offsetof(struct PackedAndAligned, b), offsetof(struct PackedAndAligned, c));
    printf("fa=%zu,%zu,%zu,%zu,%zu\n",
           sizeof(struct FieldAligned), _Alignof(struct FieldAligned),
           offsetof(struct FieldAligned, a), offsetof(struct FieldAligned, b), offsetof(struct FieldAligned, c));
    printf("pfa=%zu,%zu,%zu,%zu,%zu\n",
           sizeof(struct PackedFieldAligned), _Alignof(struct PackedFieldAligned),
           offsetof(struct PackedFieldAligned, a), offsetof(struct PackedFieldAligned, b), offsetof(struct PackedFieldAligned, c));
    printf("nou=%zu,%zu,%zu,%zu,%zu\n",
           sizeof(struct NestedOuterUnpacked), _Alignof(struct NestedOuterUnpacked),
           offsetof(struct NestedOuterUnpacked, tag), offsetof(struct NestedOuterUnpacked, frame), offsetof(struct NestedOuterUnpacked, tail));
    printf("nop=%zu,%zu,%zu,%zu,%zu\n",
           sizeof(struct NestedOuterPacked), _Alignof(struct NestedOuterPacked),
           offsetof(struct NestedOuterPacked, tag), offsetof(struct NestedOuterPacked, frame), offsetof(struct NestedOuterPacked, x));
    printf("pu=%zu,%zu\n", sizeof(union PackedUnion), _Alignof(union PackedUnion));
    printf("au=%zu,%zu\n", sizeof(union AlignedUnion), _Alignof(union AlignedUnion));
    printf("pbf=%zu,%zu\n", sizeof(struct PBF), _Alignof(struct PBF));
    printf("pbf0=%zu,%zu\n", sizeof(struct PBF0), _Alignof(struct PBF0));
    printf("pbf2=%zu,%zu\n", sizeof(struct PBF2), _Alignof(struct PBF2));
    printf("pbf64=%zu,%zu\n", sizeof(struct PBF64), _Alignof(struct PBF64));

    /* Runtime read/write test for packed fields and 9-byte straddling bitfield */
    struct FieldPacked fp = { 7, 0x12345678, 9, 3.25 };
    if (fp.a != 7 || fp.b != 0x12345678 || fp.c != 9 || fp.d != 3.25) return 2;

    struct PBF bf = { 5, 0xABCDE, 1 };
    if (bf.a != 5 || bf.b != 0xABCDE || bf.c != 1) return 3;

    struct PBF64 bf64 = { 6, 0x0123456789ABCDEFULL, 1 };
    if (bf64.tag != 6 || bf64.val != 0x0123456789ABCDEFULL || bf64.end != 1) return 4;

    __attribute__((aligned(32))) char aligned_buf[16] = { 0 };
    if (((uintptr_t)aligned_buf % 32) != 0) return 5;

    return 0;
}
EOF

if "$CC" -O2 -I/usr/include -I/usr/include/x86_64-linux-gnu "$WORK/g1_layout.c" -o "$WORK/g1_gcc" 2>"$WORK/g1_gcc.err" && \
   run_pcc -O2 -I/usr/include -I/usr/include/x86_64-linux-gnu "$WORK/g1_layout.c" -o "$WORK/g1_pcc" 2>"$WORK/g1_pcc.err" && \
   "$WORK/g1_gcc" > "$WORK/g1_gcc.out" && \
   "$WORK/g1_pcc" > "$WORK/g1_pcc.out" && \
   diff -u "$WORK/g1_gcc.out" "$WORK/g1_pcc.out" > "$WORK/g1.diff"; then
    pass "Group 1: packed/aligned/union/bitfield layout & runtime parity with GCC"
else
    fail "Group 1: layout parity vs GCC" "$WORK/g1_pcc.err"
    [[ -s "$WORK/g1.diff" ]] && cat "$WORK/g1.diff" >&2
fi

# ==============================================================================
# Group 2: CPython tracemalloc_frame (12 B) mixed-link GCC .o <-> Proteus .o
# ==============================================================================
cat > "$WORK/g2_common.h" <<'EOF'
#include <stdint.h>
#include <stddef.h>

struct __attribute__((packed)) tracemalloc_frame {
    uintptr_t filename;
    unsigned int lineno;
};

struct RuntimeStateMock {
    uint64_t magic;
    char flag;
    struct tracemalloc_frame frame;
    uint32_t generation;
};

struct tracemalloc_frame make_frame(uintptr_t fn, unsigned int ln);
unsigned int read_frame_lineno(struct tracemalloc_frame f);
void fill_state(struct RuntimeStateMock *st, uintptr_t fn, unsigned int ln, uint32_t gen);
int check_state(const struct RuntimeStateMock *st, uintptr_t fn, unsigned int ln, uint32_t gen);
EOF

cat > "$WORK/g2_impl.c" <<'EOF'
#include "g2_common.h"

struct tracemalloc_frame make_frame(uintptr_t fn, unsigned int ln) {
    struct tracemalloc_frame f;
    f.filename = fn;
    f.lineno = ln;
    return f;
}

unsigned int read_frame_lineno(struct tracemalloc_frame f) {
    return f.lineno;
}

void fill_state(struct RuntimeStateMock *st, uintptr_t fn, unsigned int ln, uint32_t gen) {
    st->magic = 0xCAFEBABE12345678ULL;
    st->flag = 42;
    st->frame.filename = fn;
    st->frame.lineno = ln;
    st->generation = gen;
}

int check_state(const struct RuntimeStateMock *st, uintptr_t fn, unsigned int ln, uint32_t gen) {
    if (st->magic != 0xCAFEBABE12345678ULL) return 1;
    if (st->flag != 42) return 2;
    if (st->frame.filename != fn) return 3;
    if (st->frame.lineno != ln) return 4;
    if (st->generation != gen) return 5;
    if (sizeof(struct tracemalloc_frame) != 12) return 6;
    return 0;
}
EOF

cat > "$WORK/g2_main.c" <<'EOF'
#include "g2_common.h"

int main(void) {
    struct RuntimeStateMock st;
    uintptr_t fn = 0x0000112233445566ULL;
    unsigned int ln = 987654321U;
    fill_state(&st, fn, ln, 77U);
    if (check_state(&st, fn, ln, 77U) != 0) return 1;
    struct tracemalloc_frame f = make_frame(fn, ln);
    if (f.filename != fn || f.lineno != ln) return 2;
    if (read_frame_lineno(f) != ln) return 3;
    return 0;
}
EOF

if "$CC" -O2 -c -I"$WORK" "$WORK/g2_impl.c" -o "$WORK/g2_impl_gcc.o" 2>"$WORK/g2.err" && \
   run_pcc -O2 -c -I"$WORK" "$WORK/g2_main.c" -o "$WORK/g2_main_pcc.o" 2>>"$WORK/g2.err" && \
   "$CC" "$WORK/g2_impl_gcc.o" "$WORK/g2_main_pcc.o" -o "$WORK/g2_mix1" 2>>"$WORK/g2.err" && \
   "$WORK/g2_mix1" && \
   run_pcc -O2 -c -I"$WORK" "$WORK/g2_impl.c" -o "$WORK/g2_impl_pcc.o" 2>>"$WORK/g2.err" && \
   "$CC" -O2 -c -I"$WORK" "$WORK/g2_main.c" -o "$WORK/g2_main_gcc.o" 2>>"$WORK/g2.err" && \
   "$CC" "$WORK/g2_impl_pcc.o" "$WORK/g2_main_gcc.o" -o "$WORK/g2_mix2" 2>>"$WORK/g2.err" && \
   "$WORK/g2_mix2"; then
    pass "Group 2: tracemalloc_frame (12 B) mixed-link GCC.o <-> Proteus.o (ptr & by-value)"
else
    fail "Group 2: mixed-link ABI test" "$WORK/g2.err"
fi

# ==============================================================================
# Group 3: System header ABI audit (GCC vs Proteus)
# ==============================================================================
cat > "$WORK/g3_sys.c" <<'EOF'
#include <stdio.h>
#include <stddef.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <time.h>
#include <pthread.h>

int main(void) {
    printf("rlimit=%zu,%zu,%zu,%zu\n",
           sizeof(struct rlimit), _Alignof(struct rlimit),
           offsetof(struct rlimit, rlim_cur), offsetof(struct rlimit, rlim_max));
    printf("stat=%zu,%zu,%zu,%zu,%zu\n",
           sizeof(struct stat), _Alignof(struct stat),
           offsetof(struct stat, st_dev), offsetof(struct stat, st_size), offsetof(struct stat, st_mtime));
    printf("timespec=%zu,%zu,%zu,%zu\n",
           sizeof(struct timespec), _Alignof(struct timespec),
           offsetof(struct timespec, tv_sec), offsetof(struct timespec, tv_nsec));
    printf("pmutex=%zu,%zu\n",
           sizeof(pthread_mutex_t), _Alignof(pthread_mutex_t));
    return 0;
}
EOF

if "$CC" -O2 "$WORK/g3_sys.c" -o "$WORK/g3_gcc" 2>"$WORK/g3.err" && \
   run_pcc -O2 -I/usr/include -I/usr/include/x86_64-linux-gnu "$WORK/g3_sys.c" -o "$WORK/g3_pcc" 2>>"$WORK/g3.err" && \
   "$WORK/g3_gcc" > "$WORK/g3_gcc.out" && \
   "$WORK/g3_pcc" > "$WORK/g3_pcc.out" && \
   diff -u "$WORK/g3_gcc.out" "$WORK/g3_pcc.out" > "$WORK/g3.diff" && \
   "$CC" -O2 -D_FILE_OFFSET_BITS=64 "$WORK/g3_sys.c" -o "$WORK/g3_gcc64" 2>>"$WORK/g3.err" && \
   run_pcc -O2 -D_FILE_OFFSET_BITS=64 -I/usr/include -I/usr/include/x86_64-linux-gnu "$WORK/g3_sys.c" -o "$WORK/g3_pcc64" 2>>"$WORK/g3.err" && \
   "$WORK/g3_gcc64" > "$WORK/g3_gcc64.out" && \
   "$WORK/g3_pcc64" > "$WORK/g3_pcc64.out" && \
   diff -u "$WORK/g3_gcc64.out" "$WORK/g3_pcc64.out" > "$WORK/g3_64.diff"; then
    pass "Group 3: system headers (rlimit, stat, timespec, pthread_mutex_t) parity default & FOB=64"
else
    fail "Group 3: system headers ABI audit" "$WORK/g3.err"
    [[ -s "$WORK/g3.diff" ]] && cat "$WORK/g3.diff" >&2
    [[ -s "$WORK/g3_64.diff" ]] && cat "$WORK/g3_64.diff" >&2
fi

# ==============================================================================
# Group 4: visibility, constructor/destructor, cleanup(fn), static FAM
# ==============================================================================
cat > "$WORK/g4_vis.c" <<'EOF'
__attribute__((visibility("hidden"))) int vis_hidden_fn(void) { return 1; }
__attribute__((visibility("protected"))) int vis_prot_fn(void) { return 2; }
__attribute__((visibility("default"))) int vis_def_fn(void) { return 3; }
__attribute__((visibility("hidden"))) int vis_hidden_var = 10;
EOF

if run_pcc -O2 -c "$WORK/g4_vis.c" -o "$WORK/g4_vis.o" 2>"$WORK/g4_vis.err" && \
   "$READELF" -sW "$WORK/g4_vis.o" > "$WORK/g4_vis.sym" && \
   grep -q "HIDDEN.*vis_hidden_fn" "$WORK/g4_vis.sym" && \
   grep -q "PROTECTED.*vis_prot_fn" "$WORK/g4_vis.sym" && \
   grep -q "DEFAULT.*vis_def_fn" "$WORK/g4_vis.sym" && \
   grep -q "HIDDEN.*vis_hidden_var" "$WORK/g4_vis.sym"; then
    pass "Group 4a: ELF visibility (HIDDEN/PROTECTED/DEFAULT) via built-in assembler"
else
    fail "Group 4a: ELF visibility" "$WORK/g4_vis.err"
    [[ -f "$WORK/g4_vis.sym" ]] && cat "$WORK/g4_vis.sym" >&2
fi

cat > "$WORK/g4_ctor.c" <<'EOF'
#include <stdio.h>

static int order[8];
static int n = 0;

void ctor_p101(void) __attribute__((constructor(101)));
void ctor_p101(void) { order[n++] = 101; }

__attribute__((constructor(200)))
static void ctor_p200(void) { order[n++] = 200; }

__attribute__((constructor))
static void ctor_def(void) { order[n++] = 999; }

__attribute__((destructor(101)))
static void dtor_p101(void) { printf("D101\n"); }

__attribute__((destructor(200)))
static void dtor_p200(void) { printf("D200\n"); }

__attribute__((destructor))
static void dtor_def(void) { printf("DDEF\n"); }

int main(void) {
    printf("C:%d,%d,%d\n", order[0], order[1], order[2]);
    return 0;
}
EOF

if run_pcc -O2 -I/usr/include -I/usr/include/x86_64-linux-gnu "$WORK/g4_ctor.c" -o "$WORK/g4_ctor" 2>"$WORK/g4_ctor.err" && \
   "$WORK/g4_ctor" > "$WORK/g4_ctor.out" && \
   printf "C:101,200,999\nDDEF\nD200\nD101\n" | diff -u - "$WORK/g4_ctor.out"; then
    pass "Group 4b: constructor/destructor priority ordering (.init_array/.fini_array)"
else
    fail "Group 4b: constructor/destructor priority ordering" "$WORK/g4_ctor.err"
    [[ -f "$WORK/g4_ctor.out" ]] && cat "$WORK/g4_ctor.out" >&2
fi

cat > "$WORK/g4_cleanup.c" <<'EOF'
#include <stdio.h>

static int logbuf[16];
static int logn = 0;

static void rec_cleanup(int *p) {
    logbuf[logn++] = *p;
}

static int test_return_val(void) {
    int a __attribute__((cleanup(rec_cleanup))) = 1;
    int b __attribute__((cleanup(rec_cleanup))) = 2;
    return a + b + 39;
}

static void test_loops(void) {
    for (int i = 0; i < 3; i++) {
        int x __attribute__((cleanup(rec_cleanup))) = 10 + i;
        if (i == 1) continue;
        if (i == 2) break;
        logbuf[logn++] = 100;
    }
}

static void test_nested(void) {
    int o __attribute__((cleanup(rec_cleanup))) = 50;
    {
        int i __attribute__((cleanup(rec_cleanup))) = 60;
        logbuf[logn++] = 61;
    }
    logbuf[logn++] = 51;
}

int main(void) {
    int r = test_return_val();
    if (r != 42) return 1;
    test_loops();
    test_nested();
    for (int i = 0; i < logn; i++) {
        printf("%d%s", logbuf[i], i + 1 == logn ? "\n" : ",");
    }
    return 0;
}
EOF

if run_pcc -O2 -I/usr/include -I/usr/include/x86_64-linux-gnu "$WORK/g4_cleanup.c" -o "$WORK/g4_cleanup" 2>"$WORK/g4_cleanup.err" && \
   "$WORK/g4_cleanup" > "$WORK/g4_cleanup.out" && \
   [[ "$(cat "$WORK/g4_cleanup.out")" == "2,1,100,10,11,12,61,60,51,50" ]]; then
    pass "Group 4c: cleanup(fn) LIFO order on return/break/continue/nested blocks"
else
    fail "Group 4c: cleanup(fn)" "$WORK/g4_cleanup.err"
    [[ -f "$WORK/g4_cleanup.out" ]] && cat "$WORK/g4_cleanup.out" >&2
fi

cat > "$WORK/g4_fam.c" <<'EOF'
#include <string.h>
struct FlexInt { int n; int data[]; };
struct FlexStr { int len; char s[]; };

static struct FlexInt fi_pos = { 3, { 10, 20, 30 } };
static struct FlexInt fi_des = { .n = 2, .data = { 7, 8 } };
static struct FlexStr fs_lit = { 5, "hello" };

int main(void) {
    if (fi_pos.n != 3 || fi_pos.data[0] != 10 || fi_pos.data[1] != 20 || fi_pos.data[2] != 30) return 1;
    if (fi_des.n != 2 || fi_des.data[0] != 7 || fi_des.data[1] != 8) return 2;
    if (fs_lit.len != 5 || strcmp(fs_lit.s, "hello") != 0) return 3;
    return 0;
}
EOF

if run_pcc -O2 -I/usr/include -I/usr/include/x86_64-linux-gnu "$WORK/g4_fam.c" -o "$WORK/g4_fam" 2>"$WORK/g4_fam.err" && \
   "$WORK/g4_fam"; then
    pass "Group 4d: static Flexible Array Member initializers (positional, designated, string)"
else
    fail "Group 4d: static FAM initializers" "$WORK/g4_fam.err"
fi

# ==============================================================================
# Group 5: Extended inline asm (%[name], "[name]", =&r, cc/memory, %=, width mods)
# ==============================================================================
cat > "$WORK/g5_asm.c" <<'EOF'
#include <stdint.h>

static uint64_t test_named_and_tied(uint64_t a, uint64_t b) {
    uint64_t dst;
    __asm__("addq %[src], %[dst]"
            : [dst] "=r"(dst)
            : "[dst]"(a), [src] "r"(b)
            : "cc");
    return dst;
}

static uint64_t test_early_clobber(uint64_t x, uint64_t y) {
    uint64_t out;
    __asm__("movq %[x], %[out]; addq %[y], %[out]"
            : [out] "=&r"(out)
            : [x] "r"(x), [y] "r"(y)
            : "cc", "memory");
    return out;
}

static uint64_t test_unique_labels(uint64_t n) {
    uint64_t acc = 0;
    __asm__ volatile(
        "jmp .L_lbl_%=\n"
        ".L_lbl_%=:\n"
        "addq $1, %[acc]\n"
        : [acc] "+r"(acc)
        :
        : "cc");
    __asm__ volatile(
        "jmp .L_lbl_%=\n"
        ".L_lbl_%=:\n"
        "addq $2, %[acc]\n"
        : [acc] "+r"(acc)
        :
        : "cc");
    return acc + n;
}

static uint32_t test_width_and_rm(uint32_t v) {
    uint32_t out = 0;
    __asm__("movl %k[in], %k[out]"
            : [out] "=r"(out)
            : [in] "rm"(v + 5));
    return out;
}

int main(void) {
    if (test_named_and_tied(19, 23) != 42) return 1;
    if (test_early_clobber(100, 234) != 334) return 2;
    if (test_unique_labels(10) != 13) return 3;
    if (test_width_and_rm(37) != 42) return 4;
    return 0;
}
EOF

if run_pcc -O2 -I/usr/include -I/usr/include/x86_64-linux-gnu "$WORK/g5_asm.c" -o "$WORK/g5_asm" 2>"$WORK/g5_asm.err" && \
   "$WORK/g5_asm"; then
    pass "Group 5: extended inline asm (%[name], [name], =&r, cc/memory, %=, %k, rm rvalue)"
else
    fail "Group 5: extended inline asm" "$WORK/g5_asm.err"
fi

# ==============================================================================
# Group 6: CWE-20 negative diagnostics (Fail-Closed)
# ==============================================================================
neg_check() {
    local label="$1"
    local code="$2"
    local f="$WORK/neg.c"
    printf '%s\n' "$code" > "$f"
    if run_pcc -S "$f" -o "$WORK/neg.s" >/dev/null 2>"$WORK/neg.err"; then
        fail "Group 6 ($label): expected non-zero exit"
    else
        pass "Group 6 ($label): rejected cleanly"
    fi
}

neg_check "aligned(3)" "struct __attribute__((aligned(3))) Bad { int x; };"
neg_check "aligned(131072)" "struct __attribute__((aligned(131072))) Bad { int x; };"
neg_check "visibility(bogus)" '__attribute__((visibility("bogus"))) int f(void) { return 0; }'
neg_check "constructor(70000)" '__attribute__((constructor(70000))) void f(void) {}'
neg_check "cleanup on global" 'void c(int *p) {} int __attribute__((cleanup(c))) g;'
neg_check "non-static local FAM init" 'struct S { int n; int d[]; }; int f(void) { struct S s = { 1, { 2 } }; return s.n; }'

echo "=== GCC ABI Audit Summary: PASS=$PASS FAIL=$FAIL ==="
if [[ "$FAIL" -ne 0 ]]; then
    exit 1
fi
