---
ID: 1195
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
ブランチ: feat/1195-build-proteus-compiler-wasm-and-enable-live-playground-compile
---

# [FEAT/ENH] Wasm 化 Stage 3: 本物の `proteus-compiler.wasm`（`--target=wasm-via-c`）ビルド ＆ Playground リアルタイム Wasm32 / Direct Cogen コンパイル統合 (ID: 1195)

## 1. 概要 / Summary

[Issue #1193](1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md) / [Issue #1194](1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md) の基盤上に、**本物の Proteus Nanopass コンパイラ＋Direct Cogen** をスリム構成 `wasm-compiler` プロファイルとして `--target=wasm-js-via-c` でビルドし、Browser Playground の予約済み Web Worker 契約 `type: "compile"` を実体化した。

以下 6 要素をコード実査に基づく具体的な設計として実装・検証する。

1. **スリム `wasm-compiler` プロファイル ＆ `make wasm-compiler`**: `PROTEUS_KERNEL_LIBS`（16 本）＋軽量 `COMPILER_BASE`＋`FRONTEND_PASSES`＋`LIR_CORE_PASSES`＋`src/workbench/{frame,value_tagging,nan_boxing,cogen}.scm`＋`src/backends/common/wasm_linker.scm`＋`src/backends/wasm/170*.scm`＋軽量スタブ（`src/driver/wasm_compiler_stubs.scm`）＋軽量ドライバ（`src/driver/wasm_compiler_main.scm`）で構成する。重厚な Axiom ソルバ（`COMPILER_BASE_PROOF` ~9K 行）・x86-64/AArch64/C99 バックエンド（~22K 行）・C99 専用 MIR SSA/Peephole パス（~9K 行）・`INTERP_STD_EXTRA_LIBS` / `src/vm/` を除外して軽量化する。
2. **純粋インメモリコンパイル・プロトコル (`src/driver/wasm_compiler_main.scm`)**: 既存 `:wasm-js` 4 インポート（`proteus-wasm-host.js` 無変更）上で、stdin ヘッダ `#!mode=scheme`（Scheme → LIR → ネイティブ Wasm32 バイナリ + WAT + LIR プレビュー）および `#!mode=cogen`（`mini_rules` ルール文字列 → `cogen.scm` の `%cogen-host-parse-guest` / `%cogen-host-specialize` / `%cogen-emit-specialized-program` / `%cogen-emit-wasm-export-program` → 第 1 二村射影特化 `.wasm` + 残余 `.scm` + WAT + LIR）を処理し、`\x1f` 区切り（Base64 `.wasm` / WAT / LIR / residual / fields、エラー時は `\x1fError: ...`）で返す。
3. **Web Worker `type: "compile"` 実体化 (`site/playground-worker.js`)**: `proteus-compiler.wasm` を初回コンパイル時に遅延ロード＆キャッシュし、ブラウザ内で生成した `.wasm` を `WebAssembly.validate` 検証のうえ即時実行（Scheme 実行結果または `mini_rules_eval_rule` 判定・コンパイル時間・実行時間・サイズ・インポート・WAT/LIR/Residual・DL 用バイナリを返却）。さらに編集後ルールのライブ特化 `.wasm` 対 `rules_eval.wasm` の Tower Collapse ベンチマークにも対応する。
4. **Playground UI 統合 (`site/playground.{html,js}`, `site/styles.css`)**: ツールバーへ「Wasm へコンパイル / Compile → Wasm」ボタン（`#pg-compile`）を追加する。`scheme` プリセットではユーザー記述コードをその場で Wasm32 へコンパイル・実行し、WAT / LIR / Wasm Info タブと `WAT ↓` / `Wasm ↓` ダウンロード（安全な `Blob` URL・`URL.revokeObjectURL` 管理）をリアルタイム更新する。`mini_rules` プリセットではユーザー改変ルールに本物の Direct Cogen を走らせ、ライブ特化 Wasm 実行と Tower Collapse 比較を体感可能にする。
5. **アセットビルド ＆ Pages 検証統合 (`scripts/build_playground_assets.sh`, `scripts/verify_pages_site.py`, `.github/workflows/pages.yml`)**: `site/playground-assets/proteus-compiler.wasm` をビルド・配置し、`manifest.json` のトップレベル `compiler` オブジェクトへサイズ・インポートを登録、`verify_pages_site.py` の CWE-22 チェック対象と `pages.yml` の HTTP 200 スモーク対象へ追加する。
6. **専用 E2E テスト ＆ 回帰検証**: `make test_proteus_compiler_wasm_e2e`（7 グループ: Scheme→Wasm/WAT/LIR ライブコンパイル＆実行、`define-export` 0-import 出力、編集 `mini_rules` のライブ Direct Cogen 特化＆実行、定数畳み込み検証、構文エラー診断 `COGEN-PARSE-ERROR`、CWE-20/400 不正モード・過大入力拒否、4 インポートホワイトリスト）を新設し、`test_playground_site_e2e.sh` も拡張する。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・後続 Issue:
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)（Closed）
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](1189-build-browser-playground-for-proteus-lang-org-site.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1193 (Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張)](1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md)（Closed・前提）
  - [#1194 (Stage 2: 本物の `proteus-vm.wasm` ビルド ＆ Playground 統合)](1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)（Closed・前提）
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張)](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Closed・後続）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-20 (入力・プロファイル・モード検証)**:
  - `Makefile` の `PROTEUS_LIB_PROFILE` ホワイトリストを `minimal standard full wasm-minimal wasm-compiler` に限定し、未定義プロファイルは `$(error ...)` で拒否する。
  - `wasm_compiler_main.scm` は `#!mode=` を `scheme` / `cogen` のみ許可し、未知モードは Fail-Closed で拒否する。
  - `proteus-compiler.wasm` のインポートは `env.proteus_host_{write,read,clock_ns,io}` のみ（`wasm_linker.scm` ホワイトリスト強制）。
- **CWE-22 (ファイルシステム隔離・Pages 資産境界)**:
  - `proteus-compiler.wasm` はホスト FS へ一切アクセスせず純粋インメモリで動作する。
  - `scripts/verify_pages_site.py` で `manifest.compiler.wasm` のパスが `site/playground-assets/` 内に収まることを検証する。
- **CWE-400 (DoS / メモリ・出力・タイムアウト上限)**:
  - 入力ソースサイズ上限（`32 KiB`）、`cogen.scm` の再帰深度上限（`*cogen-max-recursion-depth*`）、Wasm コピー GC 線形メモリ上限（`128 MiB`）。
  - 出力プレビュー上限（`wat <= 256 KiB`、`lir <= 64 KiB`、`maxOutputBytes = 2 MiB`）。
  - Web Worker タイムアウト強制終了＆自動再生成、および `URL.revokeObjectURL` による Blob メモリリーク防止。
- **CWE-79 / 厳格 CSP**:
  - `verify_pages_site.py` 全項目（`script-src 'self' 'wasm-unsafe-eval'`, `worker-src 'self'`, `style-src 'self'`, `innerHTML`/`localStorage`/インライン `style`・イベントハンドラ全面禁止）を 100% 維持する。
- **自己ホスティング・非回帰制約**:
  - `verify_zero_gauche`・`lint_sexpr`・`test_lint_sexpr`・`test_r7rs_traceability`・`check_scheme_no_diff`（0 差分）・`./bootstrap.sh`（`stage2 == stage3`）・`test_r7rs_aot`/`test_r7rs_jit_cng`（923/923）・`test_proteus_vm_wasm_e2e`・`test_wasm_*` 全 PASS。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [Makefile](../../../../Makefile)
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [src/driver/wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm)（新規作成）
- [x] [src/driver/wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)（新規作成）
- [x] [src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)（`proteus_fn_gc_reclaim_if_over_excl` 重複定義ガード）
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [scripts/verify_pages_site.py](../../../../scripts/verify_pages_site.py)
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)
- [x] [site/playground.js](../../../../site/playground.js)
- [x] [site/playground.html](../../../../site/playground.html)
- [x] [site/styles.css](../../../../site/styles.css)
- [x] [site/playground-assets/manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [.github/workflows/pages.yml](../../../../.github/workflows/pages.yml)
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)（新規作成）

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1195-build-proteus-compiler-wasm-and-enable-live-playground-compile`

1. **`PROTEUS_LIB_PROFILE=wasm-compiler` ＆ `WASM_COMPILER_SRCS` 定義 (`Makefile`, `mk/sources.mk`, `mk/build.mk`)**
   - `Makefile`: `PROTEUS_LIB_PROFILE` ホワイトリストへ `wasm-compiler` を追加し、`.PHONY` へ `wasm-compiler` / `test_proteus_compiler_wasm_e2e` を追加する。
   - `mk/sources.mk`: `WASM_COMPILER_BASE_SRCS`（`helpers`, `diagnostic`, `primitives`, `nanopass_meta`, `nanopass`, `verifier`, `sast`, `dataflow`, `binding`, `scope`, `value_repr`, `calling_convention`, `sbi`, `frame`, `value_tagging`, `nan_boxing`, `cogen`, `pass_manager` — `COMPILER_BASE_PROOF` ~9K 行と `eval_in_language.scm` / `lir_semantics.scm` を除外可能な最小構成を検証して固定）および `WASM_COMPILER_SRCS`（`PROTEUS_KERNEL_LIBS` + `wasm_compiler_stubs.scm` + `WASM_COMPILER_BASE_SRCS` + `FRONTEND_PASSES` + `LIR_CORE_PASSES` + `wasm_linker.scm` + `src/backends/wasm/170{a,b,,c}_*.scm` + `wasm_compiler_main.scm`）を定義する。
   - `mk/build.mk`: `build/proteus_compiler_wasm_in.scm`（先頭に `(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints)` を付与）→ `./bin/proteus build --target=wasm-js-via-c -o build/proteus-compiler.wasm` の `wasm-compiler` ターゲットを追加する。

2. **軽量スタブ `src/driver/wasm_compiler_stubs.scm` 新設**
   - `lint_sexpr` 準拠で以下を提供し、Axiom ソルバ・x86-64/AArch64/C99 バックエンド・C99 専用 MIR SSA パスのリンク依存を完全に切断する:
     - 12 個の Axiom 証明スタブ（`reset-proof-state!`, `proof-scan-for-forged-seal!`, `proof-record-and-seal-form`, `proof-expand-define-total`, `proof-expand-define-theorem`, `proof-seal-inner`, `proof-valid-seal?`, `proof-report-forged-seal!`, `proof-seal-has-attr?`, `proof-record-scheme-bce!`, `self-sast-enabled?`, `sast-audit-lir-program`）。
     - `170_backend_wasm.scm` が参照するエクスポート補助（`c-export-specs`, `set-c-export-specs!`, `c-export-module-name`, `set-c-export-module-name!`, `%c-export-sanitize-ident`, `%c-export-resolve-fn-label`）。
     - `pass_manager.scm` が参照する未同梱 C99/SSA/Peephole パス（`132*`/`133*`）および未同梱 `eval-in-language` 参照の安全な恒等スタブ。

3. **純粋インメモリコンパイラ＆Direct Cogen ドライバ `src/driver/wasm_compiler_main.scm` 新設**
   - `lint_sexpr` 準拠で実装する:
     - stdin から `#!mode=<scheme|cogen>\n<source>` を読み込み、入力長上限 `32768 B` を検証する（CWE-20/400）。
     - 純粋 Scheme Base64 エンコーダ `%wc-bv->base64` と有界文字列切り詰め `%wc-truncate-str` を実装する。
     - `scheme` モード: ソースを `read` ループでパースし、`(define-export ...)` 抽出＋必要に応じ `:wasm-js` 最小 `display`/`newline` プレリュード注入 → `run-pass-pipeline`（`pass-synapse-inject-safepoints` 等無効化）→ `build-wasm32-module-bv-opts`（`define-export` のみなら `'standalone`、それ以外は `'wasm-js`）→ `wasm32-bv->wat-string`（`<= 256 KiB`）＆ LIR プレビュー（`<= 64 KiB`）を生成する。
     - `cogen` モード: `src/workbench/cogen.scm` の `%cogen-host-parse-guest` → `%cogen-host-specialize` → `%cogen-host-res->scm-val` → `%cogen-emit-specialized-program` / `%cogen-emit-wasm-export-program` をインメモリ実行し、構文エラー時は `COGEN-PARSE-ERROR`（行・列付き）を返却する。成功時は特化 `(define-export (eval-rule ...) -> i64 ...)` を `run-pass-pipeline` + `build-wasm32-module-bv-opts`（`'wasm-js`）+ `wasm32-bv->wat-string` でライブ Wasm32 バイナリへコンパイルする。
     - 正常時は `OK\n<wasmBase64>\x1f<wat>\x1f<lir>\x1f<residual>\x1f<fields>` を出力し `0` 返却、トップレベル `guard` 捕捉時は `\x1fError: <診断>` を出力し `-1` 返却する。

