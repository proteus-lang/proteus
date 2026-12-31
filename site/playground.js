const shellEl = document.getElementById("pg-shell");
const topProgressEl = document.getElementById("pg-top-progress");
const tooltipEl = document.getElementById("pg-tooltip");
const menubarEl = document.getElementById("pg-menubar");

const menuTriggers = [
  document.getElementById("pg-menu-btn-mode"),
  document.getElementById("pg-menu-btn-examples"),
  document.getElementById("pg-menu-btn-code"),
  document.getElementById("pg-menu-btn-run"),
  document.getElementById("pg-menu-btn-view"),
  document.getElementById("pg-menu-btn-guide"),
];

const modeMenuItems = [
  document.getElementById("pg-mi-mode-scheme"),
  document.getElementById("pg-mi-mode-mini-rules"),
  document.getElementById("pg-mi-mode-discount"),
  document.getElementById("pg-mi-mode-net"),
  document.getElementById("pg-mi-mode-c99"),
];

const examplesMenuPopup = document.getElementById("pg-menu-examples");
const presetSelect = document.getElementById("pg-preset");

const miCopySource = document.getElementById("pg-mi-copy-source");
const resetBtn = document.getElementById("pg-reset");
const shareBtn = document.getElementById("pg-share");
const miDlTrigger = document.getElementById("pg-mi-dl-trigger");
const miDlWasmLink = document.getElementById("pg-mi-dl-wasm");
const miDlWatLink = document.getElementById("pg-mi-dl-wat");
const miOpenCli = document.getElementById("pg-mi-open-cli");

const miRun = document.getElementById("pg-mi-run");
const miCompile = document.getElementById("pg-mi-compile");
const miCancel = document.getElementById("pg-mi-cancel");
const miFuelTrigger = document.getElementById("pg-mi-fuel-trigger");
const miFuelItems = [
  document.getElementById("pg-mi-fuel-200"),
  document.getElementById("pg-mi-fuel-10k"),
  document.getElementById("pg-mi-fuel-100k"),
  document.getElementById("pg-mi-fuel-0"),
];
const miOpenSettings = document.getElementById("pg-mi-open-settings");
const miToTrigger = document.getElementById("pg-mi-to-trigger");
const miToItems = [
  document.getElementById("pg-mi-to-1000"),
  document.getElementById("pg-mi-to-2000"),
  document.getElementById("pg-mi-to-5000"),
  document.getElementById("pg-mi-to-10000"),
];

const miToggleRight = document.getElementById("pg-mi-toggle-right");
const miViewItems = {
  output: document.getElementById("pg-mi-view-output"),
  wat: document.getElementById("pg-mi-view-wat"),
  codegen: document.getElementById("pg-mi-view-codegen"),
  lir: document.getElementById("pg-mi-view-lir"),
  abi: document.getElementById("pg-mi-view-abi"),
  info: document.getElementById("pg-mi-view-info"),
  bench: document.getElementById("pg-mi-view-bench"),
};

const runBtn = document.getElementById("pg-run");
const runLabelEl = document.getElementById("pg-run-label");
const compileBtn = document.getElementById("pg-compile");
const cancelBtn = document.getElementById("pg-cancel");
const toggleRightBtn = document.getElementById("pg-toggle-right");
const rightCloseBtn = document.getElementById("pg-right-close");
const reopenRightBtn = document.getElementById("pg-reopen-right");

const shareNotice = document.getElementById("pg-share-notice");
const shareTextEl = document.getElementById("pg-share-text");
const shareDlSourceBtn = document.getElementById("pg-share-dl-source");
const shareDismissBtn = document.getElementById("pg-share-dismiss");

const contextLabelEl = document.getElementById("pg-context-label");
const enginePill = document.getElementById("pg-engine-pill");
const restoreCanonicalBtn = document.getElementById("pg-restore-canonical");

const settingsDialog = document.getElementById("pg-settings-dialog");
const settingsTitleEl = document.getElementById("pg-settings-title");
const settingsCloseBtn = document.getElementById("pg-settings-close");
const settingsDoneBtn = document.getElementById("pg-settings-done");
const presetDesc = document.getElementById("pg-preset-desc");
const fuelLabelEl = document.getElementById("pg-fuel-label");
const timeoutLabelEl = document.getElementById("pg-timeout-label");
const fuelInput = document.getElementById("pg-fuel");
const timeoutInput = document.getElementById("pg-timeout");

const cliDialog = document.getElementById("pg-cli-dialog");
const cliTitleEl = document.getElementById("pg-cli-title");
const cliCloseBtn = document.getElementById("pg-cli-close");
const copyCliBtn = document.getElementById("pg-copy-cli");
const cliCodeEl = document.getElementById("pg-cli-code");

const tourTitleEl = document.getElementById("pg-tour-title");
const tourProgressEl = document.getElementById("pg-tour-progress");
const tourCalloutEl = document.getElementById("pg-tour-callout");
const tourCalloutTextEl = document.getElementById("pg-tour-callout-text");
const tourCalloutCloseBtn = document.getElementById("pg-tour-callout-close");
const tourStepBtns = [
  document.getElementById("pg-tour-s1"),
  document.getElementById("pg-tour-s2"),
  document.getElementById("pg-tour-s3"),
  document.getElementById("pg-tour-s4"),
  document.getElementById("pg-tour-s5"),
];

const gutterPre = document.getElementById("pg-gutter");
const highlightLayer = document.getElementById("pg-highlight-layer");
const sourceArea = document.getElementById("pg-source");
const shortcutHintEl = document.getElementById("pg-shortcut-hint");
const readOnlyPill = document.getElementById("pg-readonly-pill");
const readOnlyBanner = document.getElementById("pg-readonly-banner");
const cursorPosEl = document.getElementById("pg-cursor-pos");
const parenStatusEl = document.getElementById("pg-paren-status");
const copySourceBtn = document.getElementById("pg-copy-source");

const inputDockEl = document.getElementById("pg-input-dock");
const inputRulesWrap = document.getElementById("pg-input-rules");
const ruleStatusEl = document.getElementById("pg-rule-status");
const ruleLatencyEl = document.getElementById("pg-rule-latency");
const rulePortEl = document.getElementById("pg-rule-port");
const ruleExtEl = document.getElementById("pg-rule-ext");

const inputDiscountWrap = document.getElementById("pg-input-discount");
const dcTierEl = document.getElementById("pg-dc-tier");
const dcAmountEl = document.getElementById("pg-dc-amount");
const dcPayloadEl = document.getElementById("pg-dc-payload");

const inputNetWrap = document.getElementById("pg-input-net");
const netProtoEl = document.getElementById("pg-net-proto");
const netMethodWrap = document.getElementById("pg-net-method-wrap");
const netMethodEl = document.getElementById("pg-net-method");
const netPathWrap = document.getElementById("pg-net-path-wrap");
const netPathEl = document.getElementById("pg-net-path");
const netBodyEl = document.getElementById("pg-net-body");
const netResultWrap = document.getElementById("pg-net-result-wrap");
const netResultTitleEl = document.getElementById("pg-net-result-title");
const netStatusBadgeEl = document.getElementById("pg-net-status-badge");
const netWirePre = document.getElementById("pg-net-wire");
const netPreviewWrap = document.getElementById("pg-net-preview-wrap");
const netPreviewLabelEl = document.getElementById("pg-net-preview-label");
const netPreviewUrlEl = document.getElementById("pg-net-preview-url");
const netPreviewReloadBtn = document.getElementById("pg-net-preview-reload");
const netPreviewStatusEl = document.getElementById("pg-net-preview-status");
const netPreviewFrameEl = document.getElementById("pg-net-preview-frame");

const rawInputWrap = document.getElementById("pg-raw-input-wrap");
const rawInputSummaryEl = document.getElementById("pg-raw-input-summary");
const inputField = document.getElementById("pg-input");
const inputLabel = document.getElementById("pg-input-label");

const rightPanelEl = document.getElementById("pg-right-panel");
const tabBtns = {
  output: document.getElementById("pg-tab-output"),
  wat: document.getElementById("pg-tab-wat"),
  codegen: document.getElementById("pg-tab-codegen"),
  lir: document.getElementById("pg-tab-lir"),
  abi: document.getElementById("pg-tab-abi"),
  info: document.getElementById("pg-tab-info"),
  bench: document.getElementById("pg-tab-bench"),
};
const tabOutputBtn = tabBtns.output;
const tabWatBtn = tabBtns.wat;
const tabAbiBtn = tabBtns.abi;
const tabBenchBtn = tabBtns.bench;

const dirtyPill = document.getElementById("pg-dirty-pill");
const progressBanner = document.getElementById("pg-progress-banner");
const compileNoticeEl = document.getElementById("pg-compile-notice");
const compileNoticeTextEl = document.getElementById("pg-compile-notice-text");
const compileCopyResBtn = document.getElementById("pg-compile-copy-res-btn");
const compileBenchBtn = document.getElementById("pg-compile-bench-btn");
const modeLabel = document.getElementById("pg-mode-label");
const verdictBanner = document.getElementById("pg-verdict-banner");
const stdoutPre = document.getElementById("pg-stdout");
const resultPre = document.getElementById("pg-result");
const fallbackWrap = document.getElementById("pg-fallback-wrap");
const fallbackNoteEl = document.getElementById("pg-fallback-note");
const fallbackVmBtn = document.getElementById("pg-fallback-vm");
const errorActionsWrap = document.getElementById("pg-error-actions");
const errorRecoverNoteEl = document.getElementById("pg-error-recover-note");
const recoverFuelBtn = document.getElementById("pg-recover-fuel");
const boundsWrap = document.getElementById("pg-bounds-wrap");
const boundsTitle = document.getElementById("pg-bounds-title");
const thCheck = document.getElementById("pg-th-check");
const thActual = document.getElementById("pg-th-actual");
const thExpected = document.getElementById("pg-th-expected");
const thStatus = document.getElementById("pg-th-status");
const boundsBody = document.getElementById("pg-bounds-body");

const benchTitleEl = document.getElementById("pg-bench-title");
const benchParityEl = document.getElementById("pg-bench-parity");
const benchItersLbl = document.getElementById("pg-bench-iters-lbl");
const benchItersSelect = document.getElementById("pg-bench-iters");
const benchRunBtn = document.getElementById("pg-bench-run");
const benchSummaryEl = document.getElementById("pg-bench-summary");
const benchBarsWrap = document.getElementById("pg-bench-bars");
const benchSizeLbl = document.getElementById("pg-bench-size-lbl");
const benchTimeLbl = document.getElementById("pg-bench-time-lbl");
const benchSpecSizeNameEl = document.getElementById("pg-bench-spec-size-name");
const benchSpecTimeNameEl = document.getElementById("pg-bench-spec-time-name");
const barSizeSpec = document.getElementById("pg-bar-size-spec");
const barSizeGen = document.getElementById("pg-bar-size-gen");
const valSizeSpec = document.getElementById("pg-val-size-spec");
const valSizeGen = document.getElementById("pg-val-size-gen");
const barTimeSpec = document.getElementById("pg-bar-time-spec");
const barTimeGen = document.getElementById("pg-bar-time-gen");
const valTimeSpec = document.getElementById("pg-val-time-spec");
const valTimeGen = document.getElementById("pg-val-time-gen");

const guideWatEl = document.getElementById("pg-guide-wat");
const guideLirEl = document.getElementById("pg-guide-lir");
const guideAbiEl = document.getElementById("pg-guide-abi");
const guideInfoEl = document.getElementById("pg-guide-info");

const codegenPipelineBtn = document.getElementById("pg-codegen-pipeline-btn");
const codegenPipelineBtnLabel = document.getElementById("pg-codegen-pipeline-btn-label");
const codegenPipelinePopover = document.getElementById("pg-codegen-pipeline-popover");
const codegenPipelineTitle = document.getElementById("pg-codegen-pipeline-title");
const codegenPipelineClose = document.getElementById("pg-codegen-pipeline-close");
const codegenPipelineSlimLbl = document.getElementById("pg-codegen-pipeline-slim-lbl");
const codegenPipelineSlimVal = document.getElementById("pg-codegen-pipeline-slim-val");
const codegenPipelineCliLbl = document.getElementById("pg-codegen-pipeline-cli-lbl");
const codegenPipelineCliVal = document.getElementById("pg-codegen-pipeline-cli-val");
const codegenPipelineSize = document.getElementById("pg-codegen-pipeline-size");
const codegenOpenCliBtn = document.getElementById("pg-codegen-open-cli");

const codegenTargetSelect = document.getElementById("pg-codegen-target");
const codegenRunBtn = document.getElementById("pg-codegen-run");
const codegenDceBtn = document.getElementById("pg-codegen-dce");
const codegenExecVmBtn = document.getElementById("pg-codegen-exec-vm");
const codegenFuncSelect = document.getElementById("pg-codegen-func-select");
const codegenFilterInput = document.getElementById("pg-codegen-filter");
const codegenToggleFullBtn = document.getElementById("pg-codegen-toggle-full");
const copyCodegenBtn = document.getElementById("pg-copy-codegen");
const dlCodegenLink = document.getElementById("pg-dl-codegen");
const codegenMeta = document.getElementById("pg-codegen-meta");
const codegenPre = document.getElementById("pg-preview-codegen");

const watFuncSelect = document.getElementById("pg-wat-func-select");
const watFilterInput = document.getElementById("pg-wat-filter");
const watToggleFullBtn = document.getElementById("pg-wat-toggle-full");
const copyWatBtn = document.getElementById("pg-copy-wat");
const dlWatLink = document.getElementById("pg-dl-wat");
const dlWasmLink = document.getElementById("pg-dl-wasm");
const watMeta = document.getElementById("pg-wat-meta");
const watPre = document.getElementById("pg-preview-wat");

const lirPprintBtn = document.getElementById("pg-lir-pprint");
const copyLirBtn = document.getElementById("pg-copy-lir");
const lirPre = document.getElementById("pg-preview-lir");
const copyAbiBtn = document.getElementById("pg-copy-abi");
const abiPre = document.getElementById("pg-preview-abi");
const infoSummaryEl = document.getElementById("pg-info-summary");
const infoProtocolTitleEl = document.getElementById("pg-info-protocol-title");
const infoPre = document.getElementById("pg-preview-info");

const badgeStatus = document.getElementById("pg-badge-status");
const badgeElapsed = document.getElementById("pg-badge-elapsed");
const badgeBytes = document.getElementById("pg-badge-bytes");
const badgeImports = document.getElementById("pg-badge-imports");

