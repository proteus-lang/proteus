---
ID: 1200
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-23
---

# [FEAT/ENH] 共通エクスポート ABI / ラベル生成・`set!` ボクシング変換の切り出し ＆ `wasm_compiler_stubs.scm` 重複実装の撤廃 (ID: 1200)

## 1. 概要 / Summary

[#1198](1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md)（事前コンパイル済み `stdlib.wasm.o` ＋ `--gc-sections`）および [#1199](1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)（共通コンパイルパイプライン `170d_wasm_pipeline.scm` 抽出・`wasm_compiler_main.scm` スリム化）完了時点において、[wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm)（413 行）には以下の 2 群・約 288 行（全体の約 70%）の完全重複コピー・別実装が残存しており、本体変更時の乖離リスクと保守コストの主因となっていた。

1. **[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) から丸コピーされたエクスポート ABI / ラベル変換 / LIR データヘルパ（約 118 行）**:
   - 状態変数・アクセサ: `*c-export-specs*`, `*c-export-module-name*`, `set-c-export-specs!`, `c-export-specs`, `set-c-export-module-name!`, `c-export-module-name`
   - 識別子・ラベル生成: `%c-export-sanitize-ident`, `c-sanitize-label`, `c-backend-fn-label`（`*c-backend-c-tu*` 参照を含む）, `%c-export-resolve-fn-label`
   - LIR / データチャンク変換: `c-param-location`, `c99-flatten-data-chunks`
2. **[030_desugar.scm](../../../../src/frontends/scheme/030_desugar.scm) を除外した代わりに複製実装されているローカル `set!` ボクシング変換 ＆ 非融合 desugar 固定点ドライバ（約 170 行）**:
   - `%wc-formals->syms`, `%wc-sym-diff`, `%wc-collect-set-targets`, `%wc-box-walk`, `%wc-desugar-box-mutated-locals`, `%wc-desugar-once`, `%wc-desugar-all`

本 Issue では、以下 2 つの単一正本（SSOT）モジュールを新設して重複を完全撤廃した。

- [export_abi.scm](../../../../src/backends/common/export_abi.scm): 共通エクスポート ABI / ラベル変換 / LIR データチャンク平坦化 SSOT
- [029b_desugar_boxing.scm](../../../../src/frontends/scheme/029b_desugar_boxing.scm): ローカル `set!` 代入変換（ミュータブル変数ボクシング）＆ 非融合 `026..029` 固定点ドライバ（`desugar-nonfused-all`）SSOT

[#1199](1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md) が `170d_wasm_pipeline.scm` の `wasm-pipeline-slim-compile-to-lir` に用意した `desugar-fn` フックへ `desugar-nonfused-all` を接続し、`wasm_compiler_stubs.scm` を **413 行 → 126 行（-287 行 / -69.5%）** へ圧縮した。後続の [#1201](../../1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)（`--gc-sections` による手動スライス・ダミースタブ撤廃）への見通しをクリアにしつつ、x86-64 / C99 / Wasm32 の生成コード 0 差分を維持した。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・関連 Issue:
  - [#1195 (Stage 3: `proteus-compiler.wasm` ビルド ＆ Playground ライブコンパイル統合)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）
  - [#1197 (単一正本 `lib/core/` 定義単位 Tree-Shaker 統合 ＆ Playground パリティ)](1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md)（Closed）
  - [#1198 (事前コンパイル済み Wasm32 標準ライブラリオブジェクト `stdlib.wasm.o` ＆ `--gc-sections`)](1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md)（Closed）
  - [#1199 (Scheme / Direct Cogen → Wasm32 共通コンパイルパイプライン抽出 ＆ `wasm_compiler_main.scm` スリム化)](1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)（Closed）
  - [#1201 (Wasm リンカ `--gc-sections` による `WASM_COMPILER_SRCS` 手動間引き・ダミースタブ群の削減／統合)](../../1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)（後続）

---

## 3. セキュリティ要件・脅威モデル / Security & Threat Model

- **CWE-20（不適切な入力検証 / 識別子・ラベルインジェクション）**:
  - `%c-export-sanitize-ident` および `c-sanitize-label` は厳格な `[A-Za-z0-9_]` ホワイトリスト変換（および先頭 `.` の `proteus_` 置換）を維持し、C99 バックエンド（`160_backend_c.scm`）と Wasm32 バックエンド（`170*_backend_wasm*.scm`）で同一実装を共有する。片側のみの修正漏れによるサニタイズ乖離や、生成 C ヘッダ / Wasm エクスポート名への不正文字混入を防ぐ。
- **CWE-400 / CWE-835（制御されないリソース消費 / 無限 desugar ループ）**:
  - `029b_desugar_boxing.scm` に配置する `desugar-nonfused-all` は、`026..029` 非融合パスの固定点反復上限（`iter < 6`）および `desugar-box-mutated-locals` の `(occurs-in? 'set! ast)` 高速パスガードをそのまま保持し、ブラウザ Playground への敵対的入力に対するコンパイル時 DoS・停止性違反を防止する。
- **セルフホスティング整合性・回帰防止（サプライチェーン健全性）**:
  - 新設 2 モジュールは Proteus セルフホスティング Scheme サブセット（2 引数 `+`/`*`、第一級 `car`/`cdr` 不使用、ゼロ Gauche 依存）に準拠し、`make verify_zero_gauche`・`make lint_sexpr`・`make check_scheme_no_diff`（x86-64 Scheme 出力 0 差分）・`make test_c`・`./bootstrap.sh`（`stage2 == stage3` SHA-256 完全一致）を通過した。
  - サイズ／性能バジェット: `build/proteus-compiler.wasm < 10 MiB`、`site/playground-assets/ < 16 MiB`、Playground `hof` コンパイル時間 `< 500 ms` を維持した。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/backends/common/export_abi.scm](../../../../src/backends/common/export_abi.scm)（新設）— 共通エクスポート ABI / ラベル変換 / LIR データチャンク平坦化 SSOT（13 定義）
- [x] [src/frontends/scheme/029b_desugar_boxing.scm](../../../../src/frontends/scheme/029b_desugar_boxing.scm)（新設）— ローカル `set!` ボクシング変換（5 定義）＆ 非融合 desugar 固定点ドライバ（2 定義）SSOT
- [x] [src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)（重複 13 定義を削除。C99 固有の `*c-export-header-path*` / `%c-export-upper` / `%c-export-wasm-attr` / ヘッダ生成処理は維持）
- [x] [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)（参照確認・破壊的変更なし）
- [x] [src/backends/wasm/170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)（参照確認・破壊的変更なし）
- [x] [src/backends/wasm/170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm)（`desugar-fn` フックコメントを `#1200` 完了状態へ更新）
- [x] [src/frontends/scheme/030_desugar.scm](../../../../src/frontends/scheme/030_desugar.scm)（`%desugar-formals->syms` および `set!` ボクシング 5 関数を削除し `029b_desugar_boxing.scm` を参照。`desugar-eta-expand-value-prims` / `%desugar-all-rules` / `desugar-all` / R7RS 診断タグは維持）
- [x] [src/driver/wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm)（413 行 → **126 行** へ圧縮。重複エクスポート / ラベル / データ / ボクシング実装 287 行を全廃し、`#1201` 対象の軽量ダミースタブのみ残置）
- [x] [src/driver/wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)（`%wc-desugar-all` 渡しを `desugar-nonfused-all` へ切替）
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)（`desugar-box-mutated-locals`・`desugar-nonfused-all` の公開シンボル登録）
- [x] [mk/sources.mk](../../../../mk/sources.mk)（`BACKEND_MULTI_TOOLS_PASSES`・`WASM_COMPILER_SRCS` へ `src/backends/common/export_abi.scm` 追加、`FRONTEND_DESUGAR_PASSES`・`WASM_COMPILER_FRONTEND_SRCS` へ `src/frontends/scheme/029b_desugar_boxing.scm` 追加）
- [x] [tests/backend/test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)（静的 SSOT 契約検証の拡張およびローカル `set!` ボクシング パリティケース追加）

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1200-extract-shared-export-abi-and-desugar-boxing-helpers`

1. **共通エクスポート ABI / ラベル / データヘルパの切り出し (`src/backends/common/export_abi.scm`)**
   - [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) から 13 定義を移設し、`c-backend-fn-label` の `(car *c-backend-c-tu*)` 判定を保持した。
   - [mk/sources.mk](../../../../mk/sources.mk) の `BACKEND_MULTI_TOOLS_PASSES` および `WASM_COMPILER_SRCS` 双方で `src/backends/common/wasm_linker.scm` の直前に追加した。
2. **ローカル `set!` ボクシング変換 ＆ 非融合 desugar ドライバの切り出し (`src/frontends/scheme/029b_desugar_boxing.scm`)**
   - [030_desugar.scm](../../../../src/frontends/scheme/030_desugar.scm) から 5 定義を移設し、`%desugar-nonfused-once`・`desugar-nonfused-all`（反復上限 `iter < 6`）を配置した。
   - [mk/sources.mk](../../../../mk/sources.mk) の `FRONTEND_DESUGAR_PASSES` および `WASM_COMPILER_FRONTEND_SRCS` 双方で `src/frontends/scheme/029_desugar_dynamic.scm` の直後に追加し、[module_header.scm](../../../../src/core/module_header.scm) に公開登録した。
3. **`wasm_compiler_stubs.scm` の重複実装全廃 ＆ `wasm_compiler_main.scm` 切替**
   - [wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm) を 413 行 → 126 行へ圧縮し、[wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm) で `desugar-nonfused-all` を渡すように切替えた。
4. **契約テスト・パリティ検証拡張 ＆ Wasm 資産再ビルド**
   - [test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh) へ静的 SSOT 契約と `setbox.scm`（`let`/`letrec`/`lambda` 仮引数 `set!` ボクシング）CLI vs `proteus-compiler.wasm` パリティ検証を追加した。
5. **全品質ゲート・回帰・不動点検証**
   - 下記 Section 7 の通り全項目 PASS。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `src/backends/common/export_abi.scm` および `src/frontends/scheme/029b_desugar_boxing.scm` が新設され、[mk/sources.mk](../../../../mk/sources.mk) でフルコンパイラ・`wasm-compiler` の双方に結線されており、`make verify_zero_gauche` および `make lint_sexpr`（545 ファイル）を通過していること。
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) から移設対象 13 定義、[030_desugar.scm](../../../../src/frontends/scheme/030_desugar.scm) から移設対象 5 定義の重複が完全に削除されていること。
- [x] [wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm) が **160 行未満**（実測 **126 行**）かつ重複エクスポート / ラベル / データ / ボクシングシンボル 0 件であり、[wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm) が `desugar-nonfused-all` を使用していること。
- [x] [test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)（静的契約・ローカル `set!` ボクシングパリティ・`hof < 500 ms` を含む）、および Wasm / Playground 全テストスイートが PASS し、`build/proteus-compiler.wasm < 10 MiB`・`site/playground-assets/ < 16 MiB` を満たすこと。
- [x] `make test_passes`・`make test_c`・`make test_r7rs_aot`（923/923）・`make test_r7rs_jit_cng`（923/923×4）・`make test_interp_profiles`・`make check_scheme_no_diff`（0 差分）・`./bootstrap.sh`（`stage2 == stage3` SHA-256 完全一致）・`make test_fast`・`make test_verify_regression`・`python3 scripts/verify_pages_site.py`・`make verify_public_claims`・`make test_r7rs_traceability`・`bash .githooks/pre-commit` がすべて PASS すること。

---

## 7. 検証結果サマリー / Verification Results

- **コード削減・サイズ・性能**:
  - `src/driver/wasm_compiler_stubs.scm`: **413 行 → 126 行**（-287 行 / -69.5%、重複 ABI / ラベル / データ / ボクシング 0 件）
  - `src/driver/wasm_compiler_main.scm`: **295 行**（重複呼出 0 件、`desugar-nonfused-all` 接続）
  - `build/proteus-compiler.wasm`: **`8,870,480 B`**（8.46 MiB `< 10 MiB`）
  - `site/playground-assets/`: **`14 MiB`**（`< 16 MiB`）
  - `test_wasm_pipeline_parity_e2e`: **4/4 PASS**（`add` `5132/5306 B`, `hof` **`493.72 ms`** `< 500 ms`, `tower` `363145/363726 B`, `guard` `362772/362801 B`, `setbox` `364797/365175 B`, `define-export` 0-import, `mini_rules` 4/4, CWE-20/CWE-125 負例 PASS）
  - `test_wasm_linker_gc_sections_e2e`: **6/6 PASS**（`proteus_stdlib.wasm.o` `1,950,585 B`, CLI `hof` `109.3 ms` vs `1,676.7 ms` = **15.34×**, SHA-256 `8a1977df...`）
- **静的・トレーサビリティ・回帰ゲート**:
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: **545 ファイル PASS**
  - `make test_lint_sexpr`: **27/27 PASS**
  - `make test_r7rs_traceability`: **100% PASS**（168 `.sld`, 67 `.scm`, frontend tags, `ref_r7rs_compliance.md`）
  - `test_wasm_js_e2e` 4/4・`test_wasm_native_e2e` 4/4・`test_wasm_via_c_e2e` 5/5・`test_wasm_via_c_runtime_e2e` 6/6・`test_proteus_vm_wasm_e2e` 7/7・`test_proteus_compiler_wasm_e2e` 8/8（全 10 スニペット 1:1 パリティ）・`test_playground_site_e2e` 4/4（DOM ID `90/90`, HTTP 200×17）・`verify_pages_site.py`: 全 PASS
  - `make test_passes`: **1048/1048 PASS**（`test_030_desugar` 24/24, `test_160_backend_c` 19/19 含む）
  - `make test_c`: PASS
  - `make test_r7rs_aot` / `make test_r7rs_jit_cng`: **923/923**（AOT + JIT + CNG + `--no-jit` + VM 3-way 完全一致）
  - `make test_interp_profiles`: PASS
  - `make check_scheme_no_diff`: **0 差分**（baseline `7b28356`）
  - `make test_fast`: PASS（`1048/1048`, Nanopass `159/159`, C99 `72/72`, Driver `60/60`, PCH `28/28` + `18/18`, Runtime `27/27`, In-Memory `6/6`）
  - `make test_verify_regression`: **73/73 PASS**
  - `make verify_public_claims`: PASS
- **3 段階セルフホスティング固定点検証（`./bootstrap.sh`）**:
  - `stage2-modular == stage3-modular` 全 14 モジュール・`proteus_kernel_stdlib`（`.s`/`.o`）・最終 ELF ビット完全一致
  - 最終 ELF SHA-256: `a042429ef8990590d53fc449e7eb4fb232ae9b7e24d4872862ca41ec7665912d`