4. **ビルド・サイズ計測・単体スモーク (`make wasm-compiler`)**
   - `build/proteus-compiler.wasm` をビルドし、サイズ（上限 `< 10 MiB`、目標 3–6 MiB）・`WebAssembly.validate`・インポートホワイトリスト（`env.proteus_host_*` のみ）・Node.js 上でのライブ Scheme コンパイル＆実行・ライブ Direct Cogen コンパイル＆実行を確認する。

5. **Playground アセットビルダー ＆ Pages セキュリティ検証更新 (`scripts/build_playground_assets.sh`, `scripts/verify_pages_site.py`, `.github/workflows/pages.yml`)**
   - `scripts/build_playground_assets.sh`: `make wasm-compiler` を実行し `site/playground-assets/proteus-compiler.wasm` を配置、`manifest.json` に `"compiler": { "wasm": "playground-assets/proteus-compiler.wasm", "wasmBytes": ..., "imports": [...] }` を追加する。
   - `scripts/verify_pages_site.py`: `manifest.get("compiler")` が存在する場合、`compiler.wasm` の相対パス安全性（CWE-22）と非空実在性を検証する。
   - `.github/workflows/pages.yml`: HTTP 200 スモーク対象に `"/playground-assets/proteus-compiler.wasm"` を追加する。

