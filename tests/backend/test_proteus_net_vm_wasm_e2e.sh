#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: Real proteus-net-vm.wasm (Virtual-Loopback TCP/HTTP)
# Conforms to Issue #1238 (strict 4-import whitelist, CWE-22/125/400/444/787)
# =======================================================================
set -euo pipefail

WASM_BIN="${PROTEUS_NET_VM_WASM:-build/proteus-net-vm.wasm}"
if [ ! -f "$WASM_BIN" ]; then
  echo "FAIL: $WASM_BIN not found (run 'make wasm-net-vm' first)" >&2
  exit 1
fi

node --input-type=module - "$WASM_BIN" <<'MJS'
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

const wasmPath = process.argv[2];
const bytes = fs.readFileSync(wasmPath);

assert.ok(WebAssembly.validate(bytes), `${wasmPath} failed WebAssembly.validate`);
const mod = await WebAssembly.compile(bytes);
const allowed = new Set([
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
]);
const imps = WebAssembly.Module.imports(mod).map((i) => `${i.module}.${i.name}`);
for (const imp of imps) {
  assert.ok(allowed.has(imp), `Disallowed import detected: ${imp}`);
}
assert.ok(bytes.length < 10 * 1024 * 1024, `proteus-net-vm.wasm exceeds 10 MiB cap: ${bytes.length}`);
console.log(`  [PASS] validate & 4-import whitelist (${bytes.length.toLocaleString()} B, imports=[${imps.join(", ")}])`);

async function runNet(stdin, requests, opts = {}) {
  const host = createProteusHost({
    stdin,
    maxOutputBytes: 256 * 1024,
    virtualNet: { requests, ...opts },
  });
  const inst = await WebAssembly.instantiate(mod, host.imports);
  host.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  const td = new TextDecoder("utf-8", { fatal: false });
  const exchanges = host.getVirtualNetExchanges().map((e) => ({
    id: e.id,
    req: td.decode(e.requestBytes),
    res: td.decode(e.responseBytes),
    resBytes: e.responseBytes,
  }));
  return { rc, out: host.getStdout(), err: host.getStderr(), exchanges };
}

const minimalHttpSrc = fs.readFileSync("examples/http/minimal_http_server.scm", "utf8");

// Group 1: Unmodified examples/http/minimal_http_server.scm (health, root, json, 404, 400)
{
  const reqs = [
    "GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n",
    "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n",
    "GET /json HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n",
    "GET /missing HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n",
    "BROKEN_REQUEST\r\n\r\n",
  ];
  const r = await runNet(`#!fuel=500000\n#!net-port=8080\n#!net-max-conns=${reqs.length}\n${minimalHttpSrc}`, reqs);
  assert.equal(r.rc, 0, `minimal_http_server failed: rc=${r.rc} out=${r.out} err=${r.err}`);
  assert.equal(r.exchanges.length, reqs.length, `expected ${reqs.length} exchanges, got ${r.exchanges.length}`);

  assert.ok(r.exchanges[0].res.startsWith("HTTP/1.1 200 OK"), r.exchanges[0].res);
  assert.ok(r.exchanges[0].res.endsWith("\r\n\r\nOK\n"), r.exchanges[0].res);

  assert.ok(r.exchanges[1].res.startsWith("HTTP/1.1 200 OK"), r.exchanges[1].res);
  assert.ok(r.exchanges[1].res.includes("Hello from Proteus HTTP/1.1 Server!\n"), r.exchanges[1].res);

  assert.ok(r.exchanges[2].res.startsWith("HTTP/1.1 200 OK"), r.exchanges[2].res);
  assert.ok(r.exchanges[2].res.includes("application/json"), r.exchanges[2].res);
  const bodyIdx = r.exchanges[2].res.indexOf("\r\n\r\n");
  assert.ok(bodyIdx > 0);
  const jsonObj = JSON.parse(r.exchanges[2].res.slice(bodyIdx + 4));
  assert.equal(jsonObj.status, "ok");
  assert.equal(jsonObj.server, "proteus-m1");
  assert.equal(typeof jsonObj.nonce, "number");

  assert.ok(r.exchanges[3].res.startsWith("HTTP/1.1 404 Not Found"), r.exchanges[3].res);
  assert.ok(r.exchanges[4].res.startsWith("HTTP/1.1 400 Bad Request"), r.exchanges[4].res);
}
console.log("  [PASS] Group 1: unmodified minimal_http_server.scm (/health, /, /json, 404, 400)");

