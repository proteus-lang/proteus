---
ID: 1135
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 「30分で検証付き小言語を作る」トップレベル DSL チュートリアル (examples/dsl/) ＆ 統一 proteus サブコマンド導線の整備 (ID: 1135)

## 1. 概要 / Summary
現在リポジトリ最上位の `examples/` 配下には [`examples/tcp/`](../../examples/tcp/) と [`examples/http/`](../../examples/http/) のみが配置され、ワークベンチ実例は [`src/workbench/examples/cti_ql.scm`](../../src/workbench/examples/cti_ql.scm)（16 KB）に埋没している。また CLI も複数バイナリ（`proteus`, `proteus-cng`, `proteus-vm`, `proteus-cc`, `proteus-cogen`）が並列露出している。本 Issue では約 20 行の PEG 文法と約 40 行のステージ多相評価器から専用コンパイラ・Zero-libc ELF を導出するトップレベル看板チュートリアル `examples/dsl/mini_rules/`（「30分で検証付き小言語を作る」＋60秒デモ）を新設し、後方互換を保った統一サブコマンド体系 `proteus <run|build|cogen|verify|cc|export>` を整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §5.2 (「30分で検証付き小言語を作る」最短オンボーディング導線 ＆ 統一 CLI)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#52-30分で検証付き小言語を作る最短オンボーディング導線--統一-cli)
  - [DSN-33-22 (言語ワークベンチ設計書)](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [REQ-01 (REQ-FR-05, REQ-FR-08)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `examples/dsl/mini_rules/` (`rules.peg`, `rules_interp.scm`, `sample.rules`, `README.md` 新設)
- [ ] [examples/README.md](../../examples/README.md)
- [ ] `docs/guide_dsl_workbench.md`（新設）
- [ ] [docs/README.md](../README.md), [MNG-01-document_ledger.md](../processes/MNG-01-document_ledger.md)
- [ ] [driver.scm](../../src/driver/driver.scm), [cli_common.scm](../../src/driver/cli_common.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry`

1. （`polish-issue` にて `proteus <subcommand>` ディスパッチ仕様・`mini_rules` サンプル構成・検証スクリプト・DoD を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `examples/dsl/mini_rules/` が新規構築され、`Now` インタプリタ実行 → `proteus cogen` 導出 → AOT ELF 生成の全手順が E2E テストで自動検証されること。
- [ ] `proteus run` / `build` / `cogen` / `verify` サブコマンドが既存の個別バイナリ・フラグ互換性を壊さず動作すること。
- [ ] `docs/guide_dsl_workbench.md` および関連台帳（`MNG-01`, `docs/README.md`）が相対パスのみで同期されていること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
