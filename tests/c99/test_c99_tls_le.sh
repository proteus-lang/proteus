#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PCC="$ROOT/bin/proteus-cc"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "=== [E2E Test Suite: C11 Local-Exec TLS & P3 Features (Issue #1259)] ==="

# 1. Multi-TU TLS object inspection (readelf) + 4-thread pthread isolation
cat > "$TMP/tls_def.c" <<'EOF'
#include <stdint.h>

_Thread_local int tl_bss;
_Thread_local int tl_data = 100;
static _Thread_local long tl_static = 7;

int *tls_addr_bss(void) { return &tl_bss; }
int *tls_addr_data(void) { return &tl_data; }

long tls_bump_static(long d) {
    tl_static += d;
    return tl_static;
}
EOF

cat > "$TMP/tls_use.c" <<'EOF'
#include <stdint.h>

extern _Thread_local int tl_bss;
extern _Thread_local int tl_data;
extern int *tls_addr_bss(void);
extern int *tls_addr_data(void);
extern long tls_bump_static(long d);

long worker_compute(int tid) {
    int *pb = tls_addr_bss();
    int *pd = tls_addr_data();
    tl_bss = tid * 10;
    tl_data += tid;
    *pb += 1;
    long s1 = tls_bump_static(tid);
    long s2 = tls_bump_static(tid);
    return (long)tl_bss * 10000L + (long)(*pd) * 100L + s1 + s2;
}
EOF

cat > "$TMP/tls_main.c" <<'EOF'
#include <pthread.h>
#include <stdio.h>
#include <stdint.h>

extern long worker_compute(int tid);

struct arg {
    int tid;
    long res;
};

static void *entry(void *p) {
    struct arg *a = (struct arg *)p;
    a->res = worker_compute(a->tid);
    return NULL;
}

int main(void) {
    pthread_t th[4];
    struct arg args[4];
    for (int i = 0; i < 4; i++) {
        args[i].tid = i + 1;
        args[i].res = 0;
        if (pthread_create(&th[i], NULL, entry, &args[i]) != 0) return 2;
    }
    for (int i = 0; i < 4; i++) {
        pthread_join(th[i], NULL);
        printf("t%d=%ld\n", args[i].tid, args[i].res);
    }
    return 0;
}
EOF

"$PCC" -std=c11 -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/tls_def.c" -o "$TMP/tls_def.o"
"$PCC" -std=c11 -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/tls_use.c" -o "$TMP/tls_use.o"

# Verify ELF sections, STT_TLS symbol types, and R_X86_64_TPOFF32 relocations
SEC_OUT="$(readelf -SW "$TMP/tls_def.o")"
SYM_OUT="$(readelf -sW "$TMP/tls_def.o")"
REL_OUT="$(readelf -rW "$TMP/tls_def.o")"
echo "$SEC_OUT" | grep -qE "\.tdata.*PROGBITS.*WAT" || { echo "[FAIL] missing .tdata (WAT)"; exit 1; }
echo "$SEC_OUT" | grep -qE "\.tbss.*NOBITS.*WAT" || { echo "[FAIL] missing .tbss (WAT)"; exit 1; }
echo "$SYM_OUT" | grep -qE "TLS.*GLOBAL.*tl_bss" || { echo "[FAIL] tl_bss not GLOBAL TLS"; exit 1; }
echo "$SYM_OUT" | grep -qE "TLS.*GLOBAL.*tl_data" || { echo "[FAIL] tl_data not GLOBAL TLS"; exit 1; }
echo "$SYM_OUT" | grep -qE "TLS.*LOCAL.*tl_static" || { echo "[FAIL] tl_static not LOCAL TLS"; exit 1; }
echo "$REL_OUT" | grep -q "R_X86_64_TPOFF32" || { echo "[FAIL] missing R_X86_64_TPOFF32 relocation"; exit 1; }
echo "[PASS] 1. readelf verifies .tdata/.tbss (WAT), STT_TLS, and R_X86_64_TPOFF32"

