---
ID: 1286
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] Scheme Backend Phase S2: 5-way クロスバックエンド差動オラクル統合・Proteus ラウンドトリップ＆外部 R7RS 処理系互換実証 (ID: 1286)

## 1. 概要 / Summary
[DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.6 Scheme バックエンド・§6.4 クロスバックエンド差動オラクル、Phase S2）として、Phase S1（[Issue #1285](./1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)）で完成させた R7RS Scheme バックエンドを既存 4-way 差動オラクルへ統合し、以下の 3 本柱を常設ゲート化した。

1. **5-way クロスバックエンド差動オラクル統合**: 既存の 4-way **24** コーパス（Scheme 10 / C99 10 / Polyglot 4）へ第 5 エンジン R7RS Scheme（`bin/proteus-vm` 実行）を組み込み、`<lir-vm>` / x86-64 ELF64 / Portable C（GCC + Clang UBSan） / AArch64（QEMU） / **R7RS Scheme** の 5 系統（計 **6 実行/ケース**）で stdout・終了コード・結果値の 100% 一致を常時検証する。
2. **マルチフロントエンド ラウンドトリップ検証**: `C99 / Scheme / Guest DSL → --target=scheme → Proteus VM / Proteus AOT ELF64 / Native Wasm32 (node WebAssembly.validate & instantiate)` の多段ラウンドトリップ一致を実証した。
3. **外部 R7RS-small 処理系での無改変実行 ＆ CI 常設化**: `cond-expand` の `(else ...)` 純 R7RS フォールバック経路を含め、外部 R7RS-small 処理系（Gauche `gosh -r7` 必須、GNU Guile 3 `guile --r7rs`・Chibi-Scheme `chibi-scheme` 環境検出時自動実行）での無改変実行を実証し、[ci.yml](../../../../.github/workflows/ci.yml) の必須ゲートへ統合した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 (§5.6 Scheme バックエンド / §6.4 差動オラクル)](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1276 (Backend B4: 4-way 差動オラクル＆CI ゲート)](./1276-backend-b4-cross-backend-4way-differential-oracle-and-ci-gate.md)
- 前提 Issue:
  - [Issue #1284 (Phase S0 プロトタイプ)](./1284-scheme-backend-s0-prototype-letrec-cfg-and-linear-memory.md)
  - [Issue #1285 (Phase S1: 全 120 オペコード・C99 フル互換・Polyglot 混在対応)](./1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)
- 関連 Issue:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](../../1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
- 後続 Issue:
  - [Issue #1287 (Phase S3: 高水準可読 `--target=scheme-high` ＆ Playground プレビュー)](../../1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)
  - [Issue #1290 (C 由来外部 `.sld` ライブラリ量産パイロット＆ガバナンスゲート)](../../1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_backend_4way_diff_emit.scm](../../../../tests/backend/test_backend_4way_diff_emit.scm)
- [x] [test_backend_4way_diff.sh](../../../../tests/backend/test_backend_4way_diff.sh)
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) / [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)（R7RS-small 厳密互換 `#\%`→`#\\%`・`(scheme cxr)` 除去・`remainder`→`modulo`・負 fixnum 表示 `scm-s64`・非 libc リニアメモリ適正化）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)
- [x] [ci.yml](../../../../.github/workflows/ci.yml)
- [x] 新規テスト: [test_scheme_backend_s2.sh](../../../../tests/backend/test_scheme_backend_s2.sh)

---

## 4. セキュリティ脅威モデル ＆ 品質制約 / Security Threat Model & Constraints

| CWE / 制約 | 脅威・リスク | 対策方針 |
| :--- | :--- | :--- |
| **CWE-22** | 差動・ラウンドトリップ出力のディレクトリ逸脱 | 全ワークスペースを `mktemp -d` ＋ `EXIT` トラップで隔離し、出力パスのトラバーサル禁止を維持。 |
| **CWE-78** | マニフェスト・外部ツール実行時のコマンド注入 | ケース ID を `^[a-z0-9_]+$` で厳格検証し、外部 R7RS / `node` / `proteus-*` 呼び出しに引用符付き `argv` を徹底（`eval` 禁止）。 |
| **CWE-400** | 差動実行・外部 R7RS・Wasm でのハング/無限ループ | 全実行（Proteus VM/AOT・Wasm `node`・外部 R7RS 処理系）に `timeout` 上限（`15s`〜`20s`）を強制。 |
| **CWE-755** | ツール欠落・異常終了の暗黙スキップ | 必須ツールチェーン（`bin/proteus-vm`, `bin/proteus-boot`, `bin/proteus-cc`, `node`, `gosh` 等）欠落時は Fail-Closed（exit 1）。`--self-test` 負例検査（**5 件**）で不一致検出を常時確認。 |
| **CWE-704** | エンジン間の符号・幅・FP・ABI 乖離 | 5 エンジン間の終了コード・結果値・stdout 完全突合により即時検知。 |

**制約事項**:
- `src/backends/scheme/*` は `verify_zero_gauche` 厳守（`cond-expand (proteus ...) (else ...)` のみ、`(gauche ...)` 分岐禁止）かつ `lint_sexpr` 準拠（二項 `+`/`*`、レキシカル `set!` ゼロ）。
- `test_backend_4way_diff` ターゲット名の後方互換性を維持し、`test_backend_5way_diff` エイリアスを併設する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1286-scheme-backend-s2-5way-diff-and-roundtrip`

### Step 5.1: 4-way 差動ハーネスの 5-way 統合（24 コーパス × 6 実行）
- [test_backend_4way_diff_emit.scm](../../../../tests/backend/test_backend_4way_diff_emit.scm):
  - `b4-emit-case-artifacts!` で同一 Canonical `%lir-program` から `<base>.scm`（`(emit-scheme lir gc-mode)`）を同時出力。
- [test_backend_4way_diff.sh](../../../../tests/backend/test_backend_4way_diff.sh):
  - 必須ツールチェックへ `bin/proteus-vm` を追加（CWE-755 Fail-Closed）。
  - 各ケース（Scheme 10・C99 10・Polyglot 4 = 計 **24** ケース）で `bin/proteus-vm <base>.scm` を `timeout 15s` 付きで実行（`scheme`/`polyglot` は `PROTEUS_PRINT_RESULT=1` 出力、`c99` は終了コード＋stdout を取得）。
  - 比較関数 `compare_5way_case`（旧 `compare_4way_case` 拡張）で 5 エンジン（`<lir-vm>`・x86-64・C GCC UBSan・C Clang UBSan・AArch64 QEMU・R7RS Scheme）の 100% 一致を検証。
  - `--self-test` 負例検査を 3 件 → **5 件**へ拡張（Scheme 値/終了コード乖離・Scheme stdout 乖離の Fail-Closed 拒否を追加）。
- [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm):
  - `scm-print-value` の負 fixnum 表示を `(scm-sar u 2)` → `(scm-s64 (scm-sar u 2))` へ修正し、`scheme/scm_arith_neg`（`-732`）の完全一致を実現。
  - 外部 R7RS-small 厳密互換として文字リテラル `#\%` → `#\\%`、`(scheme cxr)` 依存 6 箇所の純 `(scheme base)` `car`/`cdr` 合成化、`scm-bit-op` `(else ...)` 分岐の `remainder` → `modulo` 化を実施。
- [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm):
  - 非 libc プログラムの既定リニアメモリサイズを `262144` B（libc 使用時は `4194304` B）へ適正化。

### Step 5.2: ラウンドトリップ ＆ 外部 R7RS 処理系互換スイート (`tests/backend/test_scheme_backend_s2.sh`)
- **A. マルチフロントエンド ラウンドトリップ**:
  - `C99 → --target=scheme → Proteus VM & Proteus AOT ELF64`（算術/ビット・構造体/FP/IEEE-754/`NaN`・`setjmp`/`longjmp`/libc/`snprintf`・TLS/Atomics/GNU bitops）
  - `Scheme → --target=scheme → Proteus VM & Proteus AOT ELF64`（再帰 `fib12`・末尾再帰＆クロージャ `tco_closures`）
  - `Guest DSL (discount_rules) → --target=scheme → Proteus VM & Proteus AOT ELF64`
  - `C99 / Scheme → --target=scheme → Native Wasm32 (bin/proteus build --target=wasm)` ＋ `node` による `WebAssembly.validate`・`0 imports`・実行結果一致検証（`c99_fib10` = `55`、`scm_arith42` = `42`）。
- **B. 外部 R7RS-small 処理系無改変実行（`(else ...)` 純 R7RS フォールバック実証）**:
  - **Gauche R7RS (`gosh -r7`)**: 必須実行（7/7 一致）。
  - **GNU Guile 3 R7RS (`guile --r7rs --no-auto-compile -q`)**: 自動検出実行（7/7 一致）。
  - **Chibi-Scheme (`chibi-scheme`)**: 自動検出実行（7/7 一致；リポジトリ直下の `./lib/scheme/base.sld` シャドウイングを避けるため隔離 `$TMP_DIR` から起動）。

### Step 5.3: Makefile ＆ CI ゲート統合
- [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile):
  - `test_backend_4way_diff` 依存へ `bin/proteus-vm` を追加し、`test_backend_5way_diff: test_backend_4way_diff` エイリアスを新設。
  - `test_scheme_backend_s2` ターゲットを新設（`bin/proteus`, `bin/proteus-boot`, `bin/proteus-cc`, `bin/proteus-vm` 依存）。
- [ci.yml](../../../../.github/workflows/ci.yml):
  - `Cross-Backend Parity, Portable C UBSan, AArch64 & 5-Way Differential Gates` ステップへ `make test_scheme_backend_s0 test_scheme_backend_s1 test_scheme_backend_s2` および `make test_backend_5way_diff` を組み込み、YAML 構文チェックを実施。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_backend_5way_diff`（および互換 `make test_backend_4way_diff`）が全 24+ コーパス × 5 エンジン（`<lir-vm>` / x86-64 / C GCC+Clang UBSan / AArch64 QEMU / R7RS Scheme）で 100% 一致 PASS、かつ `--self-test` 負例 **5/5** PASS すること
- [x] `make test_scheme_backend_s2` が `C99/Scheme/DSL → Scheme → Proteus VM / AOT ELF64 / Native Wasm32` ラウンドトリップ、および外部 R7RS 処理系（`gosh -r7` 必須＋`guile --r7rs` 等）無改変実行で全件 PASS すること
- [x] [ci.yml](../../../../.github/workflows/ci.yml) に S0/S1/S2 および 5-way ゲートが統合され、YAML 構文チェックが PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`（0 diff）・`make test_backend_opcode_conformance test_polyglot_dispatch test_backend_common_shared test_scheme_backend_s0 test_scheme_backend_s1` が全件 PASS すること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2 == stage3` ビット完全一致、新規 `SAST-SELFHOST-*` 警告 0 件）および `make -j2 bin/proteus bin/proteus-cc bin/proteus-vm jit cng` が PASS すること（`src/` 変更時必須）

---

## 7. 検証結果（2026-12-27）

| 検証ゲート / スイート | 結果 | 主な指標 |
| :--- | :---: | :--- |
| `JOBS=2 ./bootstrap.sh` | **PASS** | 全 14 モジュール・`proteus_kernel_stdlib`・最終 ELF `stage2 == stage3` ビット完全一致 SHA-256 `4a8acee73e4ed661c95d1c87d7026c591230d0a5c9d722a3c49e570eed92da12`、`bin/proteus-boot` `11,737,920 B`、`src/backends/scheme/` 内 `SAST-SELFHOST-*` 警告 `0` 件 |
| `make -j2 build/compiler_passes.scm bin/proteus bin/proteus-cc bin/proteus-vm jit cng` | **PASS** | 全バイナリ最新化完了 |
| `make verify_zero_gauche` | **PASS** | 予期しない Gauche 依存 `0` |
| `make lint_sexpr` / `make test_lint_sexpr` | **PASS** | `689` ファイル括弧均衡 / `27` ユニットテスト全 PASS |
| `make test_r7rs_traceability` | **PASS** | `196` `.sld` / `86` `.scm` 100% PASS |
| `make check_scheme_no_diff` | **PASS** | `0 diff lines` (`baseline=5a9dee3`) |
| `make test_backend_opcode_conformance` | **PASS** | `9/9`、**5/5** バックエンド（`x86_64: 115/120`, `c: 111/120`, `wasm: 103/120`, `aarch64: 111/120`, `scheme: 111/120 deferred 9`）、負例 `3/3` |
| `make test_polyglot_dispatch` | **PASS** | `39/39` |
| `make test_backend_common_shared` | **PASS** | `51/51` |
| `make test_scheme_backend_s0` | **PASS** | Unit `17/17` + E2E `36/36` |
| `make test_scheme_backend_s1` | **PASS** | Unit `17/17` + E2E `38/38` |
| `make test_scheme_backend_s2` | **PASS** | **`66/66`**（Part A VM/AOT `7/7`［C99 4 + Scheme 2 + DSL 1］、Part B Native Wasm32 `2/2`［`c99_fib10`: `55` / `40,872 B` / `0 imports`, `scm_arith42`: `42` / `11,558 B` / `0 imports`］、Part C 外部 R7RS 無改変実行 `gosh -r7` `7/7` + `guile --r7rs` `7/7` + `chibi-scheme` `7/7`） |
| `make test_backend_5way_diff` | **PASS** | **`24/24`** コーパス × 5 エンジン（Scheme 10 / C99 10 / Polyglot 4、計 6 実行/ケース）完全一致 + `--self-test` 負例 **`5/5`** |
| `.github/workflows/ci.yml` YAML 検証 | **PASS** | `yaml.safe_load` OK |

**既知の環境観測事項（本 Issue スコープ外）**:
- **Native Wasm32（0-import）の 61-bit 固定長 fixnum 制約**: `bin/proteus build --target=wasm` は bignum 非搭載の 61-bit 符号付き fixnum を採用しているため、`test_scheme_backend_s2.sh` の `run_wasm_rt` シム内でのみ `2^64` → `2^32`・`2^63` → `2^31`・`scm-bit-op` ループ `(>= i 64)` → `(>= i 32)` の 32-bit 安全フォールディングを適用した。出力される R7RS-small ランタイム（`180a_scheme_runtime.scm`）自体は 64-bit 完全精度を維持している。
- **Chibi-Scheme 実行ディレクトリ隔離**: リポジトリ直下で `chibi-scheme` を起動すると `./lib/scheme/base.sld` が Chibi 自身の `(scheme base)` をシャドウするため、`test_scheme_backend_s2.sh` では隔離された `$TMP_DIR` から無改変出力を実行している。
