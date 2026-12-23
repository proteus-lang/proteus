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
const limitsPanel = document.getElementById("pg-limits-panel");
const limitsSummaryEl = document.getElementById("pg-limits-summary");
const fuelInput = document.getElementById("pg-fuel");
const timeoutInput = document.getElementById("pg-timeout");
const presetDesc = document.getElementById("pg-preset-desc");
const enginePill = document.getElementById("pg-engine-pill");
const restoreCanonicalBtn = document.getElementById("pg-restore-canonical");
const snippetsContainer = document.getElementById("pg-snippets");
const snippetMoreSelect = document.getElementById("pg-snippet-more");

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

const tryNextWrap = document.getElementById("pg-try-next");
const tryPointEl = document.getElementById("pg-try-point");
const tryActionEl = document.getElementById("pg-try-action");
const tryCtaBtn = document.getElementById("pg-try-cta");

const guideWatEl = document.getElementById("pg-guide-wat");
const guideLirEl = document.getElementById("pg-guide-lir");
const guideAbiEl = document.getElementById("pg-guide-abi");
const guideInfoEl = document.getElementById("pg-guide-info");

const tipBtnActions = document.getElementById("pg-tip-btn-actions");
const tipActionsEl = document.getElementById("pg-tip-actions");
const tipBtnFuel = document.getElementById("pg-tip-btn-fuel");
const tipFuelEl = document.getElementById("pg-tip-fuel");
const tipBtnTimeout = document.getElementById("pg-tip-btn-timeout");
const tipTimeoutEl = document.getElementById("pg-tip-timeout");
const tipBtnImports = document.getElementById("pg-tip-btn-imports");
const tipImportsEl = document.getElementById("pg-tip-imports");

const glossaryLinkEl = document.getElementById("pg-glossary-link");
const glossaryDetails = document.getElementById("pg-glossary");
const glossaryTitleEl = document.getElementById("pg-glossary-title");
const glossaryListEl = document.getElementById("pg-glossary-list");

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
const highlightLayer = document.getElementById("pg-highlight-layer");
const sourceArea = document.getElementById("pg-source");
const shortcutHintEl = document.getElementById("pg-shortcut-hint");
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

