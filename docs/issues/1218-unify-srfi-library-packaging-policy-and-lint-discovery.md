---
ID: 1218
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 実装配置ポリシー（外部 .sld 方式 vs PROTEUS_LARGE_LIBS 常駐）の統一と lint_sexpr 対象の自動収集化 (ID: 1218)

## 1. 概要 / Summary
本日実装された 21 SRFI のモジュール配置が以下 3 パターンに分裂している。

1. `PROTEUS_LARGE_LIBS` / `INTERP_LARGE_LIBS` 常駐 ＋ `.sld` 内で二重 `include`（`bitvector`, `id_props`, `mv_srfi210`, `show_srfi166`）
2. `PROTEUS_LARGE_LIBS` のみに登録され `.sld` の `include` が欠落（`array.scm`）
3. 外部 `.sld` の `(include "../core/...")` のみの純外部ライブラリ方式（#1164〜#1176 の 10 モジュール。`lint_sexpr` 対象リストから漏れている）

外部 `.sld` 方式へ統一しつつ、`lint_sexpr` の検査対象を `$(wildcard ...)` 等で自動収集化し、登録漏れとランタイム肥大化を構造的に防ぐ。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [1211-fix-srfi-179-library-import-and-cng-aot-segfault.md](1211-fix-srfi-179-library-import-and-cng-aot-segfault.md)
  - [1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md](1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [base.sld](../../lib/srfi/166/base.sld)
- [ ] [178.sld](../../lib/srfi/178.sld)
- [ ] [179.sld](../../lib/srfi/179.sld)
- [ ] [210.sld](../../lib/srfi/210.sld)
- [ ] [213.sld](../../lib/srfi/213.sld)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1218-unify-srfi-packaging-policy-and-lint-discovery`

1. （`/polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 対象 SRFI の配置ポリシーが外部 `.sld` 方式へ統一され、二重 `include` や常駐漏れが解消されていること
- [ ] `mk/test_compiler.mk` の `lint_sexpr` 対象が `lib/core/*.scm` / `lib/srfi/*.sld` / `lib/srfi/*/*.sld` を自動収集すること
