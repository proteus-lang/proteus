const presetSelect = document.getElementById("pg-preset");
const runBtn = document.getElementById("pg-run");
const compileBtn = document.getElementById("pg-compile");
const resetBtn = document.getElementById("pg-reset");
const shareBtn = document.getElementById("pg-share");
const shareNotice = document.getElementById("pg-share-notice");
const fuelInput = document.getElementById("pg-fuel");
const timeoutInput = document.getElementById("pg-timeout");
const presetDesc = document.getElementById("pg-preset-desc");
const enginePill = document.getElementById("pg-engine-pill");
const restoreCanonicalBtn = document.getElementById("pg-restore-canonical");
const snippetsContainer = document.getElementById("pg-snippets");

const tourTitleEl = document.getElementById("pg-tour-title");
const tourProgressEl = document.getElementById("pg-tour-progress");
const tourStepBtns = [
  document.getElementById("pg-tour-s1"),
  document.getElementById("pg-tour-s2"),
  document.getElementById("pg-tour-s3"),
  document.getElementById("pg-tour-s4"),
];

const benchCard = document.getElementById("pg-bench-card");
const benchTitleEl = document.getElementById("pg-bench-title");
const benchParityEl = document.getElementById("pg-bench-parity");
const benchItersLbl = document.getElementById("pg-bench-iters-lbl");
const benchItersSelect = document.getElementById("pg-bench-iters");
const benchRunBtn = document.getElementById("pg-bench-run");
const benchSummaryEl = document.getElementById("pg-bench-summary");
const benchBarsWrap = document.getElementById("pg-bench-bars");
const benchSizeLbl = document.getElementById("pg-bench-size-lbl");
const benchTimeLbl = document.getElementById("pg-bench-time-lbl");
const barSizeSpec = document.getElementById("pg-bar-size-spec");
const barSizeGen = document.getElementById("pg-bar-size-gen");
const valSizeSpec = document.getElementById("pg-val-size-spec");
const valSizeGen = document.getElementById("pg-val-size-gen");
const barTimeSpec = document.getElementById("pg-bar-time-spec");
const barTimeGen = document.getElementById("pg-bar-time-gen");
const valTimeSpec = document.getElementById("pg-val-time-spec");
const valTimeGen = document.getElementById("pg-val-time-gen");

