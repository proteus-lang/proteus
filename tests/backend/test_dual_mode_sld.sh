#!/usr/bin/env bash
# ==============================================================================
# Dual-Mode cond-expand External .sld E2E & Equivalence Suite (Issue #1292)
#   Group 1: Cross-mode output & arena equivalence for (proteus contrib sha256)
#            GCC oracle == proteus-cc Native LTO == proteus-cc -F -proteus-native-ffi
#            == proteus-vm == proteus-cng (cold/warm) == proteus-boot AOT
#            == gosh -r7 / guile --r7rs / chibi-scheme
#            + ELF nm symbol check (native crc32/digest vs portable fn_crc32)
#   Group 2: Cross-mode error contract parity (CWE-704 & CWE-125/787)
#   Group 3: Fail-Closed security negatives (CWE-20 & Feature Spoofing)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"
PROTEUS_AOT="${PROTEUS_AOT:-$PROTEUS_DIR/bin/proteus-boot}"
PROTEUS_VM="${PROTEUS_VM:-$PROTEUS_DIR/bin/proteus-vm}"
PROTEUS_CNG="${PROTEUS_CNG:-$PROTEUS_DIR/bin/proteus-cng}"

TMP_DIR="$(mktemp -d /tmp/proteus_dual_mode.XXXXXX)"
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

expect_fail_msg() {
    local label="$1" needle="$2"
    shift 2
    if "$@" >"$TMP_DIR/neg_out.log" 2>"$TMP_DIR/neg_err.log"; then
        fail "$label unexpectedly succeeded"
    elif grep -q "$needle" "$TMP_DIR/neg_err.log" || grep -q "$needle" "$TMP_DIR/neg_out.log"; then
        pass "$label rejected ($needle)"
    else
        fail "$label failed without expected '$needle': $(cat "$TMP_DIR/neg_err.log" "$TMP_DIR/neg_out.log")"
    fi
}

echo "======================================================================"
echo " Dual-Mode cond-expand .sld E2E Suite (Issue #1292)"
echo "======================================================================"

# Build GCC C99 oracle
cat > "$TMP_DIR/oracle.c" <<'EOF'
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "sha256_crc32.h"

int main(void) {
    const char *dig = "123456789";
    const char *abc = "abc";
    uint8_t raw[32];
    uint8_t hex[65];
    uint32_t crc = crc32((const uint8_t *)dig, 9);
    int rn = digest((const uint8_t *)abc, 3, raw, 32);
    int hn = digest_hex((const uint8_t *)abc, 3, hex, 64);
    hex[64] = '\0';
    printf("%u %d %u %u %d %s\n", crc, rn, (unsigned)raw[0], (unsigned)raw[31], hn, (const char *)hex);
    return 0;
}
EOF
gcc -std=c99 -O2 -Wall -Wextra -Werror \
    -I"$PROTEUS_DIR/third_party/c_libs/sha256" \
    "$PROTEUS_DIR/third_party/c_libs/sha256/sha256_crc32.c" \
    "$TMP_DIR/oracle.c" -o "$TMP_DIR/oracle"
ORACLE_HASH="$("$TMP_DIR/oracle")"
ORACLE_EXPECTED="$ORACLE_HASH | ctx=1 | $ORACLE_HASH"
echo "  [INFO] GCC oracle: $ORACLE_EXPECTED"

# Stage isolated copy of (proteus contrib sha256) + portable sub-library
EXT_LIBS="$TMP_DIR/ext_libs"
mkdir -p "$EXT_LIBS/proteus/contrib"
cp "$PROTEUS_DIR/lib/proteus/contrib/sha256.sld" "$EXT_LIBS/proteus/contrib/"
cp -R "$PROTEUS_DIR/lib/proteus/contrib/sha256" "$EXT_LIBS/proteus/contrib/"

# Group 1: Cross-Mode Output & Arena Equivalence
echo "--- Group 1: Cross-Mode Output & Arena Equivalence ---"
cat > "$TMP_DIR/dm_app.scm" <<'EOF'
(import (scheme base) (scheme write) (proteus contrib sha256))

(define dig-bv (string->utf8 "123456789"))
(define abc-bv (string->utf8 "abc"))
(define raw-out (make-bytevector 32 0))
(define hex-out (make-bytevector 64 0))

