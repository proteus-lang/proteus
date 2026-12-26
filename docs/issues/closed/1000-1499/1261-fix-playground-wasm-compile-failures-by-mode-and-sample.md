---
ID: 1261
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [BUG/SEC] Playground の「Wasm 生成」がモード・サンプルによって失敗する不具合の修正 (ID: 1261)

## 1. 概要 / Summary
Browser Playground の「Wasm 生成」（`#pg-compile` / `#pg-mi-compile` → `proteus-compiler.wasm`）を全モード・全サンプルで実測検証した結果、以下の複数パターンの失敗・不整合を確認した:

1. **`scheme` モードの無限ループサンプル（`loop-fuel` / `loop-timeout`）で 30 秒タイムアウト失敗**:
   - `proteus-compiler.wasm` 自体は `(let loop ((i 0)) (loop (+ i 1)))` から `5,683 B` の有効な Wasm32 バイナリを生成するものの、`site/playground-worker.js` の `compileAndRun` が生成直後に Fuel 計測なしの `userInst.exports.scheme_entry()` をそのまま実行してしまい、`Compilation terminated after 30000 ms.` で Worker が強制終了して失敗する（生成済み Wasm / WAT / LIR も返却されない）。
2. **`scheme` モードの VM 専用ライブラリサンプル（`vm-json-regex` / `vm-srfi-pure`）で失敗**:
   - `JSON・正規表現 (VM)`（`(scheme json)` / `(scheme regex)` / `(scheme charset)`）および `SRFI データ・書式・乱数 (VM)`（`(scheme flexvector)` / `(srfi 159)` / `(srfi 160 f64)` / `(srfi 27)`）を選択中も「Wasm 生成」ボタンが有効のまま押下可能であり、実行すると毎回 `Error: Wasm32 AOT does not bundle VM-only library; run in Playground VM mode (proteus-vm.wasm)` で失敗する。
3. **`proteus-compiler.wasm` の未バンドル SRFI / R7RS-large ライブラリの事前検知漏れによる生リンクエラー**:
   - `(srfi 111)`（`box` / `unbox`）・`(srfi 128)`（`comparator`）・`(srfi 132)`（`list-sort`）等が `src/driver/wasm_compiler_main.scm` の `%wc-vm-only-lib?` に含まれておらず、`Error: wasm-linker: unresolved function symbol: "proteus_fn_..."` として生リンクエラーで失敗する。
4. **非対応モード（`c99` / `net` / `discount`）における UI 同期漏れおよびモード別挙動の不統一**:
   - `site/playground.js` の `applyPresetDefaults`（L3677–3681）は `compileBtn` のみ `hidden` / `disabled` を更新しており、メニュー項目 `miCompile`（`#pg-mi-compile`）の即時同期が漏れている（`setRunning` 経由依存）。

