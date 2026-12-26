---
ID: 1199
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-23
---

# [FEAT/ENH] Scheme / Direct Cogen → Wasm32 共通コンパイルパイプラインの抽出 ＆ `wasm_compiler_main.scm` の薄いプロトコル層化 (ID: 1199)

## 1. 概要 / Summary

Issue [#1198](1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md) の完了により、事前コンパイル済み `build/proteus_stdlib.wasm.o`（`1,950,585 B`）・純 Scheme Wasm リンカ `--gc-sections`・およびブラウザ向け `proteus-compiler.wasm`（`8.42 MiB`、Playground 全 10 非無限スニペット 1:1 パリティ、`hof` `433.79 ms`）が稼働している。

しかし現状、[driver.scm](../../../../src/driver/driver.scm)（CLI `--target=wasm-js` / `--cogen --emit-embedded-package`）、[cogen.scm](../../../../src/workbench/cogen.scm)（`cogen-prepare-embedded-package-data`）、および [wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)（435 行）の間で、以下のオーケストレーション処理が二重管理されている。

- Scheme → LIR → Wasm32 コンパイル入口（`%wc-compile-to-lir` / `%wc-compile-scheme!` / `driver.scm` の Wasm 構築分岐）
- 事前コンパイル済み `stdlib.wasm.o` のリンク判定（`%wc-obj-needs-extern-tu?` による不要な外部 stdlib デコード／リンク回避）
- マクロ専用プレリュード付与（`stdlib-filter-unshadowed-macros`）および数値タワー要求判定（`forms-need-numeric-tower?`）
- Direct Cogen ゲスト構文解析・特殊化 → 残余プログラム / Wasm32 輸出コンパイル（`%wc-compile-cogen!` vs `cogen-prepare-embedded-package-data` + `driver.scm` Step 3）

本 Issue では、これらの共通入口を純インメモリの単一モジュール `src/backends/wasm/170d_wasm_pipeline.scm`（SSOT）へ抽出し、CLI とブラウザの双方が同一のコンパイル・リンク経路を呼び出す構成へ統一する。これにより [wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm) はブラウザ専用の薄いプロトコル層（有界 `stdin`/`stdout`・`#!mode=` 解析・RFC 4648 Base64・stdlib キャッシュ thunk・WAT/LIR 有界プレビュー・`\x1f` フレーミング）のみを担う約 190〜230 行のコードに整理される。

> **スコープ境界**: 共通エクスポート ABI / ラベル生成および `set!` ボクシング変換の重複撤廃は [#1200](../../1200-extract-shared-export-abi-and-desugar-boxing-helpers.md)、`WASM_COMPILER_SRCS` 手動間引き・ダミースタブ群削減は [#1201](../../1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md) で扱う。本 Issue の `wasm-pipeline-slim-compile-to-lir` は `desugar-fn` フックを受け取る設計とし、`#1200` でシグネチャ変更なく差し替え可能にする。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・関連 Issue:
  - [#1195 (Stage 3: `proteus-compiler.wasm` ビルド ＆ Playground ライブコンパイル統合)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）
  - [#1197 (単一正本 `lib/core/` 定義単位 Tree-Shaker 統合 ＆ Playground パリティ)](1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md)（Closed）
  - [#1198 (事前コンパイル済み `stdlib.wasm.o` ＆ 純 Scheme Wasm リンカ `--gc-sections`)](1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md)（Closed・前提）
  - [#1200 (共通エクスポート ABI / ラベル生成・`set!` ボクシング変換の切り出し ＆ `wasm_compiler_stubs.scm` 重複実装の撤廃)](../../1200-extract-shared-export-abi-and-desugar-boxing-helpers.md)（関連・後続）
  - [#1201 (Wasm リンカ `--gc-sections` による `WASM_COMPILER_SRCS` 手動間引き・ダミースタブ群の削減／統合)](../../1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)（関連・後続）

---

## 3. セキュリティ要件・脅威モデル / Security & Threat Model

- **CWE-20 (入力・オプション検証)**:
  - `wasm_compiler_main.scm` での `#!mode=scheme|cogen` ホワイトリスト検証を維持し、未知モードを Fail-Closed で拒否する。
  - `170d_wasm_pipeline.scm` に渡す `opts`（`host-mode`: `'wasm-js|'standalone`、`gc-mode`: `'hybrid|'none`、`stdlib-mode`: `'obj|'source|'none`）を厳格に検証し、不正値はエラー終了する。
  - Direct Cogen ゲスト構文エラーは `(err line col msg)` / `COGEN-PARSE-ERROR` として Fail-Closed 伝播する。
  - CLI 側の入出力パスに対する `diagnostic-safe-output-path?`（CWE-22）検証をそのまま維持する。
- **CWE-125 / CWE-787 (バイナリ境界検査)**:
  - `wasm-obj-needs-extern-tu?` は `obj-bv` の Section 2（Import）走査時に、`total` 長・セクション長 `(+ sstart slen)`・`cnt`・モジュール名/インポート名長・インポート種別バイト・`limits` スキップ位置の全境界を検査し、不正 `.wasm.o` に対して範囲外読取りを起こさない（不正構造は Fail-Closed または `#t`/エラーで安全側に倒す）。
- **CWE-400 (リソース・サイズ上限)**:
  - ブラウザ入力 `<= 32 KiB`、WAT プレビュー `<= 256 KiB`、LIR プレビュー `<= 64 KiB`、`build/proteus-compiler.wasm < 10 MiB`、`site/playground-assets/ < 16 MiB` を維持する。
  - `(+ 1 1)` 等の自己完結プログラムにおける外部 `proteus_stdlib.wasm.o` スキップを維持し、出力 `< 16 KiB`・高速コンパイルを保証する。
- **ゼロホスト FS 契約 ＆ 自己ホスティング制約**:
  - `170d_wasm_pipeline.scm` は純インメモリモジュールとし、`open-input-file` / `open-output-file` / `sys-open` / `sbi-read-file-bytes` / `elf64-write-binary-file!` 等のホスト FS 呼び出しを禁止する。事前コンパイル済み `stdlib.wasm.o` およびマクロフォーム群はコールバック thunk（`stdlib-obj-thunk` / `macros-thunk`）で呼び出し元から注入する。
  - 変更・新設する全 Scheme ソースは `verify_zero_gauche`・`lint_sexpr`・`test_lint_sexpr`・`check_scheme_no_diff`（0 差分）・`./bootstrap.sh`（`stage2 == stage3` ビット完全一致）に準拠する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `src/backends/wasm/170d_wasm_pipeline.scm`（新規：純インメモリ共通コンパイルパイプライン）
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [src/driver/wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)
- [x] [src/workbench/cogen.scm](../../../../src/workbench/cogen.scm)
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] `tests/backend/test_wasm_pipeline_parity_e2e.sh`（新規：SSOT 静的契約・CLI vs Playground パリティ E2E）
- [x] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)
- [x] [tests/backend/test_wasm_linker_gc_sections_e2e.sh](../../../../tests/backend/test_wasm_linker_gc_sections_e2e.sh)

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1199-unify-wasm-compile-pipeline-and-slim-browser-driver`

1. **共通インメモリパイプラインモジュール新設（`src/backends/wasm/170d_wasm_pipeline.scm`）**
   - 自己ホスティング Scheme サブセット（2 引数 `+`/`*`、`car`/`cdr` 第一級回避）およびゼロホスト FS 契約で以下を実装する。
   - `wasm-pipeline-read-all-forms`: 文字列から全トップレベル S 式を読み込む共通リーダ。
   - `wasm-obj-needs-extern-tu?`: `obj-bv` の Section 2（Import）を境界検査付きで走査し、`__proteus_rt_*` / `__proteus_slow_*` / `proteus_fn_gc_reclaim_if_over_excl` 以外の外部インポートの有無を判定する。
   - `wasm-pipeline-prepare-scheme-forms`: `extract-define-export-forms`・モジュール名設定・`module-mode` 設定・`stdlib-filter-unshadowed-macros` によるマクロ専用プレリュード前置・`forms-need-numeric-tower?` 判定・`stdlib-mode`（`'obj` / `'source` / `'none`）分岐を一元処理する。
   - `wasm-pipeline-emit-scheme-bv`: `wasm-obj`/`wasm-js-obj` 出力、直接 `build-wasm32-module-bv-opts` 出力、または `build-wasm32-obj-bv-opts` ＋ 条件付き `(stdlib-obj-thunk)` ＋ `wasm-link-objects-bv` による `--gc-sections` リンク出力を一元処理する。
   - `wasm-pipeline-slim-compile-to-lir`: `desugar-libraries-and-imports` → `expand-macros-in-forms` → `rewrite-top-level` → `(desugar-fn ...)` → `scope-resolve-all` → `check-arity-all` → `anf-all` → `contify-all` → `closure-convert` → `generate-lir` → `lower-managed-dialect` を実行する（`desugar-fn` を引数フック化し、Issue `#1200` で `%wc-desugar-all` をそのまま差し替え可能にする）。
   - `wasm-pipeline-compile-scheme-forms`: インメモリ Scheme → LIR → Wasm32 一括実行 API。戻り値 `#(bv lir has-exports? host-mode)`。
   - `wasm-pipeline-specialize-guest-source` & `wasm-pipeline-compile-cogen-source`: Direct Cogen ゲストソースの構文解析・特殊化・残余/Wasm エクスポートソース生成および Wasm32 バイナリ化を一括実行する API。戻り値 `#(bv lir residual-src fields)`（構文エラー時は Fail-Closed）。

2. **ビルド配線・モジュールヘッダ更新（`mk/sources.mk`, `src/core/module_header.scm`, `mk/build.mk`）**
   - `mk/sources.mk` の `BACKEND_MULTI_TOOLS_PASSES` と `WASM_COMPILER_SRCS` 双方で `src/backends/wasm/170c_wasm_wat.scm` の直後に `src/backends/wasm/170d_wasm_pipeline.scm` を追加する。
   - `src/core/module_header.scm` に上記 7 公開関数をエクスポート登録し、`build/meta/compiler_env.sbi` を再生成する。

3. **CLI 側リファクタリング（`src/workbench/cogen.scm`, `src/driver/driver.scm`）**
   - `src/workbench/cogen.scm` の `cogen-prepare-embedded-package-data` を `wasm-pipeline-specialize-guest-source` 呼び出しへ統合し、ゲスト構文解析・特殊化の重複を除去する。
   - `src/driver/driver.scm` の以下を `170d_wasm_pipeline.scm` 呼び出しへ切り替える。
     - `--target=wasm/wasm-js/wasm-obj/wasm-js-obj/wat`: `wasm-pipeline-prepare-scheme-forms` および `wasm-pipeline-emit-scheme-bv` を利用。`stdlib-obj-thunk` として `(lambda () (sbi-read-file-bytes wasm-stdlib-obj-path))` を渡し、CLI でも `(+ 1 1)` のような自己完結プログラムで `proteus_stdlib.wasm.o` のファイル読込み自体をスキップする。
     - `--cogen --emit-embedded-package` Step 3: `wasm-pipeline-compile-scheme-forms` 相当（または `wasm-pipeline-compile-cogen-source`）を利用し、既存の CWE-22 パス検査・`--emit-wat`・Synapse 二層分離フックは変更せず維持する。

4. **ブラウザドライバの薄いプロトコル層化（`src/driver/wasm_compiler_main.scm`）**
   - 重複している `%wc-compile-to-lir`・`%wc-read-all-forms`・`%wc-obj-needs-extern-tu?`・`%wc-reset-compiler!` および `%wc-compile-scheme!` / `%wc-compile-cogen!` 内部のコンパイル・リンク手順を削除する。
   - `wasm_compiler_main.scm` にはブラウザ専用プロトコル処理のみ残す（目標約 190〜230 行）:
     - 有界 `stdin` 読込み（32 KiB 上限）・`#!mode=scheme|cogen` ヘッダ解析
     - 4 文字アンロール Base64 デコーダ（`%wc-b64-vec->bv`）・Base64 エンコーダ（`%wc-bv->base64`）・stdlib オブジェクト / マクロの遅延キャッシュ thunk
     - WAT（256 KiB）・LIR（64 KiB）有界プレビュー整形および `\x1f` 区切り出力フレーミング
   - `%wc-compile-scheme!` → `wasm-pipeline-compile-scheme-forms`、`%wc-compile-cogen!` → `wasm-pipeline-compile-cogen-source` への薄い委譲のみに書き換える。

5. **専用パリティ・契約テスト追加（`tests/backend/test_wasm_pipeline_parity_e2e.sh`, `mk/test_compiler.mk`）**
   - `test_wasm_pipeline_parity_e2e` ターゲットを `mk/test_compiler.mk` に追加し、以下を自動検証する。
     1. **静的 SSOT 契約検査**: `wasm_compiler_main.scm` 内に `closure-convert` / `generate-lir` / `build-wasm32-obj-bv-opts` / `wasm-link-objects-bv` / `%cogen-host-specialize` への直接呼び出しが 0 件であること、および `170d_wasm_pipeline.scm` 内にホスト FS 呼び出しが 0 件であること。
     2. **CLI vs `proteus-compiler.wasm` 実行パリティ**: Scheme（`(+ 1 1)`, `hof`, `tower`, `guard`, `define-export`）と Direct Cogen（`mini_rules` 標準ルール・編集ルール・構文エラー `COGEN-PARSE-ERROR`）の双方が CLI とブラウザ Wasm で同一結果・終了状態を返すこと。
     3. **境界検査・性能非回帰**: `wasm-obj-needs-extern-tu?` の正常・不正境界挙動、および `proteus-compiler.wasm` での `hof < 500 ms` 非回帰を確認。

6. **全品質ゲート検証**
   - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`
   - `make -j4 compiler build/proteus-modular jit && bash scripts/build_playground_assets.sh`
   - `make test_wasm_pipeline_parity_e2e test_wasm_linker_gc_sections_e2e test_wasm_js_e2e test_wasm_native_e2e test_wasm_via_c_e2e test_wasm_via_c_runtime_e2e`
   - `make test_proteus_vm_wasm_e2e test_proteus_compiler_wasm_e2e test_playground_site_e2e && python3 scripts/verify_pages_site.py`
   - `make test_r7rs_aot && make test_r7rs_jit_cng && make test_interp_profiles`（923/923×5 回帰なし）
   - `make check_scheme_no_diff`（0 差分）＆ `./bootstrap.sh`（`stage2-modular == stage3-modular`）
   - `python3 scripts/verify_public_claims.py --sync && python3 scripts/verify_public_claims.py --check`
   - `make test_fast test_verify_regression && bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)

### 構造・SSOT 要件
- [x] `src/backends/wasm/170d_wasm_pipeline.scm` が新設され、ホスト FS 依存 0 件かつ自己ホスティング制約（`lint_sexpr` / `verify_zero_gauche`）に完全準拠していること。
- [x] `src/driver/driver.scm`（CLI）・`src/workbench/cogen.scm`・`src/driver/wasm_compiler_main.scm`（ブラウザ）のすべてが `170d_wasm_pipeline.scm` の共通関数を呼び出していること。
- [x] `src/driver/wasm_compiler_main.scm` から重複コンパイル・リンク・Direct Cogen 特殊化コード（`%wc-compile-to-lir`・`%wc-read-all-forms`・`%wc-obj-needs-extern-tu?`・`%wc-reset-compiler!` 等）が撤廃され、`closure-convert` / `generate-lir` / `build-wasm32-obj-bv-opts` / `wasm-link-objects-bv` / `%cogen-host-specialize` への直接呼び出しが 0 件であること。
- [x] `wasm-pipeline-slim-compile-to-lir` が `desugar-fn` フックを備え、後続の Issue `#1200` と疎結合であること。

### 機能・パリティ・性能予算
- [x] `tests/backend/test_wasm_pipeline_parity_e2e.sh` の静的契約・CLI vs Playground 実行パリティ（Scheme 5 種 + Direct Cogen 正例/負例）・境界検査がすべて PASS すること。
- [x] Playground 全 10 非無限スニペットが `proteus-vm.wasm` と 1:1 出力一致すること。
- [x] `build/proteus-compiler.wasm < 10 MiB`、`site/playground-assets/ < 16 MiB`、`(+ 1 1)` 出力 `< 16 KiB`、`proteus-compiler.wasm` での `hof < 500 ms` を維持すること。

### セキュリティ・品質ゲート
- [x] `wasm-obj-needs-extern-tu?` の境界検査（CWE-125/787）、`opts` / `#!mode=` ホワイトリスト（CWE-20）、CLI パス検証（CWE-22）がすべて Fail-Closed で機能すること。
- [x] `make test_wasm_pipeline_parity_e2e test_wasm_linker_gc_sections_e2e test_wasm_js_e2e test_wasm_native_e2e test_wasm_via_c_e2e test_wasm_via_c_runtime_e2e` PASS
- [x] `make test_proteus_vm_wasm_e2e test_proteus_compiler_wasm_e2e test_playground_site_e2e && python3 scripts/verify_pages_site.py` PASS
- [x] `make test_r7rs_aot && make test_r7rs_jit_cng && make test_interp_profiles`（923/923×5 回帰なし）PASS
- [x] `make check_scheme_no_diff`（0 差分）＆ `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）PASS
- [x] `python3 scripts/verify_public_claims.py --check && make test_fast test_verify_regression` PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit` PASS
---

## 7. 検証結果・実測メトリクス / Verification Results

- **コード削減・SSOT 化**:
  - `src/backends/wasm/170d_wasm_pipeline.scm` 新設（**297 行**、ホスト FS 呼出 **0 件**、公開 API 8 種: `wasm-pipeline-read-all-forms`、`wasm-obj-needs-extern-tu?`、`wasm-pipeline-prepare-scheme-forms`、`wasm-pipeline-emit-scheme-bv`、`wasm-pipeline-slim-compile-to-lir`、`wasm-pipeline-compile-scheme-forms`、`wasm-pipeline-specialize-guest-source`、`wasm-pipeline-compile-cogen-source`）
  - `src/driver/wasm_compiler_main.scm`: **435 行 → 295 行**（**-32.2%**、重複コンパイル・リンク・Direct Cogen 呼出 **0 件**。残りは 4 文字アンロール Base64 デコーダ・有界 I/O・プレビュー整形・プロトコルフレーミングのみ）
  - `src/driver/driver.scm`（CLI `--target=wasm-js` / `--cogen --emit-embedded-package`）・`src/workbench/cogen.scm` の重複処理を `170d_wasm_pipeline.scm` 呼び出しへ統合（CLI 側も自己完結プログラムで `proteus_stdlib.wasm.o` 読込を遅延スキップ）
- **追加修正**:
  - `%wp-validate-gc-mode!` の CWE-20 ホワイトリストを Proteus 標準の `'(hybrid none all stress copy mark gc)` に整合。
- **サイズ・速度予算**:
  - `build/proteus-compiler.wasm`: **`8,869,931 B`**（**8.46 MiB** < 10 MiB、4 imports）
  - `build/proteus-vm.wasm`: **`3,143,735 B`**（**3.00 MiB**、4 imports）
  - `build/proteus_stdlib.wasm.o`: **`1,950,585 B`**（1.86 MiB）
  - `site/playground-assets/`: **`14 MiB`**（< 16 MiB）
  - CLI `hof`: `--wasm-stdlib-mode=obj` **`102.2 ms`** vs `source` **`1,701.3 ms`**（**16.65× 高速化**）
  - CLI `add.wasm`: **`5,142 B`**（< 16 KiB） / Web `add.wasm`: **`5,306 B`**（< 16 KiB）
  - `test_proteus_compiler_wasm_e2e` 全 10 スニペット（`proteus-vm.wasm` と 1:1 完全一致、全件 `< 480 ms`）:
    - `add` `5,306 B` / **`66.71 ms`**、`fib` `362,440 B` / **`465.64 ms`**、`closure` `361,806 B` / **`464.39 ms`**、`hof` `427,757 B` / **`478.47 ms`**、`qsort` `371,947 B` / **`463.62 ms`**、`tak` `362,385 B` / **`456.16 ms`**、`macro` `361,820 B` / **`472.06 ms`**、`library` `362,495 B` / **`452.50 ms`**、`tower` `363,680 B` / **`462.93 ms`**、`guard` `364,990 B` / **`453.61 ms`**
  - `test_wasm_pipeline_parity_e2e`: **`hof` `467.97 ms` (< 500 ms)**、CLI vs Web Scheme 5/5 & Direct Cogen `mini_rules` 4/4 パリティ + `COGEN-PARSE-ERROR` / CWE-125 / CWE-20 負例 PASS
- **品質ゲート全 PASS**:
  - `make test_wasm_pipeline_parity_e2e`（4/4）、`make test_wasm_linker_gc_sections_e2e`（6/6）、`make test_wasm_js_e2e`（4/4）、`make test_wasm_native_e2e`（4/4）、`make test_wasm_via_c_e2e`（5/5）、`make test_wasm_via_c_runtime_e2e`（6/6）
  - `make test_proteus_vm_wasm_e2e`（7/7）、`make test_proteus_compiler_wasm_e2e`（8/8）、`make test_playground_site_e2e`（4/4）、`python3 scripts/verify_pages_site.py`
  - `make test_r7rs_aot`（923/923、`13.63s`）、`make test_r7rs_jit_cng`（923/923×4）、`make test_interp_profiles`
  - `make check_scheme_no_diff`（0 差分）
  - `./bootstrap.sh`（全 14 モジュール・`stage2-modular == stage3-modular`、SHA-256 `01c508f4789fa8cec169d9506e9b9cb0b42fb49268b3c6ca1c16cf51ca633bd3`）
  - `python3 scripts/verify_public_claims.py --sync && --check`、`make test_fast`、`make test_verify_regression`（73/73）
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`（543 files balanced / 27/27 / 168 `.sld` + 67 `.scm`）、`bash .githooks/pre-commit`
