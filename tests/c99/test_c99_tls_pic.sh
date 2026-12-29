#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PCC="$ROOT/bin/proteus-cc"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "=== [E2E Test Suite: C11 -fPIC / -shared ELF TLS (R_X86_64_GOTTPOFF, Issue #1260)] ==="

cat > "$TMP/tls_pic_lib.c" <<'EOF'
#include <stdint.h>

_Thread_local int pic_tl_bss;
_Thread_local int pic_tl_data = 200;
static _Thread_local long pic_tl_static_bss;
static _Thread_local long pic_tl_static_data = 13;

int *pic_tls_addr_bss(void) { return &pic_tl_bss; }
int *pic_tls_addr_data(void) { return &pic_tl_data; }

long pic_tls_worker(int tid) {
    int *pb = pic_tls_addr_bss();
    int *pd = pic_tls_addr_data();
    pic_tl_bss = tid * 10;
    pic_tl_data += tid;
    *pb += 2;
    pic_tl_static_bss += (long)tid * 3L;
    pic_tl_static_data += (long)tid * 5L;
    return (long)pic_tl_bss * 100000L
         + (long)(*pd) * 1000L
         + pic_tl_static_bss * 10L
         + pic_tl_static_data;
}
EOF

cat > "$TMP/tls_pic_use.c" <<'EOF'
#include <stdint.h>

extern _Thread_local int pic_tl_bss;
extern _Thread_local int pic_tl_data;
extern long pic_tls_worker(int tid);

long pic_tls_cross_tu(int tid) {
    long base = pic_tls_worker(tid);
    pic_tl_bss += 1;
    pic_tl_data += 1;
    return base + (long)pic_tl_bss + (long)pic_tl_data;
}
EOF

cat > "$TMP/tls_pic_main_link.c" <<'EOF'
#include <pthread.h>
#include <stdio.h>

extern long pic_tls_cross_tu(int tid);

struct arg { int tid; long res; };

static void *entry(void *p) {
    struct arg *a = (struct arg *)p;
    a->res = pic_tls_cross_tu(a->tid);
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
        printf("link-t%d=%ld\n", args[i].tid, args[i].res);
    }
    return 0;
}
EOF

cat > "$TMP/tls_pic_main_dlopen.c" <<'EOF'
#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>

typedef long (*worker_fn)(int);
static worker_fn g_fn = NULL;

struct arg { int tid; long res; };

static void *entry(void *p) {
    struct arg *a = (struct arg *)p;
    a->res = g_fn(a->tid);
    return NULL;
}

int main(int argc, char **argv) {
    if (argc < 2) return 1;
    void *h = dlopen(argv[1], RTLD_NOW);
    if (!h) {
        fprintf(stderr, "dlopen failed: %s\n", dlerror());
        return 3;
    }
    g_fn = (worker_fn)dlsym(h, "pic_tls_cross_tu");
    if (!g_fn) {
        fprintf(stderr, "dlsym failed: %s\n", dlerror());
        return 4;
    }
    pthread_t th[4];
    struct arg args[4];
    for (int i = 0; i < 4; i++) {
        args[i].tid = i + 1;
        args[i].res = 0;
        if (pthread_create(&th[i], NULL, entry, &args[i]) != 0) return 2;
    }
    for (int i = 0; i < 4; i++) {
        pthread_join(th[i], NULL);
        printf("dlopen-t%d=%ld\n", args[i].tid, args[i].res);
    }
    dlclose(h);
    return 0;
}
EOF

