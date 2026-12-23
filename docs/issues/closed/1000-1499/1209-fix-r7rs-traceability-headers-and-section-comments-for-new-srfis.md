---
ID: 1209
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [BUG/SEC] 新規 SRFI 14 `.sld` ファイルとコア 5 モジュールの R7RS トレーサビリティ検証エラー（19 件）修正 (ID: 1209)

## 1. 概要 / Summary
`develop` (`b49a8ff`) にて `make test_r7rs_traceability` および `bash .githooks/pre-commit` が 19 件のエラーで失敗し、CI（[ci.yml](../../../../.github/workflows/ci.yml)）の最初の静的検証ゲートをブロックしていた問題を解消した。

- `Traceability: docs/ref_r7rs_compliance.md` ヘッダ欠落: 14 `.sld` ファイル（#1155〜#1162）
- `;; §...` セクションコメント欠落: 5 `lib/core/*.scm` ファイル（#1155, #1158, #1160, #1161, #1162）

> **スコープ境界**: 本 Issue は CI ゲート即時復旧のため **コメント追記のみ** を行った。機能不具合である `(import (srfi 179))` の修正（`lib/srfi/179.sld` の `(include "../core/array.scm")` 補完および登録）は [1211-fix-srfi-179-library-import-and-cng-aot-segfault.md](../../1211-fix-srfi-179-library-import-and-cng-aot-segfault.md) に分離して扱う。

### 再現手順 / Steps to Reproduce
1. `develop` (`b49a8ff`) をチェックアウトする。
2. `make test_r7rs_traceability` または `bash .githooks/pre-commit` を実行する。
3. `[1/4] Auditing lib/**/*.sld Traceability headers...` で 14 件、`[2/4] Auditing lib/core/*.scm section comments...` で 5 件（計 19 エラー）が報告され、終了コード 1 / 2 で失敗することを確認する。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `develop` (`b49a8ff`)
- File: `lib/srfi/*.sld`, `lib/srfi/166/*.sld`, `lib/core/*.scm`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files

### 変更対象（Group A: ヘッダバナー未設定 `.sld` 6 ファイル）
- [x] [139.sld](../../../../lib/srfi/139.sld)
- [x] [179.sld](../../../../lib/srfi/179.sld)
- [x] [188.sld](../../../../lib/srfi/188.sld)
- [x] [210.sld](../../../../lib/srfi/210.sld)
- [x] [212.sld](../../../../lib/srfi/212.sld)
- [x] [213.sld](../../../../lib/srfi/213.sld)

### 変更対象（Group B: 既存ヘッダバナーあり `.sld` 8 ファイル）
- [x] [166.sld](../../../../lib/srfi/166.sld)
- [x] [base.sld](../../../../lib/srfi/166/base.sld)
- [x] [color.sld](../../../../lib/srfi/166/color.sld)
- [x] [columnar.sld](../../../../lib/srfi/166/columnar.sld)
- [x] [pretty.sld](../../../../lib/srfi/166/pretty.sld)
- [x] [show.sld](../../../../lib/srfi/166/show.sld)
- [x] [unicode.sld](../../../../lib/srfi/166/unicode.sld)
- [x] [178.sld](../../../../lib/srfi/178.sld)

### 変更対象（Group C: 番号付きセクション見出しあり `lib/core/*.scm` 2 ファイル）
- [x] [array.scm](../../../../lib/core/array.scm)
- [x] [bitvector.scm](../../../../lib/core/bitvector.scm)

### 変更対象（Group D: セクション見出し未設定 `lib/core/*.scm` 3 ファイル）
- [x] [id_props.scm](../../../../lib/core/id_props.scm)
- [x] [mv_srfi210.scm](../../../../lib/core/mv_srfi210.scm)
- [x] [show_srfi166.scm](../../../../lib/core/show_srfi166.scm)

### 参照のみ（変更不要）
- [verify_r7rs_traceability_core.scm](../../../../scripts/verify_r7rs_traceability_core.scm)
- [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)（§3.2 コーディング記法）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

[verify_r7rs_traceability_core.scm](../../../../scripts/verify_r7rs_traceability_core.scm) は以下の 2 規約を機械検証する。

1. **`[1/4] verify-sld-traceability-headers`（L345–L373）**:
   `lib/**/*.sld` を再帰走査し、UTF-8 部分文字列 `*trace-expected-sld-marker*`（`"Traceability: docs/ref_r7rs_compliance.md"`）の存在を必須とする。
2. **`[2/4] verify-scm-section-comments`（L375–L403）**:
   `lib/core/*.scm`（深度 0）を走査し、`%trace-bv-has-section-comment?`（L273–L290）で同一行内に `;;+.*§`（2 文字以上の `;` に続けて UTF-8 の `§` `#xC2 #xA7`）が存在することを必須とする。

