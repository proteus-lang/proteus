#!/usr/bin/env node
// Browser-standard WebAssembly API E2E test for Proteus --target=wasm-via-c (#1140)
import fs from "node:fs";
import assert from "node:assert/strict";

const wasmPath = process.argv[2];
if (!wasmPath) {
  console.error("Usage: node test_wasm.mjs <path-to-libdiscount.wasm>");
  process.exit(1);
}

const bytes = fs.readFileSync(wasmPath);
const mod = await WebAssembly.compile(bytes);

// Zero external imports / zero libc dependency
const imports = WebAssembly.Module.imports(mod);
assert.equal(imports.length, 0, `expected 0 imports, got ${JSON.stringify(imports)}`);

const inst = await WebAssembly.instantiate(mod, {});
const ex = inst.exports;

assert.ok(ex.memory instanceof WebAssembly.Memory, "memory must be exported");
const ctx = ex.discount_ctx_create(65536, 1000n);
assert.ok(ctx !== 0, "discount_ctx_create must return non-null ctx");

// Scalar tests (i64 -> BigInt in JS WebAssembly API)
assert.equal(ex.discount_eval_discount(ctx, 2n, 1000n), 800n);
assert.equal(ex.discount_eval_discount(ctx, 1n, 1000n), 900n);
assert.equal(ex.discount_eval_discount(ctx, 0n, 1000n), 1000n);

// NULL ctx rejection
assert.equal(ex.discount_eval_discount(0, 2n, 1000n), -1n);

// bytes-slice checksum + bytes-out echo
const payload = Buffer.from("proteus-wasm-browser", "utf8");
const expectedSum = BigInt(payload.reduce((a, b) => a + b, 0));
const inPtr = ex.discount_wasm_alloc(payload.length);
const outPtr = ex.discount_wasm_alloc(64);
const outLenPtr = ex.discount_wasm_alloc(8);
assert.ok(inPtr > 0 && outPtr > 0 && outLenPtr > 0, "wasm_alloc must succeed");

new Uint8Array(ex.memory.buffer).set(payload, inPtr);
assert.equal(ex.discount_checksum_bytes(ctx, inPtr, payload.length), expectedSum);

const rc = ex.discount_echo_bytes(ctx, inPtr, payload.length, outPtr, 64, outLenPtr);
assert.equal(rc, 0);
const outLen = new DataView(ex.memory.buffer).getUint32(outLenPtr, true);
assert.equal(outLen, payload.length);
const echoed = Buffer.from(ex.memory.buffer, outPtr, outLen).toString("utf8");
assert.equal(echoed, "proteus-wasm-browser");

// BUFFER_TOO_SMALL (-5)
assert.equal(ex.discount_echo_bytes(ctx, inPtr, payload.length, outPtr, 4, outLenPtr), -5);
assert.equal(ex.discount_ctx_last_error(ctx), -5);

// NULL slice with len > 0 (-1)
assert.equal(ex.discount_checksum_bytes(ctx, 0, 5), -1n);

// FUEL_EXHAUSTED (-3)
const ctxFuel = ex.discount_ctx_create(4096, 1n);
assert.ok(ctxFuel !== 0);
assert.equal(ex.discount_eval_discount(ctxFuel, 2n, 1000n), 800n);
assert.equal(ex.discount_eval_discount(ctxFuel, 2n, 1000n), -3n);
assert.equal(ex.discount_ctx_last_error(ctxFuel), -3);
ex.discount_ctx_reset(ctxFuel);
assert.equal(ex.discount_eval_discount(ctxFuel, 2n, 1000n), 800n);

ex.discount_ctx_destroy(ctxFuel);
ex.discount_ctx_destroy(ctx);

console.log(`PASS: Browser WebAssembly E2E (${bytes.length} bytes, 0 imports, scalar/bytes/bounds/fuel)`);