const I18N = {
  ja: {
    ready: "待機中",
    running: "実行中...",
    compiling: "生成中...",
    cancelled: "中止",
    cancelledNote: "実行を中止しました（Worker 再起動済み）。",
    dirtyPill: "未実行",
    runBtn: "実行",
    compileBtn: "Wasm 生成",
    compileBtnCogen: "特化 Wasm 生成",
    compileCopyRes: "残余 Scheme コピー",
    compileCopyResDone: "コピー済",
    compileBenchJump: "速度比較",
    cancelBtn: "中止",
    menus: {
      mode: "モード",
      examples: "サンプル",
      code: "コード",
      run: "実行",
      view: "表示",
      guide: "ガイド",
    },
    menuItems: {
      modeScheme: "Scheme (R7RS VM)",
      modeMiniRules: "Rule DSL (PEG)",
      modeDiscount: "0-import ライブラリ",
      modeNet: "TCP / HTTP サーバ",
      modeC99: "C99 コンパイラ (LIR VM)",
      restoreCanonical: "標準ルールに戻す",
      copySource: "ソースをコピー",
      reset: "初期状態にリセット",
      share: "共有リンクをコピー",
      download: "ダウンロード",
      dlWasm: "Wasm バイナリ (.wasm)",
      dlWat: "WAT テキスト (.wat)",
      openCli: "CLI で再現...",
      run: "実行",
      compile: "Wasm 生成",
      cancel: "中止",
      fuel: "ステップ上限 (Fuel)",
      fuelUnlimited: "無制限 (0)",
      openSettings: "詳細設定...",
      timeout: "タイムアウト",
      toggleRight: "右パネルを表示",
      viewOutput: "実行結果",
      viewWat: "WAT",
      viewCodegen: "ASM / C",
      viewLir: "LIR",
      viewAbi: "C / JS",
      viewInfo: "概要",
      viewBench: "速度比較",
    },
    settingsTitle: "実行詳細設定",
    settingsDone: "完了",
    fuelLabel: "Fuel (上限)",
    timeoutLabel: "Timeout (ms)",
    ariaToggleRight: "右パネルを開閉",
    ariaCloseRight: "右パネルを閉じる",
    ariaOpenRight: "右パネルを開く",
    ariaCopySource: "ソースコードをコピー",
    compileNotice: (sz, dce) => `Wasm 生成完了 (${sz}${dce ? ", DCE" : ""}) — WAT タブで確認・保存できます。`,
    compileNoticeCogen: (sz, ms, kept, elim, dce) => {
      const keptTxt = kept.length > 0 ? kept.join(", ") : "0 (定数畳み込み)";
      const elimTxt = elim.length > 0 ? elim.join(", ") : "なし";
      return `特化 Wasm 生成完了 (${sz}, ${ms} ms${dce ? ", DCE" : ""}) — 残存引数: ${keptTxt} / 消去: ${elimTxt}`;
    },
    modeLabelsShort: {
      scheme: "Scheme",
      mini_rules: "Rule DSL",
      discount: "0-import",
      net: "TCP/HTTP",
      c99: "C99",
    },
    snippetCategories: {
      basics: "基本",
      algo: "アルゴリズム・GC",
      lang: "言語機能",
      sandbox: "安全性・制限",
    },
    shortcutHint: (isMac) => (isMac ? "⌘+Enter 実行 · ⌘+⌥+J 結果開閉" : "Ctrl+Enter 実行 · Ctrl+Alt+J 結果開閉"),
    rawInputSummary: "引数テキストを直接編集",
    progressText: (msg) => {
      const asset = msg.asset || "Wasm";
      if (msg.stage === "downloading") {
        const sz = msg.bytes > 0 ? ` (${(msg.bytes / 1048576).toFixed(1)} MB)` : "";
        return `読込中: ${asset}${sz} — 初回のみダウンロードされます...`;
      }
      if (msg.stage === "compiling") {
        return `コンパイル中: ${asset}...`;
      }
      return `実行中: ${asset}...`;
    },
    fuelRecoverNote: "最大ステップ数 (Fuel) の上限に達しました。",
    fuelRecoverBtn: "Fuel 100,000 で再実行",
    infoLabels: {
      mode: "実行モード",
      size: "バイナリサイズ",
      imports: "外部依存 (imports)",
      exports: "公開関数 (exports)",
      sandbox: "メモリ上限",
    },
    infoProtocolTitle: "内部プロトコル・生データ",
    ok: "OK",
    error: "エラー",
    safetyTrapStatus: "安全トラップ検知",
    safetyTrapResult: (trap) => `Shadow Memory がメモリ安全違反を正常に検知・隔離しました (${trap.type})\n詳細: ${trap.message} (pc=${trap.pc}, steps=${trap.steps})`,
    timeout: "タイムアウト",
    workerError: "Worker エラー",
    loadError: "読込エラー",
    initError: "初期化エラー",
    copy: "コピー",
    copied: "コピー済",
    copyUnavailable: "不可",
    fallbackVmBtn: "VM で実行",
    fallbackVmNote: "Wasm 生成に失敗しました。",
    compileVmOnlyTip: (lib) => `VM 専用ライブラリ ${lib} を使用しているため Wasm 生成は非対応です。「実行」(VM) を使用してください。`,
    compileVmOnlyErr: (lib) => `Wasm32 AOT は VM 専用ライブラリ ${lib} を同梱していないため Wasm 生成できません。「実行」(VM) で実行してください。`,
    compileExecTimedOut: (sz, ms) => `Wasm 生成完了 (${sz}) — 生成 Wasm の自動実行は ${ms} ms で停止しました（WAT タブで確認・.wasm を保存できます）。`,
    compileRuntimeErrNote: "Wasm 生成は完了しましたが、生成 Wasm の自動実行でエラーが発生しました（WAT / 保存は利用可能）。",
    loopFuelNote: "Fuel は VM 実行時のみ有効",
    loadingSample: "サンプル読込中...",
    sampleLoadErr: (detail) => `サンプルの読み込みに失敗しました: ${detail}`,
    readOnlyPill: "参照のみ",
    readOnlyBanner: "事前コンパイル済み 0-import Wasm ライブラリです。下の入力値で実行できます。",
    rawInputRules: "引数 (status latency port is_external)",
    rawInputDiscount: "引数 (tier=... amount=... payload=...)",
    parensOk: "括弧 OK",
    parensUnclosed: (ch, ln) => `未閉鎖 '${ch}' (Ln ${ln})`,
    parensUnexpected: (ch, ln) => `余剰 '${ch}' (Ln ${ln})`,
    parensMismatch: (got, exp, ln) => `不一致 '${got}' (Ln ${ln})`,
    engineLabels: {
      "wasm-js": "VM (R7RS)",
      "net-vm": "Net VM (ループバック)",
      "c99-vm": "C99 LIR VM",
      specialized: (sz) => (sz ? `専用 Wasm (${sz})` : "専用 Wasm"),
      live: (sz) => (sz ? `汎用評価器 (${sz})` : "汎用評価器"),
      compiled: "ライブ生成 Wasm32",
      "zero-import": "0-import",
    },
    shareLoaded: "共有リンクから復元しました。",
    shareFuelClamped: "共有リンクから復元（Fuel を 1..100,000 に制限）。",
    shareCopiedToast: "共有リンクをコピーしました。",
    shareCopiedCompressed: (chars, pct) => `共有リンクをコピーしました（${chars} 文字・${pct}% 圧縮）。`,
    shareLongUrlWarn: (chars) => `共有リンクをコピーしましたが長大です（${chars} 文字）。SNS 等で切れる場合はソースを保存して共有してください。`,
    shareTooLongNotice: (maxChars) => `共有 URL の上限を超えています（ソース最大 ${maxChars} 文字）。切り捨てず共有するにはソースをファイル保存してください。`,
    shareInvalidNotice: "共有リンクの形式が不正または破損しているため既定サンプルを表示しました。",
    shareDownloadSourceBtn: "ソース保存",
    copySourceToast: "ソースコードをコピーしました。",
    tourTitle: "3 分ツアー",
    tourSteps: [
      "1. 高階関数 Scheme",
      "2. ステップ上限隔離",
      "3. 専用 Wasm 速度比較",
      "4. 0-import 安全性検査",
      "5. ライブ Wasm 生成",
    ],
    tourCallouts: [
      "map / filter / fold-left がブラウザ内 R7RS VM で動作しています。",
      "無限ループも Fuel = 200 で安全に停止します。",
      "汎用評価器と事前特化 Wasm の判定一致・速度差を計測します。",
      "外部依存ゼロ (0-import) の Wasm と C99 ABI・境界検査を確認できます。",
      "ブラウザ内コンパイラがコードをその場で Wasm32 へ変換します。",
    ],
    tabGuides: {
      watVm: (sz) => `VM 本体 (${sz}) の構造サマリー。Wasm 生成でコード専用 WAT に置き換わります。`,
      watLive: (sz) => `ライブ生成 Wasm (${sz}) の WAT テキストです。`,
      watPreset: (sz) => `Wasm のテキスト表現 (${sz}) です。`,
      lir: "最適化・特化後の中間表現 (LIR) や PEG 文法を表示します。",
      abi: "自動生成 C99 ヘッダと最小 JS 呼び出し例です。",
      info: "バイナリサイズ・外部依存・公開関数の概要です。",
    },
    codegenPipeline: {
      badge: "Slim",
      title: "生成パイプライン比較",
      slimLabel: "Browser (Slim)",
      slimPasses: "desugar → CP0 → LVN → ANF → LIR → Pass 135 DCE（x86-64 / AArch64 / C99 / R7RS Scheme / .sld）",
      cliLabel: "CLI (--dce-output)",
      cliPasses: "+ Annotator / RTyper / Braun SSA / Peephole（フル最適化）",
      sizeNote: (sz) => `遅延ロード Wasm: ${sz || "~7.3 MB"}`,
      openCliBtn: "CLI コマンドを見る",
      closeLabel: "パイプライン詳細を閉じる",
    },
    codegenRunBtn: "生成",
    codegenDceOn: "DCE: ON",
    codegenDceOff: "DCE: OFF",
    codegenExecVmBtn: "VM で実行",
    codegenExecVmMode: "生成 R7RS Scheme → proteus-vm.wasm",
    codegenGenerating: "コード生成中...",
    codegenIdle: "「生成」を押すかターゲットを選ぶと x86-64 / AArch64 / C99 / R7RS Scheme / Library (.sld) コードを生成します。",
    codegenMetaSummary: (target, bytes, ms, truncated, dce) =>
      `${target}${dce ? " [DCE]" : ""} — ${formatBytes(bytes)}${ms !== null ? ` · ${ms} ms` : ""}${truncated ? " (256 KiB で省略)" : ""}`,
    codegenDlLabel: (ext) => `${ext} ↓`,
    tips: {
      runBtn: "ブラウザ内 VM で即時実行します (Ctrl/⌘+Enter)。",
      compileBtn: "内蔵コンパイラで Wasm32 を生成します (初回約 8.9 MB)。",
      cancelBtn: "実行中の Web Worker を中断して再起動します。",
      toggleRight: "右側の結果・インスペクタを開閉します (Ctrl/⌘+Alt+J)。",
      closeRight: "右パネルを折りたたんでエディタを広げます。",
      openRight: "右側の結果・インスペクタを開きます。",
      copySource: "エディタ内のソースコードをクリップボードにコピーします。",
      resetBtn: "コードと入力値を初期状態に戻します。",
      shareBtn: "現在のコードと設定を共有 URL としてコピーします。",
      restoreCanonical: "編集したルールを事前特化済みの標準ルールに戻します。",
      dlWasm: "現在の Wasm32 バイナリをダウンロードします。",
      parenStatus: "括弧の対応状態。エラー時はクリックで該当行へ移動します。",
      fuelInput: "VM 実行時の最大ステップ数 (0 で無制限)。",
      timeoutInput: "Worker 強制停止までの時間 (500〜10,000 ms)。",
      tabOutput: "標準出力・戻り値・エラーを表示します。",
      tabWat: "Wasm のテキスト形式 (WAT) を確認・保存します。",
      tabCodegen: "遅延ロード Wasm で x86-64 / AArch64 / Portable C99 / R7RS Scheme / Library (.sld) 生成コードを表示します。",
      codegenPipeline: "ブラウザ版はスリム経路 (CP0 + LVN + DCE) で生成。クリックで CLI フル最適化との差分を表示。",
      codegenDce: "デッドコード除去 (--dce-output) で未到達 LIR・未使用ランタイム補助関数を全ターゲット（x86-64 / AArch64 / C99 / R7RS Scheme / Scheme-lib / ライブ Wasm）から除去します。",
      tabLir: "最適化後の中間表現 (LIR) を表示します。",
      lirPprint: "LIR の整形表示 (pprint) と 1 行の生表示を切り替えます。",
      tabAbi: "C / JavaScript からの呼び出し例を表示します。",
      tabInfo: "サイズ・外部依存・公開関数の概要です。",
      tabBench: "汎用評価器と専用 Wasm のサイズ・速度を比較します。",
      benchRun: "Web Worker 上でベンチマークを実行します。",
      badgeImports: "ホスト環境から必要な外部関数数 (0 = 単体動作)。",
    },
    benchTitle: "汎用評価器 vs 専用 Wasm",
    benchIters: "反復回数",
    benchRun: "計測実行",
    benchSizeLbl: "バイナリサイズ比較（小さいほど優秀）",
    benchTimeLbl: "実行時間比較（短いほど高速）",
    benchHint: "同じルールを汎用評価器と事前特化 Wasm で比較します。",
    benchRunning: "計測中...",
    benchSpecCompiling: "編集ルールをライブ特化中...",
    benchSummary: (iters, sizeRatio, speedup) =>
      `${iters.toLocaleString()} 回: サイズ ${sizeRatio}× 小型化 · 速度 ${speedup}× 高速化`,
    benchParityPass: "判定一致 PASS",
    benchParityFail: "判定不一致 FAIL",
    cliTitle: "CLI で再現",
    watAllOption: "関数ジャンプ",
    watFilterPlaceholder: "検索...",
    watShowFull: "全文",
    watShowWindow: "省略",
    lirPprintOn: "pprint: ON",
    lirPprintOff: "pprint: OFF",
    watMetaWindow: (shown, total) => `${shown.toLocaleString()} / ${total.toLocaleString()} 行 (省略表示)`,
    watMetaFunc: (start, end, total, label) => `${label} — Ln ${start}–${end} / ${total.toLocaleString()}`,
    watMetaFilter: (matched, shown, total, q) => `"${q}": ${matched.toLocaleString()} 件 (${shown.toLocaleString()} / ${total.toLocaleString()})`,
    watMetaFull: (total) => `全 ${total.toLocaleString()} 行`,
    boundsTitle: "境界・サンドボックス検査",
    thCheck: "検査項目",
    thActual: "実測値",
    thExpected: "期待値",
    thStatus: "判定",
    verdictPrefix: "判定:",
    snippets: {
      scheme: [
        { id: "add", label: "(+ 1 1)", cat: "basics" },
        { id: "fib", label: "fib(10)", cat: "basics" },
        { id: "closure", label: "クロージャ", cat: "basics" },
        { id: "hof", label: "高階関数 (map/filter/fold)", cat: "algo" },
        { id: "qsort", label: "クイックソート", cat: "algo" },
        { id: "tak", label: "竹内関数 (GC)", cat: "algo" },
        { id: "macro", label: "衛生的マクロ", cat: "lang" },
        { id: "library", label: "モジュール", cat: "lang" },
        { id: "tower", label: "多倍長整数・分数", cat: "lang" },
        { id: "guard", label: "例外・多値", cat: "lang" },
        { id: "callcc", label: "継続 (call/cc)", cat: "lang" },
        { id: "vm-json-regex", label: "JSON・正規表現 (VM)", cat: "lang" },
        { id: "vm-srfi-pure", label: "SRFI データ・書式・乱数 (VM)", cat: "lang" },
        { id: "r7rs-aot", label: "R7RS 準拠テスト (VM + Wasm 生成)", cat: "lang" },
        { id: "r7rs-full", label: "R7RS 公式フルテスト (r7rs_tests.scm / VM)", cat: "lang" },
        { id: "loop-fuel", label: "無限ループ (Fuel)", cat: "sandbox" },
        { id: "loop-timeout", label: "無限ループ (Timeout)", cat: "sandbox" },
      ],
      mini_rules: [
        { id: "mr-alert", label: "ALERT (503 / 250ms)" },
        { id: "mr-drop", label: "DROP (SSH 22 外部)" },
        { id: "mr-allow", label: "ALLOW (200 / 10ms)" },
        { id: "mr-constfold", label: "定数畳み込み (0引数特化)" },
        { id: "mr-custom-sla", label: "SLA ルール (2引数消去)" },
        { id: "mr-live", label: "ルール改変" },
      ],
      discount: [
        { id: "dc-gold", label: "Gold (tier=2, 1000)" },
        { id: "dc-silver", label: "Silver (tier=1, 1000)" },
        { id: "dc-regular", label: "Regular (tier=0, 1000)" },
      ],
      net: [
        { id: "net-http-minimal", label: "Minimal HTTP/1.1 (/json)" },
        { id: "net-http-health", label: "HTTP /health" },
        { id: "net-http-html", label: "HTML Live Preview (/page)" },
        { id: "net-http-bad", label: "HTTP 400 Test" },
        { id: "net-tcp-echo", label: "TCP Echo Server" },
      ],
      c99: [
        { id: "c99-hello", label: "Hello + fib(10) (printf/puts)" },
        { id: "c99-struct-ptr", label: "構造体・malloc・qsort" },
        { id: "c99-math-float", label: "浮動小数点 (<math.h>)" },
        { id: "c99-bounds-trap", label: "UAF 安全トラップ (Shadow Memory)" },
        { id: "c99-fuel-loop", label: "無限ループ (Fuel 隔離)" },
      ],
    },
  },
  en: {
    ready: "Ready",
    running: "Running...",
    compiling: "Compiling...",
    cancelled: "Cancelled",
    cancelledNote: "Execution cancelled (Worker restarted).",
    dirtyPill: "Edited",
    runBtn: "Run",
    compileBtn: "Compile Wasm",
    compileBtnCogen: "Specialize Wasm",
    compileCopyRes: "Copy Residual",
    compileCopyResDone: "Copied",
    compileBenchJump: "Benchmark",
    cancelBtn: "Cancel",
    menus: {
      mode: "Mode",
      examples: "Examples",
      code: "Code",
      run: "Run",
      view: "View",
      guide: "Guide",
    },
    menuItems: {
      modeScheme: "Scheme (R7RS VM)",
      modeMiniRules: "Rule DSL (PEG)",
      modeDiscount: "0-import Library",
      modeNet: "TCP / HTTP Server",
      modeC99: "C99 Compiler (LIR VM)",
      restoreCanonical: "Restore default rule",
      copySource: "Copy source",
      reset: "Reset to default",
      share: "Copy share link",
      download: "Download",
      dlWasm: "Wasm binary (.wasm)",
      dlWat: "WAT text (.wat)",
      openCli: "Reproduce via CLI...",
      run: "Run",
      compile: "Compile Wasm",
      cancel: "Cancel",
      fuel: "Step limit (Fuel)",
      fuelUnlimited: "Unlimited (0)",
      openSettings: "More settings...",
      timeout: "Timeout",
      toggleRight: "Show right panel",
      viewOutput: "Output",
      viewWat: "WAT",
      viewCodegen: "ASM / C",
      viewLir: "LIR",
      viewAbi: "C / JS",
      viewInfo: "Info",
      viewBench: "Benchmark",
    },
    settingsTitle: "Execution Settings",
    settingsDone: "Done",
    fuelLabel: "Fuel (Limit)",
    timeoutLabel: "Timeout (ms)",
    ariaToggleRight: "Toggle right panel",
    ariaCloseRight: "Close right panel",
    ariaOpenRight: "Open right panel",
    ariaCopySource: "Copy source code",
    compileNotice: (sz, dce) => `Compiled Wasm (${sz}${dce ? ", DCE" : ""}) — inspect or download in the WAT tab.`,
    compileNoticeCogen: (sz, ms, kept, elim, dce) => {
      const keptTxt = kept.length > 0 ? kept.join(", ") : "0 (constant folded)";
      const elimTxt = elim.length > 0 ? elim.join(", ") : "none";
      return `Specialized Wasm (${sz}, ${ms} ms${dce ? ", DCE" : ""}) — Active args: ${keptTxt} / Eliminated: ${elimTxt}`;
    },
    modeLabelsShort: {
      scheme: "Scheme",
      mini_rules: "Rule DSL",
      discount: "0-import",
      net: "TCP/HTTP",
      c99: "C99",
    },
    snippetCategories: {
      basics: "Basics",
      algo: "Algorithms & GC",
      lang: "Language Features",
      sandbox: "Safety & Limits",
    },
    shortcutHint: (isMac) => (isMac ? "⌘+Enter Run · ⌘+⌥+J Output" : "Ctrl+Enter Run · Ctrl+Alt+J Output"),
    rawInputSummary: "Edit raw arguments",
    progressText: (msg) => {
      const asset = msg.asset || "Wasm";
      if (msg.stage === "downloading") {
        const sz = msg.bytes > 0 ? ` (${(msg.bytes / 1048576).toFixed(1)} MB)` : "";
        return `Loading ${asset}${sz} — downloaded once and cached...`;
      }
      if (msg.stage === "compiling") {
        return `Compiling ${asset}...`;
      }
      return `Running ${asset}...`;
    },
    fuelRecoverNote: "Execution hit the Step Limit (Fuel).",
    fuelRecoverBtn: "Re-run with Fuel 100,000",
    infoLabels: {
      mode: "Mode",
      size: "Binary Size",
      imports: "Imports",
      exports: "Exports",
      sandbox: "Memory",
    },
    infoProtocolTitle: "Internal protocol & raw list",
    ok: "OK",
    error: "Error",
    safetyTrapStatus: "Safety Trap Caught",
    safetyTrapResult: (trap) => `Shadow Memory safely intercepted a memory violation (${trap.type})\nDetail: ${trap.message} (pc=${trap.pc}, steps=${trap.steps})`,
    timeout: "Timeout",
    workerError: "Worker Error",
    loadError: "Load Error",
    initError: "Init Error",
    copy: "Copy",
    copied: "Copied",
    copyUnavailable: "N/A",
    fallbackVmBtn: "Run in VM",
    fallbackVmNote: "Wasm compilation failed.",
    compileVmOnlyTip: (lib) => `Live Wasm compile is unavailable for VM-only library ${lib}; use Run (VM).`,
    compileVmOnlyErr: (lib) => `Wasm32 AOT does not bundle VM-only library ${lib}; use Run (VM).`,
    compileExecTimedOut: (sz, ms) => `Wasm compiled (${sz}) — auto-execution stopped after ${ms} ms (inspect WAT or download .wasm).`,
    compileRuntimeErrNote: "Wasm compiled, but auto-execution failed (WAT / download remain available).",
    loopFuelNote: "Fuel applies to VM runs only",
    loadingSample: "Loading sample...",
    sampleLoadErr: (detail) => `Failed to load sample: ${detail}`,
    readOnlyPill: "Read-only",
    readOnlyBanner: "Pre-compiled 0-import Wasm library. Adjust inputs below to test.",
    rawInputRules: "Args (status latency port is_external)",
    rawInputDiscount: "Args (tier=... amount=... payload=...)",
    parensOk: "Parens OK",
    parensUnclosed: (ch, ln) => `Unclosed '${ch}' (Ln ${ln})`,
    parensUnexpected: (ch, ln) => `Unexpected '${ch}' (Ln ${ln})`,
    parensMismatch: (got, exp, ln) => `Mismatch '${got}' (Ln ${ln})`,
    engineLabels: {
      "wasm-js": "VM (R7RS)",
      "net-vm": "Net VM (Loopback)",
      "c99-vm": "C99 LIR VM",
      specialized: (sz) => (sz ? `Specialized (${sz})` : "Specialized Wasm"),
      live: (sz) => (sz ? `Generic (${sz})` : "Generic Evaluator"),
      compiled: "Live Wasm32",
      "zero-import": "0-import",
    },
    shareLoaded: "Restored from shared link.",
    shareFuelClamped: "Restored from link (Fuel clamped to 1..100,000).",
    shareCopiedToast: "Share link copied to clipboard.",
    shareCopiedCompressed: (chars, pct) => `Share link copied (${chars} chars, ${pct}% smaller).`,
    shareLongUrlWarn: (chars) => `Share link copied, but it is long (${chars} chars). Consider downloading the source file if chat/SNS truncates it.`,
    shareTooLongNotice: (maxChars) => `Content exceeds share URL limit (max ${maxChars} source chars). Download the source file instead of truncating.`,
    shareInvalidNotice: "Shared link was invalid or corrupted; loaded default sample.",
    shareDownloadSourceBtn: "Download source",
    copySourceToast: "Source code copied to clipboard.",
    tourTitle: "3-Min Tour",
    tourSteps: [
      "1. Higher-Order Scheme",
      "2. Step Limit Sandbox",
      "3. Specialized Wasm Bench",
      "4. 0-Import Safety Checks",
      "5. Live Wasm Compile",
    ],
    tourCallouts: [
      "map / filter / fold-left run directly inside the browser R7RS VM.",
      "Infinite loops halt deterministically at Fuel = 200.",
      "Compare generic evaluator vs pre-specialized Wasm speed and size.",
      "Inspect a 0-import standalone Wasm, C99 ABI, and safety checks.",
      "The in-browser compiler lowers your code live to Wasm32.",
    ],
    tabGuides: {
      watVm: (sz) => `VM runtime summary (${sz}). Click Compile Wasm to inspect your own WAT.`,
      watLive: (sz) => `WAT text for your live-compiled Wasm (${sz}).`,
      watPreset: (sz) => `Human-readable Wasm text (${sz}).`,
      lir: "Lowered/specialized IR (LIR) and PEG grammar.",
      abi: "Auto-generated C99 header and minimal JS host example.",
      info: "Binary size, external imports, and exported functions.",
    },
    codegenPipeline: {
      badge: "Slim",
      title: "Codegen Pipeline",
      slimLabel: "Browser (Slim)",
      slimPasses: "desugar → CP0 → LVN → ANF → LIR → Pass 135 DCE (x86-64 / AArch64 / C99 / R7RS Scheme / .sld)",
      cliLabel: "CLI (--dce-output)",
      cliPasses: "+ Annotator / RTyper / Braun SSA / Peephole (full optimizations)",
      sizeNote: (sz) => `Lazy Wasm: ${sz || "~7.3 MB"}`,
      openCliBtn: "View CLI command",
      closeLabel: "Close pipeline details",
    },
    codegenRunBtn: "Generate",
    codegenDceOn: "DCE: ON",
    codegenDceOff: "DCE: OFF",
    codegenExecVmBtn: "Run in VM",
    codegenExecVmMode: "Generated R7RS Scheme → proteus-vm.wasm",
    codegenGenerating: "Generating code...",
    codegenIdle: "Select a target or click Generate to preview x86-64 / AArch64 / C99 / R7RS Scheme / Library (.sld) output.",
    codegenMetaSummary: (target, bytes, ms, truncated, dce) =>
      `${target}${dce ? " [DCE]" : ""} — ${formatBytes(bytes)}${ms !== null ? ` · ${ms} ms` : ""}${truncated ? " (truncated at 256 KiB)" : ""}`,
    codegenDlLabel: (ext) => `${ext} ↓`,
    tips: {
      runBtn: "Run immediately in browser VM (Ctrl/⌘+Enter).",
      compileBtn: "Compile to Wasm32 in-browser (~8.9 MB first load).",
      cancelBtn: "Stop and restart the running Web Worker.",
      toggleRight: "Toggle output and inspector panel (Ctrl/⌘+Alt+J).",
      closeRight: "Collapse the right panel to widen the editor.",
      openRight: "Open the output and inspector panel.",
      copySource: "Copy editor source code to clipboard.",
      resetBtn: "Reset code and inputs to defaults.",
      shareBtn: "Copy a shareable link with current code and settings.",
      restoreCanonical: "Restore the default pre-specialized rule.",
      dlWasm: "Download the current Wasm32 binary.",
      parenStatus: "Bracket balance. Click on error to jump to the line.",
      fuelInput: "Max VM execution steps (0 = unlimited).",
      timeoutInput: "Worker stop timeout in ms (500–10,000).",
      tabOutput: "Show stdout, return value, and errors.",
      tabWat: "Inspect and download WAT text.",
      tabCodegen: "Preview x86-64 / AArch64 / Portable C99 / R7RS Scheme / Library (.sld) output via lazy-loaded Wasm.",
      codegenPipeline: "Browser preview uses the slim pipeline (CP0 + LVN + DCE). Click to compare with full CLI optimization.",
      codegenDce: "Toggle dead-code elimination (--dce-output) to strip unreachable LIR and unused runtime helpers across all targets (x86-64, AArch64, C99, R7RS Scheme, Scheme-lib, and live Wasm).",
      tabLir: "Inspect lowered IR (LIR).",
      lirPprint: "Toggle between pretty-printed (pprint) and raw single-line LIR display.",
      tabAbi: "Show C / JavaScript host call examples.",
      tabInfo: "Summary of size, imports, and exports.",
      tabBench: "Compare generic evaluator vs specialized Wasm.",
      benchRun: "Run benchmark inside Web Worker.",
      badgeImports: "Required external host functions (0 = standalone).",
    },
    benchTitle: "Generic vs Specialized Wasm",
    benchIters: "Iterations",
    benchRun: "Run",
    benchSizeLbl: "Binary Size (smaller is better)",
    benchTimeLbl: "Execution Time (shorter is faster)",
    benchHint: "Compare generic evaluator vs pre-specialized Wasm on the same rule.",
    benchRunning: "Measuring...",
    benchSpecCompiling: "Specializing edited rule live...",
    benchSummary: (iters, sizeRatio, speedup) =>
      `${iters.toLocaleString()} evals: ${sizeRatio}× smaller · ${speedup}× faster`,
    benchParityPass: "Parity PASS",
    benchParityFail: "Parity FAIL",
    cliTitle: "Reproduce via CLI",
    watAllOption: "Jump to func",
    watFilterPlaceholder: "Filter...",
    watShowFull: "Full",
    watShowWindow: "Window",
    lirPprintOn: "pprint: ON",
    lirPprintOff: "pprint: OFF",
    watMetaWindow: (shown, total) => `${shown.toLocaleString()} / ${total.toLocaleString()} lines (windowed)`,
    watMetaFunc: (start, end, total, label) => `${label} — Ln ${start}–${end} / ${total.toLocaleString()}`,
    watMetaFilter: (matched, shown, total, q) => `"${q}": ${matched.toLocaleString()} matches (${shown.toLocaleString()} / ${total.toLocaleString()})`,
    watMetaFull: (total) => `All ${total.toLocaleString()} lines`,
    boundsTitle: "Boundary & Sandbox Checks",
    thCheck: "Check",
    thActual: "Actual",
    thExpected: "Expected",
    thStatus: "Status",
    verdictPrefix: "Verdict:",
    snippets: {
      scheme: [
        { id: "add", label: "(+ 1 1)", cat: "basics" },
        { id: "fib", label: "fib(10)", cat: "basics" },
        { id: "closure", label: "Closure", cat: "basics" },
        { id: "hof", label: "Higher-Order (map/filter/fold)", cat: "algo" },
        { id: "qsort", label: "Quicksort", cat: "algo" },
        { id: "tak", label: "Takeuchi (GC)", cat: "algo" },
        { id: "macro", label: "Hygienic Macro", cat: "lang" },
        { id: "library", label: "Module", cat: "lang" },
        { id: "tower", label: "Bignum & Rational", cat: "lang" },
        { id: "guard", label: "Exceptions & Multi-Value", cat: "lang" },
        { id: "callcc", label: "Continuations (call/cc)", cat: "lang" },
        { id: "vm-json-regex", label: "JSON & Regex (VM)", cat: "lang" },
        { id: "vm-srfi-pure", label: "SRFI Data, Show & Random (VM)", cat: "lang" },
        { id: "r7rs-aot", label: "R7RS Conformance (VM + Wasm AOT)", cat: "lang" },
        { id: "r7rs-full", label: "R7RS Full Suite (r7rs_tests.scm / VM)", cat: "lang" },
        { id: "loop-fuel", label: "Infinite Loop (Fuel)", cat: "sandbox" },
        { id: "loop-timeout", label: "Infinite Loop (Timeout)", cat: "sandbox" },
      ],
      mini_rules: [
        { id: "mr-alert", label: "ALERT (503 / 250ms)" },
        { id: "mr-drop", label: "DROP (SSH 22 ext)" },
        { id: "mr-allow", label: "ALLOW (200 / 10ms)" },
        { id: "mr-constfold", label: "Constant Fold (0-arg)" },
        { id: "mr-custom-sla", label: "Custom SLA (2 args elim)" },
        { id: "mr-live", label: "Live Edited Rule" },
      ],
      discount: [
        { id: "dc-gold", label: "Gold (tier=2, 1000)" },
        { id: "dc-silver", label: "Silver (tier=1, 1000)" },
        { id: "dc-regular", label: "Regular (tier=0, 1000)" },
      ],
      net: [
        { id: "net-http-minimal", label: "Minimal HTTP/1.1 (/json)" },
        { id: "net-http-health", label: "HTTP /health" },
        { id: "net-http-html", label: "HTML Live Preview (/page)" },
        { id: "net-http-bad", label: "HTTP 400 Test" },
        { id: "net-tcp-echo", label: "TCP Echo Server" },
      ],
      c99: [
        { id: "c99-hello", label: "Hello + fib(10) (printf/puts)" },
        { id: "c99-struct-ptr", label: "Structs, malloc & qsort" },
        { id: "c99-math-float", label: "Floating-Point (<math.h>)" },
        { id: "c99-bounds-trap", label: "UAF Safety Trap (Shadow Memory)" },
        { id: "c99-fuel-loop", label: "Infinite Loop (Fuel Limit)" },
      ],
    },
  },
};

const WAT_DEFAULT_WINDOW = 500;
const WAT_FUNC_WINDOW = 300;
const WAT_FILTER_CAP = 500;
const SHARE_MAX_HASH = 16384;
const SHARE_WARN_URL_CHARS = 4096;
const SHARE_MAX_DECOMPRESSED_BYTES = 32768;
const SHARE_MAX_SOURCE = 8192;
const SHARE_MAX_INPUT = 1024;
const SHARE_MAX_FUEL = 100000;
const SHARE_DEFAULT_FUEL = 10000;
const SHARE_DEFAULT_TARGET = "x86-64";
const HIGHLIGHT_MAX_CHARS = 32768;
const ASSET_LOAD_TIMEOUT_MS = 60000;
const MINI_RULES_ALL_FIELDS = ["status", "latency", "port", "is_external"];
const isMacOs = /Mac|iPhone|iPad|iPod/i.test((navigator.platform || navigator.userAgent || ""));

let manifest = null;
let worker = null;
let nextReqId = 1;
let pendingTimer = null;
let activeTimeoutConfig = null;
let timeoutSetByLoopSnippet = false;
let activeReqId = 0;
let isRunningNow = false;
let isSourceDirty = false;
let lastParenErrorLine = 0;
let structuredDebounceTimer = null;
let lastInfoSummary = null;
let lastStatusKey = "ready";
let lastStatusState = "idle";
let lastEngineKind = "wasm-js";
let lastWasmBytes = null;
let lastImportCount = null;
let lastVerdict = null;
let lastBenchResult = null;
let lastShareNoticeKey = "";
let lastShareNoticeOpts = null;
let lastCompileNoticeMeta = null;
let lastResidualScheme = "";
let currentWatRelPath = "";
let currentWatLines = [];
let currentWatFuncs = [];
let watShowFull = false;
let currentLirRaw = "";
let lirPprintEnabled = true;
let currentAbiText = "";
let liveWasmBlobUrl = null;
let liveWatBlobUrl = null;
let lastLiveCogen = null;
let lastSnippetId = "fib";
let lastTourStep = 0;
let activeRightTabKey = "output";
let openMenuTrigger = null;
let openSubmenuWrap = null;
const completedTourSteps = new Set();

const panelState = {
  right: "open",
};

const previewCache = new Map();

function getLang() {
  return document.documentElement.getAttribute("data-ui-lang") === "en" ? "en" : "ja";
}

function t() {
  return I18N[getLang()];
}

function setMenuEntryLabel(el, text) {
  if (!el) return;
  const lbl = el.querySelector(".pg-menu-label");
  if (lbl) lbl.textContent = text;
}

function getCurrentPreset() {
  if (!manifest || !Array.isArray(manifest.presets)) return null;
  const id = presetSelect.value;
  return manifest.presets.find((p) => p.id === id) || manifest.presets[0];
}

function isLiveCompileSupported(preset) {
  return Boolean(preset && !preset.readOnlySource && (preset.id === "scheme" || preset.id === "mini_rules"));
}

const AOT_BUNDLED_SCHEME_LIBS = new Set([
  "base", "write", "read", "char", "cxr", "inexact", "complex", "lazy",
  "case-lambda", "file", "process-context", "time", "r5rs",
  "list", "bitwise", "bytevector",
]);
const AOT_BUNDLED_SRFI_LIBS = new Set([1, 8, 9, 26, 88, 89, 145, 151]);
const IMPORT_WRAPPER_HEADS = new Set(["only", "except", "prefix", "rename"]);

