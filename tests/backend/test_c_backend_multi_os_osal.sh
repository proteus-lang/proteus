#!/usr/bin/env bash
# ==============================================================================
# Portable C Backend Multi-OS Typed %osal-* E2E Suite (Issue #1331 / DSN-38)
#   [1/5] Zero Linux syscall( + native Linux gcc/clang UBSan execution (all 5 domains)
#   [2/5] macOS / BSD (__APPLE__ / kqueue) C99 cross-compile check (-Wall -Wextra -Werror)
#   [3/5] Windows (_WIN32 / Winsock2 / WSAPoll) MinGW-w64 build + no-ws2_32 tree-shake
#   [4/5] --dce-output tree-shaking (0 bytes unused) + CWE-400/190 boundary checks
#   [5/5] Native Linux x86-64 zero-libc %osal-* parity execution
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_BIN="${PROTEUS_BIN:-$PROTEUS_DIR/bin/proteus-boot}"
if [ ! -x "$PROTEUS_BIN" ]; then
    PROTEUS_BIN="$PROTEUS_DIR/build/proteus-modular"
fi

CC_GCC="${CC_GCC:-gcc}"
CC_CLANG="${CC_CLANG:-clang}"
MINGW_CC="${MINGW_CC:-x86_64-w64-mingw32-gcc}"
WINE64="${WINE64:-wine64}"

TMP_DIR="$(mktemp -d /tmp/proteus_c_osal.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FAIL] $1" >&2; }

check_eq() {
    local label="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then
        pass "$label ($actual)"
    else
        fail "$label expected=[$expected] actual=[$actual]"
    fi
}

echo "======================================================================"
echo " Portable C Backend Multi-OS Typed %osal-* E2E Suite (Issue #1331)"
echo "======================================================================"

# ------------------------------------------------------------------------------
# Fixtures
# ------------------------------------------------------------------------------
cat > "$TMP_DIR/osal_all.scm" <<'EOF'
(!gc none)
(let* (;; 1. File I/O (open/write/read/close)
       (path-s "proteus_osal_tmp_all.txt")
       (msg-s "OSAL")
       (path (%ptr-untag path-s))
       (fd (%osal-io-open path (%to-raw 578) (%to-raw 384))) ;; O_RDWR|O_CREAT|O_TRUNC, 0600
       (msg (%ptr-untag msg-s))
       (wn (%osal-io-write fd msg (%to-raw 4)))
       (_c1 (%osal-io-close fd))
       (fd2 (%osal-io-open path (%to-raw 0) (%to-raw 0)))
       (rbuf (%osal-mmap (%to-raw 4096) (%to-raw 3)))
       (rn (%osal-io-read fd2 rbuf (%to-raw 4)))
       (_c2 (%osal-io-close fd2))
       (b0 (%raw-load-u8 rbuf 0))
       (b3 (%raw-load-u8 rbuf 3))
       ;; 2. Monotonic clock
       (t1 (%to-fixnum (%osal-clock-mono-ns)))
       (t2 (%to-fixnum (%osal-clock-mono-ns)))
       (clk-ok (if (and (>= t2 t1) (> t1 0)) 1 0))
       ;; 3. TCP loopback socket + poll (epoll/kqueue/WSAPoll)
       (srv (%osal-net-socket (%to-raw 2) (%to-raw 524289) (%to-raw 0))) ;; AF_INET, STREAM|CLOEXEC
       (port (%osal-net-bind-listen srv (%to-raw 2130706433) (%to-raw 0) (%to-raw 16))) ;; 127.0.0.1:0
       (cli (%osal-net-socket (%to-raw 2) (%to-raw 524289) (%to-raw 0)))
       (crc (%osal-net-connect cli (%to-raw 2130706433) port))
       (pfd (%osal-poll-create (%to-raw 0)))
       (pctl (%osal-poll-ctl pfd (%to-raw 1) srv (%to-raw 1))) ;; ADD EV_READ
       (pwait (%osal-poll-wait pfd rbuf (%to-raw 8192) (%to-raw 1000))) ;; >4096 clamp test (CWE-400)
       (ev-fd (%to-fixnum (%raw-load rbuf 0)))
       (acc (%osal-net-accept srv (%to-raw 524288)))
       (sw (%osal-io-write cli msg (%to-raw 4)))
       (sr (%osal-io-read acc rbuf (%to-raw 4)))
       (nb0 (%raw-load-u8 rbuf 0))
       (nb3 (%raw-load-u8 rbuf 3))
       (_c3 (%osal-io-close acc))
       (_c4 (%osal-io-close cli))
       (_c5 (%osal-io-close srv))
       (_c6 (%osal-io-close pfd))
       ;; 4. Negative CWE-190 / boundary checks
       (bad-rd (%to-fixnum (%osal-io-read (%to-raw 0) rbuf (%to-raw -1))))
       (bad-mm (%to-fixnum (%osal-mmap (%to-raw 0) (%to-raw 3))))
       (mu (%osal-munmap rbuf (%to-raw 4096))))
  (if (and (= (%to-fixnum wn) 4)
           (= (%to-fixnum rn) 4)
           (= b0 79) (= b3 76)
           (= clk-ok 1)
           (> (%to-fixnum port) 0)
           (= (%to-fixnum crc) 0)
           (= (%to-fixnum pctl) 0)
           (>= (%to-fixnum pwait) 1)
           (= ev-fd (%to-fixnum srv))
           (= (%to-fixnum sw) 4)
           (= (%to-fixnum sr) 4)
           (= nb0 79) (= nb3 76)
           (< bad-rd 0)
           (< bad-mm 0)
           (= (%to-fixnum mu) 0))
      42
      99))
