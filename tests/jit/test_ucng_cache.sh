#!/bin/bash
set -euo pipefail

# =======================================================================
# Test Suite: Persistent Relocatable CNG Slab Cache (.ucng v1) (Issue #1087)
# Verifies CLI (--emit-ucng / --load-ucng / --ucng-cache / --no-ucng-cache),
# reproducibility (CWE-200 zero ASLR leakage), batch workers, 4MB Nursery GC,
# include dependency invalidation, and all 11 fail-closed security gates.
# =======================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_BIN="$ROOT_DIR/bin/proteus"
PROTEUS_CNG="$ROOT_DIR/bin/proteus-cng"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/test_ucng_cache.XXXXXX")"

cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

TESTS_RUN=0
TESTS_PASSED=0

assert_eq() {
    local label="$1"
    local expected="$2"
    local actual="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [ "$expected" = "$actual" ]; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label"
    else
        echo "  [FAIL] $label: expected '$expected', got '$actual'" >&2
        exit 1
    fi
}

assert_contains() {
    local label="$1"
    local needle="$2"
    local haystack="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if printf '%s' "$haystack" | grep -qF -- "$needle"; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label"
    else
        echo "  [FAIL] $label: expected to contain '$needle', got: $haystack" >&2
        exit 1
    fi
}

assert_not_contains() {
    local label="$1"
    local needle="$2"
    local haystack="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if printf '%s' "$haystack" | grep -qF -- "$needle"; then
        echo "  [FAIL] $label: expected NOT to contain '$needle', got: $haystack" >&2
        exit 1
    else
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label"
    fi
}

assert_fail_contains() {
    local label="$1"
    local needle="$2"
    shift 2
    TESTS_RUN=$((TESTS_RUN + 1))
    local out=""
    local rc=0
    out=$("$@" </dev/null 2>&1 >/dev/null) || rc=$?
    if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -qF -- "$needle"; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label"
    else
        echo "  [FAIL] $label (rc=$rc, needle='$needle', stderr='$out')" >&2
        exit 1
    fi
}

echo "======================================================="
echo " Starting Issue #1087 (.ucng Slab Cache) Test Suite"
echo "======================================================="

# -----------------------------------------------------------------------
# Group 1: Functional --emit-ucng / --load-ucng & Reproducibility (CWE-200)
# -----------------------------------------------------------------------
echo "--- Group 1: Emit, Load, Stdin Passthrough & Bit-Exact Reproducibility ---"

PROG1="$TMP_DIR/prog1.scm"
cat << 'EOF' > "$PROG1"
(import (scheme base) (scheme read) (scheme write))
(define (fib n)
  (let loop ((i 0) (a 0) (b 1))
    (if (= i n) a (loop (+ i 1) b (+ a b)))))
(let ((v (read)))
  (display "fib12=")
  (display (fib 12))
  (display ",stdin=")
  (display v)
  (newline))
EOF

UCNG_A="$TMP_DIR/prog1_a.ucng"
UCNG_B="$TMP_DIR/prog1_b.ucng"

emit_stats=$("$PROTEUS_CNG" --emit-ucng "$UCNG_A" --stats "$PROG1" 2>&1)
assert_contains "1.1a emit-ucng prints emit stats" "emit-ucng=" "$emit_stats"
"$PROTEUS_CNG" --emit-ucng "$UCNG_B" "$PROG1" >/dev/null 2>&1

hash_a=$(sha256sum "$UCNG_A" | awk '{print $1}')
hash_b=$(sha256sum "$UCNG_B" | awk '{print $1}')
assert_eq "1.1b CWE-200 zero ASLR leakage: repeated --emit-ucng is bit-identical" "$hash_a" "$hash_b"

load_cng_out=$(printf 'hello-ucng\n' | "$PROTEUS_CNG" --load-ucng "$UCNG_A" --stats 2>"$TMP_DIR/load_stats.err" | tr -d '\r\n')
load_stats_err=$(cat "$TMP_DIR/load_stats.err")
assert_eq "1.2 proteus-cng --load-ucng runs and reads stdin cleanly" "fib12=144,stdin=hello-ucng" "$load_cng_out"
assert_contains "1.2b proteus-cng --load-ucng reports ucng-cache=load" "ucng-cache=load" "$load_stats_err"

load_unified_out=$(printf 'unified-ok\n' | "$PROTEUS_BIN" --load-ucng "$UCNG_A" | tr -d '\r\n')
assert_eq "1.3 bin/proteus --load-ucng runs precompiled slab" "fib12=144,stdin=unified-ok" "$load_unified_out"

