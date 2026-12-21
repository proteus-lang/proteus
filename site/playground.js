const presetSelect = document.getElementById("pg-preset");
const runBtn = document.getElementById("pg-run");
const resetBtn = document.getElementById("pg-reset");
const fuelInput = document.getElementById("pg-fuel");
const timeoutInput = document.getElementById("pg-timeout");
const sourceArea = document.getElementById("pg-source");
const inputField = document.getElementById("pg-input");
const inputLabel = document.getElementById("pg-input-label");
const modeLabel = document.getElementById("pg-mode-label");
const stdoutPre = document.getElementById("pg-stdout");
const resultPre = document.getElementById("pg-result");
const watPre = document.getElementById("pg-preview-wat");
const lirPre = document.getElementById("pg-preview-lir");
const infoPre = document.getElementById("pg-preview-info");
const badgeStatus = document.getElementById("pg-badge-status");
const badgeElapsed = document.getElementById("pg-badge-elapsed");
const badgeBytes = document.getElementById("pg-badge-bytes");
const badgeImports = document.getElementById("pg-badge-imports");

let manifest = null;
let worker = null;
let nextReqId = 1;
let pendingTimer = null;
let activeReqId = 0;

const previewCache = new Map();

function spawnWorker() {
  if (worker) {
    worker.terminate();
  }
  worker = new Worker("./playground-worker.js", { type: "module" });
  worker.addEventListener("message", (event) => {
    const msg = event.data || {};
    if (msg.id !== activeReqId) {
      return;
    }
    clearPendingTimer();
    setRunning(false);
    renderResponse(msg);
  });
  worker.addEventListener("error", (event) => {
    clearPendingTimer();
    setRunning(false);
    setStatus("error", "Worker Error");
    resultPre.textContent = event.message || "Worker execution error";
  });
}

function clearPendingTimer() {
  if (pendingTimer !== null) {
    window.clearTimeout(pendingTimer);
    pendingTimer = null;
  }
}

function setStatus(state, label) {
  badgeStatus.setAttribute("data-state", state);
  badgeStatus.textContent = label;
}

function setRunning(running) {
  runBtn.disabled = running;
  if (running) {
    setStatus("running", "Running...");
  }
}

function renderResponse(msg) {
  badgeElapsed.textContent = `${msg.elapsedMs} ms`;
  if (msg.wasmBytes > 0) {
    badgeBytes.textContent = `${msg.wasmBytes.toLocaleString()} B`;
  }
  if (Array.isArray(msg.imports)) {
    badgeImports.textContent = `${msg.imports.length} imports`;
  }
  if (msg.mode) {
    modeLabel.textContent = msg.mode;
  }
  stdoutPre.textContent = msg.stdout || "";
  if (msg.ok) {
    setStatus("ok", "OK");
    resultPre.textContent = msg.result || "(void)";
  } else {
    setStatus("error", "Error");
    resultPre.textContent = msg.error || msg.stderr || "Execution failed";
  }
  if (Array.isArray(msg.imports) && Array.isArray(msg.exports)) {
    const lines = [
      `Mode: ${msg.mode || ""}`,
      `Wasm size: ${msg.wasmBytes} bytes`,
      "",
      `Imports (${msg.imports.length}):`,
      ...(msg.imports.length > 0
        ? msg.imports.map((i) => `  - ${i.module}.${i.name} (${i.kind})`)
        : ["  (none — standalone 0-import Wasm32)"]),
      "",
      `Exports (${msg.exports.length}):`,
      ...msg.exports.map((e) => `  - ${e.name} (${e.kind})`),
    ];
    infoPre.textContent = lines.join("\n");
  }
}

async function fetchTextPreview(relPath, maxChars = 40000) {
  if (!relPath) {
    return "(not available for this preset)";
  }
  if (previewCache.has(relPath)) {
    return previewCache.get(relPath);
  }
  const resp = await fetch(`./${relPath}`);
  if (!resp.ok) {
    return `Failed to load ./${relPath}: HTTP ${resp.status}`;
  }
  const full = await resp.text();
  const clipped = full.length > maxChars
    ? `${full.slice(0, maxChars)}\n\n... (truncated at ${maxChars} chars of ${full.length} total)`
    : full;
  previewCache.set(relPath, clipped);
  return clipped;
}

function getCurrentPreset() {
  if (!manifest || !Array.isArray(manifest.presets)) {
    return null;
  }
  const id = presetSelect.value;
  return manifest.presets.find((p) => p.id === id) || manifest.presets[0];
}

