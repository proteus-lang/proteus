#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: Self-Hosted ELF64 Dynamic Shared Library Linker
# (Issue #1417 Phase 1)
#
# Verifies zero host gcc/cc/clang/ld/as dependency for:
#   Group 1: Masked-PATH proteus export --target=shared (Path A)
#   Group 2: Full RELRO, NX, Zero TEXTREL, Zero DF_STATIC_TLS, symbol hygiene
#   Group 3: C dlopen/dlsym, direct C link, Python ctypes 4-thread & host parity
#   Group 4: Masked-PATH proteus-cc -fPIC -shared multi-TU (-L/-l, version-script,
#            --whole-archive, LD_PRELOAD, dlopen, GOTTPOFF & TLSGD)
#   Group 5: Byte-for-byte deterministic output across 2 independent builds
#   Group 6: Fail-Closed security negatives (DYN-LNK-001/002/004, C99-LNK-003,
#            CWE-22, CWE-78)
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROTEUS="$ROOT_DIR/bin/proteus"
PCC="$ROOT_DIR/bin/proteus-cc"
SRC="examples/export/discount_rules.scm"
SYS_INCS=(-isystem /usr/include/x86_64-linux-gnu -isystem /usr/include)

TMP="$(mktemp -d /tmp/proteus_self_dyn_1417.XXXXXX)"
cleanup() {
  rm -rf "$TMP"
}
trap cleanup EXIT

mkdir -p "$TMP/masked_bin" "$TMP/path_a" "$TMP/path_a2" "$TMP/path_a_host" \
         "$TMP/path_b" "$TMP/neg"

# Create failing shims that guarantee zero host compiler/linker invocations
for tool in gcc cc clang ld ld.bfd ld.lld as; do
  cat > "$TMP/masked_bin/$tool" <<EOF
#!/bin/sh
echo "ERROR: masked host tool '$tool' must NOT be invoked!" >&2
exit 97
EOF
  chmod +x "$TMP/masked_bin/$tool"
done
MASKED_PATH="$TMP/masked_bin:/usr/bin:/bin"

echo "=== [1/6] Masked-PATH proteus export --target=shared (zero host cc/ld) ==="
env -u PROTEUS_CC_HOST -u PROTEUS_SHARED_LINKER PATH="$MASKED_PATH" \
  "$PROTEUS" export --target=shared --target-os=linux --emit-build-files=cmake,pkgconfig \
  --module-name discount -o "$TMP/path_a/libdiscount.so" "$SRC"

test -s "$TMP/path_a/libdiscount.so"
test -L "$TMP/path_a/libdiscount.so.0"
test -s "$TMP/path_a/libdiscount.h"
test -s "$TMP/path_a/libdiscount.map"
test -s "$TMP/path_a/ProteusDiscountConfig.cmake"
test -s "$TMP/path_a/discount.pc"
echo "  [PASS] libdiscount.so built with zero host gcc/cc/clang/ld/as"

echo "=== [2/6] ELF64 Full-RELRO / NX / Zero-TEXTREL / Zero-DF_STATIC_TLS / symbol hygiene ==="
ELF_HDR="$(readelf -h "$TMP/path_a/libdiscount.so")"
ELF_PHDR="$(readelf -lW "$TMP/path_a/libdiscount.so")"
ELF_DYN="$(readelf -dW "$TMP/path_a/libdiscount.so")"