# -----------------------------------------------------------------------
# Group 2: Batch Parallel Workers (--load-ucng + --cng-batch --cng-jobs 2)
# -----------------------------------------------------------------------
echo "--- Group 2: --load-ucng + --cng-batch --cng-jobs 2 ---"

BATCH_PROG="$TMP_DIR/batch_echo.scm"
cat << 'EOF' > "$BATCH_PROG"
(import (scheme base) (scheme read) (scheme write))
(let ((x (read)))
  (display (+ x 100))
  (newline))
EOF

BATCH_UCNG="$TMP_DIR/batch_echo.ucng"
"$PROTEUS_CNG" --emit-ucng "$BATCH_UCNG" "$BATCH_PROG"

printf '7\n' > "$TMP_DIR/in1.txt"
printf '35\n' > "$TMP_DIR/in2.txt"
cat << EOF > "$TMP_DIR/manifest.scm"
("${TMP_DIR}/in1.txt" "${TMP_DIR}/out1.txt")
("${TMP_DIR}/in2.txt" "${TMP_DIR}/out2.txt")
EOF

batch_stats=$("$PROTEUS_CNG" --load-ucng "$BATCH_UCNG" --cng-batch "$TMP_DIR/manifest.scm" --cng-jobs 2 --stats 2>&1)
assert_contains "2.1a --load-ucng + --cng-batch reports ucng-cache=load" "ucng-cache=load" "$batch_stats"
assert_eq "2.1b batch worker 1 output matches" "107" "$(tr -d '\r\n' < "$TMP_DIR/out1.txt")"
assert_eq "2.1c batch worker 2 output matches" "135" "$(tr -d '\r\n' < "$TMP_DIR/out2.txt")"

# -----------------------------------------------------------------------
# Group 3: 4MB Nursery GC Stress from Loaded .ucng Slab
# -----------------------------------------------------------------------
echo "--- Group 3: GC Stress (PROTEUS_GC_NURSERY_MB=4) from Loaded .ucng ---"

cat << 'EOF' > "$TMP_DIR/gc_list300k.scm"
(import (scheme base) (scheme write))
(define (make-iota-acc n acc)
  (if (= n 0) acc (make-iota-acc (- n 1) (cons n acc))))
(define (sum-list lst)
  (let loop ((l lst) (s 0))
    (if (null? l) s (loop (cdr l) (+ s (car l))))))
