#!/usr/bin/env bash
# =======================================================================
# Direct Cogen x Export Factory Reproducible Benchmark & Size Report (#1338)
# Writes deterministic Markdown report to build/factory_showcase/BENCHMARK_REPORT.md
# (zero absolute host paths).
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

OUT_DIR="build/factory_showcase"
BENCH_DIR="$OUT_DIR/bench"
REPORT="$OUT_DIR/BENCHMARK_REPORT.md"
ITERS="${FACTORY_BENCH_ITERS:-100000}"

if [[ ! -f "$OUT_DIR/shared/libpricing.so" || ! -f "$OUT_DIR/wasm/pricing.wasm" || ! -f "$OUT_DIR/component/pricing.component.wasm" ]]; then
  bash examples/factory_showcase/ship_factory.sh
fi

rm -rf "$BENCH_DIR"
mkdir -p "$BENCH_DIR"

echo "=== Benchmarking Direct Cogen x Export Factory ($ITERS evals) ==="

# 1. Unspecialized Scheme interpreter (proteus-vm)
VM_MS="$(
  ./bin/proteus-vm -e "
    (define policy '((tier-rates . ((2 . 80) (1 . 90) (0 . 100))) (bulk-threshold . 100) (bulk-rate . 95)))
    (define (lookup k al) (let ((h (assq k al))) (if h (cdr h) #f)))
    (define (rate t rs) (cond ((null? rs) 100) ((= t (caar rs)) (cdar rs)) (else (rate t (cdr rs)))))
    (define (eval-dsl t q u)
      (let* ((rs (lookup 'tier-rates policy))
             (bm (lookup 'bulk-threshold policy))
             (bp (lookup 'bulk-rate policy))
             (rp (rate t rs))
             (g (* q u))
             (a (quotient (* g rp) 100)))
        (if (>= q bm) (quotient (* a bp) 100) a)))
    (let ((t0 (current-jiffy)))
      (let loop ((i 0) (acc 0))
        (if (>= i $ITERS)
            (let ((dt (- (current-jiffy) t0)))
              (display (quotient (* dt 1000) (jiffies-per-second))) (newline))
            (loop (+ i 1) (+ acc (eval-dsl (modulo i 3) (+ 50 (modulo i 80)) 100))))))
  "
)"
VM_MS="${VM_MS:-1}"
if [[ "$VM_MS" == "0" ]]; then VM_MS="1"; fi

# 2. Pure Python 3 reference
PY_REF_MS="$(
  python3 - "$ITERS" << 'EOF'
import sys, time
iters = int(sys.argv[1])
policy = {"tier-rates": {2: 80, 1: 90, 0: 100}, "bulk-threshold": 100, "bulk-rate": 95}
def eval_py(tier, qty, unit):
    gross = qty * unit
    after = (gross * policy["tier-rates"].get(tier, 100)) // 100
    if qty >= policy["bulk-threshold"]:
        return (after * policy["bulk-rate"]) // 100
    return after
t0 = time.perf_counter()
acc = 0
for i in range(iters):
    acc += eval_py(i % 3, 50 + (i % 80), 100)
ms = max(0.01, (time.perf_counter() - t0) * 1000.0)
print(f"{ms:.2f}")
EOF
)"

# 3. Python ctypes -> libpricing.so
PY_SO_MS="$(
  python3 - "$OUT_DIR/shared/libpricing.so" "$ITERS" << 'EOF'
import ctypes, sys, time
iters = int(sys.argv[2])
lib = ctypes.CDLL(sys.argv[1])
lib.pricing_ctx_create.argtypes = [ctypes.c_size_t, ctypes.c_uint64]
lib.pricing_ctx_create.restype = ctypes.c_void_p
lib.pricing_ctx_destroy.argtypes = [ctypes.c_void_p]
lib.pricing_eval_order_price.argtypes = [ctypes.c_void_p, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
lib.pricing_eval_order_price.restype = ctypes.c_int64
ctx = lib.pricing_ctx_create(65536, iters + 1000)
t0 = time.perf_counter()
acc = 0
fn = lib.pricing_eval_order_price
for i in range(iters):
    acc += fn(ctx, i % 3, 50 + (i % 80), 100)
ms = max(0.01, (time.perf_counter() - t0) * 1000.0)
lib.pricing_ctx_destroy(ctx)
print(f"{ms:.2f}")
EOF
)"

# 4. C99 direct -> libpricing.so
cat > "$BENCH_DIR/bench_c.c" << 'EOF'
#define _POSIX_C_SOURCE 199309L
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include "libpricing.h"

int main(int argc, char **argv) {
  int64_t iters = argc > 1 ? atoll(argv[1]) : 100000;
  proteus_ctx_t *ctx = pricing_ctx_create(65536, (uint64_t)iters + 1000ULL);
  if (!ctx) return 1;
  struct timespec t0, t1;
  clock_gettime(CLOCK_MONOTONIC, &t0);
  volatile int64_t acc = 0;
  for (int64_t i = 0; i < iters; i++) {
    acc += pricing_eval_order_price(ctx, i % 3, 50 + (i % 80), 100);
  }
  clock_gettime(CLOCK_MONOTONIC, &t1);
  pricing_ctx_destroy(ctx);
  double ms = (double)(t1.tv_sec - t0.tv_sec) * 1000.0 +
              (double)(t1.tv_nsec - t0.tv_nsec) / 1e6;
  printf("%.2f\n", ms > 0.01 ? ms : 0.01);
  return 0;
}
EOF
gcc -std=c99 -O2 -I"$OUT_DIR/shared" "$BENCH_DIR/bench_c.c" \
  -L"$OUT_DIR/shared" -Wl,-rpath,"\$ORIGIN/../shared" -lpricing -o "$BENCH_DIR/bench_c"
C_MS="$("$BENCH_DIR/bench_c" "$ITERS")"

# 5. Wasm32 (Node.js)
WASM_MS="$(
  node --input-type=module - "$OUT_DIR/wasm/pricing.wasm" "$ITERS" << 'EOF'
import fs from "node:fs";
const iters = BigInt(process.argv[3]);
const mod = await WebAssembly.compile(fs.readFileSync(process.argv[2]));
const inst = await WebAssembly.instantiate(mod, {});
const ex = inst.exports;
const ctx = ex.pricing_ctx_create(65536, iters + 1000n);
const t0 = performance.now();
let acc = 0n;
for (let i = 0n; i < iters; i++) {
  acc += ex.pricing_eval_order_price(ctx, i % 3n, 50n + (i % 80n), 100n);
}
const ms = Math.max(0.01, performance.now() - t0);
ex.pricing_ctx_destroy(ctx);
console.log(ms.toFixed(2));
EOF
)"

# 6. Safe Rust (rust-lib, -O)
cat > "$BENCH_DIR/bench_rs.rs" << 'EOF'
extern crate pricing;
use pricing::{eval_order_price, ProteusContext};
use std::time::Instant;
fn main() {
    let iters: i64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(100_000);
    let mut ctx = ProteusContext::new((iters + 1000) as u64);
    let t0 = Instant::now();
    let mut acc: i64 = 0;
    for i in 0..iters {
        acc = acc.wrapping_add(eval_order_price(&mut ctx, i % 3, 50 + (i % 80), 100).unwrap());
    }
    let ms = t0.elapsed().as_secs_f64() * 1000.0;
    std::hint::black_box(acc);
    println!("{:.2}", if ms > 0.01 { ms } else { 0.01 });
}
EOF
rustc --edition=2021 -O --extern "pricing=$OUT_DIR/verify/libpricing.rlib" \
  "$BENCH_DIR/bench_rs.rs" -o "$BENCH_DIR/bench_rs"
RUST_MS="$("$BENCH_DIR/bench_rs" "$ITERS")"

# 7. Zero-cgo Pure Go (go-lib)
cat > "$OUT_DIR/go/pkg/bench_factory_test.go" << 'EOF'
package pricing

import (
	"fmt"
	"os"
	"strconv"
	"testing"
	"time"
)

func TestBenchFactory(t *testing.T) {
	iters, _ := strconv.ParseInt(os.Getenv("BENCH_ITERS"), 10, 64)
	if iters <= 0 {
		iters = 100000
	}
	ctx := NewContextWithFuel(uint64(iters) + 1000)
	t0 := time.Now()
	var acc int64
	for i := int64(0); i < iters; i++ {
		v, err := EvalOrderPrice(ctx, i%3, 50+(i%80), 100)
		if err != nil {
			t.Fatal(err)
		}
		acc += v
	}
	ms := float64(time.Since(t0).Nanoseconds()) / 1e6
	if ms < 0.01 {
		ms = 0.01
	}
	_ = acc
	_ = os.WriteFile(os.Getenv("BENCH_GO_OUT"), []byte(fmt.Sprintf("%.2f\n", ms)), 0o600)
}
EOF
(
  cd "$OUT_DIR/go/pkg"
  CGO_ENABLED=0 BENCH_ITERS="$ITERS" BENCH_GO_OUT="$ROOT_DIR/$BENCH_DIR/go_ms.txt" \
    go test -run TestBenchFactory ./... >/dev/null
)
GO_MS="$(cat "$BENCH_DIR/go_ms.txt")"

SO_BYTES="$(stat -c %s "$OUT_DIR/shared/libpricing.so")"
WASM_BYTES="$(stat -c %s "$OUT_DIR/wasm/pricing.wasm")"
COMP_BYTES="$(stat -c %s "$OUT_DIR/component/pricing.component.wasm")"
WIT_BYTES="$(stat -c %s "$OUT_DIR/component/pricing.wit")"
RUST_BYTES="$(stat -c %s "$OUT_DIR/rust/crate/src/lib.rs")"
GO_BYTES="$(stat -c %s "$OUT_DIR/go/pkg/pricing.go")"

python3 - "$REPORT" "$ITERS" "$VM_MS" "$PY_REF_MS" "$PY_SO_MS" "$C_MS" "$WASM_MS" "$RUST_MS" "$GO_MS" \
  "$SO_BYTES" "$WASM_BYTES" "$COMP_BYTES" "$WIT_BYTES" "$RUST_BYTES" "$GO_BYTES" << 'EOF'
import pathlib, sys
(
    report, iters_s, vm_ms, py_ref_ms, py_so_ms, c_ms, wasm_ms, rust_ms, go_ms,
    so_b, wasm_b, comp_b, wit_b, rust_b, go_b,
) = sys.argv[1:]
iters = int(iters_s)
def row(name, ms_s, size_s):
    ms = float(ms_s)
    eps = int(iters / (ms / 1000.0))
    return f"| {name} | {ms:.2f} ms | {eps:,} eval/s | {size_s} |"

lines = [
    "# Direct Cogen x Export Factory Benchmark Report",
    "",
    f"- Workload: `{iters:,}` calls to `eval-order-price(tier, qty, unit_price)`",
    "- Artifacts: `build/factory_showcase/`",
    "",
    "| Target / Host | Time | Throughput | Artifact Size |",
    "| :--- | ---: | ---: | ---: |",
    row("Unspecialized DSL (`bin/proteus-vm`)", vm_ms, "—"),
    row("Pure Python 3 Reference", py_ref_ms, "—"),
    row("Python 3 `ctypes` → `.so`", py_so_ms, f"{int(so_b):,} B"),
    row("C99 Native → `.so` (`-O2`)", c_ms, f"{int(so_b):,} B"),
    row("Wasm32 → Node.js (0 imports)", wasm_ms, f"{int(wasm_b):,} B"),
    row("Wasm Component (`.component.wasm` + `.wit`)", wasm_ms, f"{int(comp_b):,} B + {int(wit_b):,} B"),
    row("Safe Rust (`rust-lib`, `-O`)", rust_ms, f"{int(rust_b):,} B (source)"),
    row("Zero-`cgo` Pure Go (`go-lib`, `CGO_ENABLED=0`)", go_ms, f"{int(go_b):,} B (source)"),
    "",
]
pathlib.Path(report).write_text("\n".join(lines), encoding="utf-8")
EOF

cat "$REPORT"
echo "PASS: Benchmark report written to $REPORT"
