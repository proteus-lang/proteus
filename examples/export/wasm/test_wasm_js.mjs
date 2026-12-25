#!/usr/bin/env node
// Node.js E2E verification for Proteus --target=wasm-js and proteus-wasm-host.js (Issue #1188)
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./proteus-wasm-host.js";

const mode = process.argv[2];
const wasmPath = process.argv[3];

if (!mode || !wasmPath) {
  console.error("Usage: node test_wasm_js.mjs <basic|stdin|syscall|trap|mini_rules|host-bounds> <wasm-path>");
  process.exit(1);
}

const expectedImports = [
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
];

async function instantiateWithHost(path, hostOpts = {}) {
  const bytes = fs.readFileSync(path);
  assert.ok(WebAssembly.validate(bytes), `${path} must pass WebAssembly.validate`);
  const mod = await WebAssembly.compile(bytes);
  const imps = WebAssembly.Module.imports(mod).map((i) => `${i.module}.${i.name}`);
  assert.deepEqual(imps, expectedImports, `unexpected imports in ${path}: ${JSON.stringify(imps)}`);
  const host = createProteusHost(hostOpts);
  const inst = await WebAssembly.instantiate(mod, host.imports);
  host.setMemory(inst.exports.memory);
  return { bytes, mod, inst, host };
}

