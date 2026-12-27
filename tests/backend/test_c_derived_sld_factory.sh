#!/usr/bin/env bash
# ==============================================================================
# Route 1 C-Derived .sld Library Factory E2E & Governance Suite (Issue #1290)
#
#   Group 1: Supply-chain governance (list, offline check-fresh, tarball mode
#            offline/cached/tampered/CWE-22, 6 manifest security negatives)
#   Group 2: Pre-conversion --sanitize-bounds gate (3/3 libs + OOB exit 134)
#   Group 3: Simultaneous 3-library import GCC vs 7-engine differential oracle
#            (proteus-vm, proteus-cng cold+warm .ucng, proteus-boot AOT ELF,
#             gosh -r7, guile --r7rs, chibi-scheme) + isolation & error checks
#   Group 4: Static lint_sexpr, Traceability/Provenance headers, no abs paths
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

PROTEUS_AOT="${PROTEUS_AOT:-$PROTEUS_DIR/bin/proteus-boot}"
PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"
PROTEUS_VM="${PROTEUS_VM:-$PROTEUS_DIR/bin/proteus-vm}"
PROTEUS_CNG="${PROTEUS_CNG:-$PROTEUS_DIR/bin/proteus-cng}"
LINT_BIN="${LINT_BIN:-$PROTEUS_DIR/build/lint_sexpr}"
FACTORY="$PROTEUS_DIR/scripts/gen_c_derived_sld.sh"

TMP_DIR="$(mktemp -d /tmp/proteus_1290_e2e.XXXXXX)"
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

expect_fail() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>"$TMP_DIR/neg_err.log"; then
        fail "$label unexpectedly succeeded"
    else
        pass "$label rejected (rc=$?)"
    fi
}

echo "======================================================================"
echo " Route 1 C-Derived .sld Factory E2E & Governance Suite (Issue #1290)"
echo "======================================================================"

# ------------------------------------------------------------------------------
# Group 1: Supply-Chain, Offline, Tarball Mode & 6 Manifest Security Negatives
# ------------------------------------------------------------------------------
echo "--- Group 1: Supply-Chain, Offline, Tarball Mode & Security Negatives ---"

LIST_OUT="$(PROTEUS_OFFLINE=1 bash "$FACTORY" --list)"
LIST_CNT="$(printf '%s\n' "$LIST_OUT" | wc -l | tr -d ' ')"
check_eq "manifest --list count" "3" "$LIST_CNT"

if PROTEUS_OFFLINE=1 bash "$FACTORY" --check-fresh >"$TMP_DIR/fresh.log" 2>&1; then
    pass "offline --check-fresh (3/3 committed .sld match regenerated SHA-256)"
else
    fail "offline --check-fresh failed: $(cat "$TMP_DIR/fresh.log")"
fi

# Tarball mode tests (offline missing, offline cached, tampered, CWE-22 traversal)
TB_WORK="$TMP_DIR/tb_work"
TB_CACHE="$TMP_DIR/tb_cache"
TB_TP="$TMP_DIR/tb_tp"
TB_OUT="$TMP_DIR/tb_out"
mkdir -p "$TB_WORK/pkg" "$TB_CACHE" "$TB_TP" "$TB_OUT"
cp "$PROTEUS_DIR/third_party/c_libs/sha256/sha256_crc32.c" "$TB_WORK/pkg/sha256_crc32.c"
tar -czf "$TB_WORK/sha256-1.0.0.tar.gz" -C "$TB_WORK" pkg
GOOD_TB_SHA="$(sha256sum "$TB_WORK/sha256-1.0.0.tar.gz" | awk '{print $1}')"
TV_SHA="$(sha256sum "$PROTEUS_DIR/third_party/c_libs/sha256/test_vectors.c" | awk '{print $1}')"

TB_MANIFEST="$TMP_DIR/manifest_tarball.tsv"
printf 'sha256_tb\t1.0.0\ttarball\thttps://example.invalid/sha256-1.0.0.tar.gz#pkg/sha256_crc32.c\t%s\tMIT\tproteus.contrib.sha256tb\tsha256tb-\t262144\tcrc32,digest\t-std=c99 -O2\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/sha256tb.sld\n' \
    "$GOOD_TB_SHA" "$TV_SHA" > "$TB_MANIFEST"

