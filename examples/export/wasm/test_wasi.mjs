#!/usr/bin/env node
// Node.js WASI preview1 runtime check for Proteus --target=wasm-via-c (#1140)
import fs from "node:fs";
import assert from "node:assert/strict";
import { WASI } from "node:wasi";

const wasmPath = process.argv[2];
if (!wasmPath) {
  console.error("Usage: node test_wasi.mjs <path-to-libdiscount.wasm>");
  process.exit(1);
}

const wasi = new WASI({ version: "preview1" });
const bytes = fs.readFileSync(wasmPath);
const mod = await WebAssembly.compile(bytes);
const importObject =
  typeof wasi.getImportObject === "function"
    ? wasi.getImportObject()
    : { wasi_snapshot_preview1: wasi.wasiImport };
const inst = await WebAssembly.instantiate(mod, importObject);
const ex = inst.exports;

const ctx = ex.discount_ctx_create(65536, 100n);
assert.ok(ctx !== 0);
assert.equal(ex.discount_eval_discount(ctx, 2n, 1000n), 800n);
assert.equal(ex.discount_eval_discount(ctx, 1n, 500n), 450n);
assert.equal(ex.discount_eval_discount(0, 2n, 1000n), -1n);

console.log(`PASS: WASI preview1 runtime E2E (${bytes.length} bytes)`);