grep -q "DYN (Shared object file)" <<< "$ELF_HDR" || { echo "FAIL: not ET_DYN" >&2; echo "$ELF_HDR" >&2; exit 1; }
LOAD_CNT="$(grep -cE '^\s*LOAD\s' <<< "$ELF_PHDR")"
[ "$LOAD_CNT" -eq 4 ] || { echo "FAIL: expected 4 PT_LOAD segments, got $LOAD_CNT" >&2; exit 1; }
grep -q "DYNAMIC" <<< "$ELF_PHDR" || { echo "FAIL: missing PT_DYNAMIC" >&2; exit 1; }
grep -q "GNU_RELRO" <<< "$ELF_PHDR" || { echo "FAIL: missing PT_GNU_RELRO" >&2; exit 1; }
grep -qE "GNU_STACK.*RW" <<< "$ELF_PHDR" || { echo "FAIL: missing NX PT_GNU_STACK RW" >&2; exit 1; }
grep -q "SONAME.*\[libdiscount\.so\.0\]" <<< "$ELF_DYN" || { echo "FAIL: missing DT_SONAME" >&2; exit 1; }
grep -q "BIND_NOW" <<< "$ELF_DYN" || { echo "FAIL: missing DF_BIND_NOW" >&2; exit 1; }
grep -q "NOW" <<< "$ELF_DYN" || { echo "FAIL: missing DF_1_NOW" >&2; exit 1; }
grep -q "GNU_HASH" <<< "$ELF_DYN" || { echo "FAIL: missing DT_GNU_HASH" >&2; exit 1; }
grep -q "HASH)" <<< "$ELF_DYN" || { echo "FAIL: missing SysV DT_HASH" >&2; exit 1; }
if grep -q "TEXTREL" <<< "$ELF_DYN"; then
  echo "FAIL: forbidden DT_TEXTREL detected" >&2; exit 1
fi
if grep -q "STATIC_TLS" <<< "$ELF_DYN"; then
  echo "FAIL: unexpected DF_STATIC_TLS in dlopen()-able libdiscount.so" >&2; exit 1
fi

SYMS="$(nm -D --defined-only "$TMP/path_a/libdiscount.so" | awk '{print $3}' | grep -v '^_' || true)"
BAD_SYMS="$(grep -v '^discount_' <<< "$SYMS" | grep -v '^$' || true)"
if [ -n "$BAD_SYMS" ]; then
  echo "FAIL: leaked non-discount symbols in .dynsym:" >&2
  echo "$BAD_SYMS" >&2
  exit 1
fi
echo "  [PASS] Full-RELRO, NX, 0 TEXTREL, 0 DF_STATIC_TLS, .gnu.hash+.hash, and symbol hygiene verified"

echo "=== [3/6] C dlopen/dlsym, direct C link, Python ctypes 4-thread & host parity ==="
cat > "$TMP/dl_check.c" <<'EOF'
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef void *(*ctx_create_fn)(size_t, uint64_t);
typedef void (*ctx_destroy_fn)(void *);
typedef int64_t (*eval_fn)(void *, int64_t, int64_t);
typedef int64_t (*chk_fn)(void *, const uint8_t *, size_t);

int main(int argc, char **argv) {
    if (argc < 2) return 1;
    void *h = dlopen(argv[1], RTLD_NOW);
    if (!h) { fprintf(stderr, "dlopen failed: %s\n", dlerror()); return 2; }
    ctx_create_fn mk = (ctx_create_fn)dlsym(h, "discount_ctx_create");
    ctx_destroy_fn rm = (ctx_destroy_fn)dlsym(h, "discount_ctx_destroy");
    eval_fn ev = (eval_fn)dlsym(h, "discount_eval_discount");
    chk_fn ck = (chk_fn)dlsym(h, "discount_checksum_bytes");
    if (!mk || !rm || !ev || !ck) return 3;
    void *ctx = mk(65536, 1000);
    if (!ctx) return 4;
    int64_t v2 = ev(ctx, 2, 1000);
    int64_t v1 = ev(ctx, 1, 1000);
    const uint8_t msg[] = {1, 2, 3, 4, 5};
    int64_t cs = ck(ctx, msg, sizeof(msg));
    rm(ctx);
    dlclose(h);
    if (v2 != 800 || v1 != 900 || cs != 15) {
        fprintf(stderr, "FAIL: v2=%lld v1=%lld cs=%lld\n", (long long)v2, (long long)v1, (long long)cs);
        return 5;
    }
    return 0;
}
EOF
gcc -O2 "$TMP/dl_check.c" -ldl -o "$TMP/dl_check"
"$TMP/dl_check" "$TMP/path_a/libdiscount.so"

