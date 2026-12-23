const shellEl = document.getElementById("pg-shell");
const topProgressEl = document.getElementById("pg-top-progress");
const drawerBackdropEl = document.getElementById("pg-drawer-backdrop");
const tooltipEl = document.getElementById("pg-tooltip");
const statusHintEl = document.getElementById("pg-status-hint");

const toggleLeftBtn = document.getElementById("pg-toggle-left");
const leftCloseBtn = document.getElementById("pg-left-close");
const toggleRightBtn = document.getElementById("pg-toggle-right");
const rightCloseBtn = document.getElementById("pg-right-close");
const toggleFocusBtn = document.getElementById("pg-toggle-focus");
const toggleTopBtn = document.getElementById("pg-toggle-top");
const modeBadgeEl = document.getElementById("pg-mode-badge");
const valuePillBtn = document.getElementById("pg-value-pill");

const modeTabBtns = [
  document.getElementById("pg-mode-scheme"),
  document.getElementById("pg-mode-mini-rules"),
  document.getElementById("pg-mode-discount"),
];
const presetSelect = document.getElementById("pg-preset");
const runBtn = document.getElementById("pg-run");
const compileBtn = document.getElementById("pg-compile");
const cancelBtn = document.getElementById("pg-cancel");
const resetBtn = document.getElementById("pg-reset");
const shareBtn = document.getElementById("pg-share");
const shareNotice = document.getElementById("pg-share-notice");
const shareTextEl = document.getElementById("pg-share-text");
const shareDismissBtn = document.getElementById("pg-share-dismiss");

const leftPanelEl = document.getElementById("pg-left-panel");
const leftTitleEl = document.getElementById("pg-left-title");
const presetDesc = document.getElementById("pg-preset-desc");
const enginePill = document.getElementById("pg-engine-pill");
const restoreCanonicalBtn = document.getElementById("pg-restore-canonical");
const snippetsTitleEl = document.getElementById("pg-snippets-title");
const snippetsContainer = document.getElementById("pg-snippets");

const limitsTitleEl = document.getElementById("pg-limits-title");
const fuelLabelEl = document.getElementById("pg-fuel-label");
const timeoutLabelEl = document.getElementById("pg-timeout-label");
const fuelInput = document.getElementById("pg-fuel");
const timeoutInput = document.getElementById("pg-timeout");
const limitsHelpEl = document.getElementById("pg-limits-help");
const limitsJumpBtn = document.getElementById("pg-limits-jump-btn");
const fuelPresetBtns = [
  document.getElementById("pg-fuel-preset-200"),
  document.getElementById("pg-fuel-preset-10k"),
  document.getElementById("pg-fuel-preset-100k"),
  document.getElementById("pg-fuel-preset-inf"),
];

const tourLaunchBtn = document.getElementById("pg-tour-launch");
const tourLaunchLabelEl = document.getElementById("pg-tour-launch-label");
const tourPillCountEl = document.getElementById("pg-tour-pill-count");
const tourDetails = document.getElementById("pg-tour");
const tourTitleEl = document.getElementById("pg-tour-title");
const tourProgressEl = document.getElementById("pg-tour-progress");
const tourCalloutEl = document.getElementById("pg-tour-callout");
const tourStepBtns = [
  document.getElementById("pg-tour-s1"),
  document.getElementById("pg-tour-s2"),
  document.getElementById("pg-tour-s3"),
  document.getElementById("pg-tour-s4"),
  document.getElementById("pg-tour-s5"),
];

const cliTitleEl = document.getElementById("pg-cli-title");
const copyCliBtn = document.getElementById("pg-copy-cli");
const cliCodeEl = document.getElementById("pg-cli-code");

const gutterPre = document.getElementById("pg-gutter");
const highlightLayer = document.getElementById("pg-highlight-layer");
const sourceArea = document.getElementById("pg-source");
const shortcutHintEl = document.getElementById("pg-shortcut-hint");
const readOnlyPill = document.getElementById("pg-readonly-pill");
const readOnlyBanner = document.getElementById("pg-readonly-banner");
const cursorPosEl = document.getElementById("pg-cursor-pos");
const parenStatusEl = document.getElementById("pg-paren-status");
const copySourceBtn = document.getElementById("pg-copy-source");

const tryNextWrap = document.getElementById("pg-try-next");
const tryPointEl = document.getElementById("pg-try-point");
const tryActionEl = document.getElementById("pg-try-action");
const tryCtaBtn = document.getElementById("pg-try-cta");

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

const rawInputWrap = document.getElementById("pg-raw-input-wrap");
const rawInputSummaryEl = document.getElementById("pg-raw-input-summary");
const inputField = document.getElementById("pg-input");
const inputLabel = document.getElementById("pg-input-label");

const rightPanelEl = document.getElementById("pg-right-panel");
const viewOutputBtn = document.getElementById("pg-view-output");
const viewBenchBtn = document.getElementById("pg-view-bench");
const splitToggleBtn = document.getElementById("pg-split-toggle");
const outputPaneEl = document.getElementById("pg-output-pane");
const benchCard = document.getElementById("pg-bench-card");

const dirtyPill = document.getElementById("pg-dirty-pill");
const progressBanner = document.getElementById("pg-progress-banner");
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
const barSizeSpec = document.getElementById("pg-bar-size-spec");
const barSizeGen = document.getElementById("pg-bar-size-gen");
const valSizeSpec = document.getElementById("pg-val-size-spec");
const valSizeGen = document.getElementById("pg-val-size-gen");
const barTimeSpec = document.getElementById("pg-bar-time-spec");
const barTimeGen = document.getElementById("pg-bar-time-gen");
const valTimeSpec = document.getElementById("pg-val-time-spec");
const valTimeGen = document.getElementById("pg-val-time-gen");

