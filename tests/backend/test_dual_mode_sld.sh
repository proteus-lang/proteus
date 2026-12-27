#!/usr/bin/env bash
# ==============================================================================
# Dual-Mode cond-expand External .sld E2E & Equivalence Suite (Issues #1292/#1305)
#   Group 1: Cross-mode output & arena equivalence for ALL THREE libraries:
#            (proteus contrib sha256), (proteus contrib lz4), (proteus contrib json)
#            GCC oracle == proteus-cc Native LTO == proteus-cc -F -proteus-native-ffi
#            == proteus-vm == proteus-cng (cold/warm) == proteus-boot AOT
#            == gosh -r7 / guile --r7rs / chibi-scheme
#            + ELF nm symbol check (native C symbols vs portable linear-memory runtime)
#   Group 2: Cross-mode error contract parity (CWE-704 & CWE-125/787)
#   Group 3: Fail-Closed security negatives (CWE-20 & Feature Spoofing)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"
PROTEUS_BIN="${PROTEUS_BIN:-$PROTEUS_DIR/bin/proteus}"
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
echo " Dual-Mode cond-expand .sld E2E Suite (Issues #1292 / #1305)"
echo "======================================================================"

# Build GCC C99 oracle covering sha256 + lz4 + json
cat > "$TMP_DIR/oracle.c" <<'EOF'
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "sha256_crc32.h"
#include "lz4_block.h"
#include "json_scan.h"

int main(void) {
    const char *dig = "123456789";
    const char *abc = "abc";
    const char *doc = "{\"name\":\"proteus\",\"ver\":1305,\"neg\":-42,\"tags\":[\"r7rs\",\"c99\"]}";
    uint8_t raw[32];
    uint8_t hex[65];
    uint8_t rep[64];
    uint8_t cbuf[128];
    uint8_t dbuf[128];
    uint8_t sbuf[32];
    struct JsonStats st;
    int i, clen, dlen, slen;
    uint32_t crc = crc32((const uint8_t *)dig, 9);
    int rn = digest((const uint8_t *)abc, 3, raw, 32);
    int hn = digest_hex((const uint8_t *)abc, 3, hex, 64);
    hex[64] = '\0';

    for (i = 0; i < 64; i++) rep[i] = (uint8_t)'A';
    clen = compress_block(rep, 64, cbuf, sizeof(cbuf));
    dlen = decompress_block(cbuf, (size_t)clen, dbuf, sizeof(dbuf));
    inspect((const uint8_t *)doc, strlen(doc), &st);
    slen = find_string((const uint8_t *)doc, strlen(doc), "name", sbuf, sizeof(sbuf) - 1);
    sbuf[slen] = '\0';

    printf("%u %d %u %u %d %s | %d %d %d | %d %d %d %d %d %d %lld %lld %s %d\n",
           crc, rn, (unsigned)raw[0], (unsigned)raw[31], hn, (const char *)hex,
           compress_bound(64), clen, (dlen == 64 && memcmp(rep, dbuf, 64) == 0) ? 1 : 0,
           st.valid, st.max_depth, st.object_keys, st.array_items,
           st.string_count, st.number_count,
           (long long)find_int((const uint8_t *)doc, strlen(doc), "ver", -1),
           (long long)find_int((const uint8_t *)doc, strlen(doc), "neg", 0),
           (const char *)sbuf,
           validate((const uint8_t *)"[1,]", 4));
    return 0;
}
EOF
gcc -std=c99 -O2 -Wall -Wextra -Werror \
    -I"$PROTEUS_DIR/third_party/c_libs/sha256" \
    -I"$PROTEUS_DIR/third_party/c_libs/lz4" \
    -I"$PROTEUS_DIR/third_party/c_libs/json" \
    "$PROTEUS_DIR/third_party/c_libs/sha256/sha256_crc32.c" \
    "$PROTEUS_DIR/third_party/c_libs/lz4/lz4_block.c" \
    "$PROTEUS_DIR/third_party/c_libs/json/json_scan.c" \
    "$TMP_DIR/oracle.c" -o "$TMP_DIR/oracle"
ORACLE_BASE="$("$TMP_DIR/oracle")"
ORACLE_EXPECTED="$ORACLE_BASE | ctx=1,1,1 | $ORACLE_BASE"
echo "  [INFO] GCC oracle: $ORACLE_EXPECTED"

