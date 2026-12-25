---
ID: 1247
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-25
---

# [BUG/SEC] Browser Playground の各モード・サンプルにおける実行/生成エラーの修正 (ID: 1247)

## 1. 概要 / Summary
Browser Playground（[site/playground.html](../../../../site/playground.html)）の 5 モード（`scheme`, `mini_rules`, `discount`, `net`, `c99`）・全 33 サンプル・全アクション（実行 / Wasm 生成 / ASM & C コード生成プレビュー / 速度比較 / ライブ HTTP プレビュー）を体系的に検証したところ、6 系統の不具合が判明した。これらを根本原因から修正し、回帰 E2E テストを追加する。

### 再現手順 / Steps to Reproduce
1. 初回ロードまたは `無限ループ (Timeout)` サンプル実行後に `竹内関数 (GC)` や `TCP / HTTP サーバ`・`C99` を実行すると、Wasm アセットダウンロード/コンパイル中にタイムアウトが発生して Worker が再起動される。
2. `C99 コンパイラ` モードで `ASM / C` タブを開き、`aarch64` ターゲットを選択して `Hello + fib(10)`・`構造体・malloc・qsort`・`浮動小数点 (<math.h>)` を生成するとエラーになる。
3. `TCP / HTTP サーバ` / `C99` モードでメニュー `実行 -> Wasm 生成` または `Ctrl+Shift+Enter` を実行すると `Live compilation is not supported for preset` エラーになる。
4. `Scheme` モードの `JSON・正規表現 (VM)`・`SRFI データ・書式・乱数 (VM)` で `Wasm 生成` を実行すると `wasm-linker: unresolved function symbol` エラーになる。
5. `TCP / HTTP サーバ` モードで `TCP Echo Server` / `HTTP 400 Test` 実行後にモード切替・リセットを行うとフォーム値が残留する。また `analyzeParens()` / シンタックスハイライトが `net`（Scheme）と `c99` を Rule DSL として誤判定し、括弧エラーを誤表示する。さらに Service Worker ライブプレビューで初期化競合および 3 秒タイムアウト（504）が発生する。
6. `C / JS` タブのホストコード例（`net` / `c99`）、`LIR` タブの未設定時、`clearLiveCogenState()` 時のベンチ結果残留、ツアー Step 3 / `速度比較` ボタンの二重実行がある。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / Node.js v18.19.1 / Browser Playground (`site/`)
- Files: `site/playground.js`, `site/playground-worker.js`, `site/playground-sw.js`, `src/backends/aarch64/150_backend_aarch64.scm`, `src/driver/wasm_codegen_preview_main.scm`, `src/driver/wasm_compiler_main.scm`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)
- [ ] [wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm)
- [ ] [wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)
- [ ] [playground-worker.js](../../../../site/playground-worker.js)
- [ ] [playground-sw.js](../../../../site/playground-sw.js)
- [ ] [playground.js](../../../../site/playground.js)
- [ ] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [ ] `site/playground-assets/` (再ビルド済み Wasm 成果物・`manifest.json`)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **2 フェーズタイムアウト欠如と `loop-timeout` 値残留**:
   - `runCurrent()` / `compileCurrent()` / `runCodegenPreview()` が Wasm アセット（4.4–9.2 MB）のダウンロード・コンパイル開始時点から実行用タイムアウト（既定 2,000 ms 等）を計測していたため、コールドロード中に Worker が強制終了され `moduleCache` が破棄されていた。
   - `applySnippet("loop-timeout")` が `timeoutInput.value = "1000"` に変更したまま復元しないため、以降のサンプル実行が 1,000 ms で中断されていた。
2. **AArch64 バックエンドの C99 `c-tu` 未対応**:
   - `%jump-cond` が `cond-op` のシンボルを文字列化せずに `string=?` で比較していたため `jg` / `jge` が失敗。
   - `%global-addr` と `%c-sp-adjust` が未実装。
   - `wasm_codegen_preview_main.scm` が AArch64 時に `'c-tu` を `'none` に変換しており、C99 用の `.rodata`/`.data`/`.bss` 出力経路がなかった。
3. **ライブコンパイル可否判定の漏れ**:
   - `syncMenuChecks()` / `setRunning()` / `compileCurrent()` が `preset.readOnlySource` のみを判定しており、`net` / `c99` モードでメニューとショートカットが有効なままだった。
4. **VM 専用ライブラリの AOT リンク時エラーメッセージ**:
   - `proteus-compiler.wasm` は 10 MiB サイズ上限のため `WASM_VM_PURE_LARGE_LIBS` を同梱していないが、事前チェックなしで `wasm-linker` の未解決シンボルエラーを返していた。
