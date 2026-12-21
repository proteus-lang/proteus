const presetSelect = document.getElementById("pg-preset");
const runBtn = document.getElementById("pg-run");
const resetBtn = document.getElementById("pg-reset");
const fuelInput = document.getElementById("pg-fuel");
const timeoutInput = document.getElementById("pg-timeout");
const presetDesc = document.getElementById("pg-preset-desc");
const enginePill = document.getElementById("pg-engine-pill");
const restoreCanonicalBtn = document.getElementById("pg-restore-canonical");
const snippetsContainer = document.getElementById("pg-snippets");

const gutterPre = document.getElementById("pg-gutter");
const sourceArea = document.getElementById("pg-source");
const readOnlyPill = document.getElementById("pg-readonly-pill");
const readOnlyBanner = document.getElementById("pg-readonly-banner");
const cursorPosEl = document.getElementById("pg-cursor-pos");
const parenStatusEl = document.getElementById("pg-paren-status");
const copySourceBtn = document.getElementById("pg-copy-source");

const inputRulesWrap = document.getElementById("pg-input-rules");
const ruleStatusEl = document.getElementById("pg-rule-status");
const ruleLatencyEl = document.getElementById("pg-rule-latency");
const rulePortEl = document.getElementById("pg-rule-port");
const ruleExtEl = document.getElementById("pg-rule-ext");

const inputDiscountWrap = document.getElementById("pg-input-discount");
const dcTierEl = document.getElementById("pg-dc-tier");
const dcAmountEl = document.getElementById("pg-dc-amount");
const dcPayloadEl = document.getElementById("pg-dc-payload");

const inputRow = document.getElementById("pg-input-row");
const inputField = document.getElementById("pg-input");
const inputLabel = document.getElementById("pg-input-label");

const modeLabel = document.getElementById("pg-mode-label");
const verdictBanner = document.getElementById("pg-verdict-banner");
const stdoutPre = document.getElementById("pg-stdout");
const resultPre = document.getElementById("pg-result");
const boundsWrap = document.getElementById("pg-bounds-wrap");
const boundsTitle = document.getElementById("pg-bounds-title");
const thCheck = document.getElementById("pg-th-check");
const thActual = document.getElementById("pg-th-actual");
const thExpected = document.getElementById("pg-th-expected");
const thStatus = document.getElementById("pg-th-status");
const boundsBody = document.getElementById("pg-bounds-body");

const watFuncSelect = document.getElementById("pg-wat-func-select");
const watFilterInput = document.getElementById("pg-wat-filter");
const watToggleFullBtn = document.getElementById("pg-wat-toggle-full");
const copyWatBtn = document.getElementById("pg-copy-wat");
const dlWatLink = document.getElementById("pg-dl-wat");
const dlWasmLink = document.getElementById("pg-dl-wasm");
const watMeta = document.getElementById("pg-wat-meta");
const watPre = document.getElementById("pg-preview-wat");

const copyLirBtn = document.getElementById("pg-copy-lir");
const lirPre = document.getElementById("pg-preview-lir");
const copyAbiBtn = document.getElementById("pg-copy-abi");
const abiPre = document.getElementById("pg-preview-abi");
const infoPre = document.getElementById("pg-preview-info");

const badgeStatus = document.getElementById("pg-badge-status");
const badgeElapsed = document.getElementById("pg-badge-elapsed");
const badgeBytes = document.getElementById("pg-badge-bytes");
const badgeImports = document.getElementById("pg-badge-imports");

