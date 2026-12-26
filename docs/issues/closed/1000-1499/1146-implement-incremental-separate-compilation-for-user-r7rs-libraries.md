---
ID: 1146
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-21
---

# [FEAT/ENH] ユーザー R7RS define-library プロジェクト向け分割コンパイル・増分ビルド（.sbi / .o 依存解決）基盤の実装 (ID: 1146)

## 1. 概要 / Summary
現在 [`src/driver/c_driver.scm`](../../../../src/driver/c_driver.scm)（C99 側）とコンパイラ本体のモジュラービルド（14 モジュール）は `.sbi` メタデータと分割 `.o` による増分ビルドを備えているが、一般の Scheme ユーザーコードの `--target-elf` コンパイル経路（[`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)）は推移的 `(import ...)` を毎回単一ソースへ結合展開していた。

本 Issue では既存の `.sbi v2` バイナリエンジン・モジュール分割コード生成・内蔵静的 ELF64 リンカを統合し、[DSN-33-11](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) / [DSN-33-12](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) に基づいて、ユーザー定義 `(define-library ...)` モジュール単位の `.sbi` + `.o` 分割コンパイル・依存 DAG 解決・Early Cutoff 増分キャッシュリンクを実装した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-11 (多言語フロントエンド ＆ .sbi キャッシュアーキテクチャ)](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-12 (階層型パス ＆ 分割コンパイル基盤)](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-25 (統一 `proteus build` 導線)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [REQ-01 (REQ-FR-01, REQ-FR-08)](../../../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [sbi.scm](../../../../src/core/sbi.scm) — IR 種別 `*sbi-ir-lib-iface* = 6` の追加、`sbi-atomic-write-bytes!`、`sbi-compute-lib-iface-hash`、`sbi-make-lib-iface`、`sbi-lib-iface-ref`、`sbi-write-lib-iface!`、`sbi-read-lib-iface-validated`。
- [x] [module_header.scm](../../../../src/core/module_header.scm) — `sys-mkdir`/`sys-rename`/`sys-getpid` および新規 `sbi.scm` / `010_library.scm` 公開シンボル登録。
- [x] [010_library.scm](../../../../src/frontends/scheme/010_library.scm) — 既存モノリシック展開 `desugar-libraries-and-imports` を無変更維持し、`*lib-read-files-hook*`、`collect-user-library-dag`、`desugar-single-library-with-ifaces`、`desugar-main-with-ifaces`、`lib-rename-syntax-rules-form` を追加。
- [x] [driver.scm](../../../../src/driver/driver.scm) — `--incremental` / `--no-incremental`（`--monolithic`）/ `--cache-dir <dir>` / `--build-stats`、`PROTEUS_BUILD_CACHE_DIR`、および `run-incremental-elf-build!` 増分ビルドオーケストレータ実装。
- [x] [jit.scm](../../../../src/driver/jit.scm) — `proteus build` サブコマンド既定転送へ `--incremental` を統合（明示 `--no-incremental`/`--monolithic`/`--target=` 指定時は尊重）。
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) — 2-split `build/proteus-fast` の欠落していた #1139/#1140/#1141 Synapse/Wasm `include` 8 本を `mk/sources.mk` と同期し、`make test_split_link` を回復。
- [x] [test_incremental_library_build.sh](../../../../tests/compiler/test_incremental_library_build.sh) — 全 10 グループの分割コンパイル・増分キャッシュ・Early Cutoff・破損復旧・セキュリティ E2E スイート新設。
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) — `test_incremental_library_build` ターゲット追加。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1146-implement-incremental-separate-compilation-for-user-r7rs-libraries`

### 4.1 `.sbi v2` R7RS ライブラリインターフェース形式 (`src/core/sbi.scm`)
既存 `.sbi v2` ヘッダ（マジック `USBI`・バージョン `2`・全体 SHA-256・`deps` セクション）を再利用し、IR 種別 `*sbi-ir-lib-iface* = 6`（`'lib-iface`）を追加した。ペイロードは `schema`, `lib-name`, `module-id`, `abi-fp`, `sld-path`, `include-deps`, `direct-imports`, `exports`, `exported-syntax-forms`（ソース位置除去済み）, `interface-hash`, `obj-sha256` を保持し、`<path>.tmp.<pid>` + `sys-rename` による原子書込と 4 重検証（全体 SHA-256、`abi-fp`、ソース/`include` 鮮度、`direct-imports` & `.o` SHA-256）を実装した。

### 4.2 依存 DAG 探索・分離展開 (`src/frontends/scheme/010_library.scm`)
モノリシック展開 `desugar-libraries-and-imports` は無変更のまま、`collect-user-library-dag`（循環依存検出 `[R7RS §5.6.1]`、深度上限 `64`、数上限 `256`、後順序トポロジカルソート）、`desugar-single-library-with-ifaces`、`desugar-main-with-ifaces` を追加した。`lib-rename-syntax-rules-form` により、エクスポートされたマクロが非公開のモジュール内ヘルパーを安全に参照できる。

### 4.3 増分ビルドオーケストレータ (`src/driver/driver.scm` & `src/driver/jit.scm`)
`--incremental` / `--no-incremental` / `--cache-dir` / `--build-stats` および `PROTEUS_BUILD_CACHE_DIR` をサポートし、`proteus build` の既定動作へ統合した。外部ユーザーライブラリが 0 個のプログラムではキャッシュディレクトリを作成せず通常経路へフォールバックする。依存実装のみ変更されて `interface-hash` が不変の場合は下流ライブラリを `early-cutoff` でスキップし、`main` + トポロジカル順の依存 `.o` 群 + `proteus_stdlib_gc.o` を内蔵静的リンカで結合する。

### 4.4 セキュリティ脅威モデル (Threat Model)

| CWE ID | 脅威・攻撃面 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-22** | `--cache-dir`、`PROTEUS_BUILD_CACHE_DIR`、`.sbi` 記録 `dep-path`、`include` 経由のディレクトリトラバーサル／任意ファイル上書き | `diagnostic-safe-output-path?`・`sbi-safe-dep-path?`・`root-floor` 境界チェックを適用し、NUL・`\`・越境 `..` を即時拒否。 |
| **CWE-345 / CWE-354** | 改ざん・破損・部分書込された `.sbi` / `.o` のサイレント再利用 | `.sbi` 全体 SHA-256、`abi-fp` 一致、全ソース/`include` 依存 SHA-256、`obj-sha256` 検証を必須化し、不整合時はフェイルセーフ再コンパイル。 |
| **CWE-377 / CWE-59** | 一時キャッシュファイルの破損残存・書込先脱出 | 同一ディレクトリ内 `<name>.tmp.<pid>` へ書込後に `sys-rename` で原子置換。 |
| **CWE-674 / CWE-400** | 循環 `define-library` インポート、過大な依存グラフ | 循環インポート即時エラー、依存探索深度上限 `64`、ライブラリ数上限 `256`、`*sbi-max-bytes*`（64 MiB）上限を強制。 |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 複数のユーザー `(define-library ...)`（ダイヤモンド DAG・`include`・`define-record-type`・`define-syntax` 再エクスポート含む）を持つプロジェクトを `proteus build` / `--incremental` で分割コンパイル・静的リンクでき、`--no-incremental` 一括コンパイル版と同一実行結果を返すこと。
- [x] 変更のないライブラリモジュールの再コンパイルがスキップされ（`compiled=0`）、実装変更のみでは Early Cutoff が働き、ソース・`include`・依存インターフェース・ABI・キャッシュ破損変更時のみ正確に再ビルドされること。
- [x] 循環インポート、CWE-22 パストラバーサル、`--cache-dir` 不正パスがフェイルクローズで拒否されること。
- [x] `tests/compiler/test_incremental_library_build.sh`（`make test_incremental_library_build`）および `make test_split_link` が PASS すること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make test_fast`, `bash .githooks/pre-commit` をすべて PASS すること。

---

## 6. 実装・検証結果サマリー

### 主な確認事項・付随修正
- **既存 `compiler_entry.scm` の欠落 include 同期**: `make test_split_link` 実行時に `build/proteus-fast`（2-split バイナリ）が既存の `#1139`/`#1140`/`#1141` 由来の Synapse/Wasm include 8 本（`pass_{helpers,split_planes,check_affine,fbip}.scm`, `wasm_linker.scm`, `170{a_wasm_stackifier,b_wasm_isel,_backend_wasm}.scm`）を欠いていたため、`mk/sources.mk` と同期して `make test_split_link` および `make test_lib_cache_and_split_aot` の完全 PASS を確認した。
- **非公開ヘルパー参照マクロのサポート**: 分離コンパイル時は `lib-rename-syntax-rules-form` がテンプレート内のライブラリ内シンボルをマングル名へ書き換えるため、エクスポートされたマクロから非公開ヘルパーを安全に呼び出せる（Group 10 で検証）。

### 検証結果
- `make test_incremental_library_build`: **PASS**（全 **10 / 10** グループ：ダイヤモンド DAG 同値性・`.init_array` 初期化順 `a b c`・`proteus build` 既定増分・ウォームキャッシュ `compiled=0 cached=3`・実装変更 Early Cutoff `compiled=1 cached=2 early-cutoff=2`・`include` 変更・マクロ変更波及 `compiled=3 cached=0`・破損 `.o`/`.sbi` 自動復旧・循環依存 `[R7RS §5.6.1]` 拒否・CWE-22 `--cache-dir` 拒否・0 ライブラリ時キャッシュ未作成・非公開ヘルパー参照マクロ）
- `make test_split_link`: **PASS**（2-split `Hello from split-linked Proteus!579`、最小カーネル分割リンク `SPLIT-OK:126` `312,360 B` vs mono `447,032 B`）
- `make test_lib_cache_and_split_aot`: **PASS**（all sections）
- `make verify_zero_gauche`: **PASS**
- `make lint_sexpr`: **PASS**（536 files balanced）
- `make test_lint_sexpr`: **PASS**（27 tests）
- `make test_r7rs_traceability`: **PASS**（168 `.sld`, 67 `.scm`）
- `make check_scheme_no_diff`: **PASS**（0 diff lines, baseline=`f677c9a`）
- `./bootstrap.sh`: **PASS**（全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF ビット完全一致、`stage2-modular == stage3-modular` SHA-256: `db455a42819ba4f5cdd9bd1b5a5cdb3e241ce2dde7d950888c4a562a7dc858fe`）
- `make -j4 jit cng vm`: **PASS**
- `make test_fast`: **PASS**（C99 PCH/O2 E2E 18/18, runtime 27/27, in-memory pipeline 6/6 含む）
- `bash .githooks/pre-commit`: **PASS**
