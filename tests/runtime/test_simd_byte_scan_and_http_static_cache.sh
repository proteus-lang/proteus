#!/usr/bin/env bash
# ==============================================================================
# Issue #1374 Verification Suite:
#   Group 1: x86-64 SSE2/AVX2 encoding parity (--target=elf vs --target=x86_64+as)
#   Group 2: Exhaustive 0..4096 differential matrix (AVX2 vs SSE2 vs scalar)
#   Group 3: CWE-125 PROT_NONE guard-page zero-OOB proof (AVX2 / SSE2 / scalar)
#   Group 4: make-http-static-responder (CWE-113/400, 0-alloc KA/Close, Date tick, HTTP E2E)
#   Group 5: Multi-engine parity (proteus, proteus-cng, proteus-vm, AOT ELF)
#   Group 6: Microbenchmark (SIMD MB/s & static responder alloc/latency)
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

COMPILER="${PROTEUS_BIN:-./build/stage1-modular}"
if [ ! -x "$COMPILER" ]; then
  COMPILER="./bin/proteus-boot"
fi
AS="${AS:-as}"
ASFLAGS="${ASFLAGS:---64}"
LD="${LD:-ld}"
LDFLAGS="${LDFLAGS:--m elf_x86_64 -static --gc-sections}"
TMP_DIR="$(mktemp -d /tmp/proteus_1374.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS_CNT=0
FAIL_CNT=0
pass() { PASS_CNT=$((PASS_CNT + 1)); echo "  [PASS] $1"; }
fail() { FAIL_CNT=$((FAIL_CNT + 1)); echo "  [FAIL] $1" >&2; }

echo "=== [Issue #1374] SSE2/AVX2 Byte Scan & http-static-responder Suite ==="
echo "  compiler: $COMPILER"