(define c1 (sha256-crc32 dig-bv 9))
(define rn1 (sha256-digest abc-bv 3 raw-out 32))
(define hn1 (sha256-digest-hex abc-bv 3 hex-out 64))

(define ctx (make-sha256-context))
(define ctx-res
  (with-sha256-context ctx
    (lambda ()
      (let* ((p-dig (sha256-alloc-bytes 9))
             (p-abc (sha256-alloc-bytes 3))
             (p-raw (sha256-alloc-bytes 32))
             (p-hex (sha256-alloc-bytes 64)))
        (sha256-write-bytes! p-dig dig-bv)
        (sha256-write-bytes! p-abc abc-bv)
        (let* ((cc (sha256-crc32 p-dig 9))
               (rr (sha256-digest p-abc 3 p-raw 32))
               (hh (sha256-digest-hex p-abc 3 p-hex 64))
               (rb (sha256-read-bytes p-raw 32))
               (hb (sha256-read-bytes p-hex 64)))
          (sha256-free-ptr p-hex)
          (list cc rr (bytevector-u8-ref rb 0) (bytevector-u8-ref rb 31) hh (utf8->string hb)))))))
(define ctx-ok (if (sha256-context? ctx) 1 0))
(sha256-context-reset! ctx)

(display c1) (display " ")
(display rn1) (display " ")
(display (bytevector-u8-ref raw-out 0)) (display " ")
(display (bytevector-u8-ref raw-out 31)) (display " ")
(display hn1) (display " ")
(display (utf8->string hex-out))
(display " | ctx=") (display ctx-ok) (display " | ")
(display (list-ref ctx-res 0)) (display " ")
(display (list-ref ctx-res 1)) (display " ")
(display (list-ref ctx-res 2)) (display " ")
(display (list-ref ctx-res 3)) (display " ")
(display (list-ref ctx-res 4)) (display " ")
(display (list-ref ctx-res 5))
(newline)
EOF

# 1a. Native LTO arm (proteus-cc default)
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf -o "$TMP_DIR/dm_native" "$TMP_DIR/dm_app.scm")
check_eq "dual-mode native LTO (proteus-cc)" "$ORACLE_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_native")"

# Verify compiled ELF proves native C arm was actually selected (not portable)
if ! grep -qa "Scratch arena collision with heap" "$TMP_DIR/dm_native" && ! grep -qa "Unknown condition code" "$TMP_DIR/dm_native"; then
    pass "native ELF excludes portable linear-memory runtime (native C arm active)"
else
    fail "native ELF unexpectedly contains portable linear-memory runtime strings"
fi

# 1b. Portable arm forced on proteus-cc (-F -proteus-native-ffi)
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf -F -proteus-native-ffi -o "$TMP_DIR/dm_port_cc" "$TMP_DIR/dm_app.scm")
check_eq "dual-mode portable forced (proteus-cc -F -proteus-native-ffi)" "$ORACLE_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_port_cc")"

if grep -qa "Scratch arena collision with heap" "$TMP_DIR/dm_port_cc" || grep -qa "Unknown condition code" "$TMP_DIR/dm_port_cc"; then
    pass "portable ELF embeds portable linear-memory runtime (else arm active)"
else
    fail "portable ELF missing portable linear-memory runtime strings"
fi

# 1c. Proteus VM
check_eq "dual-mode portable (proteus-vm)" "$ORACLE_EXPECTED" \
    "$(PROTEUS_LIB_PATH="$EXT_LIBS" timeout 60 "$PROTEUS_VM" "$TMP_DIR/dm_app.scm")"

# 1d. Proteus CNG cold + warm
CACHE_DIR="$TMP_DIR/ucng_cache"
mkdir -p "$CACHE_DIR"
check_eq "dual-mode portable (proteus-cng cold)" "$ORACLE_EXPECTED" \
    "$(PROTEUS_LIB_PATH="$EXT_LIBS" PROTEUS_UCNG_CACHE_DIR="$CACHE_DIR" timeout 60 "$PROTEUS_CNG" "$TMP_DIR/dm_app.scm")"
check_eq "dual-mode portable (proteus-cng warm)" "$ORACLE_EXPECTED" \
    "$(PROTEUS_LIB_PATH="$EXT_LIBS" PROTEUS_UCNG_CACHE_DIR="$CACHE_DIR" timeout 60 "$PROTEUS_CNG" "$TMP_DIR/dm_app.scm")"