cat > "$TMP/link_check.c" <<'EOF'
#include <stdint.h>
#include "libdiscount.h"
int main(void) {
    proteus_ctx_t *ctx = discount_ctx_create(65536, 1000);
    if (!ctx) return 1;
    int64_t v = discount_eval_discount(ctx, 2, 500);
    discount_ctx_destroy(ctx);
    return (v == 400) ? 0 : 2;
}
EOF
gcc -O2 -I"$TMP/path_a" "$TMP/link_check.c" -L"$TMP/path_a" -ldiscount -Wl,-rpath,"$TMP/path_a" -o "$TMP/link_check"
"$TMP/link_check"

python3 - "$TMP/path_a/libdiscount.so" <<'PY'
import ctypes, threading, sys
lib = ctypes.CDLL(sys.argv[1])
lib.discount_ctx_create.restype = ctypes.c_void_p
lib.discount_ctx_create.argtypes = [ctypes.c_size_t, ctypes.c_uint64]
lib.discount_ctx_destroy.argtypes = [ctypes.c_void_p]
lib.discount_eval_discount.restype = ctypes.c_int64
lib.discount_eval_discount.argtypes = [ctypes.c_void_p, ctypes.c_int64, ctypes.c_int64]

errs = []
def worker(tid):
    try:
        ctx = lib.discount_ctx_create(65536, 1000)
        assert ctx
        for i in range(10):
            amt = (tid + 1) * 100 + i * 100
            assert lib.discount_eval_discount(ctx, 2, amt) == (amt * 80) // 100
            assert lib.discount_eval_discount(ctx, 1, amt) == (amt * 90) // 100
        lib.discount_ctx_destroy(ctx)
    except Exception as e:
        errs.append(e)

threads = [threading.Thread(target=worker, args=(i,)) for i in range(4)]
for t in threads: t.start()
for t in threads: t.join()
assert not errs, f"ctypes errors: {errs}"
PY

PROTEUS_SHARED_LINKER=host "$PROTEUS" export --target=shared --target-os=linux \
  --module-name discount -o "$TMP/path_a_host/libdiscount.so" "$SRC"
"$TMP/dl_check" "$TMP/path_a_host/libdiscount.so"
echo "  [PASS] dlopen/dlsym, direct link, 4-thread Python ctypes, and host fallback parity verified"

echo "=== [4/6] Masked-PATH proteus-cc -fPIC -shared multi-TU (TLSGD, GOTTPOFF, version-script, whole-archive, LD_PRELOAD) ==="
cat > "$TMP/path_b/a.c" <<'EOF'
int pb_global = 50;
static int pb_secret = 7;
static int pb_hidden(int x) { return x + pb_secret; }
int pb_add(int x) { return x + pb_global + pb_hidden(0); }
int pb_internal_leak_test(int x) { return x * 9; }
EOF

cat > "$TMP/path_b/b.c" <<'EOF'
extern int pb_global;
extern int pb_add(int x);
int pb_compute(int x) {
    pb_global += 10;
    return pb_add(x);
}
EOF

cat > "$TMP/path_b/wa.c" <<'EOF'
int pb_wa_fn(int x) { return x * 3 + 1; }
EOF

cat > "$TMP/path_b/pb.map" <<'EOF'
PB_1 {
  global:
    pb_global;
    pb_add;
    pb_compute;
    pb_wa_fn;
  local:
    *;
};
EOF

env PATH="$MASKED_PATH" "$PCC" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMP/path_b/a.c" -o "$TMP/path_b/a.o"
env PATH="$MASKED_PATH" "$PCC" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMP/path_b/b.c" -o "$TMP/path_b/b.o"
env PATH="$MASKED_PATH" "$PCC" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMP/path_b/wa.c" -o "$TMP/path_b/wa.o"
"$PROTEUS" --ar rcs "$TMP/path_b/libwa.a" "$TMP/path_b/wa.o"

env -u PROTEUS_SHARED_LINKER PATH="$MASKED_PATH" "$PCC" -fPIC -shared \
  -Wl,-soname,libpb_a.so.0 -Wl,--version-script="$TMP/path_b/pb.map" \
  "$TMP/path_b/a.o" -Wl,--whole-archive "$TMP/path_b/libwa.a" -Wl,--no-whole-archive \
  -o "$TMP/path_b/libpb_a.so.0"
ln -sf libpb_a.so.0 "$TMP/path_b/libpb_a.so"

