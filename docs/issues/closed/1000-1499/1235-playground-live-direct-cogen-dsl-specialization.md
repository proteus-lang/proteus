---
ID: 1235
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-25
---

# [FEAT/ENH] Playground: Direct Cogen による事前特化 DSL バイナリのライブ生成体験強化 (ID: 1235)

## 1. 概要 / Summary
Playground の Rule DSL（`mini_rules`）モードでは、`proteus-compiler.wasm`（`#!mode=cogen` / `wasm-pipeline-compile-cogen-source`）および `playground-worker.js`（`compileAndRun` / `runTowerBenchmark`）によるブラウザ内 Direct Cogen エンジンが既に動作している一方、静的 `mini_rules.wasm` が初回即時実行アセットとして配置されている。

本 Issue（**Phase A**）では、**編集後のルールに対するブラウザ内ライブ Direct Cogen を一級市民の体験として前面化**し、以下 4 点を実装する：
1. **キャッシュ済 `live-cogen.wasm` の直接再利用実行**: ライブ特化後にルールを変えず入力値だけ変更して「実行」した際、`rules_eval.wasm` へフォールバックせず、`live-cogen.wasm` をそのまま高速実行する。
2. **「速度比較」での編集ルール自動ライブ特化**: 編集済ルールで速度比較（Benchmark）を実行すると、未コンパイル時は Worker 内で自動的に `#!mode=cogen` を先行実行して `live-cogen.wasm` vs `rules_eval.wasm` を実測比較し、バー表示名も動的に切替・UI 状態へ同期する。
3. **特化サマリー・残余コード・アクション導線の前面化**: `mini_rules` モードでは `#pg-compile` ラベルを「特化 Wasm 生成 / Specialize Wasm」へ切替え、`#pg-compile-notice` 内に生成サイズ・コンパイル時間・残存フィールド／部分評価で消去されたフィールド・残余 Scheme コピー・ワンクリック速度比較ボタンを集約する。
4. **部分評価デモ用スニペット追加**: 定数畳み込みで全 4 フィールドが消去される `mr-constfold` と、`port`/`is_external` がシグネチャから消去される `mr-custom-sla` を追加し、第 1 二村射影の威力を即座に体感可能にする。

