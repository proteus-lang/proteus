---
ID: 1188
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-21
---

# [FEAT/ENH] LIR → Wasm32 ホスト抽象化ターゲット（`--target=wasm-js` / `:wasm-js`）＆ WAT プレビュー出力・共通 JS ホストシム基盤 (ID: 1188)

## 1. 概要 / Summary

先行 [Issue #1141](1141-implement-native-wasm32-backend-and-embedded-dsl-package.md) で構築済みのネイティブ LIR → Wasm32 バックエンド（`src/backends/wasm/`、0-import 固定）を土台として、以下の 3 機能を実装した。

1. **薄いプラットフォーム抽象化ターゲット `--target=wasm-js`（内部 `:wasm-js`）**:
   既存の 0-import `--target=wasm` / `--target=wasm32` との完全互換を維持しつつ、OS システムコール／標準入出力／時刻・仮想 I/O を JS ホスト関数（`env.*` Import Section）へフック・仮想化するターゲットを追加した。
2. **純粋 Scheme による WAT テキストプレビュー出力（`--emit-wat` / `-o <path>.wat`）**:
   外部ツール（`wasm2wat` 等）不要で、出力される Wasm32 モジュールバイナリを直接デコードして 1:1 構造一致の人間可読な WebAssembly Text Format（`.wat`）を出力する。
3. **ブラウザ・Node.js 共通のゼロ依存 JS ホストシム（`proteus-wasm-host.js`）**:
   線形メモリ境界チェック・出力上限防御・UTF-8 デコードを備えた軽量 ES Module を切り出し、後続 [Issue #1189](../../1189-build-browser-playground-for-proteus-lang-org-site.md)（ブラウザ Playground UI）の直接の実行基盤として共用可能にした。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-13 (型付き機械語 LIR・2層 Dialect・ABI & バックエンド)](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-22 (言語ワークベンチ・PEG・Direct Cogen 設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 前提・先行 Issue（Closed）:
  - [#1140 (Zero-dep C99 経由 Wasm32/WASI 輸出パイプライン・`wasm_linker.scm`)](1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md)
  - [#1141 (ネイティブ Wasm32 バックエンド `src/backends/wasm/` ＆ 組み込み DSL パッケージ)](1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)
- 後続連携 Issue:
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](../../1189-build-browser-playground-for-proteus-lang-org-site.md)

---

## 3. 成果物 / Deliverables

### 新設ファイル
- [x] [src/backends/wasm/170c_wasm_wat.scm](../../../../src/backends/wasm/170c_wasm_wat.scm)（純粋 Scheme Wasm バイナリ → WAT テキストデコーダ）
- [x] [examples/export/wasm/proteus-wasm-host.js](../../../../examples/export/wasm/proteus-wasm-host.js)（ブラウザ・Node.js 共通ゼロ依存 ES Module ホストシム）
- [x] [examples/export/wasm/package.json](../../../../examples/export/wasm/package.json)（Node.js v18 ESM 解決用 `{"type": "module"}`）
- [x] [examples/export/wasm/test_wasm_js.mjs](../../../../examples/export/wasm/test_wasm_js.mjs)（Node.js 上での `:wasm-js` 実行・I/O・syscall・境界検証スクリプト）
- [x] [tests/backend/test_wasm_js_e2e.sh](../../../../tests/backend/test_wasm_js_e2e.sh)（全 4 グループ E2E テスト）

### 変更ファイル
- [x] [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)（`:wasm-js` Import Section 出力・`num-imports` オフセット一元管理・I/O スタブ 6 本合成・`build-wasm32-module-bv-opts` / `emit-wasm32-file-opts!`）
- [x] [src/backends/wasm/170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)（`:wasm-js` 線形メモリ I/O 定数・11 要素 ctx `host-mode`・`%c-call` / `(%syscall)` 降下・`'standalone` Fail-Closed 拒否）
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)（`--target=wasm-js` / `wasm32-js` / `wat`・`--emit-wat`・`display`/`newline` 最小プレリュード注入・`--emit-embedded-package` の `wasm-js` 伝播・CWE-22 検証）
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)（`%proteus-has-target-flag?` へ `--emit-wat` / `.wat` 追加）
- [x] [src/driver/entries/compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm), [mk/sources.mk](../../../../mk/sources.mk)（`170c_wasm_wat.scm` 登録）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)（`test_wasm_js_e2e` ターゲット登録）
- [x] [examples/export/wasm/README.md](../../../../examples/export/wasm/README.md)（`--target=wasm-js`・`--emit-wat`・`proteus-wasm-host.js` 手順追記）
- [x] [bin/proteus-boot](../../../../bin/proteus-boot) ＆ 公開ハッシュ同期（[README.md](../../../../README.md), [SECURITY.md](../../../../SECURITY.md), [site/index.html](../../../../site/index.html), [benchmarks/VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)）