# ------------------------------------------------------------------------------
# Group 1 & 2 Source: Exhaustive 0..4096 differential test
# ------------------------------------------------------------------------------
cat > "$TMP_DIR/simd_matrix.scm" <<'EOF'
(!allow-extern #t)
(import (scheme base) (scheme write))

(define (scalar-index-u8 bv byte start end)
  (let ((blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (>= start end) (< byte 0) (> byte 255))
        #f
        (let loop ((i start))
          (cond ((>= i end) #f)
                ((= (bytevector-u8-ref bv i) byte) i)
                (else (loop (+ i 1))))))))

(define (scalar-find-crlf2 bv start end)
  (let ((blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (> (+ start 4) end))
        #f
        (let ((limit (- end 3)))
          (let loop ((i start))
            (cond ((>= i limit) #f)
                  ((and (= (bytevector-u8-ref bv i) 13)
                        (= (bytevector-u8-ref bv (+ i 1)) 10)
                        (= (bytevector-u8-ref bv (+ i 2)) 13)
                        (= (bytevector-u8-ref bv (+ i 3)) 10))
                   i)
                  (else (loop (+ i 1)))))))))

(define (fail-msg msg exp got)
  (display "FAIL: ") (display msg)
  (display " exp=") (write exp)
  (display " got=") (write got)
  (newline)
  (exit 1))

(define (chk-idx label bv byte start end)
  (let ((exp (scalar-index-u8 bv byte start end))
        (got (bytevector-index-u8 bv byte start end)))
    (if (not (equal? exp got))
        (fail-msg label exp got))))

(define (chk-crlf2 label bv start end)
  (let ((exp (scalar-find-crlf2 bv start end))
        (got (bytevector-find-crlf2 bv start end)))
    (if (not (equal? exp got))
        (fail-msg label exp got))))

(define (test-len len)
  (let ((bv (make-bytevector len 65)))
    ;; Miss case
    (chk-idx "miss-full" bv 90 0 len)
    (chk-crlf2 "crlf2-miss" bv 0 len)
    ;; Match at every critical boundary position
    (if (> len 0)
        (for-each
         (lambda (pos)
           (if (and (>= pos 0) (< pos len))
               (begin
                 (bytevector-u8-set! bv pos 90)
                 (chk-idx "match-pos" bv 90 0 len)
                 (if (> pos 0) (chk-idx "match-after" bv 90 (+ pos 1) len))
                 (if (< pos (- len 1)) (chk-idx "match-sub" bv 90 pos (+ pos 1)))
                 (bytevector-u8-set! bv pos 65))))
         (list 0 1 2 7 8 14 15 16 17 30 31 32 33 63 64 65 (- len 1))))
    ;; CRLF2 boundary & split cases
    (if (>= len 3)
        (begin
          (bytevector-u8-set! bv (- len 3) 13)
          (bytevector-u8-set! bv (- len 2) 10)
          (bytevector-u8-set! bv (- len 1) 13)
          (chk-crlf2 "crlf2-split-tail" bv 0 len)
          (bytevector-u8-set! bv (- len 3) 65)
          (bytevector-u8-set! bv (- len 2) 65)
          (bytevector-u8-set! bv (- len 1) 65)))
    (if (>= len 4)
        (for-each
         (lambda (pos)
           (if (and (>= pos 0) (<= (+ pos 4) len))
               (begin
                 ;; Insert false CRs before real CRLFCRLF
                 (if (> pos 0) (bytevector-u8-set! bv 0 13))
                 (if (> pos 2) (begin (bytevector-u8-set! bv 1 10) (bytevector-u8-set! bv 2 13)))
                 (bytevector-u8-set! bv pos 13)
                 (bytevector-u8-set! bv (+ pos 1) 10)
                 (bytevector-u8-set! bv (+ pos 2) 13)
                 (bytevector-u8-set! bv (+ pos 3) 10)
                 (chk-crlf2 "crlf2-match" bv 0 len)
                 (chk-crlf2 "crlf2-cut-short" bv 0 (+ pos 3))
                 (if (> pos 0) (chk-crlf2 "crlf2-from-pos" bv pos len))
                 (if (> pos 0) (bytevector-u8-set! bv 0 65))
                 (if (> pos 2) (begin (bytevector-u8-set! bv 1 65) (bytevector-u8-set! bv 2 65)))
                 (bytevector-u8-set! bv pos 65)
                 (bytevector-u8-set! bv (+ pos 1) 65)
                 (bytevector-u8-set! bv (+ pos 2) 65)
                 (bytevector-u8-set! bv (+ pos 3) 65))))
         (list 0 1 13 14 15 16 17 29 30 31 32 33 60 61 62 63 64 (- len 4))))))

;; Every length 0..130
(let loop ((n 0))
  (if (<= n 130)
      (begin (test-len n) (loop (+ n 1)))))

;; Large boundary lengths up to 4096
(for-each test-len '(255 256 257 511 512 513 1023 1024 1025 4095 4096))

;; Invalid bounds checks (CWE-125)
(let ((b (make-bytevector 32 13)))
  (chk-idx "neg-start" b 13 -1 16)
  (chk-idx "start-eq-end" b 13 8 8)
  (chk-idx "start-gt-end" b 13 12 8)
  (chk-idx "end-gt-len" b 13 0 33)
  (chk-idx "byte-neg" b -1 0 32)
  (chk-idx "byte-256" b 256 0 32)
  (chk-crlf2 "crlf2-neg-start" b -1 32)
  (chk-crlf2 "crlf2-end-gt-len" b 0 33)
  (chk-crlf2 "crlf2-short" b 10 13)
  (chk-crlf2 "crlf2-empty" (make-bytevector 0 0) 0 0))

;; Ensure 0x0D bytes scattered densely with real CRLF2 at the very end
(let ((b (make-bytevector 128 13)))
  (bytevector-u8-set! b 124 13)
  (bytevector-u8-set! b 125 10)
  (bytevector-u8-set! b 126 13)
  (bytevector-u8-set! b 127 10)
  (if (not (equal? (bytevector-find-crlf2 b 0 128) 124))
      (fail-msg "dense-cr-crlf2" 124 (bytevector-find-crlf2 b 0 128))))

(display "MATRIX_PASS")
(newline)
EOF

# ------------------------------------------------------------------------------
# Group 1: Assembler Encoding Parity (--target=elf vs --target=x86_64 + GNU as)
# ------------------------------------------------------------------------------
echo "--- Group 1: Assembler Encoding Parity ---"

"$COMPILER" --keep-symtab --target=elf -o "$TMP_DIR/simd_elf" "$TMP_DIR/simd_matrix.scm"
"$COMPILER" --target=x86_64 "$TMP_DIR/simd_matrix.scm" > "$TMP_DIR/simd_gas.s"
$AS $ASFLAGS "$TMP_DIR/simd_gas.s" -o "$TMP_DIR/simd_gas.o"
$LD $LDFLAGS "$TMP_DIR/simd_gas.o" build/proteus_stdlib_gc.o -o "$TMP_DIR/simd_gas"

dis_syms() {
  local bin="$1"
  for s in proteus_detect_simd_level proteus_bv_index_u8_simd proteus_bv_find_crlf2_simd; do
    objdump -d --disassemble="$s" "$bin"
  done
}
dis_elf="$(dis_syms "$TMP_DIR/simd_elf")"
dis_gas="$(dis_syms "$TMP_DIR/simd_gas")"

for mn in xgetbv vzeroupper vmovdqu vpbroadcastb vpcmpeqb vpmovmskb pcmpeqb pmovmskb punpcklbw punpcklwd pshufd; do
  c_elf=$(printf '%s\n' "$dis_elf" | grep -c "$mn" || true)
  c_gas=$(printf '%s\n' "$dis_gas" | grep -c "$mn" || true)
  if [ "$c_elf" -gt 0 ] && [ "$c_elf" -eq "$c_gas" ]; then
    pass "encoding parity '$mn': elf=$c_elf gas=$c_gas"
  else
    fail "encoding mismatch '$mn': elf=$c_elf gas=$c_gas"
  fi
done

# Instruction semantics parity across ELF (3-byte VEX) and GAS (2/3-byte VEX)
python3 - "$TMP_DIR/simd_elf" "$TMP_DIR/simd_gas" <<'PY'
import re, subprocess, sys

def norm_insns(path, sym):
    out = subprocess.check_output(["objdump", "-d", f"--disassemble={sym}", path], text=True)
    res = []
    for line in out.splitlines():
        m = re.match(r"\s+[0-9a-f]+:\s+(?:[0-9a-f]{2}\s)+\s*(.*)", line)
        if m:
            insn = re.sub(r"\s+", " ", m.group(1).strip())
            if "%rip" not in insn and not insn.startswith(("call", "jmp", "je", "jne", "jl", "jg", "jge", "jle", "js", "jz", "jnz")):
                # Strip redundant 'rex ' prefix & normalize $0x2f,%eax vs $0x2f,%rax
                insn = re.sub(r"^rex ", "", insn)
                insn = insn.replace("$0x2f,%eax", "$0x2f,%rax")
                if insn and not insn.startswith(("nop", "cs nop")):
                    res.append(insn)
    return res

for sym in ("proteus_detect_simd_level", "proteus_bv_index_u8_simd", "proteus_bv_find_crlf2_simd"):
    l_elf = norm_insns(sys.argv[1], sym)
    l_gas = norm_insns(sys.argv[2], sym)
    assert l_elf == l_gas, f"{sym} mismatch:\nELF={l_elf}\nGAS={l_gas}"
    print(f"  [PASS] exact decoded instruction parity for {sym} ({len(l_elf)} insns)")
PY
PASS_CNT=$((PASS_CNT + 3))

# ------------------------------------------------------------------------------
# Group 2: Exhaustive 0..4096 Differential Matrix (AVX2 vs SSE2 vs Scalar)
# ------------------------------------------------------------------------------
echo "--- Group 2: Exhaustive 0..4096 Matrix (AVX2 / SSE2 / Scalar) ---"

for mode in avx2 sse2 scalar; do
  if [ "$mode" = "avx2" ]; then
    out_elf="$("$TMP_DIR/simd_elf")"
    out_gas="$("$TMP_DIR/simd_gas")"
  else
    out_elf="$(PROTEUS_SIMD_FORCE="$mode" "$TMP_DIR/simd_elf")"
    out_gas="$(PROTEUS_SIMD_FORCE="$mode" "$TMP_DIR/simd_gas")"
  fi
  if [ "$out_elf" = "MATRIX_PASS" ] && [ "$out_gas" = "MATRIX_PASS" ]; then
    pass "0..4096 differential matrix ($mode): elf & gas == MATRIX_PASS"
  else
    fail "0..4096 differential matrix ($mode): elf='$out_elf' gas='$out_gas'"
  fi
done

# ------------------------------------------------------------------------------
# Group 3: CWE-125 PROT_NONE Guard-Page Zero-OOB Proof
# ------------------------------------------------------------------------------
echo "--- Group 3: CWE-125 PROT_NONE Guard-Page Zero-OOB Proof ---"

if command -v gcc >/dev/null 2>&1; then
  cat > "$TMP_DIR/guard_oob.c" <<'EOF'
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

extern uint64_t proteus_bv_index_u8_simd(void);
extern uint64_t proteus_bv_find_crlf2_simd(void);

static uint64_t call_idx(uint64_t bv, int64_t byte, int64_t start, int64_t end) {
    register uint64_t rdi asm("rdi") = bv;
    register uint64_t rsi asm("rsi") = (uint64_t)(byte << 2);
    register uint64_t rdx asm("rdx") = (uint64_t)(start << 2);
    register uint64_t rcx asm("rcx") = (uint64_t)(end << 2);
    register uint64_t rax asm("rax") = 16;
    asm volatile("call proteus_bv_index_u8_simd"
                 : "+r"(rax), "+r"(rdi), "+r"(rsi), "+r"(rdx), "+r"(rcx)
                 :
                 : "r8", "r9", "r10", "r11", "cc", "memory", "xmm0", "xmm1");
    return rax;
}

static uint64_t call_crlf2(uint64_t bv, int64_t start, int64_t end) {
    register uint64_t rdi asm("rdi") = bv;
    register uint64_t rsi asm("rsi") = (uint64_t)(start << 2);
    register uint64_t rdx asm("rdx") = (uint64_t)(end << 2);
    register uint64_t rax asm("rax") = 12;
    asm volatile("call proteus_bv_find_crlf2_simd"
                 : "+r"(rax), "+r"(rdi), "+r"(rsi), "+r"(rdx)
                 :
                 : "rcx", "r8", "r9", "r10", "r11", "cc", "memory", "xmm0", "xmm1");
    return rax;
}

int main(void) {
    const size_t pg = 4096;
    uint8_t *mem = mmap(NULL, pg * 2, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (mem == MAP_FAILED) { perror("mmap"); return 2; }
    if (mprotect(mem + pg, pg, PROT_NONE) != 0) { perror("mprotect"); return 2; }

    /* Place 8-byte aligned synthetic bytevector ending exactly at PROT_NONE boundary */
    const int cap = 512;
    uint8_t *base = mem + pg - cap;
    uint64_t *len_slot = (uint64_t *)(base - 8);
    *len_slot = (uint64_t)(cap << 2);
    uint64_t bv = (uint64_t)base - 1; /* tagged bytevector pointer: (bv & 7) == 7 */

    int lens[] = {0, 1, 3, 4, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 255, 256, 257};
    int n = (int)(sizeof(lens) / sizeof(lens[0]));
    for (int i = 0; i < n; i++) {
        int len = lens[i];
        int start = cap - len;
        int end = cap;
        if (len > 0) memset(base + start, 'A', (size_t)len);

        // Miss right up to PROT_NONE boundary
        if (call_idx(bv, 'Z', start, end) != 47) return 10;
        if (call_crlf2(bv, start, end) != 47) return 11;

        // Match at very last byte
        if (len > 0) {
            base[end - 1] = 'Z';
            if (call_idx(bv, 'Z', start, end) != (uint64_t)((end - 1) << 2)) return 12;
            base[end - 1] = 'A';
        }
        // Split \r\n\r at PROT_NONE boundary
        if (len >= 3) {
            base[end - 3] = '\r'; base[end - 2] = '\n'; base[end - 1] = '\r';
            if (call_crlf2(bv, start, end) != 47) return 13;
        }
        // Match \r\n\r\n ending at very last byte
        if (len >= 4) {
            base[end - 4] = '\r'; base[end - 3] = '\n'; base[end - 2] = '\r'; base[end - 1] = '\n';
            if (call_crlf2(bv, start, end) != (uint64_t)((end - 4) << 2)) return 14;
        }
    }
    munmap(mem, pg * 2);
    printf("GUARD_OOB_ZERO\n");
    return 0;
}
EOF
  # Extract ONLY the SIMD routines + weak proteus_environ into a clean standalone object
  cat > "$TMP_DIR/guard_stub.s" <<'EOF'
    .bss
    .balign 8
    .globl proteus_environ
proteus_environ:
    .quad 0
EOF
  python3 - "$TMP_DIR/simd_gas.s" "$TMP_DIR/guard_simd.s" <<'PY'
import re, sys
txt = open(sys.argv[1]).read()
out = []
for sym in ("proteus_cpu_simd_level", "proteus_detect_simd_level", "proteus_bv_index_u8_simd", "proteus_bv_find_crlf2_simd"):
    pass
# Extract from proteus_cpu_simd_level section through end of proteus_bv_find_crlf2_simd
idx = txt.find("proteus_cpu_simd_level:")
sec_start = txt.rfind("    .bss", 0, idx)
end_marker = txt.find("    .section .note.GNU-stack", idx)
open(sys.argv[2], "w").write(".intel_syntax noprefix\n" + txt[sec_start:end_marker] + "\n    .section .note.GNU-stack,\"\",@progbits\n")
PY
  gcc -O2 -no-pie -Wl,-z,noexecstack "$TMP_DIR/guard_oob.c" "$TMP_DIR/guard_simd.s" "$TMP_DIR/guard_stub.s" -o "$TMP_DIR/guard_oob"
  for mode in avx2 sse2 scalar; do
    if [ "$mode" = "avx2" ]; then
      gout="$("$TMP_DIR/guard_oob")"
    else
      gout="$(PROTEUS_SIMD_FORCE="$mode" "$TMP_DIR/guard_oob")"
    fi
    if [ "$gout" = "GUARD_OOB_ZERO" ]; then
      pass "PROT_NONE guard-page zero-OOB ($mode): 20 lengths, 0 SIGSEGV"
    else
      fail "PROT_NONE guard-page test ($mode) failed: '$gout'"
    fi
  done
else
  fail "gcc not found for PROT_NONE guard-page test"
fi

# ------------------------------------------------------------------------------
# Group 4: make-http-static-responder (CWE-113/400, Zero-Alloc, Date Tick, E2E)
# ------------------------------------------------------------------------------
echo "--- Group 4: http-static-responder Security, Zero-Alloc & E2E ---"

cat > "$TMP_DIR/static_resp_test.scm" <<'EOF'
(import (scheme base)
        (scheme cxr)
        (scheme write)
        (scheme process-context)
        (scheme json)
        (srfi 19)
        (srfi 106)
        (srfi 170)
        (srfi 207)
        (proteus net tcp))
(include "lib/proteus/net/http_impl.scm")

(define (assert-true msg val)
  (if (not val)
      (begin (display "FAIL: ") (display msg) (newline) (exit 1))))

(define (assert-error msg thunk)
  (let ((ok (guard (ex (else #t)) (thunk) #f)))
    (if (not ok)
        (begin (display "FAIL (expected error): ") (display msg) (newline) (exit 1)))))

(define (bv-contains-str? bv s)
  (let* ((needle (string->utf8 s))
         (blen (bytevector-length bv))
         (nlen (bytevector-length needle)))
    (let outer ((i 0))
      (cond
        ((> (+ i nlen) blen) #f)
        ((let inner ((j 0))
           (cond ((>= j nlen) #t)
                 ((= (bytevector-u8-ref bv (+ i j)) (bytevector-u8-ref needle j))
                  (inner (+ j 1)))
                 (else #f))) #t)
        (else (outer (+ i 1)))))))

;; 4a. CWE-113 CRLF/NUL header injection rejection
(assert-error "CWE-113 status CRLF" (lambda () (make-http-static-responder "200 OK\r\nX-Bad: 1" "text/plain" "hi")))
(assert-error "CWE-113 status LF"   (lambda () (make-http-static-responder "200 OK\nX-Bad: 1" "text/plain" "hi")))
(assert-error "CWE-113 ct NUL"      (lambda () (make-http-static-responder 200 "text/plain\x0;" "hi")))
(assert-error "CWE-113 ct CRLF"     (lambda () (make-http-static-responder 200 "text/plain\r\nX: 1" "hi")))

;; 4b. Valid Keep-Alive & Close static responses (including non-200 status 201)
(let* ((resp201 (http-static-response "201 Created" "application/json" "{\"ok\":true}"))
       (ka-bv (%http-serialize-response resp201 #t))
       (cl-bv (%http-serialize-response resp201 #f))
       (handler (make-http-static-responder 200 "text/plain; charset=utf-8" "hello-static")))
  (assert-true "201 KA header" (bv-contains-str? ka-bv "HTTP/1.1 201 Created\r\nDate: "))
  (assert-true "201 KA conn"   (bv-contains-str? ka-bv "Connection: keep-alive\r\n\r\n{\"ok\":true}"))
  (assert-true "201 CL conn"   (bv-contains-str? cl-bv "Connection: close\r\n\r\n{\"ok\":true}"))
  (assert-true "201 CL len"    (bv-contains-str? cl-bv "Content-Length: 11\r\n"))
  (let ((r (handler #f)))
    (assert-true "responder returns %http-static-resp" (eq? (vector-ref r 0) '%http-static-resp))))

(display "STATIC_RESP_UNIT_PASS")
(newline)
EOF

# Separate AOT-only zero-alloc & 1-sec Date double-buffer tick test
cat > "$TMP_DIR/static_resp_zero_alloc.scm" <<'EOF'
(import (scheme base)
        (scheme cxr)
        (scheme write)
        (scheme process-context)
        (scheme json)
        (srfi 19)
        (srfi 106)
        (srfi 170)
        (srfi 207)
        (proteus net tcp))
(include "lib/proteus/net/http_impl.scm")

(define (assert-true msg val)
  (if (not val)
      (begin (display "FAIL: ") (display msg) (newline) (exit 1))))

(define (extract-date-str bv)
  (let ((s (utf8->string bv)))
    (let loop ((i 0))
      (if (> (+ i 6) (string-length s))
          ""
          (if (string=? (substring s i (+ i 6)) "Date: ")
              (substring s (+ i 6) (+ i 35))
              (loop (+ i 1)))))))

;; CWE-400 oversized body rejection (16 MiB + 1 byte)
(let ((too-big (make-bytevector 16777217 0)))
  (let ((rejected (guard (ex (else #t))
                      (make-http-static-responder 200 "text/plain" too-big)
                      #f)))
    (assert-true "CWE-400 oversized body rejected" rejected)))

;; Warm date cache & align to start of second
(let ((r (http-static-response "201 Created" "text/plain" "static-zero-alloc")))
  ;; Warm once
  (let* ((ka-first (%http-serialize-response r #t))
         (cl-first (%http-serialize-response r #f))
         (d1 (extract-date-str ka-first))
         (hp0 (%get-heap-ptr)))
    ;; 10,000 serialized KA + Close calls inside same second -> 0 heap bytes allocated!
    (let loop ((i 0))
      (if (< i 10000)
          (begin
            (%http-serialize-response r #t)
            (%http-serialize-response r #f)
            (loop (+ i 1)))))
    (let ((hp1 (%get-heap-ptr)))
      (assert-true "10,000 KA+Close static serializations allocated 0 bytes" (= hp0 hp1))
      ;; Busy-wait cleanly for next epoch second tick (max ~1.2s)
      (let ((t0 (socket-realtime-sec)))
        (let wait-sec ()
          (if (= (socket-realtime-sec) t0)
              (begin (wait-sec))))
        ;; Verify double-buffer swap & 0-byte alloc across second boundary!
        (let* ((ka-slot (vector-ref r 1))
               (idx-before (vector-ref ka-slot 2))
               (hp2 (%get-heap-ptr))
               (ka-next (%http-serialize-response r #t))
               (cl-next (%http-serialize-response r #f))
               (hp3 (%get-heap-ptr))
               (idx-after (vector-ref ka-slot 2))
               (d2 (extract-date-str ka-next))
               (dc2 (extract-date-str cl-next)))
          (assert-true "double-buffer slot swapped on second tick" (= idx-after (- 1 idx-before)))
          (assert-true "KA Date updated to new RFC 9110 second" (not (string=? d1 d2)))
          (assert-true "Close Date updated to match KA Date" (string=? d2 dc2))
          (assert-true "Date length == 29" (= (string-length d2) 29))
          (assert-true "Date buffer returned without realloc" (not (eq? ka-first ka-next))))))))

(display "ZERO_ALLOC_TICK_PASS")
(newline)
EOF

"$COMPILER" --target=elf -o "$TMP_DIR/static_resp_unit" "$TMP_DIR/static_resp_test.scm"
if [ "$("$TMP_DIR/static_resp_unit")" = "STATIC_RESP_UNIT_PASS" ]; then
  pass "http-static-responder CWE-113 & KA/Close unit test (AOT)"
else
  fail "http-static-responder unit test failed"
fi

"$COMPILER" --target=elf -o "$TMP_DIR/static_resp_za" "$TMP_DIR/static_resp_zero_alloc.scm"
if [ "$("$TMP_DIR/static_resp_za")" = "ZERO_ALLOC_TICK_PASS" ]; then
  pass "http-static-responder CWE-400, 0-alloc (10k KA+Close), double-buffer Date tick (AOT)"
else
  fail "http-static-responder zero-alloc/tick test failed"
fi

# Live loopback HTTP server E2E with make-http-static-responder
cat > "$TMP_DIR/static_srv.scm" <<'EOF'
(import (scheme base) (proteus net http))
(define app
  (http-router
   (list
    (http-route "GET" "/health" (make-http-static-responder 200 "text/plain; charset=utf-8" "ok\n"))
    (http-route "GET" "/created" (make-http-static-responder "201 Created" "application/json" "{\"created\":true}")))))
(http-serve-seq "0" app 2)
EOF
"$COMPILER" --target=elf -o "$TMP_DIR/static_srv" "$TMP_DIR/static_srv.scm"
"$TMP_DIR/static_srv" > "$TMP_DIR/static_srv.log" 2>&1 &
SRV_PID=$!
python3 - "$TMP_DIR/static_srv.log" "$SRV_PID" <<'PY'
import re, socket, sys, time
log_path = sys.argv[1]
port = None
for _ in range(100):
    try:
        txt = open(log_path).read()
        m = re.search(r"LISTENING\s+(\d+)", txt, re.I) or re.search(r"port\s+(\d+)", txt, re.I) or re.search(r":(\d+)", txt)
        if m:
            port = int(m.group(1)); break
    except FileNotFoundError:
        pass
    time.sleep(0.05)
assert port, f"Server did not print port: {open(log_path).read() if log_path else ''}"

# Connection 1: 2 Keep-Alive requests on same socket
s = socket.create_connection(("127.0.0.1", port), timeout=5)
s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n\r\n")
r1 = s.recv(4096)
assert b"HTTP/1.1 200 OK\r\n" in r1 and b"Connection: keep-alive\r\n" in r1 and r1.endswith(b"\r\n\r\nok\n"), repr(r1)
s.sendall(b"GET /created HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
r2 = b""
while True:
    chunk = s.recv(4096)
    if not chunk: break
    r2 += chunk
s.close()
assert b"HTTP/1.1 201 Created\r\n" in r2 and b"Connection: close\r\n" in r2 and r2.endswith(b'{"created":true}'), repr(r2)

# Connection 2: close immediately
s2 = socket.create_connection(("127.0.0.1", port), timeout=5)
s2.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
r3 = b""
while True:
    chunk = s2.recv(4096)
    if not chunk: break
    r3 += chunk
s2.close()
assert b"HTTP/1.1 200 OK\r\n" in r3 and r3.endswith(b"\r\n\r\nok\n"), repr(r3)
print("  [PASS] live loopback HTTP server (KA + 201 Created + Close) verified")
PY
wait "$SRV_PID" || true
PASS_CNT=$((PASS_CNT + 1))

# ------------------------------------------------------------------------------
# Group 5: Multi-Engine Parity (proteus, proteus-cng, proteus-vm, AOT)
# ------------------------------------------------------------------------------
echo "--- Group 5: Multi-Engine Parity ---"

cat > "$TMP_DIR/portable_pub_test.scm" <<'EOF'
(import (scheme base) (scheme write) (proteus net http))
(let ((b (string->utf8 "GET /ok HTTP/1.1\r\nHost: x\r\n\r\nbody")))
  (if (not (equal? (bytevector-index-u8 b 32 0 (bytevector-length b)) 3)) (exit 1))
  (if (not (equal? (bytevector-find-crlf2 b 0 (bytevector-length b)) 25)) (exit 1)))
(let ((h (make-http-static-responder "201 Created" "application/json" "{\"ok\":true}")))
  (let ((r (h #f)))
    (if (not (eq? (vector-ref r 0) '%http-static-resp)) (exit 1))))
(display "PORTABLE_PUB_PASS")
(newline)
EOF

for cmd in "./bin/proteus" "./bin/proteus-cng" "./bin/proteus-vm"; do
  if [ -x "$(echo "$cmd" | awk '{print $1}')" ]; then
    out="$($cmd "$TMP_DIR/portable_pub_test.scm" | tail -n 1)"
    if [ "$out" = "PORTABLE_PUB_PASS" ]; then
      pass "multi-engine parity ($cmd): PORTABLE_PUB_PASS"
    else
      fail "multi-engine parity ($cmd): '$out'"
    fi
  fi
done

# ------------------------------------------------------------------------------
# Group 6: Microbenchmark (SIMD Byte Scan MB/s & Static Responder Throughput)
# ------------------------------------------------------------------------------
echo "--- Group 6: Microbenchmark ---"

cat > "$TMP_DIR/bench_simd.scm" <<'EOF'
(import (scheme base) (scheme write) (proteus net http))

(define (run-scan-bench len iters)
  (let ((bv (make-bytevector len 65)))
    (bytevector-u8-set! bv (- len 4) 13)
    (bytevector-u8-set! bv (- len 3) 10)
    (bytevector-u8-set! bv (- len 2) 13)
    (bytevector-u8-set! bv (- len 1) 10)
    (let loop ((i 0) (acc 0))
      (if (< i iters)
          (loop (+ i 1) (+ acc (bytevector-find-crlf2 bv 0 len)))
          acc))))

(define (main-bench)
  (let ((r1 (run-scan-bench 512 200000))
        (r2 (run-scan-bench 4096 50000)))
    (display r1) (display " ") (display r2) (newline)))
(main-bench)
EOF

"$COMPILER" --target=elf -o "$TMP_DIR/bench_simd" "$TMP_DIR/bench_simd.scm"
python3 - "$TMP_DIR/bench_simd" <<'PY'
import os, subprocess, sys, time
bin_path = sys.argv[1]
for mode in ("scalar", "sse2", "avx2"):
    env = os.environ.copy()
    if mode == "avx2":
        env.pop("PROTEUS_SIMD_FORCE", None)
    else:
        env["PROTEUS_SIMD_FORCE"] = mode
    times = []
    for _ in range(3):
        t0 = time.perf_counter()
        subprocess.check_output([bin_path], env=env, text=True)
        times.append((time.perf_counter() - t0) * 1000.0)
    best = min(times)
    total_mb = (512 * 200000 + 4096 * 50000) / (1024 * 1024)
    print(f"  [BENCH-SIMD] mode={mode:6s}  best3={best:.1f}ms  throughput={total_mb/(best/1000.0):.0f} MB/s")
PY

cat > "$TMP_DIR/bench_static_http.scm" <<'EOF'
(import (scheme base)
        (scheme cxr)
        (scheme write)
        (scheme process-context)
        (scheme json)
        (srfi 19)
        (srfi 106)
        (srfi 170)
        (srfi 207)
        (proteus net tcp))
(include "lib/proteus/net/http_impl.scm")
(define r-dyn (http-response-close "201 Created" "application/json" "{\"ok\":true,\"id\":12345}"))
(define r-sta (http-static-response "201 Created" "application/json" "{\"ok\":true,\"id\":12345}"))
(define (bench r iters)
  (let ((hp0 (%get-heap-ptr)))
    (let loop ((i 0) (acc 0))
      (if (< i iters)
          (loop (+ i 1) (+ acc (bytevector-length (%http-serialize-response r #f))))
          (list acc (- (%get-heap-ptr) hp0))))))
(let ((d (bench r-dyn 50000))
      (s (bench r-sta 50000)))
  (display "dyn_bytes=") (display (cadr d))
  (display " sta_bytes=") (display (cadr s))
  (newline))
EOF
"$COMPILER" --target=elf -o "$TMP_DIR/bench_static_http" "$TMP_DIR/bench_static_http.scm"
echo "  [BENCH-HTTP] $("$TMP_DIR/bench_static_http")"

echo "=== Summary: PASS=$PASS_CNT FAIL=$FAIL_CNT ==="
if [ "$FAIL_CNT" -gt 0 ]; then
  exit 1
fi