> **Note（Phase B ロードマップ）**: 任意のユーザー入力 `.peg` 文法＋ゲストインタプリタをブラウザ内で特化する拡張（`proteus-compiler.wasm` `< 10 MiB` 予算とのトレードオフ・PEG コンパイラ編入サイズ・パース深さ/Fuel 制限）は別 Issue として分離する。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue:
  - [1189](1189-build-browser-playground-for-proteus-lang-org-site.md)（Browser Playground 初版構築）
  - [1192](1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Tower Collapse 速度比較・コンテンツ拡充）
  - [1199](1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)（`170d_wasm_pipeline.scm`・`wasm_compiler_main.scm` 統合）
  - [1228](1228-simplify-playground-plan-a-clean-collapsible-ide.md)（Google Docs 型 6 メニュー IDE）
  - [1234](1234-playground-cleanup-legacy-eval-and-add-pure-vm-libs.md)（旧ミニ評価器撤去・`proteus-vm.wasm` 純粋計算系拡充）
- 関連設計書:
  - [DSN-33-14: Zero-Friction FFI & Wasm Export Factory](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-21: Stage-Polymorphic Metacompiler & Futamura Projection](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-22: Language Workbench & Interpreter Generator](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [site/playground.html](../../../../site/playground.html)（`#pg-bench-spec-size-name` / `#pg-bench-spec-time-name` ID 付与、`#pg-compile-notice` 内アクション行 `#pg-compile-notice-text` / `#pg-compile-bench-btn` / `#pg-compile-copy-res-btn` 追加；既存 188 DOM ID 完全維持→計 193 DOM ID・インライン `style=` ゼロ）
- [x] [site/playground.js](../../../../site/playground.js)（`lastLiveCogen` 再利用実行・ソース編集時自動無効化、`#pg-compile` / `#pg-mi-compile` コンテキスト別ラベル、`syncLiveCompileArtifacts` / `renderCompileNotice` 消去フィールド算出＆クイックアクション配線、`renderBenchmarkResult` 動的ラベル＆ライブ特化状態同期、`mr-constfold` / `mr-custom-sla` スニペット＋日英 i18n パリティ）
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)（`liveCogenModuleCache` 最大 4 件 FIFO、`ALLOWED_LIVE_IMPORTS` 4-import ホワイトリスト＆`RULE_FIELD_WHITELIST` 検証、`runMiniRulesPreset` の `compiledWasmBase64` / `compiledFields` 直接実行パス、`runTowerBenchmark` の未コンパイル編集ルール自動 `#!mode=cogen` 実行パス＋`compiled` メタ返却）
- [x] [site/styles.css](../../../../site/styles.css)（`#pg-compile-notice` フレックス行・アクションボタンのライト/ダーク両テーマスタイル、括弧バランス `383 == 383`）
- [x] [src/driver/wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)（`#!mode=cogen` 5 フィールドプロトコル `wasmBase64\x1fwat\x1flir\x1fresidual\x1ffields` の契約維持確認）
- [x] [src/backends/wasm/170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm)（`wasm-pipeline-compile-cogen-source` の 0 フィールド定数畳み込み／部分評価フィールド出力確認）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（新規 5 DOM ID パリティ、`liveCogenModuleCache` / `RULE_FIELD_WHITELIST` / `ALLOWED_LIVE_IMPORTS` / `mr-constfold` / `mr-custom-sla` / `compileBtnCogen` 検証、`mr-constfold` / `mr-custom-sla` ライブ `#!mode=cogen` 生成＆実行＆4-import ホワイトリスト検証）

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-79**（XSS / DOM Injection） | 残余 Scheme コード・特化フィールド名・エラー診断・ベンチマーク名の描画経由でのスクリプト注入 | すべて `textContent` および DOM API（`createElement`）のみで描画し、`innerHTML`・インライン `style=` を厳禁（`verify_pages_site.py` で静的強制） |
| **CWE-400**（DoS / コンパイル・ベンチマーク枯渇） | 巨大ルール・過大反復ベンチマーク・モジュールキャッシュ肥大化によるブラウザタブ停止 | `proteus-compiler.wasm` の入力 `32 KiB` 上限・WAT `256 KiB` / LIR `64 KiB` 打ち切り、`runTowerBenchmark` 反復数 `[100, 20000]` 制限・タイムアウト時 Worker 強制再起動、`liveCogenModuleCache` 上限 **4 件**（FIFO 破棄）を維持 |
| **CWE-20**（不正コンパイル結果・キャッシュ不整合） | 古い `lastLiveCogen` の誤適用や未知フィールド名のバインド | `lastLiveCogen` は `(lastLiveCogen.source === sourceArea.value)` 完全一致でのみ有効化し、ソース編集時に即座に無効化。ライブ生成 `.wasm` には毎回 `WebAssembly.validate` と 4-import ホワイトリスト検査を適用し、`mini_rules_eval_rule` 引数は既知ホワイトリスト（`status`, `latency`, `port`, `is_external`）からのみ束縛 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1235-playground-live-direct-cogen-dsl-specialization`

1. **Step 1: Worker ライブ特化実行＆自動ベンチマーク統合（`site/playground-worker.js`）**
   - `liveCogenModuleCache`（最大 4 件の `Map`、`base64` 先頭/全長＋SHA-256 または文字列キー）を追加し、`WebAssembly.validate` 通過後にコンパイル済 `WebAssembly.Module` を再利用する。
   - `runMiniRulesPreset` に `msg.compiledWasmBase64` ＋ `Array.isArray(msg.compiledFields)` 指定時の直接実行パスを追加。`extractRuleArgMap(msg.input)` からホワイトリスト一致引数のみを渡して `mini_rules_eval_rule(ctx, ...argBigs)` を呼び、`engineKind: "compiled"`, `mode: "live-cogen.wasm (Live Direct Cogen)"` を返却。
   - `runTowerBenchmark` で `msg.source` が `canonicalSource` と異なり、かつ `msg.compiledWasmBase64` が未指定の場合、Worker 内で自動的に `compileAndRun({ ...msg, compileMode: "cogen" }, manifest)` を先行実行して `live-cogen.wasm` vs `rules_eval.wasm` を比較し、返却オブジェクトに `compiled` メタ情報（`wasmBase64`, `fields`, `compileMs`, `wat`, `lir`, `residual`, `imports`, `exports`, `wasmBytes`）を同梱。
2. **Step 2: Playground UI 導線＆特化メタ表示の強化（`site/playground.html`, `site/playground.js`, `site/styles.css`）**
   - `site/playground.html`:
     - ベンチマークバーのラベル 2 箇所に `id="pg-bench-spec-size-name"` / `id="pg-bench-spec-time-name"` を付与。
     - `#pg-compile-notice` 内に `#pg-compile-notice-text`、`#pg-compile-copy-res-btn`、`#pg-compile-bench-btn` を追加（インライン `style=` なし・既存 188 DOM ID すべて維持）。
   - `site/playground.js`:
     - `mini_rules` モード時は `#pg-compile` / `#pg-mi-compile` の表示文言を「特化 Wasm 生成」/「Specialize Wasm」に動的切替。
     - `sourceArea` の `input` イベント時に `lastLiveCogen = null` でキャッシュを自動無効化し、入力フォーム（`status`/`latency`/`port`/`is_external`）変更時はキャッシュを維持したまま `runCurrent()` から `compiledWasmBase64` / `compiledFields` を Worker に渡す。
     - `renderCompileResponse()` で残存フィールド（`msg.fields`）と部分評価で消去されたフィールド（`["status", "latency", "port", "is_external"]` から `msg.fields` を引いた差分）を表示し、残余 Scheme コピー（`lastResidualScheme`）と速度比較タブ即時実行ボタンを配線。
     - `renderBenchmarkResult()` で `pg-bench-spec-size-name` / `pg-bench-spec-time-name` を `msg.specialized.name`（`live-cogen.wasm` or `mini_rules.wasm`）へ動的更新し、`msg.compiled` が返った場合は `lastLiveCogen` / WAT / LIR / `.wasm`/`.wat` ダウンロードリンクも自動同期。
   - `site/styles.css`: `#pg-compile-notice` フレックス行・アクションボタンのライト/ダーク両テーマスタイルを追加。
3. **Step 3: 部分評価・定数畳み込みデモ用スニペット追加（`site/playground.js`）**
   - `mini_rules` のスニペット一覧（日英双方）へ以下 2 件を追加：
     - `mr-constfold`: 全 4 フィールド消去・0 引数定数畳み込みルール（例: `(100 > 50) ? 0 : 1`）。
     - `mr-custom-sla`: `port` / `is_external` を消去し `(status, latency)` 2 引数へ特化される SLA ルール（例: `(status >= 500 || latency > 150) ? 2 : 0`）。
   - 既存 `mini_rules.wasm` は初回即時描画用の高速キャッシュアセットとして維持（`manifest.json` 整合チェックも維持）。
4. **Step 4: Phase B（任意 `.peg` 文法＋インタプリタ特化）設計メモの明文化**
   - 本 Issue 完了時のコメントまたは後続 Issue にて、任意 `.peg` 文法＋ゲストインタプリタ特化に必要な要素（PEG コンパイラの `proteus-compiler.wasm` 編入可否と `< 10 MiB` 予算、CWE-400 パース深さ・バックトラック・Fuel 制限、別 Issue 分離）を整理。
5. **Step 5: E2E テスト拡充・全品質ゲート検証**
   - `tests/backend/test_playground_site_e2e.sh` に以下を追加：
     - 新規 DOM ID（`pg-bench-spec-size-name`, `pg-bench-spec-time-name`, `pg-compile-notice-text`, `pg-compile-copy-res-btn`, `pg-compile-bench-btn`）パリティ検証。
     - `mr-constfold`（`fields = []`, 0 引数特化）および `mr-custom-sla`（`fields = ["status", "latency"]`, 2 引数特化）の `proteus-compiler.wasm` `#!mode=cogen` ライブ生成・`WebAssembly.validate`・実行結果一致検証。
   - `make test_playground_site_e2e`、`make test_proteus_compiler_wasm_e2e`、`make test_proteus_vm_wasm_e2e`、`python3 scripts/verify_pages_site.py`、`make verify_zero_gauche lint_sexpr test_lint_sexpr`、`make check_scheme_no_diff` を実行して 100% PASS を確認。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Rule DSL（`mini_rules`）モードでライブ生成した `live-cogen.wasm` が、ルール未変更時の再実行（「実行」ボタン・入力値変更）で `rules_eval.wasm` へフォールバックせず直接再利用されること
- [x] 編集済ルールで「速度比較」を実行した際、未コンパイルでも自動的に `#!mode=cogen` が走って `live-cogen.wasm` vs `rules_eval.wasm` が比較され、バー表示名・WAT・LIR・残余 Scheme・ダウンロードリンクが同期されること
- [x] `#pg-compile-notice` にサイズ・コンパイル時間・残存／消去フィールド・残余 Scheme コピー・速度比較ジャンプ導線が表示され、XSS 安全（`textContent` のみ・`innerHTML` ゼロ・インライン `style=` ゼロ）であること
- [x] `mr-constfold`（0 引数定数畳み込み）および `mr-custom-sla`（2 引数部分評価）が日英 UI パリティ付きで動作し、`test_playground_site_e2e.sh` のライブ `#!mode=cogen` E2E 検証で PASS すること
- [x] `make test_playground_site_e2e`、`make test_proteus_compiler_wasm_e2e`、`make test_proteus_vm_wasm_e2e`、`python3 scripts/verify_pages_site.py`、`make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff` が 100% PASS すること
- [x] Phase B（任意 `.peg` 文法＋インタプリタ特化）の境界条件・制約が整理されていること

---

## 7. 完了記録 / Completion Notes

### 検証結果（2026-12-25）
- `site/styles.css` 括弧パリティ: `383 == 383` PASS
- `make test_playground_site_e2e`: **PASS**（4/4 グループ、セキュリティ負例 11/11、DOM ID パリティ `193/193`、SW 単体テスト、`mr-constfold` `fields=""` 0 引数 `0n` ＆ `mr-custom-sla` `fields="status latency"` 2 引数 `2n/2n/0n` ＆ 4-import ホワイトリスト検査、I18N tips `22/22`、HTTP 200 × 20）
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML / 5 JS / 11 必須アセット、Zero-`innerHTML`、Zero-inline-`style=`）
- `make test_proteus_compiler_wasm_e2e`: **PASS**（9/9 グループ、`9,128,265 B` / `8.71 MiB < 10 MiB`、4 imports）
- `make test_proteus_vm_wasm_e2e`: **PASS**（10/10 グループ、`7,536,536 B`、4 imports）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr check_scheme_no_diff`: **PASS**（`662` ファイル balanced、`27/27` lint テスト、`0 diff lines`）

### Phase B（任意 `.peg` 文法＋ゲストインタプリタ特化）設計境界メモ
本 Issue（Phase A）は組み込み Rule DSL（`mini_rules`）に対するブラウザ内ライブ Direct Cogen の体験完成をスコープとし、任意ユーザー `.peg` 文法＋ゲストインタプリタのブラウザ内特化は以下の制約から別 Issue として分離する：
- **バイナリサイズ予算**: 現行 `proteus-compiler.wasm` は `9,128,265 B (8.71 MiB)` で `< 10 MiB` 予算まで残り約 `1.29 MiB`。PEG コンパイラジェネレータ全体（`src/peg/`）を常時編入すると上限を超過しやすいため、遅延ロード専用 Wasm モジュール（例: `proteus-cogen-peg.wasm`）への分離が妥当。
- **CWE-400 防御（DoS / 指数バックトラック）**: 任意 `.peg` 文法の実行・特化時は、入力文法サイズ上限・パース深さ上限・メモ化テーブル／バックトラックステップ上限・Fuel 打ち切りを Worker 境界および Wasm 実行器双方で強制する必要がある。
- **CWE-20 検証**: ユーザー定義アクションコードの生成物は既存と同じ `WebAssembly.validate` + 4-import ホワイトリスト（`env.proteus_host_{write,read,clock_ns,io}`）で厳格検査し、ホスト権限昇格を遮断する。
