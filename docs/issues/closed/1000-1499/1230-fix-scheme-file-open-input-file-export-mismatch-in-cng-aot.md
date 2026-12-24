---
ID: 1230
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-24
---

# [BUG/SEC] open-input-file / open-binary-input-file / call-with-input-file / with-input-from-file の R7RS §6.13.1 file-error 送出統一と全実行系パリティ修正 (ID: 1230)

## 1. 概要 / Summary
当初 [Issue #1220](1220-integrate-srfi-35-conditions-with-r7rs-exception-objects.md) 検証時に報告された `open-input-file` の `#f` 返却問題について全 7 実行モードを実機調査した結果、**単なる `lib/scheme/file.sld` のエクスポート不整合ではなく、`lib/core/port.scm` 本体と各実行系ラッパ間の 4 重の不整合**であることが判明した。

### 全 7 実行モード実測マトリクス（存在しないパス指定時, 修正前 `develop` `a6d415c`）

| 手続き | `proteus` | `--no-jit` | `proteus-vm` | `proteus-cng` | `cng -X frozen-modules=off` | `cng --pure-aot` | AOT ELF (`proteus build`) |
| --- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `open-input-file` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error`（※マクロ迂回） | **`(returned #f)`** |
| `open-binary-input-file` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` | **`(returned #f)`** | **`(returned #f)`** |
| `call-with-input-file` | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** |
| `with-input-from-file` | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** | **汎用 `error`** |
| `open-output-file` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` |
| `open-binary-output-file` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` |
| `delete-file` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` | `file-error` |

- 修正後は全 7 実行モード × 全 9 項目（第一級 `(apply open-input-file ...)` および非文字列 `(open-input-file 123)` を含む **63/63**）ですべて `file-error` を送出することを確認済み。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `develop` (`a6d415c`)
- Primary Files: `lib/core/port.scm`, `src/driver/jit.scm`, `lib/core/eval.scm`
- Reference: [1220-integrate-srfi-35-conditions-with-r7rs-exception-objects.md](1220-integrate-srfi-35-conditions-with-r7rs-exception-objects.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [port.scm](../../../../lib/core/port.scm) — **主修正**: `open-input-file`（L242）と `open-binary-input-file`（L261）を R7RS §6.13.1 準拠（非文字列入力 Fail-Closed 検証＋`fd < 0` 時 `(raise (list 'file-error ... filename))`）へ統一、重複定義 `%r7rs-open-input-file`（L289–L291）を削除し L257 を `open-input-file` への薄いエイリアスに整理、`call-with-input-file`（L629）と `with-input-from-file`（L638）を `open-input-file` 直接呼出（`file-error` 伝播）へ簡素化
- [x] [jit.scm](../../../../src/driver/jit.scm) — `*cng-r7rs-core-prelude*`（L800–L802）の `(define-syntax open-input-file ...)` マクロハック撤廃（第一級手続き性回復）、静的キープリストに `open-input-file` 追加、内部ファイル読込 L1441 / L1918 を `(guard (ex (else #f)) (open-input-file ...))` へ移行
- [x] [eval.scm](../../../../lib/core/eval.scm) — L1425–L1433 の冗長クロージャラッパを `(cons 'open-input-file open-input-file)` / `(cons 'open-binary-input-file open-binary-input-file)` へ SSOT 簡素化、内部ロード L1872 / L4082 を `guard` 保護
- [x] 内部非送出プローブ呼出箇所の `guard` 保護（16 箇所）:
  - [x] [010_library.scm](../../../../src/frontends/scheme/010_library.scm)（L437）
  - [x] [driver.scm](../../../../src/driver/driver.scm)（L1441）
  - [x] [cli_common.scm](../../../../src/driver/cli_common.scm)（L843）
  - [x] [vm_main.scm](../../../../src/driver/vm_main.scm)（L74）
  - [x] [ucng_cache.scm](../../../../src/driver/ucng_cache.scm)（L1335）
  - [x] [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)（L2419）
  - [x] [diagnostic.scm](../../../../src/core/diagnostic.scm)（L435）
  - [x] [patch_apply.scm](../../../../src/axiom/equiv/patch_apply.scm)（L166）
  - [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)（L1152, L1295）
  - [x] [gen_interp_sbi.scm](../../../../scripts/gen_interp_sbi.scm)（L8）
  - [x] [r7rs_define_macro_loader.scm](../../../../tools/r7rs_define_macro_loader.scm)（L377）
- [x] [file.sld](../../../../lib/scheme/file.sld) & [r5rs.sld](../../../../lib/scheme/r5rs.sld) — 参照のみ（`lib/core/port.scm` 本体の R7RS 準拠化によりそのまま正しい手続きをエクスポート）
- [x] [test_file_port.scm](../../../../tests/r7rs/test_file_port.scm) — Group 7 `#1230` 追加（**`47/47`**）
- [x] [test_srfi_35.scm](../../../../tests/srfi/test_srfi_35.scm) — Section 7b `#1230` 追加（**`126/126`**）
- [x] [test_r7rs_aot_regressions.scm](../../../../tests/r7rs/test_r7rs_aot_regressions.scm) — Section 12 `#1230` 追加（Pure-AOT 回帰 **PASS**）
- [x] `bin/proteus-boot` および公開ハッシュ台帳 4 ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）を `./bootstrap.sh` + `make sync_public_claims` で同期

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

### 3.1 4 重の不整合構造
1. **`lib/core/port.scm` 本体（SSOT）が `#f` を返却し、重複定義が存在した**:
   - `open-input-file`（L242）および `open-binary-input-file`（L261）は `sys-open` 失敗時（`fd < 0`）に `file-error` を送出せず `#f` を返していた。
   - `%r7rs-open-input-file` が L257 と L289 に二重定義されていた。
2. **`call-with-input-file` / `with-input-from-file` が汎用 `error` を送出していた**:
   - [port.scm](../../../../lib/core/port.scm) L629–L633 および L638–L642 が `#f` 返却を受けて汎用 `(error ...)` を送出しており、全 7 モードで `file-error?` が `#f` となっていた。
3. **`lib/core/eval.scm` のインタプリタ限定ラッパ**:
   - L1425–L1433 が `eval` 環境登録時に独自クロージャでラップしていたため、`eval` / VM / CNG インタプリタ経路でのみ整合しているように見えていた。
4. **`src/driver/jit.scm` の `--pure-aot` 限定 `define-syntax` マクロハック**:
   - `*cng-r7rs-core-prelude*`（L800–L802）が `open-input-file` をマクロ迂回しており、第一級手続き性を壊し、`open-binary-input-file` と AOT ELF を取りこぼしていた。

### 3.2 リポジトリ全体コールサイト監査結果
- 既存の複数箇所（`driver.scm:1609`, `driver.scm:1262`, `elf64_builder.scm:1608`, `sbi.scm:707,1204`, `lint_sexpr_core.scm:1239`, `verify_r7rs_traceability_core.scm:226`, `socket.scm:303`）は既に `(guard (ex (else #f)) (open-*-input-file ...))` パターンを採用済み。
- 残り **16 箇所**の内部非送出プローブに同じ `guard` パターンを適用することで、新規 ABI シンボルを追加せず Stage 0 `bin/proteus-boot` 互換を保ったまま根治した。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `tests/srfi/test_srfi_35.scm` の `delete-file` 代替、`eval.scm` ラッパ、`jit.scm` マクロ迂回。
* **恒久対策 (Permanent Fix)**: `lib/core/port.scm` 本体を SSOT として R7RS §6.13.1 準拠（非文字列入力 Fail-Closed 検証＋`fd < 0` 時 `file-error` 送出）に統一し、重複・冗長ラッパ・マクロハックを撤廃。内部プローブ 16 箇所を `(guard (ex (else #f)) ...)` に統一。

### セキュリティ・品質リスク評価
- **CWE-252 / CWE-755**: 全 7 実行モードで確実に `file-error` を送出し、暗黙の `#f` 無視や例外型不一致を根絶。
- **CWE-20**: 非文字列ファイル名入力を Fail-Closed で拒否し `file-error` を送出。
- **Stage 0 ブートストラップ互換性**: 既存 `guard` 構文のみで保護したため安全に 3 段階不動点へ到達。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1230-fix-scheme-file-open-input-file-export`

1. `lib/core/port.scm` の SSOT 修正（`open-input-file`, `open-binary-input-file`, `%r7rs-open-input-file`, `call-with-input-file`, `with-input-from-file`）。
2. `src/driver/jit.scm` のマクロハック撤廃＋静的キープリスト追加、および `lib/core/eval.scm` の冗長ラッパ簡素化。
3. 内部非送出プローブ 16 箇所への `(guard (ex (else #f)) (open-input-file ...))` 適用。
4. 回帰テスト追加（`test_file_port.scm`, `test_srfi_35.scm`, `test_r7rs_aot_regressions.scm`）。
5. `./bootstrap.sh`・`make -j4 jit cng vm`・`make sync_public_claims`・全 7 モードプローブ・CLI 異常系・全品質ゲート検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 全 7 モード（`proteus`, `proteus --no-jit`, `proteus-vm`, `proteus-cng`, `proteus-cng -X frozen-modules=off`, `proteus-cng --pure-aot`, `./bin/proteus build` AOT ELF）で `open-input-file`・`open-binary-input-file`・`call-with-input-file`・`with-input-from-file`・`open-output-file`・`open-binary-output-file`・`delete-file` がすべて `file-error?` を満たす例外を送出すること
- [x] `(apply open-input-file '("/nonexistent"))` および `(let ((f open-input-file)) (f "/nonexistent"))` が `--pure-aot`・AOT ELF を含む全モードで `file-error?` を送出すること
- [x] 非文字列引数に対して `open-input-file` / `open-binary-input-file` が Fail-Closed で `file-error?` を送出すること
- [x] CLI 異常系（存在しないファイル指定時の `proteus` / `proteus-vm` / `proteus-cng` / `-l` / `build/lint_sexpr`）が未捕捉例外クラッシュではなく従来通りの clean なエラーメッセージ＋終了コード 1 を維持すること
- [x] `test_file_port`（`47/47`）・`test_srfi_35`（`126/126`, 6 経路 + AOT ELF）・`test_srfi_159`（`77/77` + 5 経路 + AOT ELF）・`test_srfi_extended`（`21/21`）・`test_r7rs_aot`（`923/923` + Section 12）・`test_cli_diagnostics`（`12/12`）・`test_passes`・`test_fast`・`check_scheme_no_diff`（0 diff）がすべて PASS すること
- [x] `./bootstrap.sh`（`stage2-modular == stage3-modular`）・`make sync_public_claims` & `make verify_public_claims`・`make verify_zero_gauche`・`make lint_sexpr`（`659` files）・`make test_lint_sexpr`（`27/27`）・`make test_r7rs_traceability`（`196 .sld` + `84 .scm`）・`make verify_pages`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results
- **全 7 実行モード × 9 項目プローブ検証**: **63/63 PASS**（`proteus`, `proteus --no-jit`, `proteus-vm`, `proteus-cng`, `proteus-cng -X frozen-modules=off`, `proteus-cng --pure-aot`, AOT ELF）
- **CLI 異常系検証（5 コマンド）**: すべて clean なエラーメッセージ・終了コード `1`・未捕捉例外 `0` 件 — **PASS**
- **回帰テスト**:
  - `test_file_port`: **47 passed, 0 failed**
  - `test_srfi_35` (`proteus` / `proteus-vm`): **126 passed, 0 failed**（+ 6 経路 & AOT ELF PASS）
  - `test_srfi_159`: **77 passed, 0 failed** + 5 経路 + AOT ELF **PASS**
  - `test_cli_diagnostics`: **12 passed, 0 failed**
  - `test_srfi_extended`: **21/21 PASS**（6 interpreter modes + AOT ELF）
  - `test_r7rs_aot`: **923/923 PASS** (`14.69s`) + Pure-AOT Regression Suite (incl. `#1230` Section 12) **PASS**
- **3 段階ブートストラップ不動点**:
  - `./bootstrap.sh`: **PASS**（全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致、`stage2-modular == stage3-modular`）
  - `bin/proteus-boot`: SHA-256 `8dc0d5b937bf9c5e95c6a3bd3e76c88af3bc2adde62ba0d42a0a7a8623d49775`, **`10,812,432 B`**
- **品質ゲート**:
  - `verify_zero_gauche` / `lint_sexpr` (`659` files) / `test_lint_sexpr` (`27/27`) / `test_r7rs_traceability` (`196 .sld` + `84 .scm`): **PASS**
  - `check_scheme_no_diff`: **0 diff lines** (`baseline=a6d415c`)
  - `sync_public_claims` / `verify_public_claims` / `test_fast` / `test_verify_regression` (`73/73`) / `verify_pages`: **PASS**
