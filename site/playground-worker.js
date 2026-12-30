import { createProteusHost } from "./proteus-wasm-host.js";

const moduleCache = new Map();
const importListCache = new Map();
const exportListCache = new Map();

function emitProgress(id, stage, extra) {
  self.postMessage({ id, type: "progress", stage, ...(extra || {}) });
}

async function getModuleInfo(url, progressCtx) {
  if (moduleCache.has(url)) {
    return {
      mod: moduleCache.get(url),
      imports: importListCache.get(url),
      exports: exportListCache.get(url),
    };
  }
  if (progressCtx) {
    emitProgress(progressCtx.id, "downloading", {
      asset: progressCtx.asset || url,
      bytes: progressCtx.bytes || 0,
      cached: false,
    });
  }
  const resp = await fetch(url);
  if (!resp.ok) {
    throw new Error(`Failed to fetch ${url}: HTTP ${resp.status}`);
  }
  const buf = await resp.arrayBuffer();
  const bytes = new Uint8Array(buf);
  if (!WebAssembly.validate(bytes)) {
    throw new Error(`WebAssembly validation failed for ${url}`);
  }
  if (progressCtx) {
    emitProgress(progressCtx.id, "compiling", {
      asset: progressCtx.asset || url,
      bytes: bytes.byteLength,
    });
  }
  const mod = await WebAssembly.compile(bytes);
  const imps = WebAssembly.Module.imports(mod).map((i) => ({
    module: i.module,
    name: i.name,
    kind: i.kind,
  }));
  const exps = WebAssembly.Module.exports(mod).map((e) => ({
    name: e.name,
    kind: e.kind,
  }));
  moduleCache.set(url, mod);
  importListCache.set(url, imps);
  exportListCache.set(url, exps);
  return { mod, imports: imps, exports: exps, byteLength: bytes.byteLength };
}

function parseRuleArgs(inputText) {
  const nums = (inputText || "").trim().match(/-?\d+/g);
  if (!nums || nums.length < 4) {
    throw new Error("Expected 4 integers: <status> <latency> <port> <is_external>");
  }
  return nums.slice(0, 4).map((s) => parseInt(s, 10));
}

function verdictLabel(code) {
  if (code === 0) return "ALLOW";
  if (code === 1) return "DROP";
  if (code === 2) return "ALERT";
  return "VALUE";
}

function parseDiscountInput(inputText) {
  const text = (inputText || "").trim();
  const tierMatch = text.match(/\btier\s*=\s*(-?\d+)/i);
  const amtMatch = text.match(/\bamount\s*=\s*(-?\d+)/i);
  const payMatch = text.match(/\bpayload\s*=\s*(\S+)/i);
  const tier = tierMatch ? parseInt(tierMatch[1], 10) : 2;
  const amount = amtMatch ? parseInt(amtMatch[1], 10) : 1000;
  const payload = payMatch ? payMatch[1] : "proteus-wasm";
  return { tier, amount, payload };
}

async function runSchemePreset(msg, presetMeta) {
  const url = `./${presetMeta.wasm}`;
  const info = await getModuleInfo(url, { id: msg.id, asset: "proteus-vm.wasm", bytes: presetMeta.wasmBytes });
  emitProgress(msg.id, "running", { asset: "proteus-vm.wasm" });
  const fuel = Number.isFinite(msg.fuelLimit) && msg.fuelLimit >= 0 ? Math.floor(msg.fuelLimit) : 100000;
  const stdin = `#!fuel=${fuel}\n${msg.source || ""}`;
  const host = createProteusHost({ stdin, maxOutputBytes: 256 * 1024 });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(info.mod, host.imports);
  host.setMemory(inst.exports.memory);
  const rawExit = inst.exports.proteus_main();
  const elapsedMs = Math.round((performance.now() - t0) * 100) / 100;

  const fullOut = host.getStdout();
  const sepIdx = fullOut.indexOf("\x1f");
  const userOut = sepIdx >= 0 ? fullOut.slice(0, sepIdx) : fullOut;
  const tailVal = sepIdx >= 0 ? fullOut.slice(sepIdx + 1) : String(rawExit);
  const isError = Number(rawExit) === -1 && tailVal.startsWith("Error:");

  return {
    id: msg.id,
    ok: !isError,
    stdout: userOut,
    stderr: host.getStderr(),
    result: isError ? "" : (tailVal || String(rawExit)),
    elapsedMs,
    wasmBytes: presetMeta.wasmBytes,
    imports: info.imports,
    exports: info.exports,
    engineKind: "wasm-js",
    mode: "proteus-vm.wasm (:wasm-js)",
    error: isError ? tailVal : "",
  };
}

