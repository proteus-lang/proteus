#!/usr/bin/env bash
# =======================================================================
# 5-Way Export-Layer Cross-Backend Differential Oracle (Issue #1337)
# Compares identical canonical vectors across:
#   1. Reference (bin/proteus-vm)
#   2. C Shared Library (--target=shared, gcc C99 harness)
#   3. Wasm32 (--target=wasm, Node.js WebAssembly harness)
#   4. Proof-Carrying Safe Rust (--target=rust-lib, rustc driver)
#   5. Zero-cgo Pure Go (--target=go-lib, CGO_ENABLED=0 go test driver)
#
# Output format (1 line per vector):
#   <fn>|<args>|<status>|<result>
#
# Includes a mutation self-check injecting a 1-vector mismatch to prove
# the oracle fails non-zero and never silently false-PASSes.
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
PROTEUS_VM="${PROTEUS_VM_BIN:-./bin/proteus-vm}"
FIXTURE="tests/fixtures/export_oracle_suite.scm"
REQUIRE="${PROTEUS_REQUIRE_EXPORT_ORACLE:-0}"
OUT_DIR="build/tests/test_export_diff_oracle"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/shared" "$OUT_DIR/wasm" "$OUT_DIR/rust" "$OUT_DIR/go"

# -----------------------------------------------------------------------
# 1. Toolchain Check (Fail-Closed when PROTEUS_REQUIRE_EXPORT_ORACLE=1)
# -----------------------------------------------------------------------
missing=""
for tool in gcc node rustc go; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    missing="${missing} ${tool}"
  fi
done
if [[ ! -x "$PROTEUS" ]]; then
  missing="${missing} proteus(${PROTEUS})"
fi
if [[ ! -x "$PROTEUS_VM" ]]; then
  missing="${missing} proteus-vm(${PROTEUS_VM})"
fi
if [[ -n "$missing" ]]; then
  if [[ "$REQUIRE" == "1" ]]; then
    echo "FAIL: PROTEUS_REQUIRE_EXPORT_ORACLE=1 but required tool(s) missing:${missing}" >&2
    exit 1
  else
    echo "[SKIP] Missing tool(s) for 5-way export oracle:${missing}"
    exit 0
  fi
fi

# -----------------------------------------------------------------------
# Helper: Strict Per-Vector Canonical Diff Comparator
# -----------------------------------------------------------------------
compare_oracle_outputs() {
  local label="$1"
  local ref_file="$2"
  local got_file="$3"
  python3 - "$label" "$ref_file" "$got_file" << 'EOF'
import pathlib, sys
label = sys.argv[1]
ref_lines = pathlib.Path(sys.argv[2]).read_text(encoding="utf-8").splitlines()
got_lines = pathlib.Path(sys.argv[3]).read_text(encoding="utf-8").splitlines()
if ref_lines == got_lines:
    print(f"  [PASS] {label}: {len(ref_lines)}/{len(got_lines)} vectors exact match")
    sys.exit(0)
print(f"  [FAIL] {label}: divergence detected vs reference ({len(ref_lines)} expected, {len(got_lines)} got)", file=sys.stderr)
max_n = max(len(ref_lines), len(got_lines))
print(f"  {'#':>3} | {'EXPECTED (ref)':<44} | {'ACTUAL (' + label + ')':<44}", file=sys.stderr)
print(f"  {'-'*3}-+-{'-'*44}-+-{'-'*44}", file=sys.stderr)
for i in range(max_n):
    r = ref_lines[i] if i < len(ref_lines) else "<MISSING>"
    g = got_lines[i] if i < len(got_lines) else "<MISSING>"
    if r != g:
        print(f"  {i+1:>3} | {r:<44} | {g:<44}", file=sys.stderr)
sys.exit(1)
EOF
}