const cliTitleEl = document.getElementById("pg-cli-title");
const copyCliBtn = document.getElementById("pg-copy-cli");
const cliCodeEl = document.getElementById("pg-cli-code");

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
const fallbackWrap = document.getElementById("pg-fallback-wrap");
const fallbackNoteEl = document.getElementById("pg-fallback-note");
const fallbackVmBtn = document.getElementById("pg-fallback-vm");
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
    compiling: "コンパイル中...",
    compileBtn: "Wasm にコンパイル",
    ok: "OK",
    error: "エラー",
    timeout: "タイムアウト",
    workerError: "Worker エラー",
    loadError: "読込エラー",
    initError: "初期化エラー",
    copy: "コピー",
    copied: "コピー済み",
    copyUnavailable: "コピー不可",
    restoreCanonical: "標準ルールに戻す（専用 Wasm を使用）",
    fallbackVmBtn: "Scheme VM (R7RS) で実行",
    fallbackVmNote: "Wasm コンパイルに失敗しました（Wasm32 MVP 非対応の call/cc や構文・未定義エラー等）。",
    loopFuelNote: "最大ステップ数 (Fuel) は VM 実行時に適用されます（Wasm コンパイル実行は Timeout で停止）。",
    readOnlyPill: "参照のみ",
    readOnlyBanner: "このプリセットは事前コンパイル済みの外部依存ゼロ (0-import) Wasm32 ライブラリを実行します。下の tier / amount / payload を変更して実行してください。",
    rawInputRules: "引数テキスト（直接編集: status latency port is_external）",
    rawInputDiscount: "引数テキスト（直接編集: tier=... amount=... payload=...）",
    parensOk: "括弧: 均衡 ✓",
    parensUnclosed: (ch, ln) => `未閉鎖 '${ch}' (Ln ${ln})`,
    parensUnexpected: (ch, ln) => `余剰 '${ch}' (Ln ${ln})`,
    parensMismatch: (got, exp, ln) => `不一致 '${got}' (期待 '${exp}', Ln ${ln})`,
    engineLabels: {
      "wasm-js": "VM 実行モード (R7RS)",
      specialized: (sz) => (sz ? `ルール専用 Wasm（事前特化 · ${sz}）` : "ルール専用 Wasm（事前特化）"),
      live: (sz) => (sz ? `汎用ライブ評価器 (${sz})` : "汎用ライブ評価器"),
      compiled: "ブラウザ内生成 Wasm32",
      "zero-import": "外部依存ゼロ (0-import C ABI)",
    },
    share: "共有",
    shareCopied: "リンクコピー済",
    shareLoaded: "共有リンクから状態を復元しました。",
    shareFuelClamped: "共有リンクから復元しました（安全のため最大ステップ数 (Fuel) を 1..100,000 に制限しました）。",
    tourTitle: "3 分体験ガイド（Try Next）",
    tourSteps: [
      "1. 高階関数 Scheme 実行",
      "2. ステップ上限 / タイムアウト隔離",
      "3. 専用 Wasm 速度比較ベンチ",
      "4. 独立ライブラリ & 安全性テスト",
    ],
    benchTitle: "汎用評価器 vs ルール専用 Wasm 速度比較（二村射影）",
    benchIters: "反復回数",
    benchRun: "対決実行",
    benchSizeLbl: "Wasm32 バイナリサイズ比較（小さいほど優秀）",
    benchTimeLbl: "実行時間比較（短いほど高速）",
    benchHint: "同じルールを汎用評価器と事前特化（二村射影）済み専用 Wasm で連続評価してサイズ・速度を比較します。",
    benchRunning: "Web Worker 上でベンチマーク計測中...",
    benchSummary: (iters, sizeRatio, speedup) =>
      `${iters.toLocaleString()} 回評価: サイズ ${sizeRatio}× 小型化 · 速度 ${speedup}× 高速化`,
    benchParityPass: "判定一致 PASS",
    benchParityFail: "判定不一致 FAIL",
    cliTitle: "ローカル CLI で再現する（proteus コマンド）",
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
        { id: "hof", label: "高階関数 (map/filter/fold)" },
        { id: "qsort", label: "クイックソート" },
        { id: "tak", label: "竹内関数 (再帰・GC負荷)" },
        { id: "macro", label: "衛生的マクロ (syntax-rules)" },
        { id: "library", label: "モジュール定義 (define-library)" },
        { id: "tower", label: "多倍長整数・分数 (50!)" },
        { id: "guard", label: "例外処理と多値 (guard/values)" },
        { id: "loop-fuel", label: "無限ループ (ステップ上限)" },
        { id: "loop-timeout", label: "無限ループ (タイムアウト)" },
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
    compiling: "Compiling...",
    compileBtn: "Compile → Wasm",
    ok: "OK",
    error: "Error",
    timeout: "Timeout",
    workerError: "Worker Error",
    loadError: "Load Error",
    initError: "Init Error",
    copy: "Copy",
    copied: "Copied",
    copyUnavailable: "Unavailable",
    restoreCanonical: "Restore default specialized rule",
    fallbackVmBtn: "Run in Scheme VM (R7RS)",
    fallbackVmNote: "Live Wasm compile failed (e.g., Wasm32 MVP unsupported call/cc, syntax, or unbound symbol).",
    loopFuelNote: "Step Limit (Fuel) applies to VM execution; compiled Wasm execution is bounded by Timeout.",
    readOnlyPill: "Read-only",
    readOnlyBanner: "This preset runs a pre-compiled standalone Wasm32 library (0 imports). Change tier / amount / payload below to test it.",
    rawInputRules: "Arguments (Raw: status latency port is_external)",
    rawInputDiscount: "Arguments (Raw: tier=... amount=... payload=...)",
    parensOk: "Parens: Balanced ✓",
    parensUnclosed: (ch, ln) => `Unclosed '${ch}' (Ln ${ln})`,
    parensUnexpected: (ch, ln) => `Unexpected '${ch}' (Ln ${ln})`,
    parensMismatch: (got, exp, ln) => `Mismatch '${got}' (expected '${exp}', Ln ${ln})`,
    engineLabels: {
      "wasm-js": "VM Mode (R7RS)",
      specialized: (sz) => (sz ? `Specialized Rule Wasm (${sz})` : "Specialized Rule Wasm"),
      live: (sz) => (sz ? `Live Rule Evaluator (${sz})` : "Live Rule Evaluator"),
      compiled: "Live-Compiled Wasm32",
      "zero-import": "Standalone (0-import C ABI)",
    },
    share: "Share",
    shareCopied: "Link Copied",
    shareLoaded: "Loaded shared playground state from URL hash.",
    shareFuelClamped: "Loaded from URL hash (step limit clamped to 1..100,000 for safety).",
    tourTitle: "3-Minute Guided Tour (Try Next)",
    tourSteps: [
      "1. Higher-Order Scheme",
      "2. Step Limit / Timeout Sandbox",
      "3. Specialized Wasm Benchmark",
      "4. Standalone Library & Safety",
    ],
    benchTitle: "Generic Evaluator vs Specialized Wasm Benchmark (1st Futamura)",
    benchIters: "Iterations",
    benchRun: "Run Benchmark",
    benchSizeLbl: "Wasm32 Binary Size (smaller is better)",
    benchTimeLbl: "Execution Time (shorter is faster)",
    benchHint: "Evaluates the default rule repeatedly on the generic evaluator vs pre-specialized Wasm32.",
    benchRunning: "Measuring inside Web Worker...",
    benchSummary: (iters, sizeRatio, speedup) =>
      `${iters.toLocaleString()} evals: ${sizeRatio}× smaller binary · ${speedup}× faster execution`,
    benchParityPass: "Verdict Parity PASS",
    benchParityFail: "Verdict Mismatch FAIL",
    cliTitle: "Reproduce Locally with Proteus CLI",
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
        { id: "hof", label: "Higher-Order (map/filter/fold)" },
        { id: "qsort", label: "Quicksort" },
        { id: "tak", label: "Takeuchi Rec (GC Stress)" },
        { id: "macro", label: "Hygienic Macro (syntax-rules)" },
        { id: "library", label: "Module (define-library)" },
        { id: "tower", label: "Bignum & Rational (50!)" },
        { id: "guard", label: "Exceptions & Multi-Value" },
        { id: "loop-fuel", label: "Infinite Loop (Step Limit)" },
        { id: "loop-timeout", label: "Infinite Loop (Timeout)" },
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
const SHARE_MAX_HASH = 16384;
const SHARE_MAX_SOURCE = 8192;
const SHARE_MAX_INPUT = 1024;
const SHARE_MAX_FUEL = 100000;