async function runMiniRulesPreset(msg, presetMeta) {
  const [status, latency, port, isExt] = parseRuleArgs(msg.input);
  const src = (msg.source || "").trim();
  const canonical = (presetMeta.canonicalSource || "").trim();

  if (msg.compiledWasmBase64 && Array.isArray(msg.compiledFields)) {
    const info = await getLiveCogenModuleInfo(msg.compiledWasmBase64);
    emitProgress(msg.id, "running", { asset: "live-cogen.wasm" });
    const argMap = extractRuleArgMap(msg.input);
    const argBigs = bindRuleFieldArgs(msg.compiledFields, argMap);
    const host = createProteusHost({ maxOutputBytes: 64 * 1024 });
    const t0 = performance.now();
    const inst = await WebAssembly.instantiate(info.mod, host.imports);
    host.setMemory(inst.exports.memory);
    const ex = inst.exports;
    const fuel = Number.isFinite(msg.fuelLimit) && msg.fuelLimit > 0 ? BigInt(Math.floor(msg.fuelLimit)) : 1000n;
    const ctx = ex.mini_rules_ctx_create(8192, fuel);
    if (!ctx) {
      throw new Error("mini_rules_ctx_create returned NULL");
    }
    const resBig = ex.mini_rules_eval_rule(ctx, ...argBigs);
    const elapsedMs = round2(performance.now() - t0);
    const code = Number(resBig);
    return {
      id: msg.id,
      ok: code >= 0,
      stdout: [
        `Input: status=${status} latency=${latency} port=${port} is_external=${isExt}`,
        `Verdict: ${code} (${verdictLabel(code)})`,
        `Engine: Cached live-cogen.wasm (Direct Cogen -> ${info.byteLength} B Wasm32)`,
        `Specialized fields: ${msg.compiledFields.length > 0 ? msg.compiledFields.join(", ") : "(none — constant folded)"}`,
      ].join("\n") + "\n",
      stderr: host.getStderr(),
      result: `${code} (${verdictLabel(code)})`,
      elapsedMs,
      wasmBytes: info.byteLength,
      imports: info.imports,
      exports: info.exports,
      engineKind: "compiled",
      verdict: { code, label: verdictLabel(code) },
      mode: "live-cogen.wasm (Live Direct Cogen)",
      error: code < 0 ? `Context error code: ${code}` : "",
    };
  }

  if (src === canonical) {
    const url = `./${presetMeta.wasm}`;
    const info = await getModuleInfo(url, { id: msg.id, asset: "mini_rules.wasm", bytes: presetMeta.wasmBytes });
    emitProgress(msg.id, "running", { asset: "mini_rules.wasm" });
    const host = createProteusHost({ maxOutputBytes: 64 * 1024 });
    const t0 = performance.now();
    const inst = await WebAssembly.instantiate(info.mod, host.imports);
    host.setMemory(inst.exports.memory);
    const ex = inst.exports;
    const fuel = Number.isFinite(msg.fuelLimit) && msg.fuelLimit > 0 ? BigInt(Math.floor(msg.fuelLimit)) : 1000n;
    const ctx = ex.mini_rules_ctx_create(8192, fuel);
    if (!ctx) {
      throw new Error("mini_rules_ctx_create returned NULL");
    }
    const resBig = ex.mini_rules_eval_rule(ctx, BigInt(status), BigInt(latency), BigInt(port), BigInt(isExt));
    const elapsedMs = Math.round((performance.now() - t0) * 100) / 100;
    const code = Number(resBig);
    return {
      id: msg.id,
      ok: code >= 0,
      stdout: `Input: status=${status} latency=${latency} port=${port} is_external=${isExt}\nVerdict: ${code} (${verdictLabel(code)})\nEngine: Futamura-specialized mini_rules.wasm (Tower Collapse)\n`,
      stderr: host.getStderr(),
      result: `${code} (${verdictLabel(code)})`,
      elapsedMs,
      wasmBytes: presetMeta.wasmBytes,
      imports: info.imports,
      exports: info.exports,
      engineKind: "specialized",
      verdict: { code, label: verdictLabel(code) },
      mode: "mini_rules.wasm (Futamura Specialized)",
      error: code < 0 ? `Context error code: ${code}` : "",
    };
  }

  const url = `./${presetMeta.runnerWasm}`;
  const info = await getModuleInfo(url, { id: msg.id, asset: "rules_eval.wasm", bytes: presetMeta.runnerWasmBytes });
  emitProgress(msg.id, "running", { asset: "rules_eval.wasm" });
  const stdin = `${status} ${latency} ${port} ${isExt}\n${src}`;
  const host = createProteusHost({ stdin, maxOutputBytes: 64 * 1024 });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(info.mod, host.imports);
  host.setMemory(inst.exports.memory);
  const resBig = inst.exports.proteus_main();
  const elapsedMs = Math.round((performance.now() - t0) * 100) / 100;
  const out = host.getStdout();
  const isError = out.startsWith("Error:");
  const code = Number(resBig);
  return {
    id: msg.id,
    ok: !isError,
    stdout: isError
      ? ""
      : `Input: status=${status} latency=${latency} port=${port} is_external=${isExt}\nVerdict: ${code} (${verdictLabel(code)})\nEngine: Edited rule evaluated in rules_eval.wasm\n`,
    stderr: host.getStderr(),
    result: isError ? "" : `${code} (${verdictLabel(code)})`,
    elapsedMs,
    wasmBytes: presetMeta.runnerWasmBytes,
    imports: info.imports,
    exports: info.exports,
    engineKind: "live",
    verdict: isError ? null : { code, label: verdictLabel(code) },
    mode: "rules_eval.wasm (Live PEG Rule)",
    error: isError ? out : "",
  };
}

function parseHttpResponseText(raw) {
  const sep = raw.indexOf("\r\n\r\n");
  if (sep < 0) {
    return { statusLine: "", statusCode: 0, headers: [], body: raw };
  }
  const head = raw.slice(0, sep);
  const body = raw.slice(sep + 4);
  const lines = head.split("\r\n");
  const statusLine = lines[0] || "";
  const m = statusLine.match(/^HTTP\/\d\.\d\s+(\d{3})\b/);
  const statusCode = m ? parseInt(m[1], 10) : 0;
  const headers = [];
  for (let i = 1; i < lines.length; i += 1) {
    const col = lines[i].indexOf(":");
    if (col > 0) {
      headers.push({ name: lines[i].slice(0, col).trim(), value: lines[i].slice(col + 1).trim() });
    }
  }
  return { statusLine, statusCode, headers, body };
}

function buildNetRequests(msg) {
  const proto = msg.netProto === "raw" ? "raw" : "http";
  if (proto === "raw") {
    const raw = typeof msg.netBody === "string" && msg.netBody.length > 0
      ? msg.netBody
      : "PING-PROTEUS-TCP\n";
    return { proto, requests: [raw] };
  }
  const method = (msg.netMethod || "GET").toUpperCase();
  const path = (msg.netPath || "/json").trim() || "/";
  const body = typeof msg.netBody === "string" ? msg.netBody : "";
  const extraHdrs = typeof msg.netHeaders === "string" ? msg.netHeaders.trim() : "";
  if (msg.netRawOverride && typeof msg.netRawOverride === "string") {
    return { proto: "http", requests: [msg.netRawOverride] };
  }
  const enc = new TextEncoder();
  const bodyBytes = enc.encode(body);
  const lines = [`${method} ${path} HTTP/1.1`, "Host: localhost"];
  if (extraHdrs) {
    for (const line of extraHdrs.split(/\r?\n/)) {
      if (line.trim()) lines.push(line.trim());
    }
  }
  if (bodyBytes.byteLength > 0 && !/content-length\s*:/i.test(extraHdrs)) {
    lines.push(`Content-Length: ${bodyBytes.byteLength}`);
  }
  if (!/connection\s*:/i.test(extraHdrs)) {
    lines.push("Connection: close");
  }
  const reqStr = `${lines.join("\r\n")}\r\n\r\n${body}`;
  return { proto: "http", requests: [reqStr] };
}