function parseTopLevelSexprsForImports(source) {
  const src = String(source || "");
  const n = src.length;
  let i = 0;
  function skipWsAndComments() {
    while (i < n) {
      const c = src[i];
      if (c === " " || c === "\t" || c === "\r" || c === "\n") {
        i += 1;
      } else if (c === ";") {
        while (i < n && src[i] !== "\n") i += 1;
      } else if (c === "#" && src[i + 1] === "|") {
        i += 2;
        let depth = 1;
        while (i < n && depth > 0) {
          if (src[i] === "#" && src[i + 1] === "|") { depth += 1; i += 2; }
          else if (src[i] === "|" && src[i + 1] === "#") { depth -= 1; i += 2; }
          else i += 1;
        }
      } else {
        break;
      }
    }
  }
  function readDatum() {
    skipWsAndComments();
    if (i >= n) return null;
    const c = src[i];
    if (c === "(") {
      i += 1;
      const items = [];
      while (i < n) {
        skipWsAndComments();
        if (i >= n || src[i] === ")") {
          if (i < n) i += 1;
          return items;
        }
        const d = readDatum();
        if (d !== null) items.push(d);
      }
      return items;
    }
    if (c === ")") { i += 1; return null; }
    if (c === "\"") {
      i += 1;
      while (i < n) {
        if (src[i] === "\\") i += 2;
        else if (src[i] === "\"") { i += 1; break; }
        else i += 1;
      }
      return "\"\"";
    }
    if (c === "'" || c === "`" || c === ",") {
      i += 1;
      if (c === "," && src[i] === "@") i += 1;
      return readDatum();
    }
    const start = i;
    while (i < n && !/[\s()";]/.test(src[i])) i += 1;
    return src.slice(start, i);
  }
  const forms = [];
  while (i < n) {
    skipWsAndComments();
    if (i >= n) break;
    const f = readDatum();
    if (f !== null) forms.push(f);
  }
  return forms;
}

function unwrapImportLib(spec) {
  let cur = spec;
  let guard = 0;
  while (Array.isArray(cur) && cur.length >= 2 && typeof cur[0] === "string" && IMPORT_WRAPPER_HEADS.has(cur[0]) && guard < 16) {
    cur = cur[1];
    guard += 1;
  }
  return cur;
}

function isBundledAotLib(lib) {
  if (!Array.isArray(lib) || lib.length !== 2) return false;
  if (lib[0] === "scheme") return AOT_BUNDLED_SCHEME_LIBS.has(lib[1]);
  if (lib[0] === "srfi") return /^\d+$/.test(lib[1]) && AOT_BUNDLED_SRFI_LIBS.has(Number(lib[1]));
  return false;
}

function libKey(lib) {
  return Array.isArray(lib) ? `(${lib.join(" ")})` : String(lib);
}

function detectUnbundledAotImport(source) {
  const forms = parseTopLevelSexprsForImports(source);
  const definedLibs = new Set();
  function collectDefs(list) {
    for (let k = 0; k < list.length; k += 1) {
      const f = list[k];
      if (!Array.isArray(f) || f.length === 0) continue;
      if (f[0] === "begin") collectDefs(f.slice(1));
      else if (f[0] === "define-library" && f.length >= 2 && Array.isArray(f[1])) {
        definedLibs.add(libKey(f[1]));
      }
    }
  }
  collectDefs(forms);
  function checkSpecs(specs) {
    for (let k = 0; k < specs.length; k += 1) {
      const lib = unwrapImportLib(specs[k]);
      if (!Array.isArray(lib)) continue;
      const key = libKey(lib);
      if (!isBundledAotLib(lib) && !definedLibs.has(key)) return key;
    }
    return null;
  }
  function scanForms(list) {
    for (let k = 0; k < list.length; k += 1) {
      const f = list[k];
      if (!Array.isArray(f) || f.length === 0) continue;
      if (f[0] === "begin") {
        const hit = scanForms(f.slice(1));
        if (hit) return hit;
      } else if (f[0] === "import") {
        const hit = checkSpecs(f.slice(1));
        if (hit) return hit;
      } else if (f[0] === "define-library" && f.length >= 3) {
        for (let j = 2; j < f.length; j += 1) {
          const d = f[j];
          if (Array.isArray(d) && d[0] === "import") {
            const hit = checkSpecs(d.slice(1));
            if (hit) return hit;
          }
        }
      }
    }
    return null;
  }
  return scanForms(forms);
}

function syncCompileAvailability() {
  const preset = getCurrentPreset();
  const canCompilePreset = isLiveCompileSupported(preset);
  const vmOnlyLib = (canCompilePreset && preset.id === "scheme")
    ? detectUnbundledAotImport(sourceArea.value)
    : null;
  const blocked = !canCompilePreset || Boolean(vmOnlyLib);
  if (compileBtn) {
    compileBtn.hidden = !canCompilePreset;
    compileBtn.disabled = isRunningNow || blocked;
    if (vmOnlyLib) {
      compileBtn.setAttribute("data-vm-only-lib", vmOnlyLib);
      compileBtn.title = t().compileVmOnlyTip(vmOnlyLib);
    } else {
      compileBtn.removeAttribute("data-vm-only-lib");
      compileBtn.removeAttribute("title");
    }
  }
  if (miCompile) {
    miCompile.hidden = !canCompilePreset;
    miCompile.disabled = isRunningNow || blocked;
  }
}

function isMiniRulesCanonical(preset) {
  if (!preset || preset.id !== "mini_rules") return true;
  return sourceArea.value.trim() === (preset.canonicalSource || "").trim();
}

function computeEngineKind(preset) {
  if (!preset) return "wasm-js";
  if (preset.id === "discount") return "zero-import";
  if (preset.id === "net") return "net-vm";
  if (preset.id === "c99") return "c99-vm";
  if (preset.id === "mini_rules") {
    if (lastLiveCogen && lastLiveCogen.source === sourceArea.value) return "compiled";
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
  if (!Number.isFinite(bytes) || bytes < 0) return "— B";
  const n = Math.floor(bytes);
  if (n < 1024) return `${n.toLocaleString()} B`;
  if (n < 1048576) return `${(n / 1024).toFixed(1)} KB`;
  return `${(n / 1048576).toFixed(2)} MB`;
}

function formatImports(count) {
  const isEn = getLang() === "en";
  if (!Number.isFinite(count) || count < 0) return isEn ? "— imports" : "外部依存 —";
  const n = Math.floor(count);
  if (n === 0) return isEn ? "0 imports" : "外部依存 0";
  return isEn ? `${n} imports` : `外部依存 ${n}`;
}

function setMetrics(bytes, importCount) {
  if (bytes !== undefined && Number.isFinite(bytes) && bytes >= 0) lastWasmBytes = bytes;
  if (importCount !== undefined && Number.isFinite(importCount) && importCount >= 0) lastImportCount = importCount;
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
      if (kind === "specialized" && Number.isFinite(mr.wasmBytes)) sizeText = formatBytes(mr.wasmBytes);
      else if (kind === "live" && Number.isFinite(mr.runnerWasmBytes)) sizeText = formatBytes(mr.runnerWasmBytes);
    }
    enginePill.textContent = labelDef(sizeText);
  } else {
    enginePill.textContent = labelDef || kind;
  }
}

function updateContextLabel() {
  if (!contextLabelEl) return;
  const preset = getCurrentPreset();
  const modeId = preset ? preset.id : "scheme";
  const dict = t();
  const modeShort = dict.modeLabelsShort[modeId] || modeId;
  const snippets = dict.snippets[modeId] || [];
  const item = snippets.find((s) => s.id === lastSnippetId);
  contextLabelEl.textContent = item ? `${modeShort} / ${item.label}` : modeShort;
}

function renderShareNotice() {
  if (!shareNotice || !shareTextEl) return;
  if (!lastShareNoticeKey) {
    shareNotice.hidden = true;
    shareNotice.dataset.level = "";
    if (shareDlSourceBtn) shareDlSourceBtn.hidden = true;
    return;
  }
  const dict = t();
  const opts = lastShareNoticeOpts || {};
  const entry = dict[lastShareNoticeKey];
  shareTextEl.textContent = typeof entry === "function" ? entry(...(opts.args || [])) : (entry || "");
  shareNotice.dataset.level = opts.warn ? "warn" : "";
  if (shareDlSourceBtn) {
    shareDlSourceBtn.textContent = dict.shareDownloadSourceBtn;
    shareDlSourceBtn.hidden = !opts.showDownload;
  }
  shareNotice.hidden = false;
}

function showShareNotice(key, opts) {
  lastShareNoticeKey = key;
  lastShareNoticeOpts = opts || null;
  renderShareNotice();
}

const CODEGEN_CACHE_MAX = 16;
const codegenPreviewCache = new Map();
let currentCodegenLines = [];
let currentCodegenFuncs = [];
let currentCodegenTarget = "x86-64";
let currentCodegenCacheKey = "";
let codegenShowFull = false;
let codegenDceEnabled = true;
let codegenBlobUrl = null;
let lastCodegenMeta = null;

function buildCodegenCacheKey(presetId, target, dce, source) {
  return `${presetId || "scheme"}|${target}|dce=${dce ? 1 : 0}|${source}`;
}

function formatCodegenDceDelta(meta) {
  if (!meta || meta.error || !(meta.totalBytes > 0)) return "";
  const oppKey = buildCodegenCacheKey(meta.presetId, meta.target, !meta.dce, meta.source);
  const opp = codegenPreviewCache.get(oppKey);
  if (!opp || !(opp.totalBytes > 0)) return "";
  if (meta.dce) {
    const offBytes = opp.totalBytes;
    const onBytes = meta.totalBytes;
    const pct = (((offBytes - onBytes) / offBytes) * 100).toFixed(1);
    const sign = onBytes <= offBytes ? `-${pct}%` : `+${Math.abs(Number(pct)).toFixed(1)}%`;
    return ` (${formatBytes(offBytes)} → ${formatBytes(onBytes)}, ${sign})`;
  }
  const offBytes = meta.totalBytes;
  const onBytes = opp.totalBytes;
  const pct = (((offBytes - onBytes) / offBytes) * 100).toFixed(1);
  const sign = onBytes <= offBytes ? `-${pct}%` : `+${Math.abs(Number(pct)).toFixed(1)}%`;
  return ` (DCE ON: ${formatBytes(onBytes)}, ${sign})`;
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
  if (codegenBlobUrl) {
    URL.revokeObjectURL(codegenBlobUrl);
    codegenBlobUrl = null;
  }
}

function setSourceDirty(dirty) {
  isSourceDirty = Boolean(dirty);
  if (dirtyPill) {
    dirtyPill.hidden = !isSourceDirty;
    dirtyPill.textContent = t().dirtyPill;
  }
}

function syncMenuChecks() {
  const activeMode = presetSelect.value || "scheme";
  for (let i = 0; i < modeMenuItems.length; i += 1) {
    const item = modeMenuItems[i];
    if (!item) continue;
    item.setAttribute("aria-checked", String(item.getAttribute("data-preset") === activeMode));
  }

  const curFuel = String(parseInt(fuelInput.value, 10) || 0);
  for (let i = 0; i < miFuelItems.length; i += 1) {
    const item = miFuelItems[i];
    if (!item) continue;
    item.setAttribute("aria-checked", String(item.getAttribute("data-fuel") === curFuel));
  }

  const curTo = String(parseInt(timeoutInput.value, 10) || 2000);
  for (let i = 0; i < miToItems.length; i += 1) {
    const item = miToItems[i];
    if (!item) continue;
    item.setAttribute("aria-checked", String(item.getAttribute("data-timeout") === curTo));
  }

  if (miToggleRight) {
    miToggleRight.setAttribute("aria-checked", String(panelState.right === "open"));
  }

  Object.keys(miViewItems).forEach((k) => {
    const item = miViewItems[k];
    if (!item) return;
    item.setAttribute("aria-checked", String(activeRightTabKey === k));
    if (k === "bench") item.hidden = activeMode !== "mini_rules";
  });

  if (miRun) miRun.disabled = isRunningNow;
  syncCompileAvailability();
  if (miCancel) miCancel.disabled = !isRunningNow;

  syncActiveSnippetMark();
}

function setRunning(running, statusKey) {
  isRunningNow = Boolean(running);
  runBtn.disabled = isRunningNow;
  if (codegenRunBtn) codegenRunBtn.disabled = isRunningNow;
  if (codegenExecVmBtn) codegenExecVmBtn.disabled = isRunningNow;
  if (cancelBtn) cancelBtn.disabled = !isRunningNow;
  if (topProgressEl) topProgressEl.setAttribute("data-active", isRunningNow ? "true" : "false");
  const runAttr = isRunningNow ? "true" : "false";
  if (stdoutPre) stdoutPre.setAttribute("data-running", runAttr);
  if (resultPre) resultPre.setAttribute("data-running", runAttr);
  syncMenuChecks();
  if (isRunningNow) setStatus("running", statusKey || "running");
}

/* --- Right Panel Toggle & inert Focus Evacuation --- */
function syncPanelInert(panelEl, isClosed, fallbackBtn) {
  if (!panelEl) return;
  if (isClosed) {
    if (panelEl.contains(document.activeElement)) {
      const target = fallbackBtn || sourceArea;
      if (target && typeof target.focus === "function") target.focus();
    }
    panelEl.inert = true;
    panelEl.setAttribute("aria-hidden", "true");
  } else {
    panelEl.inert = false;
    panelEl.setAttribute("aria-hidden", "false");
  }
}

function applyPanelState() {
  if (!shellEl) return;
  shellEl.setAttribute("data-panel-right", panelState.right);
  const isOpen = panelState.right === "open";
  syncPanelInert(rightPanelEl, !isOpen, toggleRightBtn);
  if (toggleRightBtn) toggleRightBtn.setAttribute("aria-pressed", String(isOpen));
  syncMenuChecks();
}

function setPanelState(partial) {
  Object.assign(panelState, partial);
  applyPanelState();
}

function toggleRightPanel() {
  setPanelState({ right: panelState.right === "open" ? "closed" : "open" });
}

/* --- Google Docs-style Menu Bar & Cascading Submenus --- */
function getVisibleMenuItems(container) {
  if (!container) return [];
  const list = container.querySelectorAll(":scope > [role^='menuitem'], :scope > .pg-submenu-wrap > [role^='menuitem']");
  const out = [];
  for (let i = 0; i < list.length; i += 1) {
    const el = list[i];
    if (!el.hidden && !el.disabled) out.push(el);
  }
  return out;
}

function closeSubmenu() {
  if (!openSubmenuWrap) return;
  const trigger = openSubmenuWrap.querySelector(":scope > .pg-submenu-trigger");
  const popup = openSubmenuWrap.querySelector(":scope > .pg-submenu-popup");
  if (trigger) trigger.setAttribute("aria-expanded", "false");
  if (popup) {
    popup.hidden = true;
    popup.removeAttribute("data-flip");
  }
  openSubmenuWrap = null;
}

function openSubmenu(wrap) {
  if (!wrap) return;
  if (openSubmenuWrap && openSubmenuWrap !== wrap) closeSubmenu();
  const trigger = wrap.querySelector(":scope > .pg-submenu-trigger");
  const popup = wrap.querySelector(":scope > .pg-submenu-popup");
  if (!trigger || !popup) return;
  openSubmenuWrap = wrap;
  trigger.setAttribute("aria-expanded", "true");
  popup.hidden = false;
  popup.removeAttribute("data-flip");
  if (window.innerWidth > 768) {
    const rect = popup.getBoundingClientRect();
    if (rect.right > window.innerWidth - 8) {
      popup.setAttribute("data-flip", "left");
    }
  }
}

function closeAllMenus(restoreFocus) {
  closeSubmenu();
  if (!openMenuTrigger) return;
  const prevTrigger = openMenuTrigger;
  const popupId = prevTrigger.getAttribute("aria-controls");
  const popup = popupId ? document.getElementById(popupId) : null;
  prevTrigger.setAttribute("aria-expanded", "false");
  if (popup) popup.hidden = true;
  openMenuTrigger = null;
  if (restoreFocus && typeof prevTrigger.focus === "function") prevTrigger.focus();
}

function openMenu(trigger, focusFirst) {
  if (!trigger) return;
  hidePortalTooltip();
  if (openMenuTrigger && openMenuTrigger !== trigger) closeAllMenus(false);
  const popupId = trigger.getAttribute("aria-controls");
  const popup = popupId ? document.getElementById(popupId) : null;
  if (!popup) return;
  openMenuTrigger = trigger;
  trigger.setAttribute("aria-expanded", "true");
  popup.hidden = false;
  syncMenuChecks();
  if (focusFirst) {
    const items = getVisibleMenuItems(popup);
    if (items.length > 0) items[0].focus();
  }
}

function bindSubmenuWrap(wrap) {
  if (!wrap) return;
  const trigger = wrap.querySelector(":scope > .pg-submenu-trigger");
  const popup = wrap.querySelector(":scope > .pg-submenu-popup");
  if (!trigger || !popup) return;

  wrap.addEventListener("pointerenter", (event) => {
    if (event.pointerType === "mouse" && window.innerWidth > 768) openSubmenu(wrap);
  });
  wrap.addEventListener("pointerleave", (event) => {
    if (event.pointerType === "mouse" && window.innerWidth > 768 && openSubmenuWrap === wrap) {
      const related = event.relatedTarget instanceof Element ? event.relatedTarget : null;
      if (!related || !wrap.contains(related)) closeSubmenu();
    }
  });
  trigger.addEventListener("click", (event) => {
    event.stopPropagation();
    if (openSubmenuWrap === wrap) closeSubmenu();
    else openSubmenu(wrap);
  });
  trigger.addEventListener("keydown", (event) => {
    if (event.key === "ArrowRight") {
      event.preventDefault();
      openSubmenu(wrap);
      const items = getVisibleMenuItems(popup);
      if (items.length > 0) items[0].focus();
    }
  });
  popup.addEventListener("keydown", (event) => {
    if (event.key === "ArrowLeft" || event.key === "Escape") {
      event.preventDefault();
      event.stopPropagation();
      closeSubmenu();
      trigger.focus();
    } else if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      event.stopPropagation();
      const items = getVisibleMenuItems(popup);
      if (items.length === 0) return;
      const idx = items.indexOf(document.activeElement);
      const next = event.key === "ArrowDown"
        ? (idx + 1) % items.length
        : (idx - 1 + items.length) % items.length;
      items[next].focus();
    }
  });
}

function setupMenuBar() {
  if (!menubarEl) return;

  for (let i = 0; i < menuTriggers.length; i += 1) {
    const trig = menuTriggers[i];
    if (!trig) continue;
    const popupId = trig.getAttribute("aria-controls");
    const popup = popupId ? document.getElementById(popupId) : null;

    trig.addEventListener("click", (event) => {
      event.stopPropagation();
      if (openMenuTrigger === trig) closeAllMenus(false);
      else openMenu(trig, false);
    });

    trig.addEventListener("pointerenter", (event) => {
      if (event.pointerType === "mouse" && openMenuTrigger && openMenuTrigger !== trig) {
        openMenu(trig, false);
      }
    });

    trig.addEventListener("keydown", (event) => {
      const idx = menuTriggers.indexOf(trig);
      if (event.key === "ArrowDown" || event.key === "Enter" || event.key === " ") {
        event.preventDefault();
        openMenu(trig, true);
      } else if (event.key === "ArrowRight") {
        event.preventDefault();
        const next = menuTriggers[(idx + 1) % menuTriggers.length];
        if (next) next.focus();
      } else if (event.key === "ArrowLeft") {
        event.preventDefault();
        const prev = menuTriggers[(idx - 1 + menuTriggers.length) % menuTriggers.length];
        if (prev) prev.focus();
      }
    });

    if (popup) {
      popup.addEventListener("keydown", (event) => {
        if (event.key === "ArrowDown" || event.key === "ArrowUp") {
          event.preventDefault();
          const items = getVisibleMenuItems(popup);
          if (items.length === 0) return;
          const idx = items.indexOf(document.activeElement);
          const next = event.key === "ArrowDown"
            ? (idx + 1) % items.length
            : (idx - 1 + items.length) % items.length;
          items[next].focus();
        } else if (event.key === "ArrowRight") {
          const idx = menuTriggers.indexOf(openMenuTrigger);
          if (idx >= 0) {
            event.preventDefault();
            const next = menuTriggers[(idx + 1) % menuTriggers.length];
            openMenu(next, true);
          }
        } else if (event.key === "ArrowLeft") {
          const idx = menuTriggers.indexOf(openMenuTrigger);
          if (idx >= 0) {
            event.preventDefault();
            const prev = menuTriggers[(idx - 1 + menuTriggers.length) % menuTriggers.length];
            openMenu(prev, true);
          }
        }
      });

      const directEntries = popup.querySelectorAll(":scope > .pg-menu-entry:not(.pg-submenu-trigger)");
      for (let j = 0; j < directEntries.length; j += 1) {
        directEntries[j].addEventListener("pointerenter", (event) => {
          if (event.pointerType === "mouse" && openSubmenuWrap && popup.contains(openSubmenuWrap)) {
            closeSubmenu();
          }
        });
      }
    }
  }

  const staticSubmenus = menubarEl.querySelectorAll(".pg-submenu-wrap");
  for (let i = 0; i < staticSubmenus.length; i += 1) {
    bindSubmenuWrap(staticSubmenus[i]);
  }

  document.addEventListener("pointerdown", (event) => {
    if (!openMenuTrigger) return;
    const raw = event.target;
    if (raw instanceof Element && menubarEl.contains(raw)) return;
    closeAllMenus(false);
  });
}

/* --- Native Dialog Helpers --- */
function openModalDialog(dialog) {
  if (!dialog) return;
  closeAllMenus(false);
  if (typeof dialog.showModal === "function") dialog.showModal();
  else dialog.setAttribute("open", "open");
}

function closeModalDialog(dialog) {
  if (!dialog) return;
  if (typeof dialog.close === "function") dialog.close();
  else dialog.removeAttribute("open");
}

function bindDialogBackdropClose(dialog) {
  if (!dialog) return;
  dialog.addEventListener("click", (event) => {
    if (event.target === dialog) closeModalDialog(dialog);
  });
}

/* --- Calm Single Fixed Portal Tooltip (380ms delay, WCAG 1.4.13) --- */
let tipOpenTimer = null;
let tipHideTimer = null;
let tipActiveTarget = null;
let tipSuppressedTarget = null;

function clearTipTimers() {
  if (tipOpenTimer !== null) {
    window.clearTimeout(tipOpenTimer);
    tipOpenTimer = null;
  }
  if (tipHideTimer !== null) {
    window.clearTimeout(tipHideTimer);
    tipHideTimer = null;
  }
}

function resolveTipText(key) {
  if (!key) return "";
  return (t().tips || {})[key] || "";
}

function hidePortalTooltip() {
  clearTipTimers();
  if (tipActiveTarget) {
    tipActiveTarget.removeAttribute("aria-describedby");
    tipActiveTarget = null;
  }
  if (tooltipEl) {
    tooltipEl.hidden = true;
    tooltipEl.removeAttribute("data-placement");
  }
}

function positionPortalTooltip(target) {
  if (!tooltipEl || !target) return;
  const rect = target.getBoundingClientRect();
  tooltipEl.hidden = false;
  const vw = window.innerWidth;
  const vh = window.innerHeight;
  const tw = tooltipEl.offsetWidth || 200;
  const th = tooltipEl.offsetHeight || 36;
  const gap = 8;
  let x = rect.left + (rect.width - tw) / 2;
  let y = rect.bottom + gap;
  let placement = "bottom";

  if (rect.bottom + gap + th + 8 > vh && rect.top - gap - th >= 8) {
    y = rect.top - gap - th;
    placement = "top";
  }
  x = Math.max(8, Math.min(vw - tw - 8, x));
  y = Math.max(8, Math.min(vh - th - 8, y));
  tooltipEl.style.setProperty("--tip-x", `${Math.round(x)}px`);
  tooltipEl.style.setProperty("--tip-y", `${Math.round(y)}px`);
  tooltipEl.setAttribute("data-placement", placement);
}

function showPortalTooltip(target) {
  if (!tooltipEl || !target || target === tipSuppressedTarget) return;
  const vmOnlyLib = target === compileBtn ? compileBtn.getAttribute("data-vm-only-lib") : "";
  const text = vmOnlyLib
    ? t().compileVmOnlyTip(vmOnlyLib)
    : resolveTipText(target.getAttribute("data-tip-key"));
  if (!text) return;
  if (tipActiveTarget && tipActiveTarget !== target) {
    tipActiveTarget.removeAttribute("aria-describedby");
  }
  tipActiveTarget = target;
  tooltipEl.textContent = text;
  positionPortalTooltip(target);
  target.setAttribute("aria-describedby", "pg-tooltip");
}

function setupPortalTooltips() {
  if (!tooltipEl) return;

  document.addEventListener("pointerover", (event) => {
    if (event.pointerType !== "mouse") return;
    const raw = event.target;
    if (!(raw instanceof Element)) return;
    if (tooltipEl.contains(raw)) {
      if (tipHideTimer !== null) {
        window.clearTimeout(tipHideTimer);
        tipHideTimer = null;
      }
      return;
    }
    const trigger = raw.closest("[data-tip-key]");
    if (!trigger || trigger === tipSuppressedTarget) return;
    if (trigger === tipActiveTarget) {
      if (tipHideTimer !== null) {
        window.clearTimeout(tipHideTimer);
        tipHideTimer = null;
      }
      return;
    }
    clearTipTimers();
    tipOpenTimer = window.setTimeout(() => showPortalTooltip(trigger), 380);
  });

  document.addEventListener("pointerout", (event) => {
    if (event.pointerType !== "mouse") return;
    const raw = event.target;
    if (!(raw instanceof Element)) return;
    const trigger = raw.closest("[data-tip-key]");
    const related = event.relatedTarget instanceof Element ? event.relatedTarget : null;
    if (trigger && (!related || !trigger.contains(related))) {
      if (tipSuppressedTarget === trigger) tipSuppressedTarget = null;
      if (tipOpenTimer !== null) {
        window.clearTimeout(tipOpenTimer);
        tipOpenTimer = null;
      }
      if (related && tooltipEl.contains(related)) return;
      tipHideTimer = window.setTimeout(hidePortalTooltip, 120);
    } else if (tooltipEl.contains(raw) && (!related || !tooltipEl.contains(related))) {
      tipHideTimer = window.setTimeout(hidePortalTooltip, 120);
    }
  });

  tooltipEl.addEventListener("pointerenter", () => {
    if (tipHideTimer !== null) {
      window.clearTimeout(tipHideTimer);
      tipHideTimer = null;
    }
  });

  tooltipEl.addEventListener("pointerleave", () => {
    tipHideTimer = window.setTimeout(hidePortalTooltip, 120);
  });

  document.addEventListener("focusin", (event) => {
    const raw = event.target;
    if (!(raw instanceof Element)) return;
    const trigger = raw.closest("[data-tip-key]");
    if (!trigger || !trigger.matches(":focus-visible")) return;
    clearTipTimers();
    tipOpenTimer = window.setTimeout(() => showPortalTooltip(trigger), 200);
  });

  document.addEventListener("focusout", (event) => {
    const raw = event.target;
    if (raw instanceof Element && raw.closest("[data-tip-key]") === tipSuppressedTarget) {
      tipSuppressedTarget = null;
    }
    hidePortalTooltip();
  });

  window.addEventListener("scroll", hidePortalTooltip, true);
}

/* --- Worker Management --- */
const PROGRESS_BANNER_DELAY_MS = 180;
let progressShowTimer = null;
let pendingProgressText = "";

function hideProgressBanner() {
  if (progressShowTimer !== null) {
    window.clearTimeout(progressShowTimer);
    progressShowTimer = null;
  }
  pendingProgressText = "";
  if (progressBanner) progressBanner.hidden = true;
}

function renderProgress(msg) {
  if (!progressBanner) return;
  pendingProgressText = t().progressText(msg);
  if (!progressBanner.hidden) {
    progressBanner.textContent = pendingProgressText;
    return;
  }
  if (progressShowTimer === null) {
    progressShowTimer = window.setTimeout(() => {
      progressShowTimer = null;
      if (!isRunningNow || !progressBanner || !pendingProgressText) return;
      progressBanner.textContent = pendingProgressText;
      progressBanner.hidden = false;
    }, PROGRESS_BANNER_DELAY_MS);
  }
}

function clearPendingTimer() {
  if (pendingTimer !== null) {
    window.clearTimeout(pendingTimer);
    pendingTimer = null;
  }
  activeTimeoutConfig = null;
}

function armTimeout(reqId, ms, onTimeout) {
  if (pendingTimer !== null) {
    window.clearTimeout(pendingTimer);
  }
  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) return;
    activeReqId = 0;
    activeTimeoutConfig = null;
    onTimeout();
  }, ms);
}

const swPending = new Map();
let swReady = false;
let swInitAttempted = false;
let swWorker = null;
let pendingNetPreviewPath = "";

function ensureSwWorker() {
  if (!swWorker) {
    swWorker = new Worker("./playground-worker.js", { type: "module" });
    swWorker.addEventListener("message", (event) => {
      const msg = event.data || {};
      if (msg.type === "progress") return;
      const resolver = swPending.get(msg.id);
      if (resolver) {
        swPending.delete(msg.id);
        resolver(msg);
      }
    });
  }
  return swWorker;
}