let manifest = null;
let worker = null;
let nextReqId = 1;
let pendingTimer = null;
let activeReqId = 0;
let lastStatusKey = "ready";
let lastStatusState = "idle";
let lastEngineKind = "wasm-js";
let lastWasmBytes = null;
let lastImportCount = null;
let lastVerdict = null;
let lastChecks = null;
let lastBenchResult = null;
let lastShareNoticeKey = "";
let currentWatRelPath = "";
let currentWatLines = [];
let currentWatFuncs = [];
let watShowFull = false;
let currentAbiText = "";
let liveWasmBlobUrl = null;
let liveWatBlobUrl = null;
let lastLiveCogen = null;
const completedTourSteps = new Set();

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

function formatBytes(bytes) {
  if (!Number.isFinite(bytes) || bytes < 0) {
    return "— B";
  }
  const n = Math.floor(bytes);
  if (n < 1024) {
    return `${n.toLocaleString()} B`;
  }
  if (n < 1048576) {
    return `${(n / 1024).toFixed(1)} KB (${n.toLocaleString()} B)`;
  }
  return `${(n / 1048576).toFixed(2)} MB (${n.toLocaleString()} B)`;
}

function formatImports(count) {
  const isEn = getLang() === "en";
  if (!Number.isFinite(count) || count < 0) {
    return isEn ? "— imports" : "外部依存: —";
  }
  const n = Math.floor(count);
  if (n === 0) {
    return isEn ? "0 imports (standalone)" : "外部依存ゼロ (0)";
  }
  return isEn ? `${n} imports` : `外部依存: ${n} 件`;
}

function setMetrics(bytes, importCount) {
  if (bytes !== undefined && Number.isFinite(bytes) && bytes >= 0) {
    lastWasmBytes = bytes;
  }
  if (importCount !== undefined && Number.isFinite(importCount) && importCount >= 0) {
    lastImportCount = importCount;
  }
  badgeBytes.textContent = formatBytes(lastWasmBytes);
  badgeImports.textContent = formatImports(lastImportCount);
}

function setEnginePill(kind) {
  lastEngineKind = kind;
  enginePill.setAttribute("data-engine", kind);
  const labelDef = t().engineLabels[kind];
  if (typeof labelDef === "function") {
    let sizeText = "";
    const mr = manifest && Array.isArray(manifest.presets)
      ? manifest.presets.find((p) => p.id === "mini_rules")
      : null;
    if (mr) {
      if (kind === "specialized" && Number.isFinite(mr.wasmBytes)) {
        sizeText = formatBytes(mr.wasmBytes);
      } else if (kind === "live" && Number.isFinite(mr.runnerWasmBytes)) {
        sizeText = formatBytes(mr.runnerWasmBytes);
      }
    }
    enginePill.textContent = labelDef(sizeText);
  } else {
    enginePill.textContent = labelDef || kind;
  }
}

function revokeLiveBlobUrls() {
  if (liveWasmBlobUrl) {
    URL.revokeObjectURL(liveWasmBlobUrl);
    liveWasmBlobUrl = null;
  }
  if (liveWatBlobUrl) {
    URL.revokeObjectURL(liveWatBlobUrl);
    liveWatBlobUrl = null;
  }
}

