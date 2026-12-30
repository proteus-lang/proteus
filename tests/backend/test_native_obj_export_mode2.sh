#!/usr/bin/env bash
# =======================================================================
# Mode 2 Shared Runtime C API & Native --target=obj Direct Export E2E
# Issue #1325 (DSN-33-14):
#   Group 1: x86-64 zero-CC --target=obj + <stem>.h + nm -g hygiene + PIE
#   Group 2: Generational handles ([gen:32|idx:32]), fixnum 0 handle,
#            Moving GC stress (small heap_bytes), bidirectional C<->Scheme
#            reentrancy + proteus_exit_frame_t magic & prev chain
#   Group 3: Security negatives (CWE-416 FFI-HANDLE-002, CWE-755
#            FFI-EXN-BARRIER-001, CWE-22 unsafe output/header paths)
#   Group 4: AArch64 --target=aarch64-obj + aarch64-linux-gnu-gcc + qemu
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT_DIR"

COMPILER="${PROTEUS_COMPILER_BIN:-build/proteus-modular}"
if [ ! -x "$COMPILER" ]; then
    echo "FAIL: compiler binary not found: $COMPILER" >&2
    exit 1
fi

TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_mode2_XXXXXX")"
trap 'rm -rf "$TMPDIR"' EXIT

# Check host compilers
GCC_X86="$(command -v gcc || true)"
if [ -z "$GCC_X86" ]; then
    echo "FAIL: host gcc is required to link the Mode 2 C host harness" >&2
    exit 1
fi

echo "=== [1/4] Mode 2 Scheme module & x86-64 zero-CC --target=obj ==="

cat > "$TMPDIR/discount.scm" <<'EOF'
(define-export (calc-add (a i64) (b i64)) -> i64
  (+ a b))

(define-export (calc-i32 (x i32) (y i32)) -> i32
  (+ x y))

(define-export (calc-u64 (x u64)) -> u64
  (+ x 1))

(define-export (is-pos (x i64)) -> bool
  (> x 0))

(define-export (sum-bytes (buf bytes-slice)) -> i64
  (let ((n (bytevector-length buf)))
    (let loop ((i 0) (acc 0))
      (if (>= i n)
          acc
          (loop (+ i 1) (+ acc (bytevector-u8-ref buf i)))))))

(define-export (echo-upper (buf bytes-slice) (out bytes-out)) -> status-i32
  (let* ((n (bytevector-length buf))
         (m (if (< n out) n out))
         (res (make-bytevector m 0)))
    (let loop ((i 0))
      (if (>= i m)
          res
          (let ((b (bytevector-u8-ref buf i)))
            (bytevector-u8-set! res i (if (and (>= b 97) (<= b 122)) (- b 32) b))
            (loop (+ i 1)))))))

(define-export (make-pair-handle (a i64) (b i64)) -> handle
  (cons a b))

(define-export (make-zero-handle) -> handle
  0)

(define-export (pair-handle-sum (h handle)) -> i64
  (+ (car h) (cdr h)))

(define-export (zero-handle-val (h handle)) -> i64
  h)

(define-export (alloc-gc-churn (n i64)) -> i64
  (let loop ((i 0) (acc 0))
    (if (>= i n)
        acc
        (let ((p (cons i (+ i 1)))
              (v (vector i (+ i 2) (+ i 3))))
          (loop (+ i 1) (+ acc (- (car p) (vector-ref v 0))))))))

(define-export (boom-exn (x i64)) -> i64
  (if (= x 0)
      (error "boom from scheme")
      (+ x 100)))