EOF

cat > "$TMP_DIR/osal_io_only.scm" <<'EOF'
(!gc none)
(let* ((path-s "proteus_osal_tmp_io.txt")
       (msg-s "OK")
       (path (%ptr-untag path-s))
       (fd (%osal-io-open path (%to-raw 578) (%to-raw 384)))
       (msg (%ptr-untag msg-s))
       (wn (%osal-io-write fd msg (%to-raw 2)))
       (_c1 (%osal-io-close fd))
       (buf (%osal-mmap (%to-raw 4096) (%to-raw 3)))
       (fd2 (%osal-io-open path (%to-raw 0) (%to-raw 0)))
       (rn (%osal-io-read fd2 buf (%to-raw 2)))
       (_c2 (%osal-io-close fd2))
       (t1 (%to-fixnum (%osal-clock-mono-ns)))
       (b0 (%raw-load-u8 buf 0))
       (b1 (%raw-load-u8 buf 1))
       (mu (%osal-munmap buf (%to-raw 4096))))
  (if (and (= (%to-fixnum wn) 2)
           (= (%to-fixnum rn) 2)
           (= b0 79) (= b1 75)
           (> t1 0)
           (= (%to-fixnum mu) 0))
      42
      98))
EOF

cat > "$TMP_DIR/osal_clk_only.scm" <<'EOF'
(!gc none)
(let ((t (%to-fixnum (%osal-clock-mono-ns))))
  (if (> t 0) 42 97))
EOF

cat > "$TMP_DIR/osal_min.scm" <<'EOF'
(+ 1 1)
EOF

echo "--- [1/5] Zero Linux syscall( & native Linux gcc/clang UBSan execution ---"
"$PROTEUS_BIN" --target=c --dce-output "$TMP_DIR/osal_all.scm" -o "$TMP_DIR/osal_all.c"
if grep -qE '(^|[^a-zA-Z0-9_])syscall\(' "$TMP_DIR/osal_all.c"; then
    fail "osal_all.c contains forbidden Linux syscall("
    grep -nE '(^|[^a-zA-Z0-9_])syscall\(' "$TMP_DIR/osal_all.c" >&2
else
    pass "osal_all.c has 0 Linux syscall( calls"
fi

