#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: --target=wasm-js-via-c Runtime Foundation (#1193)
# Verifies:
#   1. Semi-space copying GC (>6 MB alloc & tak(12,6,0) without OOM)
#   2. :wasm-js I/O (read-char, peek-char, display, newline) & clock_gettime
#   3. Embedded read-only VFS (openat/read/lseek/close) & CWE-22 traversal guard
#   4. Host Export Table ((!emit-host-exports #t), proteus_hexp_bounds layout)
#   5. Cooperative cross-function exception unwinding (guard/raise, nested)
#   6. Fail-closed unknown syscall (-ENOSYS) & non-whitelisted import rejection
# =======================================================================
set -euo pipefail

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
TMP_DIR="$(mktemp -d /tmp/proteus_wasm_via_c_rt_1193.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ ! -x "$PROTEUS" ]; then
  echo "FAIL: $PROTEUS not found or not executable" >&2
  exit 1
fi

echo "=== [1/6] Semi-space copying GC survival (>6 MB alloc + tak(12,6,0)) ==="
cat >"$TMP_DIR/gc_stress.scm" <<'EOF'
(define (tak x y z)
  (if (<= x y)
      z
      (tak (tak (- x 1) y z)
           (tak (- y 1) z x)
           (tak (- z 1) x y))))