const I18N = {
  ja: {
    ready: "待機中",
    running: "実行中...",
    ok: "OK",
    error: "エラー",
    timeout: "タイムアウト",
    workerError: "Worker エラー",
    loadError: "読込エラー",
    initError: "初期化エラー",
    copy: "コピー",
    copied: "コピー済み",
    copyUnavailable: "コピー不可",
    restoreCanonical: "特化ルールに戻す",
    readOnlyPill: "参照のみ",
    readOnlyBanner: "このプリセットは事前コンパイル済みの 0-import Wasm32 バイナリを実行します。下の tier / amount / payload を変更して実行してください。",
    rawInputRules: "生入力 (status latency port is_external)",
    rawInputDiscount: "生入力 (tier=... amount=... payload=...)",
    parensOk: "括弧: 均衡 ✓",
    parensUnclosed: (ch, ln) => `未閉鎖 '${ch}' (Ln ${ln})`,
    parensUnexpected: (ch, ln) => `余剰 '${ch}' (Ln ${ln})`,
    parensMismatch: (got, exp, ln) => `不一致 '${got}' (期待 '${exp}', Ln ${ln})`,
    engineLabels: {
      "wasm-js": "wasm-js",
      specialized: "二村射影・特化 Wasm (4,385 B)",
      live: "ライブ評価器 (26,506 B)",
      "zero-import": "0-import C ABI",
    },
    watAllOption: "関数ジャンプ (先頭)",
    watFilterPlaceholder: "WAT 検索...",
    watShowFull: "全文表示",
    watShowWindow: "省略表示",
    watMetaWindow: (shown, total) => `表示中: 先頭 ${shown.toLocaleString()} / ${total.toLocaleString()} 行 (UI 保護のため省略)`,
    watMetaFunc: (start, end, total, label) => `表示中: ${label} — Ln ${start}–${end} / ${total.toLocaleString()} 行`,
    watMetaFilter: (matched, shown, total, q) => `フィルタ "${q}": ${matched.toLocaleString()} 行一致 (${shown.toLocaleString()} / ${total.toLocaleString()} 行表示)`,
    watMetaFull: (total) => `表示中: 全 ${total.toLocaleString()} 行`,
    boundsTitle: "境界・サンドボックス検査",
    thCheck: "検査項目",
    thActual: "実測値",
    thExpected: "期待値",
    thStatus: "判定",
    verdictPrefix: "判定:",
    snippets: {
      scheme: [
        { id: "add", label: "(+ 1 1)" },
        { id: "fib", label: "fib(10)" },
        { id: "closure", label: "クロージャ" },
        { id: "loop-fuel", label: "無限ループ (Fuel)" },
        { id: "loop-timeout", label: "無限ループ (Timeout)" },
      ],
      mini_rules: [
        { id: "mr-alert", label: "ALERT (503 / 250ms)" },
        { id: "mr-drop", label: "DROP (SSH 22 外部)" },
        { id: "mr-allow", label: "ALLOW (200 / 10ms)" },
        { id: "mr-live", label: "ルール改変 (ライブ評価)" },
      ],
      discount: [
        { id: "dc-gold", label: "Gold (tier=2, 1000)" },
        { id: "dc-silver", label: "Silver (tier=1, 1000)" },
        { id: "dc-regular", label: "Regular (tier=0, 1000)" },
      ],
    },
  },
  en: {
    ready: "Ready",
    running: "Running...",
    ok: "OK",
    error: "Error",
    timeout: "Timeout",
    workerError: "Worker Error",
    loadError: "Load Error",
    initError: "Init Error",
    copy: "Copy",
    copied: "Copied",
    copyUnavailable: "Unavailable",
    restoreCanonical: "Restore specialized rule",
    readOnlyPill: "Read-only",
    readOnlyBanner: "This preset runs a pre-compiled 0-import Wasm32 binary. Change tier / amount / payload below to test it.",
    rawInputRules: "Raw input (status latency port is_external)",
    rawInputDiscount: "Raw input (tier=... amount=... payload=...)",
    parensOk: "Parens: Balanced ✓",
    parensUnclosed: (ch, ln) => `Unclosed '${ch}' (Ln ${ln})`,
    parensUnexpected: (ch, ln) => `Unexpected '${ch}' (Ln ${ln})`,
    parensMismatch: (got, exp, ln) => `Mismatch '${got}' (expected '${exp}', Ln ${ln})`,
    engineLabels: {
      "wasm-js": "wasm-js",
      specialized: "Futamura Specialized (4,385 B)",
      live: "Live Evaluator (26,506 B)",
      "zero-import": "0-import C ABI",
    },
    watAllOption: "Jump to func (top)",
    watFilterPlaceholder: "Filter WAT...",
    watShowFull: "Show full",
    watShowWindow: "Windowed",
    watMetaWindow: (shown, total) => `Showing first ${shown.toLocaleString()} / ${total.toLocaleString()} lines (windowed for UI speed)`,
    watMetaFunc: (start, end, total, label) => `Showing ${label} — Ln ${start}–${end} / ${total.toLocaleString()} lines`,
    watMetaFilter: (matched, shown, total, q) => `Filter "${q}": ${matched.toLocaleString()} matches (showing ${shown.toLocaleString()} / ${total.toLocaleString()} lines)`,
    watMetaFull: (total) => `Showing all ${total.toLocaleString()} lines`,
    boundsTitle: "Boundary & Sandbox Checks",
    thCheck: "Check",
    thActual: "Actual",
    thExpected: "Expected",
    thStatus: "Status",
    verdictPrefix: "Verdict:",
    snippets: {
      scheme: [
        { id: "add", label: "(+ 1 1)" },
        { id: "fib", label: "fib(10)" },
        { id: "closure", label: "Closure" },
        { id: "loop-fuel", label: "Loop (Fuel Guard)" },
        { id: "loop-timeout", label: "Loop (Timeout)" },
      ],
      mini_rules: [
        { id: "mr-alert", label: "ALERT (503 / 250ms)" },
        { id: "mr-drop", label: "DROP (SSH 22 ext)" },
        { id: "mr-allow", label: "ALLOW (200 / 10ms)" },
        { id: "mr-live", label: "Live Edited Rule" },
      ],
      discount: [
        { id: "dc-gold", label: "Gold (tier=2, 1000)" },
        { id: "dc-silver", label: "Silver (tier=1, 1000)" },
        { id: "dc-regular", label: "Regular (tier=0, 1000)" },
      ],
    },
  },
};

const WAT_DEFAULT_WINDOW = 500;
const WAT_FUNC_WINDOW = 300;
const WAT_FILTER_CAP = 500;

let manifest = null;
let worker = null;
let nextReqId = 1;
let pendingTimer = null;
let activeReqId = 0;
let lastStatusKey = "ready";
let lastStatusState = "idle";
let lastEngineKind = "wasm-js";
let lastVerdict = null;
let lastChecks = null;
let currentWatRelPath = "";
let currentWatLines = [];
let currentWatFuncs = [];
let watShowFull = false;
let currentAbiText = "";