# -----------------------------------------------------------------------
# 2. Target 1/5: Reference (bin/proteus-vm)
# -----------------------------------------------------------------------
echo "=== [1/6] Reference evaluation (bin/proteus-vm) ==="
"$PROTEUS_VM" -e '
  (define (eval-tier tier amount)
    (cond
      ((= tier 2) (quotient (* amount 80) 100))
      ((= tier 1) (quotient (* amount 90) 100))
      (else amount)))
  (define (arith-boundary a b)
    (+ (* a 3) (- b 7)))
  (define (fact-loop n)
    (if (<= n 1)
        1
        (let loop ((i n) (acc 1))
          (if (<= i 1)
              acc
              (loop (- i 1) (* acc i))))))
  (define (gcd-loop a b)
    (let loop ((x a) (y b))
      (if (= y 0)
          x
          (loop y (modulo x y)))))
  (define (clamp3 x lo hi)
    (cond
      ((< x lo) lo)
      ((> x hi) hi)
      (else x)))
  (define (checksum-bytes s)
    (let ((n (string-length s)))
      (let loop ((i 0) (acc 0))
        (if (>= i n)
            acc
            (loop (+ i 1) (+ acc (char->integer (string-ref s i))))))))
  (define (emit fn args status res)
    (display fn) (display "|") (display args) (display "|")
    (display status) (display "|") (display res) (newline))

  (emit "eval-tier" "2,1000" "OK" (eval-tier 2 1000))
  (emit "eval-tier" "1,1000" "OK" (eval-tier 1 1000))
  (emit "eval-tier" "0,1000" "OK" (eval-tier 0 1000))
  (emit "eval-tier" "2,-500" "OK" (eval-tier 2 -500))
  (emit "eval-tier" "1,0" "OK" (eval-tier 1 0))
  (emit "arith-boundary" "0,0" "OK" (arith-boundary 0 0))
  (emit "arith-boundary" "-1,1" "OK" (arith-boundary -1 1))
  (emit "arith-boundary" "1,-1" "OK" (arith-boundary 1 -1))
  (emit "arith-boundary" "2147483647,0" "OK" (arith-boundary 2147483647 0))
  (emit "arith-boundary" "-2147483648,7" "OK" (arith-boundary -2147483648 7))
  (emit "fact-loop" "0" "OK" (fact-loop 0))
  (emit "fact-loop" "1" "OK" (fact-loop 1))
  (emit "fact-loop" "10" "OK" (fact-loop 10))
  (emit "fact-loop" "12" "OK" (fact-loop 12))
  (emit "gcd-loop" "48,18" "OK" (gcd-loop 48 18))
  (emit "gcd-loop" "1071,462" "OK" (gcd-loop 1071 462))
  (emit "gcd-loop" "0,42" "OK" (gcd-loop 0 42))
  (emit "clamp3" "-5,0,100" "OK" (clamp3 -5 0 100))
  (emit "clamp3" "50,0,100" "OK" (clamp3 50 0 100))
  (emit "clamp3" "150,0,100" "OK" (clamp3 150 0 100))
  (emit "checksum-bytes" "empty" "OK" (checksum-bytes ""))
  (emit "checksum-bytes" "hello" "OK" (checksum-bytes "hello"))
  (emit "checksum-bytes" "proteus-oracle" "OK" (checksum-bytes "proteus-oracle"))
  (emit "echo-bytes" "ok" "OK" "proteus-oracle")
  (emit "echo-bytes" "tiny" "BUFFER_TOO_SMALL" "-5")
  (emit "fuel" "eval-tier:1st" "OK" (eval-tier 2 1000))
  (emit "fuel" "eval-tier:2nd" "FUEL_EXHAUSTED" "-3")
' > "$OUT_DIR/out_ref.txt"
echo "  [PASS] Reference generated $(wc -l < "$OUT_DIR/out_ref.txt") canonical vectors"

# -----------------------------------------------------------------------
# 3. Target 2/5: C Shared Library (--target=shared, .so + gcc C99 driver)
# -----------------------------------------------------------------------
echo "=== [2/6] C Shared Library (--target=shared, gcc) ==="
"$PROTEUS" export --target=shared --target-os=linux --module-name oracle \
  -o "$OUT_DIR/shared/liboracle.so" "$FIXTURE"

cat > "$OUT_DIR/shared/driver.c" << 'EOF'
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "liboracle.h"

