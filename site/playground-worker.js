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
  const compInfo = await getModuleInfo(`./${compilerMeta.wasm}`, {
    id: msg.id,
    asset: "proteus-compiler.wasm",
    bytes: compilerMeta.wasmBytes,
  });
  emitProgress(msg.id, "compiling", { asset: "proteus-compiler.wasm", bytes: compilerMeta.wasmBytes });
  const stdin = `#!mode=${mode}\n${msg.source || ""}`;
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
  const wasmBytes = base64ToBytes(wasmBase64);
  if (!WebAssembly.validate(wasmBytes)) {
    throw new Error("Generated Wasm32 binary failed WebAssembly.validate");
  }
  const userMod = await WebAssembly.compile(wasmBytes);
  const imports = WebAssembly.Module.imports(userMod).map((i) => ({
    module: i.module,
    name: i.name,
    kind: i.kind,
  }));
  const exports = WebAssembly.Module.exports(userMod).map((e) => ({
    name: e.name,
    kind: e.kind,
  }));

  const fuel = Number.isFinite(msg.fuelLimit) && msg.fuelLimit > 0 ? BigInt(Math.floor(msg.fuelLimit)) : 10000n;
  let stdout = "";
  let stderr = "";
  let result = "";
  let verdict = null;
  let runMs = 0;

  if (mode === "cogen") {
    const argMap = extractRuleArgMap(msg.input);
    const [status, latency, port, isExt] = argMap.nums;
    const argBigs = fieldsList.map((f) => (Object.prototype.hasOwnProperty.call(argMap, f) ? argMap[f] : 0n));
    const userHost = createProteusHost({ maxOutputBytes: 64 * 1024 });
    const tRun0 = performance.now();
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
      `Compiled live via proteus-compiler.wasm (Direct Cogen -> ${wasmBytes.byteLength} B Wasm32)`,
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
      const userHost = createProteusHost({ maxOutputBytes: 256 * 1024 });
      const importObj = imports.length > 0 ? userHost.imports : {};
      const tRun0 = performance.now();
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
        `Compiled live via proteus-compiler.wasm (${wasmBytes.byteLength} B Wasm32)`,
        `Imports: ${imports.length}${imports.length === 0 ? " (standalone 0-import library)" : ""}`,
        `Exports: ${fnNames.join(", ")}`,
      ].join("\n") + "\n";
      result = `OK (${fnNames.length} exports)`;
    }
  }

  return {
    id: msg.id,
    ok: true,
    type: "compile",
    mode: mode === "cogen"
      ? "proteus-compiler.wasm (Live Direct Cogen)"
      : "proteus-compiler.wasm (Live Scheme -> Wasm32)",
    engineKind: "compiled",
    compileMs,
    runMs,
    elapsedMs: round2(compileMs + runMs),
    wasmBytes: wasmBytes.byteLength,
    wasmBase64,
    wat,
    lir,
    residual,
    fields: fieldsList,
    imports,
    exports,
    stdout,
    stderr,
    result,
    verdict,
    error: "",
  };
}

async function runTowerBenchmark(msg, presetMeta) {
  const rawIters = Math.floor(Number(msg.iterations) || 2000);
  const iters = Math.min(20000, Math.max(100, rawIters));
  const inputText = (msg.input || "").trim() || "503 250 443 1";
  const argMap = extractRuleArgMap(inputText);
  const [status, latency, port, isExt] = argMap.nums;

  const isLiveCompiled = Boolean(msg.compiledWasmBase64 && Array.isArray(msg.compiledFields) && msg.source);
  let specMod;
  let specBytes;
  let specName;
  let specArgs;
  let genRuleSrc;

  if (isLiveCompiled) {
    const liveBytes = base64ToBytes(msg.compiledWasmBase64);
    if (!WebAssembly.validate(liveBytes)) {
      throw new Error("Live compiled Wasm failed WebAssembly.validate");
    }
    specMod = await WebAssembly.compile(liveBytes);
    specBytes = liveBytes.byteLength;
    specName = "live-cogen.wasm";
    specArgs = msg.compiledFields.map((f) => (Object.prototype.hasOwnProperty.call(argMap, f) ? argMap[f] : 0n));
    genRuleSrc = msg.source;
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
      const manifest = await getManifest();
      const reply = await compileAndRun(msg, manifest);
      self.postMessage(reply);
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