const previewCache = new Map();

function getLang() {
  return document.documentElement.getAttribute("data-ui-lang") === "en" ? "en" : "ja";
}

function t() {
  return I18N[getLang()];
}

function getCurrentPreset() {
  if (!manifest || !Array.isArray(manifest.presets)) {
    return null;
  }
  const id = presetSelect.value;
  return manifest.presets.find((p) => p.id === id) || manifest.presets[0];
}

function isMiniRulesCanonical(preset) {
  if (!preset || preset.id !== "mini_rules") {
    return true;
  }
  return sourceArea.value.trim() === (preset.canonicalSource || "").trim();
}

function computeEngineKind(preset) {
  if (!preset) return "wasm-js";
  if (preset.id === "discount") return "zero-import";
  if (preset.id === "mini_rules") {
    return isMiniRulesCanonical(preset) ? "specialized" : "live";
  }
  return "wasm-js";
}

function basenameOf(relPath) {
  const parts = String(relPath || "").split("/");
  return parts[parts.length - 1] || "artifact";
}

function setStatus(state, key) {
  lastStatusState = state;
  lastStatusKey = key;
  badgeStatus.setAttribute("data-state", state);
  badgeStatus.textContent = t()[key] || key;
}

function setEnginePill(kind) {
  lastEngineKind = kind;
  enginePill.setAttribute("data-engine", kind);
  enginePill.textContent = t().engineLabels[kind] || kind;
}

function setRunning(running) {
  runBtn.disabled = running;
  if (running) {
    setStatus("running", "running");
  }
}

function clearPendingTimer() {
  if (pendingTimer !== null) {
    window.clearTimeout(pendingTimer);
    pendingTimer = null;
  }
}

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
    setStatus("error", "workerError");
    resultPre.setAttribute("data-state", "error");
    resultPre.textContent = event.message || "Worker execution error";
  });
}

function copyToClipboard(text, button) {
  const dict = t();
  if (!navigator.clipboard || typeof navigator.clipboard.writeText !== "function") {
    button.textContent = dict.copyUnavailable;
    window.setTimeout(() => {
      button.textContent = t().copy;
    }, 1800);
    return;
  }
  navigator.clipboard.writeText(text || "").then(
    () => {
      button.textContent = t().copied;
      window.setTimeout(() => {
        button.textContent = t().copy;
      }, 1800);
    },
    () => {
      button.textContent = t().copyUnavailable;
      window.setTimeout(() => {
        button.textContent = t().copy;
      }, 1800);
    }
  );
}

function updateDownloadLinks(preset) {
  if (!preset) return;
  let wasmRel = preset.wasm;
  let watRel = preset.wat;
  if (preset.id === "mini_rules" && !isMiniRulesCanonical(preset)) {
    wasmRel = preset.runnerWasm || preset.wasm;
    watRel = preset.runnerWat || preset.wat;
  }
  dlWasmLink.setAttribute("href", `./${wasmRel}`);
  dlWasmLink.setAttribute("download", basenameOf(wasmRel));
  dlWatLink.setAttribute("href", `./${watRel}`);
  dlWatLink.setAttribute("download", basenameOf(watRel));
}

function updateLineNumbers() {
  const count = Math.max(1, sourceArea.value.split("\n").length);
  const nums = new Array(count);
  for (let i = 0; i < count; i += 1) {
    nums[i] = String(i + 1);
  }
  gutterPre.textContent = nums.join("\n");
  gutterPre.scrollTop = sourceArea.scrollTop;
}

function analyzeParens(text, presetId) {
  const checkBrackets = presetId === "scheme";
  const stack = [];
  let line = 1;
  let inString = false;
  let inComment = false;
  let escaped = false;

  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (ch === "\n") {
      line += 1;
      inComment = false;
      escaped = false;
      continue;
    }
    if (inComment) {
      continue;
    }
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (ch === "\\") {
        escaped = true;
      } else if (ch === "\"") {
        inString = false;
      }
      continue;
    }
    if (presetId === "scheme" && ch === ";") {
      inComment = true;
      continue;
    }
    if (presetId !== "scheme" && ch === "#") {
      inComment = true;
      continue;
    }
    if (ch === "\"") {
      inString = true;
      continue;
    }
    if (ch === "(" || (checkBrackets && ch === "[")) {
      stack.push({ ch, line });
    } else if (ch === ")" || (checkBrackets && ch === "]")) {
      const expectedOpen = ch === ")" ? "(" : "[";
      if (stack.length === 0) {
        return { ok: false, kind: "unexpected", ch, line };
      }
      const top = stack.pop();
      if (top.ch !== expectedOpen) {
        const expectedClose = top.ch === "(" ? ")" : "]";
        return { ok: false, kind: "mismatch", ch, expected: expectedClose, line };
      }
    }
  }
  if (stack.length > 0) {
    const top = stack[stack.length - 1];
    return { ok: false, kind: "unclosed", ch: top.ch, line: top.line };
  }
  return { ok: true };
}