function findHeaderBodySplitBytes(bytes) {
  for (let i = 0; i <= bytes.byteLength - 4; i += 1) {
    if (bytes[i] === 13 && bytes[i + 1] === 10 && bytes[i + 2] === 13 && bytes[i + 3] === 10) {
      return i + 4;
    }
  }
  return -1;
}

async function runNetPreset(msg, presetMeta) {
  const url = `./${presetMeta.wasm}`;
  const info = await getModuleInfo(url, { id: msg.id, asset: "proteus-net-vm.wasm", bytes: presetMeta.wasmBytes });
  emitProgress(msg.id, "running", { asset: "proteus-net-vm.wasm" });
  const fuel = Number.isFinite(msg.fuelLimit) && msg.fuelLimit >= 0 ? Math.floor(msg.fuelLimit) : 500000;
  const { proto, requests } = buildNetRequests(msg);
  const maxConns = Math.max(1, requests.length);
  const stdin = `#!fuel=${fuel}\n#!net-port=8080\n#!net-max-conns=${maxConns}\n${msg.source || ""}`;
  const host = createProteusHost({
    stdin,
    maxOutputBytes: 256 * 1024,
    virtualNet: { requests, maxFds: 64, maxBufBytes: 65536, maxRequests: 16 },
  });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(info.mod, host.imports);
  host.setMemory(inst.exports.memory);
  const rawExit = inst.exports.proteus_main();
  const elapsedMs = Math.round((performance.now() - t0) * 100) / 100;

  const fullOut = host.getStdout();
  const sepIdx = fullOut.indexOf("\x1f");
  const userOut = sepIdx >= 0 ? fullOut.slice(0, sepIdx) : fullOut;
  const tailVal = sepIdx >= 0 ? fullOut.slice(sepIdx + 1) : String(rawExit);
  const isError = Number(rawExit) === -1 && tailVal.startsWith("Error:");

  const td = new TextDecoder("utf-8", { fatal: false });
  const exchanges = host.getVirtualNetExchanges().map((ex) => {
    const reqText = td.decode(ex.requestBytes);
    const resText = td.decode(ex.responseBytes);
    const splitAt = proto === "http" ? findHeaderBodySplitBytes(ex.responseBytes) : -1;
    const bodyBytes = splitAt >= 0 ? ex.responseBytes.subarray(splitAt) : ex.responseBytes;
    return {
      id: ex.id,
      reqText,
      resText,
      resBytes: ex.responseBytes,
      bodyBytes,
      parsed: proto === "http" ? parseHttpResponseText(resText) : null,
    };
  });

  const summaryResult = isError
    ? ""
    : (exchanges.length > 0
      ? (proto === "http" && exchanges[0].parsed && exchanges[0].parsed.statusLine
        ? exchanges[0].parsed.statusLine
        : `${exchanges[0].resText.length} bytes echoed`)
      : (tailVal || String(rawExit)));

  return {
    id: msg.id,
    ok: !isError,
    stdout: userOut,
    stderr: host.getStderr(),
    result: summaryResult,
    elapsedMs,
    wasmBytes: presetMeta.wasmBytes,
    imports: info.imports,
    exports: info.exports,
    engineKind: "net-vm",
    mode: "proteus-net-vm.wasm (Virtual Loopback)",
    netProto: proto,
    isRawOverride: Boolean(msg.netRawOverride),
    exchanges,
    error: isError ? tailVal : "",
  };
}

async function runDiscountPreset(msg, presetMeta) {
  const { tier, amount, payload } = parseDiscountInput(msg.input);
  const url = `./${presetMeta.wasm}`;
  const info = await getModuleInfo(url, { id: msg.id, asset: "discount_rules.wasm", bytes: presetMeta.wasmBytes });
  emitProgress(msg.id, "running", { asset: "discount_rules.wasm" });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(info.mod, {});
  const ex = inst.exports;
  const fuel = Number.isFinite(msg.fuelLimit) && msg.fuelLimit > 0 ? BigInt(Math.floor(msg.fuelLimit)) : 1000n;
  const ctx = ex.discount_ctx_create(8192, fuel);
  if (!ctx) {
    throw new Error("discount_ctx_create returned NULL");
  }
  const discounted = ex.discount_eval_discount(ctx, BigInt(tier), BigInt(amount));
  const enc = new TextEncoder().encode(payload);
  const inPtr = ex.discount_wasm_alloc(enc.length);
  const outPtr = ex.discount_wasm_alloc(Math.max(64, enc.length));
  const outLenPtr = ex.discount_wasm_alloc(8);
  new Uint8Array(ex.memory.buffer).set(enc, inPtr);
  const csum = ex.discount_checksum_bytes(ctx, inPtr, enc.length);
  const echoRc = ex.discount_echo_bytes(ctx, inPtr, enc.length, outPtr, Math.max(64, enc.length), outLenPtr);
  const outLen = new DataView(ex.memory.buffer).getUint32(outLenPtr, true);
  const echoed = new TextDecoder().decode(new Uint8Array(ex.memory.buffer, outPtr, outLen));

  // Boundary checks (NULL ctx -> -1, BUFFER_TOO_SMALL -> -5, FUEL_EXHAUSTED -> -3)
  const nullRc = ex.discount_eval_discount(0, 2n, 1000n);
  const smallRc = ex.discount_echo_bytes(ctx, inPtr, enc.length, outPtr, Math.max(0, enc.length - 1), outLenPtr);
  const fuelCtx = ex.discount_ctx_create(4096, 1n);
  ex.discount_eval_discount(fuelCtx, 2n, 1000n);
  const fuelRc = ex.discount_eval_discount(fuelCtx, 2n, 1000n);
  const elapsedMs = Math.round((performance.now() - t0) * 100) / 100;

  const lines = [
    `eval_discount(tier=${tier}, amount=${amount}) = ${discounted}`,
    `checksum_bytes("${payload}") = ${csum}`,
    `echo_bytes rc=${echoRc}, echoed="${echoed}"`,
    `boundary NULL ctx = ${nullRc} (expected -1)`,
    `boundary BUFFER_TOO_SMALL = ${smallRc} (expected -5)`,
    `boundary FUEL_EXHAUSTED = ${fuelRc} (expected -3)`,
    `imports = 0 (standalone zero-import Wasm32)`,
  ];

  return {
    id: msg.id,
    ok: true,
    stdout: lines.join("\n") + "\n",
    stderr: "",
    result: String(discounted),
    elapsedMs,
    wasmBytes: presetMeta.wasmBytes,
    imports: info.imports,
    exports: info.exports,
    engineKind: "zero-import",
    checks: [
      { id: "null_ctx", label: "NULL ctx", actual: Number(nullRc), expected: -1, pass: Number(nullRc) === -1 },
      { id: "buf_small", label: "BUFFER_TOO_SMALL", actual: Number(smallRc), expected: -5, pass: Number(smallRc) === -5 },
      { id: "fuel_exhausted", label: "FUEL_EXHAUSTED", actual: Number(fuelRc), expected: -3, pass: Number(fuelRc) === -3 },
      { id: "zero_imports", label: "Wasm Imports", actual: info.imports.length, expected: 0, pass: info.imports.length === 0 },
    ],
    mode: "discount_rules.wasm (0-import C ABI)",
    error: "",
  };
}

