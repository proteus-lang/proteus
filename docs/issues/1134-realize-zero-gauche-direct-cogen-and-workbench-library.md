---
ID: 1134
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen (proteus-cogen) のスタブ・gosh 依存撤廃と実動作スタンドアロン AOT コンパイラ導出 ＆ (proteus workbench) 標準ライブラリ整備 (ID: 1134)

## 1. 概要 / Summary
現在 [`src/workbench/cogen.scm`](../../src/workbench/cogen.scm#L366-L458) の `synthesize-compiler-cli-source` および `run-cogen-cli` は、入力インタプリタ定義（`interp-text`）を解釈しないスタブ出力であり、`#!/usr/bin/env gosh`（Gauche 依存）を書き出す実装に留まっている。本 Issue ではスタブおよび `gosh` 依存を完全に撤廃し、PEG 文法＋ステージ多相評価器（`Now`/`Later` 辞書）から Tower Collapse 経由で実際にゲスト言語を LIR・ネイティブ ELF / C99 へコンパイルするスタンドアロン AOT コンパイラバイナリの導出と、標準ライブラリ `(proteus workbench)` および Dual Source Span 診断統合を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §2 (Direct Cogen × ステージ多相の実体化)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#2-柱-1-direct-cogen--ステージ多相の実体化dsn-33-22-ギャップ解消)
  - [DSN-33-22 §4 / §8.3 (言語ワークベンチ・Direct Cogen 設計書)](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-21 (ステージ多相メタコンパイラ ＆ 二村射影)](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [REQ-01 (REQ-FR-05)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [frame.scm](../../src/workbench/frame.scm)
- [ ] [diagnostic.scm](../../src/core/diagnostic.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `src/peg/compiler/` ([src/peg/peg.scm](../../src/peg/peg.scm))
- [ ] `lib/proteus/workbench/` (`stage.sld`, `frame.sld`, `workbench.sld` 新設)
- [ ] `tests/workbench/` 関連 E2E テスト

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1134-realize-zero-gauche-direct-cogen-and-workbench-library`

1. （`polish-issue` にて詳細実装ステップ・Dual Source Span 伝播設計・E2E 検証ケース・DoD を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `src/workbench/cogen.scm` からスタブ出力と `#!/usr/bin/env gosh` 依存を完全排除する。
- [ ] `.peg` 文法＋ステージ多相評価器から導出したコンパイラバイナリが、実際にゲストコードを Tower Collapse 経由でネイティブ ELF/C99 へコンパイル・実行できること。
- [ ] `(proteus workbench)` ライブラリ群と Dual Source Span 診断（人間向け＋`--diag-format=sexpr`）が動作すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を 100% PASS すること。