function updateCursorAndParens() {
  const pos = sourceArea.selectionStart || 0;
  const before = sourceArea.value.slice(0, pos);
  const lines = before.split("\n");
  const ln = lines.length;
  const col = lines[lines.length - 1].length + 1;
  cursorPosEl.textContent = `Ln ${ln}, Col ${col}`;

  const preset = getCurrentPreset();
  const res = analyzeParens(sourceArea.value, preset ? preset.id : "scheme");
  const dict = t();
  if (res.ok) {
    parenStatusEl.setAttribute("data-state", "ok");
    parenStatusEl.textContent = dict.parensOk;
  } else {
    parenStatusEl.setAttribute("data-state", "error");
    if (res.kind === "unclosed") {
      parenStatusEl.textContent = dict.parensUnclosed(res.ch, res.line);
    } else if (res.kind === "unexpected") {
      parenStatusEl.textContent = dict.parensUnexpected(res.ch, res.line);
    } else {
      parenStatusEl.textContent = dict.parensMismatch(res.ch, res.expected, res.line);
    }
  }
}

function updateMiniRulesEngineState(preset) {
  if (!preset || preset.id !== "mini_rules") {
    restoreCanonicalBtn.hidden = true;
    return;
  }
  const canonical = isMiniRulesCanonical(preset);
  restoreCanonicalBtn.hidden = canonical;
  setEnginePill(canonical ? "specialized" : "live");
  updateDownloadLinks(preset);
  badgeBytes.textContent = `${(canonical ? preset.wasmBytes : preset.runnerWasmBytes).toLocaleString()} B`;
  const targetWat = canonical ? preset.wat : (preset.runnerWat || preset.wat);
  if (targetWat !== currentWatRelPath) {
    loadWatPreview(targetWat);
  }
}