function base64ToBytes(b64) {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    bytes[i] = bin.charCodeAt(i);
  }
  return bytes;
}

function round2(n) {
  return Math.round(n * 100) / 100;
}

const ALLOWED_LIVE_IMPORTS = new Set([
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
]);
const ALLOWED_CODEGEN_TARGETS = new Set(["x86-64", "aarch64", "c", "scheme", "scheme-high", "scheme-lib"]);
const RULE_FIELD_WHITELIST = ["status", "latency", "port", "is_external"];
const LIVE_COGEN_CACHE_MAX = 4;
const liveCogenModuleCache = new Map();

function verifyLiveImports(imports) {
  for (let i = 0; i < imports.length; i += 1) {
    const imp = imports[i];
    const key = `${imp.module}.${imp.name}`;
    if (imp.kind !== "function" || !ALLOWED_LIVE_IMPORTS.has(key)) {
      throw new Error(`Disallowed import in live-compiled Wasm: ${key} (${imp.kind})`);
    }
  }
}

async function getLiveCogenModuleInfo(wasmBase64) {
  if (typeof wasmBase64 !== "string" || wasmBase64.length === 0) {
    throw new Error("Empty live-compiled Wasm payload");
  }
  const cached = liveCogenModuleCache.get(wasmBase64);
  if (cached) {
    return cached;
  }
  const wasmBytes = base64ToBytes(wasmBase64);
  if (!WebAssembly.validate(wasmBytes)) {
    throw new Error("Generated Wasm32 binary failed WebAssembly.validate");
  }
  const mod = await WebAssembly.compile(wasmBytes);
  const imports = WebAssembly.Module.imports(mod).map((i) => ({
    module: i.module,
    name: i.name,
    kind: i.kind,
  }));
  verifyLiveImports(imports);
  const exports = WebAssembly.Module.exports(mod).map((e) => ({
    name: e.name,
    kind: e.kind,
  }));
  const info = { mod, byteLength: wasmBytes.byteLength, imports, exports };
  if (liveCogenModuleCache.size >= LIVE_COGEN_CACHE_MAX) {
    const oldestKey = liveCogenModuleCache.keys().next().value;
    if (oldestKey !== undefined) {
      liveCogenModuleCache.delete(oldestKey);
    }
  }
  liveCogenModuleCache.set(wasmBase64, info);
  return info;
}

function bindRuleFieldArgs(fieldsList, argMap) {
  if (!Array.isArray(fieldsList)) {
    throw new Error("Invalid specialized rule fields list");
  }
  return fieldsList.map((f) => {
    if (!RULE_FIELD_WHITELIST.includes(f)) {
      throw new Error(`Unknown specialized rule field: ${String(f)}`);
    }
    return argMap[f];
  });
}

function extractRuleArgMap(inputText) {
  const [status, latency, port, isExt] = parseRuleArgs(inputText);
  return {
    status: BigInt(status),
    latency: BigInt(latency),
    port: BigInt(port),
    is_external: BigInt(isExt),
    nums: [status, latency, port, isExt],
  };
}

