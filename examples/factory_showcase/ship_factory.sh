#!/usr/bin/env bash
# =======================================================================
# Direct Cogen x Export Factory 1-Command Shipping Pipeline (#1338)
#
# Stages:
#   1. Direct Cogen specialization equivalence check (proteus-vm)
#   2. Multi-target export with --self-sast --verify-proofs --emit-attestation:
#        - Linux .so + .h + CMake/pkg-config + Python/Rust/Go/C++ bindings
#        - Standalone 0-import Wasm32 (.wasm)
#        - Wasm Component Model (.component.wasm + .wit)
#        - Proof-Carrying Safe Rust crate (--target=rust-lib)
#        - Zero-cgo Pure Go package (--target=go-lib)
#   3. Offline Proof-Carrying ABI attestation verification (verify-attestation)
#   4. 5-Host E2E parity check (C99 / Python ctypes / Node.js / Rust / Go)
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
PROTEUS_VM="${PROTEUS_VM_BIN:-./bin/proteus-vm}"
DSL_SRC="examples/factory_showcase/pricing_rule_dsl.scm"
EXP_SRC="examples/factory_showcase/pricing_rules_export.scm"
OUT_DIR="build/factory_showcase"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/shared" "$OUT_DIR/bindings" "$OUT_DIR/wasm" "$OUT_DIR/component" \
         "$OUT_DIR/rust" "$OUT_DIR/go" "$OUT_DIR/verify"

echo "=== [Stage 1/4] Direct Cogen specialization equivalence check ==="
"$PROTEUS_VM" "$DSL_SRC"

echo "=== [Stage 2/4] Multi-target export (--self-sast --verify-proofs --emit-attestation) ==="
"$PROTEUS" export --target=shared --target-os=linux \
  --module-name pricing \
  --emit-build-files=cmake,pkgconfig \
  --emit-bindings=python,rust,go,cpp \
  --bindings-dir="$OUT_DIR/bindings" \
  --self-sast --verify-proofs --emit-attestation \
  -o "$OUT_DIR/shared/libpricing.so" "$EXP_SRC"

"$PROTEUS" export --target=wasm \
  --module-name pricing \
  --self-sast --verify-proofs --emit-attestation \
  -o "$OUT_DIR/wasm/pricing.wasm" "$EXP_SRC"

"$PROTEUS" export --target=wasm-component \
  --module-name pricing \
  --wit-package proteus:pricing@0.1.0 \
  --self-sast --verify-proofs --emit-attestation \
  -o "$OUT_DIR/component/pricing.component.wasm" "$EXP_SRC"

"$PROTEUS" export --target=rust-lib \
  --module-name pricing \
  --self-sast --verify-proofs \
  -o "$OUT_DIR/rust/crate" "$EXP_SRC"

"$PROTEUS" export --target=go-lib \
  --module-name pricing \
  --self-sast --verify-proofs \
  -o "$OUT_DIR/go/pkg" "$EXP_SRC"

echo "  [PASS] All 5 target bundles + bindings + CMake/pkg-config emitted under $OUT_DIR"

echo "=== [Stage 3/4] Offline attestation verification (SAST=0, PCO=0, 0 Wasm imports) ==="
"$PROTEUS" verify-attestation "$OUT_DIR/shared/libpricing.so" "$OUT_DIR/shared/pricing.proteus-attestation.json"
"$PROTEUS" verify-attestation "$OUT_DIR/wasm/pricing.wasm" "$OUT_DIR/wasm/pricing.proteus-attestation.json"
"$PROTEUS" verify-attestation "$OUT_DIR/component/pricing.component.wasm" "$OUT_DIR/component/pricing.proteus-attestation.json"

python3 - "$OUT_DIR" << 'EOF'
import json, pathlib, sys
root = pathlib.Path(sys.argv[1])
for rel in [
    "shared/pricing.proteus-attestation.json",
    "wasm/pricing.proteus-attestation.json",
    "component/pricing.proteus-attestation.json",
]:
    doc = json.loads((root / rel).read_text(encoding="utf-8"))
    assert doc["sast"]["enabled"] is True, f"sast not enabled in {rel}"
    assert doc["sast"]["violations"] == 0, f"sast violations in {rel}"
    assert doc["pco"]["proof_errors"] == 0, f"proof_errors in {rel}"
    assert doc["pco"]["forged_seals"] == 0, f"forged_seals in {rel}"
    if "wasm" in rel or "component" in rel:
        assert doc["isolation"]["imports"] == [], f"unexpected imports in {rel}"