// Group 2: Keep-Alive multiple requests on a single virtual connection
{
  const kaStream =
    "GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n" +
    "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n";
  const r = await runNet(`#!fuel=500000\n#!net-port=8080\n#!net-max-conns=1\n${minimalHttpSrc}`, [kaStream]);
  assert.equal(r.rc, 0, `keep-alive failed: rc=${r.rc} out=${r.out}`);
  assert.equal(r.exchanges.length, 1);
  const count200 = (r.exchanges[0].res.match(/HTTP\/1\.1 200 OK/g) || []).length;
  assert.equal(count200, 2, `expected 2 Keep-Alive responses, got ${count200}: ${r.exchanges[0].res}`);
}
console.log("  [PASS] Group 2: HTTP/1.1 Keep-Alive (2 requests on 1 virtual socket)");

// Group 3: TCP Echo Server via tcp-serve-seq (raw TCP payload)
{
  const echoSrc = `
    (import (scheme base) (proteus net tcp))
    (tcp-serve-seq "9000"
      (lambda (peer)
        (let loop ()
          (let ((chunk (tcp-recv peer 4096)))
            (if (and chunk (> (bytevector-length chunk) 0))
                (begin
                  (tcp-send-all peer chunk)
                  (loop))))))
      1)
  `;
  const r = await runNet(`#!fuel=200000\n${echoSrc}`, ["PING-PROTEUS-TCP\n"]);
  assert.equal(r.rc, 0, `tcp echo failed: rc=${r.rc} out=${r.out}`);
  assert.equal(r.exchanges.length, 1);
  assert.equal(r.exchanges[0].res, "PING-PROTEUS-TCP\n");
}
console.log("  [PASS] Group 3: TCP Echo Server (tcp-serve-seq raw payload)");

// Group 4: CWE-22 static file rejection (http-static-handler returns 404/403 inside Wasm)
{
  const staticSrc = `
    (import (scheme base) (proteus net http))
    (http-serve-seq "8080" (http-static-handler "/etc") 1)
  `;
  const r = await runNet(`#!fuel=200000\n${staticSrc}`, [
    "GET /passwd HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n",
  ]);
  assert.equal(r.rc, 0, `static handler failed: rc=${r.rc} out=${r.out}`);
  assert.ok(
    r.exchanges[0].res.startsWith("HTTP/1.1 404") ||
    r.exchanges[0].res.startsWith("HTTP/1.1 403") ||
    r.exchanges[0].res.startsWith("HTTP/1.1 400"),
    `expected 404/403/400 for static file access, got: ${r.exchanges[0].res}`
  );
}
console.log("  [PASS] Group 4: CWE-22 static file handler blocked safely");

// Group 5: CWE-400 empty queue clean exit & fuel limit enforcement
{
  const rEmpty = await runNet(`#!fuel=200000\n#!net-port=8080\n#!net-max-conns=5\n${minimalHttpSrc}`, [
    "GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n",
  ]);
  // Accept returns -125 -> socket-accept raises, clean exit without spinning
  assert.ok(rEmpty.exchanges.length === 1, `expected 1 exchange before clean stop, got ${rEmpty.exchanges.length}`);

  const spinSrc = `(import (scheme base)) (let loop ((i 0)) (loop (+ i 1)))`;
  const rFuel = await runNet(`#!fuel=200\n${spinSrc}`, []);
  assert.equal(rFuel.rc, -1, "fuel-exhausted loop must return -1");
  assert.ok(rFuel.out.includes("Error:"), rFuel.out);
}
console.log("  [PASS] Group 5: queue drain clean stop & CWE-400 fuel limit");
MJS

echo "PASS: test_proteus_net_vm_wasm_e2e completed"