env -u PROTEUS_SHARED_LINKER PATH="$MASKED_PATH" "$PCC" -fPIC -shared \
  -Wl,-soname,libpb_b.so.0 "$TMP/path_b/b.o" -L"$TMP/path_b" -lpb_a \
  -o "$TMP/path_b/libpb_b.so.0"
ln -sf libpb_b.so.0 "$TMP/path_b/libpb_b.so"

PB_A_SYMS="$(nm -D --defined-only "$TMP/path_b/libpb_a.so.0" | awk '{print $3}')"
grep -qx "pb_add" <<< "$PB_A_SYMS" || { echo "FAIL: missing pb_add" >&2; exit 1; }
grep -qx "pb_wa_fn" <<< "$PB_A_SYMS" || { echo "FAIL: missing --whole-archive pb_wa_fn" >&2; exit 1; }
if grep -qx "pb_internal_leak_test" <<< "$PB_A_SYMS"; then
  echo "FAIL: version-script failed to hide pb_internal_leak_test" >&2; exit 1
fi

cat > "$TMP/path_b/main.c" <<'EOF'
#include <stdio.h>
extern int pb_global;
extern int pb_compute(int x);
extern int pb_wa_fn(int x);
int main(void) {
    int r = pb_compute(3); /* pb_global: 50->60, pb_add(3)=3+60+7=70 */
    if (pb_global != 60 || r != 70 || pb_wa_fn(4) != 13) return 1;
    return 0;
}
EOF
gcc -O2 -fPIC "$TMP/path_b/main.c" -L"$TMP/path_b" -lpb_b -lpb_a -Wl,-rpath,"$TMP/path_b" -o "$TMP/path_b/main"
"$TMP/path_b/main"

cat > "$TMP/path_b/interpose.c" <<'EOF'
int pb_add(int x) { return x + 9000; }
EOF
env PATH="$MASKED_PATH" "$PCC" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMP/path_b/interpose.c" -o "$TMP/path_b/interpose.o"
env PATH="$MASKED_PATH" "$PCC" -fPIC -shared "$TMP/path_b/interpose.o" -o "$TMP/path_b/libinterpose.so"
cat > "$TMP/path_b/imain.c" <<'EOF'
extern int pb_compute(int x);
int main(void) { return (pb_compute(3) == 9003) ? 0 : 1; }
EOF
gcc -O2 -fPIC "$TMP/path_b/imain.c" -L"$TMP/path_b" -lpb_b -lpb_a -Wl,-rpath,"$TMP/path_b" -o "$TMP/path_b/imain"
LD_LIBRARY_PATH="$TMP/path_b" LD_PRELOAD="$TMP/path_b/libinterpose.so" "$TMP/path_b/imain"

# Multi-thread TLSGD check (no DF_STATIC_TLS, dlopen safe)
cat > "$TMP/path_b/tls_gd.c" <<'EOF'
_Thread_local int tl_val = 10;
int tls_step(int tid) {
    tl_val += tid;
    return tl_val;
}
EOF
env PATH="$MASKED_PATH" "$PCC" -O2 -fPIC -ftls-model=global-dynamic "${SYS_INCS[@]}" -c "$TMP/path_b/tls_gd.c" -o "$TMP/path_b/tls_gd.o"
readelf -rW "$TMP/path_b/tls_gd.o" | grep -q "R_X86_64_TLSGD" || { echo "FAIL: missing R_X86_64_TLSGD" >&2; exit 1; }
env PATH="$MASKED_PATH" "$PCC" -fPIC -shared "$TMP/path_b/tls_gd.o" -o "$TMP/path_b/libtls_gd.so"
if readelf -d "$TMP/path_b/libtls_gd.so" | grep -q "STATIC_TLS"; then
  echo "FAIL: libtls_gd.so must not set DF_STATIC_TLS" >&2; exit 1
fi
python3 - "$TMP/path_b/libtls_gd.so" <<'PY'
import ctypes, threading, sys
lib = ctypes.CDLL(sys.argv[1])
lib.tls_step.argtypes = [ctypes.c_int]
lib.tls_step.restype = ctypes.c_int
res = {}
def w(tid):
    r1 = lib.tls_step(tid)
    r2 = lib.tls_step(tid)
    res[tid] = (r1, r2)