const guideWatTextEl = document.getElementById("pg-guide-wat-text");
const guideWatCtaBtn = document.getElementById("pg-guide-wat-cta");
const guideLirEl = document.getElementById("pg-guide-lir");
const guideAbiEl = document.getElementById("pg-guide-abi");
const guideInfoEl = document.getElementById("pg-guide-info");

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
    compiling: "コンパイル中...",
    cancelled: "中止",
    cancelledNote: "実行を中止しました（Web Worker を安全に再起動済み）。",
    dirtyPill: "未反映",
    runBtn: "▶ VM 実行",
    compileBtn: "⚙ Wasm 生成",
    cancelBtn: "中止",
    valuePill: "⚡ Browser Wasm32 · サーバー不要",
    tourLaunch: "🧭 3分ツアー",
    leftTitle: "サンプル・設定",
    snippetsTitle: "サンプルコード",
    limitsTitle: "実行制限 (サンドボックス)",
    fuelLabel: "Fuel (ステップ上限)",
    timeoutLabel: "タイムアウト (ms)",
    limitsHelp: "無限ループは Fuel または Timeout で確実に停止します（0 = 無制限）。",
    limitsJump: (fuel, timeoutMs) => {
      const f = fuel === 0 ? "∞" : (fuel >= 1000 ? `${Math.round(fuel / 100) / 10}k` : String(fuel));
      return `Fuel ${f} · ${(timeoutMs / 1000).toFixed(1)}s`;
    },
    toggleLeftLabel: "☰ 例",
    toggleRightLabel: "出力",
    toggleFocusEnter: "集中",
    toggleFocusExit: "集中モード解除",
    viewOutput: "実行結果",
    viewBench: "⚡ 速度・サイズ比較",
    modeLabelsShort: {
      scheme: "R7RS Scheme",
      mini_rules: "DSL 特化 (Cogen)",
      discount: "0-import 出力",
    },
    starterComment: [
      ";; Proteus Browser Playground — 100% ブラウザ内 Wasm32 (サーバー不要・Web Worker 隔離)",
      ";; [VM 実行] で R7RS VM 即時実行 / [Wasm 生成] でこのコード専用の Wasm32 へライブ変換",
    ].join("\n"),
    snippetCategories: {
      basics: "基本",
      algo: "アルゴリズム・GC",
      lang: "言語機能",
      sandbox: "安全性・制限",
    },
    shortcutHint: (isMac) => (isMac
      ? "⌘+Enter 実行 · ⌘+Shift+Enter 生成 · ⌘+B 左"
      : "Ctrl+Enter 実行 · Ctrl+Shift+Enter 生成 · Ctrl+B 左"),
    rawInputSummary: "詳細: 引数テキストを直接編集",
    progressText: (msg) => {
      const asset = msg.asset || "Wasm";
      if (msg.stage === "downloading") {
        const sz = msg.bytes > 0 ? ` (${(msg.bytes / 1048576).toFixed(1)} MB)` : "";
        return `読込中: ${asset}${sz} — 初回のみダウンロードされ、以降はキャッシュされます...`;
      }
      if (msg.stage === "compiling") {
        return `コンパイル中: ${asset} を準備・変換しています...`;
      }
      return `実行中: ${asset} (Web Worker サンドボックス)...`;
    },
    fuelRecoverNote: "最大ステップ数 (Fuel) の上限に達しました。",
    fuelRecoverBtn: "Fuel を 100,000 にして再実行",
    infoLabels: {
      mode: "実行モード",
      size: "バイナリサイズ",
      imports: "外部依存 (imports)",
      exports: "公開関数 (exports)",
      sandbox: "メモリ上限 / 隔離",
    },
    infoProtocolTitle: "開発者向け詳細（内部 Worker プロトコル・生データ）",
    ok: "OK",
    error: "エラー",
    timeout: "タイムアウト",
    workerError: "Worker エラー",
    loadError: "読込エラー",
    initError: "初期化エラー",
    copy: "コピー",
    copied: "コピー済み",
    copyUnavailable: "コピー不可",
    restoreCanonical: "標準ルールに戻す（専用 Wasm）",
    fallbackVmBtn: "Scheme VM で実行",
    fallbackVmNote: "Wasm コンパイルに失敗しました（MVP 非対応構文や未定義識別子等）。",
    loopFuelNote: "Fuel は VM 実行時のみ有効（Wasm 生成実行は Timeout で停止）。",
    readOnlyPill: "参照のみ",
    readOnlyBanner: "事前コンパイル済み 0-import Wasm32 ライブラリです。下の入力値でテストできます。",
    rawInputRules: "引数 (status latency port is_external)",
    rawInputDiscount: "引数 (tier=... amount=... payload=...)",
    parensOk: "括弧: 均衡 ✓",
    parensUnclosed: (ch, ln) => `未閉鎖 '${ch}' (Ln ${ln})`,
    parensUnexpected: (ch, ln) => `余剰 '${ch}' (Ln ${ln})`,
    parensMismatch: (got, exp, ln) => `不一致 '${got}' (期待 '${exp}', Ln ${ln})`,
    engineLabels: {
      "wasm-js": "VM 実行モード (R7RS)",
      specialized: (sz) => (sz ? `専用 Wasm (特化 · ${sz})` : "専用 Wasm (事前特化)"),
      live: (sz) => (sz ? `汎用ライブ評価器 (${sz})` : "汎用ライブ評価器"),
      compiled: "ライブ生成 Wasm32",
      "zero-import": "外部依存ゼロ (0-import)",
    },
    share: "共有",
    shareCopied: "コピー済",
    shareLoaded: "共有リンクから状態を復元しました。",
    shareFuelClamped: "共有リンクから復元（安全のため Fuel を 1..100,000 に制限）。",
    tourTitle: "3 分体験ツアー",
    tourSteps: [
      "1. 高階関数 Scheme 実行",
      "2. ステップ上限 / タイムアウト隔離",
      "3. 専用 Wasm 速度比較ベンチ",
      "4. 独立ライブラリ & 安全性テスト",
      "5. ブラウザ内 Wasm ライブ生成",
    ],
    tourCallouts: [
      "注目: map / filter / fold-left がブラウザ上の R7RS VM (proteus-vm.wasm) でそのまま動作しています。",
      "注目: 無限ループも Fuel = 200 で決定論的に停止します。Timeout 例と比較してみてください。",
      "注目: 汎用評価器と事前特化 Wasm を連続評価し、判定一致 PASS のままサイズ縮小と速度倍率を実測します。",
      "注目: 外部依存ゼロ (0-import) の独立 Wasm と C99 ABI ヘッダ・境界安全性全 PASS を確認できます。",
      "注目: proteus-compiler.wasm があなたのコードをその場で Wasm32 へ変換し、WAT 確認・保存できます。",
    ],
    tabGuides: {
      watVm: (sz) => `表示中: VM 本体 (${sz} 構造サマリー)。「Wasm 生成」であなたのコード専用 WAT へ置換されます。`,
      watLive: (sz) => `表示中: ライブ生成 Wasm（このコード専用 · ${sz}）。「Wasm ↓」でそのまま保存できます。`,
      watPreset: (sz) => `WAT は Wasm のテキスト表現です（${sz}）。関数ジャンプ・検索・「Wasm ↓」で検証できます。`,
      watCta: "⚙ このコード専用 WAT を生成",
      lir: "LIR (低レベル最適化IR) と PEG 文法・残余コードを表示。抽象化が削ぎ落とされる過程を確認できます。",
      abi: "生成 Wasm を C / JavaScript から呼び出す自動生成ヘッダと最小ホストコード例です。",
      info: "バイナリサイズ・外部依存 (imports)・公開関数 (exports) の概要です。0-import は単体動作可能。",
    },
    snippetHints: {
      scheme_vm_done: {
        point: "次の一手 ①:",
        next: "このコードをブラウザ内コンパイラで専用 Wasm32 へライブ変換",
        ctaLabel: "⚙ Wasm 生成を試す",
        ctaAction: "compile",
      },
      scheme_compiled: {
        point: "次の一手 ②:",
        next: "DSL の Tower Collapse (85KB→6.7KB) 速度対決を体験",
        ctaLabel: "🚀 Direct Cogen 対決へ",
        ctaAction: "bench",
      },
      mini_rules_benched: {
        point: "次の一手 ③:",
        next: "外部依存ゼロ (0-import) の独立 Wasm と C99 ABI を確認",
        ctaLabel: "🔒 0-import 出力へ",
        ctaAction: "standalone",
      },
      mini_rules_edited: {
        point: "編集済:",
        next: "汎用ライブ評価器で実行中。専用 Wasm に特化できます。",
        ctaLabel: "⚙ Wasm に特化する",
        ctaAction: "compile",
      },
      scheme: {
        point: "Tip:",
        next: "左のサンプルを選ぶか書き換えて「Wasm 生成」を試しましょう。",
      },
      mini_rules: {
        point: "Tip:",
        next: "下の入力値やルール文を変えて、上段の「⚡ 速度・サイズ比較」も実行してみてください。",
      },
      discount: {
        point: "Tip:",
        next: "tier / amount / payload を変え、右の安全性チェック全 PASS を確認してください。",
      },
      add: { point: "最小式:", next: "「Wasm 生成」で最小 Wasm サイズと WAT を確認できます。" },
      fib: { point: "再帰:", next: "(fib 15) に変えて実行するか「Wasm 生成」を試してください。" },
      closure: { point: "クロージャ:", next: "「Wasm 生成」で自由変数の変換先を WAT で確認できます。" },
      hof: { point: "高階関数:", next: "even? を odd? に変えて合計値の変化を試してください。" },
      qsort: { point: "ソート:", next: "data リストに数値を追加して結果を確かめてください。" },
      tak: { point: "GC 負荷:", next: "竹内関数の引数を変えて実行時間の変化を観察してください。" },
      macro: { point: "マクロ:", next: "syntax-rules で unless などの新構文を追加してみてください。" },
      library: { point: "モジュール:", next: "define-library の export に関数を追加してみましょう。" },
      tower: { point: "数値タワー:", next: "(fact 100) に変えて任意精度計算を確認できます。" },
      guard: { point: "例外/多値:", next: "div-pair の第 2 引数を変えて正常・例外両経路を試せます。" },
      "loop-fuel": { point: "Fuel 隔離:", next: "左パネルまたはフッターから Fuel を変えて再実行できます。" },
      "loop-timeout": { point: "Timeout:", next: "Fuel=0 でも Worker タイムアウトで安全停止・再起動します。" },
      "mr-alert": { point: "ALERT (2):", next: "5xx かつ高遅延。右上の「⚡ 速度・サイズ比較」で差を計測できます。" },
      "mr-drop": { point: "DROP (1):", next: "is_external を 0 にすると ALLOW (0) へ変わります。" },
      "mr-allow": { point: "ALLOW (0):", next: "status を 503・latency を 250 にすると ALERT になります。" },
      "mr-live": {
        point: "編集済:",
        next: "汎用ライブ評価器で実行中。専用 Wasm に特化できます。",
        ctaLabel: "⚙ Wasm に特化する",
        ctaAction: "compile",
      },
      "dc-gold": { point: "Gold:", next: "20% 割引 (1000→800)。安全性検査 4 件 PASS を確認してください。" },
      "dc-silver": { point: "Silver:", next: "10% 割引 (1000→900)。payload を変えてチェックサムも確認。" },
      "dc-regular": { point: "Regular:", next: "割引なし (1000→1000)。「C / JS 連携」タブで ABI を確認。" },
    },
    tips: {
      toggleLeft: "サンプル・実行制限・ツアーの左パネルを開閉します (Ctrl/⌘+B)。",
      modeBadge: "現在の実行モードです。トップバーを展開すると切替できます。",
      valuePill: "サーバー・CDN 不要。Web Worker 隔離内の Wasm32 VM と内蔵コンパイラで動作します（クリックで概要）。",
      modeScheme: "ブラウザ内 R7RS Scheme VM で実行し、そのまま専用 Wasm32 へライブ生成できます。",
      modeRules: "PEG + Direct Cogen（第1二村射影）で汎用評価器 85KB → 専用 Wasm 6.7KB へ高速化します。",
      modeStandalone: "外部依存ゼロ (0-import) の独立 Wasm と自動生成 C99 ABI・境界安全性テストを試します。",
      runBtn: "ブラウザ内 VM (proteus-vm.wasm) で高速実行します。Fuel 上限が有効 (Ctrl/⌘+Enter)。",
      compileBtn: "内蔵コンパイラ（初回 ~8.8 MB 読込・以降キャッシュ）で専用 Wasm32 を生成 (Ctrl/⌘+Shift+Enter)。",
      cancelBtn: "実行中・コンパイル中の Web Worker を安全に中断・再起動します。",
      badgeStatus: "現在の Worker 実行状態（待機中 / 実行中 / OK / エラー）です。",
      badgeElapsed: "直近の実行時間（コンパイル時は生成時間と実行時間）を表示します。",
      tourLaunch: "3 分で 4 大価値を体験できるガイド付きツアーを左パネルで開きます。",
      resetBtn: "現在のモードのソースコードと入力値を初期状態へ戻します。",
      shareBtn: "現在のモード・コード・入力値・Fuel を URL ハッシュに格納しリンクをコピーします。",
      toggleRight: "実行結果と成果物インスペクタの右パネルを開閉します (Ctrl/⌘+Alt+J)。",
      toggleFocus: "上下・左右のパネルを閉じエディタに集中します。再クリックで直前状態へ復元 (Ctrl/⌘+Alt+Z)。",
      toggleTop: "横トップメニューをスリム表示に折りたたみます (Ctrl/⌘+Alt+T)。",
      enginePill: "現在のバックエンド種別（R7RS VM / 事前特化 / 汎用評価器 / ライブ生成 / 0-import）です。",
      restoreCanonical: "編集したルールを標準ルールに戻し、事前特化済み専用 Wasm に切り替えます。",
      fuelInput: "VM 実行時の最大ステップ数。無限ループを決定論的に停止します（0 = 無制限）。",
      timeoutInput: "Web Worker を強制停止・再起動する制限時間 (500〜10,000 ms) です。",
      fuelPreset200: "Fuel を 200 に設定し、無限ループが即座に停止する挙動を確認できます。",
      fuelPreset10k: "通常の小〜中規模 Scheme 評価に適したステップ上限 (10,000) です。",
      fuelPreset100k: "再帰や GC 負荷テスト向けの標準上限 (100,000) です。",
      fuelPresetInf: "Fuel 上限を解除 (0 = 無制限) し、代わりに Timeout で安全停止させます。",
      tourStep1: "高階関数 (map / filter / fold-left) を R7RS VM で実行します。",
      tourStep2: "無限ループを Fuel = 200 で決定論的に停止する隔離機能を体験します。",
      tourStep3: "汎用評価器 vs 事前特化 Wasm の速度・サイズ比較ベンチを実行します。",
      tourStep4: "0-import 独立 Wasm ライブラリと C99 ABI・境界安全性表を確認します。",
      tourStep5: "ブラウザ内コンパイラでクロージャを Wasm32 へライブ変換します。",
      copyCli: "同じ処理をローカル CLI で再現するコマンドをコピーします。",
      copySource: "現在のソースコードをクリップボードへコピーします。",
      shareDismiss: "共有リンク復元通知バーを閉じます。",
      tryCta: "表示中の次ステップ（ライブ Wasm 生成 / 速度比較 / 0-import 確認）を実行します。",
      cursorPos: "エディタ上の現在カーソル位置（行, 列）です。",
      parenStatus: "括弧の対応チェック結果。エラー時はクリックで該当行へジャンプします。",
      ruleStatus: "HTTP ステータスコード (例: 200 / 503) を指定してルール判定します。",
      ruleLatency: "応答レイテンシ (ms) を指定してルール判定します。",
      rulePort: "宛先ポート番号 (例: 22 / 80 / 443) を指定します。",
      ruleExt: "外部通信フラグ (1 = true / 0 = false) を指定します。",
      dcTier: "会員ランク (2 = Gold 20%引 / 1 = Silver 10%引 / 0 = 通常) を選びます。",
      dcAmount: "割引計算の対象金額（整数）を入力します。",
      dcPayload: "bytes-slice チェックサム・エコー検査へ渡す文字列です。",
      rawInput: "全引数をテキスト形式で直接編集できます（構造化フォームと双方向同期）。",
      viewOutput: "stdout・戻り値・エラー修復・境界安全性テーブルを表示します。",
      viewBench: "汎用評価器 (85.2 KB) と専用 Wasm (6.7 KB) のサイズ・速度を対決計測します。",
      dirtyPill: "前回実行後にソースが編集されています。実行または生成で最新結果に更新されます。",
      splitToggle: "右パネルの上下比率（標準 42/58 → 出力拡大 → インスペクタ拡大）を切り替えます。",
      fallbackVm: "Wasm 生成が失敗したため、同じコードを R7RS VM で実行して確認します。",
      recoverFuel: "Fuel 上限を 100,000 に引き上げて同じコードをすぐ再実行します。",
      benchIters: "ベンチマークで各 Wasm を反復評価する回数を選びます。",
      benchRun: "Web Worker 上で汎用評価器と専用 Wasm の判定一致・速度倍率を計測します。",
      tabWat: "Wasm バイナリの人間可読テキスト形式 (WAT) を表示・検索・保存します。",
      tabLir: "最適化前後の低レベル中間表現 (LIR) や PEG 文法・残余コードを表示します。",
      tabAbi: "生成 Wasm を C / JavaScript から呼ぶ C99 ヘッダと最小ホストコード例です。",
      tabInfo: "バイナリサイズ・外部依存 (imports)・公開関数 (exports) のサマリーです。",
      watGuideCta: "VM 本体ではなく、あなたのコード専用の Wasm/WAT をその場で生成します。",
      watFunc: "WAT 内の関数定義 (func) の先頭行へ即座にジャンプします。",
      watFilter: "キーワードで WAT 行をリアルタイム検索（最大 500 行）します。",
      watToggleFull: "高速な省略表示と WAT 全文表示を切り替えます。",
      copyWat: "現在読み込まれている WAT テキスト全体をコピーします。",
      dlWat: "現在の WAT テキストファイルをダウンロードします。",
      dlWasm: "現在の Wasm32 バイナリ（生成直後ならライブ版）を保存します。",
      copyLir: "LIR / 残余コードプレビューをコピーします。",
      copyAbi: "C99 ABI ヘッダと JS ホストコード例をコピーします。",
      limitsJump: "現在の制限値です。クリックで左パネルを開き Fuel 設定欄へ移動します。",
      badgeBytes: "現在選択・生成中の Wasm32 バイナリサイズです。",
      badgeImports: "ホストから必要な外部関数数。0 件なら外部ランタイム不要で単体動作します。",
      pipe1: "ソースエディタへフォーカスします。",
      pipe2: "LIR / 最適化IR タブを開きます。",
      pipe3: "WAT プレビュータブを開きます。",
      pipe4: "C / JS 連携 (ABI) タブを開きます。",
      snip_add: "最小式 (+ 1 1)。起動とライブ Wasm 最小サイズの確認に。",
      snip_fib: "再帰フィボナッチ数列と標準出力 (display) の基本例。",
      snip_closure: "自由変数 k を捕捉するレキシカルクロージャの例。",
      snip_hof: "filter / map / fold-left の関数型パイプライン例。",
      snip_qsort: "リスト再帰によるクイックソート実装例。",
      snip_tak: "大量再帰でコピー GC を鍛える竹内関数ベンチ。",
      snip_macro: "syntax-rules による衛生的マクロ定義例。",
      snip_library: "define-library / import によるモジュール分離例。",
      snip_tower: "多倍長整数 (50!) と正確な有理数 (1/3 + 1/6) の例。",
      snip_guard: "guard / raise 例外処理と values 多値返却の例。",
      "snip_loop-fuel": "無限ループが Fuel = 200 で決定論的に停止する例。",
      "snip_loop-timeout": "Fuel = 0 無制限ループを Timeout で強制停止する例。",
      "snip_mr-alert": "5xx かつ高遅延のため ALERT (2) と判定される標準例。",
      "snip_mr-drop": "外部 SSH (port=22) のため DROP (1) と判定される例。",
      "snip_mr-allow": "正常な内部通信のため ALLOW (0) と判定される例。",
      "snip_mr-live": "改変ルールで汎用ライブ評価器・特化生成を試す例。",
      "snip_dc-gold": "Gold 会員 (tier=2, 20% 引) と境界安全性検査。",
      "snip_dc-silver": "Silver 会員 (tier=1, 10% 引) の計算例。",
      "snip_dc-regular": "通常会員 (tier=0, 割引なし) の計算例。",
    },
    benchTitle: "汎用評価器 vs 専用 Wasm 速度比較",
    benchIters: "反復",
    benchRun: "対決実行",
    benchSizeLbl: "Wasm32 バイナリサイズ比較（小さいほど優秀）",
    benchTimeLbl: "実行時間比較（短いほど高速）",
    benchHint: "同じルールを汎用評価器 (85.2 KB) と事前特化 Wasm (6.7 KB) で連続評価します。",
    benchRunning: "Web Worker 上で計測中...",
    benchSummary: (iters, sizeRatio, speedup) =>
      `${iters.toLocaleString()} 回: サイズ ${sizeRatio}× 小型化 · 速度 ${speedup}× 高速化`,
    benchParityPass: "判定一致 PASS",
    benchParityFail: "判定不一致 FAIL",
    cliTitle: "ローカル CLI で再現する",
    watAllOption: "関数ジャンプ",
    watFilterPlaceholder: "WAT 検索...",
    watShowFull: "全文",
    watShowWindow: "省略",
    watMetaWindow: (shown, total) => `先頭 ${shown.toLocaleString()} / ${total.toLocaleString()} 行 (高速表示)`,
    watMetaFunc: (start, end, total, label) => `${label} — Ln ${start}–${end} / ${total.toLocaleString()} 行`,
    watMetaFilter: (matched, shown, total, q) => `"${q}": ${matched.toLocaleString()} 件 (${shown.toLocaleString()} / ${total.toLocaleString()} 行)`,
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
        { id: "tak", label: "竹内関数 (GC負荷)", cat: "algo" },
        { id: "macro", label: "衛生的マクロ (syntax-rules)", cat: "lang" },
        { id: "library", label: "モジュール (define-library)", cat: "lang" },
        { id: "tower", label: "多倍長整数・分数 (50!)", cat: "lang" },
        { id: "guard", label: "例外と多値 (guard/values)", cat: "lang" },
        { id: "loop-fuel", label: "無限ループ (Fuel上限)", cat: "sandbox" },
        { id: "loop-timeout", label: "無限ループ (Timeout)", cat: "sandbox" },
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
    cancelled: "Cancelled",
    cancelledNote: "Execution cancelled (Web Worker safely restarted).",
    dirtyPill: "Edited",
    runBtn: "▶ Run VM",
    compileBtn: "⚙ Compile → Wasm",
    cancelBtn: "Cancel",
    valuePill: "⚡ In-Browser Wasm32 · Zero Server",
    tourLaunch: "🧭 3-Min Tour",
    leftTitle: "Examples & Settings",
    snippetsTitle: "Examples",
    limitsTitle: "Sandbox Limits",
    fuelLabel: "Fuel (Step Limit)",
    timeoutLabel: "Timeout (ms)",
    limitsHelp: "Infinite loops halt via Fuel or Timeout (0 = unlimited steps).",
    limitsJump: (fuel, timeoutMs) => {
      const f = fuel === 0 ? "∞" : (fuel >= 1000 ? `${Math.round(fuel / 100) / 10}k` : String(fuel));
      return `Fuel ${f} · ${(timeoutMs / 1000).toFixed(1)}s`;
    },
    toggleLeftLabel: "☰ Examples",
    toggleRightLabel: "Output",
    toggleFocusEnter: "Focus",
    toggleFocusExit: "Exit Focus",
    viewOutput: "Output",
    viewBench: "⚡ Speed & Size",
    modeLabelsShort: {
      scheme: "R7RS Scheme",
      mini_rules: "Rule DSL · Cogen",
      discount: "0-Import Lib",
    },
    starterComment: [
      ";; Proteus Browser Playground — 100% In-Browser Wasm32 (Zero Server, Web Worker Sandbox)",
      ";; [Run VM] executes in R7RS VM / [Compile -> Wasm] builds a dedicated Wasm32 binary live",
    ].join("\n"),
    snippetCategories: {
      basics: "Basics",
      algo: "Algorithms & GC",
      lang: "Language Features",
      sandbox: "Safety & Limits",
    },
    shortcutHint: (isMac) => (isMac
      ? "⌘+Enter run · ⌘+Shift+Enter compile · ⌘+B left"
      : "Ctrl+Enter run · Ctrl+Shift+Enter compile · Ctrl+B left"),
    rawInputSummary: "Advanced: Edit raw argument text",
    progressText: (msg) => {
      const asset = msg.asset || "Wasm";
      if (msg.stage === "downloading") {
        const sz = msg.bytes > 0 ? ` (${(msg.bytes / 1048576).toFixed(1)} MB)` : "";
        return `Downloading ${asset}${sz} — cached locally after first load...`;
      }
      if (msg.stage === "compiling") {
        return `Compiling / preparing ${asset}...`;
      }
      return `Running ${asset} in Web Worker sandbox...`;
    },
    fuelRecoverNote: "Execution hit the Step Limit (Fuel).",
    fuelRecoverBtn: "Raise Fuel to 100,000 & re-run",
    infoLabels: {
      mode: "Mode",
      size: "Binary Size",
      imports: "External Imports",
      exports: "Exports",
      sandbox: "Sandbox Memory",
    },
    infoProtocolTitle: "Developer details (internal Worker protocol & raw list)",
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
    fallbackVmBtn: "Run in Scheme VM",
    fallbackVmNote: "Live Wasm compile failed (e.g., unsupported MVP syntax or unbound symbol).",
    loopFuelNote: "Fuel applies to VM execution; compiled Wasm is bounded by Timeout.",
    readOnlyPill: "Read-only",
    readOnlyBanner: "Pre-compiled 0-import Wasm32 library. Adjust inputs below to test.",
    rawInputRules: "Args (status latency port is_external)",
    rawInputDiscount: "Args (tier=... amount=... payload=...)",
    parensOk: "Parens: Balanced ✓",
    parensUnclosed: (ch, ln) => `Unclosed '${ch}' (Ln ${ln})`,
    parensUnexpected: (ch, ln) => `Unexpected '${ch}' (Ln ${ln})`,
    parensMismatch: (got, exp, ln) => `Mismatch '${got}' (expected '${exp}', Ln ${ln})`,
    engineLabels: {
      "wasm-js": "VM Mode (R7RS)",
      specialized: (sz) => (sz ? `Specialized Wasm (${sz})` : "Specialized Wasm"),
      live: (sz) => (sz ? `Live Rule Evaluator (${sz})` : "Live Rule Evaluator"),
      compiled: "Live-Compiled Wasm32",
      "zero-import": "Standalone (0-import)",
    },
    share: "Share",
    shareCopied: "Copied",
    shareLoaded: "Loaded shared state from URL hash.",
    shareFuelClamped: "Loaded from URL hash (Fuel clamped to 1..100,000 for safety).",
    tourTitle: "3-Min Guided Tour",
    tourSteps: [
      "1. Higher-Order Scheme",
      "2. Step Limit / Timeout Sandbox",
      "3. Specialized Wasm Benchmark",
      "4. Standalone Library & Safety",
      "5. Live In-Browser Wasm Compile",
    ],
    tourCallouts: [
      "Notice: Higher-order functions (map / filter / fold-left) run directly in the browser's R7RS VM (proteus-vm.wasm).",
      "Notice: Infinite loops halt deterministically at Fuel = 200. Compare with the Timeout example.",
      "Notice: Evaluates the same rule on the generic evaluator vs pre-specialized Wasm, checking Verdict Parity PASS.",
      "Notice: Standalone 0-import Wasm with generated C99 ABI header and all boundary safety checks PASS.",
      "Notice: proteus-compiler.wasm compiles your Scheme live into Wasm32 — inspect WAT or download it.",
    ],
    tabGuides: {
      watVm: (sz) => `Showing VM runtime summary (${sz}). Click 'Compile → Wasm' to replace with your code's WAT.`,
      watLive: (sz) => `Showing live-compiled Wasm (your code · ${sz}). Click 'Wasm ↓' to download.`,
      watPreset: (sz) => `WAT is human-readable Wasm text (${sz}). Jump to functions, filter, or download.`,
      watCta: "⚙ Generate WAT for this code",
      lir: "Lowered/specialized IR (LIR), PEG grammar, and residual code after optimization passes.",
      abi: "Auto-generated C99 ABI header and minimal JavaScript host snippet for embedding this Wasm.",
      info: "Summary of binary size, external imports, and exports. 0 imports means fully standalone.",
    },
    snippetHints: {
      scheme_vm_done: {
        point: "Next (1/3):",
        next: "Live-compile this code into a dedicated Wasm32 binary in-browser",
        ctaLabel: "⚙ Compile → Wasm",
        ctaAction: "compile",
      },
      scheme_compiled: {
        point: "Next (2/3):",
        next: "See Direct Cogen collapse a rule DSL (85KB→6.7KB)",
        ctaLabel: "🚀 Run Cogen Bench",
        ctaAction: "bench",
      },
      mini_rules_benched: {
        point: "Next (3/3):",
        next: "Inspect a standalone 0-import Wasm library & C99 ABI",
        ctaLabel: "🔒 0-Import Lib",
        ctaAction: "standalone",
      },
      mini_rules_edited: {
        point: "Edited:",
        next: "Running on generic live evaluator. Specialize into Wasm now.",
        ctaLabel: "⚙ Specialize Wasm",
        ctaAction: "compile",
      },
      scheme: {
        point: "Tip:",
        next: "Pick an example on the left or edit and click 'Compile → Wasm'.",
      },
      mini_rules: {
        point: "Tip:",
        next: "Tweak inputs or rule code, then run '⚡ Speed & Size' in the right pane.",
      },
      discount: {
        point: "Tip:",
        next: "Change tier / amount / payload and verify all safety checks stay PASS.",
      },
      add: { point: "Minimal:", next: "Click 'Compile → Wasm' to inspect the smallest generated Wasm." },
      fib: { point: "Recursion:", next: "Try (fib 15) or click 'Compile → Wasm'." },
      closure: { point: "Closure:", next: "Compile to Wasm and see how captured variables lower in WAT." },
      hof: { point: "HOF:", next: "Change even? to odd? and observe the updated sum." },
      qsort: { point: "Quicksort:", next: "Add numbers to data and re-run to verify sorting." },
      tak: { point: "GC Stress:", next: "Adjust tak arguments and watch elapsed time." },
      macro: { point: "Macro:", next: "Try adding your own hygienic macro like unless." },
      library: { point: "Module:", next: "Export another helper from define-library." },
      tower: { point: "Numerics:", next: "Try (fact 100) for exact arbitrary-precision arithmetic." },
      guard: { point: "Exceptions:", next: "Change div-pair's divisor to test normal and error paths." },
      "loop-fuel": { point: "Fuel Cap:", next: "Adjust Fuel in the left panel or footer bar and re-run." },
      "loop-timeout": { point: "Timeout:", next: "With Fuel=0, the Worker timeout safely halts and restarts." },
      "mr-alert": { point: "ALERT (2):", next: "5xx + high latency. Run '⚡ Speed & Size' to compare speed." },
      "mr-drop": { point: "DROP (1):", next: "Switch is_external to 0 to see ALLOW (0)." },
      "mr-allow": { point: "ALLOW (0):", next: "Set status 503 and latency 250 to trigger ALERT." },
      "mr-live": {
        point: "Edited:",
        next: "Running on generic live evaluator. Specialize into Wasm now.",
        ctaLabel: "⚙ Specialize Wasm",
        ctaAction: "compile",
      },
      "dc-gold": { point: "Gold:", next: "20% off (1000→800). Verify all 4 safety checks stay PASS." },
      "dc-silver": { point: "Silver:", next: "10% off (1000→900). Change payload to check checksum." },
      "dc-regular": { point: "Regular:", next: "No discount (1000→1000). Check 'C / JS' tab for ABI." },
    },
    tips: {
      toggleLeft: "Toggle left panel with examples, limits, and tour (Ctrl/⌘+B).",
      modeBadge: "Active mode. Expand the top bar to switch modes.",
      valuePill: "Zero server or CDN. Runs in-browser Wasm32 VM & self-hosted compiler in a Web Worker (click for summary).",
      modeScheme: "Run R7RS Scheme in the browser VM and live-compile to dedicated Wasm32.",
      modeRules: "PEG + Direct Cogen (1st Futamura) collapses 85KB evaluator into 6.7KB Wasm.",
      modeStandalone: "Test a 0-import standalone Wasm library with C99 ABI and safety checks.",
      runBtn: "Execute fast in browser VM (proteus-vm.wasm) with Fuel limit (Ctrl/⌘+Enter).",
      compileBtn: "Live-compile to Wasm32 via built-in compiler (~8.8 MB first load, cached) (Ctrl/⌘+Shift+Enter).",
      cancelBtn: "Safely terminate and restart the running Web Worker.",
      badgeStatus: "Current Web Worker status (Ready / Running / OK / Error).",
      badgeElapsed: "Latest elapsed time (compile + run time when live-compiling).",
      tourLaunch: "Open the 3-minute guided tour in the left panel.",
      resetBtn: "Reset source code and inputs for the current mode.",
      shareBtn: "Encode mode, code, input, and Fuel into URL hash and copy link.",
      toggleRight: "Toggle right output and inspector panel (Ctrl/⌘+Alt+J).",
      toggleFocus: "Collapse top, left, and right panels to focus on code; click again to restore (Ctrl/⌘+Alt+Z).",
      toggleTop: "Collapse the top horizontal bar to a slim 34px strip (Ctrl/⌘+Alt+T).",
      enginePill: "Active backend kind (R7RS VM / specialized / generic / live-compiled / 0-import).",
      restoreCanonical: "Restore the default rule to switch back to pre-specialized Wasm.",
      fuelInput: "Max VM execution steps. Deterministically halts infinite loops (0 = unlimited).",
      timeoutInput: "Milliseconds before the Web Worker is forcibly stopped and restarted (500–10,000).",
      fuelPreset200: "Set Fuel to 200 to verify instant deterministic loop halting.",
      fuelPreset10k: "Balanced step limit (10,000) for typical small Scheme snippets.",
      fuelPreset100k: "Standard limit (100,000) for recursion and GC stress examples.",
      fuelPresetInf: "Disable step limit (0 = unlimited); guarded by Timeout instead.",
      tourStep1: "Run higher-order functions (map / filter / fold-left) in R7RS VM.",
      tourStep2: "See an infinite loop halt deterministically at Fuel = 200.",
      tourStep3: "Benchmark generic evaluator vs pre-specialized Wasm32.",
      tourStep4: "Inspect a 0-import standalone Wasm, C99 ABI, and safety checks.",
      tourStep5: "Live-compile a lexical closure into Wasm32 in your browser.",
      copyCli: "Copy local CLI commands reproducing this preset.",
      copySource: "Copy the current editor source code.",
      shareDismiss: "Dismiss the shared-link notice bar.",
      tryCta: "Trigger the suggested next step (live compile / benchmark / 0-import).",
      cursorPos: "Current editor cursor position (Line, Column).",
      parenStatus: "Bracket balance check. Click on error to jump to the offending line.",
      ruleStatus: "HTTP status code (e.g., 200 / 503) for rule evaluation.",
      ruleLatency: "Response latency in ms for rule evaluation.",
      rulePort: "Destination port number (e.g., 22 / 80 / 443).",
      ruleExt: "External traffic flag (1 = true / 0 = false).",
      dcTier: "Membership tier (2 = Gold 20% off / 1 = Silver 10% off / 0 = Regular).",
      dcAmount: "Integer purchase amount for discount calculation.",
      dcPayload: "Input string passed to bytes-slice checksum and echo checks.",
      rawInput: "Directly edit raw arguments (synced bidirectionally with form fields).",
      viewOutput: "Show stdout, return value, error recovery, and boundary checks.",
      viewBench: "Compare generic evaluator (85.2 KB) vs specialized Wasm (6.7 KB).",
      dirtyPill: "Source changed since last run. Run or compile to refresh results.",
      splitToggle: "Cycle right pane split (42/58 → output large → inspector large).",
      fallbackVm: "Compile failed — run the same code in the R7RS VM instead.",
      recoverFuel: "Raise Fuel to 100,000 and re-run immediately.",
      benchIters: "Select iteration count for each Wasm benchmark run.",
      benchRun: "Measure parity, size ratio, and speedup inside the Web Worker.",
      tabWat: "Inspect, jump to functions, filter, and download WAT text.",
      tabLir: "Inspect lowered IR (LIR), PEG grammar, and residual code.",
      tabAbi: "Auto-generated C99 ABI header and minimal JS host snippet.",
      tabInfo: "Summary of binary size, external imports, and exports.",
      watGuideCta: "Generate dedicated Wasm/WAT for your code instead of the VM summary.",
      watFunc: "Jump straight to a (func) definition inside WAT.",
      watFilter: "Filter WAT lines live (capped at 500 matches).",
      watToggleFull: "Toggle between fast windowed view and full WAT.",
      copyWat: "Copy the full loaded WAT text.",
      dlWat: "Download the current WAT text file.",
      dlWasm: "Download the current Wasm32 binary (live if compiled).",
      copyLir: "Copy the LIR / residual preview text.",
      copyAbi: "Copy the C99 header and JS host example.",
      limitsJump: "Current sandbox limits. Click to open left panel and focus Fuel.",
      badgeBytes: "Size of the active or live-compiled Wasm32 binary.",
      badgeImports: "Required external host functions (0 = fully standalone).",
      pipe1: "Focus the source editor.",
      pipe2: "Open the LIR / IR inspector tab.",
      pipe3: "Open the WAT inspector tab.",
      pipe4: "Open the C / JS ABI inspector tab.",
      snip_add: "Minimal (+ 1 1) expression to check startup and live Wasm size.",
      snip_fib: "Recursive Fibonacci with stdout display.",
      snip_closure: "Lexical closure capturing free variable k.",
      snip_hof: "Higher-order filter / map / fold-left pipeline.",
      snip_qsort: "Recursive list quicksort example.",
      snip_tak: "Takeuchi recursion stressing the copying GC.",
      snip_macro: "Hygienic macros defined with syntax-rules.",
      snip_library: "Module isolation with define-library and import.",
      snip_tower: "Arbitrary-precision bignums (50!) and exact rationals.",
      snip_guard: "Structured exceptions (guard/raise) and multiple values.",
      "snip_loop-fuel": "Infinite loop halted deterministically at Fuel = 200.",
      "snip_loop-timeout": "Fuel = 0 infinite loop stopped safely by Timeout.",
      "snip_mr-alert": "5xx + high latency triggering ALERT (2).",
      "snip_mr-drop": "External SSH (port=22) triggering DROP (1).",
      "snip_mr-allow": "Healthy internal traffic resulting in ALLOW (0).",
      "snip_mr-live": "Edited rule demonstrating live evaluation and specialization.",
      "snip_dc-gold": "Gold tier (20% off) with boundary safety checks.",
      "snip_dc-silver": "Silver tier (10% off) discount calculation.",
      "snip_dc-regular": "Regular tier (no discount) calculation.",
    },
    benchTitle: "Generic Evaluator vs Specialized Wasm",
    benchIters: "Iters",
    benchRun: "Run Bench",
    benchSizeLbl: "Wasm32 Binary Size (smaller is better)",
    benchTimeLbl: "Execution Time (shorter is faster)",
    benchHint: "Evaluates the rule on generic evaluator (85.2 KB) vs specialized Wasm (6.7 KB).",
    benchRunning: "Measuring in Web Worker...",
    benchSummary: (iters, sizeRatio, speedup) =>
      `${iters.toLocaleString()} evals: ${sizeRatio}× smaller · ${speedup}× faster`,
    benchParityPass: "Verdict Parity PASS",
    benchParityFail: "Verdict Mismatch FAIL",
    cliTitle: "Reproduce Locally with CLI",
    watAllOption: "Jump to func",
    watFilterPlaceholder: "Filter WAT...",
    watShowFull: "Full",
    watShowWindow: "Window",
    watMetaWindow: (shown, total) => `First ${shown.toLocaleString()} / ${total.toLocaleString()} lines (windowed)`,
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
        { id: "tak", label: "Takeuchi (GC Stress)", cat: "algo" },
        { id: "macro", label: "Hygienic Macro (syntax-rules)", cat: "lang" },
        { id: "library", label: "Module (define-library)", cat: "lang" },
        { id: "tower", label: "Bignum & Rational (50!)", cat: "lang" },
        { id: "guard", label: "Exceptions & Multi-Value", cat: "lang" },
        { id: "loop-fuel", label: "Infinite Loop (Fuel Cap)", cat: "sandbox" },
        { id: "loop-timeout", label: "Infinite Loop (Timeout)", cat: "sandbox" },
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
const HIGHLIGHT_MAX_CHARS = 32768;
const isMacOs = /Mac|iPhone|iPad|iPod/i.test((navigator.platform || navigator.userAgent || ""));