function parseWatFunctions(lines) {
  const funcs = [];
  const re = /^\s*\(func\b(?:\s+(\$[^\s()]+))?/;
  for (let i = 0; i < lines.length; i += 1) {
    const m = lines[i].match(re);
    if (m) {
      const name = m[1] || `(func #${funcs.length})`;
      funcs.push({ line: i + 1, label: `${name} (Ln ${i + 1})` });
    }
  }
  return funcs;
}

function populateWatFuncSelect() {
  const prevVal = watFuncSelect.value;
  watFuncSelect.textContent = "";
  const allOpt = document.createElement("option");
  allOpt.value = "";
  allOpt.textContent = t().watAllOption;
  watFuncSelect.appendChild(allOpt);
  for (let i = 0; i < currentWatFuncs.length; i += 1) {
    const fn = currentWatFuncs[i];
    const opt = document.createElement("option");
    opt.value = String(fn.line);
    opt.textContent = fn.label;
    watFuncSelect.appendChild(opt);
  }
  if (prevVal) {
    watFuncSelect.value = prevVal;
  }
}

function renderWatView() {
  const total = currentWatLines.length;
  const dict = t();
  if (total === 0) {
    watMeta.textContent = "";
    return;
  }
  const query = (watFilterInput.value || "").trim().toLowerCase();
  if (query) {
    const matches = [];
    let matchedCount = 0;
    for (let i = 0; i < total; i += 1) {
      if (currentWatLines[i].toLowerCase().includes(query)) {
        matchedCount += 1;
        if (matches.length < WAT_FILTER_CAP) {
          matches.push(`${String(i + 1).padStart(5, " ")}: ${currentWatLines[i]}`);
        }
      }
    }
    watPre.textContent = matches.join("\n") || "(no matching lines)";
    watMeta.textContent = dict.watMetaFilter(matchedCount, matches.length, total, query);
    return;
  }
  const selectedLine = parseInt(watFuncSelect.value, 10);
  if (Number.isFinite(selectedLine) && selectedLine > 0) {
    const startIdx = Math.max(0, selectedLine - 1);
    const endIdx = Math.min(total, startIdx + WAT_FUNC_WINDOW);
    const fnObj = currentWatFuncs.find((f) => f.line === selectedLine);
    watPre.textContent = currentWatLines.slice(startIdx, endIdx).join("\n");
    watMeta.textContent = dict.watMetaFunc(startIdx + 1, endIdx, total, fnObj ? fnObj.label : `Ln ${selectedLine}`);
    return;
  }
  if (watShowFull || total <= WAT_DEFAULT_WINDOW) {
    watPre.textContent = currentWatLines.join("\n");
    watMeta.textContent = dict.watMetaFull(total);
  } else {
    watPre.textContent = currentWatLines.slice(0, WAT_DEFAULT_WINDOW).join("\n");
    watMeta.textContent = dict.watMetaWindow(WAT_DEFAULT_WINDOW, total);
  }
}

async function fetchFullText(relPath) {
  if (!relPath) {
    return "";
  }
  if (previewCache.has(relPath)) {
    return previewCache.get(relPath);
  }
  const resp = await fetch(`./${relPath}`);
  if (!resp.ok) {
    throw new Error(`Failed to load ./${relPath}: HTTP ${resp.status}`);
  }
  const full = await resp.text();
  previewCache.set(relPath, full);
  return full;
}

async function loadWatPreview(relPath) {
  currentWatRelPath = relPath;
  watPre.textContent = "Loading WAT preview...";
  try {
    const full = await fetchFullText(relPath);
    if (currentWatRelPath !== relPath) {
      return;
    }
    currentWatLines = full.split("\n");
    currentWatFuncs = parseWatFunctions(currentWatLines);
    watShowFull = false;
    watToggleFullBtn.textContent = t().watShowFull;
    populateWatFuncSelect();
    renderWatView();
  } catch (err) {
    currentWatLines = [];
    currentWatFuncs = [];
    populateWatFuncSelect();
    watMeta.textContent = "";
    watPre.textContent = err instanceof Error ? err.message : String(err);
  }
}

function buildJsHostSnippet(preset) {
  if (preset.id === "discount") {
    return [
      "// Minimal 0-import Wasm32 host call (no external runtime)",
      `const bytes = await (await fetch("./${preset.wasm}")).arrayBuffer();`,
      "const { instance } = await WebAssembly.instantiate(bytes, {});",
      "const ex = instance.exports;",
      "const ctx = ex.discount_ctx_create(8192, 1000n);",
      "const price = ex.discount_eval_discount(ctx, 2n, 1000n); // 800n",
    ].join("\n");
  }
  if (preset.id === "mini_rules") {
    return [
      "// Minimal :wasm-js host call (Futamura-specialized mini_rules.wasm)",
      'import { createProteusHost } from "./proteus-wasm-host.js";',
      "const host = createProteusHost({ maxOutputBytes: 64 * 1024 });",
      `const bytes = await (await fetch("./${preset.wasm}")).arrayBuffer();`,
      "const { instance } = await WebAssembly.instantiate(bytes, host.imports);",
      "host.setMemory(instance.exports.memory);",
      "const ctx = instance.exports.mini_rules_ctx_create(8192, 1000n);",
      "const verdict = instance.exports.mini_rules_eval_rule(ctx, 503n, 250n, 443n, 1n); // 2n (ALERT)",
    ].join("\n");
  }
  return [
    "// Minimal :wasm-js host call (scheme_eval.wasm)",
    'import { createProteusHost } from "./proteus-wasm-host.js";',
    'const host = createProteusHost({ stdin: "#!fuel=100000\\n(+ 1 1)" });',
    `const bytes = await (await fetch("./${preset.wasm}")).arrayBuffer();`,
    "const { instance } = await WebAssembly.instantiate(bytes, host.imports);",
    "host.setMemory(instance.exports.memory);",
    "const exitCode = instance.exports.proteus_main();",
    "const stdout = host.getStdout();",
  ].join("\n");
}

async function loadPresetPreviews(preset) {
  const activeBytes = preset.id === "mini_rules" && !isMiniRulesCanonical(preset)
    ? preset.runnerWasmBytes
    : preset.wasmBytes;
  badgeBytes.textContent = `${activeBytes.toLocaleString()} B`;
  badgeImports.textContent = `${preset.imports.length} imports`;
  updateDownloadLinks(preset);

  const watTarget = preset.id === "mini_rules" && !isMiniRulesCanonical(preset)
    ? (preset.runnerWat || preset.wat)
    : preset.wat;
  watFuncSelect.value = "";
  watFilterInput.value = "";

  lirPre.textContent = "Loading IR / Residual preview...";
  abiPre.textContent = "Loading C Header / JS host preview...";

  const tasks = [
    loadWatPreview(watTarget),
    fetchFullText(preset.residual || preset.lir).then((txt) => {
      const clipped = txt.length > 40000
        ? `${txt.slice(0, 40000)}\n\n... (truncated at 40000 chars of ${txt.length} total)`
        : txt;
      lirPre.textContent = preset.grammarText
        ? `=== PEG Grammar (rules.peg) ===\n${preset.grammarText}\n\n=== Residual Scheme (Direct Cogen) ===\n${clipped}`
        : clipped;
    }).catch((err) => {
      lirPre.textContent = err instanceof Error ? err.message : String(err);
    }),
    (async () => {
      const jsSnippet = buildJsHostSnippet(preset);
      if (preset.header) {
        try {
          const hdr = await fetchFullText(preset.header);
          currentAbiText = `/* === ${basenameOf(preset.header)} (auto-generated C99 ABI) === */\n${hdr}\n/* === Minimal JavaScript Host Call === */\n${jsSnippet}`;
        } catch (err) {
          currentAbiText = `${err instanceof Error ? err.message : String(err)}\n\n${jsSnippet}`;
        }
      } else {
        currentAbiText = `// No C header for this preset (use --target=c-lib or export).\n\n${jsSnippet}`;
      }
      abiPre.textContent = currentAbiText;
    })(),
  ];

  await Promise.all(tasks);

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

function renderPresetSnippets(preset) {
  snippetsContainer.textContent = "";
  if (!preset) return;
  const list = t().snippets[preset.id] || [];
  for (let i = 0; i < list.length; i += 1) {
    const item = list[i];
    const btn = document.createElement("button");
    btn.className = "btn btn-ghost pg-snippet-btn";
    btn.type = "button";
    btn.textContent = item.label;
    btn.setAttribute("data-snippet", item.id);
    btn.addEventListener("click", () => {
      applySnippet(item.id);
    });
    snippetsContainer.appendChild(btn);
  }
}

function syncRulesFormFromRaw() {
  const nums = (inputField.value || "").trim().match(/-?\d+/g);
  if (!nums || nums.length < 4) return;
  ruleStatusEl.value = nums[0];
  ruleLatencyEl.value = nums[1];
  rulePortEl.value = nums[2];
  ruleExtEl.value = nums[3] === "0" ? "0" : "1";
}

function syncRawFromRulesForm() {
  const s = parseInt(ruleStatusEl.value, 10) || 0;
  const l = parseInt(ruleLatencyEl.value, 10) || 0;
  const p = parseInt(rulePortEl.value, 10) || 0;
  const e = ruleExtEl.value === "0" ? 0 : 1;
  inputField.value = `${s} ${l} ${p} ${e}`;
}

function syncDiscountFormFromRaw() {
  const text = (inputField.value || "").trim();
  const tierMatch = text.match(/\btier\s*=\s*(-?\d+)/i);
  const amtMatch = text.match(/\bamount\s*=\s*(-?\d+)/i);
  const payMatch = text.match(/\bpayload\s*=\s*(\S+)/i);
  if (tierMatch) dcTierEl.value = tierMatch[1];
  if (amtMatch) dcAmountEl.value = amtMatch[1];
  if (payMatch) dcPayloadEl.value = payMatch[1];
}

function syncRawFromDiscountForm() {
  const tier = parseInt(dcTierEl.value, 10) || 0;
  const amount = parseInt(dcAmountEl.value, 10) || 0;
  const payload = (dcPayloadEl.value || "").trim().replace(/\s+/g, "-") || "proteus-wasm";
  inputField.value = `tier=${tier} amount=${amount} payload=${payload}`;
}

function renderVerdictBanner(verdict) {
  lastVerdict = verdict;
  if (!verdict) {
    verdictBanner.hidden = true;
    return;
  }
  verdictBanner.hidden = false;
  verdictBanner.setAttribute("data-verdict", verdict.label || "VALUE");
  verdictBanner.textContent = `${t().verdictPrefix} ${verdict.label} (${verdict.code})`;
}

function renderBoundsTable(checks) {
  lastChecks = checks;
  if (!Array.isArray(checks) || checks.length === 0) {
    boundsWrap.hidden = true;
    boundsBody.textContent = "";
    return;
  }
  boundsWrap.hidden = false;
  boundsBody.textContent = "";
  for (let i = 0; i < checks.length; i += 1) {
    const chk = checks[i];
    const tr = document.createElement("tr");

    const tdLabel = document.createElement("td");
    tdLabel.textContent = chk.label;

    const tdActual = document.createElement("td");
    tdActual.className = "pg-mono-cell";
    tdActual.textContent = String(chk.actual);

    const tdExpected = document.createElement("td");
    tdExpected.className = "pg-mono-cell";
    tdExpected.textContent = String(chk.expected);

    const tdStatus = document.createElement("td");
    const badge = document.createElement("span");
    badge.className = "pg-pass-badge";
    badge.setAttribute("data-pass", chk.pass ? "true" : "false");
    badge.textContent = chk.pass ? "PASS" : "FAIL";
    tdStatus.appendChild(badge);

    tr.appendChild(tdLabel);
    tr.appendChild(tdActual);
    tr.appendChild(tdExpected);
    tr.appendChild(tdStatus);
    boundsBody.appendChild(tr);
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
  if (msg.engineKind) {
    setEnginePill(msg.engineKind);
  }
  if (msg.mode) {
    modeLabel.textContent = msg.mode;
  }
  stdoutPre.textContent = msg.stdout || "";
  if (msg.ok) {
    setStatus("ok", "ok");
    resultPre.setAttribute("data-state", "ok");
    resultPre.textContent = msg.result || "(void)";
  } else {
    setStatus("error", "error");
    resultPre.setAttribute("data-state", "error");
    resultPre.textContent = msg.error || msg.stderr || "Execution failed";
  }

  renderVerdictBanner(msg.verdict || null);
  renderBoundsTable(msg.checks || null);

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

function renderPresetOptions() {
  if (!manifest || !Array.isArray(manifest.presets)) return;
  const lang = getLang();
  const prevId = presetSelect.value;
  presetSelect.textContent = "";
  for (let i = 0; i < manifest.presets.length; i += 1) {
    const p = manifest.presets[i];
    const opt = document.createElement("option");
    opt.value = p.id;
    opt.textContent = lang === "en" ? p.titleEn : p.titleJa;
    presetSelect.appendChild(opt);
  }
  if (prevId && manifest.presets.some((p) => p.id === prevId)) {
    presetSelect.value = prevId;
  }
}

function renderLocalizedUI() {
  const dict = t();
  const lang = getLang();
  const preset = getCurrentPreset();

  renderPresetOptions();
  if (preset) {
    presetDesc.textContent = lang === "en" ? (preset.descEn || "") : (preset.descJa || "");
    renderPresetSnippets(preset);
    if (preset.id === "mini_rules") {
      inputLabel.textContent = dict.rawInputRules;
    } else if (preset.id === "discount") {
      inputLabel.textContent = dict.rawInputDiscount;
    }
  }

  restoreCanonicalBtn.textContent = dict.restoreCanonical;
  readOnlyPill.textContent = dict.readOnlyPill;
  readOnlyBanner.textContent = dict.readOnlyBanner;
  copySourceBtn.textContent = dict.copy;
  copyWatBtn.textContent = dict.copy;
  copyLirBtn.textContent = dict.copy;
  copyAbiBtn.textContent = dict.copy;
  watFilterInput.setAttribute("placeholder", dict.watFilterPlaceholder);
  watToggleFullBtn.textContent = watShowFull ? dict.watShowWindow : dict.watShowFull;
  boundsTitle.textContent = dict.boundsTitle;
  thCheck.textContent = dict.thCheck;
  thActual.textContent = dict.thActual;
  thExpected.textContent = dict.thExpected;
  thStatus.textContent = dict.thStatus;

  setStatus(lastStatusState, lastStatusKey);
  setEnginePill(lastEngineKind);
  populateWatFuncSelect();
  renderWatView();
  updateCursorAndParens();
  if (lastVerdict) {
    renderVerdictBanner(lastVerdict);
  }
}

function applyPresetDefaults(preset) {
  const readOnly = Boolean(preset.readOnlySource);
  sourceArea.value = preset.defaultSource || "";
  sourceArea.readOnly = readOnly;
  readOnlyPill.hidden = !readOnly;
  readOnlyBanner.hidden = !readOnly;
  inputField.value = preset.defaultInput || "";
  fuelInput.value = String(preset.defaultFuel || 100000);

  inputRulesWrap.hidden = preset.id !== "mini_rules";
  inputDiscountWrap.hidden = preset.id !== "discount";
  inputRow.hidden = preset.id === "scheme";

  if (preset.id === "mini_rules") {
    syncRulesFormFromRaw();
  } else if (preset.id === "discount") {
    syncDiscountFormFromRaw();
  }

  restoreCanonicalBtn.hidden = true;
  renderVerdictBanner(null);
  renderBoundsTable(null);
  setEnginePill(computeEngineKind(preset));
  renderLocalizedUI();
  updateLineNumbers();
  updateCursorAndParens();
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
  resultPre.setAttribute("data-state", "idle");
  setRunning(true);

  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) {
      return;
    }
    activeReqId = 0;
    spawnWorker();
    setRunning(false);
    setStatus("error", "timeout");
    badgeElapsed.textContent = `>${timeoutMs} ms`;
    resultPre.setAttribute("data-state", "error");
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
  const preset = getCurrentPreset();
  if (!preset) return;

  if (preset.id === "scheme") {
    if (kind === "add") {
      sourceArea.value = "(+ 1 1)";
      fuelInput.value = "10000";
    } else if (kind === "fib") {
      sourceArea.value = preset.defaultSource;
      fuelInput.value = "100000";
    } else if (kind === "closure") {
      sourceArea.value = [
        "(define (make-adder k)",
        "  (lambda (x) (+ k x)))",
        "",
        "(define add10 (make-adder 10))",
        '(display "add10(32) = ")',
        "(display (add10 32))",
        "(newline)",
        "(add10 32)",
      ].join("\n");
      fuelInput.value = "10000";
    } else if (kind === "loop-fuel") {
      sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
      fuelInput.value = "200";
    } else if (kind === "loop-timeout") {
      sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
      fuelInput.value = "0";
      timeoutInput.value = "1000";
    }
  } else if (preset.id === "mini_rules") {
    if (kind === "mr-alert") {
      sourceArea.value = preset.canonicalSource;
      inputField.value = "503 250 443 1";
    } else if (kind === "mr-drop") {
      sourceArea.value = preset.canonicalSource;
      inputField.value = "200 10 22 1";
    } else if (kind === "mr-allow") {
      sourceArea.value = preset.canonicalSource;
      inputField.value = "200 10 443 0";
    } else if (kind === "mr-live") {
      sourceArea.value = "(status == 200 && latency < 50) ? 0 : (is_external == 1) ? 1 : 2";
      inputField.value = "200 120 443 1";
    }
    syncRulesFormFromRaw();
    updateMiniRulesEngineState(preset);
  } else if (preset.id === "discount") {
    if (kind === "dc-gold") {
      inputField.value = "tier=2 amount=1000 payload=proteus-wasm";
    } else if (kind === "dc-silver") {
      inputField.value = "tier=1 amount=1000 payload=proteus-wasm";
    } else if (kind === "dc-regular") {
      inputField.value = "tier=0 amount=1000 payload=proteus-wasm";
    }
    syncDiscountFormFromRaw();
  }

  updateLineNumbers();
  updateCursorAndParens();
  runCurrent();
}

function handleTabIndent(event) {
  if (sourceArea.readOnly) return;
  event.preventDefault();
  const val = sourceArea.value;
  const start = sourceArea.selectionStart;
  const end = sourceArea.selectionEnd;

  if (!event.shiftKey && start === end) {
    sourceArea.value = val.slice(0, start) + "  " + val.slice(end);
    sourceArea.selectionStart = start + 2;
    sourceArea.selectionEnd = start + 2;
  } else {
    const lineStart = val.lastIndexOf("\n", start - 1) + 1;
    const blockEnd = val.indexOf("\n", end);
    const sliceEnd = blockEnd === -1 ? val.length : blockEnd;
    const lines = val.slice(lineStart, sliceEnd).split("\n");
    let deltaStart = 0;
    let deltaTotal = 0;

    const updated = lines.map((ln, idx) => {
      if (event.shiftKey) {
        if (ln.startsWith("  ")) {
          if (idx === 0) deltaStart = -2;
          deltaTotal -= 2;
          return ln.slice(2);
        }
        if (ln.startsWith(" ")) {
          if (idx === 0) deltaStart = -1;
          deltaTotal -= 1;
          return ln.slice(1);
        }
        return ln;
      }
      if (idx === 0) deltaStart = 2;
      deltaTotal += 2;
      return "  " + ln;
    });

    sourceArea.value = val.slice(0, lineStart) + updated.join("\n") + val.slice(sliceEnd);
    sourceArea.selectionStart = Math.max(lineStart, start + deltaStart);
    sourceArea.selectionEnd = Math.max(sourceArea.selectionStart, end + deltaTotal);
  }
  updateLineNumbers();
  updateCursorAndParens();
  updateMiniRulesEngineState(getCurrentPreset());
}

async function init() {
  spawnWorker();
  const resp = await fetch("./playground-assets/manifest.json");
  if (!resp.ok) {
    setStatus("error", "loadError");
    resultPre.setAttribute("data-state", "error");
    resultPre.textContent = `Failed to load manifest.json: HTTP ${resp.status}`;
    return;
  }
  manifest = await resp.json();
  renderPresetOptions();
  const first = manifest.presets[0];
  if (first) {
    applyPresetDefaults(first);
    runCurrent();
  }
}

document.addEventListener("proteus:langchange", renderLocalizedUI);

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
    resultPre.setAttribute("data-state", "idle");
    setStatus("idle", "ready");
  }
});

