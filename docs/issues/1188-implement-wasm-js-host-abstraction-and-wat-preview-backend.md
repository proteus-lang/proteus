---
ID: 1188
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] LIR → Wasm32 ホスト抽象化ターゲット（`--target=wasm-js` / `:wasm-js`）＆ WAT プレビュー出力・共通 JS ホストシム基盤 (ID: 1188)

## 1. 概要 / Summary

先行 [Issue #1141](closed/1000-1499/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md) で構築済みのネイティブ LIR → Wasm32 バックエンド（`src/backends/wasm/`、0-import 固定）を土台として、以下の 3 機能を実装する。

1. **薄いプラットフォーム抽象化ターゲット `--target=wasm-js`（内部 `:wasm-js`）**:
   既存の 0-import `--target=wasm` / `--target=wasm32` との完全互換を維持しつつ、OS システムコール／標準入出力／時刻・仮想 I/O を JS ホスト関数（`env.*` Import Section）へフック・仮想化するターゲットを追加する。
2. **純粋 Scheme による WAT テキストプレビュー出力（`--emit-wat`）**:
   外部ツール（`wasm2wat` 等）不要で、出力される Wasm32 モジュールと同一構造の人間可読な WebAssembly Text Format（`.wat`）を併出可能にする。
3. **ブラウザ・Node.js 共通のゼロ依存 JS ホストシム（`proteus-wasm-host.js`）**:
   線形メモリ境界チェック・出力上限防御・UTF-8 デコードを備えた軽量 ES Module を切り出し、後続 [Issue #1189](1189-build-browser-playground-for-proteus-lang-org-site.md)（ブラウザ Playground UI）の直接の実行基盤として共用可能にする。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-13 (型付き機械語 LIR・2層 Dialect・ABI & バックエンド)](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-22 (言語ワークベンチ・PEG・Direct Cogen 設計書)](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 前提・先行 Issue（Closed）:
  - [#1140 (Zero-dep C99 経由 Wasm32/WASI 輸出パイプライン・`wasm_linker.scm`)](closed/1000-1499/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md)
  - [#1141 (ネイティブ Wasm32 バックエンド `src/backends/wasm/` ＆ 組み込み DSL パッケージ)](closed/1000-1499/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)
- 後続連携 Issue:
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](1189-build-browser-playground-for-proteus-lang-org-site.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 変更対象ファイル
- [ ] [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)（`:wasm-js` Import Section 出力・`num-imports` オフセット一元管理・I/O スタブ合成・`--emit-wat` 連携）
- [ ] [src/backends/wasm/170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm)（`:wasm-js` モード時の `(%syscall)` 最小サブセット降下・標準入出力プリミティブ配線）
- [ ] [src/backends/wasm/170a_wasm_stackifier.scm](../../src/backends/wasm/170a_wasm_stackifier.scm)（必要に応じ WAT 出力と共有するブロック構造ヘルパの整理）
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)（`--target=wasm-js` / `--target=wasm32-js`・`--emit-wat <path>` オプション解析・ヘルプ追記）
- [ ] [src/driver/jit.scm](../../src/driver/jit.scm)（必要に応じ統一 CLI `build` / `export` からのオプション転送整合確認）
- [ ] [examples/export/wasm/README.md](../../examples/export/wasm/README.md)（`--target=wasm-js` および `--emit-wat` の実行手順追記）
- [ ] [mk/sources.mk](../../mk/sources.mk)（`BACKEND_MULTI_TOOLS_PASSES` に `src/backends/wasm/170c_wasm_wat.scm` を追加）
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk), [Makefile](../../Makefile)（`lint_sexpr` 対象リストへ `src/backends/wasm/170c_wasm_wat.scm` を追加、`test_wasm_js_e2e` ターゲット登録）

### 新設予定ファイル
- [ ] `src/backends/wasm/170c_wasm_wat.scm`（新設：純粋 Scheme WAT テキスト出力器）
- [ ] `examples/export/wasm/proteus-wasm-host.js`（新設：ブラウザ・Node.js 共通ゼロ依存 JS ホストシム ES Module）
- [ ] `examples/export/wasm/test_wasm_js.mjs`（新設：Node.js 上での `:wasm-js` 実行・I/O キャプチャ・境界エラー検証スクリプト）
- [ ] `tests/backend/test_wasm_js_e2e.sh`（新設：外部ツールチェーン遮断ビルド・0-import 互換・`--emit-wat`・`test_wasm_js.mjs` E2E テスト）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1188-implement-wasm-js-host-abstraction-and-wat-preview-backend`

> **制約**: 追加・変更する全 `.scm` ファイルは [scripts/lint_sexpr.scm](../../scripts/lint_sexpr.scm) 規約（2 引数 `+` / `*`、`car`/`cdr` 第一級利用禁止、Zero Gauche 依存）を遵守する。また `BACKEND_MULTI_TOOLS_PASSES` 配下で opt-in とし、既存のネイティブ ELF64 / C99 / 0-import `--target=wasm` コード生成には一切差分を与えない（`make check_scheme_no_diff` 0 diff）。

### 4.1 `:wasm-js` プラットフォーム抽象化契約（Import Section 設計）

1. **ターゲット分岐の厳密分離**:
   - [src/driver/driver.scm](../../src/driver/driver.scm) のターゲット判定 4 箇所（lines 329, 2223, 2307, 2382）に `wasm-js` / `wasm32-js` を追加し、ヘルプ表記（line 544）も同期する。
   - [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) では既存 `build-wasm32-module-bv` のシグネチャを後方互換ラッパとして維持しつつ、内部本体を `(build-wasm32-module-bv-opts prog gc-mode host-mode)`（`host-mode`: `'standalone` | `'wasm-js`）へ拡張する。
   - 既存 `--target=wasm` / `--target=wasm32`（既定 `'standalone`）では **Section 2（Import Section）を一切出力せず、0-import バイト完全互換** を維持する。
   - `--target=wasm-js`（エイリアス `--target=wasm32-js`、内部 `'wasm-js`）時のみ、以下の最小 `env` モジュール Import Section を出力する：

| Import 名 | Wasm シグネチャ | 用途 |
| :--- | :--- | :--- |
| `env.proteus_host_write` | `(fd: i32, ptr: i32, len: i32) -> i32` | `fd=1` stdout / `fd=2` stderr 出力（線形メモリ `[ptr, ptr+len)`） |
| `env.proteus_host_read` | `(fd: i32, ptr: i32, len: i32) -> i32` | `fd=0` stdin 読込（線形メモリ `[ptr, ptr+len)` へ最大 `len` バイト書込） |
| `env.proteus_host_clock_ns` | `() -> i64` | 単調増加クロック（実行時間・ベンチマーク計測用） |
| `env.proteus_host_io` | `(op: i32, arg0: i32, arg1: i32, arg2: i32) -> i32` | 将来の仮想ネットワーク／仮想 KV I/O 拡張フック |

2. **関数インデックスオフセット一元管理**:
   - WebAssembly 仕様上、インポート関数は関数インデックス空間の先頭 `0 .. num-imports - 1` を占有する。
   - [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) の関数登録器（`reg-fn!` / `fn-idx-map` / `elem-sec` / ヘルパ関数スロット `f-trap`〜`f-mul-ovf`）およびセクション結合部（lines 979–1054）に `num-imports` オフセットを一元適用し、呼出インデックスのずれを構造的に防止する。

### 4.2 LIR 標準入出力 ＆ `(%syscall)` 降下（`170b_wasm_isel.scm`, `170_backend_wasm.scm`）

1. **標準入出力ランタイムスタブの `:wasm-js` 合成**:
   - `proteus_write_char`, `proteus_emit_byte`, `proteus_flush`, `proteus_flush_stderr`, `proteus_read_char`, `proteus_peek_char` を線形メモリ上の I/O バッファ＋`env.proteus_host_write` / `env.proteus_host_read` 呼出で実装する。
   - 整数演算（`(+ 1 1)` 等）、条件分岐、関数呼出、ローカル変数、再帰、`display` / `newline` を含む最小 Scheme プログラムが単体で `.wasm` にコンパイル・実行・出力表示できることを確認する。
2. **`(%syscall)` 最小 POSIX サブセットの仮想化（[170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm)）**:
   - [170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm) の `%syscall` オペコード分岐と I/O ランタイム呼出降下を `host-mode` 引数で分岐実装する。
   - `'wasm-js` モード時の `(%syscall)` は、以下を対応ホスト関数へ降下する：
     - `0` (`read`) → `env.proteus_host_read`
     - `1` (`write`) → `env.proteus_host_write`
     - `60` (`exit`) / `231` (`exit_group`) → 終了処理 / trap（または将来ホスト exit 通知）
     - `228` (`clock_gettime`) → `env.proteus_host_clock_ns` で `timespec` 構造体へ書込
   - 未対応または不定 syscall 番号は **Fail-Closed**（`:wasm-standalone` ではコンパイル時明示エラー、`:wasm-js` では未対応番号に対して `unreachable` trap または明示エラー）とし、サイレントな無視を許さない。

### 4.3 純粋 Scheme WAT テキストプレビュー出力（`src/backends/wasm/170c_wasm_wat.scm` / `--emit-wat`）

1. **CLI 仕様・公開 API**:
   - [driver.scm](../../src/driver/driver.scm) line 896 付近のオプションパーサに `--emit-wat <path>` / `--emit-wat=<path>` を追加し、line 1321 付近の `cli-out-file` 拡張子自動判定に `.wat` を追加する（ヘルプ表記 line 544 付近も更新）。
   - `src/backends/wasm/170c_wasm_wat.scm`（新設）に公開関数 `build-wasm32-wat-string` および `emit-wasm32-wat-file!` を定義し、[mk/sources.mk](../../mk/sources.mk) の `BACKEND_MULTI_TOOLS_PASSES` と [mk/test_compiler.mk](../../mk/test_compiler.mk) の `lint_sexpr` 対象リストに登録する。
   - 出力パスは既存の `diagnostic-safe-output-path?` で検証する（CWE-22）。
2. **生成仕様**:
   - `build-wasm32-module-bv` と同一の中間表現・セクション情報（`type`, `import`, `func`, `table`, `memory`, `global`, `export`, `elem`, `code`, `data`）から、外部ツール不要で人間可読な `.wat` テキストを生成する。
   - 最低限、全 `import` / `export` シグネチャ、`memory` ページ数、グローバル定義、および各関数のスタック化済み命令列がバイナリと一致すること。

### 4.4 共通 JS ホストシム（`examples/export/wasm/proteus-wasm-host.js`）

1. **公開 API（ゼロ依存 ES Module）**:
   ```js
   export function createProteusHost({
     memory,            // WebAssembly.Memory (instantiate 後に setMemory(instance.exports.memory) も可)
     stdin = "",        // string | Uint8Array
     onStdout = null,   // (text: string) => void
     onStderr = null,   // (text: string) => void
     maxOutputBytes = 1024 * 1024,
   })
   ```
   - 戻り値 `{ imports, setMemory, getStdout, getStderr, reset }` を提供し、`WebAssembly.instantiate(mod, host.imports)` にそのまま渡せる設計とする。
2. **安全設計**:
   - すべての `ptr` / `len` について `ptr >= 0`, `len >= 0`, `ptr + len <= memory.buffer.byteLength` を検証し、境界外は `-1`（`EFAULT` 相当）を返却（CWE-125/787）。
   - `maxOutputBytes` 超過時は例外またはエラーコード `-1` で出力フラッドを遮断（CWE-400）。
   - `TextDecoder` / `TextEncoder` のみを使用し、`eval` / `new Function` / `innerHTML` / Node.js 固有 API への必須依存を持たせず、ブラウザと Node.js の双方で無改変動作させる。

### 4.5 脅威モデルとセキュリティ要件

- **CWE-125 / CWE-787（境界外読み書き）**: JS ホストシムの `proteus_host_write` / `proteus_host_read` における厳密な線形メモリ範囲・負値・オーバーフロー検証、および既存 `proteus_wasm_heap` 境界チェックの維持。
- **CWE-400（リソース枯渇）**: ホストシム側の `maxOutputBytes` 上限、および Wasm 側バンプヒープ上限 `%hlim` 枯渇時 `unreachable` trap。
- **CWE-22 / CWE-78（パストラバーサル / コマンドインジェクション）**: 外部プロセス起動ゼロ（`PATH=/nonexistent` 検証）と、`--emit-wat` / `-o` 出力パスに対する `diagnostic-safe-output-path?` 検証。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `proteus build --target=wasm-js`（および `--target=wasm32-js`）が外部ツールチェーン遮断環境（`PATH=/nonexistent`）で `env` インポート付きの有効な `.wasm` を生成し、`WebAssembly.validate` を通過すること。
- [ ] Node.js + `examples/export/wasm/proteus-wasm-host.js` 上で、`(+ 1 1)`、条件分岐、ローカル変数、再帰関数、`display` / `newline`、および `mini_rules` 評価器が正しく実行・標準出力キャプチャできること。
- [ ] `--emit-wat <path>`（および `-o <path>.wat`）が外部ツールなしで人間可読な `.wat` を生成し、バイナリ側の `import` / `export` 構成と一致すること。
- [ ] 既存の `--target=wasm`（0-import 固定・バイト完全互換）、`--target=wasm-via-c`、ネイティブ ELF64 / C99 バックエンド、および R7RS テスト（923/923）に一切の回帰がないこと。
- [ ] [examples/export/wasm/README.md](../../examples/export/wasm/README.md) に `--target=wasm-js` と `--emit-wat` の利用手順が追記され、全 `.md` リンクが相対パスのみであること。
- [ ] 以下の必須品質ゲートがすべて PASS すること:
  - [ ] `make verify_zero_gauche`
  - [ ] `make lint_sexpr` & `make test_lint_sexpr`
  - [ ] `make test_r7rs_traceability`
  - [ ] `make check_scheme_no_diff`（0 diff）
  - [ ] `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）
  - [ ] `make -j4 jit cng vm`
  - [ ] `make test_wasm_native_e2e`
  - [ ] `make test_wasm_via_c_e2e`
  - [ ] `make test_wasm_js_e2e`
  - [ ] `make test_r7rs_aot`（923/923）
  - [ ] `make test_fast`
  - [ ] `bash .githooks/pre-commit`