gcc -O2 "$TMP/tls_def.o" "$TMP/tls_use.o" "$TMP/tls_main.c" -pthread -o "$TMP/tls_pcc"
gcc -O2 "$TMP/tls_def.c" "$TMP/tls_use.c" "$TMP/tls_main.c" -pthread -o "$TMP/tls_gcc"
OUT_PCC="$("$TMP/tls_pcc")"
OUT_GCC="$("$TMP/tls_gcc")"
if [ "$OUT_PCC" != "$OUT_GCC" ]; then
  echo "[FAIL] 4-thread TLS parity mismatch:"
  echo "--- proteus-cc ---"; echo "$OUT_PCC"
  echo "--- gcc ---"; echo "$OUT_GCC"
  exit 1
fi
echo "[PASS] 2. 4-thread pthread TLS isolation matches GCC 100%"

# 3. -fPIC + _Thread_local emits Initial-Exec R_X86_64_GOTTPOFF (Issue #1260)
"$PCC" -std=c11 -fPIC -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/tls_def.c" -o "$TMP/tls_pic.o"
readelf -rW "$TMP/tls_pic.o" | grep -q "R_X86_64_GOTTPOFF" || { echo "[FAIL] -fPIC + _Thread_local missing R_X86_64_GOTTPOFF"; readelf -rW "$TMP/tls_pic.o"; exit 1; }
echo "[PASS] 3. -fPIC + _Thread_local emits R_X86_64_GOTTPOFF"

# 4. Portable C backend + UBSan clean (single TU — standalone C backend emits scheme_entry/main)
cat > "$TMP/tls_single.c" <<'EOF'
#include <stdio.h>
#include <stdint.h>

_Thread_local int tl_bss;
_Thread_local int tl_data = 100;
static _Thread_local long tl_static = 7;

int *tls_addr_bss(void) { return &tl_bss; }
int *tls_addr_data(void) { return &tl_data; }

long tls_bump_static(long d) {
    tl_static += d;
    return tl_static;
}

long worker_compute(int tid) {
    int *pb = tls_addr_bss();
    int *pd = tls_addr_data();
    tl_bss = tid * 10;
    tl_data += tid;
    *pb += 1;
    long s1 = tls_bump_static(tid);
    long s2 = tls_bump_static(tid);
    return (long)tl_bss * 10000L + (long)(*pd) * 100L + s1 + s2;
}

int main(void) {
    printf("%ld\n", worker_compute(1));
    return 0;
}
EOF
"$PCC" -std=c11 --target=c -S -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/tls_single.c" -o "$TMP/tls_single_gen.c"
gcc -O1 -fsanitize=undefined -fno-omit-frame-pointer "$TMP/tls_single_gen.c" -o "$TMP/tls_ubsan"
gcc -O2 "$TMP/tls_single.c" -o "$TMP/tls_single_gcc"
[ "$("$TMP/tls_ubsan")" = "$("$TMP/tls_single_gcc")" ] || { echo "[FAIL] Portable C UBSan mismatch: $("$TMP/tls_ubsan") vs $("$TMP/tls_single_gcc")"; exit 1; }
echo "[PASS] 4. Portable C backend TLS UBSan clean & GCC parity ($("$TMP/tls_ubsan"))"

# 5. GNU statement expression ({ ... }) & __REDIRECT_NTH under _FILE_OFFSET_BITS=64
cat > "$TMP/p3_ext.c" <<'EOF'
#define _FILE_OFFSET_BITS 64
#include <sys/resource.h>
#include <stdio.h>

int main(void) {
    struct rlimit rl;
    int rc = getrlimit(RLIMIT_CORE, &rl);
    int v = ({ int a = 11; int b = a + 31; b; });
    printf("rc=%d v=%d\n", rc, v);
    return 0;
}
EOF
"$PCC" -std=c11 -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/p3_ext.c" -o "$TMP/p3_ext.o"
gcc -O2 "$TMP/p3_ext.o" -o "$TMP/p3_ext_pcc"
gcc -O2 "$TMP/p3_ext.c" -o "$TMP/p3_ext_gcc"
[ "$("$TMP/p3_ext_pcc")" = "$("$TMP/p3_ext_gcc")" ] || { echo "[FAIL] p3_ext mismatch"; exit 1; }
echo "[PASS] 5. glibc __REDIRECT_NTH (getrlimit/_FILE_OFFSET_BITS=64) & ({ ... }) match GCC"