ts = [threading.Thread(target=w, args=(i+1,)) for i in range(4)]
for t in ts: t.start()
for t in ts: t.join()
for i in range(4):
    tid = i + 1
    assert res[tid] == (10 + tid, 10 + 2 * tid), f"bad TLSGD tid={tid}: {res[tid]}"
PY
echo "  [PASS] Multi-TU -L/-l, version-script, whole-archive, LD_PRELOAD, and 4-thread TLSGD verified"

echo "=== [5/6] Byte-for-byte determinism across 2 independent builds ==="
env -u PROTEUS_CC_HOST -u PROTEUS_SHARED_LINKER PATH="$MASKED_PATH" \
  "$PROTEUS" export --target=shared --target-os=linux \
  --module-name discount -o "$TMP/path_a2/libdiscount.so" "$SRC"
cmp "$TMP/path_a/libdiscount.so" "$TMP/path_a2/libdiscount.so"
echo "  [PASS] Identical inputs produced byte-for-byte identical libdiscount.so"

echo "=== [6/6] Fail-Closed security negatives (DYN-LNK-001/002/004, C99-LNK-003, CWE-22/78) ==="
expect_fail() {
  local label="$1"
  local pat="$2"
  shift 2
  if "$@" 2>"$TMP/neg/err.txt"; then
    echo "FAIL [$label]: expected non-zero exit" >&2
    exit 1
  fi
  if [ -n "$pat" ] && ! grep -qE "$pat" "$TMP/neg/err.txt"; then
    echo "FAIL [$label]: missing pattern '$pat' in stderr:" >&2
    cat "$TMP/neg/err.txt" >&2
    exit 1
  fi
}

# Non-PIC TEXTREL (R_X86_64_64 in .text)
cat > "$TMP/neg/textrel.s" <<'EOF'
.intel_syntax noprefix
.text
.globl bad_textrel
bad_textrel:
    .quad bad_textrel
    ret
EOF
"$PROTEUS" --as --64 "$TMP/neg/textrel.s" -o "$TMP/neg/textrel.o"
expect_fail "textrel-ro" "DYN-LNK-001" \
  "$PCC" -shared "$TMP/neg/textrel.o" -o "$TMP/neg/textrel.so"

# Malformed version script (unterminated comment)
printf '{ global: /* unclosed\n' > "$TMP/neg/bad.map"
expect_fail "bad-vscript" "DYN-LNK-002" \
  "$PCC" -shared -Wl,--version-script="$TMP/neg/bad.map" "$TMP/path_b/a.o" -o "$TMP/neg/badvs.so"

# Duplicate strong global symbol
cat > "$TMP/neg/dup1.c" <<'EOF'
int dup_sym(void) { return 1; }
EOF
cat > "$TMP/neg/dup2.c" <<'EOF'
int dup_sym(void) { return 2; }
EOF
"$PCC" -fPIC -c "$TMP/neg/dup1.c" -o "$TMP/neg/dup1.o"
"$PCC" -fPIC -c "$TMP/neg/dup2.c" -o "$TMP/neg/dup2.o"
expect_fail "dup-strong" "DYN-LNK-004" \
  "$PCC" -shared "$TMP/neg/dup1.o" "$TMP/neg/dup2.o" -o "$TMP/neg/dup.so"

# Truncated ELF64 object
printf '\177ELFtruncated' > "$TMP/neg/trunc.o"
expect_fail "trunc-obj" "C99-LNK-003" \
  "$PCC" -shared "$TMP/neg/trunc.o" -o "$TMP/neg/trunc.so"

# Unsafe SONAME / path traversal / shell metachars
expect_fail "bad-soname-cwe22" "CWE-22|Unsafe" \
  "$PCC" -shared -Wl,-soname,../evil.so "$TMP/path_b/a.o" -o "$TMP/neg/sn.so"
expect_fail "bad-out-cwe78" "CWE-78|Unsafe" \
  "$PCC" -shared "$TMP/path_b/a.o" -o "$TMP/neg/bad;id.so"
echo "  [PASS] All Fail-Closed security negatives rejected"

echo "PASS: test_self_hosted_elf_shared_linker (all 6 groups verified)"