# 1a. Tarball missing in offline mode -> must fail
expect_fail "tarball offline uncached" \
    env PROTEUS_OFFLINE=1 PROTEUS_THIRD_PARTY_DIR="$TB_TP" PROTEUS_CACHE_DIR="$TB_CACHE" \
    bash "$FACTORY" --build --manifest="$TB_MANIFEST" --out-dir="$TB_OUT"

# 1b. Tarball cached in PROTEUS_CACHE_DIR + offline -> must succeed
cp "$TB_WORK/sha256-1.0.0.tar.gz" "$TB_CACHE/sha256-1.0.0.tar.gz"
if env PROTEUS_OFFLINE=1 PROTEUS_THIRD_PARTY_DIR="$TB_TP" PROTEUS_CACHE_DIR="$TB_CACHE" \
    bash "$FACTORY" --build --manifest="$TB_MANIFEST" --out-dir="$TB_OUT" >"$TMP_DIR/tb_ok.log" 2>&1; then
    pass "tarball offline cached build succeeded"
else
    fail "tarball offline cached build failed: $(cat "$TMP_DIR/tb_ok.log")"
fi

# 1c. Tampered tarball (1-byte flip) -> CWE-494 SHA-256 rejection
rm -f "$TB_TP/sha256-1.0.0.tar.gz"
cp "$TB_WORK/sha256-1.0.0.tar.gz" "$TB_CACHE/sha256-1.0.0.tar.gz"
printf 'X' >> "$TB_CACHE/sha256-1.0.0.tar.gz"
expect_fail "tarball tampered SHA-256 (CWE-494)" \
    env PROTEUS_OFFLINE=1 PROTEUS_THIRD_PARTY_DIR="$TB_TP" PROTEUS_CACHE_DIR="$TB_CACHE" \
    bash "$FACTORY" --verify --manifest="$TB_MANIFEST"

# 1d. Malicious tarball containing '../escape.c' -> CWE-22 rejection
mkdir -p "$TB_WORK/evil"
echo "int x(void){return 0;}" > "$TB_WORK/evil/escape.c"
python3 - "$TB_WORK/evil.tar.gz" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w:gz") as tf:
    data = b"int x(void){return 0;}\n"
    ti = tarfile.TarInfo("../escape.c")
    ti.size = len(data)
    tf.addfile(ti, io.BytesIO(data))
PY
EVIL_SHA="$(sha256sum "$TB_WORK/evil.tar.gz" | awk '{print $1}')"
cp "$TB_WORK/evil.tar.gz" "$TB_CACHE/evil.tar.gz"
EVIL_TB_MANIFEST="$TMP_DIR/manifest_evil_tb.tsv"
printf 'evil_tb\t1.0.0\ttarball\thttps://example.invalid/evil.tar.gz#escape.c\t%s\tMIT\tproteus.contrib.eviltb\teviltb-\t262144\tx\t-std=c99\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/eviltb.sld\n' \
    "$EVIL_SHA" "$TV_SHA" > "$EVIL_TB_MANIFEST"
expect_fail "tarball path traversal '../' (CWE-22)" \
    env PROTEUS_OFFLINE=1 PROTEUS_THIRD_PARTY_DIR="$TB_TP" PROTEUS_CACHE_DIR="$TB_CACHE" \
    bash "$FACTORY" --verify --manifest="$EVIL_TB_MANIFEST"

# 6 Manifest negative tests (Fail-Closed)
GOOD_SRC_SHA="$(sha256sum "$PROTEUS_DIR/third_party/c_libs/sha256/sha256_crc32.c" | awk '{print $1}')"
BAD_SHA="$(printf '0%.0s' {1..64})"

# N1: SHA-256 mismatch (CWE-494)
printf 'sha256\t1.0.0\tvendored\tthird_party/c_libs/sha256/sha256_crc32.c\t%s\tMIT\tproteus.contrib.sha256\tsha256-\t262144\tcrc32\t-std=c99\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/sha256.sld\n' \
    "$BAD_SHA" "$TV_SHA" > "$TMP_DIR/neg1.tsv"