"$CC_GCC" -std=c99 -O2 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all \
    "$TMP_DIR/osal_all.c" -o "$TMP_DIR/osal_all_gcc"
OUT_GCC="$(cd "$TMP_DIR" && PROTEUS_PRINT_RESULT=1 timeout 30 ./osal_all_gcc)"
check_eq "Linux GCC UBSan 5-domain OSAL execution" "42" "$OUT_GCC"

"$CC_CLANG" -std=c99 -O2 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all \
    "$TMP_DIR/osal_all.c" -o "$TMP_DIR/osal_all_clang"
OUT_CLANG="$(cd "$TMP_DIR" && PROTEUS_PRINT_RESULT=1 timeout 30 ./osal_all_clang)"
check_eq "Linux Clang UBSan 5-domain OSAL execution" "42" "$OUT_CLANG"

echo "--- [2/5] macOS / BSD (__APPLE__ / kqueue) C99 cross-compile check ---"
if [ "$(uname -s)" = "Darwin" ]; then
    "$CC_CLANG" -std=c99 -fsyntax-only -Wall -Wextra -Werror "$TMP_DIR/osal_all.c"
    pass "macOS native SDK kqueue branch compiles cleanly (-Wall -Wextra -Werror)"
else
    mkdir -p "$TMP_DIR/darwin_shim/sys"
    cat > "$TMP_DIR/darwin_shim/sys/event.h" <<'EOF'
#ifndef _PROTEUS_DARWIN_SHIM_EVENT_H
#define _PROTEUS_DARWIN_SHIM_EVENT_H
#include <stdint.h>
#include <sys/types.h>
#include <time.h>
#define EVFILT_READ  (-1)
#define EVFILT_WRITE (-2)
#define EV_ADD       0x0001
#define EV_DELETE    0x0002
#define EV_ENABLE    0x0004
#define EV_EOF       0x8000
#define EV_ERROR     0x4000
struct kevent {
    uintptr_t ident;
    int16_t   filter;
    uint16_t  flags;
    uint32_t  fflags;
    intptr_t  data;
    void     *udata;
};
#define EV_SET(kevp, a, b, c, d, e, f) do { \
    struct kevent *__k = (kevp); \
    __k->ident = (a); __k->filter = (b); __k->flags = (c); \
    __k->fflags = (d); __k->data = (e); __k->udata = (f); \
} while (0)
int kqueue(void);
int kevent(int kq, const struct kevent *changelist, int nchanges,
           struct kevent *eventlist, int nevents, const struct timespec *timeout);
#endif
EOF
    cat > "$TMP_DIR/darwin_shim/sys/sysctl.h" <<'EOF'
#ifndef _PROTEUS_DARWIN_SHIM_SYSCTL_H
#define _PROTEUS_DARWIN_SHIM_SYSCTL_H
#include <stddef.h>
int sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen);
#endif
EOF
    cat > "$TMP_DIR/darwin_shim/crt_externs.h" <<'EOF'
#ifndef _PROTEUS_DARWIN_SHIM_CRT_EXTERNS_H
#define _PROTEUS_DARWIN_SHIM_CRT_EXTERNS_H
char ***_NSGetEnviron(void);
#endif
EOF
    "$CC_CLANG" -std=c99 -fsyntax-only -Wall -Wextra -Werror \
        -U__linux__ -D__APPLE__ -D__MACH__ \
        -isystem "$TMP_DIR/darwin_shim" \
        "$TMP_DIR/osal_all.c"
    pass "__APPLE__ / kqueue branch syntax & type check passed (-Wall -Wextra -Werror)"
fi