(define-export (call-host-cb (x i64)) -> i64
  (let ((p (cons x (+ x 10))))
    (let ((cb-res (%call-foreign (quote (c fixnum host_reenter_cb (fixnum) #f #t)) (+ x 1))))
      (+ (car p) (+ (cdr p) cb-res)))))
EOF

# Force non-existent host C compiler to prove ZERO host CC dependency!
PROTEUS_CC_HOST="/nonexistent/proteus-no-cc" \
    "$COMPILER" --target=obj --gc=dual-space \
    --module-name=discount \
    -o "$TMPDIR/discount.o" \
    "$TMPDIR/discount.scm"

test -f "$TMPDIR/discount.o"
test -f "$TMPDIR/discount.h"

# Verify ELF64 ET_REL x86-64
READELF_OUT="$(readelf -h "$TMPDIR/discount.o")"
echo "$READELF_OUT" | grep -q "ELF64" || { echo "FAIL: not ELF64"; exit 1; }
echo "$READELF_OUT" | grep -q "REL (Relocatable file)" || { echo "FAIL: not ET_REL"; exit 1; }
echo "$READELF_OUT" | grep -q "Advanced Micro Devices X86-64" || { echo "FAIL: not x86-64"; exit 1; }

# Verify header declares Mode 2 API and does NOT require proteus_ctx_t
grep -q "proteus_rt_init" "$TMPDIR/discount.h" || { echo "FAIL: header missing proteus_rt_init"; exit 1; }
grep -q "proteus_rt_shutdown" "$TMPDIR/discount.h" || { echo "FAIL: header missing proteus_rt_shutdown"; exit 1; }
grep -q "proteus_handle_release" "$TMPDIR/discount.h" || { echo "FAIL: header missing proteus_handle_release"; exit 1; }
grep -q "proteus_handle_is_valid" "$TMPDIR/discount.h" || { echo "FAIL: header missing proteus_handle_is_valid"; exit 1; }
grep -q "proteus_last_error_message" "$TMPDIR/discount.h" || { echo "FAIL: header missing proteus_last_error_message"; exit 1; }
grep -q "proteus_last_error_code" "$TMPDIR/discount.h" || { echo "FAIL: header missing proteus_last_error_code"; exit 1; }
grep -q "proteus_exit_frame_current" "$TMPDIR/discount.h" || { echo "FAIL: header missing proteus_exit_frame_current"; exit 1; }
grep -q "discount_calc_add" "$TMPDIR/discount.h" || { echo "FAIL: header missing discount_calc_add"; exit 1; }
if grep -q "proteus_ctx_t" "$TMPDIR/discount.h"; then
    echo "FAIL: Mode 2 header must not contain proteus_ctx_t" >&2
    exit 1
fi

# Verify strict symbol hygiene: ONLY Mode 2 API + exported discount_* symbols are global defined
NM_GLOBALS="$(nm -g --defined-only "$TMPDIR/discount.o" | awk '{print $3}' | sort)"
echo "x86-64 global defined symbols:"
echo "$NM_GLOBALS" | sed 's/^/  /'
for forbidden in _start scheme_entry proteus_gc_collect proteus_gc_state proteus_fn_calc_add proteus_gvar_; do
    if echo "$NM_GLOBALS" | grep -q "^${forbidden}"; then
        echo "FAIL: internal symbol leaked as global: $forbidden" >&2
        exit 1
    fi
done
for required in proteus_rt_init proteus_rt_shutdown proteus_handle_release proteus_handle_is_valid proteus_last_error_message proteus_last_error_code proteus_exit_frame_current discount_calc_add discount_echo_upper discount_make_pair_handle; do
    if ! echo "$NM_GLOBALS" | grep -qx "$required"; then
        echo "FAIL: missing required global symbol: $required" >&2
        exit 1
    fi
done
echo "[PASS] x86-64 ELF64 ET_REL zero-CC build, header, and symbol hygiene verified"

echo "=== [2/4] & [3/4] C host harness (Mode 2, GC stress, reentrancy, CWE-416/755) ==="

cat > "$TMPDIR/host.c" <<'EOF'
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "discount.h"

static int g_cb_calls = 0;
static int g_cb_saw_valid_frame = 0;
static int g_cb_nested_ok = 0;

int64_t host_reenter_cb(int64_t v) {
    g_cb_calls++;
    const proteus_exit_frame_t *ef = proteus_exit_frame_current();
    if (ef != NULL && ef->magic == PROTEUS_EXIT_FRAME_MAGIC && ef->saved_sp != 0) {
        g_cb_saw_valid_frame = 1;
    }
    /* Re-enter Scheme from inside C callback and force heap churn (Moving GC) */
    int64_t c = discount_alloc_gc_churn(2000);
    int64_t a = discount_calc_add(v, 100);
    if (c == 0 && a == v + 100) {
        g_cb_nested_ok = 1;
    }
    /* Verify exit frame is still intact after nested return */
    const proteus_exit_frame_t *ef2 = proteus_exit_frame_current();
    assert(ef2 == ef && ef2 != NULL && ef2->magic == PROTEUS_EXIT_FRAME_MAGIC);
    return a;
}

int main(void) {
    /* Calling before init must fail safely with -1 */
    assert(discount_calc_add(1, 2) == -1);
    assert(proteus_last_error_code() == -1);

    /* Init with small heap (256 KiB => 128 KiB semi-space) to force frequent Moving GCs */
    proteus_rt_config_t cfg;
    memset(&cfg, 0, sizeof(cfg));
    cfg.heap_bytes = 256U * 1024U;
    assert(proteus_rt_init(&cfg) == PROTEUS_OK);
    /* Idempotent second init */
    assert(proteus_rt_init(&cfg) == PROTEUS_OK);
    assert(proteus_exit_frame_current() == NULL);

    /* Basic scalar exports */
    assert(discount_calc_add(19, 23) == 42);
    assert(discount_calc_i32(-5, 17) == 12);
    assert(discount_calc_u64(41ULL) == 42ULL);
    assert(discount_is_pos(1) == 1);
    assert(discount_is_pos(-1) == 0);
    assert(discount_is_pos(0) == 0);

    /* bytes-slice input */
    const uint8_t msg[] = { 1, 2, 3, 4, 5, 10 };
    assert(discount_sum_bytes(msg, sizeof(msg)) == 25);
    /* NULL ptr with non-zero len must fail safely */
    assert(discount_sum_bytes(NULL, 4) == PROTEUS_ERR_INVALID_ARG);
    /* NULL ptr with zero len is allowed */
    assert(discount_sum_bytes(NULL, 0) == 0);

    /* bytes-out output */
    const char *src = "hello mode2";
    uint8_t out_buf[32];
    size_t out_len = 0;
    assert(discount_echo_upper((const uint8_t *)src, strlen(src), out_buf, sizeof(out_buf), &out_len) == PROTEUS_OK);
    assert(out_len == strlen(src));
    assert(memcmp(out_buf, "HELLO MODE2", out_len) == 0);
    /* Buffer too small */
    uint8_t tiny[3];
    size_t tiny_len = 0;
    assert(discount_echo_upper((const uint8_t *)src, strlen(src), tiny, sizeof(tiny), &tiny_len) == PROTEUS_OK);
    assert(tiny_len == 3 && memcmp(tiny, "HEL", 3) == 0);

    /* Generational handles (including fixnum 0 value!) */
    proteus_handle_t h_zero = discount_make_zero_handle();
    assert(h_zero != PROTEUS_INVALID_HANDLE);
    assert(proteus_handle_is_valid(h_zero) == 1);
    assert(discount_zero_handle_val(h_zero) == 0);

    proteus_handle_t hs[16];
    for (int i = 0; i < 16; i++) {
        hs[i] = discount_make_pair_handle(i * 10, i * 10 + 7);
        assert(hs[i] != PROTEUS_INVALID_HANDLE);
        assert(proteus_handle_is_valid(hs[i]) == 1);
    }

    /* Moving GC stress: 10,000+ pair & vector allocations inside 128 KiB semi-space */
    assert(discount_alloc_gc_churn(12000) == 0);
    for (int i = 0; i < 16; i++) {
        assert(proteus_handle_is_valid(hs[i]) == 1);
        int64_t expected = (i * 10) + (i * 10 + 7);
        assert(discount_pair_handle_sum(hs[i]) == expected);
    }
    assert(discount_zero_handle_val(h_zero) == 0);

    /* Bidirectional C -> Scheme -> C -> Scheme reentrancy + exit-frame magic */
    int64_t cb_total = discount_call_host_cb(5);
    /* p = (5 . 15), cb(6) -> 106, total = 5 + 15 + 106 = 126 */
    assert(cb_total == 126);
    assert(g_cb_calls == 1);
    assert(g_cb_saw_valid_frame == 1);
    assert(g_cb_nested_ok == 1);
    assert(proteus_exit_frame_current() == NULL);

    /* Re-verify handles survived reentrant GC churn too */
    for (int i = 0; i < 16; i++) {
        assert(discount_pair_handle_sum(hs[i]) == (i * 10) + (i * 10 + 7));
    }

    /* CWE-416 / FFI-HANDLE-002: release, double-free, stale reuse, invalid handles */
    proteus_handle_t h_old = hs[0];
    assert(proteus_handle_release(h_old) == PROTEUS_OK);
    assert(proteus_handle_is_valid(h_old) == 0);
    assert(proteus_handle_release(h_old) == PROTEUS_ERR_INVALID_HANDLE);
    assert(proteus_last_error_code() == PROTEUS_ERR_INVALID_HANDLE);
    assert(strstr(proteus_last_error_message(), "FFI-HANDLE-002") != NULL);
    assert(discount_pair_handle_sum(h_old) == PROTEUS_ERR_INVALID_HANDLE);
    assert(strstr(proteus_last_error_message(), "FFI-HANDLE-002") != NULL);
    /* Allocate a new handle; slot is reused with bumped generation so h_old MUST remain stale */
    proteus_handle_t h_new = discount_make_pair_handle(99, 1);
    assert(h_new != h_old);
    assert(proteus_handle_is_valid(h_new) == 1);
    assert(proteus_handle_is_valid(h_old) == 0);
    assert(discount_pair_handle_sum(h_old) == PROTEUS_ERR_INVALID_HANDLE);
    assert(discount_pair_handle_sum(h_new) == 100);
    /* Out-of-range and zero handles */
    assert(proteus_handle_is_valid(0) == 0);
    assert(proteus_handle_release(0) == PROTEUS_ERR_INVALID_HANDLE);
    assert(proteus_handle_is_valid((1ULL << 32) | 5000ULL) == 0);
    assert(proteus_handle_release((1ULL << 32) | 5000ULL) == PROTEUS_ERR_INVALID_HANDLE);

    /* CWE-755 / FFI-EXN-BARRIER-001: uncaught Scheme exception MUST NOT kill host */
    assert(discount_boom_exn(7) == 107);
    assert(discount_boom_exn(0) == PROTEUS_ERR_EXCEPTION);
    assert(proteus_last_error_code() == PROTEUS_ERR_EXCEPTION);
    assert(strstr(proteus_last_error_message(), "FFI-EXN-BARRIER-001") != NULL);
    assert(proteus_exit_frame_current() == NULL);
    /* Runtime remains healthy after caught exception */
    assert(discount_calc_add(20, 22) == 42);

    /* Shutdown invalidates all surviving handles */
    proteus_rt_shutdown();
    assert(proteus_handle_is_valid(h_new) == 0);
    assert(proteus_handle_is_valid(h_zero) == 0);
    assert(discount_calc_add(1, 1) == -1);

    printf("ALL MODE2 CHECKS PASSED\n");
    return 0;
}
EOF

"$GCC_X86" -Wall -Wextra -Werror -O2 -fPIE -pie -I"$TMPDIR" \
    "$TMPDIR/host.c" "$TMPDIR/discount.o" -o "$TMPDIR/host_x86"
"$TMPDIR/host_x86" | grep -q "ALL MODE2 CHECKS PASSED" || { echo "FAIL: x86-64 host binary failed"; exit 1; }
echo "[PASS] x86-64 Mode 2 host execution, Moving GC stress, reentrancy, CWE-416 & CWE-755 passed"

# Group 3c: CWE-22 unsafe output path rejection
if "$COMPILER" --target=obj -o "$TMPDIR/../proteus_cwe22_escape.o" "$TMPDIR/discount.scm" 2>"$TMPDIR/cwe22.err"; then
    echo "FAIL: unsafe output path (..) should have been rejected (CWE-22)" >&2
    exit 1
fi
grep -q "CWE-22" "$TMPDIR/cwe22.err" || { echo "FAIL: expected CWE-22 diagnostic, got:"; cat "$TMPDIR/cwe22.err"; exit 1; }
echo "[PASS] CWE-22 path traversal rejection verified"

# Optional bin/proteus export --target=obj smoke check when unified CLI exists
if [ -x "bin/proteus" ]; then
    PROTEUS_CC_HOST="/nonexistent/proteus-no-cc" \
        bin/proteus export --target=obj --module-name=discount \
        -o "$TMPDIR/discount_cli.o" "$TMPDIR/discount.scm"
    test -f "$TMPDIR/discount_cli.o" && test -f "$TMPDIR/discount_cli.h"
    echo "[PASS] bin/proteus export --target=obj smoke check passed"
fi

echo "=== [4/4] AArch64 cross-target --target=aarch64-obj + qemu-aarch64 ==="
AARCH64_CC="$(command -v aarch64-linux-gnu-gcc || true)"
QEMU_AARCH64="$(command -v qemu-aarch64 || true)"
if [ -z "$AARCH64_CC" ] || [ -z "$QEMU_AARCH64" ]; then
    echo "[SKIP] aarch64-linux-gnu-gcc or qemu-aarch64 not installed"
else
    PROTEUS_CC_HOST="/nonexistent/proteus-no-cc" \
        "$COMPILER" --target=aarch64-obj \
        --module-name=discount \
        -o "$TMPDIR/discount_arm64.o" \
        "$TMPDIR/discount.scm"
    test -f "$TMPDIR/discount_arm64.o"
    test -f "$TMPDIR/discount_arm64.h"

    ARM_READELF="$(readelf -h "$TMPDIR/discount_arm64.o")"
    echo "$ARM_READELF" | grep -q "ELF64" || { echo "FAIL: arm64 not ELF64"; exit 1; }
    echo "$ARM_READELF" | grep -q "REL (Relocatable file)" || { echo "FAIL: arm64 not ET_REL"; exit 1; }
    echo "$ARM_READELF" | grep -q "AArch64" || { echo "FAIL: not EM_AARCH64"; exit 1; }

    ARM_GLOBALS="$(nm -g --defined-only "$TMPDIR/discount_arm64.o" | awk '{print $3}' | sort)"
    for forbidden in _start scheme_entry proteus_fn_calc_add proteus_gvar_; do
        if echo "$ARM_GLOBALS" | grep -q "^${forbidden}"; then
            echo "FAIL: arm64 internal symbol leaked as global: $forbidden" >&2
            exit 1
        fi
    done
    for required in proteus_rt_init proteus_rt_shutdown proteus_handle_release proteus_handle_is_valid proteus_last_error_message proteus_last_error_code proteus_exit_frame_current discount_calc_add; do
        if ! echo "$ARM_GLOBALS" | grep -qx "$required"; then
            echo "FAIL: arm64 missing required global symbol: $required" >&2
            exit 1
        fi
    done

    # Build freestanding AArch64 C host harness (works even without libc6-dev-arm64-cross)
    # GCC provides freestanding <stddef.h> and <stdint.h> built in.
    cat > "$TMPDIR/host_arm64.c" <<'ARMEOF'
#include "discount_arm64.h"

static void arm_exit(int code) {
    register long x0 __asm__("x0") = code;
    register long x8 __asm__("x8") = 94; /* exit_group */
    __asm__ volatile("svc #0" :: "r"(x0), "r"(x8));
    __builtin_unreachable();
}

static void arm_puts(const char *s) {
    size_t n = 0;
    while (s[n]) n++;
    register long x0 __asm__("x0") = 1;
    register long x1 __asm__("x1") = (long)s;
    register long x2 __asm__("x2") = (long)n;
    register long x8 __asm__("x8") = 64; /* write */
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x1), "r"(x2), "r"(x8) : "memory");
}

static void fail(int code, const char *msg) {
    arm_puts("ARM64 FAIL: ");
    arm_puts(msg);
    arm_puts("\n");
    arm_exit(code);
}

static int my_contains(const char *hay, const char *needle) {
    if (!hay || !needle) return 0;
    for (size_t i = 0; hay[i]; i++) {
        size_t j = 0;
        while (needle[j] && hay[i + j] == needle[j]) j++;
        if (!needle[j]) return 1;
    }
    return 0;
}

static int my_memeq(const uint8_t *a, const char *b, size_t n) {
    for (size_t i = 0; i < n; i++) {
        if (a[i] != (uint8_t)b[i]) return 0;
    }
    return 1;
}

static int g_cb_ok = 0;

int64_t host_reenter_cb(int64_t v) {
    const proteus_exit_frame_t *ef = proteus_exit_frame_current();
    if (!ef || ef->magic != PROTEUS_EXIT_FRAME_MAGIC || ef->saved_sp == 0)
        fail(50, "exit-frame invalid in callback");
    int64_t c = discount_alloc_gc_churn(100);
    int64_t a = discount_calc_add(v, 100);
    if (c == 0 && a == v + 100 && proteus_exit_frame_current() == ef)
        g_cb_ok = 1;
    return a;
}

void _start(void) {
    if (discount_calc_add(1, 2) != -1) fail(1, "pre-init call");
    if (proteus_rt_init((const proteus_rt_config_t *)0) != PROTEUS_OK) fail(2, "rt_init");
    if (proteus_rt_init((const proteus_rt_config_t *)0) != PROTEUS_OK) fail(3, "idempotent init");
    if (proteus_exit_frame_current() != (const proteus_exit_frame_t *)0) fail(4, "exit_frame init");

    if (discount_calc_add(19, 23) != 42) fail(5, "calc_add");
    if (discount_calc_i32(-5, 17) != 12) fail(6, "calc_i32");
    if (discount_calc_u64(41ULL) != 42ULL) fail(7, "calc_u64");
    if (discount_is_pos(1) != 1 || discount_is_pos(-1) != 0) fail(8, "is_pos");

    const uint8_t msg[6] = { 1, 2, 3, 4, 5, 10 };
    if (discount_sum_bytes(msg, 6) != 25) fail(9, "sum_bytes");
    if (discount_sum_bytes((const uint8_t *)0, 4) != PROTEUS_ERR_INVALID_ARG) fail(10, "null slice");

    const char *src = "hello arm64";
    uint8_t out_buf[32];
    size_t out_len = 0;
    if (discount_echo_upper((const uint8_t *)src, 11, out_buf, sizeof(out_buf), &out_len) != PROTEUS_OK)
        fail(11, "echo_upper rc");
    if (out_len != 11 || !my_memeq(out_buf, "HELLO ARM64", 11)) fail(12, "echo_upper data");

    proteus_handle_t h_zero = discount_make_zero_handle();
    if (h_zero == PROTEUS_INVALID_HANDLE || proteus_handle_is_valid(h_zero) != 1) fail(13, "h_zero");
    if (discount_zero_handle_val(h_zero) != 0) fail(14, "h_zero val");

    proteus_handle_t h_pair = discount_make_pair_handle(30, 12);
    if (h_pair == PROTEUS_INVALID_HANDLE || discount_pair_handle_sum(h_pair) != 42) fail(15, "h_pair");

    if (discount_call_host_cb(5) != 126 || !g_cb_ok) fail(16, "bidirectional cb");
    if (proteus_exit_frame_current() != (const proteus_exit_frame_t *)0) fail(17, "exit_frame clear");

    if (proteus_handle_release(h_pair) != PROTEUS_OK) fail(18, "release");
    if (proteus_handle_is_valid(h_pair) != 0) fail(19, "released valid");
    if (proteus_handle_release(h_pair) != PROTEUS_ERR_INVALID_HANDLE) fail(20, "double free");
    if (!my_contains(proteus_last_error_message(), "FFI-HANDLE-002")) fail(21, "FFI-HANDLE-002");
    if (discount_pair_handle_sum(h_pair) != PROTEUS_ERR_INVALID_HANDLE) fail(22, "stale lookup");

    proteus_handle_t h_new = discount_make_pair_handle(99, 1);
    if (h_new == h_pair || discount_pair_handle_sum(h_new) != 100) fail(23, "gen bump");

    if (discount_boom_exn(7) != 107) fail(24, "boom ok");
    if (discount_boom_exn(0) != PROTEUS_ERR_EXCEPTION) fail(25, "boom exn");
    if (!my_contains(proteus_last_error_message(), "FFI-EXN-BARRIER-001")) fail(26, "FFI-EXN-BARRIER-001");
    if (discount_calc_add(20, 22) != 42) fail(27, "post-exn ok");

    proteus_rt_shutdown();
    if (proteus_handle_is_valid(h_new) != 0 || proteus_handle_is_valid(h_zero) != 0) fail(28, "shutdown inv");
    arm_puts("ALL MODE2 CHECKS PASSED\n");
    arm_exit(0);
}
ARMEOF

    "$AARCH64_CC" -Wall -Wextra -Werror -O2 -ffreestanding -nostdlib -static -I"$TMPDIR" \
        "$TMPDIR/host_arm64.c" "$TMPDIR/discount_arm64.o" -o "$TMPDIR/host_arm64"
    "$QEMU_AARCH64" "$TMPDIR/host_arm64" | grep -q "ALL MODE2 CHECKS PASSED" \
        || { echo "FAIL: AArch64 qemu host binary failed"; exit 1; }
    echo "[PASS] AArch64 Mode 2 direct export & qemu-aarch64 execution passed"
fi

echo "=== [PASS] All Mode 2 Native Object Export tests passed (#1325) ==="