print("  [PASS] Attestation policy checks passed (SAST=0, proof_errors=0, forged_seals=0, wasm imports=[])")
EOF

echo "=== [Stage 4/4] 5-Host E2E parity (C99 / Python ctypes / Node.js / Rust / Go) ==="

# Reference via proteus-vm
"$PROTEUS_VM" -e '
  (define (eval-order-price tier qty unit-price)
    (let ((gross (* qty unit-price)))
      (cond
        ((and (= tier 2) (>= qty 100)) (quotient (* (quotient (* gross 80) 100) 95) 100))
        ((= tier 2) (quotient (* gross 80) 100))
        ((and (= tier 1) (>= qty 100)) (quotient (* (quotient (* gross 90) 100) 95) 100))
        ((= tier 1) (quotient (* gross 90) 100))
        ((>= qty 100) (quotient (* gross 95) 100))
        (else gross))))
  (define (checksum s)
    (let ((n (string-length s)))
      (let loop ((i 0) (acc 0))
        (if (>= i n)
            (modulo acc 256)
            (loop (+ i 1) (+ acc (char->integer (string-ref s i))))))))
  (define (row k v) (display k) (display "=") (display v) (newline))
  (row "p_t2_10" (eval-order-price 2 10 1000))
  (row "p_t1_10" (eval-order-price 1 10 1000))
  (row "p_t0_10" (eval-order-price 0 10 1000))
  (row "p_t2_100" (eval-order-price 2 100 500))
  (row "p_t1_120" (eval-order-price 1 120 250))
  (row "p_t0_150" (eval-order-price 0 150 400))
  (row "cs_hdr" (checksum "proteus-hdr"))
  (row "echo_ok" "proteus-hdr")
  (row "echo_small" -5)
' > "$OUT_DIR/verify/ref.txt"

# Host 1: C99 (.so)
cat > "$OUT_DIR/verify/host.c" << 'EOF'
#include <stdint.h>
#include <stdio.h>
#include "libpricing.h"

int main(void) {
  proteus_ctx_t *ctx = pricing_ctx_create(65536, 100000);
  if (!ctx) return 1;
  printf("p_t2_10=%lld\n", (long long)pricing_eval_order_price(ctx, 2, 10, 1000));
  printf("p_t1_10=%lld\n", (long long)pricing_eval_order_price(ctx, 1, 10, 1000));
  printf("p_t0_10=%lld\n", (long long)pricing_eval_order_price(ctx, 0, 10, 1000));
  printf("p_t2_100=%lld\n", (long long)pricing_eval_order_price(ctx, 2, 100, 500));
  printf("p_t1_120=%lld\n", (long long)pricing_eval_order_price(ctx, 1, 120, 250));
  printf("p_t0_150=%lld\n", (long long)pricing_eval_order_price(ctx, 0, 150, 400));
  const uint8_t *hdr = (const uint8_t *)"proteus-hdr";
  printf("cs_hdr=%lld\n", (long long)pricing_validate_header_checksum(ctx, hdr, 11));
  uint8_t out[64];
  size_t out_len = 0;
  int32_t rc = pricing_echo_payload(ctx, hdr, 11, out, sizeof(out), &out_len);
  if (rc != 0) return 2;
  out[out_len] = '\0';
  printf("echo_ok=%s\n", (const char *)out);
  uint8_t tiny[2];
  size_t tiny_len = 0;
  printf("echo_small=%d\n", (int)pricing_echo_payload(ctx, hdr, 11, tiny, sizeof(tiny), &tiny_len));
  pricing_ctx_destroy(ctx);
  return 0;
}
EOF
gcc -std=c99 -O2 -Wall -Wextra -Werror \
  -I"$OUT_DIR/shared" "$OUT_DIR/verify/host.c" \
  -L"$OUT_DIR/shared" -Wl,-rpath,"\$ORIGIN/../shared" -lpricing \
  -o "$OUT_DIR/verify/host_c"
"$OUT_DIR/verify/host_c" > "$OUT_DIR/verify/c.txt"
diff -u "$OUT_DIR/verify/ref.txt" "$OUT_DIR/verify/c.txt"
echo "  [PASS] C99 (.so) host parity"