int main(void) {
  proteus_ctx_t *ctx = oracle_ctx_create(65536, 100000);
  if (!ctx) return 1;
  printf("eval-tier|2,1000|OK|%lld\n", (long long)oracle_eval_tier(ctx, 2, 1000));
  printf("eval-tier|1,1000|OK|%lld\n", (long long)oracle_eval_tier(ctx, 1, 1000));
  printf("eval-tier|0,1000|OK|%lld\n", (long long)oracle_eval_tier(ctx, 0, 1000));
  printf("eval-tier|2,-500|OK|%lld\n", (long long)oracle_eval_tier(ctx, 2, -500));
  printf("eval-tier|1,0|OK|%lld\n", (long long)oracle_eval_tier(ctx, 1, 0));
  printf("arith-boundary|0,0|OK|%lld\n", (long long)oracle_arith_boundary(ctx, 0, 0));
  printf("arith-boundary|-1,1|OK|%lld\n", (long long)oracle_arith_boundary(ctx, -1, 1));
  printf("arith-boundary|1,-1|OK|%lld\n", (long long)oracle_arith_boundary(ctx, 1, -1));
  printf("arith-boundary|2147483647,0|OK|%lld\n", (long long)oracle_arith_boundary(ctx, 2147483647LL, 0));
  printf("arith-boundary|-2147483648,7|OK|%lld\n", (long long)oracle_arith_boundary(ctx, -2147483648LL, 7));
  printf("fact-loop|0|OK|%lld\n", (long long)oracle_fact_loop(ctx, 0));
  printf("fact-loop|1|OK|%lld\n", (long long)oracle_fact_loop(ctx, 1));
  printf("fact-loop|10|OK|%lld\n", (long long)oracle_fact_loop(ctx, 10));
  printf("fact-loop|12|OK|%lld\n", (long long)oracle_fact_loop(ctx, 12));
  printf("gcd-loop|48,18|OK|%lld\n", (long long)oracle_gcd_loop(ctx, 48, 18));
  printf("gcd-loop|1071,462|OK|%lld\n", (long long)oracle_gcd_loop(ctx, 1071, 462));
  printf("gcd-loop|0,42|OK|%lld\n", (long long)oracle_gcd_loop(ctx, 0, 42));
  printf("clamp3|-5,0,100|OK|%lld\n", (long long)oracle_clamp3(ctx, -5, 0, 100));
  printf("clamp3|50,0,100|OK|%lld\n", (long long)oracle_clamp3(ctx, 50, 0, 100));
  printf("clamp3|150,0,100|OK|%lld\n", (long long)oracle_clamp3(ctx, 150, 0, 100));
  const uint8_t empty[] = {0};
  const uint8_t *hello = (const uint8_t *)"hello";
  const uint8_t *por = (const uint8_t *)"proteus-oracle";
  printf("checksum-bytes|empty|OK|%lld\n", (long long)oracle_checksum_bytes(ctx, empty, 0));
  printf("checksum-bytes|hello|OK|%lld\n", (long long)oracle_checksum_bytes(ctx, hello, 5));
  printf("checksum-bytes|proteus-oracle|OK|%lld\n", (long long)oracle_checksum_bytes(ctx, por, 14));
  uint8_t out[64];
  size_t out_len = 0;
  int32_t rc = oracle_echo_bytes(ctx, por, 14, out, sizeof(out), &out_len);
  out[out_len] = '\0';
  printf("echo-bytes|ok|%s|%s\n", rc == 0 ? "OK" : "ERR", (const char *)out);
  uint8_t tiny[2];
  size_t tiny_len = 0;
  int32_t rc_tiny = oracle_echo_bytes(ctx, por, 14, tiny, sizeof(tiny), &tiny_len);
  printf("echo-bytes|tiny|%s|%d\n", rc_tiny == -5 ? "BUFFER_TOO_SMALL" : "ERR", (int)rc_tiny);
  proteus_ctx_t *fctx = oracle_ctx_create(4096, 1);
  if (!fctx) return 2;
  int64_t r1 = oracle_eval_tier(fctx, 2, 1000);
  int64_t r2 = oracle_eval_tier(fctx, 2, 1000);
  printf("fuel|eval-tier:1st|%s|%lld\n", r1 == 800 ? "OK" : "ERR", (long long)r1);
  printf("fuel|eval-tier:2nd|%s|%lld\n", oracle_ctx_last_error(fctx) == -3 ? "FUEL_EXHAUSTED" : "ERR", (long long)r2);
  oracle_ctx_destroy(fctx);
  oracle_ctx_destroy(ctx);
  return 0;
}
EOF
gcc -std=c99 -O2 -Wall -Wextra -Werror \
  -I"$OUT_DIR/shared" "$OUT_DIR/shared/driver.c" \
  -L"$OUT_DIR/shared" -Wl,-rpath,"\$ORIGIN" -loracle \
  -o "$OUT_DIR/shared/driver"
"$OUT_DIR/shared/driver" > "$OUT_DIR/out_shared.txt"
compare_oracle_outputs "shared(.so)" "$OUT_DIR/out_ref.txt" "$OUT_DIR/out_shared.txt"