6. **Web Worker `type: "compile"` 実体化 ＆ Playground UI 統合 (`site/playground-worker.js`, `site/playground.js`, `site/playground.html`, `site/styles.css`)**
   - `site/playground-worker.js`: 予約済み `msg.type === "compile"` を実体化する。`proteus-compiler.wasm` を初回実行時に遅延ロード＆キャッシュし、`scheme` / `cogen` モードでライブコンパイル → `WebAssembly.validate` → 生成 `.wasm` をその場で `WebAssembly.instantiate` ＆実行して結果・`compileMs`・`runMs`・`wasmBytes`・`imports`・`exports`・`wat`・`lir`・`residual`・`wasmBase64` を返却する。また `type: "benchmark"` で編集済みルール（`msg.compiledWasmBase64` またはライブ Cogen 生成バイナリ）対 `rules_eval.wasm` の Tower Collapse 比較にも対応する。
   - `site/playground.html` / `site/playground.js` / `site/styles.css`: ツールバーに `#pg-compile`（「Wasm へコンパイル / Compile → Wasm」、バイリンガル）を追加する。ライブコンパイル成功時に WAT / LIR・Residual / Wasm Info タブをユーザー自身の生成物で更新し、DL リンク（`WAT ↓` / `Wasm ↓`）を安全な `Blob` URL（前回の `URL.revokeObjectURL` 必須）へ切り替える。`mini_rules` でルール改変後もライブ Direct Cogen 特化 Wasm を実行・ベンチマーク可能にする。全 DOM ID 一致・CSP 厳守・禁止シンク 0 件を維持する。