if (mode === "basic") {
  const streamed = [];
  const { bytes, inst, host } = await instantiateWithHost(wasmPath, {
    onStdout: (chunk) => streamed.push(chunk),
  });
  const res = inst.exports.proteus_main();
  assert.equal(res, 55n, `expected 55n, got ${res}`);
  const out = host.getStdout();
  assert.equal(out, "sum=55\nadd=2\nneg=-7\n", `unexpected stdout: ${JSON.stringify(out)}`);
  assert.equal(streamed.join(""), out);
  assert.equal(host.getStderr(), "");
  console.log(`  [PASS] basic wasm-js (${bytes.length} B, res=${res}, stdout=${JSON.stringify(out)})`);
} else if (mode === "stdin") {
  const { bytes, inst, host } = await instantiateWithHost(wasmPath, {
    stdin: "AZ",
  });
  const res = inst.exports.proteus_main();
  assert.equal(res, 155n, `expected 65+90=155n, got ${res}`);
  assert.equal(host.getStdout(), "A:A:Z\n", `unexpected stdout: ${JSON.stringify(host.getStdout())}`);
  console.log(`  [PASS] stdin peek/read (${bytes.length} B, res=${res}, stdout=${JSON.stringify(host.getStdout())})`);
} else if (mode === "syscall") {
  const { bytes, inst, host } = await instantiateWithHost(wasmPath);
  const res = inst.exports.proteus_main();
  assert.equal(res, 0n, `expected 0n, got ${res}`);
  assert.equal(host.getStdout(), "SYS", `unexpected syscall stdout: ${JSON.stringify(host.getStdout())}`);
  console.log(`  [PASS] syscall write+clock_gettime (${bytes.length} B, stdout=${JSON.stringify(host.getStdout())})`);
} else if (mode === "trap") {
  const { inst } = await instantiateWithHost(wasmPath);
  assert.throws(() => inst.exports.proteus_main(), WebAssembly.RuntimeError);
  console.log("  [PASS] unsupported syscall traps Fail-Closed (RuntimeError)");
} else if (mode === "mini_rules") {
  const { bytes, inst } = await instantiateWithHost(wasmPath);
  const ex = inst.exports;
  const ctx = ex.mini_rules_ctx_create(8192, 1000n);
  assert.ok(ctx !== 0);
  const cases = [
    [503n, 250n, 443n, 1n, 2n],
    [200n, 10n, 22n, 1n, 1n],
    [200n, 10n, 443n, 0n, 0n],
    [500n, 201n, 80n, 0n, 2n],
    [499n, 250n, 22n, 0n, 0n],
  ];
  for (const [s, l, p, e, exp] of cases) {
    assert.equal(ex.mini_rules_eval_rule(ctx, s, l, p, e), exp);
  }
  console.log(`  [PASS] mini_rules wasm-js (${bytes.length} B, 5/5 cases)`);
} else if (mode === "host-bounds") {
  const mem = new WebAssembly.Memory({ initial: 1 });
  const host = createProteusHost({ memory: mem, stdin: "abc", maxOutputBytes: 5 });
  const w = host.imports.env.proteus_host_write;
  const r = host.imports.env.proteus_host_read;
  const clk = host.imports.env.proteus_host_clock_ns;
  const io = host.imports.env.proteus_host_io;
  const buf = new Uint8Array(mem.buffer);
  buf.set(Buffer.from("hello!", "utf8"), 16);

  // Invalid fd / negative / OOB checks (CWE-125/787)
  assert.equal(w(3, 16, 1), -1);
  assert.equal(w(1, -1, 1), -1);
  assert.equal(w(1, 16, -1), -1);
  assert.equal(w(1, mem.buffer.byteLength - 2, 10), -1);
  assert.equal(w(1, 0, mem.buffer.byteLength + 1), -1);
  assert.equal(r(1, 0, 1), -1);
  assert.equal(r(0, -1, 1), -1);
  assert.equal(r(0, mem.buffer.byteLength, 1), -1);

  // Output cap check (CWE-400)
  assert.equal(w(1, 16, 4), 4);
  assert.equal(w(1, 16, 2), -1, "exceeding maxOutputBytes must return -1");
  assert.equal(host.getStdout(), "hell");

  // Reset & read back stdin
  host.reset("XY");
  assert.equal(host.getStdout(), "");
  assert.equal(r(0, 64, 4), 2);
  assert.equal(Buffer.from(mem.buffer, 64, 2).toString("utf8"), "XY");
  assert.equal(r(0, 64, 4), 0);

  // Monotonic clock & default io hook
  assert.equal(typeof clk(), "bigint");
  assert.ok(clk() >= 0n);
  assert.equal(io(1, 2, 3, 4), -1);

  // Virtual loopback socket contract & CWE-125/400/787 negative checks (Issue #1238)
  const vhost = createProteusHost({
    memory: mem,
    virtualNet: { requests: ["GET /health HTTP/1.1\r\nHost: localhost\r\n\r\n"], maxFds: 2, maxBufBytes: 8 },
  });
  const vio = vhost.imports.env.proteus_host_io;
  const sfd = vio(41, 2, 1, 0);
  assert.ok(sfd >= 1000);
  const saPtr = 256;
  const lenPtr = 320;
  buf.fill(0, saPtr, saPtr + 16);
  buf[saPtr] = 2;
  buf[saPtr + 2] = 0x1f; buf[saPtr + 3] = 0x90; // port 8080
  assert.equal(vio(49, sfd, saPtr, 16), 0);
  assert.equal(vio(50, sfd, 16, 0), 0);
  assert.equal(vio(51, sfd, saPtr, lenPtr), 0);
  assert.equal(new DataView(mem.buffer).getUint32(lenPtr, true), 16);
  assert.equal(new DataView(mem.buffer).getUint16(saPtr + 2, false), 8080);
  const pfd = vio(43, sfd, saPtr, lenPtr);
  assert.ok(pfd >= 1000 && pfd !== sfd);
  assert.equal(vio(41, 2, 1, 0), -24, "maxFds cap must return -EMFILE (-24)");
  assert.equal(vio(43, sfd, saPtr, lenPtr), -125, "empty queue must return -ECANCELED (-125)");
  assert.equal(vio(45, pfd, mem.buffer.byteLength - 2, 10), -14, "OOB recv must return -EFAULT (-14)");
  assert.equal(vio(45, pfd, 512, 12), 8);
  assert.equal(Buffer.from(mem.buffer, 512, 8).toString("utf8"), "GET /hea");
  buf.set(Buffer.from("123456789", "utf8"), 600);
  assert.equal(vio(44, pfd, 600, 9), -12, "exceeding maxBufBytes must return -ENOMEM (-12)");
  assert.equal(vio(44, pfd, 600, 4), 4);
  assert.equal(vio(3, pfd, 0, 0), 0);
  assert.equal(vio(3, sfd, 0, 0), 0);
  assert.equal(vio(318, 700, 16, 0), 16);
  assert.equal(vio(318, mem.buffer.byteLength, 16, 0), -14, "OOB getrandom must return -EFAULT (-14)");
  const exs = vhost.getVirtualNetExchanges();
  assert.equal(exs.length, 1);
  assert.equal(Buffer.from(exs[0].responseBytes).toString("utf8"), "1234");
  console.log("  [PASS] proteus-wasm-host.js bounds, cap, stdin, clock, io & virtualNet verified");
} else {
  console.error(`Unknown mode: ${mode}`);
  process.exit(1);
}
