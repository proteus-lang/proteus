---
ID: 1163
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 190 コルーチンジェネレータ（coroutine-generator / define-coroutine-generator）の実装 (ID: 1163)

## 1. 概要 / Summary

現状部分サポート（`△`）となっている R7RS-large Orange / Hypnos Docket 仕様 **SRFI 190（Coroutine Generators）** を完全サポートする。
既存のファーストクラス継続 `call/cc` および SRFI 158 ジェネレータ基盤（[`lib/core/generator.scm`](../../lib/core/generator.scm)）を活用し、`coroutine-generator`、`define-coroutine-generator`、および衛生的な `yield` 構文を標準提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 190）
  - [SRFI 190 公式仕様](https://srfi.schemers.org/srfi-190/srfi-190.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`lib/core/generator.scm`](../../lib/core/generator.scm)
- [ ] `lib/srfi/190.sld`（新規）
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 190 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1163-implement-srfi-190-coroutine-generators`

1. （`/polish-issue` フェーズで既存の `make-coroutine-generator` との統合および動的パラメータ化 `yield` 設計を策定）
   - `syntax-rules`（およびパラメータ化された `yield` バインディング）を用いて `coroutine-generator` / `define-coroutine-generator` を実装する。
   - ネストしたコルーチンや `dynamic-wind` との併用安全性を確保し、`(srfi 190)` として全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 190)` の `coroutine-generator` / `define-coroutine-generator` / `yield` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] ネストしたコルーチン・無限生成を含む SRFI 64 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 190 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