5. **`net` モードの状態残留・括弧解析誤判定・Service Worker 競合**:
   - `applyPresetDefaults()` が `net` の入力フォーム値をリセットしておらず、`buildNetRequests()` の `raw` モードフォールバックが `msg.input`（HTTP 用）を参照していた。
   - `analyzeParens()` / `renderSyntaxHighlight()` が `net` と `c99` を Rule DSL 扱いしていた。
   - `ensureNetServiceWorker()` が `navigator.serviceWorker.ready` を待たずに `swReady = true` にし、`swWorker`（2,800 ms）と SW（3,000 ms）のタイムアウトが `proteus-net-vm.wasm`（4.4 MB）初回ロードより短かった。
6. **インスペクタ・ベンチマーク UI 不整合**:
   - `buildJsHostSnippet()` が `net` / `c99` に `proteus-vm.wasm` の例を出力していた。`loadPresetPreviews()` が `residual`/`lir` 未定義時に `fetchFullText(undefined)` を呼んでいた。`clearLiveCogenState()` が `lastBenchResult` をクリアしていなかった。ツアー Step 3 と `compileBenchBtn` が `runTowerBenchmark()` を二重実行していた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `net` / `c99` では `Wasm 生成` を使わず `実行` を使用し、C99 の `ASM / C` プレビューでは `x86-64` または `c` を選択する。VM 専用ライブラリを使う Scheme サンプルは `実行`（VM モード）のみ使用する。
* **恒久対策 (Permanent Fix)**: 上記 6 系統すべてをソース側（AArch64 バックエンド、Wasm ドライバ、`playground-worker.js`、`playground-sw.js`、`playground.js`）で修正し、全 33 サンプル・ライブコンパイル・C99 3 ターゲットコード生成の自動回帰テストを `tests/backend/test_playground_site_e2e.sh` に追加する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1247-fix-playground-modes-and-samples-execution-errors`

1. `src/backends/aarch64/150_backend_aarch64.scm` に `*arm-c-tu-mode*`、`%jump-cond` シンボル正規化、`%global-addr`、`%c-sp-adjust`、および `(eq? gc-mode 'c-tu)` 専用の `.rodata`/`.data`/`.bss` 出力経路を追加（Scheme 出力は完全不変）。
2. `src/driver/wasm_codegen_preview_main.scm` で AArch64 時に `gc-mode`（`c-tu`）をそのまま渡す。
3. `src/driver/wasm_compiler_main.scm` に `%wc-check-vm-only-imports!` を追加し、VM 専用ライブラリをインポートするコードに明快な診断メッセージを返す。
4. `site/playground-worker.js` で進捗通知（`"running"` 遷移）・`raw` TCP フォールバック修正・`isRawOverride` 返却を行う。
5. `site/playground-sw.js` の `RPC_TIMEOUT_MS` を `15000` に延長し、`playground.html` クライアントを優先する。
6. `site/playground.js` で `isLiveCompileSupported()`、2 フェーズタイムアウト＆`loop-timeout` 復元、`net` フォーム初期化・SW 待機・`net-http-bad` プレビュー抑止、`analyzeParens()`/`renderSyntaxHighlight()` の `net`/`c99` 対応、インスペクタ/ベンチ/ツアー整合修正を行う。
7. コンパイラと Playground Wasm アセットを再ビルドし、`tests/backend/test_playground_site_e2e.sh` を拡張して全品質ゲートを通す。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 全 33 サンプルが Node.js Wasm 実行検証で期待どおり PASS（`loop-timeout` 除く 32/32 PASS、`c99-bounds-trap` / `c99-fuel-loop` は TRAP 検証）
- [x] `scheme` 全 14 サンプル（うち VM 専用 2 件は明快な VM 誘導エラー）および `mini_rules` 全 6 サンプルの `Wasm 生成` 検証 PASS（20/20）
- [x] `c99` 全 5 サンプル × 3 ターゲット（`x86-64` / `aarch64` / `c`）15/15 PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr check_scheme_no_diff test_r7rs_traceability` PASS（`lint_sexpr` 669 files, `test_lint_sexpr` 27/27, `check_scheme_no_diff` 0 diff）
- [x] `./bootstrap.sh` 3 段階ブートストラップ不動点一致（`stage2-modular == stage3-modular` SHA-256: `959e710f46ea20b660887650e21e7784bc48371f31ae079cdd5a82a397e0886f`, `10,934,728 B`）
- [x] `python3 scripts/verify_pages_site.py` & `python3 scripts/verify_public_claims.py --check` PASS
- [x] `bash tests/backend/test_playground_site_e2e.sh` & `bash tests/backend/test_playground_r7rs_wasm.sh` & `make test_proteus_codegen_preview_wasm_e2e test_proteus_cc_wasm_e2e test_proteus_compiler_wasm_e2e` PASS
