---
ID: 1194
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
ブランチ: feat/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground
---

# [FEAT/ENH] Wasm 化 Stage 2: 本物の `proteus-vm.wasm`（`wasm-minimal` プロファイル）ビルド ＆ Browser Playground 統合 (ID: 1194)

## 1. 概要 / Summary

[Issue #1193](1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md) の `--target=wasm-js-via-c` 基盤（コピー GC・`:wasm-js` OSAL/VFS・Host Export テーブル・協調的例外巻き戻し・`wasm_linker.scm` ホワイトリスト保持リンク）を利用し、Playground 専用の簡易評価器 `scheme_eval.wasm` を、**本物の `proteus-vm`（バイトコードコンパイラ・VM・R7RS マクロ展開器・数値タワー・`lib/core/eval.scm`・R7RS-small コアライブラリ群）**へ置き換えて `proteus-vm.wasm`（**`3,278,592 B`**、3 imports）としてビルド・Browser Playground へ統合した。

1. **`PROTEUS_LIB_PROFILE=wasm-minimal` ＆ `make wasm-vm` 単一 TU ビルド**: `INTERP_STD_CORE_LIBS`（30 本）＋VM コア（`bytecode_isa.scm` / `bytecode_compiler.scm` / `bytecode_vm.scm`）＋軽量エントリ（[vm_wasm_main.scm](../../../../src/driver/vm_wasm_main.scm)）を結合し、`wasm-ld` 不要で `build/proteus-vm.wasm` を生成。
2. **Stage 1 C99 / Wasm リンカ堅牢化**:
   - `proteus_wasm_syscall` に `open` (`2`) / `access` (`21`) の読取専用 VFS 経路と `openat` (`257`) を含む `-EROFS` ガードを追加。
   - `proteus_fn_gc_reclaim_if_over_excl` を C99 バックエンドへ実装。
   - **`proteus_symbol_table` / `proteus_hexp_name_*` 8 バイトアライメント修正**: `lib/core/string.scm` の `(= cstr 0)` が非整列 C 文字列ポインタをタグ付き Scheme ベクタとして誤解釈する根本バグを修正（`struct ProteusSymbolEntry` および各文字列配列へ `__attribute__((aligned(8)))` を付与）。
   - `wasm_linker.scm` のリロケーション適用をベクタ参照化し、`%wasm-make-table-tracker` で $O(1)$ テーブル割当を実現、`stack-top = 262144`（256 KB）へ拡張。
   - `driver.scm` の `--target=wasm-js-via-c` で `-Os` サイズ最適化を適用（`gc_stress.wasm`: `6,284 B → 5,491 B`）。
3. **`call/cc` 非依存の R7RS `guard` 基盤 (`%r7rs-guard-call`)**: [exception.scm](../../../../lib/core/exception.scm)（Layer 0 制約に合わせ `values`/`call-with-values` 非依存・`*r7rs-guard-escape-tag*` パススルー付き）・[eval.scm](../../../../lib/core/eval.scm)・[bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)・[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) を統一し、R7RS 全 5 エンジン **923/923 PASS** と Wasm32 MVP 例外動作を両立。
4. **軽量 Wasm VM エントリ `src/driver/vm_wasm_main.scm`**: `#!fuel=<N>` クランプ（`[0, 10000000]`, `0`=無制限）、`(proteus-set-frozen-modules! #t)`、VM クロージャ橋渡し、インライン `define-library`（`export`/`import`/`begin`）登録、`\x1f` 結果/エラーセパレータ、多値整形、トップレベル `guard` 診断フォーマットを実装。
5. **Browser Playground 統合 ＆ 有界 WAT/LIR プレビュー**: `site/playground-assets/` 総容量を従来の **13.3 MB → 4.3 MB（3.1× 軽量化）** に抑えつつ、`proteus-vm.wat`（`1,277 B`、上限 `<= 256 KB`）・`proteus-vm.lir.txt`（`111,764 B`、上限 `<= 128 KB`）を出力。`tak(7,4,2)` を **`tak(12,6,0)`**（実コピー GC 実証）へ昇格し、`syntax-rules` / `define-library` / 数値タワー（`50!`・`1/3+1/6`）/ `guard`・`call-with-values` スニペットを追加。
6. **専用 E2E ＆ 既存回帰テスト**: `make test_proteus_vm_wasm_e2e`（7 グループ）を新設し、`test_playground_site_e2e.sh` と `.github/workflows/pages.yml` を `proteus-vm.wasm` 基準へ更新。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・後続 Issue:
  - [#1184 (インタプリタのモジュラー分割ビルド ＆ `minimal`/`standard`/`full` プロファイル導入)](1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)（Closed）
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](1189-build-browser-playground-for-proteus-lang-org-site.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1193 (Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張)](1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md)（Closed・前提）
  - [#1195 (Stage 3: 本物の `proteus-compiler.wasm` ＆ リアルタイムコンパイル)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed・後続）
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張)](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Closed・後続）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-20**: `Makefile` `PROTEUS_LIB_PROFILE` ホワイトリストを `minimal standard full wasm-minimal` に限定。`#!fuel=<N>` を `[0, 10000000]` にクランプ。`proteus-vm.wasm` のインポートは `env.proteus_host_{write,read,clock_ns}` のみ（4 インポート許可リスト内）。
- **CWE-22 / Read-Only FS 隔離**: `proteus_wasm_syscall` の `open` (`2`) / `openat` (`257`) / `access` (`21`) が `proteus_wasm_path_safe` で `..`・`\\`・NUL 非終端を拒否し、書込フラグを `-30`（`-EROFS`）で拒否。`(proteus-set-frozen-modules! #t)` を既定化。
- **CWE-400**: コピー GC 上限 128 MB、Wasm スタック 256 KB、stdout 上限 256 KB、Fuel 枯渇停止＋Web Worker タイムアウト、`proteus-vm.wat <= 256 KB` / `proteus-vm.lir.txt <= 128 KB`。
- **CWE-79 / 厳格 CSP**: `verify_pages_site.py` 全項目（正例＋負例 7 件）PASS。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [Makefile](../../../../Makefile)
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
- [x] [src/backends/common/wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [lib/core/exception.scm](../../../../lib/core/exception.scm)
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm)
- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)
- [x] [src/driver/vm_wasm_main.scm](../../../../src/driver/vm_wasm_main.scm)（新規作成）
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)
- [x] [site/playground.js](../../../../site/playground.js)
- [x] [site/playground.html](../../../../site/playground.html)
- [x] [site/playground-assets/manifest.json](../../../../site/playground-assets/manifest.json)
- [x] `site/playground-assets/proteus-vm.{wasm,wat,lir.txt}`（`scheme_eval.*` を置換）
- [x] [.github/workflows/pages.yml](../../../../.github/workflows/pages.yml)
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [tests/backend/test_proteus_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_vm_wasm_e2e.sh)（新規作成）
- [x] `bin/proteus-boot` / [README.md](../../../../README.md) / [SECURITY.md](../../../../SECURITY.md) / [site/index.html](../../../../site/index.html) / [benchmarks/VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)（`./bootstrap.sh` ＆ `verify_public_claims.py --sync` 同期）