let manifest = null;
let worker = null;
let nextReqId = 1;
let pendingTimer = null;
let activeReqId = 0;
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
let currentWatRelPath = "";
let currentWatLines = [];
let currentWatFuncs = [];
let watShowFull = false;
let currentAbiText = "";
let liveWasmBlobUrl = null;
let liveWatBlobUrl = null;
let lastLiveCogen = null;
let lastHintKey = "scheme";
let lastCtaAction = "";
let lastSnippetId = "fib";
let lastTourStep = 0;
let usingStarterDefault = false;
let activeRightView = "output";
let rightSplitIndex = 0;
const RIGHT_SPLITS = ["balanced", "output", "inspector"];
const completedTourSteps = new Set();

const panelState = {
  top: "expanded",
  left: window.innerWidth <= 1279 ? "closed" : "open",
  right: "open",
  focus: false,
};
let preFocusState = null;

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

function getStarterSource(preset) {
  if (!preset) return "";
  if (preset.id === "scheme") {
    return `${t().starterComment}\n${preset.defaultSource || ""}`;
  }
  return preset.defaultSource || "";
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
    return `${(n / 1024).toFixed(1)} KB`;
  }
  return `${(n / 1048576).toFixed(2)} MB`;
}

function formatImports(count) {
  const isEn = getLang() === "en";
  if (!Number.isFinite(count) || count < 0) {
    return isEn ? "— imports" : "外部依存: —";
  }
  const n = Math.floor(count);
  if (n === 0) {
    return isEn ? "0 imports" : "外部依存 0";
  }
  return isEn ? `${n} imports` : `外部依存 ${n}`;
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

function setSourceDirty(dirty) {
  isSourceDirty = Boolean(dirty);
  if (dirtyPill) {
    dirtyPill.hidden = !isSourceDirty;
    dirtyPill.textContent = t().dirtyPill;
  }
}

function setActivePipelineStep(targetId) {
  const btns = document.querySelectorAll(".pg-pipe-btn[data-pipe-target]");
  for (let i = 0; i < btns.length; i += 1) {
    const match = btns[i].getAttribute("data-pipe-target") === targetId;
    btns[i].setAttribute("data-active", match ? "true" : "false");
  }
}

function setRunning(running, statusKey) {
  runBtn.disabled = running;
  compileBtn.disabled = running || Boolean(getCurrentPreset() && getCurrentPreset().readOnlySource);
  if (cancelBtn) {
    cancelBtn.hidden = !running;
  }
  if (topProgressEl) {
    topProgressEl.setAttribute("data-active", running ? "true" : "false");
  }
  if (running) {
    setStatus("running", statusKey || "running");
  }
}

/* --- Panel Collapse, Focus Mode, Drawer & inert Focus Evacuation --- */
function syncPanelInert(panelEl, isClosed, fallbackBtn) {
  if (!panelEl) return;
  if (isClosed) {
    if (panelEl.contains(document.activeElement)) {
      const target = fallbackBtn || sourceArea;
      if (target && typeof target.focus === "function") {
        target.focus();
      }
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
  shellEl.setAttribute("data-panel-top", panelState.top);
  shellEl.setAttribute("data-panel-left", panelState.left);
  shellEl.setAttribute("data-panel-right", panelState.right);
  shellEl.setAttribute("data-focus", panelState.focus ? "true" : "false");

  syncPanelInert(leftPanelEl, panelState.left === "closed", toggleLeftBtn);
  syncPanelInert(rightPanelEl, panelState.right === "closed", toggleRightBtn);

  if (toggleLeftBtn) toggleLeftBtn.setAttribute("aria-expanded", String(panelState.left === "open"));
  if (toggleRightBtn) toggleRightBtn.setAttribute("aria-expanded", String(panelState.right === "open"));
  if (toggleTopBtn) {
    toggleTopBtn.setAttribute("aria-expanded", String(panelState.top === "expanded"));
    toggleTopBtn.textContent = panelState.top === "expanded" ? "▴" : "▾";
  }
  if (toggleFocusBtn) {
    toggleFocusBtn.setAttribute("aria-pressed", String(panelState.focus));
    toggleFocusBtn.textContent = panelState.focus ? t().toggleFocusExit : t().toggleFocusEnter;
  }
  if (drawerBackdropEl) {
    drawerBackdropEl.hidden = !(window.innerWidth <= 1024 && panelState.left === "open");
  }
}

function setPanelState(partial) {
  Object.assign(panelState, partial);
  panelState.focus = panelState.top === "collapsed" && panelState.left === "closed" && panelState.right === "closed";
  if (!panelState.focus) {
    preFocusState = null;
  }
  applyPanelState();
}

function toggleFocusMode() {
  if (panelState.focus) {
    const restore = preFocusState || { top: "expanded", left: window.innerWidth <= 1279 ? "closed" : "open", right: "open" };
    preFocusState = null;
    panelState.top = restore.top;
    panelState.left = restore.left;
    panelState.right = restore.right;
    panelState.focus = false;
  } else {
    preFocusState = { top: panelState.top, left: panelState.left, right: panelState.right };
    panelState.top = "collapsed";
    panelState.left = "closed";
    panelState.right = "closed";
    panelState.focus = true;
  }
  applyPanelState();
}

function setRightView(view) {
  activeRightView = view === "bench" ? "bench" : "output";
  const isBench = activeRightView === "bench";
  if (viewOutputBtn) viewOutputBtn.setAttribute("aria-pressed", String(!isBench));
  if (viewBenchBtn) viewBenchBtn.setAttribute("aria-pressed", String(isBench));
  if (outputPaneEl) outputPaneEl.hidden = isBench;
  if (benchCard) benchCard.hidden = !isBench;
}

function flashLimitsJump() {
  if (!limitsJumpBtn) return;
  limitsJumpBtn.setAttribute("data-flash", "true");
  window.setTimeout(() => {
    limitsJumpBtn.removeAttribute("data-flash");
  }, 1400);
}

/* --- Single Fixed Portal Tooltip (WCAG 2.1 SC 1.4.13) --- */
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
  const tips = t().tips || {};
  return tips[key] || "";
}

function echoStatusHint(text) {
  if (!statusHintEl) return;
  statusHintEl.textContent = text || "";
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

function positionPortalTooltip(target, preferSide) {
  if (!tooltipEl || !target) return;
  const rect = target.getBoundingClientRect();
  tooltipEl.hidden = false;
  const vw = window.innerWidth;
  const vh = window.innerHeight;
  const tw = tooltipEl.offsetWidth || 220;
  const th = tooltipEl.offsetHeight || 44;
  const gap = 8;
  let x = rect.left + (rect.width - tw) / 2;
  let y = rect.bottom + gap;
  let placement = "bottom";

  if (preferSide === "right" && rect.right + gap + tw + 8 <= vw) {
    x = rect.right + gap;
    y = rect.top + (rect.height - th) / 2;
    placement = "right";
  } else if (rect.bottom + gap + th + 8 > vh && rect.top - gap - th >= 8) {
    y = rect.top - gap - th;
    placement = "top";
  }

  x = Math.max(8, Math.min(vw - tw - 8, x));
  y = Math.max(8, Math.min(vh - th - 8, y));
  tooltipEl.style.setProperty("--tip-x", `${Math.round(x)}px`);
  tooltipEl.style.setProperty("--tip-y", `${Math.round(y)}px`);
  tooltipEl.setAttribute("data-placement", placement);
}

function showPortalTooltip(target, preferSide) {
  if (!tooltipEl || !target) return;
  if (target === tipSuppressedTarget) return;
  const key = target.getAttribute("data-tip-key");
  const text = resolveTipText(key);
  if (!text) return;
  if (tipActiveTarget && tipActiveTarget !== target) {
    tipActiveTarget.removeAttribute("aria-describedby");
  }
  tipActiveTarget = target;
  tooltipEl.textContent = text;
  positionPortalTooltip(target, preferSide);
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
    if (!trigger) return;
    if (trigger === tipActiveTarget) {
      if (tipHideTimer !== null) {
        window.clearTimeout(tipHideTimer);
        tipHideTimer = null;
      }
      return;
    }
    if (trigger === tipSuppressedTarget) return;
    const text = resolveTipText(trigger.getAttribute("data-tip-key"));
    echoStatusHint(text);
    clearTipTimers();
    const inSnippets = Boolean(snippetsContainer && snippetsContainer.contains(trigger));
    const delay = inSnippets ? 320 : 260;
    const side = inSnippets ? "right" : "auto";
    tipOpenTimer = window.setTimeout(() => {
      showPortalTooltip(trigger, side);
    }, delay);
  });

  document.addEventListener("pointerout", (event) => {
    if (event.pointerType !== "mouse") return;
    const raw = event.target;
    if (!(raw instanceof Element)) return;
    const trigger = raw.closest("[data-tip-key]");
    const related = event.relatedTarget instanceof Element ? event.relatedTarget : null;
    if (trigger && (!related || !trigger.contains(related))) {
      if (tipSuppressedTarget === trigger) {
        tipSuppressedTarget = null;
      }
      if (tipOpenTimer !== null) {
        window.clearTimeout(tipOpenTimer);
        tipOpenTimer = null;
      }
      echoStatusHint("");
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
    if (!trigger) return;
    const text = resolveTipText(trigger.getAttribute("data-tip-key"));
    echoStatusHint(text);
    if (!trigger.matches(":focus-visible")) return;
    clearTipTimers();
    const inSnippets = Boolean(snippetsContainer && snippetsContainer.contains(trigger));
    tipOpenTimer = window.setTimeout(() => {
      showPortalTooltip(trigger, inSnippets ? "right" : "auto");
    }, 150);
  });

  document.addEventListener("focusout", (event) => {
    const raw = event.target;
    if (raw instanceof Element && raw.closest("[data-tip-key]") === tipSuppressedTarget) {
      tipSuppressedTarget = null;
    }
    echoStatusHint("");
    hidePortalTooltip();
  });

  window.addEventListener("scroll", hidePortalTooltip, true);
}

/* --- Worker Management --- */
function renderProgress(msg) {
  if (!progressBanner) return;
  progressBanner.textContent = t().progressText(msg);
  progressBanner.hidden = false;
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
    if (msg.type === "progress") {
      renderProgress(msg);
      return;
    }
    clearPendingTimer();
    if (progressBanner) {
      progressBanner.hidden = true;
    }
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
    if (progressBanner) {
      progressBanner.hidden = true;
    }
    setRunning(false);
    benchRunBtn.disabled = false;
    setStatus("error", "workerError");
    resultPre.setAttribute("data-state", "error");
    resultPre.textContent = event.message || "Worker execution error";
  });
}