function handleSwVirtualHttp(event) {
  const data = event.data || {};
  if (data.type !== "virtual-http-request" || !event.ports || !event.ports[0]) {
    return;
  }
  const port = event.ports[0];
  const reqId = nextReqId;
  nextReqId += 1;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 500000);
  const w = ensureSwWorker();
  const timer = window.setTimeout(() => {
    if (swPending.has(reqId)) {
      swPending.delete(reqId);
      port.postMessage({ status: 504, headers: [{ name: "content-type", value: "text/plain; charset=utf-8" }], bodyBytes: "Timed out" });
    }
  }, 14000);
  swPending.set(reqId, (reply) => {
    window.clearTimeout(timer);
    if (!reply || !reply.ok || !Array.isArray(reply.exchanges) || reply.exchanges.length === 0) {
      port.postMessage({
        status: 502,
        headers: [{ name: "content-type", value: "text/plain; charset=utf-8" }],
        bodyBytes: (reply && reply.error) ? reply.error : "Bad Gateway",
      });
      return;
    }
    const ex = reply.exchanges[0];
    const parsed = ex.parsed || { statusCode: 200, headers: [] };
    port.postMessage({
      status: parsed.statusCode > 0 ? parsed.statusCode : 200,
      headers: parsed.headers || [],
      bodyBytes: ex.bodyBytes || new Uint8Array(0),
    });
  });
  w.postMessage({
    id: reqId,
    type: "sw-http",
    source: sourceArea.value,
    netMethod: data.method || "GET",
    netPath: data.path || "/",
    netBody: data.body || "",
    fuelLimit: fuel,
  });
}

const PREVIEW_MAX_BYTES = 65536;

function escapeHtmlText(str) {
  return String(str || "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function getHttpHeaderValue(headers, name) {
  if (!Array.isArray(headers) || !name) return "";
  const lower = name.toLowerCase();
  for (let i = 0; i < headers.length; i += 1) {
    const h = headers[i];
    if (h && typeof h.name === "string" && h.name.trim().toLowerCase() === lower) {
      return typeof h.value === "string" ? h.value : String(h.value || "");
    }
  }
  return "";
}

function isHtmlHttpResponse(parsed) {
  if (!parsed || typeof parsed !== "object") return false;
  const ct = getHttpHeaderValue(parsed.headers, "content-type");
  if (/\b(?:text\/html|application\/xhtml\+xml)\b/i.test(ct)) return true;
  if (!ct && typeof parsed.body === "string") {
    return /^(?:<!doctype\s+html\b|<html\b)/i.test(parsed.body.trim());
  }
  return false;
}

function buildPreviewSrcdoc(parsed) {
  const rawBody = parsed && typeof parsed.body === "string" ? parsed.body : "";
  const body = rawBody.length > PREVIEW_MAX_BYTES ? rawBody.slice(0, PREVIEW_MAX_BYTES) : rawBody;
  if (isHtmlHttpResponse(parsed)) {
    return body;
  }
  const fallback = body || (parsed && parsed.statusLine) || "";
  return `<!doctype html><html><body><pre>${escapeHtmlText(fallback)}</pre></body></html>`;
}

function syncNetProtoUi() {
  if (!netProtoEl) return;
  const isRaw = netProtoEl.value === "raw";
  if (netMethodWrap) netMethodWrap.hidden = isRaw;
  if (netPathWrap) netPathWrap.hidden = isRaw;
  if (inputNetWrap) inputNetWrap.setAttribute("data-proto", isRaw ? "raw" : "http");
}

function clearNetPreview() {
  if (netPreviewWrap) netPreviewWrap.hidden = true;
  if (netPreviewFrameEl) {
    netPreviewFrameEl.removeAttribute("src");
    netPreviewFrameEl.srcdoc = "";
    netPreviewFrameEl.hidden = true;
  }
  if (netPreviewStatusEl) netPreviewStatusEl.textContent = "";
}

function renderNetPreviewDocument(rawPath, parsed) {
  if (!netPreviewFrameEl || !netPreviewUrlEl) return;
  const clean = (rawPath || "/").trim();
  const norm = clean.startsWith("/") ? clean : `/${clean}`;
  netPreviewUrlEl.value = norm;
  netPreviewFrameEl.removeAttribute("src");
  netPreviewFrameEl.srcdoc = buildPreviewSrcdoc(parsed);
  netPreviewFrameEl.hidden = false;
  if (netPreviewStatusEl) {
    const statusText = parsed && parsed.statusLine ? parsed.statusLine : "200 OK";
    netPreviewStatusEl.textContent = `${statusText} · sandbox`;
  }
}

function updateNetPreviewFallbackText() {
  if (!netPreviewStatusEl) return;
  const isEn = getLang() === "en";
  if (swReady) {
    netPreviewStatusEl.textContent = isEn ? "Sandbox srcdoc ready" : "sandbox srcdoc 準備完了";
  } else {
    netPreviewStatusEl.textContent = isEn ? "Sandbox srcdoc" : "sandbox srcdoc";
  }
}

function markSwReadyAndFlush() {
  swReady = true;
  ensureSwWorker();
  updateNetPreviewFallbackText();
  if (pendingNetPreviewPath) {
    const p = pendingNetPreviewPath;
    pendingNetPreviewPath = "";
    loadNetPreviewFrame(p);
  }
}

function ensureNetServiceWorker() {
  if (swInitAttempted) {
    updateNetPreviewFallbackText();
    return;
  }
  swInitAttempted = true;
  ensureSwWorker();
  if (!("serviceWorker" in navigator) || !window.isSecureContext) {
    swReady = false;
    updateNetPreviewFallbackText();
    return;
  }
  navigator.serviceWorker.addEventListener("message", handleSwVirtualHttp);
  navigator.serviceWorker.register("./playground-sw.js").then(
    () => navigator.serviceWorker.ready,
    () => null
  ).then(
    (reg) => {
      if (!reg) {
        swReady = false;
        updateNetPreviewFallbackText();
        return;
      }
      markSwReadyAndFlush();
    },
    () => {
      swReady = false;
      updateNetPreviewFallbackText();
    }
  );
}

function loadNetPreviewFrame(rawPath) {
  if (!netPreviewFrameEl || !netPreviewUrlEl) return;
  const clean = (rawPath || "/").trim();
  const norm = clean.startsWith("/") ? clean : `/${clean}`;
  netPreviewUrlEl.value = norm;
  pendingNetPreviewPath = "";
  const reqId = nextReqId;
  nextReqId += 1;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 500000);
  const w = ensureSwWorker();
  if (netPreviewStatusEl) {
    netPreviewStatusEl.textContent = getLang() === "en" ? "Loading..." : "読込中...";
  }
  const timer = window.setTimeout(() => {
    if (swPending.has(reqId)) {
      swPending.delete(reqId);
      renderNetPreviewDocument(norm, { statusLine: "504 Gateway Timeout", headers: [], body: "Virtual HTTP preview timed out." });
    }
  }, 14000);
  swPending.set(reqId, (reply) => {
    window.clearTimeout(timer);
    if (!reply || !reply.ok || !Array.isArray(reply.exchanges) || reply.exchanges.length === 0) {
      renderNetPreviewDocument(norm, {
        statusLine: "502 Bad Gateway",
        headers: [],
        body: (reply && reply.error) ? reply.error : "Bad Gateway",
      });
      return;
    }
    const ex = reply.exchanges[0];
    renderNetPreviewDocument(norm, ex.parsed || { statusLine: "200 OK", headers: [], body: ex.resText || "" });
  });
  w.postMessage({
    id: reqId,
    type: "sw-http",
    source: sourceArea.value,
    netMethod: "GET",
    netPath: norm,
    netBody: "",
    fuelLimit: fuel,
  });
}

function spawnWorker() {
  if (worker) worker.terminate();
  worker = new Worker("./playground-worker.js", { type: "module" });
  worker.addEventListener("message", (event) => {
    const msg = event.data || {};
    if (msg.id !== activeReqId) return;
    if (msg.type === "progress") {
      renderProgress(msg);
      if (activeTimeoutConfig && activeTimeoutConfig.reqId === msg.id) {
        if (msg.stage === "downloading" || msg.stage === "compiling") {
          armTimeout(msg.id, ASSET_LOAD_TIMEOUT_MS, activeTimeoutConfig.onTimeout);
        } else if (msg.stage === "running") {
          armTimeout(msg.id, activeTimeoutConfig.execMs, activeTimeoutConfig.onTimeout);
        }
      }
      return;
    }
    if (msg.type === "compile-ready") {
      const preset = getCurrentPreset();
      syncLiveCompileArtifacts(msg, preset, sourceArea.value);
      setMetrics(
        msg.wasmBytes > 0 ? msg.wasmBytes : undefined,
        Array.isArray(msg.imports) ? msg.imports.length : undefined
      );
      setEnginePill("compiled");
      if (msg.mode) modeLabel.textContent = msg.mode;
      const rawExecMs = parseInt(timeoutInput.value, 10) || 2000;
      const execTimeoutMs = Math.min(10000, Math.max(200, rawExecMs));
      armTimeout(msg.id, execTimeoutMs, () => handleCompiledExecTimeout(msg, execTimeoutMs));
      return;
    }
    clearPendingTimer();
    hideProgressBanner();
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
    if (msg.type === "codegen-preview") {
      renderCodegenResponse(msg);
      return;
    }
    renderResponse(msg);
  });
  worker.addEventListener("error", (event) => {
    if (msg.type === "compile-ready") {
      const preset = getCurrentPreset();
      syncLiveCompileArtifacts(msg, preset, sourceArea.value);
      setMetrics(
        msg.wasmBytes > 0 ? msg.wasmBytes : undefined,
        Array.isArray(msg.imports) ? msg.imports.length : undefined
      );
      setEnginePill("compiled");
      if (msg.mode) modeLabel.textContent = msg.mode;
      const rawExecMs = parseInt(timeoutInput.value, 10) || 2000;
      const execTimeoutMs = Math.min(10000, Math.max(200, rawExecMs));
      armTimeout(msg.id, execTimeoutMs, () => handleCompiledExecTimeout(msg, execTimeoutMs));
      return;
    }
    clearPendingTimer();
    hideProgressBanner();
    setRunning(false);
    benchRunBtn.disabled = false;
    if (errorActionsWrap) errorActionsWrap.hidden = true;
    stdoutPre.textContent = "";
    setStatus("error", "workerError");
    resultPre.setAttribute("data-state", "error");
    resultPre.textContent = event.message || "Worker execution error";
  });
}

function cancelCurrent() {
  clearPendingTimer();
  activeReqId = 0;
  spawnWorker();
  hideProgressBanner();
  setRunning(false);
  benchRunBtn.disabled = false;
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  stdoutPre.textContent = "";
  setStatus("idle", "cancelled");
  resultPre.setAttribute("data-state", "idle");
  resultPre.textContent = t().cancelledNote;
}

function copyToClipboard(text, button) {
  const dict = t();
  if (!button) return;
  if (!navigator.clipboard || typeof navigator.clipboard.writeText !== "function") {
    button.textContent = dict.copyUnavailable;
    window.setTimeout(() => { button.textContent = t().copy; }, 1600);
    return;
  }
  navigator.clipboard.writeText(text || "").then(
    () => {
      button.textContent = t().copied;
      window.setTimeout(() => { button.textContent = t().copy; }, 1600);
    },
    () => {
      button.textContent = t().copyUnavailable;
      window.setTimeout(() => { button.textContent = t().copy; }, 1600);
    }
  );
}