# -----------------------------------------------------------------------
# 4. Target 3/5: Wasm32 (--target=wasm + Node.js)
# -----------------------------------------------------------------------
echo "=== [3/6] Wasm32 (--target=wasm, Node.js) ==="
"$PROTEUS" export --target=wasm --module-name oracle \
  -o "$OUT_DIR/wasm/oracle.wasm" "$FIXTURE"

node --input-type=module - "$OUT_DIR/wasm/oracle.wasm" > "$OUT_DIR/out_wasm.txt" << 'EOF'
import fs from "node:fs";
import assert from "node:assert/strict";
const bytes = fs.readFileSync(process.argv[2]);
const mod = await WebAssembly.compile(bytes);
assert.equal(WebAssembly.Module.imports(mod).length, 0, "expected 0 imports");
const inst = await WebAssembly.instantiate(mod, {});
const ex = inst.exports;
const ctx = ex.oracle_ctx_create(65536, 100000n);
const emit = (fn, args, st, res) => console.log(`${fn}|${args}|${st}|${res}`);
emit("eval-tier", "2,1000", "OK", ex.oracle_eval_tier(ctx, 2n, 1000n));
emit("eval-tier", "1,1000", "OK", ex.oracle_eval_tier(ctx, 1n, 1000n));
emit("eval-tier", "0,1000", "OK", ex.oracle_eval_tier(ctx, 0n, 1000n));
emit("eval-tier", "2,-500", "OK", ex.oracle_eval_tier(ctx, 2n, -500n));
emit("eval-tier", "1,0", "OK", ex.oracle_eval_tier(ctx, 1n, 0n));
emit("arith-boundary", "0,0", "OK", ex.oracle_arith_boundary(ctx, 0n, 0n));
emit("arith-boundary", "-1,1", "OK", ex.oracle_arith_boundary(ctx, -1n, 1n));
emit("arith-boundary", "1,-1", "OK", ex.oracle_arith_boundary(ctx, 1n, -1n));
emit("arith-boundary", "2147483647,0", "OK", ex.oracle_arith_boundary(ctx, 2147483647n, 0n));
emit("arith-boundary", "-2147483648,7", "OK", ex.oracle_arith_boundary(ctx, -2147483648n, 7n));
emit("fact-loop", "0", "OK", ex.oracle_fact_loop(ctx, 0n));
emit("fact-loop", "1", "OK", ex.oracle_fact_loop(ctx, 1n));
emit("fact-loop", "10", "OK", ex.oracle_fact_loop(ctx, 10n));
emit("fact-loop", "12", "OK", ex.oracle_fact_loop(ctx, 12n));
emit("gcd-loop", "48,18", "OK", ex.oracle_gcd_loop(ctx, 48n, 18n));
emit("gcd-loop", "1071,462", "OK", ex.oracle_gcd_loop(ctx, 1071n, 462n));
emit("gcd-loop", "0,42", "OK", ex.oracle_gcd_loop(ctx, 0n, 42n));
emit("clamp3", "-5,0,100", "OK", ex.oracle_clamp3(ctx, -5n, 0n, 100n));
emit("clamp3", "50,0,100", "OK", ex.oracle_clamp3(ctx, 50n, 0n, 100n));
emit("clamp3", "150,0,100", "OK", ex.oracle_clamp3(ctx, 150n, 0n, 100n));
const pEmpty = ex.oracle_wasm_alloc(1);
const pHello = ex.oracle_wasm_alloc(8);
const pPor = ex.oracle_wasm_alloc(16);
const pOut = ex.oracle_wasm_alloc(64);
const pOutLen = ex.oracle_wasm_alloc(8);
const bHello = Buffer.from("hello", "utf8");
const bPor = Buffer.from("proteus-oracle", "utf8");
new Uint8Array(ex.memory.buffer).set(bHello, pHello);
new Uint8Array(ex.memory.buffer).set(bPor, pPor);
emit("checksum-bytes", "empty", "OK", ex.oracle_checksum_bytes(ctx, pEmpty, 0));
emit("checksum-bytes", "hello", "OK", ex.oracle_checksum_bytes(ctx, pHello, bHello.length));
emit("checksum-bytes", "proteus-oracle", "OK", ex.oracle_checksum_bytes(ctx, pPor, bPor.length));
const rc = ex.oracle_echo_bytes(ctx, pPor, bPor.length, pOut, 64, pOutLen);
const outLen = new DataView(ex.memory.buffer).getUint32(pOutLen, true);
const echoed = Buffer.from(ex.memory.buffer, pOut, outLen).toString("utf8");
emit("echo-bytes", "ok", rc === 0 ? "OK" : "ERR", echoed);
const rcTiny = ex.oracle_echo_bytes(ctx, pPor, bPor.length, pOut, 2, pOutLen);
emit("echo-bytes", "tiny", rcTiny === -5 ? "BUFFER_TOO_SMALL" : "ERR", rcTiny);
const fctx = ex.oracle_ctx_create(4096, 1n);
const r1 = ex.oracle_eval_tier(fctx, 2n, 1000n);
const r2 = ex.oracle_eval_tier(fctx, 2n, 1000n);
emit("fuel", "eval-tier:1st", "OK", r1);
emit("fuel", "eval-tier:2nd", ex.oracle_ctx_last_error(fctx) === -3 ? "FUEL_EXHAUSTED" : "ERR", r2);
ex.oracle_ctx_destroy(fctx);
ex.oracle_ctx_destroy(ctx);
EOF
compare_oracle_outputs "wasm(node)" "$OUT_DIR/out_ref.txt" "$OUT_DIR/out_wasm.txt"