---

## 4. 検証結果 / Verification Results

実施ブランチ: `feat/1188-implement-wasm-js-host-abstraction-and-wat-preview-backend`

| 検証項目 | 結果 |
| :--- | :--- |
| `make verify_zero_gauche` | PASS |
| `make lint_sexpr` | PASS（538 files balanced） |
| `make test_lint_sexpr` | PASS（27/27） |
| `make test_r7rs_traceability` | PASS（168 `.sld`, 67 `lib/core/*.scm`） |
| `make check_scheme_no_diff` | PASS（0 diff lines） |
| `make -j4 compiler build/proteus-modular jit cng vm` | PASS |
| `make test_wasm_js_e2e` | PASS（all 4 groups: standalone 0-import 1,662 B, basic 5,531 B `res=55`, stdin 2,722 B `res=155`, syscall 3,593 B `"SYS"`, trap Fail-Closed, `mini_rules` 4,385 B 5/5, host bounds/cap, WAT 2,582 lines parity, CWE-22, standalone fail-closed） |
| `make test_wasm_native_e2e` | PASS（all 3 groups: `loop.wasm` 1,845 B, `libdiscount.wasm` 5,861 B, `mini_rules` 3,883 B 0-import） |
| `make test_wasm_via_c_e2e` | PASS（all 5 groups） |
| `./bootstrap.sh` | PASS（`stage2-modular == stage3-modular`, SHA-256: `f9c7943a5b33017cae544930cfee7b1a146c7404a251f1912f6d7883f90621b4`） |
| `make verify_public_claims` / `verify_pages_site.py` | PASS（`bin/proteus-boot` `10,160,168 B` 同期済み） |
| `make test_r7rs_aot` | PASS（**923/923**） |
| `make test_fast` | PASS |
| `make test_verify_regression` | PASS（73/73） |
| `bash .githooks/pre-commit` | PASS |

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `proteus build --target=wasm-js`（および `--target=wasm32-js`）が外部ツールチェーン遮断環境（`PATH=/nonexistent`）で `env` インポート付きの有効な `.wasm` を生成し、`WebAssembly.validate` を通過すること。
- [x] Node.js + [examples/export/wasm/proteus-wasm-host.js](../../../../examples/export/wasm/proteus-wasm-host.js) 上で、`(+ 1 1)`、条件分岐、ローカル変数、再帰関数、`display` / `newline`、および `mini_rules` 評価器が正しく実行・標準出力キャプチャできること。
- [x] `--emit-wat <path>`（および `-o <path>.wat`）が外部ツールなしで人間可読な `.wat` を生成し、バイナリ側の `import` / `export` 構成と一致すること。
- [x] 既存の `--target=wasm`（0-import 固定・バイト完全互換）、`--target=wasm-via-c`、ネイティブ ELF64 / C99 バックエンド、および R7RS テスト（923/923）に一切の回帰がないこと。
- [x] [examples/export/wasm/README.md](../../../../examples/export/wasm/README.md) に `--target=wasm-js` と `--emit-wat` の利用手順が追記され、全 `.md` リンクが相対パスのみであること。
- [x] 必須品質ゲート一式（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `check_scheme_no_diff`, `./bootstrap.sh`, `jit cng vm`, `test_wasm_native_e2e`, `test_wasm_via_c_e2e`, `test_wasm_js_e2e`, `test_r7rs_aot` 923/923, `test_fast`, `test_verify_regression`, `pre-commit`, `verify_public_claims`）がすべて PASS すること。