(display (sum-list (make-iota-acc 300000 '())))
(newline)
EOF

cat << 'EOF' > "$TMP_DIR/gc_sieve1m.scm"
(import (scheme base) (scheme write))
(define (sieve n)
  (let ((flags (make-vector (+ n 1) #t)))
    (vector-set! flags 0 #f)
    (vector-set! flags 1 #f)
    (let loop ((i 2))
      (if (<= (* i i) n)
          (begin
            (if (vector-ref flags i)
                (let inner ((j (* i i)))
                  (if (<= j n)
                      (begin
                        (vector-set! flags j #f)
                        (inner (+ j i))))))
            (loop (+ i 1)))))
    (let count ((k 2) (c 0))
      (if (> k n) c (count (+ k 1) (if (vector-ref flags k) (+ c 1) c))))))
(display (sieve 1000000))
(newline)
EOF

cat << 'EOF' > "$TMP_DIR/gc_rep8m.scm"
(import (scheme base) (scheme write))
(define (repeat-alloc rounds)
  (let loop ((r 0) (acc 0))
    (if (= r rounds)
        acc
        (let ((v (make-vector 1048576 21)))
          (loop (+ r 1) (+ acc (vector-ref v 500000)))))))
(display (repeat-alloc 20))
(newline)
EOF

"$PROTEUS_CNG" --emit-ucng "$TMP_DIR/gc_list300k.ucng" "$TMP_DIR/gc_list300k.scm"
"$PROTEUS_CNG" --emit-ucng "$TMP_DIR/gc_sieve1m.ucng" "$TMP_DIR/gc_sieve1m.scm"
"$PROTEUS_CNG" --emit-ucng "$TMP_DIR/gc_rep8m.ucng" "$TMP_DIR/gc_rep8m.scm"

gc1=$(env -u PROTEUS_GC_PROFILE PROTEUS_GC_NURSERY_MB=4 "$PROTEUS_CNG" --load-ucng "$TMP_DIR/gc_list300k.ucng" | tr -d '\r\n')
assert_eq "3.1 4MB Nursery GC from .ucng: list(300k)" "45000150000" "$gc1"

gc2=$(env -u PROTEUS_GC_PROFILE PROTEUS_GC_NURSERY_MB=4 "$PROTEUS_CNG" --load-ucng "$TMP_DIR/gc_sieve1m.ucng" | tr -d '\r\n')
assert_eq "3.2 4MB Nursery GC from .ucng: sieve(1M)" "78498" "$gc2"

gc3=$(env -u PROTEUS_GC_PROFILE PROTEUS_GC_NURSERY_MB=4 "$PROTEUS_CNG" --load-ucng "$TMP_DIR/gc_rep8m.ucng" | tr -d '\r\n')
assert_eq "3.3 4MB Nursery GC from .ucng: 20x 8MB vectors" "420" "$gc3"

# -----------------------------------------------------------------------
# Group 4: Content-Addressed Auto-Cache & Dependency Invalidation
# -----------------------------------------------------------------------
echo "--- Group 4: Auto-Cache (--ucng-cache, env var, --no-ucng-cache, include invalidation) ---"

AUTO_DIR="$TMP_DIR/auto_cache"
INC_WORKDIR="$TMP_DIR/inc_work"
mkdir -p "$INC_WORKDIR"
cat << 'EOF' > "$INC_WORKDIR/dep.scm"
(define (dep-mul x) (* x 10))
EOF
cat << 'EOF' > "$INC_WORKDIR/main.scm"
(import (scheme base) (scheme read) (scheme write))
(include "dep.scm")
(let ((k (read)))
  (display (dep-mul k))
  (newline))
EOF

miss_out=$(cd "$INC_WORKDIR" && printf '4\n' | "$PROTEUS_CNG" --cng-whole-module --ucng-cache "$AUTO_DIR" --stats main.scm 2>"$TMP_DIR/miss.err" | tr -d '\r\n')
miss_err=$(cat "$TMP_DIR/miss.err")
assert_eq "4.1a auto-cache cold miss executes correctly" "40" "$miss_out"
assert_contains "4.1b auto-cache cold miss reports ucng-cache=miss" "ucng-cache=miss" "$miss_err"

hit_out=$(cd "$INC_WORKDIR" && printf '5\n' | "$PROTEUS_CNG" --cng-whole-module --ucng-cache "$AUTO_DIR" --stats main.scm 2>"$TMP_DIR/hit.err" | tr -d '\r\n')
hit_err=$(cat "$TMP_DIR/hit.err")
assert_eq "4.2a auto-cache warm hit executes & reads new stdin" "50" "$hit_out"
assert_contains "4.2b auto-cache warm hit reports ucng-cache=hit" "ucng-cache=hit" "$hit_err"

env_hit_out=$(cd "$INC_WORKDIR" && printf '6\n' | PROTEUS_CNG_CACHE_DIR="$AUTO_DIR" "$PROTEUS_CNG" --cng-whole-module --stats main.scm 2>"$TMP_DIR/env_hit.err" | tr -d '\r\n')
env_hit_err=$(cat "$TMP_DIR/env_hit.err")
assert_eq "4.3a PROTEUS_CNG_CACHE_DIR auto-cache hit executes" "60" "$env_hit_out"
assert_contains "4.3b PROTEUS_CNG_CACHE_DIR reports ucng-cache=hit" "ucng-cache=hit" "$env_hit_err"

no_cache_out=$(cd "$INC_WORKDIR" && printf '6\n' | PROTEUS_CNG_CACHE_DIR="$AUTO_DIR" "$PROTEUS_CNG" --cng-whole-module --no-ucng-cache --stats main.scm 2>"$TMP_DIR/no_cache.err" | tr -d '\r\n')
no_cache_err=$(cat "$TMP_DIR/no_cache.err")
assert_eq "4.4a --no-ucng-cache runs cleanly" "60" "$no_cache_out"
assert_not_contains "4.4b --no-ucng-cache disables auto-cache" "ucng-cache=" "$no_cache_err"

# Modify (include "dep.scm") without changing main.scm -> must invalidate stale entry
cat << 'EOF' > "$INC_WORKDIR/dep.scm"
(define (dep-mul x) (* x 100))
EOF
stale_out=$(cd "$INC_WORKDIR" && printf '5\n' | "$PROTEUS_CNG" --cng-whole-module --ucng-cache "$AUTO_DIR" --stats main.scm 2>"$TMP_DIR/stale.err" | tr -d '\r\n')
stale_err=$(cat "$TMP_DIR/stale.err")
assert_eq "4.5a (include) edit invalidates cache and runs updated dep" "500" "$stale_out"
assert_contains "4.5b (include) edit reports ucng-cache=stale" "ucng-cache=stale" "$stale_err"

rehit_out=$(cd "$INC_WORKDIR" && printf '7\n' | "$PROTEUS_CNG" --cng-whole-module --ucng-cache "$AUTO_DIR" --stats main.scm 2>"$TMP_DIR/rehit.err" | tr -d '\r\n')
rehit_err=$(cat "$TMP_DIR/rehit.err")
assert_eq "4.5c refreshed entry hits on subsequent run" "700" "$rehit_out"
assert_contains "4.5d refreshed entry reports ucng-cache=hit" "ucng-cache=hit" "$rehit_err"

# Modify main.scm directly -> new source key miss
cat << 'EOF' > "$INC_WORKDIR/main.scm"
(import (scheme base) (scheme read) (scheme write))
(include "dep.scm")
(let ((k (read)))
  (display (+ (dep-mul k) 1))
  (newline))
EOF
src_edit_out=$(cd "$INC_WORKDIR" && printf '7\n' | "$PROTEUS_CNG" --cng-whole-module --ucng-cache "$AUTO_DIR" --stats main.scm 2>"$TMP_DIR/src_edit.err" | tr -d '\r\n')
src_edit_err=$(cat "$TMP_DIR/src_edit.err")
assert_eq "4.6a main source edit invalidates cache" "701" "$src_edit_out"
assert_contains "4.6b main source edit reports ucng-cache=miss" "ucng-cache=miss" "$src_edit_err"

# 4.7 SHA-256 bit-exactness (0B, 55B, 56B, 64B, multi-KB payloads) against hashlib.sha256
EDGE_WORKDIR="$TMP_DIR/sha_edge"
mkdir -p "$EDGE_WORKDIR"
python3 - "$EDGE_WORKDIR" << 'PYEOF'
import os, sys
d = sys.argv[1]
open(os.path.join(d, "dep0.scm"), "wb").write(b"")
for sz in (55, 56, 64, 5000):
    prefix = b"; "
    body = (prefix + b"A" * (sz - len(prefix) - 1) + b"\n")
    assert len(body) == sz
    open(os.path.join(d, f"dep{sz}.scm"), "wb").write(body)
open(os.path.join(d, "edge_main.scm"), "w").write(
    '(import (scheme base) (scheme write))\n'
    '(include "dep0.scm")\n'
    '(include "dep55.scm")\n'
    '(include "dep56.scm")\n'
    '(include "dep64.scm")\n'
    '(include "dep5000.scm")\n'
    '(display "edge-sha-ok")\n(newline)\n'
)
PYEOF
(cd "$EDGE_WORKDIR" && "$PROTEUS_CNG" --emit-ucng "$EDGE_WORKDIR/edge.ucng" edge_main.scm >/dev/null 2>&1)
sha_match=$(python3 - "$EDGE_WORKDIR" << 'PYEOF'
import hashlib, os, struct, sys
d = sys.argv[1]
with open(os.path.join(d, "edge.ucng"), "rb") as f:
    b = f.read()
expected_payload_sha = hashlib.sha256(b[128:]).digest()
assert b[80:112] == expected_payload_sha, "payload SHA-256 mismatch!"
dep_cnt = struct.unpack_from("<I", b, 128 + 44)[0]
assert dep_cnt == 5, f"expected 5 deps, got {dep_cnt}"
pos = 188
for _ in range(dep_cnt):
    plen = struct.unpack_from("<H", b, pos)[0]
    dpath = b[pos + 2 : pos + 2 + plen].decode("utf-8")
    dsha = b[pos + 2 + plen : pos + 2 + plen + 32]
    actual = hashlib.sha256(open(os.path.join(d, dpath), "rb").read()).digest()
    assert dsha == actual, f"SHA-256 mismatch for {dpath}"
    pos += 2 + plen + 32
print("SHA_MATCH_OK")
PYEOF
)
assert_eq "4.7a SHA-256 digests (0B/55B/56B/64B/5KB + payload) match hashlib.sha256 bit-exact" "SHA_MATCH_OK" "$sha_match"
edge_load_out=$(cd "$EDGE_WORKDIR" && "$PROTEUS_CNG" --load-ucng "$EDGE_WORKDIR/edge.ucng" | tr -d '\r\n')
assert_eq "4.7b loading edge-length SHA-256 .ucng executes cleanly" "edge-sha-ok" "$edge_load_out"

# -----------------------------------------------------------------------
# Group 5: All 11 Fail-Closed Security Negative Tests
# -----------------------------------------------------------------------
echo "--- Group 5: 11 Fail-Closed Security Negative Tests ---"

python3 - "$UCNG_A" "$TMP_DIR" << 'PYEOF'
import hashlib, os, struct, sys

src_path, tmp_dir = sys.argv[1], sys.argv[2]
with open(src_path, "rb") as f:
    orig = bytearray(f.read())

def write_rehashed(name, buf):
    b = bytearray(buf)
    payload_len = len(b) - 128
    struct.pack_into("<Q", b, 112, payload_len)
    sha = hashlib.sha256(b[128:]).digest()
    b[80:112] = sha
    p = os.path.join(tmp_dir, name)
    with open(p, "wb") as out:
        out.write(b)

def write_raw(name, buf):
    p = os.path.join(tmp_dir, name)
    with open(p, "wb") as out:
        out.write(buf)

# (a) bad magic
b = bytearray(orig); b[0:4] = b"EVIL"
write_raw("neg_magic.ucng", b)

# (b) bad format version
b = bytearray(orig); struct.pack_into("<I", b, 4, 99)
write_raw("neg_version.ucng", b)

# (c) tampered abi_fingerprint
b = bytearray(orig); b[16] ^= 0xFF
write_raw("neg_abi.ucng", b)

# (d) 1-bit payload flip without updating SHA-256
b = bytearray(orig); b[180] ^= 0x01
write_raw("neg_sha.ucng", b)

# (e1) truncated file
write_raw("neg_trunc.ucng", orig[:150])

# (e2) trailing bytes (mismatch payload_len)
write_raw("neg_trail.ucng", orig + b"JUNK")

# (e3) trailing bytes WITH valid payload_len and valid SHA-256 -> ucng-section-bounds
write_rehashed("neg_sec_bounds.ucng", orig + b"\x00\x00\x00\x00")

# Parse metadata offsets so (f) and (g) keep valid SHA-256
text_len, rodata_len, data_len, bss_len, rx_len, rw_len, entry_off, \
    hlim, fr12, gstart, gstop, dep_cnt, ext_sym_cnt, loc_cnt, ext_cnt = \
    struct.unpack_from("<15I", orig, 128)

pos = 188
for _ in range(dep_cnt):
    plen = struct.unpack_from("<H", orig, pos)[0]
    pos += 2 + plen + 32

ext_sym_start = pos
first_sym_off = None
for i in range(ext_sym_cnt):
    slen = struct.unpack_from("<H", orig, pos)[0]
    if i == 0:
        first_sym_off = pos + 2
    pos += 2 + slen

loc_base = pos
ext_base = loc_base + loc_cnt * 16

# (f1) OOB entry_off with valid SHA-256
b = bytearray(orig)
struct.pack_into("<I", b, 128 + 24, text_len + 16)
write_rehashed("neg_oob_entry.ucng", b)

# (f2) unknown reloc kind (insert synthetic 16B local reloc if loc_cnt == 0, or mutate existing)
b = bytearray(orig)
if loc_cnt > 0:
    b[loc_base] = 99
else:
    fake_reloc = struct.pack("<BBBIq", 99, 0, 0, 0, 0)
    b = b[:loc_base] + fake_reloc + b[loc_base:]
    struct.pack_into("<I", b, 128 + 52, loc_cnt + 1)
write_rehashed("neg_bad_reloc_kind.ucng", b)

# (f3) OOB patch_off with valid SHA-256
b = bytearray(orig)
if loc_cnt > 0:
    struct.pack_into("<I", b, loc_base + 4, text_len + 8)
else:
    fake_reloc = struct.pack("<BBBIq", 1, 0, 0, 0, 0)
    struct.pack_into("<I", fake_reloc, 4, text_len + 8)
    b = b[:loc_base] + fake_reloc + b[loc_base:]
    struct.pack_into("<I", b, 128 + 52, loc_cnt + 1)
write_rehashed("neg_oob_patch_off.ucng", b)

# (g) unresolved external symbol with valid SHA-256
b = bytearray(orig)
assert first_sym_off is not None, "expected at least one external symbol"
b[first_sym_off] = ord("Z")
write_rehashed("neg_unresolved_sym.ucng", b)
PYEOF

ln -s "$UCNG_A" "$TMP_DIR/neg_symlink.ucng"
mkdir -p "$TMP_DIR/neg_dir.ucng"
mkfifo "$TMP_DIR/neg_fifo.ucng"

assert_fail_contains "5.1  bad magic rejected fail-closed" "ucng-magic" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_magic.ucng"
assert_fail_contains "5.2  bad version rejected fail-closed" "ucng-version" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_version.ucng"
assert_fail_contains "5.3  tampered abi_fingerprint rejected fail-closed" "ucng-abi-fingerprint-mismatch" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_abi.ucng"
assert_fail_contains "5.4  1-bit payload SHA-256 tamper rejected fail-closed" "ucng-sha256-mismatch" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_sha.ucng"
assert_fail_contains "5.5a truncated file rejected fail-closed" "ucng-truncated" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_trunc.ucng"
assert_fail_contains "5.5b trailing bytes rejected (length-mismatch)" "ucng-length-mismatch" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_trail.ucng"
assert_fail_contains "5.5c trailing bytes rehashed rejected (section-bounds)" "ucng-section-bounds" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_sec_bounds.ucng"
assert_fail_contains "5.6a OOB entry_off (valid SHA-256) rejected fail-closed" "ucng-invalid-entry-off" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_oob_entry.ucng"
assert_fail_contains "5.6b unknown reloc kind (valid SHA-256) rejected fail-closed" "unknown local reloc kind" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_bad_reloc_kind.ucng"
assert_fail_contains "5.6c OOB patch_off (valid SHA-256) rejected fail-closed" "out-of-bounds local reloc" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_oob_patch_off.ucng"
assert_fail_contains "5.7  unresolved external symbol (valid SHA-256) rejected fail-closed" "ucng-unresolved-extern" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_unresolved_sym.ucng"
assert_fail_contains "5.8  symlink .ucng target rejected via O_NOFOLLOW (CWE-59)" "sys-open failed" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_symlink.ucng"
assert_fail_contains "5.9a directory .ucng target rejected via S_ISREG (CWE-59)" "not a regular file" \
    "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_dir.ucng"
assert_fail_contains "5.9b FIFO .ucng target rejected non-blocking via S_ISREG (CWE-59)" "not a regular file" \
    timeout 5 "$PROTEUS_CNG" --load-ucng "$TMP_DIR/neg_fifo.ucng"
assert_fail_contains "5.10 PROTEUS_CNG_MAX_CODE_BYTES=2048 rejected (CWE-400)" "ucng-code-limit" \
    env PROTEUS_CNG_MAX_CODE_BYTES=2048 "$PROTEUS_CNG" --load-ucng "$UCNG_A"
assert_fail_contains "5.11a --emit-ucng + --load-ucng mutually exclusive" "mutually exclusive" \
    "$PROTEUS_CNG" --emit-ucng "$TMP_DIR/x.ucng" --load-ucng "$UCNG_A" "$PROG1"
assert_fail_contains "5.11b --emit-ucng + --emit-ubc rejected" "cannot be combined" \
    "$PROTEUS_BIN" --emit-ucng "$TMP_DIR/x.ucng" --emit-ubc "$TMP_DIR/x.ubc" "$PROG1"
assert_fail_contains "5.11c --load-ucng + --load-ubc rejected" "cannot be combined" \
    "$PROTEUS_BIN" --load-ucng "$UCNG_A" --load-ubc "$TMP_DIR/x.ubc"
assert_fail_contains "5.11d --emit-ucng + --cng-batch rejected" "cannot be combined" \
    "$PROTEUS_CNG" --emit-ucng "$TMP_DIR/x.ucng" --cng-batch "$TMP_DIR/manifest.scm" "$BATCH_PROG"
assert_fail_contains "5.11e --no-jit + --emit-ucng rejected" "incompatible" \
    "$PROTEUS_BIN" --no-jit --emit-ucng "$TMP_DIR/x.ucng" "$PROG1"
assert_fail_contains "5.11f --mode=eval + --load-ucng rejected" "incompatible" \
    "$PROTEUS_BIN" --mode=eval --load-ucng "$UCNG_A"
assert_fail_contains "5.11g --mode=trace + --load-ucng rejected" "incompatible" \
    "$PROTEUS_BIN" --mode=trace --load-ucng "$UCNG_A"

echo "======================================================="
echo " .ucng Cache Test Results: $TESTS_PASSED / $TESTS_RUN Passed"
echo "======================================================="