restoreCanonicalBtn.addEventListener("click", () => {
  const preset = getCurrentPreset();
  if (preset && preset.id === "mini_rules") {
    sourceArea.value = preset.canonicalSource || "";
    updateLineNumbers();
    updateCursorAndParens();
    updateMiniRulesEngineState(preset);
    runCurrent();
  }
});

sourceArea.addEventListener("input", () => {
  updateLineNumbers();
  updateCursorAndParens();
  updateMiniRulesEngineState(getCurrentPreset());
});
sourceArea.addEventListener("scroll", () => {
  gutterPre.scrollTop = sourceArea.scrollTop;
});
sourceArea.addEventListener("click", updateCursorAndParens);
sourceArea.addEventListener("keyup", updateCursorAndParens);
sourceArea.addEventListener("keydown", (event) => {
  if ((event.ctrlKey || event.metaKey) && event.key === "Enter") {
    event.preventDefault();
    runCurrent();
  } else if (event.key === "Tab") {
    handleTabIndent(event);
  }
});

const ruleFields = [ruleStatusEl, ruleLatencyEl, rulePortEl, ruleExtEl];
for (let i = 0; i < ruleFields.length; i += 1) {
  ruleFields[i].addEventListener("change", syncRawFromRulesForm);
  ruleFields[i].addEventListener("input", syncRawFromRulesForm);
  ruleFields[i].addEventListener("keydown", (e) => {
    if (e.key === "Enter") {
      syncRawFromRulesForm();
      runCurrent();
    }
  });
}