async function compileAndRun(msg, manifest) {
  const compilerMeta = manifest.compiler;
  if (!compilerMeta || !compilerMeta.wasm) {
    throw new Error("proteus-compiler.wasm is not configured in manifest.json");
  }
  if (msg.preset !== "scheme" && msg.preset !== "mini_rules") {
    throw new Error(`Live compilation is not supported for preset: ${msg.preset}`);
  }
  const mode = msg.preset === "mini_rules" ? "cogen" : "scheme";
  const dce = msg.dce === true;
  const dceHdr = dce ? "#!dce=1\n" : "";
  const compInfo = await getModuleInfo(`./${compilerMeta.wasm}`, {
    id: msg.id,
    asset: "proteus-compiler.wasm",
    bytes: compilerMeta.wasmBytes,
  });
  emitProgress(msg.id, "running", { asset: "proteus-compiler.wasm", bytes: compilerMeta.wasmBytes });
  const stdin = `${dceHdr}#!mode=${mode}\n${msg.source || ""}`;
  const compHost = createProteusHost({ stdin, maxOutputBytes: 4 * 1024 * 1024 });

  const tComp0 = performance.now();
  const compInst = await WebAssembly.instantiate(compInfo.mod, compHost.imports);
  compHost.setMemory(compInst.exports.memory);
  const compRc = Number(compInst.exports.proteus_main());
  const compileMs = round2(performance.now() - tComp0);

  const rawOut = compHost.getStdout();
  if (compRc !== 0 || !rawOut.startsWith("OK\n")) {
    const sepIdx = rawOut.indexOf("\x1f");
    const errMsg = sepIdx >= 0 ? rawOut.slice(sepIdx + 1) : (rawOut || compHost.getStderr() || "Compilation failed");
    return {
      id: msg.id,
      ok: false,
      type: "compile",
      mode,
      dce,
      engineKind: "compiled",
      compileMs,
      runMs: 0,
      elapsedMs: compileMs,
      wasmBytes: 0,
      imports: [],
      exports: [],
      stdout: "",
      stderr: compHost.getStderr(),
      result: "",
      error: errMsg,
    };
  }

  const parts = rawOut.slice(3).split("\x1f");
  if (parts.length !== 5) {
    throw new Error(`Malformed compiler output protocol (expected 5 fields, got ${parts.length})`);
  }
  const [wasmBase64, wat, lir, residual, fieldsStr] = parts;
  const fieldsList = fieldsStr.trim() ? fieldsStr.trim().split(/\s+/) : [];
  let userMod;
  let wasmByteLength;
  let imports;
  let exports;

  if (mode === "cogen") {
    const info = await getLiveCogenModuleInfo(wasmBase64);
    userMod = info.mod;
    wasmByteLength = info.byteLength;
    imports = info.imports;
    exports = info.exports;
  } else {
    const wasmBytes = base64ToBytes(wasmBase64);
    if (!WebAssembly.validate(wasmBytes)) {
      throw new Error("Generated Wasm32 binary failed WebAssembly.validate");
    }
    userMod = await WebAssembly.compile(wasmBytes);
    wasmByteLength = wasmBytes.byteLength;
    imports = WebAssembly.Module.imports(userMod).map((i) => ({
      module: i.module,
      name: i.name,
      kind: i.kind,
    }));
    verifyLiveImports(imports);
    exports = WebAssembly.Module.exports(userMod).map((e) => ({
      name: e.name,
      kind: e.kind,
    }));
  }

  const readyPayload = {
    id: msg.id,
    type: "compile-ready",
    mode: `${mode === "cogen"
      ? "proteus-compiler.wasm (Live Direct Cogen)"
      : "proteus-compiler.wasm (Live Scheme -> Wasm32)"}${dce ? " [DCE]" : ""}`,
    dce,
    engineKind: "compiled",
    compileMs,
    wasmBytes: wasmByteLength,
    wasmBase64,
    wat,
    lir,
    residual,
    fields: fieldsList,
    imports,
    exports,
  };
  self.postMessage(readyPayload);

  const fuel = Number.isFinite(msg.fuelLimit) && msg.fuelLimit > 0 ? BigInt(Math.floor(msg.fuelLimit)) : 10000n;
  let stdout = "";
  let stderr = "";
  let result = "";
  let verdict = null;
  let runMs = 0;
  let runError = "";
  let userHost = null;
  const tRun0 = performance.now();

  try {
    if (mode === "cogen") {
      const argMap = extractRuleArgMap(msg.input);
      const [status, latency, port, isExt] = argMap.nums;
      const argBigs = bindRuleFieldArgs(fieldsList, argMap);
      userHost = createProteusHost({ maxOutputBytes: 64 * 1024 });
      const userInst = await WebAssembly.instantiate(userMod, userHost.imports);
      userHost.setMemory(userInst.exports.memory);
      const ex = userInst.exports;
      const ctx = ex.mini_rules_ctx_create(8192, fuel);
      if (!ctx) {
        throw new Error("mini_rules_ctx_create returned NULL");
      }
      const resBig = ex.mini_rules_eval_rule(ctx, ...argBigs);
      runMs = round2(performance.now() - tRun0);
      const code = Number(resBig);
      verdict = { code, label: verdictLabel(code) };
      stdout = [
        `Compiled live via proteus-compiler.wasm (Direct Cogen -> ${wasmByteLength} B Wasm32)`,
        `Specialized fields: ${fieldsList.length > 0 ? fieldsList.join(", ") : "(none — constant folded)"}`,
        `Input: status=${status} latency=${latency} port=${port} is_external=${isExt}`,
        `Verdict: ${code} (${verdictLabel(code)})`,
      ].join("\n") + "\n";
      stderr = userHost.getStderr();
      result = `${code} (${verdictLabel(code)})`;
    } else {
      const hasEntry = exports.some((e) => e.name === "scheme_entry" && e.kind === "function");
      const hasMain = exports.some((e) => e.name === "proteus_main" && e.kind === "function");
      if (hasEntry || hasMain) {
        userHost = createProteusHost({ maxOutputBytes: 256 * 1024 });
        const importObj = imports.length > 0 ? userHost.imports : {};
        const userInst = await WebAssembly.instantiate(userMod, importObj);
        if (userInst.exports.memory) {
          userHost.setMemory(userInst.exports.memory);
        }
        const rawVal = hasEntry
          ? userInst.exports.scheme_entry()
          : userInst.exports.proteus_main();
        stdout = userHost.getStdout();
        if (hasEntry) {
          const v = BigInt(rawVal);
          if ((v & 3n) === 0n) {
            result = (v >> 2n).toString();
          } else if (v === 111n) {
            result = "#t";
          } else if (v === 47n) {
            result = "#f";
          } else if (v === 63n) {
            result = "()";
          } else if (v === 31n || v === 15n) {
            result = "(void)";
          } else if ((v & 255n) === 14n) {
            const code = Number(v >> 8n);
            result = `#\\${String.fromCodePoint(code)}`;
          } else if (typeof userInst.exports.proteus_print_val === "function") {
            const baseLen = stdout.length;
            userInst.exports.proteus_print_val(v);
            const after = userHost.getStdout();
            result = after.slice(baseLen) || "#<value>";
          } else {
            result = "#<value>";
          }
        } else {
          result = String(Number(rawVal));
        }
        runMs = round2(performance.now() - tRun0);
        stderr = userHost.getStderr();
      } else {
        const fnNames = exports.filter((e) => e.kind === "function").map((e) => e.name);
        stdout = [
          `Compiled live via proteus-compiler.wasm (${wasmByteLength} B Wasm32)`,
          `Imports: ${imports.length}${imports.length === 0 ? " (standalone 0-import library)" : ""}`,
          `Exports: ${fnNames.join(", ")}`,
        ].join("\n") + "\n";
        result = `OK (${fnNames.length} exports)`;
      }
    }
  } catch (runErr) {
    runMs = round2(performance.now() - tRun0);
    if (userHost) {
      stdout = userHost.getStdout();
      stderr = userHost.getStderr();
    }
    const errMsg = stderr.trim();
    runError = errMsg || (runErr instanceof Error ? runErr.message : String(runErr));
  }

  if (runError) {
    return {
      ...readyPayload,
      type: "compile",
      ok: false,
      compiledOk: true,
      runMs,
      elapsedMs: round2(compileMs + runMs),
      stdout,
      stderr,
      result: "",
      error: runError,
    };
  }

  return {
    ...readyPayload,
    type: "compile",
    ok: true,
    compiledOk: true,
    runMs,
    elapsedMs: round2(compileMs + runMs),
    stdout,
    stderr,
    result,
    verdict,
    error: "",
  };
}