(define (alloc-churn n acc)
  (if (= n 0)
      acc
      (let ((p (cons n (cons (+ n 1) (cons (+ n 2) (cons (+ n 3) '()))))))
        (alloc-churn (- n 1) (+ acc (car p))))))

(let ((s (alloc-churn 80000 0))
      (t (tak 12 6 0)))
  (display "gc=")
  (display s)
  (display ",tak=")
  (display t)
  (newline)
  t)
EOF
"$PROTEUS" build --target=wasm-js-via-c -o "$TMP_DIR/gc_stress.wasm" --emit-wat "$TMP_DIR/gc_stress.wat" "$TMP_DIR/gc_stress.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const bytes = fs.readFileSync(process.argv[1]);
assert.ok(WebAssembly.validate(bytes), "gc_stress.wasm must validate");
const mod = await WebAssembly.compile(bytes);
const imps = WebAssembly.Module.imports(mod).map((i) => `${i.module}.${i.name}`);
for (const n of imps) {
  assert.ok(["env.proteus_host_write","env.proteus_host_read","env.proteus_host_clock_ns","env.proteus_host_io"].includes(n), `unexpected import: ${n}`);
}
const h = createProteusHost();
const inst = await WebAssembly.instantiate(mod, h.imports);
h.setMemory(inst.exports.memory);
const res = inst.exports.proteus_main();
assert.equal(res, 1n);
assert.equal(h.getStdout(), "gc=3200040000,tak=1\n");
// With canonical lib/core/ display/newline via SSOT tree-shaker (#1197), BSS-stripped
// wasm stays well under 512 KiB (far smaller than multi-MiB unstripped semi-space).
assert.ok(bytes.length < 512 * 1024, `expected compact wasm after BSS strip, got ${bytes.length}`);
console.log(`  [PASS] gc_stress.wasm (${bytes.length} B, imports=${imps.length}, mem=${inst.exports.memory.buffer.byteLength} B, tak=1)`);
' "$TMP_DIR/gc_stress.wasm"
test -s "$TMP_DIR/gc_stress.wat"
echo "  [PASS] --emit-wat emitted preview alongside wasm-js-via-c"

echo "=== [2/6] :wasm-js I/O (peek-char/read-char/display) & clock_gettime ==="
cat >"$TMP_DIR/io_clock.scm" <<'EOF'
(let* ((p (peek-char))
       (a (read-char))
       (b (read-char))
       (ts (make-bytevector 16 0))
       (rc (%to-fixnum (%raw-syscall (%to-raw 228) (%to-raw 1) (%ptr-add (%ptr-untag ts) 8) 0 0 0 0))))
  (write-char p)
  (write-char #\:)
  (write-char a)
  (write-char #\:)
  (write-char b)
  (write-char #\:)
  (display rc)
  (newline)
  (if (= rc 0) 100 -1))
EOF
"$PROTEUS" build --target=wasm-js-via-c -o "$TMP_DIR/io_clock.wasm" "$TMP_DIR/io_clock.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const mod = await WebAssembly.compile(fs.readFileSync(process.argv[1]));
const h = createProteusHost({ stdin: "AZ" });
const inst = await WebAssembly.instantiate(mod, h.imports);
h.setMemory(inst.exports.memory);
const res = inst.exports.proteus_main();
assert.equal(h.getStdout(), "A:A:Z:0\n");
assert.equal(res, 100n);
console.log("  [PASS] io_clock.wasm (peek-char/read-char/display/clock_gettime)");
' "$TMP_DIR/io_clock.wasm"

echo "=== [3/6] Read-only embedded VFS (openat/read/lseek/close) & CWE-22 guard ==="
cat >"$TMP_DIR/vfs_test.scm" <<'EOF'
(define (cstr-ptr s) (%ptr-untag s))
(let* ((fd-ok (%to-fixnum (%raw-syscall (%to-raw 257) (%to-raw -100) (cstr-ptr "proteus/vfs-probe.txt") 0 0 0 0)))
       (fd-trav (%to-fixnum (%raw-syscall (%to-raw 257) (%to-raw -100) (cstr-ptr "../etc/passwd") 0 0 0 0)))
       (fd-miss (%to-fixnum (%raw-syscall (%to-raw 257) (%to-raw -100) (cstr-ptr "no/such/file") 0 0 0 0)))
       (buf (make-bytevector 32 0))
       (bptr (%ptr-add (%ptr-untag buf) 8))
       (n1 (%to-fixnum (%raw-syscall (%to-raw 0) (%to-raw fd-ok) bptr (%to-raw 32) 0 0 0)))
       (pos0 (%to-fixnum (%raw-syscall (%to-raw 8) (%to-raw fd-ok) (%to-raw 0) (%to-raw 0) 0 0 0)))
       (n2 (%to-fixnum (%raw-syscall (%to-raw 0) (%to-raw fd-ok) bptr (%to-raw 7) 0 0 0)))
       (rc-close (%to-fixnum (%raw-syscall (%to-raw 3) (%to-raw fd-ok) 0 0 0 0 0))))
  (let loop ((i 0))
    (if (< i n2)
        (begin (write-char (integer->char (bytevector-u8-ref buf i))) (loop (+ i 1)))))
  (newline)
  (if (and (>= fd-ok 100)
           (< fd-trav 0)
           (< fd-miss 0)
           (= n1 15)
           (= pos0 0)
           (= n2 7)
           (= rc-close 0))
      42
      -1))
EOF
"$PROTEUS" build --target=wasm-js-via-c -o "$TMP_DIR/vfs_test.wasm" "$TMP_DIR/vfs_test.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const mod = await WebAssembly.compile(fs.readFileSync(process.argv[1]));
const h = createProteusHost();
const inst = await WebAssembly.instantiate(mod, h.imports);
h.setMemory(inst.exports.memory);
const res = inst.exports.proteus_main();
assert.equal(res, 42n);
assert.equal(h.getStdout(), "proteus\n");
console.log("  [PASS] vfs_test.wasm (openat/read/lseek/close + CWE-22 .. rejected)");
' "$TMP_DIR/vfs_test.wasm"

echo "=== [4/6] Host Export Table ((!emit-host-exports #t) / proteus_hexp_bounds) ==="
cat >"$TMP_DIR/hexp_test.scm" <<'EOF'
(!emit-host-exports #t)
(define (my-exported-helper x) (+ x 1))
(let* ((bp (%get-hexp-bounds))
       (tbl (%raw-load bp 0))
       (cnt (%to-fixnum (%raw-load bp 8)))
       (ht (%get-host-export-table))
       (ht-cnt (%to-fixnum (%raw-load ht 0)))
       (name0 (if (> cnt 0) (%raw-load tbl 0) 0))
       (fn0   (if (> cnt 0) (%raw-load tbl 8) 0)))
  (display "cnt=")
  (display cnt)
  (newline)
  (if (and (> cnt 0) (= cnt ht-cnt) (not (= name0 0)) (not (= fn0 0)))
      (my-exported-helper cnt)
      -1))
EOF
"$PROTEUS" build --target=wasm-js-via-c -o "$TMP_DIR/hexp_test.wasm" "$TMP_DIR/hexp_test.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const mod = await WebAssembly.compile(fs.readFileSync(process.argv[1]));
const h = createProteusHost();
const inst = await WebAssembly.instantiate(mod, h.imports);
h.setMemory(inst.exports.memory);
const res = inst.exports.proteus_main();
assert.ok(res > 1n, `expected cnt+1 > 1, got ${res}`);
assert.ok(h.getStdout().startsWith("cnt="), h.getStdout());
console.log(`  [PASS] hexp_test.wasm (proteus_hexp_bounds count=${res - 1n}, name0/fn0 non-zero)`);
' "$TMP_DIR/hexp_test.wasm"

echo "=== [5/6] Cooperative cross-function guard/raise unwinding (no setjmp) ==="
cat >"$TMP_DIR/exn_test.scm" <<'EOF'
(define (boom x)
  (if (= x 0)
      (raise 77)
      (+ 1 (boom (- x 1)))))

(define (inner-wrap n)
  (guard (e
          ((= e 77) (raise (+ e 1)))
          (else e))
    (boom n)))

(let ((r1 (guard (e (else e))
            (boom 4)))
      (r2 (guard (e (else e))
            (inner-wrap 3)))
      (r3 (guard (e (else e))
            (+ 10 5))))
  (display r1) (write-char #\,)
  (display r2) (write-char #\,)
  (display r3) (newline)
  (+ (+ r1 r2) r3))
EOF
"$PROTEUS" build --target=wasm-js-via-c -o "$TMP_DIR/exn_test.wasm" "$TMP_DIR/exn_test.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const mod = await WebAssembly.compile(fs.readFileSync(process.argv[1]));
const h = createProteusHost();
const inst = await WebAssembly.instantiate(mod, h.imports);
h.setMemory(inst.exports.memory);
const res = inst.exports.proteus_main();
assert.equal(res, 170n);
assert.equal(h.getStdout(), "77,78,15\n");
console.log("  [PASS] exn_test.wasm (cross-function guard/raise & nested re-raise = 77,78,15)");
' "$TMP_DIR/exn_test.wasm"

echo "=== [6/6] Fail-closed unknown syscall (-ENOSYS) ==="
cat >"$TMP_DIR/syscall_fail.scm" <<'EOF'
(let ((rc (%to-fixnum (%raw-syscall (%to-raw 999) 0 0 0 0 0 0))))
  rc)
EOF
"$PROTEUS" build --target=wasm-js-via-c -o "$TMP_DIR/syscall_fail.wasm" "$TMP_DIR/syscall_fail.scm"
node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const mod = await WebAssembly.compile(fs.readFileSync(process.argv[1]));
const h = createProteusHost();
const inst = await WebAssembly.instantiate(mod, h.imports);
h.setMemory(inst.exports.memory);
const res = inst.exports.proteus_main();
assert.equal(res, -38n);
console.log("  [PASS] syscall_fail.wasm (unsupported syscall 999 -> -38 ENOSYS)");
' "$TMP_DIR/syscall_fail.wasm"

# Verify non-whitelisted host import is rejected fail-closed in BOTH standalone & wasm-js modes
# Synthesize a minimal Wasm32 relocatable object (.o) importing env.evil_import (zero clang dependency, #1418)
node --input-type=module -e '
import fs from "node:fs";
const out = process.argv[1];
const uleb = (n) => {
  const b = [];
  do { let x = n & 0x7f; n >>>= 7; if (n) x |= 0x80; b.push(x); } while (n);
  return b;
};
const str = (s) => { const bs = Buffer.from(s, "utf8"); return [...uleb(bs.length), ...bs]; };
const sec = (id, payload) => [id, ...uleb(payload.length), ...payload];
const typeSec = sec(1, [1, 0x60, 0, 1, 0x7f]);
const impSec = sec(2, [1, ...str("env"), ...str("evil_import"), 0x00, 0x00]);
const funcSec = sec(3, [1, 0x00]);
const expSec = sec(7, [1, ...str("run"), 0x00, 0x01]);
const codeBody = [0x00, 0x10, 0x00, 0x0b];
const codeSec = sec(10, [1, ...uleb(codeBody.length), ...codeBody]);
const linkPayload = [...str("linking"), 0x02];
const linkSec = sec(0, linkPayload);
const bytes = Buffer.from([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00, ...typeSec, ...impSec, ...funcSec, ...expSec, ...codeSec, ...linkSec]);
fs.writeFileSync(out, bytes);
' "$TMP_DIR/evil_imp.o"
for mode in standalone wasm-js; do
  if "$PROTEUS" -e "(wasm-link-object-file-opts! \"$TMP_DIR/evil_imp.o\" \"$TMP_DIR/evil_${mode}.wasm\" '${mode})" >/dev/null 2>&1; then
    echo "FAIL: wasm-link-object-file-opts! must reject env.evil_import in mode=${mode}" >&2
    exit 1
  fi
  echo "  [PASS] non-whitelisted import env.evil_import rejected in mode=${mode}"
done

# Verify 0-import library export stays compact (<64 KB) after BSS strip
"$PROTEUS" export --target=wasm-via-c --module-name discount -o "$TMP_DIR/dc_compact.wasm" examples/export/discount_rules.scm
dc_sz="$(wc -c < "$TMP_DIR/dc_compact.wasm")"
test "$dc_sz" -lt 65536 || { echo "FAIL: dc_compact.wasm too large ($dc_sz B)" >&2; exit 1; }
echo "  [PASS] discount_rules.wasm (--target=wasm-via-c) compact after BSS strip (${dc_sz} B)"

echo "PASS: test_wasm_via_c_runtime_e2e (all 6 groups verified)"