const dcFields = [dcTierEl, dcAmountEl, dcPayloadEl];
for (let i = 0; i < dcFields.length; i += 1) {
  dcFields[i].addEventListener("change", syncRawFromDiscountForm);
  dcFields[i].addEventListener("input", syncRawFromDiscountForm);
  dcFields[i].addEventListener("keydown", (e) => {
    if (e.key === "Enter") {
      syncRawFromDiscountForm();
      runCurrent();
    }
  });
}

inputField.addEventListener("input", () => {
  const preset = getCurrentPreset();
  if (!preset) return;
  if (preset.id === "mini_rules") {
    syncRulesFormFromRaw();
  } else if (preset.id === "discount") {
    syncDiscountFormFromRaw();
  }
});

watFuncSelect.addEventListener("change", () => {
  watFilterInput.value = "";
  renderWatView();
});
watFilterInput.addEventListener("input", renderWatView);
watToggleFullBtn.addEventListener("click", () => {
  watShowFull = !watShowFull;
  watFuncSelect.value = "";
  watFilterInput.value = "";
  watToggleFullBtn.textContent = watShowFull ? t().watShowWindow : t().watShowFull;
  renderWatView();
});

copySourceBtn.addEventListener("click", () => copyToClipboard(sourceArea.value, copySourceBtn));
copyWatBtn.addEventListener("click", () => copyToClipboard(currentWatLines.join("\n"), copyWatBtn));
copyLirBtn.addEventListener("click", () => copyToClipboard(lirPre.textContent, copyLirBtn));
copyAbiBtn.addEventListener("click", () => copyToClipboard(currentAbiText, copyAbiBtn));

const pipeBtns = document.querySelectorAll(".pg-pipe-btn[data-pipe-target]");
for (let i = 0; i < pipeBtns.length; i += 1) {
  pipeBtns[i].addEventListener("click", () => {
    const target = pipeBtns[i].getAttribute("data-pipe-target");
    if (target === "editor") {
      sourceArea.focus();
      sourceArea.scrollIntoView({ behavior: "smooth", block: "center" });
    } else if (target) {
      const tab = document.getElementById(target);
      if (tab) {
        tab.click();
        tab.focus();
      }
    }
  });
}

init().catch((err) => {
  setStatus("error", "initError");
  resultPre.setAttribute("data-state", "error");
  resultPre.textContent = err instanceof Error ? err.message : String(err);
});