---

## 5. 検証結果 / Verification Summary

### 成果物サイズ
- `build/proteus-vm.wasm` / `site/playground-assets/proteus-vm.wasm`: **`3,278,592 B`**（3.2 MB、imports: `env.proteus_host_{write,read,clock_ns}`）
- `site/playground-assets/proteus-vm.wat`: **`1,277 B`**（18 行、`<= 256 KB`）
- `site/playground-assets/proteus-vm.lir.txt`: **`111,764 B`**（`<= 128 KB`）
- `site/playground-assets/` 総容量: **`4.3 MB`**（従来 `13.3 MB` から削減）

### 品質・セキュリティ・回帰ゲート（全項目 PASS）
- `make test_proteus_vm_wasm_e2e`: **PASS**（7/7 グループ: 基本算術/再帰/HOF/qsort、`tak(12,6,0)=1` コピー GC、`syntax-rules`、インライン `define-library`＋`(scheme char)/(scheme cxr)/(srfi 1)`、`50!`/`1/3+1/6=1/2`/`inexact`、`call-with-values`/`guard`/ネスト再送出/`Error:`、Fuel 枯渇・CWE-22 VFS・`-EROFS`）
- `make test_playground_site_e2e`: **PASS**（4/4 グループ: DOM ID `86/86`、負例 7 件、`proteus-vm.wasm` 11/11、HTTP 200 × 16）
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML, 4 JS, 10 required assets, manifest verified）
- `make test_wasm_via_c_e2e`: **PASS**（5/5、`libdiscount.wasm` `4,476 B`, 0 imports）
- `make test_wasm_via_c_runtime_e2e`: **PASS**（6/6、`gc_stress.wasm` `5,491 B`）
- `make test_wasm_js_e2e` / `make test_wasm_native_e2e`: **PASS**
- `make test_c`: **PASS**（143/143、`gcc -Wall -Wextra -Werror`）
- `make test_r7rs_aot`: **PASS**（`cng --pure-aot` **923/923**）
- `make test_r7rs_jit_cng`: **PASS**（`bin/proteus`, `bin/proteus-cng`, `--no-jit`, `bin/proteus-vm` 各 **923/923**）
- `make test_interp_profiles`: **PASS**（`standard` / `minimal` / CWE-20 invalid rejection / `verify_kernel_boundary`）
- `make check_scheme_no_diff`: **PASS**（0 diff lines, baseline `6dc5346`）
- `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular` SHA-256 `2d99473c40e1d89c24508cdb92b3c9b6d7d63c211bbbb0414df47f1de804a06a`, `10,201,832 B`）
- `python3 scripts/verify_public_claims.py --sync && --check`: **PASS**
- `make test_fast test_verify_regression`: **PASS**（73/73 assertions）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit`: **PASS**（540 ファイル, 27 単体テスト, 168 `.sld`, 67 `.scm`）

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] `PROTEUS_LIB_PROFILE=wasm-minimal` と `make wasm-vm` で `build/proteus-vm.wasm` がビルドでき、`WebAssembly.validate` を通過しインポートが `env.proteus_host_{write,read,clock_ns,io}` のみであること。
- [x] `proteus-vm.wasm` 上で `syntax-rules`、`define-library` + `import`、任意精度 `bignum`/有理数/浮動小数点、`call-with-values`、`guard`/`raise`、コピー GC（`tak(12,6,0)=1`）、および Fuel 枯渇・エラー診断が動作すること。
- [x] Browser Playground の `scheme` プリセットが `proteus-vm.wasm` へ完全移行し、`tak(12,6,0)` および新規 R7RS スニペットが稼働すること。
- [x] `site/playground-assets/proteus-vm.wat`（`<= 256 KB`）/ `proteus-vm.lir.txt`（`<= 128 KB`）が有界サイズで生成され、`site/playground-assets/` 総容量が従来の 13.3 MB 以下に収まること。
- [x] 既存 0-import `--target=wasm-via-c` およびネイティブ `minimal`/`standard`/`full` プロファイルに回帰がないこと。

### 品質・セキュリティゲート
- [x] `make test_proteus_vm_wasm_e2e` PASS（7 項目すべて）
- [x] `make test_playground_site_e2e` PASS（CSP 正例・負例 7 件・DOM ID・HTTP 200）
- [x] `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check` PASS
- [x] `make test_wasm_via_c_e2e test_wasm_via_c_runtime_e2e test_wasm_js_e2e test_wasm_native_e2e` PASS
- [x] `make test_r7rs_aot test_r7rs_jit_cng`（923/923 回帰なし）＆ `make test_interp_profiles` PASS
- [x] `make check_scheme_no_diff`（0 差分）＆ `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit` PASS
