---
ID: 1320
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] コンパイラ自己健全性（不動点 Fuel・export 整合）および PEG 文法 ReDoS 検出 SAST ルールパック実装 (ID: 1320)

## 1. 概要 / Summary
Proteus 自身の開発品質・信頼性・処理時間安定性を高めるため、コンパイラソースおよび PEG 文法定義を対象とした自己健全性 SAST ルールパックを [Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) のルールエンジン上へ追加する。

対象ルール群：
- `SAST-PEG-001-REDOS`（PEG 文法内のネストした `*`/`+` 量指定子や指数バックトラック危険パターン・CWE-1333）
- `SAST-SELFHOST-007-EXPORT`（クロスモジュール参照シンボルの `module_header.scm` export 漏れ・[Issue #1310](./1310-static-module-header-export-checker-and-ssot-unification.md) 連携）
- `SAST-SELFHOST-008-FUEL`（コンパイラパス／最適化器内の不動点ループにおける反復上限 Fuel 欠落パターン・CWE-400）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.2）
  - [Issue #1310 (モジュールヘッダ二重管理解消とクロスモジュール export 静的整合性ゲート)](./1310-static-module-header-export-checker-and-ssot-unification.md)
  - [Issue #1316 (宣言的 S 式 SAST ルールベースエンジン基盤)](./1316-declarative-sast-rule-engine-and-external-rule-packs.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [ast.scm](../../src/peg/compiler/ast.scm)
- [ ] [optimizer.scm](../../src/peg/compiler/optimizer.scm)
- [ ] [c99.peg](../../src/peg/grammars/c99.peg)
- [ ] [test_self_sast.scm](../../tests/compiler/test_self_sast.scm)
- [ ] [test_peg_self_hosting.scm](../../tests/peg/test_peg_self_hosting.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1320-compiler-hygiene-and-peg-redos-sast`

> （`polish-issue` フェーズで詳細化予定）

1. [ast.scm](../../src/peg/compiler/ast.scm) / [optimizer.scm](../../src/peg/compiler/optimizer.scm) の PEG AST 上でネスト反復・空マッチ反復（CWE-1333）を検出する `SAST-PEG-001-REDOS` ルールを追加し、[c99.peg](../../src/peg/grammars/c99.peg) を含めた既存文法で健全性を確認する。
2. [Issue #1310](./1310-static-module-header-export-checker-and-ssot-unification.md) の静的 export 整合チェック結果を `SAST-SELFHOST-007-EXPORT` 診断規約（SARIF 2.1.0）へ統合する。
3. コンパイラパス内の再帰的不動点ループに反復上限（Fuel）が欠落していないかを検査する `SAST-SELFHOST-008-FUEL` を追加し、誤検知ゼロを確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `SAST-PEG-001-REDOS`・`SAST-SELFHOST-007-EXPORT`・`SAST-SELFHOST-008-FUEL` が宣言的ルールパックとして実装され、正例/負例テストが PASS すること
- [ ] 既存 `src/peg/grammars/` および `$(PASSES)` に対する監査で未解決違反・誤検知が 0 件であること
- [ ] `make test_self_sast`・`make self_sast`（`0 violation(s)`）・`make test_peg_self_hosting`・`make lint_sexpr`・`BOOTSTRAP_JOBS=2 ./bootstrap.sh` が PASS すること