async function runTowerBenchmark(msg, presetMeta, manifest) {
  const rawIters = Math.floor(Number(msg.iterations) || 2000);
  const iters = Math.min(20000, Math.max(100, rawIters));
  const inputText = (msg.input || "").trim() || "503 250 443 1";
  const argMap = extractRuleArgMap(inputText);
  const [status, latency, port, isExt] = argMap.nums;

  const trimmedSrc = (msg.source || "").trim();
  const canonical = (presetMeta.canonicalSource || "").trim();
  let specMod;
  let specBytes;
  let specName;
  let specArgs;
  let genRuleSrc;
  let compiledMeta = null;

  if (msg.compiledWasmBase64 && Array.isArray(msg.compiledFields) && trimmedSrc) {
    const liveInfo = await getLiveCogenModuleInfo(msg.compiledWasmBase64);
    specMod = liveInfo.mod;
    specBytes = liveInfo.byteLength;
    specName = "live-cogen.wasm";
    specArgs = bindRuleFieldArgs(msg.compiledFields, argMap);
    genRuleSrc = msg.source;
  } else if (trimmedSrc && trimmedSrc !== canonical && !msg.compiledWasmBase64) {
    const comp = await compileAndRun(
      { id: msg.id, preset: "mini_rules", source: msg.source, input: inputText, fuelLimit: 10000, dce: msg.dce === true },
      manifest
    );
    if (!comp.ok) {
      return {
        id: msg.id,
        ok: false,
        type: "benchmark",
        error: comp.error || "Live Direct Cogen compilation failed",
      };
    }
    const liveInfo = await getLiveCogenModuleInfo(comp.wasmBase64);
    specMod = liveInfo.mod;
    specBytes = liveInfo.byteLength;
    specName = "live-cogen.wasm";
    specArgs = bindRuleFieldArgs(comp.fields, argMap);
    genRuleSrc = msg.source;
    compiledMeta = {
      ok: true,
      source: msg.source,
      wasmBase64: comp.wasmBase64,
      wasmBytes: comp.wasmBytes,
      compileMs: comp.compileMs,
      runMs: comp.runMs,
      fields: comp.fields,
      wat: comp.wat,
      lir: comp.lir,
      residual: comp.residual,
      imports: comp.imports,
      exports: comp.exports,
      mode: comp.mode,
    };
  } else {
    const specInfo = await getModuleInfo(`./${presetMeta.wasm}`, {
      id: msg.id,
      asset: "mini_rules.wasm",
      bytes: presetMeta.wasmBytes,
    });
    specMod = specInfo.mod;
    specBytes = presetMeta.wasmBytes;
    specName = "mini_rules.wasm";
    specArgs = [argMap.status, argMap.latency, argMap.port, argMap.is_external];
    genRuleSrc = presetMeta.canonicalSource;
  }

  emitProgress(msg.id, "running", { asset: specName });

  const specHost = createProteusHost({ maxOutputBytes: 64 * 1024 });
  const specInst = await WebAssembly.instantiate(specMod, specHost.imports);
  specHost.setMemory(specInst.exports.memory);
  const ex = specInst.exports;
  const ctx = ex.mini_rules_ctx_create(8192, BigInt(iters + 16));
  if (!ctx) {
    throw new Error("mini_rules_ctx_create returned NULL");
  }
  // Warmup call
  ex.mini_rules_eval_rule(ctx, ...specArgs);

  const tSpec0 = performance.now();
  let specRes = 0n;
  for (let i = 0; i < iters; i += 1) {
    specRes = ex.mini_rules_eval_rule(ctx, ...specArgs);
  }
  const rawSpecMs = performance.now() - tSpec0;
  const specCode = Number(specRes);

  const genInfo = await getModuleInfo(`./${presetMeta.runnerWasm}`, {
    id: msg.id,
    asset: "rules_eval.wasm",
    bytes: presetMeta.runnerWasmBytes,
  });
  emitProgress(msg.id, "running", { asset: "rules_eval.wasm" });
  const stdin = `#!bench=${iters}\n${status} ${latency} ${port} ${isExt}\n${genRuleSrc}`;
  const genHost = createProteusHost({ stdin, maxOutputBytes: 64 * 1024 });
  const genInst = await WebAssembly.instantiate(genInfo.mod, genHost.imports);
  genHost.setMemory(genInst.exports.memory);
  const tGen0 = performance.now();
  const genRes = genInst.exports.proteus_main();
  const rawGenMs = performance.now() - tGen0;
  const genCode = Number(genRes);

  const specMs = round2(rawSpecMs);
  const genMs = round2(rawGenMs);
  const safeSpecMs = Math.max(0.05, rawSpecMs);
  const safeGenMs = Math.max(0.05, rawGenMs);
  const specOps = Math.round(iters / (safeSpecMs / 1000));
  const genOps = Math.round(iters / (safeGenMs / 1000));
  const verdictMatch = specCode === genCode;
  const sizeRatio = Math.round((presetMeta.runnerWasmBytes / specBytes) * 10) / 10;
  const speedupRatio = Math.round((safeGenMs / safeSpecMs) * 10) / 10;

  return {
    id: msg.id,
    ok: verdictMatch && specCode >= 0 && genCode >= 0,
    type: "benchmark",
    iterations: iters,
    verdictMatch,
    specialized: {
      name: specName,
      bytes: specBytes,
      elapsedMs: specMs,
      opsPerSec: specOps,
      verdict: specCode,
      verdictLabel: verdictLabel(specCode),
    },
    generic: {
      name: "rules_eval.wasm",
      bytes: presetMeta.runnerWasmBytes,
      elapsedMs: genMs,
      opsPerSec: genOps,
      verdict: genCode,
      verdictLabel: verdictLabel(genCode),
    },
    sizeRatio,
    speedupRatio,
    compiled: compiledMeta,
    error: verdictMatch ? "" : `Verdict mismatch: specialized=${specCode}, generic=${genCode}`,
  };
}