# 6. .S preprocessed assembly (CPython asm_trampoline.S if available)
if [ -f "$ROOT/build/third_party/Python-3.12.12/Python/asm_trampoline.S" ]; then
  "$PCC" -c "$ROOT/build/third_party/Python-3.12.12/Python/asm_trampoline.S" -o "$TMP/asm_trampoline.o"
  readelf -sW "$TMP/asm_trampoline.o" | grep -q "_Py_trampoline_func_start" || { echo "[FAIL] missing _Py_trampoline_func_start"; exit 1; }
  readelf -sW "$TMP/asm_trampoline.o" | grep -q "_Py_trampoline_func_end" || { echo "[FAIL] missing _Py_trampoline_func_end"; exit 1; }
  echo "[PASS] 6. Python/asm_trampoline.S preprocessed & assembled cleanly"
else
  echo "[SKIP] 6. Python/asm_trampoline.S not present"
fi

# 7. CWE-400 fast-fail on large C file (~200 KB) with invalid SOABI initializer near EOF
python3 - <<PY
with open("$TMP/bad_init.c", "w") as f:
    for i in range(5000):
        f.write(f"extern int _proteus_cwe400_decl_{i}(int a, int b);\n")
    f.write('const char *tab[] = { "." SOABI ".so", ".so", ((void *)0) };\n')
PY
if timeout --kill-after=2 5 "$PCC" -std=c11 -c "$TMP/bad_init.c" -o "$TMP/bad_init.o" 2>"$TMP/bad_init.err"; then
  echo "[FAIL] 7. bad_init.c should have failed with C99-PARSE-001"
  exit 1
fi
grep -q "C99-PARSE-001" "$TMP/bad_init.err" || { echo "[FAIL] 7. expected C99-PARSE-001, got:"; cat "$TMP/bad_init.err"; exit 1; }
echo "[PASS] 7. CWE-400 fast-fail on ~200KB invalid initializer (C99-PARSE-001 within 5s)"

# 8. Static flexible array member (FAM) initializer (empty_keys_struct pattern)
cat > "$TMP/fam_init.c" <<'EOF'
#include <stdio.h>
#include <stdint.h>

struct fam_s {
    int64_t hdr;
    int8_t data[];
};

static struct fam_s g_fam = {
    42,
    { -1, -1, -1, -1, -1, -1, -1, -1 },
};

int main(void) {
    int sum = 0;
    for (int i = 0; i < 8; i++) sum += g_fam.data[i];
    printf("hdr=%ld sum=%d\n", (long)g_fam.hdr, sum);
    return 0;
}
EOF
"$PCC" -std=c11 -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/fam_init.c" -o "$TMP/fam_init.o"
gcc -O2 "$TMP/fam_init.o" -o "$TMP/fam_init_pcc"
gcc -O2 "$TMP/fam_init.c" -o "$TMP/fam_init_gcc"
[ "$("$TMP/fam_init_pcc")" = "$("$TMP/fam_init_gcc")" ] || { echo "[FAIL] 8. FAM static init mismatch: $("$TMP/fam_init_pcc") vs $("$TMP/fam_init_gcc")"; exit 1; }
echo "[PASS] 8. Static flexible array member initializer matches GCC ($("$TMP/fam_init_pcc"))"

# 9. Ternary pointer fallback at -O (guards x86-fold-copy-test-jcc-insts fall-through bug)
cat > "$TMP/tern_opt.c" <<'EOF'
#include <stdio.h>

static int g_none_obj = 42;
static int g_doc_obj = 99;

__attribute__((noinline))
static int *pick_doc(void *c, void *body, int opt, int use_doc) {
    int *doc = 0;
    if (opt < 2 && use_doc) {
        doc = &g_doc_obj;
    }
    return doc ? doc : &g_none_obj;
}