7. **新規 E2E テスト `tests/backend/test_proteus_compiler_wasm_e2e.sh` ＆ `test_playground_site_e2e.sh` 拡張 (`mk/test_compiler.mk`)**
   - `make test_proteus_compiler_wasm_e2e`（7 グループ）を新設し、Node.js 上で以下を自動検証する:
     1. `WebAssembly.validate`・4 インポートホワイトリスト・`< 10 MiB` サイズ上限
     2. `#!mode=scheme`: `(+ 1 1)`・`fib(10)`・`display` をブラウザ内コンパイル → 生成 `.wasm` を `WebAssembly.validate`＋実行して `55` ＆ stdout 一致、WAT/LIR 非空検証
     3. `#!mode=scheme` (`define-export`): 0-import Wasm32 ライブラリをライブコンパイル → `imports.length === 0` かつエクスポート関数実行一致
     4. `#!mode=cogen`: ユーザー編集 `mini_rules` ルール（例: `(status == 200 && latency < 50) ? 0 : (is_external == 1) ? 1 : 2`）をライブ Direct Cogen → 生成 `.wasm`（`< 8 KiB`）を検証・実行し複数入力で判定一致＋residual `.scm` 確認
     5. `#!mode=cogen` 定数畳み込み（例: `(10 + 32) > 40 ? 2 : 0` が定数 `2` へ畳み込まれること）
     6. 構文エラー診断（不正 `mini_rules` で `COGEN-PARSE-ERROR`、不正 Scheme で `\x1fError:`、Wasm トラップなし）
     7. CWE-20/400 負例（未知 `#!mode=evil`・`> 32 KiB` 超過入力の Fail-Closed 拒否）
   - `tests/backend/test_playground_site_e2e.sh`: `manifest.compiler` 検証、`proteus-compiler.wasm` ライブコンパイルスモーク、`#pg-compile` DOM ID 一致、`verify_pages_site.py` の `compiler.wasm` CWE-22 負例、HTTP 200（`/playground-assets/proteus-compiler.wasm` 追加）を検証する。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] `PROTEUS_LIB_PROFILE=wasm-compiler` と `make wasm-compiler` で `build/proteus-compiler.wasm`（**`5,757,770 B` / 5.49 MiB**、`WebAssembly.validate` PASS、`imports=[env.proteus_host_write, env.proteus_host_read, env.proteus_host_clock_ns]`）が生成できること。