**発生経緯**:
- 本日（2026-12-23）前半の SRFI 一括実装（Issue #1155〜#1162）のコミット時に `make verify_zero_gauche` / `make lint_sexpr` / `make test_lint_sexpr` のみが実行され、`make test_r7rs_traceability` および `.githooks/pre-commit` が未実行のままマージされた。
- Issue #1163（`lib/srfi/190.sld`）以降のコミットでは `Traceability:` ヘッダと `;; §...` コメントが付与されており、#1155〜#1162 の 14 `.sld`・5 `.scm` のみが未準拠として残存していた。

**セキュリティ・副作用評価**:
- 変更はすべてコメント行の追加・見出し接頭辞 `§` の付与に限定される。
- 新規入力経路・データフロー・実行時ロジック変更はなく、セキュリティリスクおよびコード生成・ABI への影響はゼロである。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 不要（コメント修正のみで低リスクかつ即時対応可能）。
* **恒久対策 (Permanent Fix)**: [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) §3.2 のハイブリッド方式に従い、対象 14 `.sld` に `Traceability: docs/ref_r7rs_compliance.md` ヘッダを、対象 5 `lib/core/*.scm` に `;; §...` / `;;; §...` セクションコメントを付与した。再発防止（ゲート実行漏れ・自動収集化）は [1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md](../../1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md) および `.githooks/pre-commit` / CI 運用で担保する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1209-fix-r7rs-traceability-headers-and-section-comments`

1. **Group A（ヘッダバナー未設定 `.sld` 6 ファイル）**:
   [190.sld](../../../../lib/srfi/190.sld) / [196.sld](../../../../lib/srfi/196.sld) の書式に合わせ、ファイル先頭に `;;; ===...` ヘッダブロック（`Library` / `Specification` / `Traceability: docs/ref_r7rs_compliance.md`）を追記した。
2. **Group B（既存ヘッダバナーあり `.sld` 8 ファイル）**:
   既存の先頭コメントバナー内（閉じの `;;; ===...` 行の直前）に `;;; Traceability: docs/ref_r7rs_compliance.md` を 1 行挿入した。
3. **Group C（番号付きセクション見出しあり `lib/core/*.scm` 2 ファイル）**:
   - ファイルヘッダバナー内に `;;; Traceability: docs/ref_r7rs_compliance.md` を追記し、既存の `;;; 1.` 〜 `;;; 5.` を `;;; §1.` 〜 `;;; §5.` へ更新した。
4. **Group D（セクション見出し未設定 `lib/core/*.scm` 3 ファイル）**:
   - ファイルヘッダバナー内に `;;; Traceability: docs/ref_r7rs_compliance.md` を追記し、`id_props.scm`（`§1`〜`§2`）・`mv_srfi210.scm`（`§1`〜`§3`）・`show_srfi166.scm`（`§1`〜`§3`）へセクション見出しコメントを挿入した。
5. **検証結果（2026-12-23）**:
   - コメントのみ差分確認: `PASS: comment-only diff verified across 19 files under lib/.`
   - `make verify_zero_gauche`: `[PASS] Zero Gauche dependency check passed.`
   - `make lint_sexpr`: `[PASS] S-expression parenthesis check passed for 552 file(s) (all balanced).`
   - `make test_lint_sexpr`: `[PASS] Ran 27 tests in lint_sexpr Scheme unit suite.`
   - `make test_r7rs_traceability`: `RESULT: 100% PASS (All Traceability & Diagnostic Criteria Met)`（195 `.sld` + 84 `.scm`）
   - `make test_verify_r7rs_traceability`: `[PASS] test_verify_r7rs_traceability: 9 unit tests passed.`
   - `bash .githooks/pre-commit`: `[PASS] Pre-commit gates passed.`
   - `make check_scheme_no_diff`: `[PASS] check_scheme_no_diff: 0 diff lines across 2 Scheme suites (baseline=b49a8ff).`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Group A / B の全 14 `.sld` ファイルのヘッダバナー内に `Traceability: docs/ref_r7rs_compliance.md` が追記されていること
- [x] Group C / D の全 5 `lib/core/*.scm` ファイルに `Traceability: docs/ref_r7rs_compliance.md` および `§` 付きセクションコメント（`;; §...` / `;;; §...`）が付与されていること
- [x] `git diff -- lib/` がコメント行のみの差分であり、コード・エクスポート・インポートに変更がないこと
- [x] `make test_r7rs_traceability` が `RESULT: 100% PASS (All Traceability & Diagnostic Criteria Met)` を出力すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_verify_r7rs_traceability` がすべて PASS すること
- [x] `bash .githooks/pre-commit` が終了コード 0 で PASS すること
- [x] `make check_scheme_no_diff` でコード生成差分が 0 件であること