# Host 2: Python 3 (ctypes)
python3 - "$OUT_DIR/shared/libpricing.so" > "$OUT_DIR/verify/py.txt" << 'EOF'
import ctypes, sys
lib = ctypes.CDLL(sys.argv[1])
lib.pricing_ctx_create.argtypes = [ctypes.c_size_t, ctypes.c_uint64]
lib.pricing_ctx_create.restype = ctypes.c_void_p
lib.pricing_ctx_destroy.argtypes = [ctypes.c_void_p]
lib.pricing_eval_order_price.argtypes = [ctypes.c_void_p, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
lib.pricing_eval_order_price.restype = ctypes.c_int64
lib.pricing_validate_header_checksum.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t]
lib.pricing_validate_header_checksum.restype = ctypes.c_int64
lib.pricing_echo_payload.argtypes = [
    ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t,
    ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)
]
lib.pricing_echo_payload.restype = ctypes.c_int32

ctx = lib.pricing_ctx_create(65536, 100000)
assert ctx
print(f"p_t2_10={lib.pricing_eval_order_price(ctx, 2, 10, 1000)}")
print(f"p_t1_10={lib.pricing_eval_order_price(ctx, 1, 10, 1000)}")
print(f"p_t0_10={lib.pricing_eval_order_price(ctx, 0, 10, 1000)}")
print(f"p_t2_100={lib.pricing_eval_order_price(ctx, 2, 100, 500)}")
print(f"p_t1_120={lib.pricing_eval_order_price(ctx, 1, 120, 250)}")
print(f"p_t0_150={lib.pricing_eval_order_price(ctx, 0, 150, 400)}")
hdr = b"proteus-hdr"
print(f"cs_hdr={lib.pricing_validate_header_checksum(ctx, hdr, len(hdr))}")
out = ctypes.create_string_buffer(64)
out_len = ctypes.c_size_t(0)
rc = lib.pricing_echo_payload(ctx, hdr, len(hdr), out, 64, ctypes.byref(out_len))
assert rc == 0
print(f"echo_ok={out.raw[:out_len.value].decode('utf-8')}")
tiny = ctypes.create_string_buffer(2)
print(f"echo_small={lib.pricing_echo_payload(ctx, hdr, len(hdr), tiny, 2, ctypes.byref(out_len))}")
lib.pricing_ctx_destroy(ctx)
EOF
diff -u "$OUT_DIR/verify/ref.txt" "$OUT_DIR/verify/py.txt"
echo "  [PASS] Python 3 (ctypes) host parity"

# Host 3: Node.js (Wasm32)
node --input-type=module - "$OUT_DIR/wasm/pricing.wasm" > "$OUT_DIR/verify/node.txt" << 'EOF'
import fs from "node:fs";
import assert from "node:assert/strict";
const mod = await WebAssembly.compile(fs.readFileSync(process.argv[2]));
assert.equal(WebAssembly.Module.imports(mod).length, 0);
const inst = await WebAssembly.instantiate(mod, {});
const ex = inst.exports;
const ctx = ex.pricing_ctx_create(65536, 100000n);
console.log(`p_t2_10=${ex.pricing_eval_order_price(ctx, 2n, 10n, 1000n)}`);
console.log(`p_t1_10=${ex.pricing_eval_order_price(ctx, 1n, 10n, 1000n)}`);
console.log(`p_t0_10=${ex.pricing_eval_order_price(ctx, 0n, 10n, 1000n)}`);
console.log(`p_t2_100=${ex.pricing_eval_order_price(ctx, 2n, 100n, 500n)}`);
console.log(`p_t1_120=${ex.pricing_eval_order_price(ctx, 1n, 120n, 250n)}`);
console.log(`p_t0_150=${ex.pricing_eval_order_price(ctx, 0n, 150n, 400n)}`);
const hdr = Buffer.from("proteus-hdr", "utf8");
const pIn = ex.pricing_wasm_alloc(hdr.length);
const pOut = ex.pricing_wasm_alloc(64);
const pLen = ex.pricing_wasm_alloc(8);
new Uint8Array(ex.memory.buffer).set(hdr, pIn);
console.log(`cs_hdr=${ex.pricing_validate_header_checksum(ctx, pIn, hdr.length)}`);
assert.equal(ex.pricing_echo_payload(ctx, pIn, hdr.length, pOut, 64, pLen), 0);
const outLen = new DataView(ex.memory.buffer).getUint32(pLen, true);
console.log(`echo_ok=${Buffer.from(ex.memory.buffer, pOut, outLen).toString("utf8")}`);
console.log(`echo_small=${ex.pricing_echo_payload(ctx, pIn, hdr.length, pOut, 2, pLen)}`);
ex.pricing_ctx_destroy(ctx);
EOF
diff -u "$OUT_DIR/verify/ref.txt" "$OUT_DIR/verify/node.txt"
echo "  [PASS] Node.js (Wasm32, 0 imports) host parity"

