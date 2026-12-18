---
ID: 1175
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 194 乱数データジェネレータ（Random Data Generators）の実装 (ID: 1175)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 194（Random data generators）** を実装する。
すでに実装済みの SRFI 27（[`lib/core/random.scm`](../../lib/core/random.scm)）および SRFI 158（[`lib/core/generator.scm`](../../lib/core/generator.scm)）を基盤として、一様・正規・指数・ポアソン・幾何・ベルヌーイ・ジップ分布、複素数・真偽値・文字・文字列・重み付きサンプリング等の各種乱数ジェネレータを提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 194）
  - [SRFI 194 公式仕様](https://srfi.schemers.org/srfi-194/srfi-194.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/random_gen.scm`（新規）
- [ ] `lib/srfi/194.sld`（新規）
- [ ] [`lib/core/random.scm`](../../lib/core/random.scm)
- [ ] [`lib/core/generator.scm`](../../lib/core/generator.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 194 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1175-implement-srfi-194-random-data-generators`

1. （`/polish-issue` フェーズで Box-Muller 法・Zipf 逆変換等の数値アルゴリズムと `current-random-source` パラメータ設計を策定）
   - 既存 SRFI 27 `random-source` パラメータおよび `(scheme inexact)` 数学関数を活用して SRFI 194 全ジェネレータを実装する。
   - `(srfi 194)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 194)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] 決定論的シード固定による SRFI 64 ベースの SRFI 194 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 194 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