async function runC99Preset(msg, presetMeta) {
  const url = `./${presetMeta.wasm}`;
  const info = await getModuleInfo(url, { id: msg.id, asset: "proteus-cc.wasm", bytes: presetMeta.wasmBytes });
  emitProgress(msg.id, "running", { asset: "proteus-cc.wasm" });
  const rawFuel = Number.isFinite(msg.fuelLimit) ? Math.floor(msg.fuelLimit) : 100000;
  const fuel = rawFuel <= 0 ? 2000000 : Math.min(2000000, Math.max(1, rawFuel));
  const stdin = `#!mode=run\n#!fuel=${fuel}\n${msg.source || ""}`;
  const host = createProteusHost({ stdin, maxOutputBytes: 512 * 1024 });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(info.mod, host.imports);
  host.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  const elapsedMs = round2(performance.now() - t0);

  const rawOut = host.getStdout();
  if (rc === 0 && rawOut.startsWith("OK\n")) {
    const parts = rawOut.slice(3).split("\x1f");
    const [exitCode = "0", steps = "0", stdout = "", lir = ""] = parts;
    return {
      id: msg.id,
      ok: true,
      stdout,
      stderr: host.getStderr(),
      result: `main() => ${exitCode} (${steps} steps)`,
      lir,
      elapsedMs,
      wasmBytes: presetMeta.wasmBytes,
      imports: info.imports,
      exports: info.exports,
      engineKind: "c99-vm",
      mode: "proteus-cc.wasm (C99 -> LIR VM)",
      error: "",
    };
  }
  if (rc === 0 && rawOut.startsWith("TRAP\n")) {
    const parts = rawOut.slice(5).split("\x1f");
    const [trapType = "trap", trapMsg = "runtime trap", pc = "0", steps = "0", stdout = "", lir = ""] = parts;
    return {
      id: msg.id,
      ok: false,
      stdout,
      stderr: host.getStderr(),
      result: "",
      lir,
      elapsedMs,
      wasmBytes: presetMeta.wasmBytes,
      imports: info.imports,
      exports: info.exports,
      engineKind: "c99-vm",
      mode: "proteus-cc.wasm (C99 -> LIR VM)",
      trap: {
        type: trapType,
        message: trapMsg,
        pc,
        steps,
      },
      error: `[LIR VM Trap: ${trapType}] ${trapMsg} (pc=${pc}, steps=${steps})`,
    };
  }
  const sepIdx = rawOut.indexOf("\x1f");
  const errMsg = sepIdx >= 0 ? rawOut.slice(sepIdx + 1) : (rawOut || host.getStderr() || "C99 compilation failed");
  return {
    id: msg.id,
    ok: false,
    stdout: "",
    stderr: host.getStderr(),
    result: "",
    lir: "",
    elapsedMs,
    wasmBytes: presetMeta.wasmBytes,
    imports: info.imports,
    exports: info.exports,
    engineKind: "c99-vm",
    mode: "proteus-cc.wasm (C99 -> LIR VM)",
    error: errMsg,
  };
}