expect_fail "neg1 vendored SHA-256 mismatch (CWE-494)" bash "$FACTORY" --offline --verify --manifest="$TMP_DIR/neg1.tsv"

# N2: '..' path traversal in source_ref / output_sld (CWE-22)
printf 'sha256\t1.0.0\tvendored\t../secret.c\t%s\tMIT\tproteus.contrib.sha256\tsha256-\t262144\tcrc32\t-std=c99\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/sha256.sld\n' \
    "$GOOD_SRC_SHA" "$TV_SHA" > "$TMP_DIR/neg2.tsv"
expect_fail "neg2 source_ref '..' traversal (CWE-22)" bash "$FACTORY" --offline --verify --manifest="$TMP_DIR/neg2.tsv"

# N3: Command injection in cflags (CWE-78)
printf 'sha256\t1.0.0\tvendored\tthird_party/c_libs/sha256/sha256_crc32.c\t%s\tMIT\tproteus.contrib.sha256\tsha256-\t262144\tcrc32\t-O2;id\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/sha256.sld\n' \
    "$GOOD_SRC_SHA" "$TV_SHA" > "$TMP_DIR/neg3.tsv"
expect_fail "neg3 cflags injection (CWE-78)" bash "$FACTORY" --offline --verify --manifest="$TMP_DIR/neg3.tsv"

# N4: Disallowed SPDX license (CWE-20)
printf 'sha256\t1.0.0\tvendored\tthird_party/c_libs/sha256/sha256_crc32.c\t%s\tGPL-3.0-only\tproteus.contrib.sha256\tsha256-\t262144\tcrc32\t-std=c99\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/sha256.sld\n' \
    "$GOOD_SRC_SHA" "$TV_SHA" > "$TMP_DIR/neg4.tsv"
expect_fail "neg4 disallowed SPDX license (CWE-20)" bash "$FACTORY" --offline --verify --manifest="$TMP_DIR/neg4.tsv"

# N5: Out-of-range mem_bytes (CWE-400)
printf 'sha256\t1.0.0\tvendored\tthird_party/c_libs/sha256/sha256_crc32.c\t%s\tMIT\tproteus.contrib.sha256\tsha256-\t1024\tcrc32\t-std=c99\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/sha256.sld\n' \
    "$GOOD_SRC_SHA" "$TV_SHA" > "$TMP_DIR/neg5.tsv"
expect_fail "neg5 mem_bytes out of range (CWE-400)" bash "$FACTORY" --offline --verify --manifest="$TMP_DIR/neg5.tsv"

# N6: Reserved namespace scheme.* (CWE-94)
printf 'sha256\t1.0.0\tvendored\tthird_party/c_libs/sha256/sha256_crc32.c\t%s\tMIT\tscheme.evil\tsha256-\t262144\tcrc32\t-std=c99\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/sha256.sld\n' \
    "$GOOD_SRC_SHA" "$TV_SHA" > "$TMP_DIR/neg6.tsv"
expect_fail "neg6 reserved namespace scheme.* (CWE-94)" bash "$FACTORY" --offline --verify --manifest="$TMP_DIR/neg6.tsv"

# ------------------------------------------------------------------------------
# Group 2: Pre-Conversion --sanitize-bounds Gate & OOB Injection Negative
# ------------------------------------------------------------------------------
echo "--- Group 2: --sanitize-bounds Gate (3/3 Pilot Libs + OOB Trap 134) ---"
SYS_INCS=(-I/usr/include -I/usr/include/x86_64-linux-gnu)

for entry in \
    "sha256:third_party/c_libs/sha256/sha256_crc32.c:third_party/c_libs/sha256/test_vectors.c" \
    "lz4:third_party/c_libs/lz4/lz4_block.c:third_party/c_libs/lz4/test_vectors.c" \
    "json:third_party/c_libs/json/json_scan.c:third_party/c_libs/json/test_vectors.c"; do
    IFS=':' read -r lib src tv <<< "$entry"
    env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" --sanitize-bounds --linker=host -O2 \
        "${SYS_INCS[@]}" "$PROTEUS_DIR/$src" "$PROTEUS_DIR/$tv" -o "$TMP_DIR/san_${lib}" >/dev/null
    out="$(timeout 30 "$TMP_DIR/san_${lib}")"
    pass "sanitize-bounds $lib ($out)"