function cancelCurrent() {
  clearPendingTimer();
  activeReqId = 0;
  spawnWorker();
  if (progressBanner) {
    progressBanner.hidden = true;
  }
  setRunning(false);
  benchRunBtn.disabled = false;
  setStatus("idle", "cancelled");
  resultPre.setAttribute("data-state", "idle");
  resultPre.textContent = t().cancelledNote;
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

/* --- Syntax Highlighting (CSP-safe DOM nodes, 32,768 char cap) --- */
const SCHEME_KEYWORDS = new Set([
  "define", "define-syntax", "syntax-rules", "define-library", "export", "import", "begin",
  "lambda", "let", "let*", "letrec", "if", "cond", "else", "case", "and", "or", "not",
  "quote", "set!", "guard", "raise", "values", "call-with-values", "define-export",
  "display", "newline", "map", "filter", "fold-left", "list", "append", "reverse", "length",
  "car", "cdr", "null?", "pair?", "eq?", "equal?", "even?", "odd?", "quotient", "remainder",
]);

const RULE_KEYWORDS = new Set(["status", "latency", "port", "is_external", "tier", "amount", "payload"]);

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
  const isScheme = presetId === "scheme" || presetId === "discount";
  const kwSet = isScheme ? SCHEME_KEYWORDS : RULE_KEYWORDS;
  const frag = document.createDocumentFragment();
  let i = 0;
  const n = src.length;
  while (i < n) {
    const ch = src[i];
    if ((isScheme && ch === ";") || (!isScheme && ch === "#")) {
      let j = i;
      while (j < n && src[j] !== "\n") j += 1;
      appendTokSpan(frag, "tok-comment", src.slice(i, j));
      i = j;
      continue;
    }
    if (ch === "\"") {
      let j = i + 1;
      while (j < n) {
        if (src[j] === "\\" && j + 1 < n) {
          j += 2;
          continue;
        }
        if (src[j] === "\"") {
          j += 1;
          break;
        }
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
      if (word === "#t" || word === "#f") {
        appendTokSpan(frag, "tok-number", word);
      } else if (kwSet.has(word)) {
        appendTokSpan(frag, "tok-keyword", word);
      } else {
        appendTokSpan(frag, "", word);
      }
      i = j;
      continue;
    }
    if (ch === "#" && isScheme && i + 1 < n && (src[i + 1] === "t" || src[i + 1] === "f")) {
      appendTokSpan(frag, "tok-number", src.slice(i, i + 2));
      i += 2;
      continue;
    }
    let j = i + 1;
    while (j < n && !/[;"()[\]0-9A-Za-z_?!+\-*/<>=#]/.test(src[j])) j += 1;
    appendTokSpan(frag, "", src.slice(i, j));
    i = j;
  }
  if (src.endsWith("\n")) {
    frag.appendChild(document.createTextNode("\n"));
  }
  highlightLayer.appendChild(frag);
  highlightLayer.scrollTop = sourceArea.scrollTop;
  highlightLayer.scrollLeft = sourceArea.scrollLeft;
}

function updateLineNumbers() {
  const count = Math.max(1, sourceArea.value.split("\n").length);
  const nums = new Array(count);
  for (let i = 0; i < count; i += 1) {
    nums[i] = String(i + 1);
  }
  gutterPre.textContent = nums.join("\n");
  gutterPre.scrollTop = sourceArea.scrollTop;
  const preset = getCurrentPreset();
  renderSyntaxHighlight(sourceArea.value, preset ? preset.id : "scheme");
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
    if (inComment) continue;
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
  renderTryNext(canonical ? "mini_rules" : "mini_rules_edited");
  updateDownloadLinks(preset);
  setMetrics(canonical ? preset.wasmBytes : preset.runnerWasmBytes, undefined);
  const targetWat = canonical ? preset.wat : (preset.runnerWat || preset.wat);
  if (targetWat !== currentWatRelPath) {
    loadWatPreview(targetWat);
  }
}

/* --- WAT / Preview Inspector --- */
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

function updateWatGuide(isLiveCompiled, bytes) {
  const dict = t();
  const preset = getCurrentPreset();
  const sz = formatBytes(bytes !== undefined ? bytes : (preset ? preset.wasmBytes : null));
  if (isLiveCompiled) {
    guideWatTextEl.textContent = dict.tabGuides.watLive(sz);
    guideWatCtaBtn.hidden = true;
  } else if (preset && preset.id === "scheme") {
    guideWatTextEl.textContent = dict.tabGuides.watVm(sz);
    guideWatCtaBtn.textContent = dict.tabGuides.watCta;
    guideWatCtaBtn.hidden = false;
  } else {
    guideWatTextEl.textContent = dict.tabGuides.watPreset(sz);
    guideWatCtaBtn.hidden = true;
  }
}

async function fetchFullText(relPath) {
  if (!relPath) return "";
  if (previewCache.has(relPath)) return previewCache.get(relPath);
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

  await Promise.all([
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
  ]);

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
  renderInfoSummary({
    mode: typeof t().engineLabels[computeEngineKind(preset)] === "string"
      ? t().engineLabels[computeEngineKind(preset)]
      : preset.id,
    bytes: activeBytes,
    imports: preset.imports.length,
    exports: "—",
    sandbox: preset.id === "scheme" ? "GC 128 MiB cap" : "Linear arena",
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

/* --- Categorized 1-Column Snippet List --- */
function syncActiveSnippetMark() {
  if (!snippetsContainer) return;
  const btns = snippetsContainer.querySelectorAll(".pg-snippet-btn");
  for (let i = 0; i < btns.length; i += 1) {
    const active = btns[i].getAttribute("data-snippet") === lastSnippetId;
    btns[i].setAttribute("aria-current", active ? "true" : "false");
  }
}

function renderPresetSnippets(preset) {
  if (!snippetsContainer) return;
  snippetsContainer.textContent = "";
  if (!preset) return;
  const dict = t();
  const list = dict.snippets[preset.id] || [];
  if (preset.id === "scheme") {
    const order = ["basics", "algo", "lang", "sandbox"];
    for (let g = 0; g < order.length; g += 1) {
      const cat = order[g];
      const items = list.filter((s) => s.cat === cat);
      if (items.length === 0) continue;
      const head = document.createElement("div");
      head.className = "pg-snippet-cat";
      head.textContent = dict.snippetCategories[cat] || cat;
      snippetsContainer.appendChild(head);
      for (let i = 0; i < items.length; i += 1) {
        const item = items[i];
        const btn = document.createElement("button");
        btn.className = "btn btn-ghost pg-snippet-btn";
        btn.type = "button";
        btn.textContent = item.label;
        btn.setAttribute("data-snippet", item.id);
        btn.setAttribute("data-tip-key", `snip_${item.id}`);
        btn.setAttribute("aria-current", item.id === lastSnippetId ? "true" : "false");
        btn.addEventListener("click", () => {
          applySnippet(item.id);
          if (window.innerWidth <= 1024) {
            setPanelState({ left: "closed" });
          }
        });
        snippetsContainer.appendChild(btn);
      }
    }
    return;
  }

  for (let i = 0; i < list.length; i += 1) {
    const item = list[i];
    const btn = document.createElement("button");
    btn.className = "btn btn-ghost pg-snippet-btn";
    btn.type = "button";
    btn.textContent = item.label;
    btn.setAttribute("data-snippet", item.id);
    btn.setAttribute("data-tip-key", `snip_${item.id}`);
    btn.setAttribute("aria-current", item.id === lastSnippetId ? "true" : "false");
    btn.addEventListener("click", () => {
      applySnippet(item.id);
      if (window.innerWidth <= 1024) {
        setPanelState({ left: "closed" });
      }
    });
    snippetsContainer.appendChild(btn);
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

/* --- Responses --- */
function renderResponse(msg) {
  const preset = getCurrentPreset();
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
  setSourceDirty(false);
  if (msg.ok) {
    setStatus("ok", "ok");
    resultPre.setAttribute("data-state", "ok");
    resultPre.textContent = msg.result || "(void)";
    if (msg.engineKind === "zero-import") {
      setActivePipelineStep("pg-tab-abi");
    } else if (preset && preset.id === "scheme" && (lastHintKey === "scheme" || lastHintKey === "fib")) {
      renderTryNext("scheme_vm_done");
    }
  } else {
    setStatus("error", "error");
    resultPre.setAttribute("data-state", "error");
    const errText = msg.error || msg.stderr || "Execution failed";
    resultPre.textContent = errText;
    if (errorActionsWrap && errorRecoverNoteEl && recoverFuelBtn && /fuel limit exceeded/i.test(errText)) {
      errorRecoverNoteEl.textContent = t().fuelRecoverNote;
      recoverFuelBtn.textContent = t().fuelRecoverBtn;
      errorActionsWrap.hidden = false;
    }
  }

  renderVerdictBanner(msg.verdict || null);
  renderBoundsTable(msg.checks || null);

  if (Array.isArray(msg.imports) && Array.isArray(msg.exports)) {
    infoPre.textContent = [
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
    ].join("\n");
    renderInfoSummary({
      mode: msg.mode || "",
      bytes: msg.wasmBytes,
      imports: msg.imports.length,
      exports: msg.exports.length,
      sandbox: msg.engineKind === "wasm-js" ? "GC 128 MiB cap" : "Linear arena",
    });
  }
}

function renderCompileResponse(msg) {
  const preset = getCurrentPreset();
  badgeElapsed.textContent = `C ${msg.compileMs}ms · R ${msg.runMs}ms`;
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

    infoPre.textContent = [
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
    ].join("\n");
    renderInfoSummary({
      mode: msg.mode || "",
      bytes: msg.wasmBytes,
      imports: msg.imports.length,
      exports: msg.exports.length,
      sandbox: "Live Wasm32",
    });
    setSourceDirty(false);
    setActivePipelineStep("pg-tab-wat");
    if (preset && preset.id === "scheme") {
      renderTryNext("scheme_compiled");
    }
    const watTab = document.getElementById("pg-tab-wat");
    if (watTab) watTab.click();
  } else {
    lastLiveCogen = null;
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

function syncModeTabs() {
  const activeId = presetSelect.value || "scheme";
  const labels = t().modeLabelsShort;
  for (let i = 0; i < modeTabBtns.length; i += 1) {
    const btn = modeTabBtns[i];
    if (!btn) continue;
    const pid = btn.getAttribute("data-preset");
    btn.setAttribute("aria-pressed", String(pid === activeId));
    btn.textContent = labels[pid] || pid;
  }
  if (modeBadgeEl) {
    modeBadgeEl.textContent = labels[activeId] || activeId;
  }
}

function updateLimitsSummary() {
  if (!limitsJumpBtn) return;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 0);
  const timeoutMs = Math.min(10000, Math.max(500, parseInt(timeoutInput.value, 10) || 2000));
  limitsJumpBtn.textContent = t().limitsJump(fuel, timeoutMs);
}

function scheduleStructuredAutoRun() {
  if (structuredDebounceTimer !== null) {
    window.clearTimeout(structuredDebounceTimer);
  }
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
  if (prevId && manifest.presets.some((p) => p.id === prevId)) {
    presetSelect.value = prevId;
  }
  syncModeTabs();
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
  renderTryNext("mini_rules_benched");
}

function runTowerBenchmark() {
  const preset = getCurrentPreset();
  if (!preset || preset.id !== "mini_rules") return;
  if (!worker) spawnWorker();
  clearPendingTimer();
  setRightView("bench");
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

/* --- URL Hash Share (CWE-20 / CWE-400) --- */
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

/* --- Guides, Try Next Aha! Relay & Tour --- */
function renderGuides() {
  const dict = t();
  const isLive = currentWatRelPath === "__live_compiled__";
  updateWatGuide(isLive, isLive ? lastWasmBytes : undefined);
  guideLirEl.textContent = dict.tabGuides.lir;
  guideAbiEl.textContent = dict.tabGuides.abi;
  guideInfoEl.textContent = dict.tabGuides.info;
}

function renderTryNext(hintKey) {
  if (hintKey) lastHintKey = hintKey;
  const hints = t().snippetHints || {};
  const info = hints[lastHintKey];
  if (!info) {
    tryNextWrap.hidden = true;
    lastCtaAction = "";
    return;
  }
  tryNextWrap.hidden = false;
  tryPointEl.textContent = info.point || "";
  tryActionEl.textContent = info.next || "";
  if (info.ctaLabel && info.ctaAction) {
    tryCtaBtn.textContent = info.ctaLabel;
    lastCtaAction = info.ctaAction;
    tryCtaBtn.hidden = false;
  } else {
    lastCtaAction = "";
    tryCtaBtn.hidden = true;
  }
}

function renderTourCallout() {
  const callouts = t().tourCallouts || [];
  if (lastTourStep >= 1 && lastTourStep <= callouts.length) {
    tourCalloutEl.textContent = callouts[lastTourStep - 1];
    tourCalloutEl.hidden = false;
  } else {
    tourCalloutEl.hidden = true;
  }
}

function renderTourProgress() {
  const dict = t();
  const progressStr = `${completedTourSteps.size}/${tourStepBtns.length}`;
  tourTitleEl.textContent = dict.tourTitle;
  tourProgressEl.textContent = progressStr;
  if (tourLaunchLabelEl) tourLaunchLabelEl.textContent = dict.tourLaunch;
  if (tourPillCountEl) tourPillCountEl.textContent = progressStr;
  let nextIdx = -1;
  for (let i = 0; i < tourStepBtns.length; i += 1) {
    if (!completedTourSteps.has(i + 1)) {
      nextIdx = i;
      break;
    }
  }
  for (let i = 0; i < tourStepBtns.length; i += 1) {
    const btn = tourStepBtns[i];
    if (!btn) continue;
    const done = completedTourSteps.has(i + 1);
    btn.setAttribute("data-done", done ? "true" : "false");
    btn.setAttribute("data-next", i === nextIdx ? "true" : "false");
    btn.textContent = done ? `${dict.tourSteps[i]} ✓` : dict.tourSteps[i];
  }
}

function renderLocalizedUI() {
  const dict = t();
  const lang = getLang();
  const preset = getCurrentPreset();

  renderPresetOptions();
  if (preset) {
    if (usingStarterDefault && preset.id === "scheme" && !isSourceDirty) {
      sourceArea.value = getStarterSource(preset);
      updateLineNumbers();
    }
    presetDesc.textContent = lang === "en" ? (preset.descEn || "") : (preset.descJa || "");
    renderPresetSnippets(preset);
    cliCodeEl.textContent = preset.cliCommands || "";
    if (preset.id === "mini_rules") {
      inputLabel.textContent = dict.rawInputRules;
    } else if (preset.id === "discount") {
      inputLabel.textContent = dict.rawInputDiscount;
    }
  }

  toggleLeftBtn.textContent = dict.toggleLeftLabel;
  toggleRightBtn.textContent = dict.toggleRightLabel;
  toggleFocusBtn.textContent = panelState.focus ? dict.toggleFocusExit : dict.toggleFocusEnter;
  valuePillBtn.textContent = dict.valuePill;
  leftTitleEl.textContent = dict.leftTitle;
  snippetsTitleEl.textContent = dict.snippetsTitle;
  limitsTitleEl.textContent = dict.limitsTitle;
  fuelLabelEl.textContent = dict.fuelLabel;
  timeoutLabelEl.textContent = dict.timeoutLabel;
  limitsHelpEl.textContent = dict.limitsHelp;
  viewOutputBtn.textContent = dict.viewOutput;
  viewBenchBtn.textContent = dict.viewBench;

  runBtn.textContent = dict.runBtn;
  compileBtn.textContent = dict.compileBtn;
  shareBtn.textContent = dict.share;
  if (cancelBtn) cancelBtn.textContent = dict.cancelBtn;
  if (shortcutHintEl) shortcutHintEl.textContent = dict.shortcutHint(isMacOs);
  if (rawInputSummaryEl) rawInputSummaryEl.textContent = dict.rawInputSummary;
  if (infoProtocolTitleEl) infoProtocolTitleEl.textContent = dict.infoProtocolTitle;
  setSourceDirty(isSourceDirty);
  updateLimitsSummary();
  renderInfoSummary(null);
  if (lastShareNoticeKey && shareTextEl) {
    shareNotice.hidden = false;
    shareTextEl.textContent = dict[lastShareNoticeKey] || "";
  } else {
    shareNotice.hidden = true;
  }
  renderTourProgress();
  renderTourCallout();
  renderGuides();
  renderTryNext(lastHintKey);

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
  if (lastVerdict) renderVerdictBanner(lastVerdict);
  if (tipActiveTarget) {
    const txt = resolveTipText(tipActiveTarget.getAttribute("data-tip-key"));
    if (tooltipEl) tooltipEl.textContent = txt;
    echoStatusHint(txt);
  }
}

function applyPresetDefaults(preset) {
  if (structuredDebounceTimer !== null) {
    window.clearTimeout(structuredDebounceTimer);
    structuredDebounceTimer = null;
  }
  const readOnly = Boolean(preset.readOnlySource);
  lastLiveCogen = null;
  revokeLiveBlobUrls();
  compileBtn.hidden = readOnly;
  compileBtn.disabled = readOnly;
  usingStarterDefault = preset.id === "scheme";
  sourceArea.value = getStarterSource(preset);
  sourceArea.readOnly = readOnly;
  readOnlyPill.hidden = !readOnly;
  readOnlyBanner.hidden = !readOnly;
  inputField.value = preset.defaultInput || "";
  fuelInput.value = String(preset.defaultFuel || 100000);

  if (preset.id === "scheme") lastSnippetId = "fib";
  else if (preset.id === "mini_rules") lastSnippetId = "mr-alert";
  else if (preset.id === "discount") lastSnippetId = "dc-gold";

  inputRulesWrap.hidden = preset.id !== "mini_rules";
  inputDiscountWrap.hidden = preset.id !== "discount";
  if (inputDockEl) inputDockEl.hidden = preset.id === "scheme";
  if (rawInputWrap) {
    rawInputWrap.hidden = preset.id === "scheme";
    rawInputWrap.open = false;
  }
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  if (progressBanner) progressBanner.hidden = true;
  setSourceDirty(false);
  setActivePipelineStep("editor");
  if (viewBenchBtn) viewBenchBtn.hidden = preset.id !== "mini_rules";
  setRightView("output");
  if (preset.id !== "mini_rules") {
    lastBenchResult = null;
    benchBarsWrap.hidden = true;
    benchParityEl.hidden = true;
  }

  if (preset.id === "mini_rules") syncRulesFormFromRaw();
  else if (preset.id === "discount") syncDiscountFormFromRaw();

  restoreCanonicalBtn.hidden = true;
  lastHintKey = preset.id;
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
  if (!preset) return;
  if (!worker) spawnWorker();
  clearPendingTimer();
  setRightView("output");
  const reqId = nextReqId;
  nextReqId += 1;
  activeReqId = reqId;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 0);
  const timeoutMs = Math.min(10000, Math.max(500, parseInt(timeoutInput.value, 10) || 2000));
  stdoutPre.textContent = "";
  resultPre.textContent = "";
  resultPre.setAttribute("data-state", "idle");
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  setSourceDirty(false);
  setRunning(true);

  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) return;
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
  if (!preset || preset.readOnlySource) return;
  if (!worker) spawnWorker();
  clearPendingTimer();
  setRightView("output");
  const reqId = nextReqId;
  nextReqId += 1;
  activeReqId = reqId;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 0);
  const timeoutMs = 15000;
  stdoutPre.textContent = "";
  resultPre.textContent = "";
  resultPre.setAttribute("data-state", "idle");
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  setSourceDirty(false);
  setRunning(true, "compiling");

  pendingTimer = window.setTimeout(() => {
    if (activeReqId !== reqId) return;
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
  lastSnippetId = kind;
  usingStarterDefault = false;

  if (preset.id === "scheme") {
    if (kind === "add") {
      sourceArea.value = "(+ 1 1)";
      fuelInput.value = "10000";
    } else if (kind === "fib") {
      usingStarterDefault = true;
      sourceArea.value = getStarterSource(preset);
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
      updateLimitsSummary();
      flashLimitsJump();
      modeLabel.textContent = t().loopFuelNote;
    } else if (kind === "loop-timeout") {
      sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
      fuelInput.value = "0";
      timeoutInput.value = "1000";
      updateLimitsSummary();
      flashLimitsJump();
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

  syncActiveSnippetMark();
  updateLimitsSummary();
  updateLineNumbers();
  updateCursorAndParens();
  renderTryNext(kind === "mr-live" ? "mini_rules_edited" : kind);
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
  usingStarterDefault = false;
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
    runTowerBenchmark();
  } else if (step === 4) {
    presetSelect.value = "discount";
    applyPresetDefaults(getCurrentPreset());
    const abiTab = document.getElementById("pg-tab-abi");
    if (abiTab) abiTab.click();
    runCurrent();
  } else if (step === 5) {
    presetSelect.value = "scheme";
    applyPresetDefaults(getCurrentPreset());
    usingStarterDefault = false;
    sourceArea.value = [
      "(define (make-adder k)",
      "  (lambda (x) (+ k x)))",
      "",
      "(define add10 (make-adder 10))",
      "(add10 32)",
    ].join("\n");
    lastSnippetId = "closure";
    syncActiveSnippetMark();
    updateLineNumbers();
    updateCursorAndParens();
    renderTryNext("closure");
    const watTab = document.getElementById("pg-tab-wat");
    if (watTab) watTab.click();
    compileCurrent();
  }
}

async function init() {
  applyPanelState();
  setupPortalTooltips();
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
        usingStarterDefault = false;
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
      if (shareTextEl) shareTextEl.textContent = t()[lastShareNoticeKey];
      shareNotice.hidden = false;
      updateLimitsSummary();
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

/* --- Event Bindings --- */
document.addEventListener("proteus:langchange", renderLocalizedUI);

if (toggleLeftBtn) {
  toggleLeftBtn.addEventListener("click", () => {
    setPanelState({ left: panelState.left === "open" ? "closed" : "open" });
  });
}
if (leftCloseBtn) {
  leftCloseBtn.addEventListener("click", () => setPanelState({ left: "closed" }));
}
if (toggleRightBtn) {
  toggleRightBtn.addEventListener("click", () => {
    setPanelState({ right: panelState.right === "open" ? "closed" : "open" });
  });
}
if (rightCloseBtn) {
  rightCloseBtn.addEventListener("click", () => setPanelState({ right: "closed" }));
}
if (toggleTopBtn) {
  toggleTopBtn.addEventListener("click", () => {
    setPanelState({ top: panelState.top === "expanded" ? "collapsed" : "expanded" });
  });
}
if (toggleFocusBtn) {
  toggleFocusBtn.addEventListener("click", toggleFocusMode);
}
if (drawerBackdropEl) {
  drawerBackdropEl.addEventListener("click", () => setPanelState({ left: "closed" }));
}

if (valuePillBtn) {
  valuePillBtn.addEventListener("click", () => {
    setPanelState({ right: "open" });
    const infoTab = document.getElementById("pg-tab-info");
    if (infoTab) infoTab.click();
  });
}

if (tourLaunchBtn) {
  tourLaunchBtn.addEventListener("click", () => {
    setPanelState({ left: "open" });
    if (tourDetails) tourDetails.open = true;
    renderTourProgress();
    if (tourDetails) tourDetails.scrollIntoView({ behavior: "smooth", block: "nearest" });
  });
}

if (splitToggleBtn && rightPanelEl) {
  splitToggleBtn.addEventListener("click", () => {
    rightSplitIndex = (rightSplitIndex + 1) % RIGHT_SPLITS.length;
    rightPanelEl.setAttribute("data-right-split", RIGHT_SPLITS[rightSplitIndex]);
  });
}

if (viewOutputBtn) viewOutputBtn.addEventListener("click", () => setRightView("output"));
if (viewBenchBtn) {
  viewBenchBtn.addEventListener("click", () => {
    setRightView("bench");
    if (!lastBenchResult) runTowerBenchmark();
  });
}

if (limitsJumpBtn) {
  limitsJumpBtn.addEventListener("click", () => {
    setPanelState({ left: "open" });
    if (fuelInput) {
      fuelInput.focus();
      fuelInput.scrollIntoView({ behavior: "smooth", block: "nearest" });
    }
  });
}

for (let i = 0; i < fuelPresetBtns.length; i += 1) {
  const btn = fuelPresetBtns[i];
  if (!btn) continue;
  btn.addEventListener("click", () => {
    const val = btn.getAttribute("data-fuel");
    if (val !== null) {
      fuelInput.value = val;
      updateLimitsSummary();
    }
  });
}

if (shareDismissBtn) {
  shareDismissBtn.addEventListener("click", () => {
    lastShareNoticeKey = "";
    shareNotice.hidden = true;
  });
}

if (guideWatCtaBtn) {
  guideWatCtaBtn.addEventListener("click", compileCurrent);
}

/* Global Non-Colliding IDE Shortcuts & Esc Priority */
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") {
    if (tooltipEl && !tooltipEl.hidden) {
      tipSuppressedTarget = tipActiveTarget;
      hidePortalTooltip();
      echoStatusHint("");
      return;
    }
    if (window.innerWidth <= 1024 && panelState.left === "open") {
      setPanelState({ left: "closed" });
      return;
    }
    if (panelState.focus && document.activeElement !== sourceArea) {
      toggleFocusMode();
    }
    return;
  }

  const active = document.activeElement;
  if (active && (active.tagName === "INPUT" || active.tagName === "SELECT")) {
    return;
  }
  const mod = event.ctrlKey || event.metaKey;
  if (!mod) return;
  const key = event.key.toLowerCase();
  if (!event.altKey && !event.shiftKey && key === "b") {
    event.preventDefault();
    setPanelState({ left: panelState.left === "open" ? "closed" : "open" });
  } else if (event.altKey && key === "j") {
    event.preventDefault();
    setPanelState({ right: panelState.right === "open" ? "closed" : "open" });
  } else if (event.altKey && key === "t") {
    event.preventDefault();
    setPanelState({ top: panelState.top === "expanded" ? "collapsed" : "expanded" });
  } else if (event.altKey && key === "z") {
    event.preventDefault();
    toggleFocusMode();
  }
});

window.addEventListener("resize", () => {
  if (drawerBackdropEl) {
    drawerBackdropEl.hidden = !(window.innerWidth <= 1024 && panelState.left === "open");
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
    updateLimitsSummary();
    if (errorActionsWrap) errorActionsWrap.hidden = true;
    runCurrent();
  });
}

for (let i = 0; i < modeTabBtns.length; i += 1) {
  const btn = modeTabBtns[i];
  if (!btn) continue;
  btn.addEventListener("click", () => {
    const pid = btn.getAttribute("data-preset");
    if (!pid || presetSelect.value === pid) return;
    presetSelect.value = pid;
    const preset = getCurrentPreset();
    if (preset) {
      applyPresetDefaults(preset);
      runCurrent();
    }
  });
}

fuelInput.addEventListener("input", updateLimitsSummary);
fuelInput.addEventListener("change", updateLimitsSummary);
timeoutInput.addEventListener("input", updateLimitsSummary);
timeoutInput.addEventListener("change", updateLimitsSummary);
parenStatusEl.addEventListener("click", () => {
  if (lastParenErrorLine <= 0) return;
  const lines = sourceArea.value.split("\n");
  let offset = 0;
  for (let i = 0; i < Math.min(lastParenErrorLine - 1, lines.length); i += 1) {
    offset += lines[i].length + 1;
  }
  sourceArea.focus();
  sourceArea.selectionStart = offset;
  sourceArea.selectionEnd = offset;
  updateCursorAndParens();
});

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
  usingStarterDefault = false;
  setSourceDirty(true);
  setActivePipelineStep("editor");
  updateLineNumbers();
  updateCursorAndParens();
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
  ruleFields[i].addEventListener("change", () => {
    syncRawFromRulesForm();
    scheduleStructuredAutoRun();
  });
  ruleFields[i].addEventListener("input", () => {
    syncRawFromRulesForm();
    scheduleStructuredAutoRun();
  });
  ruleFields[i].addEventListener("keydown", (e) => {
    if (e.key === "Enter") {
      syncRawFromRulesForm();
      runCurrent();
    }
  });
}

const dcFields = [dcTierEl, dcAmountEl, dcPayloadEl];
for (let i = 0; i < dcFields.length; i += 1) {
  dcFields[i].addEventListener("change", () => {
    syncRawFromDiscountForm();
    scheduleStructuredAutoRun();
  });
  dcFields[i].addEventListener("input", () => {
    syncRawFromDiscountForm();
    scheduleStructuredAutoRun();
  });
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
  if (preset.id === "mini_rules") syncRulesFormFromRaw();
  else if (preset.id === "discount") syncDiscountFormFromRaw();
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

/* 3-Stage Aha! Relay CTA */
tryCtaBtn.addEventListener("click", () => {
  if (lastCtaAction === "compile") {
    compileCurrent();
  } else if (lastCtaAction === "bench") {
    presetSelect.value = "mini_rules";
    applyPresetDefaults(getCurrentPreset());
    inputField.value = "503 250 443 1";
    syncRulesFormFromRaw();
    runTowerBenchmark();
  } else if (lastCtaAction === "standalone") {
    presetSelect.value = "discount";
    applyPresetDefaults(getCurrentPreset());
    const abiTab = document.getElementById("pg-tab-abi");
    if (abiTab) abiTab.click();
    runCurrent();
  }
});

for (let i = 0; i < tourStepBtns.length; i += 1) {
  const btn = tourStepBtns[i];
  const stepNum = i + 1;
  btn.addEventListener("click", () => runTourStep(stepNum));
}

const pipeBtns = document.querySelectorAll(".pg-pipe-btn[data-pipe-target]");
for (let i = 0; i < pipeBtns.length; i += 1) {
  pipeBtns[i].addEventListener("click", () => {
    const target = pipeBtns[i].getAttribute("data-pipe-target");
    if (target) setActivePipelineStep(target);
    if (target === "editor") {
      sourceArea.focus();
    } else if (target) {
      setPanelState({ right: "open" });
      const tab = document.getElementById(target);
      if (tab) {
        tab.click();
        tab.focus();
      }
    }
  });
}

const previewTabs = document.querySelectorAll(".pg-tabs [role='tab']");
for (let i = 0; i < previewTabs.length; i += 1) {
  previewTabs[i].addEventListener("click", () => {
    setActivePipelineStep(previewTabs[i].id);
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