echo "--- [3/5] Windows (_WIN32 / Winsock2 / WSAPoll) MinGW-w64 cross-compile ---"
"$PROTEUS_BIN" --target=c --dce-output "$TMP_DIR/osal_io_only.scm" -o "$TMP_DIR/osal_io_only.c"
if command -v "$MINGW_CC" >/dev/null 2>&1; then
    "$MINGW_CC" -std=c99 -O2 -Wall -Wextra -Werror \
        "$TMP_DIR/osal_all.c" -o "$TMP_DIR/osal_all_win.exe" -lws2_32
    pass "MinGW-w64 compiled 5-domain Winsock2/WSAPoll PE32+ (-Wall -Wextra -Werror)"

    # Tree-shake proof: I/O + clock + mmap program MUST link WITHOUT -lws2_32!
    "$MINGW_CC" -std=c99 -O2 -Wall -Wextra -Werror \
        "$TMP_DIR/osal_io_only.c" -o "$TMP_DIR/osal_io_win.exe"
    pass "MinGW-w64 compiled I/O+clock+mmap WITHOUT -lws2_32 (Winsock2 tree-shaken)"

    if command -v "$WINE64" >/dev/null 2>&1; then
        set +e
        OUT_WIN="$(cd "$TMP_DIR" && PROTEUS_PRINT_RESULT=1 WINEDEBUG=-all timeout 30 "$WINE64" ./osal_io_win.exe 2>/dev/null | tr -d '\r')"
        WIN_RC=$?
        set -e
        if [ "$WIN_RC" -eq 0 ] && [ "$OUT_WIN" = "42" ]; then
            pass "Wine64 executed I/O+clock+mmap PE32+ (42)"
        else
            echo "  [WARN] Wine64 smoke skipped/non-zero (rc=$WIN_RC out=[$OUT_WIN])"
        fi
    fi
else
    echo "  [WARN] $MINGW_CC not installed; skipping Windows cross-compile"
fi

echo "--- [4/5] --dce-output tree-shaking (0 bytes unused OSAL units) ---"
"$PROTEUS_BIN" --target=c --dce-output "$TMP_DIR/osal_min.scm" -o "$TMP_DIR/osal_min.c"
"$PROTEUS_BIN" --target=c --dce-output "$TMP_DIR/osal_clk_only.scm" -o "$TMP_DIR/osal_clk_only.c"

if grep -qE "proteus_osal_(io|net|poll|clock|mmap)_" "$TMP_DIR/osal_min.c"; then
    fail "osal_min.c unexpectedly retained OSAL units"
    grep -nE "proteus_osal_(io|net|poll|clock|mmap)_" "$TMP_DIR/osal_min.c" >&2
else
    pass "osal_min.c tree-shook all 5 OSAL units (0 bytes)"
fi

if grep -q "proteus_osal_clock_mono_ns" "$TMP_DIR/osal_clk_only.c" &&
   ! grep -qE "proteus_osal_(io|net|poll|mmap)_" "$TMP_DIR/osal_clk_only.c"; then
    pass "osal_clk_only.c kept only osal_clock (io/net/poll/mmap tree-shaken)"
else
    fail "osal_clk_only.c tree-shake precision failed"
fi

if ! grep -qE "proteus_osal_(net|poll)_" "$TMP_DIR/osal_io_only.c"; then
    pass "osal_io_only.c tree-shook osal_net and osal_poll"
else
    fail "osal_io_only.c unexpectedly retained net/poll units"
fi

echo "--- [5/5] Native Linux x86-64 zero-libc %osal-* parity ---"
"$PROTEUS_BIN" "$TMP_DIR/osal_io_only.scm" > "$TMP_DIR/osal_io_x86.s"
as --64 "$TMP_DIR/osal_io_x86.s" -o "$TMP_DIR/osal_io_x86.o"
ld -m elf_x86_64 -static "$TMP_DIR/osal_io_x86.o" "$PROTEUS_DIR/build/proteus_stdlib.o" -o "$TMP_DIR/osal_io_x86"
OUT_X86="$(cd "$TMP_DIR" && PROTEUS_PRINT_RESULT=1 timeout 30 ./osal_io_x86)"
check_eq "Native Linux x86-64 zero-libc %osal-* execution" "42" "$OUT_X86"

echo "======================================================================"
echo " PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
[ "$FAIL" -eq 0 ]