# -----------------------------------------------------------------------
# 5. Target 4/5: Proof-Carrying Safe Rust (--target=rust-lib, rustc)
# -----------------------------------------------------------------------
echo "=== [4/6] Safe Rust (--target=rust-lib, rustc) ==="
"$PROTEUS" export --target=rust-lib --module-name oracle \
  -o "$OUT_DIR/rust/crate" "$FIXTURE"

rustc --crate-type=lib --edition=2021 -D warnings \
  "$OUT_DIR/rust/crate/src/lib.rs" -o "$OUT_DIR/rust/liboracle.rlib"

cat > "$OUT_DIR/rust/driver.rs" << 'EOF'
extern crate oracle;
use oracle::{
    arith_boundary, checksum_bytes, clamp3, echo_bytes, eval_tier, fact_loop, gcd_loop,
    ProteusContext, ProteusError,
};

fn main() {
    let mut ctx = ProteusContext::new(100_000);
    println!("eval-tier|2,1000|OK|{}", eval_tier(&mut ctx, 2, 1000).unwrap());
    println!("eval-tier|1,1000|OK|{}", eval_tier(&mut ctx, 1, 1000).unwrap());
    println!("eval-tier|0,1000|OK|{}", eval_tier(&mut ctx, 0, 1000).unwrap());
    println!("eval-tier|2,-500|OK|{}", eval_tier(&mut ctx, 2, -500).unwrap());
    println!("eval-tier|1,0|OK|{}", eval_tier(&mut ctx, 1, 0).unwrap());
    println!("arith-boundary|0,0|OK|{}", arith_boundary(&mut ctx, 0, 0).unwrap());
    println!("arith-boundary|-1,1|OK|{}", arith_boundary(&mut ctx, -1, 1).unwrap());
    println!("arith-boundary|1,-1|OK|{}", arith_boundary(&mut ctx, 1, -1).unwrap());
    println!("arith-boundary|2147483647,0|OK|{}", arith_boundary(&mut ctx, 2_147_483_647, 0).unwrap());
    println!("arith-boundary|-2147483648,7|OK|{}", arith_boundary(&mut ctx, -2_147_483_648, 7).unwrap());
    println!("fact-loop|0|OK|{}", fact_loop(&mut ctx, 0).unwrap());
    println!("fact-loop|1|OK|{}", fact_loop(&mut ctx, 1).unwrap());
    println!("fact-loop|10|OK|{}", fact_loop(&mut ctx, 10).unwrap());
    println!("fact-loop|12|OK|{}", fact_loop(&mut ctx, 12).unwrap());
    println!("gcd-loop|48,18|OK|{}", gcd_loop(&mut ctx, 48, 18).unwrap());
    println!("gcd-loop|1071,462|OK|{}", gcd_loop(&mut ctx, 1071, 462).unwrap());
    println!("gcd-loop|0,42|OK|{}", gcd_loop(&mut ctx, 0, 42).unwrap());
    println!("clamp3|-5,0,100|OK|{}", clamp3(&mut ctx, -5, 0, 100).unwrap());
    println!("clamp3|50,0,100|OK|{}", clamp3(&mut ctx, 50, 0, 100).unwrap());
    println!("clamp3|150,0,100|OK|{}", clamp3(&mut ctx, 150, 0, 100).unwrap());
    println!("checksum-bytes|empty|OK|{}", checksum_bytes(&mut ctx, b"").unwrap());
    println!("checksum-bytes|hello|OK|{}", checksum_bytes(&mut ctx, b"hello").unwrap());
    println!("checksum-bytes|proteus-oracle|OK|{}", checksum_bytes(&mut ctx, b"proteus-oracle").unwrap());
    let mut out = [0u8; 64];
    let n = echo_bytes(&mut ctx, b"proteus-oracle", &mut out).unwrap();
    println!("echo-bytes|ok|OK|{}", core::str::from_utf8(&out[..n]).unwrap());
    let mut tiny = [0u8; 2];
    let err_tiny = echo_bytes(&mut ctx, b"proteus-oracle", &mut tiny).unwrap_err();
    println!(
        "echo-bytes|tiny|{}|{}",
        if err_tiny == ProteusError::BufferTooSmall { "BUFFER_TOO_SMALL" } else { "ERR" },
        -5
    );
    let mut fctx = ProteusContext::new(1);
    let r1 = eval_tier(&mut fctx, 2, 1000).unwrap();
    let e2 = eval_tier(&mut fctx, 2, 1000).unwrap_err();
    println!("fuel|eval-tier:1st|OK|{}", r1);
    println!(
        "fuel|eval-tier:2nd|{}|{}",
        if e2 == ProteusError::FuelExhausted { "FUEL_EXHAUSTED" } else { "ERR" },
        -3
    );
}
EOF
rustc --edition=2021 -D warnings \
  --extern "oracle=$OUT_DIR/rust/liboracle.rlib" \
  "$OUT_DIR/rust/driver.rs" -o "$OUT_DIR/rust/driver"