function copySourceText() {
  if (!navigator.clipboard || typeof navigator.clipboard.writeText !== "function") return;
  navigator.clipboard.writeText(sourceArea.value || "").then(
    () => showShareNotice("copySourceToast"),
    () => {}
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
  const wasmUrl = `./${wasmRel}`;
  const watUrl = `./${watRel}`;
  const wasmName = basenameOf(wasmRel);
  const watName = basenameOf(watRel);
  if (dlWasmLink) { dlWasmLink.setAttribute("href", wasmUrl); dlWasmLink.setAttribute("download", wasmName); }
  if (dlWatLink) { dlWatLink.setAttribute("href", watUrl); dlWatLink.setAttribute("download", watName); }
  if (miDlWasmLink) { miDlWasmLink.setAttribute("href", wasmUrl); miDlWasmLink.setAttribute("download", wasmName); }
  if (miDlWatLink) { miDlWatLink.setAttribute("href", watUrl); miDlWatLink.setAttribute("download", watName); }
}

function setLiveDownloadLinks(wasmBase64, watText, baseName) {
  revokeLiveBlobUrls();
  const bin = atob(wasmBase64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) bytes[i] = bin.charCodeAt(i);
  liveWasmBlobUrl = URL.createObjectURL(new Blob([bytes], { type: "application/wasm" }));
  liveWatBlobUrl = URL.createObjectURL(new Blob([watText || ""], { type: "text/plain;charset=utf-8" }));
  const wasmName = `${baseName}.wasm`;
  const watName = `${baseName}.wat`;
  if (dlWasmLink) { dlWasmLink.setAttribute("href", liveWasmBlobUrl); dlWasmLink.setAttribute("download", wasmName); }
  if (dlWatLink) { dlWatLink.setAttribute("href", liveWatBlobUrl); dlWatLink.setAttribute("download", watName); }
  if (miDlWasmLink) { miDlWasmLink.setAttribute("href", liveWasmBlobUrl); miDlWasmLink.setAttribute("download", wasmName); }
  if (miDlWatLink) { miDlWatLink.setAttribute("href", liveWatBlobUrl); miDlWatLink.setAttribute("download", watName); }
}

/* --- Syntax Highlighting (CSP-safe DOM nodes, 32,768 char cap) --- */
const SCHEME_KEYWORDS = new Set([
  "define", "define-syntax", "syntax-rules", "define-library", "export", "import", "begin",
  "lambda", "let", "let*", "letrec", "if", "cond", "else", "case", "and", "or", "not",
  "quote", "set!", "guard", "raise", "values", "call-with-values", "define-export",
  "display", "newline", "map", "filter", "fold-left", "list", "append", "reverse", "length",
  "car", "cdr", "null?", "pair?", "eq?", "equal?", "even?", "odd?", "quotient", "remainder",
]);

const RULE_KEYWORDS = new Set(["status", "latency", "port", "is_external", "tier", "amount", "payload"]);

const C99_KEYWORDS = new Set([
  "auto", "break", "case", "char", "const", "continue", "default", "do", "double", "else",
  "enum", "extern", "float", "for", "goto", "if", "inline", "int", "long", "register",
  "restrict", "return", "short", "signed", "sizeof", "static", "struct", "switch", "typedef",
  "union", "unsigned", "void", "volatile", "while", "NULL", "size_t", "int64_t", "uint64_t",
  "int32_t", "uint32_t", "bool", "true", "false",
]);

function appendTokSpan(parent, cls, text) {
  if (!text) return;
  if (!cls) {
    parent.appendChild(document.createTextNode(text));
    return;
  }
  const sp = document.createElement("span");
  sp.className = cls;
  sp.textContent = text;
  parent.appendChild(sp);
}

function renderSyntaxHighlight(text, presetId) {
  if (!highlightLayer) return;
  const src = String(text || "");
  highlightLayer.textContent = "";
  if (src.length > HIGHLIGHT_MAX_CHARS) {
    highlightLayer.textContent = `${src}\n`;
    return;
  }
  const isC99 = presetId === "c99";
  const isScheme = presetId === "scheme" || presetId === "discount" || presetId === "net";
  const kwSet = isC99 ? C99_KEYWORDS : (isScheme ? SCHEME_KEYWORDS : RULE_KEYWORDS);
  const frag = document.createDocumentFragment();
  let i = 0;
  const n = src.length;
  while (i < n) {
    const ch = src[i];
    if (isC99) {
      if (ch === "/" && i + 1 < n && src[i + 1] === "/") {
        let j = i + 2;
        while (j < n && src[j] !== "\n") j += 1;
        appendTokSpan(frag, "tok-comment", src.slice(i, j));
        i = j;
        continue;
      }
      if (ch === "/" && i + 1 < n && src[i + 1] === "*") {
        let j = i + 2;
        while (j + 1 < n && !(src[j] === "*" && src[j + 1] === "/")) j += 1;
        j = j + 1 < n ? j + 2 : n;
        appendTokSpan(frag, "tok-comment", src.slice(i, j));
        i = j;
        continue;
      }
      if (ch === "#" && (i === 0 || src[i - 1] === "\n")) {
        let j = i + 1;
        while (j < n && src[j] !== "\n") j += 1;
        appendTokSpan(frag, "tok-keyword", src.slice(i, j));
        i = j;
        continue;
      }
      if (ch === "\"" || ch === "'") {
        const quote = ch;
        let j = i + 1;
        while (j < n) {
          if (src[j] === "\\" && j + 1 < n) { j += 2; continue; }
          if (src[j] === quote) { j += 1; break; }
          j += 1;
        }
        appendTokSpan(frag, "tok-string", src.slice(i, j));
        i = j;
        continue;
      }
      if (ch === "(" || ch === ")" || ch === "[" || ch === "]" || ch === "{" || ch === "}") {
        appendTokSpan(frag, "tok-paren", ch);
        i += 1;
        continue;
      }
      if (ch >= "0" && ch <= "9") {
        let j = i;
        while (j < n && /[0-9.xXa-fA-FuUlL]/.test(src[j])) j += 1;
        appendTokSpan(frag, "tok-number", src.slice(i, j));
        i = j;
        continue;
      }
      if (/[A-Za-z_]/.test(ch)) {
        let j = i;
        while (j < n && /[A-Za-z0-9_]/.test(src[j])) j += 1;
        const word = src.slice(i, j);
        if (kwSet.has(word)) appendTokSpan(frag, "tok-keyword", word);
        else appendTokSpan(frag, "", word);
        i = j;
        continue;
      }
      let j = i + 1;
      while (j < n && !/[/#"'()[\]{}0-9A-Za-z_]/.test(src[j])) j += 1;
      appendTokSpan(frag, "", src.slice(i, j));
      i = j;
      continue;
    }
    if ((isScheme && ch === ";") || (!isScheme && ch === "#")) {
      let j = i;
      while (j < n && src[j] !== "\n") j += 1;
      appendTokSpan(frag, "tok-comment", src.slice(i, j));
      i = j;
      continue;
    }
    if (isScheme && ch === "#" && i + 1 < n && src[i + 1] === "|") {
      let j = i + 2;
      let depth = 1;
      while (j < n && depth > 0) {
        if (src[j] === "#" && j + 1 < n && src[j + 1] === "|") {
          depth += 1;
          j += 2;
        } else if (src[j] === "|" && j + 1 < n && src[j + 1] === "#") {
          depth -= 1;
          j += 2;
        } else {
          j += 1;
        }
      }
      appendTokSpan(frag, "tok-comment", src.slice(i, j));
      i = j;
      continue;
    }
    if (isScheme && ch === "#" && i + 1 < n && src[i + 1] === "\\") {
      let j = i + 2;
      if (j < n) {
        if (/[A-Za-z]/.test(src[j])) {
          j += 1;
          while (j < n && /[A-Za-z0-9_-]/.test(src[j])) j += 1;
        } else {
          j += 1;
        }
      }
      appendTokSpan(frag, "tok-string", src.slice(i, j));
      i = j;
      continue;
    }
    if (isScheme && ch === "|") {
      let j = i + 1;
      while (j < n) {
        if (src[j] === "\\" && j + 1 < n) { j += 2; continue; }
        if (src[j] === "|") { j += 1; break; }
        j += 1;
      }
      appendTokSpan(frag, "", src.slice(i, j));
      i = j;
      continue;
    }
    if (ch === "\"") {
      let j = i + 1;
      while (j < n) {
        if (src[j] === "\\" && j + 1 < n) { j += 2; continue; }
        if (src[j] === "\"") { j += 1; break; }
        j += 1;
      }
      appendTokSpan(frag, "tok-string", src.slice(i, j));
      i = j;
      continue;
    }
    if (ch === "(" || ch === ")" || ch === "[" || ch === "]") {
      appendTokSpan(frag, "tok-paren", ch);
      i += 1;
      continue;
    }
    if (ch >= "0" && ch <= "9") {
      let j = i;
      while (j < n && /[0-9./xXa-fA-F]/.test(src[j])) j += 1;
      appendTokSpan(frag, "tok-number", src.slice(i, j));
      i = j;
      continue;
    }
    if (/[A-Za-z_?!+\-*/<>=]/.test(ch)) {
      let j = i;
      while (j < n && /[A-Za-z0-9_?!+\-*/<>=:]/.test(src[j])) j += 1;
      const word = src.slice(i, j);
      if (word === "#t" || word === "#f") appendTokSpan(frag, "tok-number", word);
      else if (kwSet.has(word)) appendTokSpan(frag, "tok-keyword", word);
      else appendTokSpan(frag, "", word);
      i = j;
      continue;
    }
    if (ch === "#" && isScheme && i + 1 < n && (src[i + 1] === "t" || src[i + 1] === "f")) {
      appendTokSpan(frag, "tok-number", src.slice(i, i + 2));
      i += 2;
      continue;
    }
    let j = i + 1;
    while (j < n && !/[;"|()[\]0-9A-Za-z_?!+\-*/<>=#]/.test(src[j])) j += 1;
    appendTokSpan(frag, "", src.slice(i, j));
    i = j;
  }
  if (src.endsWith("\n")) frag.appendChild(document.createTextNode("\n"));
  highlightLayer.appendChild(frag);
  highlightLayer.scrollTop = sourceArea.scrollTop;
  highlightLayer.scrollLeft = sourceArea.scrollLeft;
}

function updateLineNumbers() {
  const count = Math.max(1, sourceArea.value.split("\n").length);
  const nums = new Array(count);
  for (let i = 0; i < count; i += 1) nums[i] = String(i + 1);
  gutterPre.textContent = nums.join("\n");
  gutterPre.scrollTop = sourceArea.scrollTop;
  const preset = getCurrentPreset();
  renderSyntaxHighlight(sourceArea.value, preset ? preset.id : "scheme");
}

function analyzeParens(text, presetId) {
  const isC99 = presetId === "c99";
  const isScheme = presetId === "scheme" || presetId === "discount" || presetId === "net";
  const checkBrackets = isScheme || isC99;
  const checkBraces = isC99;
  const stack = [];
  let line = 1;
  let inString = false;
  let inChar = false;
  let inPipeSymbol = false;
  let inComment = false;
  let inBlockComment = false;
  let schemeBlockCommentDepth = 0;
  let escaped = false;

  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (schemeBlockCommentDepth > 0) {
      if (ch === "\n") {
        line += 1;
      } else if (ch === "#" && i + 1 < text.length && text[i + 1] === "|") {
        schemeBlockCommentDepth += 1;
        i += 1;
      } else if (ch === "|" && i + 1 < text.length && text[i + 1] === "#") {
        schemeBlockCommentDepth -= 1;
        i += 1;
      }
      continue;
    }
    if (ch === "\n") {
      line += 1;
      inComment = false;
      escaped = false;
      continue;
    }
    if (inBlockComment) {
      if (ch === "*" && i + 1 < text.length && text[i + 1] === "/") {
        inBlockComment = false;
        i += 1;
      }
      continue;
    }
    if (inComment) continue;
    if (inString) {
      if (escaped) escaped = false;
      else if (ch === "\\") escaped = true;
      else if (ch === "\"") inString = false;
      continue;
    }
    if (inChar) {
      if (escaped) escaped = false;
      else if (ch === "\\") escaped = true;
      else if (ch === "'") inChar = false;
      continue;
    }
    if (inPipeSymbol) {
      if (escaped) escaped = false;
      else if (ch === "\\") escaped = true;
      else if (ch === "|") inPipeSymbol = false;
      continue;
    }
    if (isC99 && ch === "/" && i + 1 < text.length) {
      if (text[i + 1] === "/") { inComment = true; i += 1; continue; }
      if (text[i + 1] === "*") { inBlockComment = true; i += 1; continue; }
    }
    if (isScheme && ch === ";") { inComment = true; continue; }
    if (!isScheme && !isC99 && ch === "#") { inComment = true; continue; }
    if (isScheme && ch === "#" && i + 1 < text.length && text[i + 1] === "|") {
      schemeBlockCommentDepth = 1;
      i += 1;
      continue;
    }
    if (isScheme && ch === "#" && i + 1 < text.length && text[i + 1] === "\\") {
      if (i + 2 < text.length) {
        if (text[i + 2] === "\n") line += 1;
        i += 2;
      } else {
        i += 1;
      }
      continue;
    }
    if (isScheme && ch === "|") { inPipeSymbol = true; continue; }
    if (ch === "\"") { inString = true; continue; }
    if (isC99 && ch === "'") { inChar = true; continue; }
    if (ch === "(" || (checkBrackets && ch === "[") || (checkBraces && ch === "{")) {
      stack.push({ ch, line });
    } else if (ch === ")" || (checkBrackets && ch === "]") || (checkBraces && ch === "}")) {
      const expectedOpen = ch === ")" ? "(" : (ch === "]" ? "[" : "{");
      if (stack.length === 0) return { ok: false, kind: "unexpected", ch, line };
      const top = stack.pop();
      if (top.ch !== expectedOpen) {
        const expectedClose = top.ch === "(" ? ")" : (top.ch === "[" ? "]" : "}");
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
  cursorPosEl.textContent = `Ln ${lines.length}, Col ${lines[lines.length - 1].length + 1}`;

  const preset = getCurrentPreset();
  const res = analyzeParens(sourceArea.value, preset ? preset.id : "scheme");
  lastParenErrorLine = res.ok ? 0 : (res.line || 0);
  const dict = t();
  if (res.ok) {
    parenStatusEl.setAttribute("data-state", "ok");
    parenStatusEl.textContent = dict.parensOk;
  } else {
    parenStatusEl.setAttribute("data-state", "error");
    if (res.kind === "unclosed") parenStatusEl.textContent = dict.parensUnclosed(res.ch, res.line);
    else if (res.kind === "unexpected") parenStatusEl.textContent = dict.parensUnexpected(res.ch, res.line);
    else parenStatusEl.textContent = dict.parensMismatch(res.ch, res.expected, res.line);
  }
}

function updateMiniRulesEngineState(preset) {
  if (!preset || preset.id !== "mini_rules") {
    restoreCanonicalBtn.hidden = true;
    return;
  }
  const canonical = isMiniRulesCanonical(preset);
  restoreCanonicalBtn.hidden = canonical;
  if (lastLiveCogen && lastLiveCogen.source === sourceArea.value) {
    setEnginePill("compiled");
    setMetrics(lastLiveCogen.bytes, undefined);
    return;
  }
  setEnginePill(canonical ? "specialized" : "live");
  updateDownloadLinks(preset);
  setMetrics(canonical ? preset.wasmBytes : preset.runnerWasmBytes, undefined);
  const targetWat = canonical ? preset.wat : (preset.runnerWat || preset.wat);
  if (targetWat !== currentWatRelPath) loadWatPreview(targetWat);
}

/* --- LIR S-Expression Pretty-Printer (iterative, truncation-safe) --- */
const LIR_BLOCK_HEADS = new Set([
  "%lir-program", "%lir-functions", "%lir-function", "%lir-main",
  "body", "strings", "data", "stackmaps", "weak-fns", "weak-data", "aliases", "top-asm",
]);

function tokenizeSexpr(src) {
  const tokens = [];
  const n = src.length;
  let i = 0;
  while (i < n) {
    const ch = src[i];
    if (ch === " " || ch === "\t" || ch === "\r" || ch === "\n") {
      i += 1;
      continue;
    }
    if (ch === ";") {
      let j = i;
      while (j < n && src[j] !== "\n") j += 1;
      tokens.push({ type: "comment", text: src.slice(i, j) });
      i = j;
      continue;
    }
    if (ch === "(" || ch === ")") {
      tokens.push({ type: ch, text: ch });
      i += 1;
      continue;
    }
    if (ch === "\"") {
      let j = i + 1;
      while (j < n) {
        if (src[j] === "\\" && j + 1 < n) { j += 2; continue; }
        if (src[j] === "\"") { j += 1; break; }
        j += 1;
      }
      tokens.push({ type: "atom", text: src.slice(i, j) });
      i = j;
      continue;
    }
    if (ch === "#" && i + 1 < n && src[i + 1] === "\\") {
      let j = i + 2;
      if (j < n) {
        j += 1;
        while (j < n && !/[\s()"';]/.test(src[j])) j += 1;
      }
      tokens.push({ type: "atom", text: src.slice(i, j) });
      i = j;
      continue;
    }
    let j = i;
    while (j < n && !/[\s()"';]/.test(src[j])) j += 1;
    tokens.push({ type: "atom", text: src.slice(i, j) });
    i = j;
  }
  return tokens;
}

function parseSexprNodes(src) {
  const tokens = tokenizeSexpr(src);
  const roots = [];
  const stack = [];
  for (let i = 0; i < tokens.length; i += 1) {
    const tok = tokens[i];
    if (tok.type === "(") {
      const node = { type: "list", items: [], closed: false, flatLen: 2, hasBlock: false, hasComment: false };
      if (stack.length > 0) stack[stack.length - 1].items.push(node);
      else roots.push(node);
      stack.push(node);
    } else if (tok.type === ")") {
      if (stack.length > 0) {
        const done = stack.pop();
        done.closed = true;
        let len = 2;
        let hasBlock = false;
        let hasComment = false;
        const first = done.items[0];
        if (first && first.type === "atom" && LIR_BLOCK_HEADS.has(first.text)) hasBlock = true;
        for (let k = 0; k < done.items.length; k += 1) {
          const it = done.items[k];
          if (k > 0) len += 1;
          if (it.type === "list") {
            len += it.flatLen;
            if (it.hasBlock) hasBlock = true;
            if (it.hasComment) hasComment = true;
          } else if (it.type === "comment") {
            hasComment = true;
            len += it.text.length;
          } else {
            len += it.text.length;
          }
        }
        done.flatLen = len;
        done.hasBlock = hasBlock;
        done.hasComment = hasComment;
      }
    } else {
      const leaf = { type: tok.type, text: tok.text };
      if (stack.length > 0) stack[stack.length - 1].items.push(leaf);
      else roots.push(leaf);
    }
  }
  while (stack.length > 0) {
    const open = stack.pop();
    open.closed = false;
    open.hasBlock = true;
  }
  return roots;
}

function formatNodeInline(root) {
  const out = [];
  const work = [{ node: root, kind: "emit" }];
  while (work.length > 0) {
    const cur = work.pop();
    if (cur.kind === "text") {
      out.push(cur.text);
      continue;
    }
    const node = cur.node;
    if (node.type !== "list") {
      out.push(node.text);
      continue;
    }
    if (node.closed) work.push({ kind: "text", text: ")" });
    for (let i = node.items.length - 1; i >= 0; i -= 1) {
      work.push({ node: node.items[i], kind: "emit" });
      if (i > 0) work.push({ kind: "text", text: " " });
    }
    out.push("(");
  }
  return out.join("");
}

function formatLirSexpr(sexprText) {
  const roots = parseSexprNodes(sexprText);
  const lines = [];
  const pushIndent = (depth) => "  ".repeat(depth);

  for (let r = 0; r < roots.length; r += 1) {
    const root = roots[r];
    if (root.type !== "list") {
      lines.push(root.text);
      continue;
    }
    const work = [{ kind: "node", node: root, depth: 0 }];
    while (work.length > 0) {
      const cur = work.pop();
      if (cur.kind === "raw") {
        lines.push(cur.text);
        continue;
      }
      const node = cur.node;
      const depth = cur.depth;
      const pad = pushIndent(depth);
      if (node.type !== "list") {
        lines.push(pad + node.text);
        continue;
      }
      if (node.items.length === 0) {
        lines.push(pad + (node.closed ? "()" : "("));
        continue;
      }
      const first = node.items[0];
      const head = first.type === "atom" ? first.text : "";
      const isShortLeaf = node.closed && !node.hasBlock && !node.hasComment && node.flatLen <= 100;
      const isEmptyClause =
        node.closed &&
        (head === "strings" || head === "data" || head === "stackmaps" || head === "weak-fns" || head === "weak-data" || head === "aliases" || head === "top-asm") &&
        node.items.length === 2 &&
        node.items[1].type === "list" &&
        node.items[1].items.length === 0;
      if (isShortLeaf || isEmptyClause) {
        lines.push(pad + formatNodeInline(node));
        continue;
      }
      const isHeaderPair = head === "%lir-function" && node.items.length >= 2 && node.items[1].type === "atom";
      if (isHeaderPair) {
        lines.push(`${pad}(${head} ${node.items[1].text}`);
        if (node.closed) work.push({ kind: "raw", text: `${pad})` });
        for (let i = node.items.length - 1; i >= 2; i -= 1) {
          work.push({ kind: "node", node: node.items[i], depth: depth + 1 });
        }
        continue;
      }
      if (first.type === "atom" && (LIR_BLOCK_HEADS.has(head) || !node.closed)) {
        lines.push(`${pad}(${head}`);
        if (node.closed) work.push({ kind: "raw", text: `${pad})` });
        for (let i = node.items.length - 1; i >= 1; i -= 1) {
          work.push({ kind: "node", node: node.items[i], depth: depth + 1 });
        }
        continue;
      }
      lines.push(`${pad}(`);
      if (node.closed) work.push({ kind: "raw", text: `${pad})` });
      for (let i = node.items.length - 1; i >= 0; i -= 1) {
        work.push({ kind: "node", node: node.items[i], depth: depth + 1 });
      }
    }
  }
  return lines.join("\n");
}

function formatLirPretty(rawText) {
  const src = String(rawText || "");
  if (!src) return "";
  const marker = "=== Lowered LIR ===\n";
  const markerIdx = src.indexOf(marker);
  if (markerIdx >= 0) {
    const prefix = src.slice(0, markerIdx + marker.length);
    const suffix = src.slice(markerIdx + marker.length);
    return prefix + formatLirPretty(suffix);
  }
  const lines = src.split("\n");
  let startLine = 0;
  while (startLine < lines.length) {
    const trimmed = lines[startLine].trim();
    if (trimmed === "" || trimmed.startsWith(";")) startLine += 1;
    else break;
  }
  const header = startLine > 0 ? `${lines.slice(0, startLine).join("\n")}\n` : "";
  const body = lines.slice(startLine).join("\n");
  const trimmedBody = body.trimStart();
  if (!trimmedBody.startsWith("(%lir-program") && !(trimmedBody.startsWith("(") && trimmedBody.includes("%lir-"))) {
    return src;
  }
  return header + formatLirSexpr(body);
}

function renderLirView() {
  if (!lirPre) return;
  lirPre.textContent = lirPprintEnabled ? formatLirPretty(currentLirRaw) : currentLirRaw;
  if (lirPprintBtn) {
    lirPprintBtn.setAttribute("aria-pressed", String(lirPprintEnabled));
    lirPprintBtn.textContent = lirPprintEnabled ? t().lirPprintOn : t().lirPprintOff;
  }
}

function setLirContent(rawText) {
  currentLirRaw = String(rawText || "");
  renderLirView();
}

/* --- WAT & Artifact Inspector --- */
function parseWatFunctions(lines) {
  const funcs = [];
  const re = /^\s*\(func\b(?:\s+(\$[^\s()]+))?/;
  for (let i = 0; i < lines.length; i += 1) {
    const m = lines[i].match(re);
    if (m) {
      funcs.push({ line: i + 1, label: `${m[1] || `(func #${funcs.length})`} (Ln ${i + 1})` });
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
  if (prevVal) watFuncSelect.value = prevVal;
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

function updateWatGuide(isLiveCompiled, bytes) {
  const dict = t();
  const preset = getCurrentPreset();
  const sz = formatBytes(bytes !== undefined ? bytes : (preset ? preset.wasmBytes : null));
  if (isLiveCompiled) guideWatEl.textContent = dict.tabGuides.watLive(sz);
  else if (preset && preset.id === "scheme") guideWatEl.textContent = dict.tabGuides.watVm(sz);
  else guideWatEl.textContent = dict.tabGuides.watPreset(sz);
}

async function fetchFullText(relPath) {
  if (!relPath) return "";
  if (previewCache.has(relPath)) return previewCache.get(relPath);
  const resp = await fetch(`./${relPath}`);
  if (!resp.ok) throw new Error(`Failed to load ./${relPath}: HTTP ${resp.status}`);
  const full = await resp.text();
  previewCache.set(relPath, full);
  return full;
}

async function loadWatPreview(relPath) {
  currentWatRelPath = relPath;
  watPre.textContent = "Loading WAT preview...";
  try {
    const full = await fetchFullText(relPath);
    if (currentWatRelPath !== relPath) return;
    currentWatLines = full.split("\n");
    currentWatFuncs = parseWatFunctions(currentWatLines);
    watShowFull = false;
    watToggleFullBtn.textContent = t().watShowFull;
    populateWatFuncSelect();
    renderWatView();
    const preset = getCurrentPreset();
    const activeBytes = preset && preset.id === "mini_rules" && !isMiniRulesCanonical(preset)
      ? preset.runnerWasmBytes
      : (preset ? preset.wasmBytes : null);
    updateWatGuide(false, activeBytes);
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
      "// Minimal 0-import Wasm32 host call",
      `const bytes = await (await fetch("./${preset.wasm}")).arrayBuffer();`,
      "const { instance } = await WebAssembly.instantiate(bytes, {});",
      "const ex = instance.exports;",
      "const ctx = ex.discount_ctx_create(8192, 1000n);",
      "const price = ex.discount_eval_discount(ctx, 2n, 1000n); // 800n",
    ].join("\n");
  }
  if (preset.id === "mini_rules") {
    return [
      "// Minimal :wasm-js host call (mini_rules.wasm)",
      'import { createProteusHost } from "./proteus-wasm-host.js";',
      "const host = createProteusHost({ maxOutputBytes: 64 * 1024 });",
      `const bytes = await (await fetch("./${preset.wasm}")).arrayBuffer();`,
      "const { instance } = await WebAssembly.instantiate(bytes, host.imports);",
      "host.setMemory(instance.exports.memory);",
      "const ctx = instance.exports.mini_rules_ctx_create(8192, 1000n);",
      "const verdict = instance.exports.mini_rules_eval_rule(ctx, 503n, 250n, 443n, 1n);",
    ].join("\n");
  }
  if (preset.id === "net") {
    return [
      "// Minimal :wasm-js virtual loopback host call (proteus-net-vm.wasm)",
      'import { createProteusHost } from "./proteus-wasm-host.js";',
      "const host = createProteusHost({",
      '  stdin: "#!fuel=500000\\n#!net-port=8080\\n#!net-max-conns=1\\n...",',
      '  virtualNet: { requests: ["GET /json HTTP/1.1\\r\\nHost: localhost\\r\\nConnection: close\\r\\n\\r\\n"] },',
      "});",
      `const bytes = await (await fetch("./${preset.wasm}")).arrayBuffer();`,
      "const { instance } = await WebAssembly.instantiate(bytes, host.imports);",
      "host.setMemory(instance.exports.memory);",
      "const exitCode = instance.exports.proteus_main();",
      "const exchanges = host.getVirtualNetExchanges();",
    ].join("\n");
  }
  if (preset.id === "c99") {
    return [
      "// Minimal :wasm-js host call (proteus-cc.wasm)",
      'import { createProteusHost } from "./proteus-wasm-host.js";',
      'const host = createProteusHost({ stdin: "#!mode=run\\n#!fuel=100000\\nint main(void){ return 0; }" });',
      `const bytes = await (await fetch("./${preset.wasm}")).arrayBuffer();`,
      "const { instance } = await WebAssembly.instantiate(bytes, host.imports);",
      "host.setMemory(instance.exports.memory);",
      "const exitCode = instance.exports.proteus_main();",
      "const stdout = host.getStdout();",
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
  setLirContent("Loading IR preview...");
  abiPre.textContent = "Loading C / JS preview...";

  const irPath = preset.residual || preset.lir;
  const irPromise = irPath
    ? fetchFullText(irPath).then((txt) => {
      const clipped = txt.length > 40000
        ? `${txt.slice(0, 40000)}\n\n... (truncated at 40000 chars of ${txt.length} total)`
        : txt;
      setLirContent(preset.grammarText
        ? `=== PEG Grammar (rules.peg) ===\n${preset.grammarText}\n\n=== Residual Scheme ===\n${clipped}`
        : clipped);
    }).catch((err) => {
      setLirContent(err instanceof Error ? err.message : String(err));
    })
    : Promise.resolve().then(() => {
      setLirContent(preset.id === "c99"
        ? (getLang() === "en" ? "Click Run to inspect lowered C99 LIR." : "「実行」を押すと生成された C99 LIR を表示します。")
        : (getLang() === "en" ? "No pre-generated LIR preview for this preset." : "このプリセットには事前生成 LIR プレビューはありません。"));
    });

  await Promise.all([
    loadWatPreview(watTarget),
    irPromise,
    (async () => {
      const jsSnippet = buildJsHostSnippet(preset);
      if (preset.header) {
        try {
          const hdr = await fetchFullText(preset.header);
          currentAbiText = `/* === ${basenameOf(preset.header)} === */\n${hdr}\n/* === Minimal JavaScript Host Call === */\n${jsSnippet}`;
        } catch (err) {
          currentAbiText = `${err instanceof Error ? err.message : String(err)}\n\n${jsSnippet}`;
        }
      } else {
        currentAbiText = `// No C header for this preset.\n\n${jsSnippet}`;
      }
      abiPre.textContent = currentAbiText;
    })(),
  ]);

  infoPre.textContent = [
    `Preset: ${preset.id}`,
    `Wasm: ./${preset.wasm} (${formatBytes(preset.wasmBytes)})`,
    `WAT lines: ${preset.watLines}`,
    `Imports (${preset.imports.length}):`,
    ...(preset.imports.length > 0 ? preset.imports.map((n) => `  - ${n}`) : ["  (none — 0-import)"]),
    "",
    "Worker Protocol:",
    '  req: { id, type: "run" | "compile" | "benchmark", preset, source, input, fuelLimit }',
  ].join("\n");
  renderInfoSummary({
    mode: typeof t().engineLabels[computeEngineKind(preset)] === "string"
      ? t().engineLabels[computeEngineKind(preset)]
      : preset.id,
    bytes: activeBytes,
    imports: preset.imports.length,
    exports: "—",
    sandbox: preset.id === "scheme" ? "GC 128 MiB" : "Linear arena",
  });
}

function renderInfoSummary(summary) {
  if (summary) lastInfoSummary = summary;
  if (!infoSummaryEl || !lastInfoSummary) return;
  const dict = t();
  infoSummaryEl.textContent = "";
  const rows = [
    [dict.infoLabels.mode, lastInfoSummary.mode],
    [dict.infoLabels.size, formatBytes(lastInfoSummary.bytes)],
    [dict.infoLabels.imports, formatImports(lastInfoSummary.imports)],
    [dict.infoLabels.exports, String(lastInfoSummary.exports)],
    [dict.infoLabels.sandbox, lastInfoSummary.sandbox],
  ];
  for (let i = 0; i < rows.length; i += 1) {
    const box = document.createElement("div");
    box.className = "pg-info-summary-item";
    const dt = document.createElement("dt");
    dt.textContent = rows[i][0];
    const dd = document.createElement("dd");
    dd.textContent = rows[i][1];
    box.appendChild(dt);
    box.appendChild(dd);
    infoSummaryEl.appendChild(box);
  }
}

/* --- Examples Menu with Cascading Submenus --- */
function syncActiveSnippetMark() {
  if (!examplesMenuPopup) return;
  const items = examplesMenuPopup.querySelectorAll("[data-snippet]");
  for (let i = 0; i < items.length; i += 1) {
    items[i].setAttribute("aria-checked", String(items[i].getAttribute("data-snippet") === lastSnippetId));
  }
}

function createMenuEntryButton(item) {
  const btn = document.createElement("button");
  btn.className = "pg-menu-entry";
  btn.type = "button";
  btn.setAttribute("role", "menuitemradio");
  btn.setAttribute("data-snippet", item.id);
  btn.setAttribute("aria-checked", String(item.id === lastSnippetId));

  const check = document.createElement("span");
  check.className = "pg-menu-check";
  check.setAttribute("aria-hidden", "true");
  const label = document.createElement("span");
  label.className = "pg-menu-label";
  label.textContent = item.label;
  btn.appendChild(check);
  btn.appendChild(label);

  btn.addEventListener("click", () => {
    closeAllMenus(false);
    applySnippet(item.id);
  });
  return btn;
}

function renderPresetSnippets(preset) {
  if (!examplesMenuPopup) return;
  examplesMenuPopup.textContent = "";
  if (!preset) return;
  const dict = t();
  const list = dict.snippets[preset.id] || [];

  if (preset.id === "scheme") {
    const order = ["basics", "algo", "lang", "sandbox"];
    for (let g = 0; g < order.length; g += 1) {
      const cat = order[g];
      const items = list.filter((s) => s.cat === cat);
      if (items.length === 0) continue;
      const wrap = document.createElement("div");
      wrap.className = "pg-submenu-wrap";

      const trig = document.createElement("button");
      trig.className = "pg-menu-entry pg-submenu-trigger";
      trig.type = "button";
      trig.setAttribute("role", "menuitem");
      trig.setAttribute("aria-haspopup", "menu");
      trig.setAttribute("aria-expanded", "false");
      trig.setAttribute("aria-controls", `pg-submenu-ex-${cat}`);

      const check = document.createElement("span");
      check.className = "pg-menu-check";
      check.setAttribute("aria-hidden", "true");
      const label = document.createElement("span");
      label.className = "pg-menu-label";
      label.textContent = dict.snippetCategories[cat] || cat;
      const arrow = document.createElement("span");
      arrow.className = "pg-menu-arrow";
      arrow.setAttribute("aria-hidden", "true");
      arrow.textContent = "▸";
      trig.appendChild(check);
      trig.appendChild(label);
      trig.appendChild(arrow);

      const subPopup = document.createElement("div");
      subPopup.id = `pg-submenu-ex-${cat}`;
      subPopup.className = "pg-submenu-popup";
      subPopup.setAttribute("role", "menu");
      subPopup.hidden = true;
      for (let i = 0; i < items.length; i += 1) {
        subPopup.appendChild(createMenuEntryButton(items[i]));
      }

      wrap.appendChild(trig);
      wrap.appendChild(subPopup);
      bindSubmenuWrap(wrap);
      examplesMenuPopup.appendChild(wrap);
    }
    return;
  }

  for (let i = 0; i < list.length; i += 1) {
    examplesMenuPopup.appendChild(createMenuEntryButton(list[i]));
  }
}

/* --- Structured Inputs --- */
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

const C99_SAFETY_TRAP_TYPES = new Set([
  "use-after-free",
  "heap-out-of-bounds",
  "out-of-bounds",
  "double-free",
  "invalid-jmp-buf",
]);

function isC99SafetyTrap(msg) {
  return Boolean(
    msg
    && !msg.ok
    && msg.trap
    && typeof msg.trap.type === "string"
    && C99_SAFETY_TRAP_TYPES.has(msg.trap.type)
  );
}

/* --- Responses --- */
function renderResponse(msg) {
  badgeElapsed.textContent = `${msg.elapsedMs} ms`;
  setMetrics(
    msg.wasmBytes > 0 ? msg.wasmBytes : undefined,
    Array.isArray(msg.imports) ? msg.imports.length : undefined
  );
  if (msg.engineKind) setEnginePill(msg.engineKind);
  if (msg.mode) modeLabel.textContent = msg.mode;
  stdoutPre.textContent = msg.stdout || "";
  if (fallbackWrap) fallbackWrap.hidden = true;
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  if (msg.engineKind !== "compiled") {
    lastCompileNoticeMeta = null;
    lastResidualScheme = "";
    renderCompileNotice();
  }
  setSourceDirty(false);
  if (msg.ok) {
    setStatus("ok", "ok");
    resultPre.setAttribute("data-state", "ok");
    resultPre.textContent = msg.result || "(void)";
  } else if (isC99SafetyTrap(msg)) {
    setStatus("trap", "safetyTrapStatus");
    resultPre.setAttribute("data-state", "trap");
    resultPre.textContent = t().safetyTrapResult(msg.trap);
  } else {
    setStatus("error", "error");
    resultPre.setAttribute("data-state", "error");
    const errText = msg.error || msg.stderr || "Execution failed";
    resultPre.textContent = errText;
    if (errorActionsWrap && errorRecoverNoteEl && recoverFuelBtn && /fuel limit exceeded|out-of-fuel/i.test(errText)) {
      errorRecoverNoteEl.textContent = t().fuelRecoverNote;
      recoverFuelBtn.textContent = t().fuelRecoverBtn;
      errorActionsWrap.hidden = false;
    } else if (fallbackWrap && fallbackNoteEl && fallbackVmBtn && /Wasm32 AOT does not support/i.test(errText)) {
      fallbackNoteEl.textContent = t().fallbackVmNote;
      fallbackVmBtn.textContent = t().fallbackVmBtn;
      fallbackWrap.hidden = false;
    }
  }
  if (typeof msg.lir === "string" && msg.lir.length > 0 && lirPre) {
    setLirContent(msg.lir);
  }
  renderVerdictBanner(msg.verdict || null);
  renderBoundsTable(msg.checks || null);
  if (netResultWrap && netWirePre && netStatusBadgeEl) {
    if (Array.isArray(msg.exchanges) && msg.exchanges.length > 0) {
      const ex = msg.exchanges[0];
      netResultWrap.hidden = false;
      if (netResultTitleEl) {
        netResultTitleEl.textContent = getLang() === "en" ? "Virtual Loopback Wire Trace" : "仮想ループバック送受信トレース";
      }
      if (ex.parsed && ex.parsed.statusCode > 0) {
        netStatusBadgeEl.hidden = false;
        netStatusBadgeEl.setAttribute("data-pass", String(ex.parsed.statusCode < 400));
        netStatusBadgeEl.textContent = ex.parsed.statusLine;
      } else {
        netStatusBadgeEl.hidden = true;
      }
      netWirePre.textContent = `>>> REQUEST (${ex.reqText.length} B)\n${ex.reqText}\n\n<<< RESPONSE (${ex.resText.length} B)\n${ex.resText}`;
      if (netPreviewWrap) {
        const curPreset = getCurrentPreset();
        const showHtmlPreview = Boolean(
          curPreset &&
          curPreset.id === "net" &&
          msg.netProto === "http" &&
          !msg.isRawOverride &&
          isHtmlHttpResponse(ex.parsed)
        );
        if (showHtmlPreview) {
          netPreviewWrap.hidden = false;
          if (netPreviewLabelEl) {
            netPreviewLabelEl.textContent = getLang() === "en" ? "Live Preview" : "ライブプレビュー";
          }
          if (netPreviewReloadBtn) {
            netPreviewReloadBtn.textContent = getLang() === "en" ? "Reload" : "再読込";
          }
          renderNetPreviewDocument(netPathEl ? netPathEl.value : "/", ex.parsed);
        } else {
          clearNetPreview();
        }
      }
    } else {
      netResultWrap.hidden = true;
      clearNetPreview();
      netWirePre.textContent = "";
      netStatusBadgeEl.hidden = true;
    }
  }
  if (Array.isArray(msg.imports) && Array.isArray(msg.exports)) {
    infoPre.textContent = [
      `Mode: ${msg.mode || ""}`,
      `Wasm: ${formatBytes(msg.wasmBytes)}`,
      "",
      `Imports (${msg.imports.length}):`,
      ...(msg.imports.length > 0 ? msg.imports.map((i) => `  - ${i.module}.${i.name} (${i.kind})`) : ["  (none — 0-import)"]),
      "",
      `Exports (${msg.exports.length}):`,
      ...msg.exports.map((e) => `  - ${e.name} (${e.kind})`),
    ].join("\n");
    renderInfoSummary({
      mode: msg.mode || "",
      bytes: msg.wasmBytes,
      imports: msg.imports.length,
      exports: msg.exports.length,
      sandbox: msg.engineKind === "wasm-js" ? "GC 128 MiB" : "Linear arena",
    });
  }
}

function renderCompileNotice() {
  if (!compileNoticeEl) return;
  const dict = t();
  if (!lastCompileNoticeMeta) {
    compileNoticeEl.hidden = true;
    if (compileNoticeTextEl) compileNoticeTextEl.textContent = "";
    if (compileCopyResBtn) compileCopyResBtn.hidden = true;
    if (compileBenchBtn) compileBenchBtn.hidden = true;
    return;
  }
  const sz = formatBytes(lastCompileNoticeMeta.wasmBytes);
  if (lastCompileNoticeMeta.kind === "cogen") {
    if (compileNoticeTextEl) {
      compileNoticeTextEl.textContent = dict.compileNoticeCogen(
        sz,
        lastCompileNoticeMeta.compileMs,
        lastCompileNoticeMeta.keptFields,
        lastCompileNoticeMeta.elimFields,
        lastCompileNoticeMeta.dce
      );
    }
    if (compileCopyResBtn) {
      compileCopyResBtn.textContent = dict.compileCopyRes;
      compileCopyResBtn.hidden = !lastResidualScheme;
    }
    if (compileBenchBtn) {
      compileBenchBtn.textContent = dict.compileBenchJump;
      compileBenchBtn.hidden = false;
    }
  } else {
    if (compileNoticeTextEl) {
      compileNoticeTextEl.textContent = dict.compileNotice(sz, lastCompileNoticeMeta.dce);
    }
    if (compileCopyResBtn) compileCopyResBtn.hidden = true;
    if (compileBenchBtn) compileBenchBtn.hidden = true;
  }
  compileNoticeEl.hidden = false;
}

function clearLiveCogenState() {
  lastLiveCogen = null;
  lastCompileNoticeMeta = null;
  lastResidualScheme = "";
  lastBenchResult = null;
  if (benchBarsWrap) benchBarsWrap.hidden = true;
  if (benchParityEl) benchParityEl.hidden = true;
  renderCompileNotice();
}

function syncLiveCompileArtifacts(msg, preset, ruleSource) {
  const isCogen = Boolean(preset && preset.id === "mini_rules");
  const rawFields = Array.isArray(msg.fields) ? msg.fields : [];
  const keptFields = isCogen
    ? rawFields.filter((f) => MINI_RULES_ALL_FIELDS.includes(f))
    : [];
  const elimFields = isCogen
    ? MINI_RULES_ALL_FIELDS.filter((f) => !keptFields.includes(f))
    : [];

  lastResidualScheme = msg.residual || "";
  lastCompileNoticeMeta = {
    kind: isCogen ? "cogen" : "scheme",
    wasmBytes: msg.wasmBytes,
    compileMs: msg.compileMs,
    keptFields,
    elimFields,
    dce: Boolean(msg.dce),
  };
  renderCompileNotice();

  currentWatRelPath = "__live_compiled__";
  currentWatLines = (msg.wat || "").split("\n");
  currentWatFuncs = parseWatFunctions(currentWatLines);
  watShowFull = false;
  watToggleFullBtn.textContent = t().watShowFull;
  populateWatFuncSelect();
  renderWatView();
  updateWatGuide(true, msg.wasmBytes);

  const lirBody = msg.lir || "";
  if (msg.residual) {
    const keptText = keptFields.length > 0 ? keptFields.join(", ") : "(none — constant folded)";
    const elimText = elimFields.length > 0 ? elimFields.join(", ") : "(none)";
    const header = isCogen
      ? `=== Specialization Summary ===\nSpecialized fields (${keptFields.length}): ${keptText}\nEliminated fields (${elimFields.length}): ${elimText}\n\n`
      : "";
    setLirContent(`${header}=== Residual Scheme ===\n${msg.residual}\n\n=== Lowered LIR ===\n${lirBody}`);
  } else {
    setLirContent(lirBody);
  }

  setLiveDownloadLinks(msg.wasmBase64, msg.wat, isCogen ? "mini_rules_live" : "compiled");

  if (isCogen) {
    lastLiveCogen = {
      source: ruleSource,
      wasmBase64: msg.wasmBase64,
      fields: keptFields,
      bytes: msg.wasmBytes,
    };
  }

  const importsList = Array.isArray(msg.imports) ? msg.imports : [];
  const exportsList = Array.isArray(msg.exports) ? msg.exports : [];
  infoPre.textContent = [
    `Mode: ${msg.mode || ""}`,
    `DCE: ${msg.dce ? "ON (--dce-output)" : "OFF"}`,
    `Compile: ${msg.compileMs} ms | Run: ${msg.runMs} ms`,
    `Wasm: ${formatBytes(msg.wasmBytes)}`,
    ...(isCogen
      ? [
        `Specialized fields: ${keptFields.length > 0 ? keptFields.join(", ") : "(none — constant folded)"}`,
        `Eliminated fields: ${elimFields.length > 0 ? elimFields.join(", ") : "(none)"}`,
      ]
      : []),
    "",
    `Imports (${importsList.length}):`,
    ...(importsList.length > 0 ? importsList.map((i) => `  - ${i.module}.${i.name} (${i.kind})`) : ["  (none — 0-import)"]),
    "",
    `Exports (${exportsList.length}):`,
    ...exportsList.map((e) => `  - ${e.name} (${e.kind})`),
  ].join("\n");
  renderInfoSummary({
    mode: msg.mode || "",
    bytes: msg.wasmBytes,
    imports: importsList.length,
    exports: exportsList.length,
    sandbox: "Live Wasm32",
  });
}

function renderCompileResponse(msg) {
  clearNetPreview();
  const preset = getCurrentPreset();
  badgeElapsed.textContent = `${msg.compileMs + msg.runMs} ms`;
  setMetrics(
    msg.wasmBytes > 0 ? msg.wasmBytes : undefined,
    Array.isArray(msg.imports) ? msg.imports.length : undefined
  );
  setEnginePill("compiled");
  if (msg.mode) modeLabel.textContent = msg.mode;
  stdoutPre.textContent = msg.stdout || "";
  if (msg.ok) {
    if (fallbackWrap) fallbackWrap.hidden = true;
    setStatus("ok", "ok");
    resultPre.setAttribute("data-state", "ok");
    resultPre.textContent = msg.result || "(void)";
    renderVerdictBanner(msg.verdict || null);
    renderBoundsTable(null);

    syncLiveCompileArtifacts(msg, preset, sourceArea.value);
    setSourceDirty(false);
  } else if (msg.compiledOk) {
    syncLiveCompileArtifacts(msg, preset, sourceArea.value);
    if (errorActionsWrap) errorActionsWrap.hidden = true;
    setSourceDirty(false);
    setStatus("error", "error");
    resultPre.setAttribute("data-state", "error");
    const rawErr = msg.error || msg.stderr || "Execution failed";
    resultPre.textContent = rawErr.replace(/\b([A-Za-z_][A-Za-z0-9_?!*+\-/]*)\$\d+\b/g, "$1");
    if (fallbackWrap && fallbackNoteEl && fallbackVmBtn) {
      fallbackNoteEl.textContent = t().compileRuntimeErrNote;
      fallbackVmBtn.textContent = t().fallbackVmBtn;
      fallbackWrap.hidden = false;
    }
    renderVerdictBanner(null);
    renderBoundsTable(null);
  } else {
    clearLiveCogenState();
    if (errorActionsWrap) errorActionsWrap.hidden = true;
    setSourceDirty(false);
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

function scheduleStructuredAutoRun() {
  if (structuredDebounceTimer !== null) window.clearTimeout(structuredDebounceTimer);
  structuredDebounceTimer = window.setTimeout(() => {
    structuredDebounceTimer = null;
    runCurrent();
  }, 250);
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
  if (prevId && manifest.presets.some((p) => p.id === prevId)) presetSelect.value = prevId;
  syncMenuChecks();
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

  if (benchSpecSizeNameEl) benchSpecSizeNameEl.textContent = msg.specialized.name;
  if (benchSpecTimeNameEl) benchSpecTimeNameEl.textContent = msg.specialized.name;

  if (msg.compiled && msg.compiled.ok && (!lastLiveCogen || lastLiveCogen.wasmBase64 !== msg.compiled.wasmBase64)) {
    syncLiveCompileArtifacts(msg.compiled, getCurrentPreset(), msg.compiled.source || sourceArea.value);
    setEnginePill("compiled");
    setMetrics(
      msg.compiled.wasmBytes,
      Array.isArray(msg.compiled.imports) ? msg.compiled.imports.length : undefined
    );
  }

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
  const hasCompiled = Boolean(lastLiveCogen && lastLiveCogen.source === sourceArea.value && lastLiveCogen.wasmBase64);
  const needsAutoCompile = !isMiniRulesCanonical(preset) && !hasCompiled;
  const timeoutMs = needsAutoCompile ? 30000 : 8000;
  setRunning(true);
  benchRunBtn.disabled = true;
  benchSummaryEl.textContent = needsAutoCompile ? t().benchSpecCompiling : t().benchRunning;

  const onTimeout = () => {
    spawnWorker();
    hideProgressBanner();
    setRunning(false);
    benchRunBtn.disabled = false;
    setStatus("error", "timeout");
    benchSummaryEl.textContent = `Benchmark timed out after ${timeoutMs} ms.`;
  };
  activeTimeoutConfig = { reqId, execMs: timeoutMs, onTimeout };
  armTimeout(reqId, ASSET_LOAD_TIMEOUT_MS, onTimeout);

  const payload = {
    id: reqId,
    type: "benchmark",
    iterations: iters,
    input: inputField.value,
    source: sourceArea.value,
    dce: codegenDceEnabled,
  };
  if (hasCompiled) {
    payload.compiledWasmBase64 = lastLiveCogen.wasmBase64;
    payload.compiledFields = lastLiveCogen.fields;
  }
  worker.postMessage(payload);
}

/* --- URL Hash Share (CWE-20 / CWE-400 / CWE-409) --- */
const SHARE_VALID_TARGETS = ["x86-64", "aarch64", "c", "scheme", "scheme-high", "scheme-lib"];
const SHARE_B64URL_RE = /^[A-Za-z0-9_-]+$/;

function bytesToBase64Url(bytes) {
  const chunk = 8192;
  let bin = "";
  for (let i = 0; i < bytes.length; i += chunk) {
    const end = Math.min(bytes.length, i + chunk);
    let part = "";
    for (let j = i; j < end; j += 1) part += String.fromCharCode(bytes[j]);
    bin += part;
  }
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function base64UrlToBytes(b64u) {
  if (typeof b64u !== "string" || b64u.length === 0 || !SHARE_B64URL_RE.test(b64u)) {
    return null;
  }
  try {
    let b64 = b64u.replace(/-/g, "+").replace(/_/g, "/");
    while (b64.length % 4 !== 0) b64 += "=";
    const bin = atob(b64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i += 1) bytes[i] = bin.charCodeAt(i);
    return bytes;
  } catch (_) {
    return null;
  }
}

function toBase64Url(str) {
  return bytesToBase64Url(new TextEncoder().encode(str));
}

function fromBase64Url(b64u) {
  const bytes = base64UrlToBytes(b64u);
  if (!bytes) throw new Error("invalid base64url");
  return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
}

function buildCompactSharePayload(state, version) {
  const payload = { v: version, p: state.presetId, s: state.source };
  if (state.input) payload.i = state.input;
  if (state.fuel !== SHARE_DEFAULT_FUEL) payload.f = state.fuel;
  if (state.dce === false) payload.d = false;
  if (state.target && state.target !== SHARE_DEFAULT_TARGET) payload.t = state.target;
  return payload;
}

function validateSharePayload(data, expectedVersion, validPresetIds) {
  if (!data || typeof data !== "object" || Array.isArray(data) || data.v !== expectedVersion) return null;
  if (typeof data.p !== "string" || !validPresetIds.includes(data.p)) return null;
  if (typeof data.s !== "string" || data.s.length > SHARE_MAX_SOURCE) return null;
  if (data.i !== undefined && (typeof data.i !== "string" || data.i.length > SHARE_MAX_INPUT)) return null;
  if (data.d !== undefined && typeof data.d !== "boolean") return null;
  if (data.t !== undefined && (typeof data.t !== "string" || !SHARE_VALID_TARGETS.includes(data.t))) return null;
  let fuel = SHARE_DEFAULT_FUEL;
  let clamped = false;
  if (data.f !== undefined) {
    const rawFuel = Number(data.f);
    fuel = Number.isFinite(rawFuel) ? Math.floor(rawFuel) : SHARE_DEFAULT_FUEL;
    if (fuel < 1) { fuel = SHARE_DEFAULT_FUEL; clamped = true; }
    else if (fuel > SHARE_MAX_FUEL) { fuel = SHARE_MAX_FUEL; clamped = true; }
  }
  return {
    presetId: data.p,
    source: data.s,
    input: data.i !== undefined ? data.i : "",
    fuel,
    clamped,
    dce: data.d !== undefined ? data.d : true,
    target: data.t !== undefined ? data.t : SHARE_DEFAULT_TARGET,
  };
}

async function compressStream(format, bytes) {
  const cs = new CompressionStream(format);
  const writer = cs.writable.getWriter();
  const reader = cs.readable.getReader();
  const writePromise = (async () => {
    try {
      await writer.write(bytes);
      await writer.close();
    } catch (_) {
      try { await writer.abort(); } catch (_2) {}
    }
  })();
  const chunks = [];
  let total = 0;
  try {
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      chunks.push(value);
      total += value.byteLength;
    }
  } finally {
    await writePromise;
  }
  const out = new Uint8Array(total);
  let off = 0;
  for (let i = 0; i < chunks.length; i += 1) {
    out.set(chunks[i], off);
    off += chunks[i].byteLength;
  }
  return out;
}

async function decompressStreamBounded(format, bytes, maxBytes) {
  const ds = new DecompressionStream(format);
  const writer = ds.writable.getWriter();
  const reader = ds.readable.getReader();
  const writePromise = (async () => {
    try {
      await writer.write(bytes);
      await writer.close();
    } catch (_) {
      try { await writer.abort(); } catch (_2) {}
    }
  })();
  const chunks = [];
  let total = 0;
  let overflow = false;
  let failed = false;
  try {
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        overflow = true;
        try { await reader.cancel(); } catch (_) {}
        break;
      }
      chunks.push(value);
    }
  } catch (_) {
    failed = true;
    try { await reader.cancel(); } catch (_2) {}
  }
  await writePromise;
  if (overflow || failed) return null;
  const out = new Uint8Array(total);
  let off = 0;
  for (let i = 0; i < chunks.length; i += 1) {
    out.set(chunks[i], off);
    off += chunks[i].byteLength;
  }
  return out;
}

async function encodeShareHashAsync(state) {
  if (!state || typeof state.presetId !== "string" || typeof state.source !== "string") {
    return { ok: false, oversized: false };
  }
  const input = typeof state.input === "string" ? state.input : "";
  if (state.source.length > SHARE_MAX_SOURCE || input.length > SHARE_MAX_INPUT) {
    return { ok: false, oversized: true };
  }
  const rawFuel = Number(state.fuel);
  const fuel = Math.min(SHARE_MAX_FUEL, Math.max(1, Number.isFinite(rawFuel) ? Math.floor(rawFuel) : SHARE_DEFAULT_FUEL));
  const norm = {
    presetId: state.presetId,
    source: state.source,
    input,
    fuel,
    dce: state.dce !== false,
    target: SHARE_VALID_TARGETS.includes(state.target) ? state.target : SHARE_DEFAULT_TARGET,
  };
  const legacyFull = `pg=${toBase64Url(JSON.stringify({ v: 1, p: norm.presetId, s: norm.source, i: norm.input, f: norm.fuel, d: norm.dce, t: norm.target }))}`;
  const compactV1 = `pg=${toBase64Url(JSON.stringify(buildCompactSharePayload(norm, 1)))}`;
  let fragment = compactV1;
  let format = "pg";
  if (typeof CompressionStream === "function") {
    const jsonBytes = new TextEncoder().encode(JSON.stringify(buildCompactSharePayload(norm, 2)));
    const tiers = [
      { streamFormat: "deflate-raw", prefix: "v2:", format: "v2" },
      { streamFormat: "deflate", prefix: "v2z:", format: "v2z" },
    ];
    for (let i = 0; i < tiers.length; i += 1) {
      const tier = tiers[i];
      try {
        const compressed = await compressStream(tier.streamFormat, jsonBytes);
        const candidate = `${tier.prefix}${bytesToBase64Url(compressed)}`;
        if (candidate.length < compactV1.length) {
          fragment = candidate;
          format = tier.format;
        }
        break;
      } catch (_) {
        /* try next compression format fallback (e.g., deflate for runtimes lacking deflate-raw) */
      }
    }
  }
  const hashLength = fragment.length + 1;
  if (hashLength > SHARE_MAX_HASH) {
    return { ok: false, oversized: true };
  }
  const rawLength = legacyFull.length;
  const compressedLength = fragment.length;
  const savingsPct = rawLength > 0 ? Math.max(0, Math.round(((rawLength - compressedLength) / rawLength) * 100)) : 0;
  return {
    ok: true,
    fragment,
    format,
    rawLength,
    compressedLength,
    savingsPct,
    warnLong: hashLength > SHARE_WARN_URL_CHARS,
  };
}

function getCurrentShareState() {
  const preset = getCurrentPreset();
  if (!preset) return null;
  const fuel = Math.min(SHARE_MAX_FUEL, Math.max(1, parseInt(fuelInput.value, 10) || SHARE_DEFAULT_FUEL));
  return {
    presetId: preset.id,
    source: sourceArea.value,
    input: inputField.value,
    fuel,
    dce: Boolean(codegenDceEnabled),
    target: codegenTargetSelect ? codegenTargetSelect.value : currentCodegenTarget,
  };
}

function decodeShareHash(rawHash, validPresetIds) {
  if (!rawHash || rawHash.length > SHARE_MAX_HASH) return null;
  const hash = rawHash.startsWith("#") ? rawHash.slice(1) : rawHash;
  if (!hash.startsWith("pg=")) return null;
  try {
    const data = JSON.parse(fromBase64Url(hash.slice(3)));
    return validateSharePayload(data, 1, validPresetIds);
  } catch (_) {
    return null;
  }
}

async function decodeShareHashAsync(rawHash, validPresetIds) {
  if (!rawHash || rawHash.length > SHARE_MAX_HASH) return null;
  const hash = rawHash.startsWith("#") ? rawHash.slice(1) : rawHash;
  if (hash.startsWith("pg=")) {
    return decodeShareHash(rawHash, validPresetIds);
  }
  let streamFormat = null;
  let payload = "";
  if (hash.startsWith("v2:")) {
    streamFormat = "deflate-raw";
    payload = hash.slice(3);
  } else if (hash.startsWith("v2z:")) {
    streamFormat = "deflate";
    payload = hash.slice(4);
  }
  if (streamFormat) {
    if (typeof DecompressionStream !== "function") return null;
    const rawBytes = base64UrlToBytes(payload);
    if (!rawBytes) return null;
    let inflated = null;
    try {
      inflated = await decompressStreamBounded(streamFormat, rawBytes, SHARE_MAX_DECOMPRESSED_BYTES);
    } catch (_) {
      return null;
    }
    if (!inflated) return null;
    try {
      const jsonText = new TextDecoder("utf-8", { fatal: true }).decode(inflated);
      const data = JSON.parse(jsonText);
      return validateSharePayload(data, 2, validPresetIds);
    } catch (_) {
      return null;
    }
  }
  return null;
}
/* --- End URL Hash Share --- */

function downloadCurrentSource() {
  const preset = getCurrentPreset();
  const modeId = preset ? preset.id : "scheme";
  const ext = modeId === "c99" ? "c" : modeId === "mini_rules" ? "rules" : "scm";
  const filename = `proteus-snippet.${ext}`;
  const blobUrl = URL.createObjectURL(new Blob([sourceArea.value], { type: "text/plain;charset=utf-8" }));
  const link = document.createElement("a");
  link.setAttribute("href", blobUrl);
  link.setAttribute("download", filename);
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  window.setTimeout(() => URL.revokeObjectURL(blobUrl), 1000);
}

/* --- Guides & Tour --- */
function parseCodegenFunctions(lines, target) {
  const funcs = [];
  if (target === "scheme" || target === "scheme-high" || target === "scheme-lib") {
    const reScm = /^\s*\(define\s+\(([A-Za-z0-9_!$%&*+./:<=>?@^~-]+)/;
    const preferred = [];
    const other = [];
    for (let i = 0; i < lines.length; i += 1) {
      const m = lines[i].match(reScm);
      if (!m) continue;
      const sym = m[1];
      const item = { line: i + 1, label: `${sym} (Ln ${i + 1})` };
      if (/^(fn_|scm-run-main!|proteus_fn_)/.test(sym)) {
        preferred.push(item);
      } else {
        other.push(item);
      }
    }
    return preferred.concat(other);
  }
  if (target === "c") {
    const reC = /^(?:static\s+)?(?:uint64_t|int64_t|int32_t|void|double)\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(/;
    for (let i = 0; i < lines.length; i += 1) {
      const m = lines[i].match(reC);
      if (m && !lines[i].trimEnd().endsWith(";")) {
        funcs.push({ line: i + 1, label: `${m[1]} (Ln ${i + 1})` });
      }
    }
    return funcs;
  }
  const reAsm = /^([A-Za-z_.$][A-Za-z0-9_.$]*):/;
  const preferred = [];
  const other = [];
  for (let i = 0; i < lines.length; i += 1) {
    const m = lines[i].match(reAsm);
    if (!m) continue;
    const sym = m[1];
    if (sym.startsWith(".L")) continue;
    const item = { line: i + 1, label: `${sym} (Ln ${i + 1})` };
    if (/^(scheme_entry|proteus_fn_|mini_rules_|_start|main)/.test(sym)) {
      preferred.push(item);
    } else {
      other.push(item);
    }
  }
  return preferred.concat(other);
}

function populateCodegenFuncSelect() {
  if (!codegenFuncSelect) return;
  const prevVal = codegenFuncSelect.value;
  codegenFuncSelect.textContent = "";
  const allOpt = document.createElement("option");
  allOpt.value = "";
  allOpt.textContent = t().watAllOption;
  codegenFuncSelect.appendChild(allOpt);
  for (let i = 0; i < currentCodegenFuncs.length; i += 1) {
    const fn = currentCodegenFuncs[i];
    const opt = document.createElement("option");
    opt.value = String(fn.line);
    opt.textContent = fn.label;
    codegenFuncSelect.appendChild(opt);
  }
  if (prevVal) codegenFuncSelect.value = prevVal;
}

function renderCodegenView() {
  if (!codegenPre || !codegenMeta) return;
  const dict = t();
  const total = currentCodegenLines.length;
  if (total === 0) {
    codegenMeta.textContent = lastCodegenMeta && lastCodegenMeta.error ? lastCodegenMeta.error : "";
    return;
  }
  const prefix = lastCodegenMeta
    ? `${dict.codegenMetaSummary(lastCodegenMeta.target, lastCodegenMeta.totalBytes, lastCodegenMeta.compileMs, lastCodegenMeta.truncated, lastCodegenMeta.dce)}${formatCodegenDceDelta(lastCodegenMeta)} · `
    : "";
  const query = codegenFilterInput ? (codegenFilterInput.value || "").trim().toLowerCase() : "";
  if (query) {
    const matches = [];
    let matchedCount = 0;
    for (let i = 0; i < total; i += 1) {
      if (currentCodegenLines[i].toLowerCase().includes(query)) {
        matchedCount += 1;
        if (matches.length < WAT_FILTER_CAP) {
          matches.push(`${String(i + 1).padStart(5, " ")}: ${currentCodegenLines[i]}`);
        }
      }
    }
    codegenPre.textContent = matches.join("\n") || "(no matching lines)";
    codegenMeta.textContent = prefix + dict.watMetaFilter(matchedCount, matches.length, total, query);
    return;
  }
  const selectedLine = codegenFuncSelect ? parseInt(codegenFuncSelect.value, 10) : 0;
  if (Number.isFinite(selectedLine) && selectedLine > 0) {
    const startIdx = Math.max(0, selectedLine - 1);
    const endIdx = Math.min(total, startIdx + WAT_FUNC_WINDOW);
    const fnObj = currentCodegenFuncs.find((f) => f.line === selectedLine);
    codegenPre.textContent = currentCodegenLines.slice(startIdx, endIdx).join("\n");
    codegenMeta.textContent = prefix + dict.watMetaFunc(startIdx + 1, endIdx, total, fnObj ? fnObj.label : `Ln ${selectedLine}`);
    return;
  }
  if (codegenShowFull || total <= WAT_DEFAULT_WINDOW) {
    codegenPre.textContent = currentCodegenLines.join("\n");
    codegenMeta.textContent = prefix + dict.watMetaFull(total);
  } else {
    codegenPre.textContent = currentCodegenLines.slice(0, WAT_DEFAULT_WINDOW).join("\n");
    codegenMeta.textContent = prefix + dict.watMetaWindow(WAT_DEFAULT_WINDOW, total);
  }
}

function updateCodegenDownloadLink(target, text) {
  if (!dlCodegenLink) return;
  if (codegenBlobUrl) {
    URL.revokeObjectURL(codegenBlobUrl);
    codegenBlobUrl = null;
  }
  if (!text) {
    dlCodegenLink.hidden = true;
    dlCodegenLink.setAttribute("href", "#");
    return;
  }
  const ext = target === "scheme-lib"
    ? ".sld"
    : ((target === "scheme" || target === "scheme-high") ? ".scm" : (target === "c" ? ".c" : ".s"));
  const safeTarget = target.replace(/[^a-z0-9]/gi, "_");
  const blob = new Blob([text], { type: "text/plain;charset=utf-8" });
  codegenBlobUrl = URL.createObjectURL(blob);
  dlCodegenLink.setAttribute("href", codegenBlobUrl);
  dlCodegenLink.setAttribute("download", `preview_${safeTarget}${ext}`);
  dlCodegenLink.textContent = t().codegenDlLabel(ext);
  dlCodegenLink.hidden = false;
}

function updateCodegenExecVmButton(target, text, truncated) {
  if (!codegenExecVmBtn) return;
  const canRun = (target === "scheme" || target === "scheme-high") && Boolean(text) && !truncated;
  codegenExecVmBtn.hidden = !canRun;
  codegenExecVmBtn.disabled = !canRun || isRunningNow;
}

function runGeneratedSchemeInVm() {
  if (!lastCodegenMeta || lastCodegenMeta.error || lastCodegenMeta.truncated) return;
  if (lastCodegenMeta.target !== "scheme" && lastCodegenMeta.target !== "scheme-high") return;
  const generatedCode = currentCodegenLines.join("\n");
  if (!generatedCode) return;
  if (!worker) spawnWorker();
  clearPendingTimer();
  if (tabOutputBtn) tabOutputBtn.click();
  const reqId = nextReqId;
  nextReqId += 1;
  activeReqId = reqId;
  const fuel = Math.max(parseInt(fuelInput.value, 10) || 0, 2000000);
  const rawTimeout = Math.min(10000, Math.max(500, parseInt(timeoutInput.value, 10) || 2000));
  const timeoutMs = Math.max(rawTimeout, 10000);
  setRunning(true);
  if (modeLabel) modeLabel.textContent = t().codegenExecVmMode;

  const onTimeout = createExecTimeoutHandler(timeoutMs, "Execution");
  activeTimeoutConfig = { reqId, execMs: timeoutMs, onTimeout };
  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) return;
    activeReqId = 0;
    activeTimeoutConfig = null;
    onTimeout();
  }, ASSET_LOAD_TIMEOUT_MS);

  worker.postMessage({
    id: reqId,
    type: "run",
    preset: "scheme",
    source: generatedCode,
    input: "",
    fuelLimit: fuel,
  });
}

function resetCodegenPreview(showIdle) {
  currentCodegenLines = [];
  currentCodegenFuncs = [];
  currentCodegenCacheKey = "";
  lastCodegenMeta = null;
  codegenShowFull = false;
  if (codegenFuncSelect) codegenFuncSelect.value = "";
  if (codegenFilterInput) codegenFilterInput.value = "";
  if (codegenToggleFullBtn) codegenToggleFullBtn.textContent = t().watShowFull;
  populateCodegenFuncSelect();
  updateCodegenDownloadLink(currentCodegenTarget, "");
  updateCodegenExecVmButton(currentCodegenTarget, "", false);
  if (codegenMeta) codegenMeta.textContent = "";
  if (codegenPre) codegenPre.textContent = showIdle ? t().codegenIdle : "";
}

function updateCodegenDceButton() {
  if (!codegenDceBtn) return;
  codegenDceBtn.setAttribute("aria-pressed", String(codegenDceEnabled));
  codegenDceBtn.textContent = codegenDceEnabled ? t().codegenDceOn : t().codegenDceOff;
}

function applyCodegenSuccess(msg, cacheKey, presetId, source) {
  currentCodegenTarget = msg.target;
  currentCodegenCacheKey = cacheKey;
  lastCodegenMeta = {
    presetId: presetId || "scheme",
    source: source !== undefined ? source : sourceArea.value,
    target: msg.target,
    dce: Boolean(msg.dce),
    totalBytes: msg.totalBytes,
    compileMs: msg.compileMs,
    truncated: Boolean(msg.truncated),
    error: "",
  };
  currentCodegenLines = (msg.text || "").split("\n");
  currentCodegenFuncs = parseCodegenFunctions(currentCodegenLines, msg.target);
  codegenShowFull = false;
  if (codegenToggleFullBtn) codegenToggleFullBtn.textContent = t().watShowFull;
  if (codegenFuncSelect) codegenFuncSelect.value = "";
  populateCodegenFuncSelect();
  renderCodegenView();
  updateCodegenDownloadLink(msg.target, msg.text || "");
  updateCodegenExecVmButton(msg.target, msg.text || "", Boolean(msg.truncated));
  setStatus("ok", "ok");
  badgeElapsed.textContent = `${msg.compileMs} ms`;
}

function renderCodegenResponse(msg) {
  if (!msg.ok) {
    setStatus("error", "error");
    currentCodegenLines = [];
    currentCodegenFuncs = [];
    currentCodegenCacheKey = "";
    lastCodegenMeta = { error: msg.error || "Codegen preview failed" };
    populateCodegenFuncSelect();
    updateCodegenDownloadLink(msg.target || currentCodegenTarget, "");
    updateCodegenExecVmButton(msg.target || currentCodegenTarget, "", false);
    if (codegenMeta) codegenMeta.textContent = lastCodegenMeta.error;
    if (codegenPre) codegenPre.textContent = lastCodegenMeta.error;
    return;
  }
  const preset = getCurrentPreset();
  const presetId = preset ? preset.id : "scheme";
  const srcVal = sourceArea.value;
  const cacheKey = buildCodegenCacheKey(presetId, msg.target, Boolean(msg.dce), srcVal);
  if (codegenPreviewCache.size >= CODEGEN_CACHE_MAX) {
    const oldest = codegenPreviewCache.keys().next().value;
    if (oldest !== undefined) codegenPreviewCache.delete(oldest);
  }
  codegenPreviewCache.set(cacheKey, msg);
  applyCodegenSuccess(msg, cacheKey, presetId, srcVal);
}

function runCodegenPreview(force) {
  const preset = getCurrentPreset();
  if (!preset || (preset.id !== "scheme" && preset.id !== "mini_rules" && preset.id !== "discount" && preset.id !== "c99")) return;
  const target = codegenTargetSelect ? codegenTargetSelect.value : "x86-64";
  const dce = codegenDceEnabled;
  const srcVal = sourceArea.value;
  const cacheKey = buildCodegenCacheKey(preset.id, target, dce, srcVal);
  if (!force && codegenPreviewCache.has(cacheKey)) {
    applyCodegenSuccess(codegenPreviewCache.get(cacheKey), cacheKey, preset.id, srcVal);
    return;
  }
  if (!worker) spawnWorker();
  clearPendingTimer();
  const reqId = nextReqId;
  nextReqId += 1;
  activeReqId = reqId;
  const timeoutMs = 30000;
  setRunning(true, "compiling");
  if (codegenMeta) codegenMeta.textContent = t().codegenGenerating;
  if (codegenPre && currentCodegenCacheKey !== cacheKey) {
    codegenPre.textContent = t().codegenGenerating;
  }

  const onTimeout = () => {
    spawnWorker();
    hideProgressBanner();
    setRunning(false);
    setStatus("error", "timeout");
    if (codegenMeta) codegenMeta.textContent = `Codegen preview timed out after ${timeoutMs} ms.`;
  };
  activeTimeoutConfig = { reqId, execMs: timeoutMs, onTimeout };
  armTimeout(reqId, ASSET_LOAD_TIMEOUT_MS, onTimeout);

  worker.postMessage({
    id: reqId,
    type: "codegen-preview",
    preset: preset.id,
    target,
    dce,
    source: sourceArea.value,
  });
}

const CLI_TARGET_EXTS = {
  "x86-64": "out.s",
  aarch64: "out.arm64.s",
  c: "out.c",
  scheme: "out.scm",
  "scheme-high": "out.scm",
  "scheme-lib": "out.sld",
};

function formatCliCommands(preset, target, dceEnabled) {
  const base = preset && preset.cliCommands ? preset.cliCommands : "";
  const safeTarget = Object.prototype.hasOwnProperty.call(CLI_TARGET_EXTS, target)
    ? target
    : "x86-64";
  const outFile = CLI_TARGET_EXTS[safeTarget];
  const dceFlag = dceEnabled ? " --dce-output" : "";
  const libOpt = safeTarget === "scheme-lib" ? " --scheme-lib-name '(proteus preview)'" : "";
  const pid = preset ? preset.id : "scheme";
  let liveCmd;
  if (pid === "c99") {
    liveCmd = `./bin/proteus-cc --target=${safeTarget}${dceFlag} -o ${outFile} input.c`;
  } else if (pid === "mini_rules") {
    liveCmd = `./bin/proteus cogen examples/dsl/mini_rules/rules_interp.scm --grammar examples/dsl/mini_rules/rules.peg --input examples/dsl/mini_rules/sample.rules --module-name mini_rules --target=${safeTarget}${dceFlag} -o ${outFile}`;
  } else if (pid === "discount") {
    liveCmd = `./bin/proteus build --target=${safeTarget}${libOpt}${dceFlag} -o ${outFile} examples/export/discount_rules.scm`;
  } else {
    liveCmd = `./bin/proteus build --target=${safeTarget}${libOpt}${dceFlag} -o ${outFile} input.scm`;
  }
  const hdr = `# Full CLI optimization (Annotator / RTyper / Braun SSA / Peephole) for ${safeTarget}${dceEnabled ? " + DCE" : ""}:`;
  return base ? `${base}\n\n${hdr}\n${liveCmd}` : `${hdr}\n${liveCmd}`;
}

function updateCliCommands() {
  if (!cliCodeEl) return;
  const preset = getCurrentPreset();
  const activeTarget = codegenTargetSelect ? codegenTargetSelect.value : currentCodegenTarget;
  cliCodeEl.textContent = formatCliCommands(preset, activeTarget, codegenDceEnabled);
}

function renderCodegenPipelineDisclosure() {
  const cp = t().codegenPipeline;
  if (!cp) return;
  const cgBytes = manifest && manifest.codegenPreview ? manifest.codegenPreview.wasmBytes : null;
  if (codegenPipelineBtnLabel) codegenPipelineBtnLabel.textContent = cp.badge;
  if (codegenPipelineTitle) codegenPipelineTitle.textContent = cp.title;
  if (codegenPipelineClose) codegenPipelineClose.setAttribute("aria-label", cp.closeLabel);
  if (codegenPipelineSlimLbl) codegenPipelineSlimLbl.textContent = cp.slimLabel;
  if (codegenPipelineSlimVal) codegenPipelineSlimVal.textContent = cp.slimPasses;
  if (codegenPipelineCliLbl) codegenPipelineCliLbl.textContent = cp.cliLabel;
  if (codegenPipelineCliVal) codegenPipelineCliVal.textContent = cp.cliPasses;
  if (codegenPipelineSize) codegenPipelineSize.textContent = cp.sizeNote(cgBytes ? formatBytes(cgBytes) : "");
  if (codegenOpenCliBtn) codegenOpenCliBtn.textContent = cp.openCliBtn;
}

function setCodegenPipelinePopoverOpen(open, returnFocus = false) {
  if (!codegenPipelinePopover || !codegenPipelineBtn) return;
  codegenPipelinePopover.hidden = !open;
  codegenPipelineBtn.setAttribute("aria-expanded", open ? "true" : "false");
  if (open) {
    hidePortalTooltip();
  } else if (returnFocus) {
    codegenPipelineBtn.focus();
  }
}

function setupCodegenPipelineDisclosure() {
  if (!codegenPipelineBtn || !codegenPipelinePopover) return;
  renderCodegenPipelineDisclosure();
  codegenPipelineBtn.addEventListener("click", () => {
    const isOpen = !codegenPipelinePopover.hidden;
    setCodegenPipelinePopoverOpen(!isOpen, false);
  });
  if (codegenPipelineClose) {
    codegenPipelineClose.addEventListener("click", () => setCodegenPipelinePopoverOpen(false, true));
  }
  if (codegenOpenCliBtn) {
    codegenOpenCliBtn.addEventListener("click", () => {
      setCodegenPipelinePopoverOpen(false, false);
      updateCliCommands();
      openModalDialog(cliDialog);
    });
  }
  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape" && !codegenPipelinePopover.hidden) {
      event.stopPropagation();
      setCodegenPipelinePopoverOpen(false, true);
    }
  });
  document.addEventListener("click", (event) => {
    if (codegenPipelinePopover.hidden) return;
    const target = event.target;
    if (!(target instanceof Node)) return;
    if (codegenPipelineBtn.contains(target) || codegenPipelinePopover.contains(target)) return;
    setCodegenPipelinePopoverOpen(false, false);
  });
}

function renderGuides() {
  const dict = t();
  const isLive = currentWatRelPath === "__live_compiled__";
  updateWatGuide(isLive, isLive ? lastWasmBytes : undefined);
  renderCodegenPipelineDisclosure();
  guideLirEl.textContent = dict.tabGuides.lir;
  guideAbiEl.textContent = dict.tabGuides.abi;
  guideInfoEl.textContent = dict.tabGuides.info;
}

function renderTourCallout() {
  const callouts = t().tourCallouts || [];
  if (lastTourStep >= 1 && lastTourStep <= callouts.length && tourCalloutTextEl) {
    tourCalloutTextEl.textContent = callouts[lastTourStep - 1];
    tourCalloutEl.hidden = false;
  } else {
    tourCalloutEl.hidden = true;
  }
}

function renderTourProgress() {
  const dict = t();
  tourTitleEl.textContent = dict.tourTitle;
  tourProgressEl.textContent = `${completedTourSteps.size}/${tourStepBtns.length}`;
  for (let i = 0; i < tourStepBtns.length; i += 1) {
    const btn = tourStepBtns[i];
    if (!btn) continue;
    const done = completedTourSteps.has(i + 1);
    btn.setAttribute("aria-checked", String(done));
    setMenuEntryLabel(btn, dict.tourSteps[i]);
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
    updateCliCommands();
    if (preset.id === "mini_rules") inputLabel.textContent = dict.rawInputRules;
    else if (preset.id === "discount") inputLabel.textContent = dict.rawInputDiscount;
  }

  if (menuTriggers[0]) menuTriggers[0].textContent = dict.menus.mode;
  if (menuTriggers[1]) menuTriggers[1].textContent = dict.menus.examples;
  if (menuTriggers[2]) menuTriggers[2].textContent = dict.menus.code;
  if (menuTriggers[3]) menuTriggers[3].textContent = dict.menus.run;
  if (menuTriggers[4]) menuTriggers[4].textContent = dict.menus.view;
  if (menuTriggers[5]) menuTriggers[5].textContent = dict.menus.guide;

  setMenuEntryLabel(modeMenuItems[0], dict.menuItems.modeScheme);
  setMenuEntryLabel(modeMenuItems[1], dict.menuItems.modeMiniRules);
  setMenuEntryLabel(modeMenuItems[2], dict.menuItems.modeDiscount);
  setMenuEntryLabel(modeMenuItems[3], dict.menuItems.modeNet);
  setMenuEntryLabel(modeMenuItems[4], dict.menuItems.modeC99);
  setMenuEntryLabel(restoreCanonicalBtn, dict.menuItems.restoreCanonical);
  setMenuEntryLabel(miCopySource, dict.menuItems.copySource);
  setMenuEntryLabel(resetBtn, dict.menuItems.reset);
  setMenuEntryLabel(shareBtn, dict.menuItems.share);
  setMenuEntryLabel(miDlTrigger, dict.menuItems.download);
  setMenuEntryLabel(miDlWasmLink, dict.menuItems.dlWasm);
  setMenuEntryLabel(miDlWatLink, dict.menuItems.dlWat);
  setMenuEntryLabel(miOpenCli, dict.menuItems.openCli);
  const curPreset = getCurrentPreset();
  const isCogenMode = Boolean(curPreset && curPreset.id === "mini_rules");
  setMenuEntryLabel(miRun, dict.menuItems.run);
  setMenuEntryLabel(miCompile, isCogenMode ? dict.compileBtnCogen : dict.menuItems.compile);
  setMenuEntryLabel(miCancel, dict.menuItems.cancel);
  setMenuEntryLabel(miFuelTrigger, dict.menuItems.fuel);
  setMenuEntryLabel(miFuelItems[3], dict.menuItems.fuelUnlimited);
  setMenuEntryLabel(miOpenSettings, dict.menuItems.openSettings);
  setMenuEntryLabel(miToTrigger, dict.menuItems.timeout);
  setMenuEntryLabel(miToggleRight, dict.menuItems.toggleRight);
  setMenuEntryLabel(miViewItems.output, dict.menuItems.viewOutput);
  setMenuEntryLabel(miViewItems.wat, dict.menuItems.viewWat);
  setMenuEntryLabel(miViewItems.codegen, dict.menuItems.viewCodegen);
  setMenuEntryLabel(miViewItems.lir, dict.menuItems.viewLir);
  setMenuEntryLabel(miViewItems.abi, dict.menuItems.viewAbi);
  setMenuEntryLabel(miViewItems.info, dict.menuItems.viewInfo);
  setMenuEntryLabel(miViewItems.bench, dict.menuItems.viewBench);

  if (toggleRightBtn) toggleRightBtn.setAttribute("aria-label", dict.ariaToggleRight);
  if (rightCloseBtn) rightCloseBtn.setAttribute("aria-label", dict.ariaCloseRight);
  if (reopenRightBtn) reopenRightBtn.setAttribute("aria-label", dict.ariaOpenRight);
  if (copySourceBtn) copySourceBtn.setAttribute("aria-label", dict.ariaCopySource);

  settingsTitleEl.textContent = dict.settingsTitle;
  settingsDoneBtn.textContent = dict.settingsDone;
  fuelLabelEl.textContent = dict.fuelLabel;
  timeoutLabelEl.textContent = dict.timeoutLabel;

  if (runLabelEl) runLabelEl.textContent = dict.runBtn;
  compileBtn.textContent = isCogenMode ? dict.compileBtnCogen : dict.compileBtn;
  if (cancelBtn) cancelBtn.textContent = dict.cancelBtn;
  if (shortcutHintEl) shortcutHintEl.textContent = dict.shortcutHint(isMacOs);
  if (rawInputSummaryEl) rawInputSummaryEl.textContent = dict.rawInputSummary;
  if (infoProtocolTitleEl) infoProtocolTitleEl.textContent = dict.infoProtocolTitle;
  setSourceDirty(isSourceDirty);
  renderInfoSummary(null);
  updateContextLabel();

  renderCompileNotice();
  syncCompileAvailability();
  renderShareNotice();
  renderTourProgress();
  renderTourCallout();
  renderGuides();

  benchTitleEl.textContent = dict.benchTitle;
  benchItersLbl.textContent = dict.benchIters;
  benchRunBtn.textContent = dict.benchRun;
  benchSizeLbl.textContent = dict.benchSizeLbl;
  benchTimeLbl.textContent = dict.benchTimeLbl;
  if (lastBenchResult) renderBenchmarkResult(lastBenchResult);
  else benchSummaryEl.textContent = dict.benchHint;

  cliTitleEl.textContent = dict.cliTitle;
  copyCliBtn.textContent = dict.copy;
  readOnlyPill.textContent = dict.readOnlyPill;
  readOnlyBanner.textContent = dict.readOnlyBanner;
  copyWatBtn.textContent = dict.copy;
  if (codegenRunBtn) codegenRunBtn.textContent = dict.codegenRunBtn;
  updateCodegenDceButton();
  if (codegenExecVmBtn) codegenExecVmBtn.textContent = dict.codegenExecVmBtn;
  if (copyCodegenBtn) copyCodegenBtn.textContent = dict.copy;
  if (codegenFilterInput) codegenFilterInput.setAttribute("placeholder", dict.watFilterPlaceholder);
  if (codegenToggleFullBtn) codegenToggleFullBtn.textContent = codegenShowFull ? dict.watShowWindow : dict.watShowFull;
  if (dlCodegenLink && !dlCodegenLink.hidden) {
    const ext = (currentCodegenTarget === "scheme" || currentCodegenTarget === "scheme-high") ? ".scm" : (currentCodegenTarget === "c" ? ".c" : ".s");
    dlCodegenLink.textContent = dict.codegenDlLabel(ext);
  }
  if (lirPprintBtn) {
    lirPprintBtn.setAttribute("aria-pressed", String(lirPprintEnabled));
    lirPprintBtn.textContent = lirPprintEnabled ? dict.lirPprintOn : dict.lirPprintOff;
  }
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
  populateCodegenFuncSelect();
  if (currentCodegenLines.length > 0) renderCodegenView();
  else if (codegenPre && !lastCodegenMeta) codegenPre.textContent = dict.codegenIdle;
  updateCursorAndParens();
  syncMenuChecks();
  if (lastVerdict) renderVerdictBanner(lastVerdict);
  if (tipActiveTarget && tooltipEl) {
    tooltipEl.textContent = resolveTipText(tipActiveTarget.getAttribute("data-tip-key"));
  }
}

function applyPresetDefaults(preset) {
  if (structuredDebounceTimer !== null) {
    window.clearTimeout(structuredDebounceTimer);
    structuredDebounceTimer = null;
  }
  const readOnly = Boolean(preset.readOnlySource);
  clearLiveCogenState();
  revokeLiveBlobUrls();
  sourceArea.value = preset.defaultSource || "";
  syncCompileAvailability();
  sourceArea.readOnly = readOnly;
  readOnlyPill.hidden = !readOnly;
  readOnlyBanner.hidden = !readOnly;
  inputField.value = preset.defaultInput || "";
  fuelInput.value = String(preset.defaultFuel || 100000);
  if (timeoutSetByLoopSnippet) {
    timeoutInput.value = "2000";
    timeoutSetByLoopSnippet = false;
  }

  if (preset.id === "scheme") lastSnippetId = "fib";
  else if (preset.id === "mini_rules") lastSnippetId = "mr-alert";
  else if (preset.id === "discount") lastSnippetId = "dc-gold";
  else if (preset.id === "net") lastSnippetId = "net-http-minimal";
  else if (preset.id === "c99") lastSnippetId = "c99-hello";

  inputRulesWrap.hidden = preset.id !== "mini_rules";
  inputDiscountWrap.hidden = preset.id !== "discount";
  if (inputNetWrap) inputNetWrap.hidden = preset.id !== "net";
  if (netResultWrap) netResultWrap.hidden = true;
  clearNetPreview();
  if (preset.id === "net") {
    if (netProtoEl) netProtoEl.value = "http";
    if (netMethodEl) netMethodEl.value = "GET";
    if (netPathEl) netPathEl.value = "/json";
    if (netBodyEl) netBodyEl.value = "";
    ensureNetServiceWorker();
  }
  syncNetProtoUi();
  if (inputDockEl) inputDockEl.hidden = preset.id === "scheme" || preset.id === "c99";
  if (rawInputWrap) {
    rawInputWrap.hidden = preset.id === "scheme" || preset.id === "net" || preset.id === "c99";
    rawInputWrap.open = false;
  }
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  hideProgressBanner();
  setSourceDirty(false);

  if (tabBtns.codegen) {
    const canCodegen = preset.id === "scheme" || preset.id === "mini_rules" || preset.id === "discount" || preset.id === "c99";
    tabBtns.codegen.hidden = !canCodegen;
    if (miViewItems.codegen) miViewItems.codegen.hidden = !canCodegen;
    if (!canCodegen && tabBtns.codegen.getAttribute("aria-selected") === "true" && tabOutputBtn) {
      tabOutputBtn.click();
    }
    resetCodegenPreview(canCodegen);
  }
  if (tabBenchBtn) {
    tabBenchBtn.hidden = preset.id !== "mini_rules";
    if (preset.id !== "mini_rules" && tabBenchBtn.getAttribute("aria-selected") === "true" && tabOutputBtn) {
      tabOutputBtn.click();
    }
  }
  if (preset.id !== "mini_rules") {
    lastBenchResult = null;
    benchBarsWrap.hidden = true;
    benchParityEl.hidden = true;
  }
  if (preset.id === "mini_rules") syncRulesFormFromRaw();
  else if (preset.id === "discount") syncDiscountFormFromRaw();

  restoreCanonicalBtn.hidden = true;
  renderVerdictBanner(null);
  renderBoundsTable(null);
  setEnginePill(computeEngineKind(preset));
  renderLocalizedUI();
  updateLineNumbers();
  updateCursorAndParens();
  loadPresetPreviews(preset);
}

function createExecTimeoutHandler(timeoutMs, noun) {
  return () => {
    spawnWorker();
    hideProgressBanner();
    setRunning(false);
    if (errorActionsWrap) errorActionsWrap.hidden = true;
    stdoutPre.textContent = "";
    setStatus("error", "timeout");
    badgeElapsed.textContent = `>${timeoutMs} ms`;
    resultPre.setAttribute("data-state", "error");
    resultPre.textContent = `${noun} terminated after ${timeoutMs} ms.`;
  };
}

function runCurrent() {
  const preset = getCurrentPreset();
  if (!preset) return;
  if (!worker) spawnWorker();
  clearPendingTimer();
  if (tabOutputBtn) tabOutputBtn.click();
  const reqId = nextReqId;
  nextReqId += 1;
  activeReqId = reqId;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 0);
  const rawTimeout = Math.min(10000, Math.max(500, parseInt(timeoutInput.value, 10) || 2000));
  const timeoutMs = preset.id === "c99" ? Math.max(rawTimeout, 10000) : rawTimeout;
  setSourceDirty(false);
  setRunning(true);

  const onTimeout = createExecTimeoutHandler(timeoutMs, "Execution");
  activeTimeoutConfig = { reqId, execMs: timeoutMs, onTimeout };
  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) return;
    activeReqId = 0;
    activeTimeoutConfig = null;
    onTimeout();
  }, ASSET_LOAD_TIMEOUT_MS);

  const payload = {
    id: reqId,
    type: "run",
    preset: preset.id,
    source: sourceArea.value,
    input: inputField.value,
    fuelLimit: fuel,
  };
  if (preset.id === "mini_rules" && lastLiveCogen && lastLiveCogen.source === sourceArea.value && lastLiveCogen.wasmBase64) {
    payload.compiledWasmBase64 = lastLiveCogen.wasmBase64;
    payload.compiledFields = lastLiveCogen.fields;
  }
  if (preset.id === "net" && netProtoEl) {
    payload.netProto = netProtoEl.value;
    payload.netMethod = netMethodEl ? netMethodEl.value : "GET";
    payload.netPath = netPathEl ? netPathEl.value : "/json";
    payload.netBody = netBodyEl ? netBodyEl.value : "";
    if (lastSnippetId === "net-http-bad" && payload.netProto === "http" && payload.netPath === "BROKEN") {
      payload.netRawOverride = "BROKEN_REQUEST\r\n\r\n";
    }
  }
  worker.postMessage(payload);
}

function handleCompiledExecTimeout(readyMsg, execTimeoutMs) {
  spawnWorker();
  hideProgressBanner();
  setRunning(false);
  benchRunBtn.disabled = false;
  badgeElapsed.textContent = `${readyMsg.compileMs} ms (+>${execTimeoutMs} ms)`;
  setStatus("ok", "ok");
  resultPre.setAttribute("data-state", "ok");
  resultPre.textContent = t().compileExecTimedOut(formatBytes(readyMsg.wasmBytes), execTimeoutMs);
  if (fallbackWrap && fallbackNoteEl && fallbackVmBtn) {
    fallbackNoteEl.textContent = t().compileExecTimedOut(formatBytes(readyMsg.wasmBytes), execTimeoutMs);
    fallbackVmBtn.textContent = t().fallbackVmBtn;
    fallbackWrap.hidden = false;
  }
}

function showVmOnlyCompileBlocked(vmLib) {
  setStatus("error", "error");
  resultPre.setAttribute("data-state", "error");
  resultPre.textContent = t().compileVmOnlyErr(vmLib);
  if (fallbackWrap && fallbackNoteEl && fallbackVmBtn) {
    fallbackNoteEl.textContent = t().compileVmOnlyTip(vmLib);
    fallbackVmBtn.textContent = t().fallbackVmBtn;
    fallbackWrap.hidden = false;
  }
}

function compileCurrent() {
  const preset = getCurrentPreset();
  if (!isLiveCompileSupported(preset)) return;
  if (preset.id === "scheme") {
    const vmLib = detectUnbundledAotImport(sourceArea.value);
    if (vmLib) {
      showVmOnlyCompileBlocked(vmLib);
      return;
    }
  }
  if (!worker) spawnWorker();
  clearPendingTimer();
  if (tabOutputBtn) tabOutputBtn.click();
  const reqId = nextReqId;
  nextReqId += 1;
  activeReqId = reqId;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 0);
  const timeoutMs = 30000;
  setSourceDirty(false);
  setRunning(true, "compiling");

  const onTimeout = createExecTimeoutHandler(timeoutMs, "Compilation");
  activeTimeoutConfig = { reqId, execMs: timeoutMs, onTimeout };
  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) return;
    activeReqId = 0;
    activeTimeoutConfig = null;
    onTimeout();
  }, ASSET_LOAD_TIMEOUT_MS);

  worker.postMessage({
    id: reqId,
    type: "compile",
    preset: preset.id,
    source: sourceArea.value,
    input: inputField.value,
    fuelLimit: fuel,
    dce: codegenDceEnabled,
  });
}

const bundledSampleCache = new Map();
let snippetLoadSeq = 0;

function resolveBundledSamplePath(sampleKey, fallbackPath) {
  const entry = manifest && manifest.r7rsSamples && manifest.r7rsSamples[sampleKey];
  const rel = (entry && typeof entry.path === "string" && entry.path) ? entry.path : fallbackPath;
  if (!/^playground-assets\/[A-Za-z0-9_.-]+\.scm$/.test(rel) || rel.includes("..")) {
    return null;
  }
  return rel;
}

function finalizeAppliedSnippet() {
  updateContextLabel();
  syncCompileAvailability();
  syncMenuChecks();
  updateLineNumbers();
  updateCursorAndParens();
  runCurrent();
}

function loadBundledSampleSource(sampleKey, fallbackPath, fuelValue, expectedKind) {
  const relPath = resolveBundledSamplePath(sampleKey, fallbackPath);
  const mySeq = (snippetLoadSeq += 1);
  if (!relPath) {
    setStatus("error", "error");
    resultPre.setAttribute("data-state", "error");
    resultPre.textContent = t().sampleLoadErr("invalid asset path");
    return;
  }
  if (bundledSampleCache.has(relPath)) {
    if (mySeq !== snippetLoadSeq || lastSnippetId !== expectedKind) return;
    sourceArea.value = bundledSampleCache.get(relPath);
    fuelInput.value = String(fuelValue);
    finalizeAppliedSnippet();
    return;
  }
  modeLabel.textContent = t().loadingSample;
  fetch(`./${relPath}`)
    .then((resp) => {
      if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
      return resp.text();
    })
    .then((text) => {
      bundledSampleCache.set(relPath, text);
      if (mySeq !== snippetLoadSeq || lastSnippetId !== expectedKind) return;
      sourceArea.value = text;
      fuelInput.value = String(fuelValue);
      finalizeAppliedSnippet();
    })
    .catch((err) => {
      if (mySeq !== snippetLoadSeq || lastSnippetId !== expectedKind) return;
      setStatus("error", "error");
      resultPre.setAttribute("data-state", "error");
      resultPre.textContent = t().sampleLoadErr(err && err.message ? err.message : String(err));
    });
}

function applySnippet(kind) {
  const preset = getCurrentPreset();
  if (!preset) return;
  snippetLoadSeq += 1;
  lastSnippetId = kind;
  if (kind !== "loop-timeout" && timeoutSetByLoopSnippet) {
    timeoutInput.value = "2000";
    timeoutSetByLoopSnippet = false;
  }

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
      fuelInput.value = "200000";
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
    } else if (kind === "callcc") {
      sourceArea.value = [
        "(import (scheme base) (scheme write))",
        "",
        ";; Example 1: Early return (escape continuation).",
        ";; Returns immediately with 0 when a zero element is encountered.",
        "(define (product-until-zero lst)",
        "  (call/cc",
        "   (lambda (exit)",
        "     (let loop ((xs lst) (acc 1))",
        "       (cond",
        "         ((null? xs) acc)",
        "         ((= (car xs) 0)",
        '          (display "  [zero detected; aborting remaining work]")',
        "          (newline)",
        "          (exit 0))",
        "         (else (loop (cdr xs) (* acc (car xs)))))))))",
        "",
        '(display "=== Example 1: Early Return ===")',
        "(newline)",
        "(define p1 #f)",
        "(define p2 #f)",
        '(display "product (2 3 4): ")',
        "(set! p1 (product-until-zero '(2 3 4)))",
        "(display p1)",
        "(newline)",
        '(display "product (2 3 0 99): ")',
        "(set! p2 (product-until-zero '(2 3 0 99)))",
        "(display p2)",
        "(newline)",
        "(newline)",
        "",
        ";; Example 2: Saved, reentrant continuation.",
        ";; Captures the context (+ 10 _) and resumes it later with 100.",
        "(define saved-cont #f)",
        "(define results '())",
        "",
        '(display "=== Example 2: Saved Continuation ===")',
        "(newline)",
        "(let ((result (+ 10 (call/cc",
        "                     (lambda (k)",
        "                       (set! saved-cont k)",
        "                       5)))))",
        "  (set! results (cons result results))",
        '  (display "result (+ 10 x): ")',
        "  (display result)",
        "  (newline))",
        "",
        "(when saved-cont",
        '  (display "Resuming saved continuation with 100...")',
        "  (newline)",
        "  (let ((k saved-cont))",
        "    (set! saved-cont #f) ; Clear first to avoid infinite recursion",
        "    (k 100)))",
        "",
        "(list p1 p2 (reverse results))",
      ].join("\n");
      fuelInput.value = "100000";
    } else if (kind === "vm-json-regex") {
      sourceArea.value = [
        "(import (scheme json) (scheme regex) (scheme charset))",
        "",
        '(define data (string->json "{\\"name\\":\\"proteus\\",\\"nums\\":\\"v1,20,305\\"}"))',
        "(define raw-nums (cdr (assoc (quote nums) data)))",
        "(define parsed (regexp-extract (rx (+ numeric)) raw-nums))",
        "(define cs (char-set-filter char-alphabetic? (string->char-set \"a1B2c3\")))",
        "",
        '(display "json  = ") (display (json->string data)) (newline)',
        '(display "nums  = ") (display parsed) (newline)',
        '(display "alpha = ") (display (char-set-size cs)) (newline)',
        "parsed",
      ].join("\n");
      fuelInput.value = "100000";
    } else if (kind === "vm-srfi-pure") {
      sourceArea.value = [
        "(import (scheme flexvector) (srfi 159) (srfi 160 f64) (srfi 27))",
        "",
        "(define fv (flexvector 10 20))",
        "(flexvector-add-back! fv 30)",
        "(define vec (f64vector 1.5 2.5 3.5))",
        "(define src (make-random-source))",
        "(random-source-randomize! src)",
        "(define roll (+ 1 (random-integer 6)))",
        "",
        '(display (show #f "flex=" (flexvector->list fv) " f64=" (f64vector-ref vec 1) " roll=" roll)) (newline)',
        "(list (flexvector->list fv) (f64vector-ref vec 1))",
      ].join("\n");
      fuelInput.value = "100000";
    } else if (kind === "r7rs-aot") {
      loadBundledSampleSource("aot", "playground-assets/r7rs_aot_sample.scm", "200000", "r7rs-aot");
      return;
    } else if (kind === "r7rs-full") {
      loadBundledSampleSource("full", "playground-assets/r7rs_full_sample.scm", "2000000", "r7rs-full");
      return;
    } else if (kind === "loop-fuel") {
      sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
      fuelInput.value = "200";
      modeLabel.textContent = t().loopFuelNote;
    } else if (kind === "loop-timeout") {
      sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
      fuelInput.value = "0";
      timeoutInput.value = "1000";
      timeoutSetByLoopSnippet = true;
      modeLabel.textContent = t().loopFuelNote;
    }
  } else if (preset.id === "mini_rules") {
    const prevSource = sourceArea.value;
    if (kind === "mr-alert") {
      sourceArea.value = preset.canonicalSource;
      inputField.value = "503 250 443 1";
    } else if (kind === "mr-drop") {
      sourceArea.value = preset.canonicalSource;
      inputField.value = "200 10 22 1";
    } else if (kind === "mr-allow") {
      sourceArea.value = preset.canonicalSource;
      inputField.value = "200 10 443 0";
    } else if (kind === "mr-constfold") {
      sourceArea.value = "(100 > 50) ? 0 : 1";
      inputField.value = "503 250 443 1";
    } else if (kind === "mr-custom-sla") {
      sourceArea.value = "(status >= 500 || latency > 150) ? 2 : 0";
      inputField.value = "503 20 443 1";
    } else if (kind === "mr-live") {
      sourceArea.value = "(status == 200 && latency < 50) ? 0 : (is_external == 1) ? 1 : 2";
      inputField.value = "200 120 443 1";
    }
    if (sourceArea.value !== prevSource) {
      clearLiveCogenState();
    }
    syncRulesFormFromRaw();
    updateMiniRulesEngineState(preset);
  } else if (preset.id === "discount") {
    if (kind === "dc-gold") inputField.value = "tier=2 amount=1000 payload=proteus-wasm";
    else if (kind === "dc-silver") inputField.value = "tier=1 amount=1000 payload=proteus-wasm";
    else if (kind === "dc-regular") inputField.value = "tier=0 amount=1000 payload=proteus-wasm";
    syncDiscountFormFromRaw();
  } else if (preset.id === "net") {
    if (kind === "net-http-minimal") {
      sourceArea.value = preset.defaultSource;
      if (netProtoEl) netProtoEl.value = "http";
      if (netMethodEl) netMethodEl.value = "GET";
      if (netPathEl) netPathEl.value = "/json";
      if (netBodyEl) netBodyEl.value = "";
    } else if (kind === "net-http-health") {
      sourceArea.value = preset.defaultSource;
      if (netProtoEl) netProtoEl.value = "http";
      if (netMethodEl) netMethodEl.value = "GET";
      if (netPathEl) netPathEl.value = "/health";
      if (netBodyEl) netBodyEl.value = "";
    } else if (kind === "net-http-html") {
      sourceArea.value = [
        "(import (scheme base) (proteus net http))",
        "(run-http-server-cli",
        "  (http-router",
        "    (list",
        '      (http-route \'GET "/page"',
        "        (lambda (req)",
        '          (http-response 200 "text/html; charset=utf-8"',
        '            "<!doctype html><html><body><h3>Proteus Virtual HTTP</h3><p>Served from Proteus Wasm32 Virtual HTTP.</p></body></html>")))',
        '      (http-route \'GET "/"',
        "        (lambda (req)",
        '          (http-text 200 "Visit /page for HTML preview.\\n"))))))',
      ].join("\n");
      if (netProtoEl) netProtoEl.value = "http";
      if (netMethodEl) netMethodEl.value = "GET";
      if (netPathEl) netPathEl.value = "/page";
      if (netBodyEl) netBodyEl.value = "";
    } else if (kind === "net-http-bad") {
      sourceArea.value = preset.defaultSource;
      if (netProtoEl) netProtoEl.value = "http";
      if (netMethodEl) netMethodEl.value = "GET";
      if (netPathEl) netPathEl.value = "BROKEN";
      if (netBodyEl) netBodyEl.value = "";
    } else if (kind === "net-tcp-echo") {
      sourceArea.value = [
        "(import (scheme base) (proteus net tcp))",
        '(tcp-serve-seq "9000"',
        "  (lambda (peer)",
        "    (let loop ()",
        "      (let ((chunk (tcp-recv peer 4096)))",
        "        (if (and chunk (> (bytevector-length chunk) 0))",
        "            (begin",
        "              (tcp-send-all peer chunk)",
        "              (loop))))))",
        "  1)",
      ].join("\n");
      if (netProtoEl) netProtoEl.value = "raw";
      if (netBodyEl) netBodyEl.value = "PING-PROTEUS-TCP\n";
    }
    syncNetProtoUi();
    fuelInput.value = "500000";
  } else if (preset.id === "c99") {
    if (kind === "c99-hello") {
      sourceArea.value = preset.defaultSource;
      fuelInput.value = "100000";
    } else if (kind === "c99-struct-ptr") {
      sourceArea.value = [
        "#include <stdio.h>",
        "#include <stdlib.h>",
        "",
        "typedef struct { int key; int val; } Pair;",
        "",
        "static int cmp_pair(const void *a, const void *b) {",
        "  const Pair *pa = (const Pair *)a;",
        "  const Pair *pb = (const Pair *)b;",
        "  return pa->key - pb->key;",
        "}",
        "",
        "int main(void) {",
        "  Pair *arr = (Pair *)malloc(4 * sizeof(Pair));",
        "  arr[0].key = 30; arr[0].val = 3;",
        "  arr[1].key = 10; arr[1].val = 1;",
        "  arr[2].key = 40; arr[2].val = 4;",
        "  arr[3].key = 20; arr[3].val = 2;",
        "  qsort(arr, 4, sizeof(Pair), cmp_pair);",
        "  int sum = 0;",
        "  for (int i = 0; i < 4; i++) {",
        '    printf("%d:%d ", arr[i].key, arr[i].val);',
        "    sum += arr[i].val;",
        "  }",
        '  puts("");',
        "  free(arr);",
        "  return sum;",
        "}",
      ].join("\n");
      fuelInput.value = "100000";
    } else if (kind === "c99-math-float") {
      sourceArea.value = [
        "#include <stdio.h>",
        "#include <math.h>",
        "",
        "int main(void) {",
        "  double s = sqrt(16.0);",
        "  double p = pow(2.0, 5.0);",
        "  double c = cos(0.0);",
        '  printf("sqrt(16)=%g pow(2,5)=%g cos(0)=%g\\n", s, p, c);',
        "  return (int)(s + p + c + 0.5);",
        "}",
      ].join("\n");
      fuelInput.value = "100000";
    } else if (kind === "c99-bounds-trap") {
      sourceArea.value = [
        "#include <stdio.h>",
        "#include <stdlib.h>",
        "",
        "int main(void) {",
        "  int *p = (int *)malloc(sizeof(int));",
        "  *p = 42;",
        '  printf("Allocated p: *p = %d\\n", *p);',
        "  free(p);",
        '  printf("Freed p; attempting use-after-free read...\\n");',
        "  return *p; /* Shadow Memory traps UAF deterministically! */",
        "}",
      ].join("\n");
      fuelInput.value = "100000";
    } else if (kind === "c99-fuel-loop") {
      sourceArea.value = [
        "int main(void) {",
        "  long x = 0;",
        "  while (1) { x++; }",
        "  return (int)x;",
        "}",
      ].join("\n");
      fuelInput.value = "500";
    }
  }

  updateContextLabel();
  syncCompileAvailability();
  syncMenuChecks();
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
        if (ln.startsWith("  ")) { if (idx === 0) deltaStart = -2; deltaTotal -= 2; return ln.slice(2); }
        if (ln.startsWith(" ")) { if (idx === 0) deltaStart = -1; deltaTotal -= 1; return ln.slice(1); }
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
  setSourceDirty(true);
  updateMiniRulesEngineState(getCurrentPreset());
}

function runTourStep(step) {
  if (!manifest) return;
  completedTourSteps.add(step);
  lastTourStep = step;
  renderTourProgress();
  renderTourCallout();
  setPanelState({ right: "open" });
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
    applyPresetDefaults(getCurrentPreset());
    inputField.value = "503 250 443 1";
    syncRulesFormFromRaw();
    lastBenchResult = null;
    if (tabBenchBtn) tabBenchBtn.click();
    else runTowerBenchmark();
  } else if (step === 4) {
    presetSelect.value = "discount";
    applyPresetDefaults(getCurrentPreset());
    if (tabAbiBtn) tabAbiBtn.click();
    runCurrent();
  } else if (step === 5) {
    presetSelect.value = "scheme";
    applyPresetDefaults(getCurrentPreset());
    sourceArea.value = [
      "(define (make-adder k)",
      "  (lambda (x) (+ k x)))",
      "",
      "(define add10 (make-adder 10))",
      "(add10 32)",
    ].join("\n");
    lastSnippetId = "closure";
    updateContextLabel();
    syncMenuChecks();
    updateLineNumbers();
    updateCursorAndParens();
    if (tabWatBtn) tabWatBtn.click();
    compileCurrent();
  }
}

async function init() {
  applyPanelState();
  setupMenuBar();
  setupPortalTooltips();
  setupCodegenPipelineDisclosure();
  bindDialogBackdropClose(settingsDialog);
  bindDialogBackdropClose(cliDialog);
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
  const rawHash = window.location.hash;
  const hasSharePrefix = Boolean(rawHash && (rawHash.startsWith("#pg=") || rawHash.startsWith("#v2:") || rawHash.startsWith("#v2z:")));
  const shared = hasSharePrefix ? await decodeShareHashAsync(rawHash, validIds) : null;
  if (hasSharePrefix && !shared) {
    showShareNotice("shareInvalidNotice", { warn: true });
  }
  if (shared) {
    presetSelect.value = shared.presetId;
    const preset = getCurrentPreset();
    if (preset) {
      applyPresetDefaults(preset);
      if (!preset.readOnlySource) sourceArea.value = shared.source;
      inputField.value = shared.input;
      fuelInput.value = String(shared.fuel);
      timeoutInput.value = String(Math.min(2000, parseInt(timeoutInput.value, 10) || 2000));
      codegenDceEnabled = shared.dce;
      updateCodegenDceButton();
      if (codegenTargetSelect) codegenTargetSelect.value = shared.target;
      currentCodegenTarget = shared.target;
      if (preset.id === "mini_rules") {
        syncRulesFormFromRaw();
        updateMiniRulesEngineState(preset);
      } else if (preset.id === "discount") {
        syncDiscountFormFromRaw();
      }
      showShareNotice(shared.clamped ? "shareFuelClamped" : "shareLoaded");
      updateLineNumbers();
      updateCursorAndParens();
      syncMenuChecks();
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

/* --- Event Bindings --- */
document.addEventListener("proteus:langchange", renderLocalizedUI);

if (toggleRightBtn) toggleRightBtn.addEventListener("click", toggleRightPanel);
if (rightCloseBtn) rightCloseBtn.addEventListener("click", toggleRightPanel);
if (reopenRightBtn) reopenRightBtn.addEventListener("click", () => setPanelState({ right: "open" }));
if (miToggleRight) {
  miToggleRight.addEventListener("click", () => {
    closeAllMenus(false);
    toggleRightPanel();
  });
}

Object.keys(tabBtns).forEach((key) => {
  const btn = tabBtns[key];
  if (!btn) return;
  btn.addEventListener("click", () => {
    setCodegenPipelinePopoverOpen(false, false);
    activeRightTabKey = key;
    syncMenuChecks();
    if (key === "bench" && !lastBenchResult) runTowerBenchmark();
    if (key === "codegen") {
      const preset = getCurrentPreset();
      const target = codegenTargetSelect ? codegenTargetSelect.value : "x86-64";
      const keyStr = buildCodegenCacheKey(preset ? preset.id : "scheme", target, codegenDceEnabled, sourceArea.value);
      if (currentCodegenCacheKey !== keyStr) runCodegenPreview(false);
    }
  });
});

Object.keys(miViewItems).forEach((key) => {
  const item = miViewItems[key];
  if (!item) return;
  item.addEventListener("click", () => {
    closeAllMenus(false);
    setPanelState({ right: "open" });
    const btn = tabBtns[key];
    if (btn && !btn.hidden) btn.click();
  });
});

if (miRun) miRun.addEventListener("click", () => { closeAllMenus(false); runCurrent(); });
if (miCompile) miCompile.addEventListener("click", () => { closeAllMenus(false); compileCurrent(); });
if (miCancel) miCancel.addEventListener("click", () => { closeAllMenus(false); cancelCurrent(); });

for (let i = 0; i < miFuelItems.length; i += 1) {
  const item = miFuelItems[i];
  if (!item) continue;
  item.addEventListener("click", () => {
    const val = item.getAttribute("data-fuel");
    if (val !== null) fuelInput.value = val;
    closeAllMenus(false);
    syncMenuChecks();
  });
}

for (let i = 0; i < miToItems.length; i += 1) {
  const item = miToItems[i];
  if (!item) continue;
  item.addEventListener("click", () => {
    const val = item.getAttribute("data-timeout");
    if (val !== null) {
      timeoutInput.value = val;
      timeoutSetByLoopSnippet = false;
    }
    closeAllMenus(false);
    syncMenuChecks();
  });
}

if (miOpenSettings) miOpenSettings.addEventListener("click", () => openModalDialog(settingsDialog));
if (settingsCloseBtn) settingsCloseBtn.addEventListener("click", () => closeModalDialog(settingsDialog));
if (settingsDoneBtn) settingsDoneBtn.addEventListener("click", () => { syncMenuChecks(); closeModalDialog(settingsDialog); });

if (miOpenCli) miOpenCli.addEventListener("click", () => { updateCliCommands(); openModalDialog(cliDialog); });
if (cliCloseBtn) cliCloseBtn.addEventListener("click", () => closeModalDialog(cliDialog));

if (miCopySource) miCopySource.addEventListener("click", () => { closeAllMenus(false); copySourceText(); });
if (miDlWasmLink) miDlWasmLink.addEventListener("click", () => closeAllMenus(false));
if (miDlWatLink) miDlWatLink.addEventListener("click", () => closeAllMenus(false));

if (fuelInput) fuelInput.addEventListener("input", syncMenuChecks);
if (timeoutInput) {
  timeoutInput.addEventListener("input", () => {
    timeoutSetByLoopSnippet = false;
    syncMenuChecks();
  });
}

if (shareDlSourceBtn) {
  shareDlSourceBtn.addEventListener("click", downloadCurrentSource);
}

if (shareDismissBtn) {
  shareDismissBtn.addEventListener("click", () => {
    lastShareNoticeKey = "";
    lastShareNoticeOpts = null;
    renderShareNotice();
  });
}

if (tourCalloutCloseBtn) {
  tourCalloutCloseBtn.addEventListener("click", () => {
    lastTourStep = 0;
    tourCalloutEl.hidden = true;
  });
}

document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") {
    if (tooltipEl && !tooltipEl.hidden) {
      tipSuppressedTarget = tipActiveTarget;
      hidePortalTooltip();
      return;
    }
    if (openMenuTrigger) {
      closeAllMenus(true);
      return;
    }
    return;
  }
  const active = document.activeElement;
  if (active && (active.tagName === "INPUT" || active.tagName === "SELECT")) return;
  const mod = event.ctrlKey || event.metaKey;
  if (!mod) return;
  const key = event.key.toLowerCase();
  if (event.altKey && key === "j") {
    event.preventDefault();
    toggleRightPanel();
  }
});

presetSelect.addEventListener("change", () => {
  const preset = getCurrentPreset();
  if (preset) {
    applyPresetDefaults(preset);
    runCurrent();
  }
});

runBtn.addEventListener("click", runCurrent);
compileBtn.addEventListener("click", compileCurrent);
if (cancelBtn) cancelBtn.addEventListener("click", cancelCurrent);
if (recoverFuelBtn) {
  recoverFuelBtn.addEventListener("click", () => {
    fuelInput.value = String(SHARE_MAX_FUEL);
    syncMenuChecks();
    if (errorActionsWrap) errorActionsWrap.hidden = true;
    runCurrent();
  });
}

if (netProtoEl) {
  netProtoEl.addEventListener("change", syncNetProtoUi);
}

if (netPreviewReloadBtn) {
  netPreviewReloadBtn.addEventListener("click", () => {
    loadNetPreviewFrame(netPreviewUrlEl ? netPreviewUrlEl.value : "/");
  });
}

if (netPreviewUrlEl) {
  netPreviewUrlEl.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      event.preventDefault();
      loadNetPreviewFrame(netPreviewUrlEl.value);
    }
  });
}

for (let i = 0; i < modeMenuItems.length; i += 1) {
  const item = modeMenuItems[i];
  if (!item) continue;
  item.addEventListener("click", () => {
    const pid = item.getAttribute("data-preset");
    closeAllMenus(false);
    if (!pid || presetSelect.value === pid) return;
    presetSelect.value = pid;
    const preset = getCurrentPreset();
    if (preset) {
      applyPresetDefaults(preset);
      runCurrent();
    }
  });
}

parenStatusEl.addEventListener("click", () => {
  if (lastParenErrorLine <= 0) return;
  const lines = sourceArea.value.split("\n");
  let offset = 0;
  for (let i = 0; i < Math.min(lastParenErrorLine - 1, lines.length); i += 1) offset += lines[i].length + 1;
  sourceArea.focus();
  sourceArea.selectionStart = offset;
  sourceArea.selectionEnd = offset;
  updateCursorAndParens();
});

resetBtn.addEventListener("click", () => {
  closeAllMenus(false);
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
  closeAllMenus(false);
  const preset = getCurrentPreset();
  if (preset && preset.id === "mini_rules") {
    clearLiveCogenState();
    sourceArea.value = preset.canonicalSource || "";
    updateLineNumbers();
    updateCursorAndParens();
    updateMiniRulesEngineState(preset);
    runCurrent();
  }
});

sourceArea.addEventListener("input", () => {
  clearLiveCogenState();
  currentCodegenCacheKey = "";
  setSourceDirty(true);
  updateLineNumbers();
  updateCursorAndParens();
  syncCompileAvailability();
  updateMiniRulesEngineState(getCurrentPreset());
});
sourceArea.addEventListener("scroll", () => {
  gutterPre.scrollTop = sourceArea.scrollTop;
  if (highlightLayer) {
    highlightLayer.scrollTop = sourceArea.scrollTop;
    highlightLayer.scrollLeft = sourceArea.scrollLeft;
  }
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
  ruleFields[i].addEventListener("change", () => { syncRawFromRulesForm(); scheduleStructuredAutoRun(); });
  ruleFields[i].addEventListener("input", () => { syncRawFromRulesForm(); scheduleStructuredAutoRun(); });
  ruleFields[i].addEventListener("keydown", (e) => { if (e.key === "Enter") { syncRawFromRulesForm(); runCurrent(); } });
}

const dcFields = [dcTierEl, dcAmountEl, dcPayloadEl];
for (let i = 0; i < dcFields.length; i += 1) {
  dcFields[i].addEventListener("change", () => { syncRawFromDiscountForm(); scheduleStructuredAutoRun(); });
  dcFields[i].addEventListener("input", () => { syncRawFromDiscountForm(); scheduleStructuredAutoRun(); });
  dcFields[i].addEventListener("keydown", (e) => { if (e.key === "Enter") { syncRawFromDiscountForm(); runCurrent(); } });
}

inputField.addEventListener("input", () => {
  const preset = getCurrentPreset();
  if (!preset) return;
  if (preset.id === "mini_rules") syncRulesFormFromRaw();
  else if (preset.id === "discount") syncDiscountFormFromRaw();
});

watFuncSelect.addEventListener("change", () => { watFilterInput.value = ""; renderWatView(); });
watFilterInput.addEventListener("input", renderWatView);
watToggleFullBtn.addEventListener("click", () => {
  watShowFull = !watShowFull;
  watFuncSelect.value = "";
  watFilterInput.value = "";
  watToggleFullBtn.textContent = watShowFull ? t().watShowWindow : t().watShowFull;
  renderWatView();
});

copySourceBtn.addEventListener("click", copySourceText);
copyWatBtn.addEventListener("click", () => copyToClipboard(currentWatLines.join("\n"), copyWatBtn));
if (codegenTargetSelect) codegenTargetSelect.addEventListener("change", () => { updateCliCommands(); runCodegenPreview(false); });
if (codegenRunBtn) codegenRunBtn.addEventListener("click", () => runCodegenPreview(true));
if (codegenDceBtn) {
  codegenDceBtn.addEventListener("click", () => {
    codegenDceEnabled = !codegenDceEnabled;
    updateCodegenDceButton();
    updateCliCommands();
    if (lastCodegenMeta || (tabBtns.codegen && tabBtns.codegen.getAttribute("aria-selected") === "true")) {
      runCodegenPreview(false);
    }
  });
}
if (codegenExecVmBtn) codegenExecVmBtn.addEventListener("click", runGeneratedSchemeInVm);
if (codegenFuncSelect) codegenFuncSelect.addEventListener("change", () => { if (codegenFilterInput) codegenFilterInput.value = ""; renderCodegenView(); });
if (codegenFilterInput) codegenFilterInput.addEventListener("input", renderCodegenView);
if (codegenToggleFullBtn) {
  codegenToggleFullBtn.addEventListener("click", () => {
    codegenShowFull = !codegenShowFull;
    if (codegenFuncSelect) codegenFuncSelect.value = "";
    if (codegenFilterInput) codegenFilterInput.value = "";
    codegenToggleFullBtn.textContent = codegenShowFull ? t().watShowWindow : t().watShowFull;
    renderCodegenView();
  });
}
if (copyCodegenBtn) copyCodegenBtn.addEventListener("click", () => copyToClipboard(currentCodegenLines.join("\n"), copyCodegenBtn));
if (lirPprintBtn) {
  lirPprintBtn.addEventListener("click", () => {
    lirPprintEnabled = !lirPprintEnabled;
    renderLirView();
  });
}
copyLirBtn.addEventListener("click", () => copyToClipboard(lirPre.textContent, copyLirBtn));
copyAbiBtn.addEventListener("click", () => copyToClipboard(currentAbiText, copyAbiBtn));
copyCliBtn.addEventListener("click", () => copyToClipboard(cliCodeEl.textContent, copyCliBtn));
benchRunBtn.addEventListener("click", runTowerBenchmark);
if (compileCopyResBtn) {
  compileCopyResBtn.addEventListener("click", () => {
    if (!lastResidualScheme) return;
    if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
      navigator.clipboard.writeText(lastResidualScheme).then(
        () => {
          compileCopyResBtn.textContent = t().compileCopyResDone;
          window.setTimeout(() => {
            compileCopyResBtn.textContent = t().compileCopyRes;
          }, 1400);
        },
        () => {}
      );
    }
  });
}
if (compileBenchBtn) {
  compileBenchBtn.addEventListener("click", () => {
    const hadResult = Boolean(lastBenchResult);
    if (tabBenchBtn) tabBenchBtn.click();
    if (hadResult || !tabBenchBtn) runTowerBenchmark();
  });
}

shareBtn.addEventListener("click", async () => {
  closeAllMenus(false);
  const state = getCurrentShareState();
  if (!state) return;
  const res = await encodeShareHashAsync(state);
  if (!res.ok) {
    if (res.oversized) {
      showShareNotice("shareTooLongNotice", { args: [SHARE_MAX_SOURCE], warn: true, showDownload: true });
    }
    return;
  }
  window.history.replaceState(null, "", `#${res.fragment}`);
  const url = window.location.href;
  const isLong = url.length > SHARE_WARN_URL_CHARS || res.warnLong;
  if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
    try {
      await navigator.clipboard.writeText(url);
    } catch (_) {
      /* ignore clipboard denial and still display status notice */
    }
  }
  if (isLong) {
    showShareNotice("shareLongUrlWarn", { args: [url.length], warn: true, showDownload: true });
  } else if ((res.format === "v2" || res.format === "v2z") && res.savingsPct > 0) {
    showShareNotice("shareCopiedCompressed", { args: [url.length, res.savingsPct] });
  } else {
    showShareNotice("shareCopiedToast");
  }
});

for (let i = 0; i < tourStepBtns.length; i += 1) {
  const stepNum = i + 1;
  tourStepBtns[i].addEventListener("click", () => {
    closeAllMenus(false);
    runTourStep(stepNum);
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