async function runCodegenPreview(msg, manifest) {
  const cgMeta = manifest.codegenPreview;
  if (!cgMeta || !cgMeta.wasm) {
    throw new Error("proteus-codegen-preview.wasm is not configured in manifest.json");
  }
  const target = typeof msg.target === "string" ? msg.target : "";
  if (!ALLOWED_CODEGEN_TARGETS.has(target)) {
    throw new Error(`Unsupported codegen target: ${target}`);
  }
  if (msg.preset !== "scheme" && msg.preset !== "mini_rules" && msg.preset !== "discount" && msg.preset !== "c99") {
    throw new Error(`Codegen preview is not supported for preset: ${msg.preset}`);
  }

  let mode = msg.preset === "mini_rules" ? "cogen" : (msg.preset === "c99" ? "lir" : "scheme");
  const dce = msg.dce === true;
  const dceHdr = dce ? "#!dce=1\n" : "";
  let previewStdin;
  let preMs = 0;

  if (msg.preset === "c99") {
    const ccMeta = manifest.presets.find((p) => p.id === "c99");
    if (!ccMeta || !ccMeta.wasm) {
      throw new Error("proteus-cc.wasm is not configured in manifest.json");
    }
    const ccInfo = await getModuleInfo(`./${ccMeta.wasm}`, {
      id: msg.id,
      asset: "proteus-cc.wasm",
      bytes: ccMeta.wasmBytes,
    });
    emitProgress(msg.id, "running", {
      asset: "proteus-cc.wasm (C99 -> LIR)",
      bytes: ccMeta.wasmBytes,
    });
    const ccHost = createProteusHost({
      stdin: `#!mode=lir\n${msg.source || ""}`,
      maxOutputBytes: 2 * 1024 * 1024,
    });
    const tPre0 = performance.now();
    const ccInst = await WebAssembly.instantiate(ccInfo.mod, ccHost.imports);
    ccHost.setMemory(ccInst.exports.memory);
    const ccRc = Number(ccInst.exports.proteus_main());
    preMs = performance.now() - tPre0;
    const ccOut = ccHost.getStdout();
    if (ccRc !== 0 || !ccOut.startsWith("LIR\n")) {
      const sepIdx = ccOut.indexOf("\x1f");
      const errMsg = sepIdx >= 0 ? ccOut.slice(sepIdx + 1) : (ccOut || ccHost.getStderr() || "C99 -> LIR failed");
      return {
        id: msg.id,
        ok: false,
        type: "codegen-preview",
        target,
        mode,
        dce,
        text: "",
        totalBytes: 0,
        truncated: false,
        compileMs: round2(preMs),
        wasmBytes: cgMeta.wasmBytes,
        imports: ccInfo.imports,
        error: errMsg,
      };
    }
    previewStdin = `${dceHdr}#!target=${target}\n#!mode=lir\n#!gc=c-tu\n${ccOut.slice(4)}`;
  } else {
    previewStdin = `${dceHdr}#!target=${target}\n#!mode=${mode}\n${msg.source || ""}`;
  }

  const info = await getModuleInfo(`./${cgMeta.wasm}`, {
    id: msg.id,
    asset: "proteus-codegen-preview.wasm",
    bytes: cgMeta.wasmBytes,
  });
  emitProgress(msg.id, "running", {
    asset: `proteus-codegen-preview.wasm (${target})`,
    bytes: cgMeta.wasmBytes,
  });
  const host = createProteusHost({ stdin: previewStdin, maxOutputBytes: 512 * 1024 });

  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(info.mod, host.imports);
  host.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  const compileMs = round2(preMs + (performance.now() - t0));

  const rawOut = host.getStdout();
  if (rc !== 0 || !rawOut.startsWith("OK\n")) {
    const sepIdx = rawOut.indexOf("\x1f");
    const errMsg = sepIdx >= 0 ? rawOut.slice(sepIdx + 1) : (rawOut || host.getStderr() || "Codegen preview failed");
    return {
      id: msg.id,
      ok: false,
      type: "codegen-preview",
      target,
      mode,
      dce,
      text: "",
      totalBytes: 0,
      truncated: false,
      compileMs,
      wasmBytes: cgMeta.wasmBytes,
      imports: info.imports,
      error: errMsg,
    };
  }

  const parts = rawOut.slice(3).split("\x1f");
  if (parts.length !== 3) {
    throw new Error(`Malformed codegen preview output (expected 3 fields, got ${parts.length})`);
  }
  const [text, totalBytesStr, truncFlag] = parts;
  return {
    id: msg.id,
    ok: true,
    type: "codegen-preview",
    target,
    mode,
    dce,
    text,
    totalBytes: Number(totalBytesStr) || text.length,
    truncated: truncFlag === "1",
    compileMs,
    wasmBytes: cgMeta.wasmBytes,
    imports: info.imports,
    error: "",
  };
}

let cachedManifest = null;

async function getManifest() {
  if (!cachedManifest) {
    const resp = await fetch("./playground-assets/manifest.json");
    if (!resp.ok) {
      throw new Error(`Failed to load manifest.json: HTTP ${resp.status}`);
    }
    cachedManifest = await resp.json();
  }
  return cachedManifest;
}

self.addEventListener("message", async (event) => {
  const msg = event.data || {};
  const id = msg.id;
  try {
    if (msg.type === "compile") {
      const manifest = await getManifest();
      const reply = await compileAndRun(msg, manifest);
      self.postMessage(reply);
      return;
    }
    if (msg.type === "codegen-preview") {
      const manifest = await getManifest();
      const reply = await runCodegenPreview(msg, manifest);
      self.postMessage(reply);
      return;
    }
    if (msg.type === "benchmark") {
      const manifest = await getManifest();
      const presetMeta = manifest.presets.find((p) => p.id === "mini_rules");
      if (!presetMeta) {
        throw new Error("mini_rules preset not found in manifest.json");
      }
      const reply = await runTowerBenchmark(msg, presetMeta, manifest);
      self.postMessage(reply);
      return;
    }
    if (msg.type === "sw-http") {
      const manifest = await getManifest();
      const presetMeta = manifest.presets.find((p) => p.id === "net");
      if (!presetMeta) {
        throw new Error("net preset not found in manifest.json");
      }
      const reply = await runNetPreset({ ...msg, netProto: "http" }, presetMeta);
      self.postMessage({ ...reply, type: "sw-http" });
      return;
    }
    if (msg.type !== "run") {
      throw new Error(`Unsupported worker message type: ${msg.type}`);
    }
    const manifest = await getManifest();
    const presetMeta = manifest.presets.find((p) => p.id === msg.preset);
    if (!presetMeta) {
      throw new Error(`Unknown preset: ${msg.preset}`);
    }
    let reply;
    if (msg.preset === "scheme") {
      reply = await runSchemePreset(msg, presetMeta);
    } else if (msg.preset === "mini_rules") {
      reply = await runMiniRulesPreset(msg, presetMeta);
    } else if (msg.preset === "discount") {
      reply = await runDiscountPreset(msg, presetMeta);
    } else if (msg.preset === "net") {
      reply = await runNetPreset(msg, presetMeta);
    } else if (msg.preset === "c99") {
      reply = await runC99Preset(msg, presetMeta);
    } else {
      throw new Error(`Unhandled preset: ${msg.preset}`);
    }
    self.postMessage(reply);
  } catch (err) {
    self.postMessage({
      id,
      ok: false,
      stdout: "",
      stderr: "",
      result: "",
      elapsedMs: 0,
      wasmBytes: 0,
      imports: [],
      error: err instanceof Error ? err.message : String(err),
    });
  }
});