# Host 4: Safe Rust (rustc)
rustc --crate-type=lib --edition=2021 -O -D warnings \
  "$OUT_DIR/rust/crate/src/lib.rs" -o "$OUT_DIR/verify/libpricing.rlib"
cat > "$OUT_DIR/verify/host.rs" << 'EOF'
extern crate pricing;
use pricing::{echo_payload, eval_order_price, validate_header_checksum, ProteusContext, ProteusError};
fn main() {
    let mut ctx = ProteusContext::new(100_000);
    println!("p_t2_10={}", eval_order_price(&mut ctx, 2, 10, 1000).unwrap());
    println!("p_t1_10={}", eval_order_price(&mut ctx, 1, 10, 1000).unwrap());
    println!("p_t0_10={}", eval_order_price(&mut ctx, 0, 10, 1000).unwrap());
    println!("p_t2_100={}", eval_order_price(&mut ctx, 2, 100, 500).unwrap());
    println!("p_t1_120={}", eval_order_price(&mut ctx, 1, 120, 250).unwrap());
    println!("p_t0_150={}", eval_order_price(&mut ctx, 0, 150, 400).unwrap());
    println!("cs_hdr={}", validate_header_checksum(&mut ctx, b"proteus-hdr").unwrap());
    let mut out = [0u8; 64];
    let n = echo_payload(&mut ctx, b"proteus-hdr", &mut out).unwrap();
    println!("echo_ok={}", core::str::from_utf8(&out[..n]).unwrap());
    let mut tiny = [0u8; 2];
    assert_eq!(echo_payload(&mut ctx, b"proteus-hdr", &mut tiny).unwrap_err(), ProteusError::BufferTooSmall);
    println!("echo_small=-5");
}
EOF
rustc --edition=2021 -O -D warnings \
  --extern "pricing=$OUT_DIR/verify/libpricing.rlib" \
  "$OUT_DIR/verify/host.rs" -o "$OUT_DIR/verify/host_rs"
"$OUT_DIR/verify/host_rs" > "$OUT_DIR/verify/rust.txt"
diff -u "$OUT_DIR/verify/ref.txt" "$OUT_DIR/verify/rust.txt"
echo "  [PASS] Rust (no_std, #![forbid(unsafe_code)]) host parity"

# Host 5: Zero-cgo Pure Go (CGO_ENABLED=0 go test)
cat > "$OUT_DIR/go/pkg/showcase_parity_test.go" << 'EOF'
package pricing

import (
	"errors"
	"fmt"
	"os"
	"testing"
)

func TestShowcaseParity(t *testing.T) {
	ctx := NewContextWithFuel(100000)
	var s string
	p := func(k string, v any) { s += fmt.Sprintf("%s=%v\n", k, v) }
	v, _ := EvalOrderPrice(ctx, 2, 10, 1000); p("p_t2_10", v)
	v, _ = EvalOrderPrice(ctx, 1, 10, 1000); p("p_t1_10", v)
	v, _ = EvalOrderPrice(ctx, 0, 10, 1000); p("p_t0_10", v)
	v, _ = EvalOrderPrice(ctx, 2, 100, 500); p("p_t2_100", v)
	v, _ = EvalOrderPrice(ctx, 1, 120, 250); p("p_t1_120", v)
	v, _ = EvalOrderPrice(ctx, 0, 150, 400); p("p_t0_150", v)
	v, _ = ValidateHeaderChecksum(ctx, []byte("proteus-hdr")); p("cs_hdr", v)
	buf := make([]byte, 64)
	copied, err := EchoPayload(ctx, []byte("proteus-hdr"), buf)
	if err != nil { t.Fatalf("EchoPayload: %v", err) }
	p("echo_ok", string(copied))
	tiny := make([]byte, 2)
	if _, err := EchoPayload(ctx, []byte("proteus-hdr"), tiny); errors.Is(err, ErrBufferTooSmall) {
		p("echo_small", -5)
	}
	if err := os.WriteFile(os.Getenv("SHOWCASE_GO_OUT"), []byte(s), 0o600); err != nil {
		t.Fatalf("WriteFile: %v", err)
	}
}
EOF
(
  cd "$OUT_DIR/go/pkg"
  CGO_ENABLED=0 SHOWCASE_GO_OUT="$ROOT_DIR/$OUT_DIR/verify/go.txt" go test -run TestShowcaseParity ./...
)
diff -u "$OUT_DIR/verify/ref.txt" "$OUT_DIR/verify/go.txt"
echo "  [PASS] Go (zero-cgo, CGO_ENABLED=0) host parity"

echo "PASS: Direct Cogen x Export Factory showcase complete ($OUT_DIR)"