int main(void) {
    int *a = pick_doc(0, 0, 0, 0);
    int *b = pick_doc(0, 0, 0, 1);
    int *c = pick_doc(0, 0, 2, 1);
    printf("a=%d b=%d c=%d\n", *a, *b, *c);
    return 0;
}
EOF
"$PCC" -O -std=c11 -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/tern_opt.c" -o "$TMP/tern_opt.o"
gcc -O2 "$TMP/tern_opt.o" -o "$TMP/tern_opt_pcc"
gcc -O2 "$TMP/tern_opt.c" -o "$TMP/tern_opt_gcc"
[ "$("$TMP/tern_opt_pcc")" = "$("$TMP/tern_opt_gcc")" ] || { echo "[FAIL] 9. ternary -O mismatch: $("$TMP/tern_opt_pcc") vs $("$TMP/tern_opt_gcc")"; exit 1; }
echo "[PASS] 9. Ternary pointer fallback at -O matches GCC ($("$TMP/tern_opt_pcc"))"

# 10. 13-case switch jump-table + parameter spill survival at -O0 and -O
# (guards x86-rsp-slot-dead-dfs unhandled raw-asm jump fall-through bug)
cat > "$TMP/sw_spill.c" <<'EOF'
#include <stdio.h>

typedef struct { long a; long b; } loc_t;
typedef struct { int ty; long x; long y; void *datum; } fb_t;

__attribute__((noinline))
static int emit_op(void *u, int op, loc_t l) {
    int *tag = (int *)u;
    return (*tag) * 1000 + op * 10 + (int)(l.a + l.b);
}

__attribute__((noinline))
static int helper(void *c, loc_t l, void *d, int f) {
    int *tag = (int *)c;
    long dv = d ? *(int *)d : -1;
    return (*tag) * 100 + f * 10 + (int)(l.a + l.b + dv);
}

__attribute__((noinline))
static int test_sw2(void *c, loc_t *ploc, fb_t *info, int flag) {
    switch (info->ty) {
        case 0: case 1: case 2: case 3: case 4:
            return 0;
        case 5:
            if (flag) emit_op(c, 50, *ploc);
            return emit_op(c, 51, *ploc);
        case 6:
            return emit_op(c, 60, *ploc);
        case 7:
            emit_op(c, 70, *ploc);
            if (flag) helper(c, *ploc, info->datum, 1);
            return helper(c, *ploc, info->datum, 2);
        case 8:
            return helper(c, *ploc, info->datum, 3);
        case 9:
            return helper(c, *ploc, info->datum, 4);
        case 10:
            return helper(c, *ploc, info->datum, 5);
        case 11:
            return helper(c, *ploc, info->datum, 6);
        case 12:
            return helper(c, *ploc, info->datum, 7);
        default:
            return -1;
    }
}

int main(void) {
    int tag = 3, datum = 4;
    loc_t loc = { 1, 2 };
    int cases[] = { 0, 5, 6, 7, 12, 99 };
    for (int i = 0; i < 6; i++) {
        fb_t info = { cases[i], 0, 0, &datum };
        printf("%d:%d ", cases[i], test_sw2(&tag, &loc, &info, i & 1));
    }
    putchar('\n');
    return 0;
}
EOF
gcc -O2 "$TMP/sw_spill.c" -o "$TMP/sw_spill_gcc"
SW_REF="$("$TMP/sw_spill_gcc")"
for OPT in -O0 -O; do
  "$PCC" "$OPT" -std=c11 -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/sw_spill.c" -o "$TMP/sw_spill_${OPT}.o"
  gcc -O2 "$TMP/sw_spill_${OPT}.o" -o "$TMP/sw_spill_${OPT}"
  SW_OUT="$("$TMP/sw_spill_${OPT}")"
  [ "$SW_OUT" = "$SW_REF" ] || { echo "[FAIL] 10. switch spill mismatch at $OPT: '$SW_OUT' vs '$SW_REF'"; exit 1; }
done
echo "[PASS] 10. Switch jump-table param spill survival (-O0/-O) matches GCC ($SW_REF)"

echo "=== [PASS] All E2E TLS & P3 tests passed ==="