async function loadPresetPreviews(preset) {
  badgeBytes.textContent = `${preset.wasmBytes.toLocaleString()} B`;
  badgeImports.textContent = `${preset.imports.length} imports`;
  watPre.textContent = "Loading WAT preview...";
  lirPre.textContent = "Loading IR / Residual preview...";
  const [watText, lirText] = await Promise.all([
    fetchTextPreview(preset.wat),
    fetchTextPreview(preset.residual || preset.lir),
  ]);
  watPre.textContent = watText;
  lirPre.textContent = preset.grammarText
    ? `=== PEG Grammar (rules.peg) ===\n${preset.grammarText}\n\n=== Residual Scheme (Direct Cogen) ===\n${lirText}`
    : lirText;
  infoPre.textContent = [
    `Preset: ${preset.id}`,
    `Wasm binary: ./${preset.wasm} (${preset.wasmBytes} B)`,
    `WAT lines: ${preset.watLines}`,
    `Imports (${preset.imports.length}):`,
    ...(preset.imports.length > 0
      ? preset.imports.map((name) => `  - ${name}`)
      : ["  (none — standalone 0-import Wasm32)"]),
    "",
    "Stage 2 Worker Protocol:",
    '  req: { id, type: "run" | "compile", preset, source, input, fuelLimit }',
    '  res: { id, ok, stdout, stderr, result, elapsedMs, wasmBytes, imports, error }',
  ].join("\n");
}

function applyPresetDefaults(preset) {
  sourceArea.value = preset.defaultSource || "";
  inputField.value = preset.defaultInput || "";
  fuelInput.value = String(preset.defaultFuel || 100000);
  if (preset.id === "mini_rules") {
    inputLabel.textContent = "Inputs (status latency port is_external)";
  } else if (preset.id === "discount") {
    inputLabel.textContent = "Inputs (tier=... amount=... payload=...)";
  } else {
    inputLabel.textContent = "Inputs (unused for Basic Scheme)";
  }
  loadPresetPreviews(preset);
}

function runCurrent() {
  const preset = getCurrentPreset();
  if (!preset) {
    return;
  }
  if (!worker) {
    spawnWorker();
  }
  clearPendingTimer();
  const reqId = nextReqId;
  nextReqId += 1;
  activeReqId = reqId;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 0);
  const timeoutMs = Math.min(10000, Math.max(500, parseInt(timeoutInput.value, 10) || 2000));
  stdoutPre.textContent = "";
  resultPre.textContent = "";
  setRunning(true);

  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) {
      return;
    }
    activeReqId = 0;
    spawnWorker();
    setRunning(false);
    setStatus("error", "Timeout");
    badgeElapsed.textContent = `>${timeoutMs} ms`;
    resultPre.textContent = `Execution terminated after ${timeoutMs} ms (Web Worker restarted safely).`;
  }, timeoutMs);

  worker.postMessage({
    id: reqId,
    type: "run",
    preset: preset.id,
    source: sourceArea.value,
    input: inputField.value,
    fuelLimit: fuel,
  });
}

function applySnippet(kind) {
  if (!manifest) {
    return;
  }
  presetSelect.value = "scheme";
  const schemePreset = manifest.presets.find((p) => p.id === "scheme");
  if (!schemePreset) {
    return;
  }
  loadPresetPreviews(schemePreset);
  inputLabel.textContent = "Inputs (unused for Basic Scheme)";
  if (kind === "add") {
    sourceArea.value = "(+ 1 1)";
    fuelInput.value = "10000";
  } else if (kind === "fib") {
    sourceArea.value = schemePreset.defaultSource;
    fuelInput.value = "100000";
  } else if (kind === "loop-fuel") {
    sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
    fuelInput.value = "200";
  } else if (kind === "loop-timeout") {
    sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
    fuelInput.value = "0";
    timeoutInput.value = "1000";
  }
  runCurrent();
}

async function init() {
  spawnWorker();
  const resp = await fetch("./playground-assets/manifest.json");
  if (!resp.ok) {
    setStatus("error", "Load Error");
    resultPre.textContent = `Failed to load manifest.json: HTTP ${resp.status}`;
    return;
  }
  manifest = await resp.json();
  presetSelect.textContent = "";
  for (const p of manifest.presets) {
    const opt = document.createElement("option");
    opt.value = p.id;
    opt.textContent = p.titleEn;
    presetSelect.appendChild(opt);
  }
  const first = manifest.presets[0];
  if (first) {
    applyPresetDefaults(first);
    runCurrent();
  }
}

presetSelect.addEventListener("change", () => {
  const preset = getCurrentPreset();
  if (preset) {
    applyPresetDefaults(preset);
    runCurrent();
  }
});

runBtn.addEventListener("click", runCurrent);

resetBtn.addEventListener("click", () => {
  const preset = getCurrentPreset();
  if (preset) {
    applyPresetDefaults(preset);
    stdoutPre.textContent = "";
    resultPre.textContent = "";
    setStatus("idle", "Ready");
  }
});

sourceArea.addEventListener("keydown", (event) => {
  if ((event.ctrlKey || event.metaKey) && event.key === "Enter") {
    event.preventDefault();
    runCurrent();
  }
});

const snippetBtns = document.querySelectorAll(".pg-snippet-btn[data-snippet]");
for (let i = 0; i < snippetBtns.length; i += 1) {
  const btn = snippetBtns[i];
  btn.addEventListener("click", () => {
    applySnippet(btn.getAttribute("data-snippet"));
  });
}

init().catch((err) => {
  setStatus("error", "Init Error");
  resultPre.textContent = err instanceof Error ? err.message : String(err);
});