const rawInputWrap = document.getElementById("pg-raw-input-wrap");
const rawInputSummaryEl = document.getElementById("pg-raw-input-summary");
const inputRow = document.getElementById("pg-input-row");
const inputField = document.getElementById("pg-input");
const inputLabel = document.getElementById("pg-input-label");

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
    dirtyPill: "編集済み（未反映）",
    cancelBtn: "中止",
    limitsSummary: (fuel, timeoutMs) => {
      const f = fuel === 0 ? "∞" : (fuel >= 1000 ? `${Math.round(fuel / 100) / 10}k` : String(fuel));
      return `制限: Fuel ${f} · ${(timeoutMs / 1000).toFixed(1)}s`;
    },
    snippetMorePlaceholder: "その他の例...",
    snippetCategories: {
      basics: "基本",
      algo: "アルゴリズム・GC",
      lang: "言語機能",
      sandbox: "安全性・制限",
    },
    shortcutHint: (isMac) => (isMac
      ? "⌘+Enter 実行 · ⌘+Shift+Enter コンパイル · Tab インデント"
      : "Ctrl+Enter 実行 · Ctrl+Shift+Enter コンパイル · Tab インデント"),
    rawInputSummary: "詳細: 引数テキストを直接編集",
    progressText: (msg) => {
      const asset = msg.asset || "Wasm";
      if (msg.stage === "downloading") {
        const sz = msg.bytes > 0 ? ` (${(msg.bytes / 1048576).toFixed(1)} MB)` : "";
        return `読込中: ${asset}${sz} — 初回のみダウンロードされ、以降はブラウザ内でキャッシュされます...`;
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
      "5. ブラウザ内 Wasm ライブコンパイル",
    ],
    tourCallouts: [
      "注目ポイント: map / filter / fold-left などの高階関数が、ブラウザ上の R7RS VM (proteus-vm.wasm) でそのまま動作しています。結果（220）と stdout を確認してください。",
      "注目ポイント: 無限ループでも最大ステップ数 (Fuel = 200) で安全に停止します。Fuel を 5000 に変えるか、タイムアウト例に切り替えて挙動を比べてみてください。",
      "注目ポイント: 同じルールを「汎用ライブ評価器」と「事前特化 Wasm」で連続評価し、判定一致 PASS のままサイズ縮小と速度倍率を実測しています。",
      "注目ポイント: 外部依存ゼロ (0-import) の独立 Wasm ライブラリを実行しています。C / JS 呼び出しタブのヘッダと境界安全性 PASS 表を確認してください。",
      "注目ポイント: ブラウザ内の proteus-compiler.wasm があなたの Scheme コードをその場で Wasm32 バイナリへコンパイルしています。WAT タブで生成コードを確認し、「Wasm ↓」で保存もできます。",
    ],
    tips: {
      actions: "「即時実行」はブラウザ上の VM (proteus-vm.wasm) で高速に実行し、最大ステップ数 (Fuel) が有効です。「Wasm にコンパイル」は内蔵コンパイラ (初回約 8.8 MB 読込) で新しい Wasm32 バイナリを生成し、WAT 確認・ダウンロードできます。",
      fuel: "VM 実行時の最大ステップ数です。無限ループを確実に停止させます。0 を指定すると無制限になり、代わりにタイムアウトで停止します。",
      timeout: "Web Worker の強制停止までの時間（ミリ秒）です。超過時は Worker を安全に破棄・再起動してブラウザのフリーズを防ぎます。",
      imports: "この Wasm バイナリがホスト環境（JS / OS）から必要とする関数の数です。0 件なら外部ランタイム不要でどこでも単体動作します。",
    },
    tipAria: {
      actions: "実行モードの違いの説明",
      fuel: "最大ステップ数の説明",
      timeout: "タイムアウトの説明",
      imports: "外部依存の説明",
    },
    tabGuides: {
      wat: "WAT は Wasm バイナリを人間が読めるテキスト形式にしたものです。関数ジャンプや検索で生成ロジックを確認でき、「Wasm ↓」で保存できます。",
      lir: "ソースコードを最適化・特化した中間表現（LIR）や PEG 文法・残余コードを表示しています。不要な抽象化が削ぎ落とされる過程が見られます。",
      abi: "生成された Wasm を C や JavaScript から呼び出すためのヘッダ定義・最小コード例です。そのままプロジェクトへ組み込めます。",
      info: "バイナリサイズ・外部依存（imports）・公開関数（exports）の一覧です。0-import なら外部依存なしで動作します。",
    },
    snippetHints: {
      scheme: {
        point: "ポイント: ブラウザ内の R7RS Scheme VM 上でコードを実行できます。",
        next: "別のスニペットを選ぶか、コードを書き換えて「Wasm にコンパイル」も試してみましょう。",
      },
      mini_rules: {
        point: "ポイント: 標準ルールは事前特化済みの専用 Wasm で高速動作します。",
        next: "下の status / latency などの値を変えて判定（ALLOW / DROP / ALERT）を試すか、ルール文自体を編集してみてください。",
      },
      mini_rules_edited: {
        point: "ルールが編集されたため汎用ライブ評価器に切り替わりました。",
        next: "右のボタンで書き換えたルール専用の超小型 Wasm をその場で生成できます。",
        ctaLabel: "Wasm にコンパイルして特化する",
      },
      discount: {
        point: "ポイント: 外部依存ゼロ (0-import) の独立 Wasm ライブラリを実行中です。",
        next: "tier / amount / payload を変えて再実行し、下の安全性チェックがすべて PASS することを確認してください。",
      },
      add: {
        point: "ポイント: 最小の式評価。まず起動と応答速度を確かめられます。",
        next: "「Wasm にコンパイル」を押して、生成される最小 Wasm のサイズと WAT を確認してみましょう。",
      },
      fib: {
        point: "ポイント: 再帰関数と標準出力（display / newline）の基本例です。",
        next: "(fib 10) を (fib 15) に変えて実行するか、「Wasm にコンパイル」でネイティブ Wasm 化を試してみてください。",
      },
      closure: {
        point: "ポイント: 自由変数 k を捕捉するクロージャ（make-adder）の例です。",
        next: "「Wasm にコンパイル」でクロージャがどのように Wasm 関数と環境データへ変換されるか WAT タブで見てみましょう。",
      },
      hof: {
        point: "ポイント: filter / map / fold-left を組み合わせた関数型パイプラインです。",
        next: "条件を even? から odd? に変えて結果（合計値）の変化を試してみましょう。",
      },
      qsort: {
        point: "ポイント: リスト再帰と filter / append によるクイックソートです。",
        next: "data のリストに好きな数値を追加してソート結果を確かめてみてください。",
      },
      tak: {
        point: "ポイント: 大量の再帰呼び出しでコピー GC（ガベージコレクション）を鍛える竹内関数です。",
        next: "tak(12, 6, 0) の引数を少し変えて実行時間の変化を観察してみましょう。",
      },
      macro: {
        point: "ポイント: R7RS の衛生的マクロ（syntax-rules）で独自制御構文 my-when と swap! を定義しています。",
        next: "新しいマクロ（例: unless）を追加して試してみてください。",
      },
      library: {
        point: "ポイント: define-library と import によるモジュール分離をブラウザ単体で実行しています。",
        next: "export に新しい計算関数を追加して呼び出してみましょう。",
      },
      tower: {
        point: "ポイント: 任意精度整数（50!）と正確な有理数（1/3 + 1/6 = 1/2）を扱えます。",
        next: "(fact 50) を (fact 100) に変えて桁数あふれゼロを確認してみましょう。",
      },
      guard: {
        point: "ポイント: guard / raise による構造化例外処理と values / call-with-values の多値返却です。",
        next: "(div-pair 10 0) の引数を変えて正常経路と例外経路の両方を試してみてください。",
      },
      "loop-fuel": {
        point: "ポイント: 無限ループでも最大ステップ数 (Fuel = 200) により決定論的に停止します。",
        next: "Fuel を 5000 に増やして再実行し、ステップ上限で確実に守られることを確かめましょう。",
      },
      "loop-timeout": {
        point: "ポイント: Fuel = 0（無制限）の無限ループを Web Worker タイムアウトで強制終了・安全再起動します。",
        next: "タイムアウト時間 (ms) を変えて再実行してみてください。",
      },
      "mr-alert": {
        point: "ポイント: 5xx かつ高遅延のため ALERT (2) と判定される標準ケースです。",
        next: "下のベンチマークで汎用評価器との速度差も計測してみましょう。",
      },
      "mr-drop": {
        point: "ポイント: 外部からの SSH（port=22）アクセスのため DROP (1) と判定されます。",
        next: "is_external を 0（内部通信）に変えて ALLOW へ切り替わるか試してみてください。",
      },
      "mr-allow": {
        point: "ポイント: 正常応答・低遅延・内部通信のため ALLOW (0) と判定されます。",
        next: "status を 503、latency を 250 に上げて ALERT になるか確認してみましょう。",
      },
      "mr-live": {
        point: "ルールが編集されたため汎用ライブ評価器に切り替わりました。",
        next: "右のボタンで書き換えたルール専用の超小型 Wasm をその場で生成できます。",
        ctaLabel: "Wasm にコンパイルして特化する",
      },
      "dc-gold": {
        point: "ポイント: Gold 会員（tier=2）は 20% 割引（1000 → 800）になります。",
        next: "下の安全性チェック（NULL・バッファ不足・Fuel 超過・外部依存ゼロ）が全 PASS かも確認してください。",
      },
      "dc-silver": {
        point: "ポイント: Silver 会員（tier=1）は 10% 割引（1000 → 900）になります。",
        next: "amount を変えたり payload 文字列を書き換えてチェックサムの変化を見てみましょう。",
      },
      "dc-regular": {
        point: "ポイント: 通常会員（tier=0）は割引なし（1000 → 1000）になります。",
        next: "「C / JS 呼び出し」タブで自動生成された C99 ABI ヘッダと最小 JS コードを確認できます。",
      },
    },
    glossaryTitle: "ミニ用語集（WebAssembly / Proteus の基本概念）",
    glossary: [
      {
        term: "WebAssembly (Wasm) / WAT",
        desc: "ブラウザやエッジ環境で高速・安全に動くバイナリ形式（Wasm）と、それを人間が読めるようにしたテキスト表現（WAT）です。",
      },
      {
        term: "R7RS Scheme",
        desc: "標準化された簡潔な Lisp 方言です。衛生的マクロ・多倍長整数・高階関数・モジュール機能を小型の仕様に備えています。",
      },
      {
        term: "PEG / DSL",
        desc: "PEG（解析表現文法）は曖昧さのない文法定義方式です。これを使って業務ルールなどの特化言語（DSL）を短く記述できます。",
      },
      {
        term: "事前特化コンパイル（第 1 二村射影 / Direct Cogen）",
        desc: "評価器とルールを事前に組み合わせて最適化し、ルール解析のオーバーヘッドを消去した専用バイナリを直接生成する技術です。",
      },
      {
        term: "LIR（低レベル中間表現）",
        desc: "ソースコードを最適化し、Wasm や機械語へ変換する直前に使われるコンパクトな中間コードです。",
      },
      {
        term: "0-import / C ABI",
        desc: "外部関数への依存（imports）がゼロで単体動作する Wasm と、C 言語や他言語から安全に呼べる共通の呼び出し規約（ABI）です。",
      },
      {
        term: "最大ステップ数 (Fuel) サンドボックス",
        desc: "プログラムが実行できるステップ数に上限を設ける安全機構です。無限ループや過剰なリソース消費を決定論的に防ぎます。",
      },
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
    cancelled: "Cancelled",
    cancelledNote: "Execution cancelled (Web Worker safely restarted).",
    dirtyPill: "Edited (not run)",
    cancelBtn: "Cancel",
    limitsSummary: (fuel, timeoutMs) => {
      const f = fuel === 0 ? "∞" : (fuel >= 1000 ? `${Math.round(fuel / 100) / 10}k` : String(fuel));
      return `Limits: Fuel ${f} · ${(timeoutMs / 1000).toFixed(1)}s`;
    },
    snippetMorePlaceholder: "More examples...",
    snippetCategories: {
      basics: "Basics",
      algo: "Algorithms & GC",
      lang: "Language Features",
      sandbox: "Safety & Limits",
    },
    shortcutHint: (isMac) => (isMac
      ? "⌘+Enter run · ⌘+Shift+Enter compile · Tab indent"
      : "Ctrl+Enter run · Ctrl+Shift+Enter compile · Tab indent"),
    rawInputSummary: "Advanced: Edit raw argument text",
    progressText: (msg) => {
      const asset = msg.asset || "Wasm";
      if (msg.stage === "downloading") {
        const sz = msg.bytes > 0 ? ` (${(msg.bytes / 1048576).toFixed(1)} MB)` : "";
        return `Downloading ${asset}${sz} — cached locally after the first load...`;
      }
      if (msg.stage === "compiling") {
        return `Compiling / preparing ${asset}...`;
      }
      return `Running ${asset} inside Web Worker sandbox...`;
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
      "5. Live In-Browser Wasm Compile",
    ],
    tourCallouts: [
      "What to notice: Higher-order functions (map / filter / fold-left) run directly in the browser's R7RS VM (proteus-vm.wasm). Check result 220 and stdout.",
      "What to notice: Even an infinite loop halts safely at Step Limit (Fuel = 200). Try raising Fuel to 5000 or switching to the Timeout example.",
      "What to notice: Evaluates the same rule on the generic evaluator vs pre-specialized Wasm, verifying Verdict Parity PASS alongside binary size and speed ratios.",
      "What to notice: Runs a standalone 0-import Wasm library. Check the C / JS Host tab for the generated header and the safety checks table below.",
      "What to notice: proteus-compiler.wasm inside your browser compiled your Scheme code live into Wasm32. Inspect the WAT tab or download via 'Wasm ↓'.",
    ],
    tips: {
      actions: "'Run' executes quickly in the browser VM (proteus-vm.wasm) with Step Limit (Fuel). 'Compile → Wasm' uses the built-in compiler (~8.8 MB first load) to emit a brand-new Wasm32 binary you can inspect and download.",
      fuel: "Maximum execution steps for the VM. Guarantees termination of infinite loops. Set to 0 for unlimited steps (guarded by Timeout instead).",
      timeout: "Milliseconds before the Web Worker is forcibly terminated and safely restarted to prevent browser freezes.",
      imports: "Number of external host functions this Wasm binary requires. 0 means completely standalone with zero external runtime.",
    },
    tipAria: {
      actions: "Explain execution modes",
      fuel: "Explain step limit",
      timeout: "Explain timeout",
      imports: "Explain external imports",
    },
    tabGuides: {
      wat: "WAT is the human-readable text format of Wasm binary code. Jump to functions, filter lines, or click 'Wasm ↓' to download the binary.",
      lir: "Shows the lowered/specialized Intermediate Representation (LIR), PEG grammar, and residual code after optimization passes.",
      abi: "Generated C header and minimal JavaScript host snippet showing how to embed this Wasm module in your own project.",
      info: "Summary of binary size, external imports, and exported functions. 0 imports means fully standalone execution.",
    },
    snippetHints: {
      scheme: {
        point: "Tip: Runs R7RS-small Scheme directly inside the browser VM.",
        next: "Pick another example or edit the code and try 'Compile → Wasm'.",
      },
      mini_rules: {
        point: "Tip: The default rule runs as a pre-specialized, compact Wasm binary.",
        next: "Tweak status / latency below to test verdicts (ALLOW / DROP / ALERT), or edit the rule expression itself.",
      },
      mini_rules_edited: {
        point: "Rule edited — switched to the general live evaluator.",
        next: "Click the button to live-compile a dedicated, tiny Wasm binary for your custom rule.",
        ctaLabel: "Compile to Specialized Wasm",
      },
      discount: {
        point: "Tip: Runs a standalone Wasm library with 0 external imports.",
        next: "Change tier / amount / payload and verify all safety checks stay PASS.",
      },
      add: {
        point: "Tip: Minimal expression to check startup and response speed.",
        next: "Click 'Compile → Wasm' to inspect the smallest generated Wasm and WAT.",
      },
      fib: {
        point: "Tip: Classic recursive function with stdout (display / newline).",
        next: "Try changing (fib 10) to (fib 15) or compiling it live to Wasm.",
      },
      closure: {
        point: "Tip: Lexical closure (make-adder) capturing variable k.",
        next: "Click 'Compile → Wasm' and inspect how closures lower in the WAT tab.",
      },
      hof: {
        point: "Tip: Functional pipeline combining filter, map, and fold-left.",
        next: "Change even? to odd? and observe how the final sum changes.",
      },
      qsort: {
        point: "Tip: Quicksort implemented with list recursion, filter, and append.",
        next: "Add more numbers to data and re-run to verify sorting.",
      },
      tak: {
        point: "Tip: Takeuchi recursion stressing the copying GC under heavy calls.",
        next: "Adjust the arguments to tak slightly and watch the elapsed time.",
      },
      macro: {
        point: "Tip: R7RS hygienic macros (syntax-rules) defining my-when and swap!.",
        next: "Try adding your own macro such as unless.",
      },
      library: {
        point: "Tip: Module isolation via define-library and import inside the browser.",
        next: "Export another helper function and call it from the main expression.",
      },
      tower: {
        point: "Tip: Arbitrary-precision integers (50!) and exact rationals (1/3 + 1/6 = 1/2).",
        next: "Change (fact 50) to (fact 100) to see exact arithmetic with zero overflow.",
      },
      guard: {
        point: "Tip: Structured exceptions (guard / raise) and multiple return values (values).",
        next: "Change (div-pair 10 0) to test both the normal and exception paths.",
      },
      "loop-fuel": {
        point: "Tip: Infinite loop deterministically halted by Step Limit (Fuel = 200).",
        next: "Try raising Fuel to 5000 and re-run to observe deterministic bounding.",
      },
      "loop-timeout": {
        point: "Tip: With Fuel = 0 (unlimited), the Web Worker timeout safely stops and restarts the worker.",
        next: "Change Timeout (ms) and re-run to see the safeguard in action.",
      },
      "mr-alert": {
        point: "Tip: 5xx status with high latency triggers ALERT (2).",
        next: "Run the benchmark card below to compare generic vs specialized speed.",
      },
      "mr-drop": {
        point: "Tip: External SSH access (port=22) triggers DROP (1).",
        next: "Switch is_external to 0 (internal) to see it become ALLOW.",
      },
      "mr-allow": {
        point: "Tip: Healthy internal traffic results in ALLOW (0).",
        next: "Set status to 503 and latency to 250 to trigger ALERT.",
      },
      "mr-live": {
        point: "Rule edited — switched to the general live evaluator.",
        next: "Click the button to live-compile a dedicated, tiny Wasm binary for your custom rule.",
        ctaLabel: "Compile to Specialized Wasm",
      },
      "dc-gold": {
        point: "Tip: Gold tier (2) applies a 20% discount (1000 → 800).",
        next: "Verify all 4 safety checks (NULL, buffer-too-small, fuel, 0 imports) remain PASS.",
      },
      "dc-silver": {
        point: "Tip: Silver tier (1) applies a 10% discount (1000 → 900).",
        next: "Modify amount or payload to watch the discounted price and checksum update.",
      },
      "dc-regular": {
        point: "Tip: Regular tier (0) applies no discount (1000 → 1000).",
        next: "Open the 'C / JS Host' tab to inspect the generated C99 header and JS snippet.",
      },
    },
    glossaryTitle: "Mini Glossary (WebAssembly & Proteus Concepts)",
    glossary: [
      {
        term: "WebAssembly (Wasm) / WAT",
        desc: "Fast, sandboxed binary format (Wasm) for browsers/edge runtimes, and its human-readable text form (WAT).",
      },
      {
        term: "R7RS Scheme",
        desc: "Standardized minimalist Lisp dialect offering hygienic macros, bignums, higher-order functions, and modules.",
      },
      {
        term: "PEG / DSL",
        desc: "Parsing Expression Grammar (PEG) enables unambiguous grammars for defining concise domain-specific rule languages (DSLs).",
      },
      {
        term: "Pre-Specialization (1st Futamura Projection / Direct Cogen)",
        desc: "Combines an evaluator and a rule ahead of time to eliminate interpreter overhead and emit a tiny specialized binary.",
      },
      {
        term: "LIR (Low-Level IR)",
        desc: "Compact intermediate code produced by optimization passes right before lowering to Wasm or machine code.",
      },
      {
        term: "0-import / C ABI",
        desc: "Standalone Wasm needing zero external host imports, paired with a standard C calling interface (ABI) for safe embedding.",
      },
      {
        term: "Step Limit (Fuel) Sandbox",
        desc: "Deterministic execution cap preventing infinite loops and runaway resource consumption.",
      },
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
let lastHintKey = "scheme";
let lastTourStep = 0;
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
  if (running) {
    setStatus("running", statusKey || "running");
  }
}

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
  renderInfoSummary({
    mode: t().engineLabels[computeEngineKind(preset)] && typeof t().engineLabels[computeEngineKind(preset)] === "string"
      ? t().engineLabels[computeEngineKind(preset)]
      : preset.id,
    bytes: activeBytes,
    imports: preset.imports.length,
    exports: "—",
    sandbox: preset.id === "scheme" ? "GC 128 MiB cap" : "Linear arena",
  });
}

function renderInfoSummary(summary) {
  if (summary) {
    lastInfoSummary = summary;
  }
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

function renderPresetSnippets(preset) {
  snippetsContainer.textContent = "";
  if (snippetMoreSelect) {
    snippetMoreSelect.textContent = "";
    snippetMoreSelect.hidden = true;
  }
  if (!preset) return;
  const list = t().snippets[preset.id] || [];
  if (preset.id !== "scheme" || !snippetMoreSelect) {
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
    return;
  }

  const featuredIds = new Set(["fib", "hof", "macro", "tower", "loop-fuel"]);
  const catMap = {
    add: "basics",
    closure: "basics",
    qsort: "algo",
    tak: "algo",
    library: "lang",
    guard: "sandbox",
    "loop-timeout": "sandbox",
  };
  const byId = new Map(list.map((s) => [s.id, s]));
  for (let i = 0; i < list.length; i += 1) {
    const item = list[i];
    if (!featuredIds.has(item.id)) continue;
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

  const placeholder = document.createElement("option");
  placeholder.value = "";
  placeholder.textContent = t().snippetMorePlaceholder;
  snippetMoreSelect.appendChild(placeholder);

  const cats = t().snippetCategories;
  const groups = ["basics", "algo", "lang", "sandbox"];
  for (let g = 0; g < groups.length; g += 1) {
    const gk = groups[g];
    const optgroup = document.createElement("optgroup");
    optgroup.label = cats[gk];
    for (const [sid, cat] of Object.entries(catMap)) {
      if (cat !== gk) continue;
      const item = byId.get(sid);
      if (!item) continue;
      const opt = document.createElement("option");
      opt.value = item.id;
      opt.textContent = item.label;
      optgroup.appendChild(opt);
    }
    if (optgroup.children.length > 0) {
      snippetMoreSelect.appendChild(optgroup);
    }
  }
  snippetMoreSelect.hidden = false;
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
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  setSourceDirty(false);
  if (msg.ok) {
    setStatus("ok", "ok");
    resultPre.setAttribute("data-state", "ok");
    resultPre.textContent = msg.result || "(void)";
    if (msg.engineKind === "zero-import") {
      setActivePipelineStep("pg-tab-abi");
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
    renderInfoSummary({
      mode: msg.mode || "",
      bytes: msg.wasmBytes,
      imports: msg.imports.length,
      exports: msg.exports.length,
      sandbox: "Live Wasm32",
    });
    setSourceDirty(false);
    setActivePipelineStep("pg-tab-wat");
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
  const lang = getLang();
  const shortLabels = {
    scheme: lang === "en" ? "Scheme (R7RS)" : "Scheme (R7RS)",
    mini_rules: lang === "en" ? "Rule DSL" : "独自ルール DSL",
    discount: lang === "en" ? "Standalone Lib" : "独立ライブラリ",
  };
  for (let i = 0; i < modeTabBtns.length; i += 1) {
    const btn = modeTabBtns[i];
    if (!btn) continue;
    const pid = btn.getAttribute("data-preset");
    btn.setAttribute("aria-pressed", String(pid === activeId));
    btn.textContent = shortLabels[pid] || pid;
  }
}

function updateLimitsSummary() {
  if (!limitsSummaryEl) return;
  const fuel = Math.max(0, parseInt(fuelInput.value, 10) || 0);
  const timeoutMs = Math.min(10000, Math.max(500, parseInt(timeoutInput.value, 10) || 2000));
  limitsSummaryEl.textContent = t().limitsSummary(fuel, timeoutMs);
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

function setupTooltips() {
  const wraps = Array.prototype.slice.call(document.querySelectorAll(".pg-tip-wrap"));
  function closeAll(exceptWrap) {
    for (let i = 0; i < wraps.length; i += 1) {
      const w = wraps[i];
      if (w === exceptWrap) continue;
      w.classList.remove("is-open");
      const b = w.querySelector(".pg-tip-btn");
      if (b) b.setAttribute("aria-expanded", "false");
    }
  }
  for (let i = 0; i < wraps.length; i += 1) {
    const wrap = wraps[i];
    const btn = wrap.querySelector(".pg-tip-btn");
    if (!btn) continue;
    btn.addEventListener("click", (event) => {
      event.stopPropagation();
      const willOpen = !wrap.classList.contains("is-open");
      closeAll(willOpen ? wrap : null);
      wrap.classList.toggle("is-open", willOpen);
      btn.setAttribute("aria-expanded", String(willOpen));
    });
  }
  document.addEventListener("click", () => closeAll(null));
  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape") {
      closeAll(null);
    }
  });
}

function renderTooltipsAndGuides() {
  const dict = t();
  tipActionsEl.textContent = dict.tips.actions;
  tipFuelEl.textContent = dict.tips.fuel;
  tipTimeoutEl.textContent = dict.tips.timeout;
  tipImportsEl.textContent = dict.tips.imports;
  tipBtnActions.setAttribute("aria-label", dict.tipAria.actions);
  tipBtnFuel.setAttribute("aria-label", dict.tipAria.fuel);
  tipBtnTimeout.setAttribute("aria-label", dict.tipAria.timeout);
  tipBtnImports.setAttribute("aria-label", dict.tipAria.imports);
  guideWatEl.textContent = dict.tabGuides.wat;
  guideLirEl.textContent = dict.tabGuides.lir;
  guideAbiEl.textContent = dict.tabGuides.abi;
  guideInfoEl.textContent = dict.tabGuides.info;
}

function renderTryNext(hintKey) {
  if (hintKey) {
    lastHintKey = hintKey;
  }
  const hints = t().snippetHints || {};
  const info = hints[lastHintKey];
  if (!info) {
    tryNextWrap.hidden = true;
    return;
  }
  tryNextWrap.hidden = false;
  tryPointEl.textContent = info.point || "";
  tryActionEl.textContent = info.next || "";
  if (info.ctaLabel) {
    tryCtaBtn.textContent = info.ctaLabel;
    tryCtaBtn.hidden = false;
  } else {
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

function renderGlossary() {
  const dict = t();
  glossaryTitleEl.textContent = dict.glossaryTitle || "";
  glossaryListEl.textContent = "";
  const items = dict.glossary || [];
  for (let i = 0; i < items.length; i += 1) {
    const entry = items[i];
    const box = document.createElement("div");
    box.className = "pg-glossary-item";
    const dt = document.createElement("dt");
    dt.textContent = entry.term;
    const dd = document.createElement("dd");
    dd.textContent = entry.desc;
    box.appendChild(dt);
    box.appendChild(dd);
    glossaryListEl.appendChild(box);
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
  if (cancelBtn) cancelBtn.textContent = dict.cancelBtn;
  if (shortcutHintEl) shortcutHintEl.textContent = dict.shortcutHint(isMacOs);
  if (rawInputSummaryEl) rawInputSummaryEl.textContent = dict.rawInputSummary;
  if (infoProtocolTitleEl) infoProtocolTitleEl.textContent = dict.infoProtocolTitle;
  setSourceDirty(isSourceDirty);
  updateLimitsSummary();
  renderInfoSummary(null);
  if (lastShareNoticeKey) {
    shareNotice.hidden = false;
    shareNotice.textContent = dict[lastShareNoticeKey] || "";
  } else {
    shareNotice.hidden = true;
  }
  renderTourProgress();
  renderTourCallout();
  renderTooltipsAndGuides();
  renderTryNext(lastHintKey);
  renderGlossary();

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
  if (structuredDebounceTimer !== null) {
    window.clearTimeout(structuredDebounceTimer);
    structuredDebounceTimer = null;
  }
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
  if (rawInputWrap) {
    rawInputWrap.hidden = preset.id === "scheme";
    rawInputWrap.open = false;
  }
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  if (progressBanner) progressBanner.hidden = true;
  setSourceDirty(false);
  setActivePipelineStep("editor");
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
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  setSourceDirty(false);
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
  if (errorActionsWrap) errorActionsWrap.hidden = true;
  setSourceDirty(false);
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
      if (limitsPanel) limitsPanel.open = true;
      updateLimitsSummary();
      modeLabel.textContent = t().loopFuelNote;
    } else if (kind === "loop-timeout") {
      sourceArea.value = "(let loop ((i 0)) (loop (+ i 1)))";
      fuelInput.value = "0";
      timeoutInput.value = "1000";
      if (limitsPanel) limitsPanel.open = true;
      updateLimitsSummary();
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
  updateLineNumbers();
  updateCursorAndParens();
  setSourceDirty(true);
  updateMiniRulesEngineState(getCurrentPreset());
}

async function init() {
  setupTooltips();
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
    if (tourDetails) {
      tourDetails.open = true;
    }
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
if (cancelBtn) {
  cancelBtn.addEventListener("click", cancelCurrent);
}
if (recoverFuelBtn) {
  recoverFuelBtn.addEventListener("click", () => {
    fuelInput.value = String(SHARE_MAX_FUEL);
    updateLimitsSummary();
    if (errorActionsWrap) errorActionsWrap.hidden = true;
    runCurrent();
  });
}
if (snippetMoreSelect) {
  snippetMoreSelect.addEventListener("change", () => {
    const val = snippetMoreSelect.value;
    if (val) {
      applySnippet(val);
      snippetMoreSelect.value = "";
    }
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
  } else if (step === 5) {
    presetSelect.value = "scheme";
    const sch = getCurrentPreset();
    applyPresetDefaults(sch);
    sourceArea.value = [
      "(define (make-adder k)",
      "  (lambda (x) (+ k x)))",
      "",
      "(define add10 (make-adder 10))",
      "(add10 32)",
    ].join("\n");
    updateLineNumbers();
    updateCursorAndParens();
    renderTryNext("closure");
    const watTab = document.getElementById("pg-tab-wat");
    if (watTab) watTab.click();
    compileCurrent();
  }
}

tryCtaBtn.addEventListener("click", () => {
  compileCurrent();
});

glossaryLinkEl.addEventListener("click", () => {
  if (glossaryDetails) {
    glossaryDetails.open = true;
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