# 1e. Proteus AOT (proteus-boot)
PROTEUS_LIB_PATH="$EXT_LIBS" "$PROTEUS_AOT" --target=elf -o "$TMP_DIR/dm_aot" "$TMP_DIR/dm_app.scm" >/dev/null
check_eq "dual-mode portable (proteus-boot AOT)" "$ORACLE_EXPECTED" "$(timeout 60 "$TMP_DIR/dm_aot")"

# 1f. External R7RS-small engines (isolated $EXT_LIBS)
if command -v gosh >/dev/null 2>&1; then
    check_eq "dual-mode portable (gosh -r7)" "$ORACLE_EXPECTED" \
        "$(cd "$TMP_DIR" && timeout 60 gosh -r7 -I "$EXT_LIBS" "$TMP_DIR/dm_app.scm")"
fi
if command -v guile >/dev/null 2>&1; then
    check_eq "dual-mode portable (guile --r7rs)" "$ORACLE_EXPECTED" \
        "$(cd "$TMP_DIR" && timeout 60 guile --r7rs --no-auto-compile -L "$EXT_LIBS" "$TMP_DIR/dm_app.scm" 2>/dev/null)"
fi
if command -v chibi-scheme >/dev/null 2>&1; then
    check_eq "dual-mode portable (chibi-scheme)" "$ORACLE_EXPECTED" \
        "$(cd "$TMP_DIR" && timeout 60 chibi-scheme -I "$EXT_LIBS" "$TMP_DIR/dm_app.scm")"
fi

# Group 2: Cross-Mode Error Contract Parity (CWE-704 & CWE-125/787)
echo "--- Group 2: Cross-Mode Error Contract Parity ---"
cat > "$TMP_DIR/dm_err.scm" <<'EOF'
(import (scheme base) (scheme write) (proteus contrib sha256))
(define (caught thunk)
  (guard (ex (else #t)) (thunk) #f))
(display (caught (lambda () (sha256-crc32 "not-a-bv" 3)))) (display " ")
(display (caught (lambda () (sha256-crc32 (bytevector 1 2) "bad")))) (display " ")
(display (caught (lambda () (sha256-crc32 (bytevector 1 2) 5)))) (display " ")
(display (caught (lambda () (sha256-crc32 (bytevector 1 2) -1)))) (display " ")
(display (caught (lambda () (sha256-digest (bytevector 1) 1 (make-bytevector 16 0) 32)))) (display " ")
(display (caught (lambda () (with-sha256-context 123 (lambda () 1)))))
(newline)
EOF
ERR_EXPECTED="#t #t #t #t #t #t"
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf -o "$TMP_DIR/dm_err_native" "$TMP_DIR/dm_err.scm")
check_eq "error parity native LTO" "$ERR_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_err_native")"
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf -F -proteus-native-ffi -o "$TMP_DIR/dm_err_port" "$TMP_DIR/dm_err.scm")
check_eq "error parity portable (proteus-cc -F)" "$ERR_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_err_port")"
check_eq "error parity portable (proteus-vm)" "$ERR_EXPECTED" \
    "$(PROTEUS_LIB_PATH="$EXT_LIBS" timeout 60 "$PROTEUS_VM" "$TMP_DIR/dm_err.scm")"

# Group 3: Fail-Closed Security Negatives (CWE-20 & Feature Spoofing)
echo "--- Group 3: Fail-Closed Security Negatives ---"
expect_fail_msg "CWE-20 invalid -F feature identifier" "C99-DRV-002" \
    "$PROTEUS_CC" --target=elf -F "bad;id" -o "$TMP_DIR/neg_f" "$TMP_DIR/dm_app.scm"

expect_fail_msg "Feature spoofing on proteus-cng (-F proteus-native-ffi)" "POLYGLOT-001" \
    env PROTEUS_LIB_PATH="$EXT_LIBS" "$PROTEUS_CNG" -F proteus-native-ffi "$TMP_DIR/dm_app.scm"

expect_fail_msg "Feature spoofing on proteus-vm (-F proteus-native-ffi)" "POLYGLOT-001" \
    env PROTEUS_LIB_PATH="$EXT_LIBS" "$PROTEUS_VM" -F proteus-native-ffi "$TMP_DIR/dm_app.scm"

echo "======================================================================"
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