### 補足（正常確認済み / 関連 Issue）
- `scheme` モード 10 サンプル（`add`, `fib`, `closure`, `hof`, `qsort`, `tak`, `macro`, `library`, `tower`, `guard`）および `mini_rules` モード全 6 サンプル（`mr-alert`, `mr-drop`, `mr-allow`, `mr-constfold`, `mr-custom-sla`, `mr-live`）はコンパイル＆実行ともに PASS 確認済み。
- `lambda` 内の `(set! ...)` による `proteus_gvar_set_excl` リンクエラーは [Issue #1255](1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md) で解消済み。

### 再現手順 / Steps to Reproduce
1. `scheme` モードで `無限ループ (Fuel)` または `無限ループ (Timeout)` を選択し、「Wasm 生成」を押下する → 30 秒タイムアウトで `Compilation terminated after 30000 ms.` となり失敗する。
2. `scheme` モードで `JSON・正規表現 (VM)` または `SRFI データ・書式・乱数 (VM)` を選択し、「Wasm 生成」を押下する → `Error: Wasm32 AOT does not bundle VM-only library; run in Playground VM mode (proteus-vm.wasm)` で失敗する。
3. `scheme` モードで `(import (scheme base) (srfi 132)) (list-sort < (list 3 1 2))` を入力し、「Wasm 生成」を押下する → `Error: wasm-linker: unresolved function symbol: "proteus_fn_list_sort"` で失敗する（`(srfi 111)`・`(srfi 128)` も同様）。
4. `scheme` / `mini_rules` から非対応モード（`c99` / `net` / `discount`）へ切り替えた際の `#pg-mi-compile`（メニュー項目「Wasm 生成」）の表示・活性状態を確認する。

### 再現環境 / Environment
- OS / Env: Browser Playground (`site/playground.html`, `site/playground.js`, `site/playground-worker.js`) / Node.js (`examples/export/wasm/proteus-wasm-host.js`)
- Assets: `site/playground-assets/proteus-compiler.wasm`
- Related Issues:
  - [1247-fix-playground-modes-and-samples-execution-errors.md](1247-fix-playground-modes-and-samples-execution-errors.md)
  - [1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md](1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)（`%wc-vm-only-lib?` の部分ブラックリストから `%wc-bundled-aot-lib?` 厳格ホワイトリスト + 同一ソース内 `define-library` 収集へ刷新）
- [x] [playground-worker.js](../../../../site/playground-worker.js)（`compileAndRun` の 2 フェーズ化: コンパイル検証直後の `compile-ready` 送信 + 実行エラー時の `compiledOk: true` 保持）
- [x] [playground.js](../../../../site/playground.js)（`detectUnbundledAotImport`・`syncCompileAvailability` SSOT、`applyPresetDefaults` / `applySnippet` / `sourceArea` 入力 / `setRunning` / `applyLang` での `#pg-compile` & `#pg-mi-compile` 同期、`compile-ready` ハンドラ + `execTimeoutMs` 分離タイマー + `compiledOk` 成果物保持、Tour Step 5 確認）
- [x] [playground.html](../../../../site/playground.html)（`#pg-compile`, `#pg-mi-compile`, `#pg-tour-s5` 整合確認）
- [x] [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（`proteus-compiler.wasm` 再ビルド & `site/playground-assets/` 同期）
- [x] [test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)（ホワイトリスト事前診断・未バンドル SRFI 負例・同一ソース `define-library` 正例）
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（2 フェーズ `compile-ready`・`loop-fuel` / `loop-timeout` 成果物保持・`vm-json-regex` / `vm-srfi-pure` ボタン非活性化 & `#pg-mi-compile` 同期テスト）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **`compileAndRun`（`site/playground-worker.js:516-710`）のコンパイル・実行不可分構造と 30 秒タイムアウト**:
   - `proteus-compiler.wasm` は `loop-fuel` / `loop-timeout` から約 60 ms で `5,683 B` の有効な Wasm32 バイナリを生成するが、メインスレッドへ結果を返す前に Fuel ガードなしの `userInst.exports.scheme_entry()` を同期実行してしまうため、30 秒後に `compileCurrent`（`site/playground.js:3826`）のタイマーが Worker を強制終了し、生成済みの Wasm / WAT / LIR / ダウンロードリンクごと破棄される。また、実行時エラー時（例: マルチショット `call/cc`）も `renderCompileResponse`（`site/playground.js:3108`）が `clearLiveCogenState()` を呼んでコンパイル成果物を失う。
2. **VM 専用サンプル選択時でも `#pg-compile` / `#pg-mi-compile` が活性のまま（`site/playground.js:864-866`）**:
   - `isLiveCompileSupported(preset)` がプリセット ID（`scheme` / `mini_rules`）のみを見ており、ソース内の VM 専用ライブラリ `import`（`vm-json-regex`, `vm-srfi-pure` 等）を判定していない。
3. **`%wc-vm-only-lib?`（`src/driver/wasm_compiler_main.scm:254-264`）の部分ブラックリスト漏れ**:
   - `WASM_STDLIB_SRCS`（`mk/sources.mk:49-54`）に含まれない `(srfi 111)`・`(srfi 128)`・`(srfi 132)`・`(scheme box)`・`(scheme comparator)`・`(scheme sort)`・`(scheme format)`・`(scheme hash-table)`・`(srfi 64)`・`(srfi 69)`・`(srfi 125)`・`(srfi 252)` 等がブラックリストから漏れており、事前診断されず `Error: wasm-linker: unresolved function symbol: "proteus_fn_..."` で失敗する。
4. **`applyPresetDefaults`（`site/playground.js:3677-3681`）の `#pg-mi-compile` 同期漏れ**:
   - プリセット切替時に `compileBtn` のみ `hidden` / `disabled` を更新しており、メニュー項目 `miCompile`（`#pg-mi-compile`）の即時同期が `setRunning` 呼び出しに依存している。

---

## 4. セキュリティ・脅威モデル分析と恒久対策 / Security Analysis & Permanent Fix
### セキュリティ要件と緩和策
- **CWE-20（Fail-Closed ホワイトリスト化）**:
  - `src/driver/wasm_compiler_main.scm` を部分ブラックリストから `WASM_STDLIB_SRCS` に整合した厳格ホワイトリスト（`%wc-bundled-aot-lib?`）＋同一ソース内 `define-library` 収集へ切り替え、未バンドルライブラリがリンカへ流入する経路を完全に遮断する。
- **CWE-400（生成 Wasm 無限ループによるブラウザ Worker 長時間占有防止）**:
  - コンパイル完了通知（`compile-ready`）受信時に 30 秒コンパイルタイマーをユーザー設定の実行タイムアウト（`[200, 10000]` ms、既定 `2000` ms / `loop-timeout` `1000` ms）へ切り替え、無限ループ AOT Wasm を短時間で確実に停止させる。
- **CSP / XSS 不変性（`verify_pages_site.py`）**:
  - 新規 UI 通知・ツールチップはすべて `.textContent` のみを使用し、`innerHTML`・インラインスタイル・`unsafe-eval` を一切追加しない。
- **Zero-CLS 維持**:
  - `scheme` モード内で VM 専用サンプルを選択した際は `#pg-compile` を非表示にせず `disabled` 化することで操作バーのレイアウトシフトを防止する。
- **Wasm バイナリ整合**:
  - 再ビルド後の `proteus-compiler.wasm` は `< 10 MiB`、`WebAssembly.validate` PASS、厳格な 4-import ホワイトリストを維持する。

### 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `vm-json-regex` / `vm-srfi-pure` / 無限ループサンプルは通常の「実行」（`proteus-vm.wasm`）を使用する。
* **恒久対策 (Permanent Fix)**: 下記 §5 の Step 1〜Step 4（`%wc-bundled-aot-lib?` ホワイトリスト刷新、`compileAndRun` 2 フェーズ化、`syncCompileAvailability` SSOT＋実行タイムアウト分離・`compiledOk` 成果物保持）を実装する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1261-fix-playground-wasm-compile-failures`

1. **Step 1: `src/driver/wasm_compiler_main.scm` のインポート検査をホワイトリスト化（Fail-Closed）**
   - ソース内の `(define-library <lib-name> ...)` を収集する `%wc-collect-defined-libs` を追加する。
   - `%wc-vm-only-lib?` を `%wc-bundled-aot-lib?`（`WASM_STDLIB_SRCS` と `010_library.scm` のインメモリ解決対象を実測確認した厳格ホワイトリスト: `(scheme base)`, `(scheme write)`, `(scheme read)`, `(scheme char)`, `(scheme cxr)`, `(scheme inexact)`, `(scheme complex)`, `(scheme lazy)`, `(scheme case-lambda)`, `(scheme file)`, `(scheme process-context)`, `(scheme time)`, `(scheme r5rs)`, `(scheme list)`, `(scheme bitwise)`, `(scheme bytevector)`, `(srfi 1)`, `(srfi 8)`, `(srfi 9)`, `(srfi 26)`, `(srfi 88)`, `(srfi 89)`, `(srfi 145)`, `(srfi 151)`）へ置き換える（実装時に各ライブラリを `proteus-compiler.wasm` で実測し、未バンドルのものは除外して精度を保証）。
   - `%wc-check-vm-only-imports!` は、同一ソース内で `define-library` 定義済みでも `%wc-bundled-aot-lib?` でもないすべての `import`（`only` / `except` / `prefix` / `rename` ラッパ展開後）を `"Wasm32 AOT does not bundle VM-only library; run in Playground VM mode (proteus-vm.wasm)"` で Fail-Closed 拒否する（既存 `test_playground_site_e2e.sh:934` 契約を維持）。
   - `make lint_sexpr` / `make verify_zero_gauche` / `make verify_wasm_stubs_parity` 準拠を確認する。
2. **Step 2: `site/playground-worker.js` の `compileAndRun` 2 フェーズ化（`compile-ready` 送信＋実行エラー時 `compiledOk: true`）**
   - `compileAndRun` で `proteus-compiler.wasm` 成功・`WebAssembly.validate`・`verifyLiveImports` 完了直後（`scheme_entry()` / `mini_rules_eval_rule()` 実行前）に、`self.postMessage({ id: msg.id, type: "compile-ready", mode, compileMs, wasmBytes, wasmBase64, wat, lir, residual, fields, imports, exports })` を送信する。
   - Phase 2 の実行時例外を捕捉し、`{ ...compilePayload, ok: false, compiledOk: true, runMs, elapsedMs: round2(compileMs + runMs), stdout, stderr, result: "", error: errMsg }` として返却することで、コンパイル成功成果物を維持したまま実行時エラー（例: マルチショット `call/cc` の明示診断）を通知できるようにする。
3. **Step 3: `site/playground.js` の UI 同期 SSOT・2 フェーズ受信・実行タイムアウト分離**
   - `detectUnbundledAotImport(source)` を追加（`;` コメント・文字列リテラルを除外し、インファイル `define-library` 定義名と Step 1 と同一のホワイトリストで未対応 `import` を検出）。
   - `syncCompileAvailability()` SSOT を導入し、`applyPresetDefaults`・`applySnippet`・`sourceArea` `input` イベント・`setRunning`・`applyLang` から統一呼び出しする:
     - 非対応モード（`c99`, `net`, `discount`）: `compileBtn` と `miCompile` の双方を即座に `hidden = true`, `disabled = true`。
     - `scheme` モードで `detectUnbundledAotImport(sourceArea.value)` がヒット（`vm-json-regex`, `vm-srfi-pure`, 手動入力の `(srfi 132)` 等）: `compileBtn` は `hidden = false`（zero-CLS）・`disabled = true`、`miCompile` は `disabled = true`、ツールチップで VM 専用ライブラリのため「実行 (VM)」を使うよう日英案内。
     - `compileCurrent()` 冒頭でも `detectUnbundledAotImport` を Fail-Closed ガードし、該当時は 9.2 MB のコンパイラロードを行わずに明確な案内と「VM で実行」ボタンを表示。
   - Worker 受信ハンドラで `msg.type === "compile-ready"` を処理:
     - 即座に `syncLiveCompileArtifacts(msg, preset, sourceArea.value)` を実行して WAT / LIR / Info / `.wasm`・`.wat` ダウンロードを有効化。
     - 30 秒コンパイルタイマーをクリアし、`execTimeoutMs = Math.min(10000, Math.max(200, parseInt(timeoutInput.value, 10) || 2000))` の実行タイマーへ切り替え。タイムアウト時は Worker を安全再起動した上で **コンパイル済み成果物（Wasm / WAT / LIR / DL）を保持したまま**、「Wasm 生成は完了したが自動実行は `${execTimeoutMs} ms` で停止した」旨の日英メッセージと「VM で実行」ボタンを表示する。
   - `renderCompileResponse` で `msg.compiledOk && !msg.ok` のときは `clearLiveCogenState()` を呼ばず `syncLiveCompileArtifacts` を維持し、エラー内容と「VM で実行」ボタンを表示する。
   - Tour Step 5（`#pg-tour-s5`）が非対応モードや VM 専用スニペット選択中から押されても確実に動作するよう、対象プリセット／スニペットへ切り替えてから `compileCurrent()` を呼ぶことを確認・補強する。
4. **Step 4: Wasm 成果物・Playground アセット再ビルド**
   - `make -j4 wasm-compiler` および `bash scripts/build_playground_assets.sh` を実行し、`site/playground-assets/proteus-compiler.wasm`・`manifest.json` を同期する。
5. **Step 5: 回帰テスト拡充**
   - `tests/backend/test_proteus_compiler_wasm_e2e.sh`: `(srfi 111)`・`(srfi 128)`・`(srfi 132)`・`(scheme hash-table)` が生リンクエラーではなく `"Wasm32 AOT does not bundle VM-only library"` で Fail-Closed 拒否されること、同一ソース内 `(define-library (my-mod) ...)` およびホワイトリスト内ライブラリが正常コンパイルされることを検証する。
   - `tests/backend/test_playground_site_e2e.sh`:
     - `site/playground.js` の `syncCompileAvailability`・`detectUnbundledAotImport`・`compile-ready`・`compiledOk` 契約、および `applyPresetDefaults` が `miCompile` を同期していることを検証する。
     - `loop-fuel` / `loop-timeout` が `proteus-compiler.wasm` で有効な Wasm32 を生成し、`playground-worker.js` が `compile-ready` を実行前に送信する構造を検証する。
     - `node --check` 構文チェック、CSS / DOM ID パリティ、`verify_pages_site.py`（CSP・`innerHTML` 禁止・インラインスタイル禁止）を通過させる。
6. **Step 6: 品質ゲート一括検証**
   - §6 の全テスト・静的ゲートを実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `scheme` モードで `loop-fuel` / `loop-timeout` に対して「Wasm 生成」を実行しても 30 秒タイムアウトで全体失敗せず、コンパイル完了直後に Wasm / WAT / LIR / ダウンロードが確定し、生成 Wasm の自動実行のみ設定タイムアウト（1〜2 秒）で安全停止すること
- [x] `scheme` モードで `vm-json-regex`・`vm-srfi-pure` 選択時（または `(import (srfi 132))` 等の VM 専用ライブラリ記述時）に `#pg-compile` / `#pg-mi-compile` が非活性化・日英ツールチップ案内され、誤押下による失敗が発生しないこと（レイアウトシフトなし）
- [x] `proteus-compiler.wasm` が `(srfi 111)`・`(srfi 128)`・`(srfi 132)`・`(scheme box)`・`(scheme comparator)`・`(scheme sort)` 等の未バンドルライブラリすべてを生リンクエラーにせず `"Wasm32 AOT does not bundle VM-only library"` で Fail-Closed 拒否し、ホワイトリスト内標準ライブラリおよび同一ソース内 `define-library` は正常コンパイルできること
- [x] `c99` / `net` / `discount` モード切替時に `#pg-compile` と `#pg-mi-compile` の双方が即座に非表示・非活性同期されること
- [x] 実行時エラー（例: マルチショット `call/cc`）発生時も `compiledOk: true` によりコンパイル済み Wasm / WAT / LIR / ダウンロードリンクが破棄されず保持されること
- [x] 以下のテスト・品質ゲートがすべて PASS すること:
  - `make test_proteus_compiler_wasm_e2e`
  - `make test_playground_r7rs_wasm`
  - `make test_playground_site_e2e`
  - `python3 scripts/verify_pages_site.py`
  - `python3 scripts/verify_public_claims.py --check`
  - `make verify_zero_gauche` / `make lint_sexpr` / `make test_lint_sexpr` / `make test_r7rs_traceability` / `make verify_wasm_stubs_parity` / `make check_scheme_no_diff`

---

## 7. 検証実績 / Verification Results
- **成果物サイズ・ハッシュ**:
  - `site/playground-assets/proteus-compiler.wasm`: `9,236,540 B` (`8.81 MiB < 10 MiB`, 4 imports, `WebAssembly.validate` OK)
  - `site/playground-assets/proteus-vm.wasm`: `7,757,427 B` (`< 8 MiB`, 4 imports)
  - `site/playground-assets/proteus-net-vm.wasm`: `4,470,044 B` (4 imports)
  - `site/playground-assets/proteus-cc.wasm`: `5,786,729 B` (4 imports)
- **テスト・品質ゲート結果**:
  - `make test_proteus_compiler_wasm_e2e`: **12/12 グループ PASS**（Group 12: 未バンドル 8 ケース Fail-Closed 拒否・生リンクエラー 0、バンドル済み＆同一ソース `define-library` 6 ケース OK）
  - `make test_playground_r7rs_wasm`: **VM 20 セクション（`991 passed, 19 known non-blocking diffs, 0 Wasm traps`）＋ Compiler 13 プローブ PASS**
  - `make test_playground_site_e2e`: **4/4 グループ PASS**（DOM `207/207`, CSS `394==394`, `#1247` 32/32 + 20/20 + 15/15, `#1248`, `#1249`, `#1261` `detectUnbundledAotImport` 10 ケース + `compile-ready`/`compiledOk`/`syncCompileAvailability`, HTTP 200×23）
  - `python3 scripts/verify_pages_site.py`（CSP / `innerHTML` / インラインスタイル負例 12/12）/ `python3 scripts/verify_public_claims.py --check`: **PASS**
  - `make verify_zero_gauche` / `make lint_sexpr` (`671`) / `make test_lint_sexpr` (`27`) / `make test_r7rs_traceability` / `make verify_wasm_stubs_parity` / `make check_scheme_no_diff` (`0 diff`): **ALL PASS**
