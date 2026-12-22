import { createProteusHost } from "./proteus-wasm-host.js";

const moduleCache = new Map();
const importListCache = new Map();
const exportListCache = new Map();

async function getModuleInfo(url) {
  if (moduleCache.has(url)) {
    return {
      mod: moduleCache.get(url),
      imports: importListCache.get(url),
      exports: exportListCache.get(url),
    };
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
  const info = await getModuleInfo(url);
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
    mode: "scheme_eval.wasm (:wasm-js)",
    error: isError ? tailVal : "",
  };
}

async function runMiniRulesPreset(msg, presetMeta) {
  const [status, latency, port, isExt] = parseRuleArgs(msg.input);
  const src = (msg.source || "").trim();
  const canonical = (presetMeta.canonicalSource || "").trim();

  if (src === canonical) {
    const url = `./${presetMeta.wasm}`;
    const info = await getModuleInfo(url);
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
  const info = await getModuleInfo(url);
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

async function runDiscountPreset(msg, presetMeta) {
  const { tier, amount, payload } = parseDiscountInput(msg.input);
  const url = `./${presetMeta.wasm}`;
  const info = await getModuleInfo(url);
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

async function runTowerBenchmark(msg, presetMeta) {
  const rawIters = Math.floor(Number(msg.iterations) || 2000);
  const iters = Math.min(20000, Math.max(100, rawIters));
  const inputText = (msg.input || "").trim() || "503 250 443 1";
  const [status, latency, port, isExt] = parseRuleArgs(inputText);

  const specInfo = await getModuleInfo(`./${presetMeta.wasm}`);
  const specHost = createProteusHost({ maxOutputBytes: 64 * 1024 });
  const specInst = await WebAssembly.instantiate(specInfo.mod, specHost.imports);
  specHost.setMemory(specInst.exports.memory);
  const ex = specInst.exports;
  const ctx = ex.mini_rules_ctx_create(8192, BigInt(iters + 16));
  if (!ctx) {
    throw new Error("mini_rules_ctx_create returned NULL");
  }
  const sBig = BigInt(status);
  const lBig = BigInt(latency);
  const pBig = BigInt(port);
  const eBig = BigInt(isExt);
  // Warmup call
  ex.mini_rules_eval_rule(ctx, sBig, lBig, pBig, eBig);

  const tSpec0 = performance.now();
  let specRes = 0n;
  for (let i = 0; i < iters; i += 1) {
    specRes = ex.mini_rules_eval_rule(ctx, sBig, lBig, pBig, eBig);
  }
  const rawSpecMs = performance.now() - tSpec0;
  const specCode = Number(specRes);

  const genInfo = await getModuleInfo(`./${presetMeta.runnerWasm}`);
  const stdin = `#!bench=${iters}\n${status} ${latency} ${port} ${isExt}\n${presetMeta.canonicalSource}`;
  const genHost = createProteusHost({ stdin, maxOutputBytes: 64 * 1024 });
  const genInst = await WebAssembly.instantiate(genInfo.mod, genHost.imports);
  genHost.setMemory(genInst.exports.memory);
  const tGen0 = performance.now();
  const genRes = genInst.exports.proteus_main();
  const rawGenMs = performance.now() - tGen0;
  const genCode = Number(genRes);

  const specMs = Math.round(rawSpecMs * 100) / 100;
  const genMs = Math.round(rawGenMs * 100) / 100;
  const safeSpecMs = Math.max(0.05, rawSpecMs);
  const safeGenMs = Math.max(0.05, rawGenMs);
  const specOps = Math.round(iters / (safeSpecMs / 1000));
  const genOps = Math.round(iters / (safeGenMs / 1000));
  const verdictMatch = specCode === genCode;
  const sizeRatio = Math.round((presetMeta.runnerWasmBytes / presetMeta.wasmBytes) * 10) / 10;
  const speedupRatio = Math.round((safeGenMs / safeSpecMs) * 10) / 10;

  return {
    id: msg.id,
    ok: verdictMatch && specCode >= 0 && genCode >= 0,
    type: "benchmark",
    iterations: iters,
    verdictMatch,
    specialized: {
      name: "mini_rules.wasm",
      bytes: presetMeta.wasmBytes,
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
    error: verdictMatch ? "" : `Verdict mismatch: specialized=${specCode}, generic=${genCode}`,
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
      self.postMessage({
        id,
        ok: false,
        stdout: "",
        stderr: "",
        result: "",
        elapsedMs: 0,
        wasmBytes: 0,
        imports: [],
        error: "Stage 2 in-browser compiler (proteus-mini-compiler.wasm) is reserved for a future release.",
      });
      return;
    }
    if (msg.type === "benchmark") {
      const manifest = await getManifest();
      const presetMeta = manifest.presets.find((p) => p.id === "mini_rules");
      if (!presetMeta) {
        throw new Error("mini_rules preset not found in manifest.json");
      }
      const reply = await runTowerBenchmark(msg, presetMeta);
      self.postMessage(reply);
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