done

cat > "$TMP_DIR/oob_neg.c" <<'EOF'
#include <stdint.h>
int read_oob(int idx) {
    uint8_t buf[4] = {10, 20, 30, 40};
    return (int)buf[idx];
}
int main(void) {
    return read_oob(5);
}
EOF
env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" --sanitize-bounds --linker=host -O2 \
    "${SYS_INCS[@]}" "$TMP_DIR/oob_neg.c" -o "$TMP_DIR/oob_neg" >/dev/null
oob_rc=0
"$TMP_DIR/oob_neg" >/dev/null 2>"$TMP_DIR/oob_err.log" || oob_rc=$?
check_eq "sanitize-bounds OOB exit code" "134" "$oob_rc"
if grep -q 'C99-SAN-001' "$TMP_DIR/oob_err.log"; then
    pass "sanitize-bounds OOB reported C99-SAN-001"
else
    fail "sanitize-bounds OOB missing C99-SAN-001: $(cat "$TMP_DIR/oob_err.log")"
fi

# ------------------------------------------------------------------------------
# Group 3: Simultaneous 3-Library Import GCC vs 7-Engine Differential Oracle
# ------------------------------------------------------------------------------
echo "--- Group 3: Simultaneous 3-Library Import GCC vs 7-Engine Oracle ---"

cat > "$TMP_DIR/gcc_oracle.c" <<'EOF'
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

uint32_t crc32(const uint8_t *data, size_t len);
int digest_hex(const uint8_t *data, size_t len, uint8_t *out, size_t cap);
int compress_bound(int len);
int compress_block(const uint8_t *src, size_t len, uint8_t *dst, size_t cap);
int decompress_block(const uint8_t *src, size_t len, uint8_t *dst, size_t cap);

struct JsonStats {
    int32_t valid;
    int32_t max_depth;
    int32_t object_keys;
    int32_t array_items;
    int32_t string_count;
    int32_t number_count;
};
int validate(const uint8_t *src, size_t len);
int inspect(const uint8_t *src, size_t len, struct JsonStats *out);
int64_t find_int(const uint8_t *src, size_t len, const char *key, int64_t fallback);
int find_string(const uint8_t *src, size_t len, const char *key, uint8_t *out, size_t cap);

int main(void) {
    static const char *DIG = "123456789";
    static const char *ABC = "abc";
    static const char *DOC = "{\"name\":\"proteus\",\"ver\":1290,\"neg\":-42,\"tags\":[\"r7rs\",\"c99\"]}";
    uint8_t hex[65];
    uint8_t rep[64];
    uint8_t cbuf[128];
    uint8_t dbuf[128];
    uint8_t sbuf[32];
    uint8_t deep[130];
    struct JsonStats st;
    int clen, dlen, slen;
    size_t i;

    for (i = 0; i < 64; i++) rep[i] = (uint8_t)'A';
    for (i = 0; i < 65; i++) { deep[i] = '['; deep[65 + i] = ']'; }

    digest_hex((const uint8_t *)ABC, 3, hex, 64);
    hex[64] = '\0';
    clen = compress_block(rep, 64, cbuf, sizeof(cbuf));
    dlen = decompress_block(cbuf, (size_t)clen, dbuf, sizeof(dbuf));
    inspect((const uint8_t *)DOC, strlen(DOC), &st);
    slen = find_string((const uint8_t *)DOC, strlen(DOC), "name", sbuf, sizeof(sbuf) - 1);
    sbuf[slen] = '\0';

    printf("%u %s %d %d %d %d %d %d %d %d %d %lld %lld %s %d %d\n",
           crc32((const uint8_t *)DIG, 9),
           (const char *)hex,
           compress_bound(64),
           clen,
           (dlen == 64 && memcmp(rep, dbuf, 64) == 0) ? 1 : 0,
           st.valid, st.max_depth, st.object_keys, st.array_items,
           st.string_count, st.number_count,
           (long long)find_int((const uint8_t *)DOC, strlen(DOC), "ver", -1),
           (long long)find_int((const uint8_t *)DOC, strlen(DOC), "neg", 0),
           (const char *)sbuf,
           validate((const uint8_t *)"[1,]", 4),
           validate(deep, 130));
    return 0;
}
EOF