# 1. Compile -fPIC objects with proteus-cc (both -O0 and -O)
for OPT in -O0 -O; do
  "$PCC" "$OPT" -std=c11 -fPIC -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/tls_pic_lib.c" -o "$TMP/tls_pic_lib_${OPT}.o"
  "$PCC" "$OPT" -std=c11 -fPIC -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/tls_pic_use.c" -o "$TMP/tls_pic_use_${OPT}.o"

  # Verify ELF sections, STT_TLS, and R_X86_64_GOTTPOFF
  readelf -SW "$TMP/tls_pic_lib_${OPT}.o" | grep -qE "\.tdata.*PROGBITS.*WAT" || { echo "[FAIL] missing .tdata at $OPT"; exit 1; }
  readelf -SW "$TMP/tls_pic_lib_${OPT}.o" | grep -qE "\.tbss.*NOBITS.*WAT" || { echo "[FAIL] missing .tbss at $OPT"; exit 1; }
  readelf -sW "$TMP/tls_pic_lib_${OPT}.o" | grep -qE "TLS.*LOCAL.*pic_tl_static_data" || { echo "[FAIL] missing LOCAL STT_TLS at $OPT"; exit 1; }
  readelf -rW "$TMP/tls_pic_lib_${OPT}.o" | grep -q "R_X86_64_GOTTPOFF" || { echo "[FAIL] missing R_X86_64_GOTTPOFF in lib at $OPT"; exit 1; }
  readelf -rW "$TMP/tls_pic_use_${OPT}.o" | grep -q "R_X86_64_GOTTPOFF" || { echo "[FAIL] missing R_X86_64_GOTTPOFF in use at $OPT"; exit 1; }

  # Build shared library via proteus-cc -shared and verify 0 TEXTREL
  "$PCC" -shared "$TMP/tls_pic_lib_${OPT}.o" "$TMP/tls_pic_use_${OPT}.o" -o "$TMP/libtlspic_${OPT}.so"
  if readelf -d "$TMP/libtlspic_${OPT}.so" | grep -q "TEXTREL"; then
    echo "[FAIL] TEXTREL detected in libtlspic_${OPT}.so!"
    readelf -d "$TMP/libtlspic_${OPT}.so"
    exit 1
  fi
done
echo "[PASS] 1. -fPIC objects & -shared .so verified (.tdata/.tbss, STT_TLS, R_X86_64_GOTTPOFF, 0 TEXTREL at -O0/-O)"

# 2. GCC reference shared library
gcc -O2 -fPIC -shared "$TMP/tls_pic_lib.c" "$TMP/tls_pic_use.c" -o "$TMP/libtlspic_gcc.so"
gcc -O2 "$TMP/tls_pic_main_link.c" "$TMP/libtlspic_gcc.so" -Wl,-rpath,"$TMP" -pthread -o "$TMP/main_link_gcc"
gcc -O2 "$TMP/tls_pic_main_dlopen.c" -ldl -pthread -o "$TMP/main_dlopen"
REF_LINK="$("$TMP/main_link_gcc")"
REF_DLOPEN="$("$TMP/main_dlopen" "$TMP/libtlspic_gcc.so")"

# 3. Direct linked .so + dlopen .so 4-thread parity vs GCC at -O0 and -O
for OPT in -O0 -O; do
  gcc -O2 "$TMP/tls_pic_main_link.c" "$TMP/libtlspic_${OPT}.so" -Wl,-rpath,"$TMP" -pthread -o "$TMP/main_link_${OPT}"
  OUT_LINK="$("$TMP/main_link_${OPT}")"
  [ "$OUT_LINK" = "$REF_LINK" ] || { echo "[FAIL] linked .so mismatch at $OPT:\n$OUT_LINK\nvs\n$REF_LINK"; exit 1; }

  OUT_DLOPEN="$("$TMP/main_dlopen" "$TMP/libtlspic_${OPT}.so")"
  [ "$OUT_DLOPEN" = "$REF_DLOPEN" ] || { echo "[FAIL] dlopen .so mismatch at $OPT:\n$OUT_DLOPEN\nvs\n$REF_DLOPEN"; exit 1; }
done
echo "[PASS] 2. 4-thread pthread TLS isolation via linked .so & dlopen() matches GCC 100% (-O0/-O)"

# 4. IE->LE relaxation when linking -fPIC TLS objects into a non-shared executable
gcc -O2 "$TMP/tls_pic_lib_-O.o" "$TMP/tls_pic_use_-O.o" "$TMP/tls_pic_main_link.c" -pthread -o "$TMP/main_exec_relax"
OUT_RELAX="$("$TMP/main_exec_relax")"
[ "$OUT_RELAX" = "$REF_LINK" ] || { echo "[FAIL] IE->LE executable link mismatch:\n$OUT_RELAX\nvs\n$REF_LINK"; exit 1; }
echo "[PASS] 3. -fPIC TLS objects link cleanly into executable (GNU ld IE->LE relaxation)"

echo "=== [PASS] All E2E -fPIC / -shared ELF TLS tests passed ==="