# Stage isolated copy of all 3 Dual-Mode libraries + portable sub-libraries
EXT_LIBS="$TMP_DIR/ext_libs"
mkdir -p "$EXT_LIBS/proteus/contrib"
for lib in sha256 lz4 json; do
    cp "$PROTEUS_DIR/lib/proteus/contrib/${lib}.sld" "$EXT_LIBS/proteus/contrib/"
    cp -R "$PROTEUS_DIR/lib/proteus/contrib/${lib}" "$EXT_LIBS/proteus/contrib/"
done

# Group 1: Cross-Mode Output & Arena Equivalence (3 libraries)
echo "--- Group 1: Cross-Mode Output & Arena Equivalence (sha256/lz4/json) ---"
cat > "$TMP_DIR/dm_app.scm" <<'EOF'
(import (scheme base)
        (scheme write)
        (proteus contrib sha256)
        (proteus contrib lz4)
        (proteus contrib json))

(define (bv-slice bv n)
  (let ((out (make-bytevector n 0)))
    (let loop ((i 0))
      (if (>= i n) out
          (begin (bytevector-u8-set! out i (bytevector-u8-ref bv i))
                 (loop (+ i 1)))))))

(define (bv-eq-prefix? a b n)
  (let loop ((i 0))
    (cond
      ((>= i n) #t)
      ((= (bytevector-u8-ref a i) (bytevector-u8-ref b i)) (loop (+ i 1)))
      (else #f))))

(define dig-bv (string->utf8 "123456789"))
(define abc-bv (string->utf8 "abc"))
(define raw-out (make-bytevector 32 0))
(define hex-out (make-bytevector 64 0))
(define c1 (sha256-crc32 dig-bv 9))
(define rn1 (sha256-digest abc-bv 3 raw-out 32))
(define hn1 (sha256-digest-hex abc-bv 3 hex-out 64))

(define rep-bv (make-bytevector 64 65))
(define cbuf (make-bytevector 128 0))
(define dbuf (make-bytevector 128 0))
(define cb1 (lz4-compress-bound 64))
(define clen1 (lz4-compress-block rep-bv 64 cbuf 128))
(define cslice1 (bv-slice cbuf clen1))
(define dlen1 (lz4-decompress-block cslice1 clen1 dbuf 128))
(define rt1 (if (and (= dlen1 64) (bv-eq-prefix? rep-bv dbuf 64)) 1 0))
(define bad-lz4 (bytevector #x10 65 0 0))
(if (not (= (lz4-decompress-block bad-lz4 4 (make-bytevector 16 0) 16) -1))
    (error "lz4 corrupt stream check failed"))

(define doc-bv (string->utf8 "{\"name\":\"proteus\",\"ver\":1305,\"neg\":-42,\"tags\":[\"r7rs\",\"c99\"]}"))
(define doc-len (bytevector-length doc-bv))
(define st1 (make-json-JsonStats 0 0 0 0 0 0))
(define _ir1 (json-inspect doc-bv doc-len st1))
(define sbuf1 (make-bytevector 32 0))
(define slen1 (json-find-string doc-bv doc-len "name" sbuf1 31))
(define name1 (utf8->string (bv-slice sbuf1 slen1)))
(define ver1 (json-find-int doc-bv doc-len (string->utf8 "ver\x00;") -1))
(define neg1 (json-find-int doc-bv doc-len "neg" 0))
(define badv1 (json-validate (string->utf8 "[1,]") 4))

;; Isolated context / arena pointer path for ALL 3 libraries
(define sha-ctx (make-sha256-context))
(define lz4-ctx (make-lz4-context))
(define json-ctx (make-json-context))

(define sha-cr
  (with-sha256-context sha-ctx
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

(define lz4-cr
  (with-lz4-context lz4-ctx
    (lambda ()
      (let* ((p-src (lz4-alloc-bytes 64))
             (p-c   (lz4-alloc-bytes 128))
             (p-d   (lz4-alloc-bytes 128)))
        (lz4-write-bytes! p-src rep-bv)
        (let* ((cl (lz4-compress-block p-src 64 p-c 128))
               (dl (lz4-decompress-block p-c cl p-d 128))
               (db (lz4-read-bytes p-d 64)))
          (lz4-free-ptr p-d)
          (list (lz4-compress-bound 64) cl (if (and (= dl 64) (bv-eq-prefix? rep-bv db 64)) 1 0)))))))

(define json-cr
  (with-json-context json-ctx
    (lambda ()
      (let* ((p-doc (json-alloc-bytes doc-len))
             (p-key (json-alloc-bytes 4))
             (p-neg (json-alloc-bytes 4))
             (p-nm  (json-alloc-bytes 5))
             (p-out (json-alloc-bytes 32))
             (p-bad (json-alloc-bytes 4))
             (p-st  (json-alloc-bytes 24))
             (st2   (make-json-JsonStats 0 0 0 0 0 0)))
        (json-write-bytes! p-doc doc-bv)
        (json-write-bytes! p-key (string->utf8 "ver\x00;"))
        (json-write-bytes! p-neg (string->utf8 "neg\x00;"))
        (json-write-bytes! p-nm  (string->utf8 "name\x00;"))
        (json-write-bytes! p-bad (string->utf8 "[1,]"))
        (json-inspect p-doc doc-len p-st)
        (let* ((st-bv (json-read-bytes p-st 24))
               (v2 (bytevector-u8-ref st-bv 0))
               (md2 (bytevector-u8-ref st-bv 4))
               (ok2 (bytevector-u8-ref st-bv 8))
               (ai2 (bytevector-u8-ref st-bv 12))
               (sc2 (bytevector-u8-ref st-bv 16))
               (nc2 (bytevector-u8-ref st-bv 20))
               (slen2 (json-find-string p-doc doc-len p-nm p-out 31))
               (name2 (utf8->string (json-read-bytes p-out slen2)))
               (ver2 (json-find-int p-doc doc-len p-key -1))
               (neg2 (json-find-int p-doc doc-len p-neg 0))
               (badv2 (json-validate p-bad 4)))
          (json-inspect p-doc doc-len st2)
          (if (not (= (json-JsonStats-valid st2) v2)) (error "json arena vs record mismatch"))
          (list v2 md2 ok2 ai2 sc2 nc2 ver2 neg2 name2 badv2))))))

(define ctx-ok (if (and (sha256-context? sha-ctx) (lz4-context? lz4-ctx) (json-context? json-ctx)) "1,1,1" "0,0,0"))
(sha256-context-reset! sha-ctx)
(lz4-context-reset! lz4-ctx)
(json-context-reset! json-ctx)

(display c1) (display " ") (display rn1) (display " ")
(display (bytevector-u8-ref raw-out 0)) (display " ") (display (bytevector-u8-ref raw-out 31)) (display " ")
(display hn1) (display " ") (display (utf8->string hex-out))
(display " | ") (display cb1) (display " ") (display clen1) (display " ") (display rt1)
(display " | ") (display (json-JsonStats-valid st1)) (display " ") (display (json-JsonStats-max-depth st1))
(display " ") (display (json-JsonStats-object-keys st1)) (display " ") (display (json-JsonStats-array-items st1))
(display " ") (display (json-JsonStats-string-count st1)) (display " ") (display (json-JsonStats-number-count st1))
(display " ") (display ver1) (display " ") (display neg1) (display " ") (display name1) (display " ") (display badv1)
(display " | ctx=") (display ctx-ok) (display " | ")
(display (list-ref sha-cr 0)) (display " ") (display (list-ref sha-cr 1)) (display " ")
(display (list-ref sha-cr 2)) (display " ") (display (list-ref sha-cr 3)) (display " ")
(display (list-ref sha-cr 4)) (display " ") (display (list-ref sha-cr 5))
(display " | ") (display (list-ref lz4-cr 0)) (display " ") (display (list-ref lz4-cr 1)) (display " ") (display (list-ref lz4-cr 2))
(display " | ") (display (list-ref json-cr 0)) (display " ") (display (list-ref json-cr 1))
(display " ") (display (list-ref json-cr 2)) (display " ") (display (list-ref json-cr 3))
(display " ") (display (list-ref json-cr 4)) (display " ") (display (list-ref json-cr 5))
(display " ") (display (list-ref json-cr 6)) (display " ") (display (list-ref json-cr 7))
(display " ") (display (list-ref json-cr 8)) (display " ") (display (list-ref json-cr 9))
(newline)
EOF

# 1a. Native LTO arm (proteus-cc default + --keep-symtab direct nm audit)
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf --keep-symtab -o "$TMP_DIR/dm_native" "$TMP_DIR/dm_app.scm")
check_eq "3-lib dual-mode native LTO (proteus-cc --keep-symtab)" "$ORACLE_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_native")"

# Verify ELF proves native C arm was actually selected (C symbols present, portable runtime absent)
if ! grep -qa "Scratch arena collision with heap" "$TMP_DIR/dm_native" && ! grep -qa "Unknown condition code" "$TMP_DIR/dm_native"; then
    pass "native ELF excludes portable linear-memory runtime (native C arm active)"
else
    fail "native ELF unexpectedly contains portable linear-memory runtime strings"
fi
if command -v nm >/dev/null 2>&1; then
    NAT_SYMS="$(nm "$TMP_DIR/dm_native" 2>/dev/null | grep -E " T (crc32|compress_block|inspect|find_int)$" || true)"
    if echo "$NAT_SYMS" | grep -q " T crc32$" && \
       echo "$NAT_SYMS" | grep -q " T compress_block$" && \
       echo "$NAT_SYMS" | grep -q " T inspect$"; then
        pass "native ELF (--keep-symtab) exposes T crc32, T compress_block, T inspect via nm"
    else
        fail "native ELF (--keep-symtab) missing expected C99 symbols in nm: $NAT_SYMS"
    fi
fi

# 1a-reg. Regression guard: --keep-symtab followed by --no-dce-output must preserve symtab
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf --keep-symtab --no-dce-output -o "$TMP_DIR/dm_native_nodce" "$TMP_DIR/dm_app.scm")
if command -v nm >/dev/null 2>&1; then
    NODCE_SYMS="$(nm "$TMP_DIR/dm_native_nodce" 2>/dev/null | grep -E " T crc32$" || true)"
    if [ -n "$NODCE_SYMS" ]; then
        pass "native ELF (--keep-symtab --no-dce-output) preserves T crc32 via nm"
    else
        fail "native ELF (--keep-symtab --no-dce-output) lost T crc32 in nm"
    fi
fi

# 1b. Portable arm forced on proteus-cc (-F -proteus-native-ffi --keep-symtab)
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf -F -proteus-native-ffi --keep-symtab -o "$TMP_DIR/dm_port_cc" "$TMP_DIR/dm_app.scm")
check_eq "3-lib dual-mode portable forced (proteus-cc -F -proteus-native-ffi --keep-symtab)" "$ORACLE_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_port_cc")"

if grep -qa "Scratch arena collision with heap" "$TMP_DIR/dm_port_cc" || grep -qa "Unknown condition code" "$TMP_DIR/dm_port_cc"; then
    pass "portable ELF embeds portable linear-memory runtime (else arm active)"
else
    fail "portable ELF missing portable linear-memory runtime strings"
fi
if command -v nm >/dev/null 2>&1; then
    PORT_SYMS_CNT="$(nm "$TMP_DIR/dm_port_cc" 2>/dev/null | grep -cE " T (crc32|compress_block|inspect|find_int)$" || true)"
    check_eq "portable ELF (--keep-symtab) has 0 raw C99 symbols in nm" "0" "$PORT_SYMS_CNT"
fi

# 1c. Proteus VM
check_eq "3-lib dual-mode portable (proteus-vm)" "$ORACLE_EXPECTED" \
    "$(PROTEUS_LIB_PATH="$EXT_LIBS" timeout 60 "$PROTEUS_VM" "$TMP_DIR/dm_app.scm")"

# 1d. Proteus CNG cold + warm
CACHE_DIR="$TMP_DIR/ucng_cache"
mkdir -p "$CACHE_DIR"
check_eq "3-lib dual-mode portable (proteus-cng cold)" "$ORACLE_EXPECTED" \
    "$(PROTEUS_LIB_PATH="$EXT_LIBS" PROTEUS_UCNG_CACHE_DIR="$CACHE_DIR" timeout 60 "$PROTEUS_CNG" "$TMP_DIR/dm_app.scm")"
check_eq "3-lib dual-mode portable (proteus-cng warm)" "$ORACLE_EXPECTED" \
    "$(PROTEUS_LIB_PATH="$EXT_LIBS" PROTEUS_UCNG_CACHE_DIR="$CACHE_DIR" timeout 60 "$PROTEUS_CNG" "$TMP_DIR/dm_app.scm")"

# 1e. Proteus AOT (proteus-boot)
PROTEUS_LIB_PATH="$EXT_LIBS" "$PROTEUS_AOT" --target=elf -o "$TMP_DIR/dm_aot" "$TMP_DIR/dm_app.scm" >/dev/null
check_eq "3-lib dual-mode portable (proteus-boot AOT)" "$ORACLE_EXPECTED" "$(timeout 60 "$TMP_DIR/dm_aot")"

# 1f. External R7RS-small engines (isolated $EXT_LIBS)
if command -v gosh >/dev/null 2>&1; then
    check_eq "3-lib dual-mode portable (gosh -r7)" "$ORACLE_EXPECTED" \
        "$(cd "$TMP_DIR" && timeout 60 gosh -r7 -I "$EXT_LIBS" "$TMP_DIR/dm_app.scm")"
fi
if command -v guile >/dev/null 2>&1; then
    check_eq "3-lib dual-mode portable (guile --r7rs)" "$ORACLE_EXPECTED" \
        "$(cd "$TMP_DIR" && timeout 60 guile --r7rs --no-auto-compile -L "$EXT_LIBS" "$TMP_DIR/dm_app.scm" 2>/dev/null)"
fi
if command -v chibi-scheme >/dev/null 2>&1; then
    check_eq "3-lib dual-mode portable (chibi-scheme)" "$ORACLE_EXPECTED" \
        "$(cd "$TMP_DIR" && timeout 60 chibi-scheme -I "$EXT_LIBS" "$TMP_DIR/dm_app.scm")"
fi

# 1g. Standalone 0-import Wasm32 Dual-Mode .sld (sha256 + lz4 + json)
if command -v node >/dev/null 2>&1; then
    cat > "$TMP_DIR/dm_wasm.scm" <<'EOF'
(import (scheme base)
        (proteus contrib sha256)
        (proteus contrib lz4)
        (proteus contrib json))
(let* ((c (sha256-crc32 (string->utf8 "123456789") 9))
       (b (lz4-compress-bound 64))
       (v (json-validate (string->utf8 "{}") 2)))
  (+ (modulo c 100000) (+ (* b 10) v)))
EOF
    (cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=wasm -o "$TMP_DIR/dm_0imp.wasm" "$TMP_DIR/dm_wasm.scm")
    WASM_OUT="$(timeout 30 node -e '
const fs = require("fs");
const bytes = fs.readFileSync(process.argv[1]);
const mod = new WebAssembly.Module(bytes);
const imps = WebAssembly.Module.imports(mod);
if (imps.length !== 0) { console.error("IMPS=" + imps.length); process.exit(2); }
WebAssembly.instantiate(mod, {}).then(inst => {
  const fn = inst.exports.proteus_main || inst.exports.main || inst.exports._start;
  console.log(String(fn()));
}).catch(e => { console.error(e); process.exit(1); });
' "$TMP_DIR/dm_0imp.wasm")"
    WASM_EXPECTED="$(echo "$ORACLE_BASE" | awk '{print ($1 % 100000) + ($8 * 10) + 1}')"
    check_eq "3-lib dual-mode standalone Wasm32 (0 imports vs GCC oracle)" "$WASM_EXPECTED" "$WASM_OUT"
fi

# 1h. Unified bin/proteus driver parity (Native, Portable via -F, and 0-import Wasm32)
if [ -x "$PROTEUS_BIN" ]; then
    (cd "$PROTEUS_DIR" && "$PROTEUS_BIN" --target=elf --keep-symtab -o "$TMP_DIR/dm_uni_nat" "$TMP_DIR/dm_app.scm")
    check_eq "3-lib dual-mode unified bin/proteus native" "$ORACLE_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_uni_nat")"
    (cd "$PROTEUS_DIR" && "$PROTEUS_BIN" --target=elf -F -proteus-native-ffi --keep-symtab -o "$TMP_DIR/dm_uni_port" "$TMP_DIR/dm_app.scm")
    check_eq "3-lib dual-mode unified bin/proteus portable (-F)" "$ORACLE_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_uni_port")"
    if command -v node >/dev/null 2>&1; then
        (cd "$PROTEUS_DIR" && "$PROTEUS_BIN" --target=wasm -o "$TMP_DIR/dm_uni_0imp.wasm" "$TMP_DIR/dm_wasm.scm")
        UNI_WASM_OUT="$(timeout 30 node -e '
const fs = require("fs");
const bytes = fs.readFileSync(process.argv[1]);
const mod = new WebAssembly.Module(bytes);
const imps = WebAssembly.Module.imports(mod);
if (imps.length !== 0) { console.error("IMPS=" + imps.length); process.exit(2); }
WebAssembly.instantiate(mod, {}).then(inst => {
  const fn = inst.exports.proteus_main || inst.exports.main || inst.exports._start;
  console.log(String(fn()));
}).catch(e => { console.error(e); process.exit(1); });
' "$TMP_DIR/dm_uni_0imp.wasm")"
        check_eq "3-lib dual-mode unified bin/proteus Wasm32 (0 imports)" "$WASM_EXPECTED" "$UNI_WASM_OUT"
    fi
    expect_fail_msg "CWE-20 invalid -F on unified bin/proteus" "CWE-20" \
        "$PROTEUS_BIN" --target=elf -F "bad;id" -o "$TMP_DIR/neg_uni_f" "$TMP_DIR/dm_app.scm"
fi

# Group 2: Cross-Mode Error Contract Parity (CWE-704 & CWE-125/787)
echo "--- Group 2: Cross-Mode Error Contract Parity (sha256/lz4/json) ---"
cat > "$TMP_DIR/dm_err.scm" <<'EOF'
(import (scheme base) (scheme write)
        (proteus contrib sha256)
        (proteus contrib lz4)
        (proteus contrib json))
(define (caught thunk)
  (guard (ex (else #t)) (thunk) #f))
(display (caught (lambda () (sha256-crc32 "not-a-bv" 3)))) (display " ")
(display (caught (lambda () (sha256-crc32 (bytevector 1 2) "bad")))) (display " ")
(display (caught (lambda () (sha256-crc32 (bytevector 1 2) 5)))) (display " ")
(display (caught (lambda () (sha256-crc32 (bytevector 1 2) -1)))) (display " ")
(display (caught (lambda () (sha256-digest (bytevector 1) 1 (make-bytevector 16 0) 32)))) (display " ")
(display (caught (lambda () (with-sha256-context 123 (lambda () 1))))) (display " ")
(display (caught (lambda () (lz4-compress-bound "bad")))) (display " ")
(display (caught (lambda () (lz4-compress-block (bytevector 1 2) 10 (make-bytevector 16 0) 16)))) (display " ")
(display (caught (lambda () (lz4-decompress-block "bad" 1 (make-bytevector 16 0) 16)))) (display " ")
(display (caught (lambda () (with-lz4-context 123 (lambda () 1))))) (display " ")
(display (caught (lambda () (json-validate (bytevector 1 2) 10)))) (display " ")
(display (caught (lambda () (json-inspect (string->utf8 "{}") 2 "not-a-stats-record")))) (display " ")
(display (caught (lambda () (json-find-int (string->utf8 "{}") 2 (vector 1 2) -1)))) (display " ")
(display (caught (lambda () (with-json-context 123 (lambda () 1)))))
(newline)
EOF
ERR_EXPECTED="#t #t #t #t #t #t #t #t #t #t #t #t #t #t"
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf -o "$TMP_DIR/dm_err_native" "$TMP_DIR/dm_err.scm")
check_eq "error parity native LTO (3 libs)" "$ERR_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_err_native")"
(cd "$PROTEUS_DIR" && "$PROTEUS_CC" --target=elf -F -proteus-native-ffi -o "$TMP_DIR/dm_err_port" "$TMP_DIR/dm_err.scm")
check_eq "error parity portable (proteus-cc -F, 3 libs)" "$ERR_EXPECTED" "$(timeout 30 "$TMP_DIR/dm_err_port")"
check_eq "error parity portable (proteus-vm, 3 libs)" "$ERR_EXPECTED" \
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