gcc -std=c99 -O2 -Wall -Wextra -Werror \
    "$PROTEUS_DIR/third_party/c_libs/sha256/sha256_crc32.c" \
    "$PROTEUS_DIR/third_party/c_libs/lz4/lz4_block.c" \
    "$PROTEUS_DIR/third_party/c_libs/json/json_scan.c" \
    "$TMP_DIR/gcc_oracle.c" -o "$TMP_DIR/gcc_oracle"
ORACLE_EXPECTED="$("$TMP_DIR/gcc_oracle")"
echo "  [INFO] GCC oracle: $ORACLE_EXPECTED"

# Stage isolated copy of contrib .sld files so external R7RS engines do NOT load repo lib/scheme/base.sld
EXT_LIBS="$TMP_DIR/ext_libs"
mkdir -p "$EXT_LIBS/proteus/contrib"
cp "$PROTEUS_DIR/lib/proteus/contrib/sha256.sld" \
   "$PROTEUS_DIR/lib/proteus/contrib/lz4.sld" \
   "$PROTEUS_DIR/lib/proteus/contrib/json.sld" \
   "$EXT_LIBS/proteus/contrib/"
cp -R "$PROTEUS_DIR/lib/proteus/contrib/sha256" \
      "$PROTEUS_DIR/lib/proteus/contrib/lz4" \
      "$PROTEUS_DIR/lib/proteus/contrib/json" \
      "$EXT_LIBS/proteus/contrib/"

cat > "$TMP_DIR/test_g3.scm" <<'EOF'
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
(define hex-bv (make-bytevector 64 0))
(define _hn (sha256-digest-hex abc-bv 3 hex-bv 64))

(define rep-bv (make-bytevector 64 65))
(define cbuf (make-bytevector 128 0))
(define dbuf (make-bytevector 128 0))
(define clen (lz4-compress-block rep-bv 64 cbuf 128))
(define cslice (bv-slice cbuf clen))
(define dlen (lz4-decompress-block cslice clen dbuf 128))
(define rt-ok (if (and (= dlen 64) (bv-eq-prefix? rep-bv dbuf 64)) 1 0))