- [x] `proteus-compiler.wasm` が `#!mode=scheme` でユーザー Scheme をリアルタイムに `.wasm` / `.wat` / LIR へコンパイルし、生成 `.wasm` が Node.js / ブラウザで即実行できること（`(+ 1 1)=2` [15.79 ms, 2,314 B], `fib(10)=55` [8.21 ms, 3,042 B], `display="hi42\n"`, 0-import `define-export` `add2(19,23)=42` [2,780 B]）。
- [x] `proteus-compiler.wasm` が `#!mode=cogen` でユーザー編集 `mini_rules` ルールに本物の Direct Cogen（第 1 二村射影）を実行し、特化 `.wasm`（`3,717 B` / 定数畳み込み `3,055 B`）＋残余 `.scm`＋WAT をその場で生成・実行できること。
- [x] Browser Playground の `type: "compile"` Worker 契約と `#pg-compile` UI が稼働し、生成 `.wasm` / `.wat` のプレビュー更新・実行・ダウンロード（`Blob` URL＋`URL.revokeObjectURL`）、および編集後ルールの Tower Collapse 比較が行えること。
- [x] 既存の `proteus-vm.wasm`・0-import `--target=wasm-via-c`・ネイティブ `minimal`/`standard`/`full` プロファイルに回帰がないこと。

### 品質・セキュリティゲート
- [x] `make test_proteus_compiler_wasm_e2e` PASS（7/7 グループ）
- [x] `make test_playground_site_e2e` PASS（4/4 グループ、DOM ID `87/87`、負例 8 件、`compiler.wasm` CWE-22 負例、HTTP 200×17）
- [x] `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check` PASS
- [x] `make test_proteus_vm_wasm_e2e test_wasm_via_c_e2e test_wasm_via_c_runtime_e2e test_wasm_js_e2e test_wasm_native_e2e` PASS
- [x] `make test_r7rs_aot test_r7rs_jit_cng`（923/923 × 5 エンジン）＆ `make test_interp_profiles` PASS
- [x] `make check_scheme_no_diff`（0 差分）＆ `./bootstrap.sh`（`stage2-modular == stage3-modular`、SHA-256: `d57557d78e73e5b3dfc8065793068ff0cd71a2cf7154c3eedade2061c70f010b`）PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit` PASS

---

## 7. 実装メモ・実測結果 / Verification Notes

- **スリム `WASM_COMPILER_SRCS` の採用**: 融合パス版 `030_desugar.scm` の `fuse-rules`（31 picopass）が単一の 87,924 行 C 関数に展開され `clang -Os` が停滞したため、分離パス `026..029_desugar_*.scm`＋非融合 `%wc-desugar-all`（最大 6 反復固定点＋`set!` ボクシング）へ切替え、`pass_manager.scm`・`verifier`・`lir_verifier`・`sast`・`sbi`・`dataflow`・`015_dsl_expander`・`050..120` 最適化パス・`synapse/passes/*`・Axiom・他バックエンドを除外した。結果、`clang -Os` 含むフルビルドが **2m51s** で完了し、`build/proteus-compiler.wasm` は **`5,757,770 B`（5.49 MiB）**、`site/playground-assets/` 合計は **`9.8 MiB`** に収まった。
- **`ctfe-arithmetic-shift` 修正**: `wasm_compiler_stubs.scm` の仮スタブ（常に `0`）により `repr-encode-fixnum` が即値整数をすべて `0` 化していたため、`eval_in_language.scm` 相当のシフトループを実装して解消した。
- **重複シンボルガード**: `src/core/helpers.scm` 定義の `gc-reclaim-if-over!` と `160_backend_c.scm` のフォールバック定義の衝突をガードで解消した。
- **テスト結果**: `test_fast` / `test_verify_regression`（73/73 assertions）、`lint_sexpr`（540 ファイル）、`test_lint_sexpr`（27/27）、`test_r7rs_traceability`（168 `.sld` + 67 `.scm`）、`pre-commit` 全 PASS。