function setRunning(running, statusKey) {
  runBtn.disabled = running;
  compileBtn.disabled = running || Boolean(getCurrentPreset() && getCurrentPreset().readOnlySource);
  if (running) {
    setStatus("running", statusKey || "running");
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
    benchRunBtn.disabled = false;
    if (msg.type === "benchmark") {
      renderBenchmarkResult(msg);
      return;
    }
    if (msg.type === "compile") {
      renderCompileResponse(msg);
      return;
    }
    renderResponse(msg);
  });
  worker.addEventListener("error", (event) => {
    clearPendingTimer();
    setRunning(false);
    benchRunBtn.disabled = false;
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
  revokeLiveBlobUrls();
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

function setLiveDownloadLinks(wasmBase64, watText, baseName) {
  revokeLiveBlobUrls();
  const bin = atob(wasmBase64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    bytes[i] = bin.charCodeAt(i);
  }
  liveWasmBlobUrl = URL.createObjectURL(new Blob([bytes], { type: "application/wasm" }));
  liveWatBlobUrl = URL.createObjectURL(new Blob([watText || ""], { type: "text/plain;charset=utf-8" }));
  dlWasmLink.setAttribute("href", liveWasmBlobUrl);
  dlWasmLink.setAttribute("download", `${baseName}.wasm`);
  dlWatLink.setAttribute("href", liveWatBlobUrl);
  dlWatLink.setAttribute("download", `${baseName}.wat`);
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
  setMetrics(canonical ? preset.wasmBytes : preset.runnerWasmBytes, undefined);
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
    "// Minimal :wasm-js host call (proteus-vm.wasm)",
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
  setMetrics(activeBytes, preset.imports.length);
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
    `Wasm binary: ./${preset.wasm} (${formatBytes(preset.wasmBytes)})`,
    `WAT lines: ${preset.watLines}`,
    `Imports (${preset.imports.length}):`,
    ...(preset.imports.length > 0
      ? preset.imports.map((name) => `  - ${name}`)
      : ["  (none — standalone 0-import Wasm32)"]),
    "",
    "Stage 3 Worker Protocol:",
    '  req: { id, type: "run" | "compile" | "benchmark", preset, source, input, fuelLimit }',
    '  res: { id, ok, stdout, stderr, result, compileMs, runMs, elapsedMs, wasmBytes, imports, exports, wat, lir, residual, error }',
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
  setMetrics(
    msg.wasmBytes > 0 ? msg.wasmBytes : undefined,
    Array.isArray(msg.imports) ? msg.imports.length : undefined
  );
  if (msg.engineKind) {
    setEnginePill(msg.engineKind);
  }
  if (msg.mode) {
    modeLabel.textContent = msg.mode;
  }
  stdoutPre.textContent = msg.stdout || "";
  if (fallbackWrap) fallbackWrap.hidden = true;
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
      `Wasm size: ${formatBytes(msg.wasmBytes)}`,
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

function renderCompileResponse(msg) {
  const preset = getCurrentPreset();
  badgeElapsed.textContent = `Compile ${msg.compileMs} ms · Run ${msg.runMs} ms`;
  setMetrics(
    msg.wasmBytes > 0 ? msg.wasmBytes : undefined,
    Array.isArray(msg.imports) ? msg.imports.length : undefined
  );
  setEnginePill("compiled");
  if (msg.mode) {
    modeLabel.textContent = msg.mode;
  }
  stdoutPre.textContent = msg.stdout || "";
  if (msg.ok) {
    if (fallbackWrap) fallbackWrap.hidden = true;
    setStatus("ok", "ok");
    resultPre.setAttribute("data-state", "ok");
    resultPre.textContent = msg.result || "(void)";
    renderVerdictBanner(msg.verdict || null);
    renderBoundsTable(null);

    currentWatRelPath = "__live_compiled__";
    currentWatLines = (msg.wat || "").split("\n");
    currentWatFuncs = parseWatFunctions(currentWatLines);
    watShowFull = false;
    watToggleFullBtn.textContent = t().watShowFull;
    populateWatFuncSelect();
    renderWatView();

    const lirBody = msg.lir || "";
    if (msg.residual) {
      lirPre.textContent = `=== Live Residual Scheme (Direct Cogen) ===\n${msg.residual}\n\n=== Lowered LIR ===\n${lirBody}`;
    } else {
      lirPre.textContent = lirBody;
    }

    const baseName = preset && preset.id === "mini_rules" ? "mini_rules_live" : "compiled";
    setLiveDownloadLinks(msg.wasmBase64, msg.wat, baseName);

    if (preset && preset.id === "mini_rules") {
      lastLiveCogen = {
        source: sourceArea.value,
        wasmBase64: msg.wasmBase64,
        fields: Array.isArray(msg.fields) ? msg.fields : [],
        bytes: msg.wasmBytes,
      };
    }

    const infoLines = [
      `Mode: ${msg.mode || ""}`,
      `Compile time: ${msg.compileMs} ms | Run time: ${msg.runMs} ms`,
      `Generated Wasm size: ${formatBytes(msg.wasmBytes)}`,
      ...(Array.isArray(msg.fields) && msg.fields.length > 0
        ? [`Specialized fields: ${msg.fields.join(", ")}`]
        : []),
      "",
      `Imports (${msg.imports.length}):`,
      ...(msg.imports.length > 0
        ? msg.imports.map((i) => `  - ${i.module}.${i.name} (${i.kind})`)
        : ["  (none — standalone 0-import Wasm32)"]),
      "",
      `Exports (${msg.exports.length}):`,
      ...msg.exports.map((e) => `  - ${e.name} (${e.kind})`),
    ];
    infoPre.textContent = infoLines.join("\n");
  } else {
    lastLiveCogen = null;
    setStatus("error", "error");
    resultPre.setAttribute("data-state", "error");
    const rawErr = msg.error || msg.stderr || "Compilation failed";
    resultPre.textContent = rawErr.replace(/\b([A-Za-z_][A-Za-z0-9_?!*+\-/]*)\$\d+\b/g, "$1");
    if (fallbackWrap && fallbackNoteEl && fallbackVmBtn) {
      fallbackNoteEl.textContent = t().fallbackVmNote;
      fallbackVmBtn.textContent = t().fallbackVmBtn;
      fallbackWrap.hidden = false;
    }
    renderVerdictBanner(null);
    renderBoundsTable(null);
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

function renderBenchmarkResult(msg) {
  const dict = t();
  if (!msg.ok) {
    setStatus("error", "error");
    benchParityEl.hidden = false;
    benchParityEl.setAttribute("data-pass", "false");
    benchParityEl.textContent = dict.benchParityFail;
    benchSummaryEl.textContent = msg.error || "Benchmark failed";
    benchBarsWrap.hidden = true;
    return;
  }
  lastBenchResult = msg;
  setStatus("ok", "ok");
  badgeElapsed.textContent = `${msg.specialized.elapsedMs} / ${msg.generic.elapsedMs} ms`;
  benchParityEl.hidden = false;
  benchParityEl.setAttribute("data-pass", msg.verdictMatch ? "true" : "false");
  benchParityEl.textContent = msg.verdictMatch ? dict.benchParityPass : dict.benchParityFail;
  benchSummaryEl.textContent = dict.benchSummary(msg.iterations, msg.sizeRatio, msg.speedupRatio);
  benchBarsWrap.hidden = false;

  const maxBytes = Math.max(1, msg.specialized.bytes, msg.generic.bytes);
  barSizeSpec.value = Math.max(2, Math.round((msg.specialized.bytes / maxBytes) * 100));
  barSizeGen.value = Math.max(2, Math.round((msg.generic.bytes / maxBytes) * 100));
  valSizeSpec.textContent = `${msg.specialized.bytes.toLocaleString()} B`;
  valSizeGen.textContent = `${msg.generic.bytes.toLocaleString()} B`;

  const maxMs = Math.max(0.05, msg.specialized.elapsedMs, msg.generic.elapsedMs);
  barTimeSpec.value = Math.max(2, Math.round((msg.specialized.elapsedMs / maxMs) * 100));
  barTimeGen.value = Math.max(2, Math.round((msg.generic.elapsedMs / maxMs) * 100));
  valTimeSpec.textContent = `${msg.specialized.elapsedMs} ms (${msg.specialized.opsPerSec.toLocaleString()} ops/s)`;
  valTimeGen.textContent = `${msg.generic.elapsedMs} ms (${msg.generic.opsPerSec.toLocaleString()} ops/s)`;
}

function runTowerBenchmark() {
  const preset = getCurrentPreset();
  if (!preset || preset.id !== "mini_rules") return;
  if (!worker) spawnWorker();
  clearPendingTimer();
  const reqId = nextReqId;
  nextReqId += 1;
  activeReqId = reqId;
  const iters = Math.min(20000, Math.max(100, parseInt(benchItersSelect.value, 10) || 2000));
  const timeoutMs = 8000;
  setRunning(true);
  benchRunBtn.disabled = true;
  benchSummaryEl.textContent = t().benchRunning;

  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) return;
    activeReqId = 0;
    spawnWorker();
    setRunning(false);
    benchRunBtn.disabled = false;
    setStatus("error", "timeout");
    benchSummaryEl.textContent = `Benchmark timed out after ${timeoutMs} ms (Worker restarted).`;
  }, timeoutMs);

  const payload = {
    id: reqId,
    type: "benchmark",
    iterations: iters,
    input: inputField.value,
  };
  if (lastLiveCogen && lastLiveCogen.source === sourceArea.value && lastLiveCogen.wasmBase64) {
    payload.compiledWasmBase64 = lastLiveCogen.wasmBase64;
    payload.compiledFields = lastLiveCogen.fields;
    payload.source = lastLiveCogen.source;
  }
  worker.postMessage(payload);
}

function toBase64Url(str) {
  const bytes = new TextEncoder().encode(str);
  let bin = "";
  for (let i = 0; i < bytes.length; i += 1) {
    bin += String.fromCharCode(bytes[i]);
  }
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function fromBase64Url(b64u) {
  let b64 = b64u.replace(/-/g, "+").replace(/_/g, "/");
  while (b64.length % 4 !== 0) b64 += "=";
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    bytes[i] = bin.charCodeAt(i);
  }
  return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
}

function encodeShareState() {
  const preset = getCurrentPreset();
  if (!preset) return "";
  const fuel = Math.min(SHARE_MAX_FUEL, Math.max(1, parseInt(fuelInput.value, 10) || 10000));
  const payload = {
    v: 1,
    p: preset.id,
    s: sourceArea.value.slice(0, SHARE_MAX_SOURCE),
    i: inputField.value.slice(0, SHARE_MAX_INPUT),
    f: fuel,
  };
  return `pg=${toBase64Url(JSON.stringify(payload))}`;
}

function decodeShareHash(rawHash, validPresetIds) {
  if (!rawHash || rawHash.length > SHARE_MAX_HASH) return null;
  const hash = rawHash.startsWith("#") ? rawHash.slice(1) : rawHash;
  if (!hash.startsWith("pg=")) return null;
  try {
    const jsonStr = fromBase64Url(hash.slice(3));
    const data = JSON.parse(jsonStr);
    if (!data || typeof data !== "object" || data.v !== 1) return null;
    if (typeof data.p !== "string" || !validPresetIds.includes(data.p)) return null;
    if (typeof data.s !== "string" || data.s.length > SHARE_MAX_SOURCE) return null;
    if (typeof data.i !== "string" || data.i.length > SHARE_MAX_INPUT) return null;
    const rawFuel = Number(data.f);
    let fuel = Number.isFinite(rawFuel) ? Math.floor(rawFuel) : 10000;
    let clamped = false;
    if (fuel < 1) {
      fuel = 10000;
      clamped = true;
    } else if (fuel > SHARE_MAX_FUEL) {
      fuel = SHARE_MAX_FUEL;
      clamped = true;
    }
    return { presetId: data.p, source: data.s, input: data.i, fuel, clamped };
  } catch (_) {
    return null;
  }
}

function renderTourProgress() {
  const dict = t();
  tourTitleEl.textContent = dict.tourTitle;
  tourProgressEl.textContent = `${completedTourSteps.size}/4`;
  for (let i = 0; i < tourStepBtns.length; i += 1) {
    const btn = tourStepBtns[i];
    const done = completedTourSteps.has(i + 1);
    btn.setAttribute("data-done", done ? "true" : "false");
    btn.textContent = done ? `${dict.tourSteps[i]} ✓` : dict.tourSteps[i];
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
    cliCodeEl.textContent = preset.cliCommands || "";
    if (preset.id === "mini_rules") {
      inputLabel.textContent = dict.rawInputRules;
    } else if (preset.id === "discount") {
      inputLabel.textContent = dict.rawInputDiscount;
    }
  }

  shareBtn.textContent = dict.share;
  compileBtn.textContent = dict.compileBtn;
  if (lastShareNoticeKey) {
    shareNotice.hidden = false;
    shareNotice.textContent = dict[lastShareNoticeKey] || "";
  } else {
    shareNotice.hidden = true;
  }
  renderTourProgress();

  benchTitleEl.textContent = dict.benchTitle;
  benchItersLbl.textContent = dict.benchIters;
  benchRunBtn.textContent = dict.benchRun;
  benchSizeLbl.textContent = dict.benchSizeLbl;
  benchTimeLbl.textContent = dict.benchTimeLbl;
  if (lastBenchResult) {
    renderBenchmarkResult(lastBenchResult);
  } else {
    benchSummaryEl.textContent = dict.benchHint;
  }
  cliTitleEl.textContent = dict.cliTitle;
  copyCliBtn.textContent = dict.copy;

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
  setMetrics(lastWasmBytes, lastImportCount);
  populateWatFuncSelect();
  renderWatView();
  updateCursorAndParens();
  if (lastVerdict) {
    renderVerdictBanner(lastVerdict);
  }
}

function applyPresetDefaults(preset) {
  const readOnly = Boolean(preset.readOnlySource);
  lastLiveCogen = null;
  revokeLiveBlobUrls();
  compileBtn.hidden = readOnly;
  compileBtn.disabled = readOnly;
  sourceArea.value = preset.defaultSource || "";
  sourceArea.readOnly = readOnly;
  readOnlyPill.hidden = !readOnly;
  readOnlyBanner.hidden = !readOnly;
  inputField.value = preset.defaultInput || "";
  fuelInput.value = String(preset.defaultFuel || 100000);

  inputRulesWrap.hidden = preset.id !== "mini_rules";
  inputDiscountWrap.hidden = preset.id !== "discount";
  inputRow.hidden = preset.id === "scheme";
  benchCard.hidden = preset.id !== "mini_rules";
  if (preset.id !== "mini_rules") {
    lastBenchResult = null;
    benchBarsWrap.hidden = true;
    benchParityEl.hidden = true;
  }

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

function compileCurrent() {
  const preset = getCurrentPreset();
  if (!preset || preset.readOnlySource) {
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
  const timeoutMs = 15000;
  stdoutPre.textContent = "";
  resultPre.textContent = "";
  resultPre.setAttribute("data-state", "idle");
  setRunning(true, "compiling");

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
    resultPre.textContent = `Compilation terminated after ${timeoutMs} ms (Web Worker restarted safely).`;
  }, timeoutMs);

  worker.postMessage({
    id: reqId,
    type: "compile",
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
    } else if (kind === "hof") {
      sourceArea.value = [
        "(define nums (list 1 2 3 4 5 6 7 8 9 10))",
        "(define evens (filter even? nums))",
        "(define squares (map (lambda (x) (* x x)) evens))",
        "(define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))",
        '(display "evens   = ") (display evens) (newline)',
        '(display "squares = ") (display squares) (newline)',
        '(display "sum     = ") (display total) (newline)',
        "total",
      ].join("\n");
      fuelInput.value = "10000";
    } else if (kind === "qsort") {
      sourceArea.value = [
        "(define (qsort xs)",
        "  (if (null? xs)",
        "      (quote ())",
        "      (let* ((p (car xs))",
        "             (rest (cdr xs))",
        "             (lo (filter (lambda (x) (< x p)) rest))",
        "             (hi (filter (lambda (x) (>= x p)) rest)))",
        "        (append (qsort lo) (list p) (qsort hi)))))",
        "",
        "(define data (list 3 1 4 1 5 9 2 6))",
        '(display "sorted = ") (display (qsort data)) (newline)',
        "(length (qsort data))",
      ].join("\n");
      fuelInput.value = "10000";
    } else if (kind === "tak") {
      sourceArea.value = [
        "(define (tak x y z)",
        "  (if (<= x y)",
        "      z",
        "      (tak (tak (- x 1) y z)",
        "           (tak (- y 1) z x)",
        "           (tak (- z 1) x y))))",
        "",
        '(display "tak(12, 6, 0) = ") (display (tak 12 6 0)) (newline)',
        "(tak 12 6 0)",
      ].join("\n");
      fuelInput.value = "100000";
    } else if (kind === "macro") {
      sourceArea.value = [
        "(define-syntax my-when",
        "  (syntax-rules ()",
        "    ((my-when test body ...)",
        "     (if test (begin body ...) #f))))",
        "",
        "(define-syntax swap!",
        "  (syntax-rules ()",
        "    ((swap! a b)",
        "     (let ((tmp a)) (set! a b) (set! b tmp)))))",
        "",
        "(define x 10)",
        "(define y 32)",
        "(my-when (< x y)",
        "  (swap! x y)",
        '  (display "swapped: x=") (display x) (display " y=") (display y) (newline))',
        "(+ x y)",
      ].join("\n");
      fuelInput.value = "10000";
    } else if (kind === "library") {
      sourceArea.value = [
        "(define-library (demo math)",
        "  (export square hypot2)",
        "  (import (scheme base))",
        "  (begin",
        "    (define (square n) (* n n))",
        "    (define (hypot2 a b) (+ (square a) (square b)))))",
        "",
        "(import (demo math))",
        '(display "hypot2(3, 4) = ") (display (hypot2 3 4)) (newline)',
        "(hypot2 3 4)",
      ].join("\n");
      fuelInput.value = "10000";
    } else if (kind === "tower") {
      sourceArea.value = [
        "(define (fact n)",
        "  (if (<= n 1) 1 (* n (fact (- n 1)))))",
        "",
        "(define f50 (fact 50))",
        "(define r (+ 1/3 1/6))",
        '(display "50!     = ") (display f50) (newline)',
        '(display "1/3+1/6 = ") (display r) (newline)',
        '(display "inexact = ") (display (inexact r)) (newline)',
        "r",
      ].join("\n");
      fuelInput.value = "10000";
    } else if (kind === "guard") {
      sourceArea.value = [
        "(define (div-pair a b)",
        "  (if (= b 0)",
        "      (raise (list (quote div-zero) a))",
        "      (values (quotient a b) (remainder a b))))",
        "",
        "(define ok-sum",
        "  (call-with-values",
        "    (lambda () (div-pair 17 5))",
        "    (lambda (q r) (+ q r))))",
        "",
        "(define err-val",
        "  (guard (e",
        "          ((and (pair? e) (eq? (car e) (quote div-zero))) (quote caught-zero))",
        "          (else (quote other)))",
        "    (div-pair 10 0)))",
        "",
        '(display "17/5 q+r = ") (display ok-sum) (newline)',
        '(display "10/0     = ") (display err-val) (newline)',
        "(list ok-sum err-val)",
      ].join("\n");
      fuelInput.value = "10000";
    } else if (kind === "loop-fuel") {
      sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
      fuelInput.value = "200";
      modeLabel.textContent = t().loopFuelNote;
    } else if (kind === "loop-timeout") {
      sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
      fuelInput.value = "0";
      timeoutInput.value = "1000";
      modeLabel.textContent = t().loopFuelNote;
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
  const validIds = manifest.presets.map((p) => p.id);
  const shared = decodeShareHash(window.location.hash, validIds);
  if (shared) {
    presetSelect.value = shared.presetId;
    const preset = getCurrentPreset();
    if (preset) {
      applyPresetDefaults(preset);
      if (!preset.readOnlySource) {
        sourceArea.value = shared.source;
      }
      inputField.value = shared.input;
      fuelInput.value = String(shared.fuel);
      timeoutInput.value = String(Math.min(2000, parseInt(timeoutInput.value, 10) || 2000));
      if (preset.id === "mini_rules") {
        syncRulesFormFromRaw();
        updateMiniRulesEngineState(preset);
      } else if (preset.id === "discount") {
        syncDiscountFormFromRaw();
      }
      lastShareNoticeKey = shared.clamped ? "shareFuelClamped" : "shareLoaded";
      shareNotice.hidden = false;
      shareNotice.textContent = t()[lastShareNoticeKey];
      updateLineNumbers();
      updateCursorAndParens();
      runCurrent();
      return;
    }
  }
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
compileBtn.addEventListener("click", compileCurrent);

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
  lastLiveCogen = null;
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
  if ((event.ctrlKey || event.metaKey) && event.shiftKey && event.key === "Enter") {
    event.preventDefault();
    compileCurrent();
  } else if ((event.ctrlKey || event.metaKey) && event.key === "Enter") {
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
copyCliBtn.addEventListener("click", () => copyToClipboard(cliCodeEl.textContent, copyCliBtn));
benchRunBtn.addEventListener("click", runTowerBenchmark);

shareBtn.addEventListener("click", () => {
  const encoded = encodeShareState();
  if (!encoded) return;
  window.history.replaceState(null, "", `#${encoded}`);
  const url = window.location.href;
  const orig = t().share;
  if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
    navigator.clipboard.writeText(url).then(
      () => {
        shareBtn.textContent = t().shareCopied;
        window.setTimeout(() => {
          shareBtn.textContent = t().share;
        }, 1800);
      },
      () => {
        shareBtn.textContent = t().copyUnavailable;
        window.setTimeout(() => {
          shareBtn.textContent = orig;
        }, 1800);
      }
    );
  }
});

function runTourStep(step) {
  if (!manifest) return;
  completedTourSteps.add(step);
  renderTourProgress();
  if (step === 1) {
    presetSelect.value = "scheme";
    applyPresetDefaults(getCurrentPreset());
    applySnippet("hof");
  } else if (step === 2) {
    presetSelect.value = "scheme";
    applyPresetDefaults(getCurrentPreset());
    applySnippet("loop-fuel");
  } else if (step === 3) {
    presetSelect.value = "mini_rules";
    const mr = getCurrentPreset();
    applyPresetDefaults(mr);
    inputField.value = "503 250 443 1";
    syncRulesFormFromRaw();
    runTowerBenchmark();
  } else if (step === 4) {
    presetSelect.value = "discount";
    applyPresetDefaults(getCurrentPreset());
    const abiTab = document.getElementById("pg-tab-abi");
    if (abiTab) abiTab.click();
    runCurrent();
  }
}

for (let i = 0; i < tourStepBtns.length; i += 1) {
  const btn = tourStepBtns[i];
  const stepNum = i + 1;
  btn.addEventListener("click", () => runTourStep(stepNum));
}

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

if (fallbackVmBtn) {
  fallbackVmBtn.addEventListener("click", () => {
    fallbackWrap.hidden = true;
    runCurrent();
  });
}

init().catch((err) => {
  setStatus("error", "initError");
  resultPre.setAttribute("data-state", "error");
  resultPre.textContent = err instanceof Error ? err.message : String(err);
});