;; Corrupt LZ4 stream check (offset = 0)
(define bad-lz4 (bytevector #x10 65 0 0))
(define bad-lz4-res (lz4-decompress-block bad-lz4 4 (make-bytevector 16 0) 16))
(if (not (= bad-lz4-res -1)) (error "LZ4 corrupt stream must return -1" bad-lz4-res))

(define doc-bv (string->utf8 "{\"name\":\"proteus\",\"ver\":1290,\"neg\":-42,\"tags\":[\"r7rs\",\"c99\"]}"))
(define st (make-json-JsonStats 0 0 0 0 0 0))
(define _ir (json-inspect doc-bv (bytevector-length doc-bv) st))
(define sbuf (make-bytevector 32 0))
(define slen (json-find-string doc-bv (bytevector-length doc-bv) "name" sbuf 31))
(define name-str (utf8->string (bv-slice sbuf slen)))

;; CWE-674 depth 65 rejection
(define deep-bv (make-bytevector 130 0))
(let loop ((i 0))
  (if (< i 65)
      (begin
        (bytevector-u8-set! deep-bv i 91)
        (bytevector-u8-set! deep-bv (+ 65 i) 93)
        (loop (+ i 1)))))

;; Multi-instance context isolation check
(define ctx-a (make-sha256-context))
(define ctx-b (make-sha256-context))
(define c-a (with-sha256-context ctx-a (lambda () (sha256-crc32 dig-bv 9))))
(define c-b (with-sha256-context ctx-b (lambda () (sha256-crc32 abc-bv 3))))
(if (= c-a c-b) (error "context isolation sanity check failed"))

;; Facade pairwise bounds check (CWE-125/787) must raise catchable exception
(define oob-caught
  (guard (ex (else #t))
    (sha256-crc32 abc-bv 10)
    #f))
(if (not oob-caught) (error "expected catchable OOB bounds error"))

;; 100x repeated facade call reclamation stability check
(let loop ((i 0))
  (if (< i 100)
      (let ((_c (sha256-crc32 abc-bv 3))
            (_v (json-validate doc-bv (bytevector-length doc-bv))))
        (if (not (= _v 1)) (error "repeated json-validate failed"))
        (loop (+ i 1)))))

(display (sha256-crc32 dig-bv 9)) (display " ")
(display (utf8->string hex-bv)) (display " ")
(display (lz4-compress-bound 64)) (display " ")
(display clen) (display " ")
(display rt-ok) (display " ")
(display (json-JsonStats-valid st)) (display " ")
(display (json-JsonStats-max-depth st)) (display " ")
(display (json-JsonStats-object-keys st)) (display " ")
(display (json-JsonStats-array-items st)) (display " ")
(display (json-JsonStats-string-count st)) (display " ")
(display (json-JsonStats-number-count st)) (display " ")
(display (json-find-int doc-bv (bytevector-length doc-bv) "ver" -1)) (display " ")
(display (json-find-int doc-bv (bytevector-length doc-bv) "neg" 0)) (display " ")
(display name-str) (display " ")
(display (json-validate (string->utf8 "[1,]") 4)) (display " ")
(display (json-validate deep-bv 130))
(newline)
EOF

CACHE_DIR="$TMP_DIR/ucng_cache"
mkdir -p "$CACHE_DIR"

# 1. Proteus VM
vm_out="$(PROTEUS_LIB_PATH="$EXT_LIBS" timeout 60 "$PROTEUS_VM" "$TMP_DIR/test_g3.scm" 2>&1)" || { fail "vm exec failed: $vm_out"; vm_out="ERR"; }
check_eq "3-lib oracle vm" "$ORACLE_EXPECTED" "$vm_out"

# 2. Proteus CNG (cold + warm .ucng)
cng1="$(PROTEUS_LIB_PATH="$EXT_LIBS" PROTEUS_UCNG_CACHE_DIR="$CACHE_DIR" timeout 60 "$PROTEUS_CNG" "$TMP_DIR/test_g3.scm" 2>&1)" || { fail "cng-cold failed: $cng1"; cng1="ERR"; }
check_eq "3-lib oracle cng-cold" "$ORACLE_EXPECTED" "$cng1"
cng2="$(PROTEUS_LIB_PATH="$EXT_LIBS" PROTEUS_UCNG_CACHE_DIR="$CACHE_DIR" timeout 60 "$PROTEUS_CNG" "$TMP_DIR/test_g3.scm" 2>&1)" || { fail "cng-warm failed: $cng2"; cng2="ERR"; }
check_eq "3-lib oracle cng-warm" "$ORACLE_EXPECTED" "$cng2"

# 3. Proteus AOT ELF
if PROTEUS_LIB_PATH="$EXT_LIBS" "$PROTEUS_AOT" --target=elf -o "$TMP_DIR/test_g3_aot" "$TMP_DIR/test_g3.scm" >/dev/null 2>"$TMP_DIR/aot_err.log"; then
    aot_out="$(timeout 60 "$TMP_DIR/test_g3_aot" 2>&1)" || { fail "aot exec failed: $aot_out"; aot_out="ERR"; }
    check_eq "3-lib oracle aot" "$ORACLE_EXPECTED" "$aot_out"
else
    fail "aot compile failed: $(cat "$TMP_DIR/aot_err.log")"
fi

# 4. External R7RS implementations (isolated EXT_LIBS + cd $TMP_DIR)
if command -v gosh >/dev/null 2>&1; then
    g_out="$(cd "$TMP_DIR" && timeout 60 gosh -r7 -I "$EXT_LIBS" "$TMP_DIR/test_g3.scm" 2>&1)" || { fail "gosh-r7 failed: $g_out"; g_out="ERR"; }
    check_eq "3-lib oracle gosh-r7" "$ORACLE_EXPECTED" "$g_out"
fi
if command -v guile >/dev/null 2>&1; then
    if gu_out="$(cd "$TMP_DIR" && timeout 60 guile --r7rs --no-auto-compile -L "$EXT_LIBS" "$TMP_DIR/test_g3.scm" 2>"$TMP_DIR/gu_err.log")"; then
        check_eq "3-lib oracle guile-r7rs" "$ORACLE_EXPECTED" "$gu_out"
    else
        fail "guile-r7rs failed: $(cat "$TMP_DIR/gu_err.log")"
    fi
fi
if command -v chibi-scheme >/dev/null 2>&1; then
    ch_out="$(cd "$TMP_DIR" && timeout 60 chibi-scheme -I "$EXT_LIBS" "$TMP_DIR/test_g3.scm" 2>&1)" || { fail "chibi failed: $ch_out"; ch_out="ERR"; }
    check_eq "3-lib oracle chibi" "$ORACLE_EXPECTED" "$ch_out"
fi

# ------------------------------------------------------------------------------
# Group 4: Static lint_sexpr, Traceability/Provenance & No Absolute Paths
# ------------------------------------------------------------------------------
echo "--- Group 4: Static lint_sexpr, Traceability/Provenance & Path Hygiene ---"

for sld in \
    lib/proteus/contrib/sha256.sld lib/proteus/contrib/sha256/portable.sld \
    lib/proteus/contrib/lz4.sld lib/proteus/contrib/lz4/portable.sld \
    lib/proteus/contrib/json.sld lib/proteus/contrib/json/portable.sld; do
    fp="$PROTEUS_DIR/$sld"
    if "$LINT_BIN" -q "$fp"; then
        pass "lint_sexpr $sld"
    else
        fail "lint_sexpr $sld failed"
    fi
    if grep -q '^;;; Traceability: docs/ref_r7rs_compliance.md$' "$fp"; then
        pass "traceability header $sld"
    else
        fail "traceability header missing in $sld"
    fi
    if grep -q '^;;; Provenance: id=.* version=.* spdx=.* source_sha256=[0-9a-f]\{64\}$' "$fp"; then
        pass "provenance header $sld"
    else
        fail "provenance header missing in $sld"
    fi
    if grep -qE '(/workspace/|/root/)' "$fp"; then
        fail "absolute path leaked in $sld"
    else
        pass "no absolute paths in $sld"
    fi
done

for dual in lib/proteus/contrib/sha256.sld lib/proteus/contrib/lz4.sld lib/proteus/contrib/json.sld; do
    fp="$PROTEUS_DIR/$dual"
    if grep -q '^;;; Header-Provenance: header=.*\.h header_sha256=[0-9a-f]\{64\}$' "$fp"; then
        pass "header-provenance $dual"
    else
        fail "header-provenance missing in $dual"
    fi
done

# Negative: Dual-Mode entry with missing sibling .h header must fail closed
NOHDR_DIR="$TMP_DIR/nohdr"
mkdir -p "$NOHDR_DIR/third_party/c_libs/sha256"
cp "$PROTEUS_DIR/third_party/c_libs/sha256/sha256_crc32.c" "$NOHDR_DIR/third_party/c_libs/sha256/"
cp "$PROTEUS_DIR/third_party/c_libs/sha256/test_vectors.c" "$NOHDR_DIR/third_party/c_libs/sha256/"
printf 'sha256\t1.0.0\tvendored\tthird_party/c_libs/sha256/sha256_crc32.c\t%s\tMIT\tproteus.contrib.sha256.portable\tsha256-\t262144\tcrc32\t-std=c99\tthird_party/c_libs/sha256/test_vectors.c\t%s\tlib/proteus/contrib/sha256/portable.sld\n' \
    "$GOOD_SRC_SHA" "$TV_SHA" > "$TMP_DIR/neg_nohdr.tsv"
NOHDR_WORK="$TMP_DIR/nohdr_repo"
mkdir -p "$NOHDR_WORK/scripts" "$NOHDR_WORK/third_party/c_libs/sha256"
cp "$FACTORY" "$PROTEUS_DIR/scripts/third_party_cache.sh" "$NOHDR_WORK/scripts/"
cp "$NOHDR_DIR/third_party/c_libs/sha256/"* "$NOHDR_WORK/third_party/c_libs/sha256/"
expect_fail "neg7 Dual-Mode missing sibling .h header (CWE-22/494)" \
    env PROTEUS_CC="$PROTEUS_CC" LINT_BIN="$LINT_BIN" bash "$NOHDR_WORK/scripts/gen_c_derived_sld.sh" --offline --verify --manifest="$TMP_DIR/neg_nohdr.tsv"

echo "======================================================================"
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