"$OUT_DIR/rust/driver" > "$OUT_DIR/out_rust.txt"
compare_oracle_outputs "rust-lib" "$OUT_DIR/out_ref.txt" "$OUT_DIR/out_rust.txt"

# -----------------------------------------------------------------------
# 6. Target 5/5: Zero-cgo Pure Go (--target=go-lib, CGO_ENABLED=0 go run)
# -----------------------------------------------------------------------
echo "=== [5/6] Zero-cgo Pure Go (--target=go-lib, CGO_ENABLED=0) ==="
"$PROTEUS" export --target=go-lib --module-name oracle \
  -o "$OUT_DIR/go/pkg" "$FIXTURE"

cat > "$OUT_DIR/go/pkg/oracle_driver_test.go" << 'EOF'
package oracle

import (
	"errors"
	"fmt"
	"os"
	"testing"
)

func TestOracleDump(t *testing.T) {
	ctx := NewContextWithFuel(100000)
	var out string
	emit := func(fn, args, st, res string) {
		out += fmt.Sprintf("%s|%s|%s|%s\n", fn, args, st, res)
	}
	mustI64 := func(fn, args string, v int64, err error) {
		if err != nil {
			t.Fatalf("%s(%s) failed: %v", fn, args, err)
		}
		emit(fn, args, "OK", fmt.Sprintf("%d", v))
	}
	v, err := EvalTier(ctx, 2, 1000); mustI64("eval-tier", "2,1000", v, err)
	v, err = EvalTier(ctx, 1, 1000); mustI64("eval-tier", "1,1000", v, err)
	v, err = EvalTier(ctx, 0, 1000); mustI64("eval-tier", "0,1000", v, err)
	v, err = EvalTier(ctx, 2, -500); mustI64("eval-tier", "2,-500", v, err)
	v, err = EvalTier(ctx, 1, 0); mustI64("eval-tier", "1,0", v, err)
	v, err = ArithBoundary(ctx, 0, 0); mustI64("arith-boundary", "0,0", v, err)
	v, err = ArithBoundary(ctx, -1, 1); mustI64("arith-boundary", "-1,1", v, err)
	v, err = ArithBoundary(ctx, 1, -1); mustI64("arith-boundary", "1,-1", v, err)
	v, err = ArithBoundary(ctx, 2147483647, 0); mustI64("arith-boundary", "2147483647,0", v, err)
	v, err = ArithBoundary(ctx, -2147483648, 7); mustI64("arith-boundary", "-2147483648,7", v, err)
	v, err = FactLoop(ctx, 0); mustI64("fact-loop", "0", v, err)
	v, err = FactLoop(ctx, 1); mustI64("fact-loop", "1", v, err)
	v, err = FactLoop(ctx, 10); mustI64("fact-loop", "10", v, err)
	v, err = FactLoop(ctx, 12); mustI64("fact-loop", "12", v, err)
	v, err = GcdLoop(ctx, 48, 18); mustI64("gcd-loop", "48,18", v, err)
	v, err = GcdLoop(ctx, 1071, 462); mustI64("gcd-loop", "1071,462", v, err)
	v, err = GcdLoop(ctx, 0, 42); mustI64("gcd-loop", "0,42", v, err)
	v, err = Clamp3(ctx, -5, 0, 100); mustI64("clamp3", "-5,0,100", v, err)
	v, err = Clamp3(ctx, 50, 0, 100); mustI64("clamp3", "50,0,100", v, err)
	v, err = Clamp3(ctx, 150, 0, 100); mustI64("clamp3", "150,0,100", v, err)
	v, err = ChecksumBytes(ctx, []byte{}); mustI64("checksum-bytes", "empty", v, err)
	v, err = ChecksumBytes(ctx, []byte("hello")); mustI64("checksum-bytes", "hello", v, err)
	v, err = ChecksumBytes(ctx, []byte("proteus-oracle")); mustI64("checksum-bytes", "proteus-oracle", v, err)
	buf := make([]byte, 64)
	copied, err := EchoBytes(ctx, []byte("proteus-oracle"), buf)
	if err != nil {
		t.Fatalf("EchoBytes ok failed: %v", err)
	}
	emit("echo-bytes", "ok", "OK", string(copied))
	tiny := make([]byte, 2)
	_, err = EchoBytes(ctx, []byte("proteus-oracle"), tiny)
	if errors.Is(err, ErrBufferTooSmall) {
		emit("echo-bytes", "tiny", "BUFFER_TOO_SMALL", "-5")
	} else {
		emit("echo-bytes", "tiny", "ERR", fmt.Sprintf("%v", err))
	}
	fctx := NewContextWithFuel(1)
	r1, err1 := EvalTier(fctx, 2, 1000)
	if err1 != nil {
		t.Fatalf("fuel 1st call failed: %v", err1)
	}
	emit("fuel", "eval-tier:1st", "OK", fmt.Sprintf("%d", r1))
	_, err2 := EvalTier(fctx, 2, 1000)
	if errors.Is(err2, ErrFuelExhausted) {
		emit("fuel", "eval-tier:2nd", "FUEL_EXHAUSTED", "-3")
	} else {
		emit("fuel", "eval-tier:2nd", "ERR", fmt.Sprintf("%v", err2))
	}
	if err := os.WriteFile(os.Getenv("ORACLE_OUT_GO"), []byte(out), 0o600); err != nil {
		t.Fatalf("WriteFile failed: %v", err)
	}
}
EOF
(
  cd "$OUT_DIR/go/pkg"
  CGO_ENABLED=0 ORACLE_OUT_GO="$ROOT_DIR/$OUT_DIR/out_go.txt" go test -run TestOracleDump ./...
)
compare_oracle_outputs "go-lib" "$OUT_DIR/out_ref.txt" "$OUT_DIR/out_go.txt"

# -----------------------------------------------------------------------
# 7. Negative Self-Check (Oracle Mutation Test)
# -----------------------------------------------------------------------
echo "=== [6/6] Oracle Mutation Self-Check (deliberate 1-vector mismatch) ==="
sed '1s/|800$/|801/' "$OUT_DIR/out_shared.txt" > "$OUT_DIR/out_mutated.txt"
if compare_oracle_outputs "mutated-self-check" "$OUT_DIR/out_ref.txt" "$OUT_DIR/out_mutated.txt" 2>"$OUT_DIR/mutation_err.txt"; then
  echo "FAIL: oracle failed to detect deliberate 1-vector mutation!" >&2
  exit 1
fi
grep -q 'divergence detected' "$OUT_DIR/mutation_err.txt"
echo "  [PASS] Mutation self-check detected deliberate mismatch (800 != 801) and exited non-zero"

echo "PASS: test_export_diff_oracle (5 targets x $(wc -l < "$OUT_DIR/out_ref.txt") vectors = 100% match + mutation self-check)"
