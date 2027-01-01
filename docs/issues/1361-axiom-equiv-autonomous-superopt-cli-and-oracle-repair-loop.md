---
ID: 1361
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom equiv 自律 AI スーパーオプティマイザ CLI（proteus --superopt）＆ optimize-with-oracle 反例フィードバック反復ループ基盤 (ID: 1361)

## 1. 概要 / Summary
現行の [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm) および [driver.scm](../../src/driver/driver.scm) には、すでに作成済みの静的パッチバンドルファイルを検証する `--superopt-verify <file>` が実装されている（[Issue #1043](./closed/1000-1499/1043-build-profiler-driven-verified-lir-patch-superopt-pipeline.md)）。

しかし、NoCompiler 型ワークフローの醍醐味である **「ホット関数抽出 → 候補探索器／AI エージェントによる LIR 書き換え提案 → VM Prefilter＋TCB 証明＋統計ベンチゲート → 失敗時の具体反例 `(diagnostic ...)` 即時返却 → 最大 K 回リトライ → 証明済みパッチ自動保存」** を自律的に回すライブオーケストレータ（`proteus --superopt` CLI および `(optimize-with-oracle ...)` エンジン）がまだ未実装である。

本 Issue では、特定の AI ベンダーに依存しない標準 S 式プロトコル（ローカル探索器・スクリプト・外部 AI エージェントのいずれも接続可能）上で動く自律スーパーオプティマイザ反復ループを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1043 (Profiler-Driven Verified LIR Patch Superopt Pipeline)](./closed/1000-1499/1043-build-profiler-driven-verified-lir-patch-superopt-pipeline.md)
  - [Issue #1137 (Unify Axiom AI Repair Protocol & Cogen Differential Oracle)](./closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)
  - [prefilter.scm](../../src/axiom/equiv/prefilter.scm)
- 連携 Issue:
  - [Issue #1356 ((proteus axiom equiv) R7RS 汎用ライブラリ化)](./closed/1000-1499/1356-proteus-axiom-equiv-standalone-r7rs-library-api.md)
  - [Issue #1346 (Axiom PCO の O4/O5・Superopt 全面接続)](./closed/1000-1499/1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)
  - [Issue #1348 (Axiom 信頼境界仕様 ＆ 統一 AI 自己修復 (diagnostic ...) プロトコル)](./closed/1000-1499/1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/axiom/superopt_loop.scm`（新規：非 TCB 反復探索＆反例フィードバックオーケストレータ）
- [ ] [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)
- [ ] [prefilter.scm](../../src/axiom/equiv/prefilter.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] `tests/axiom/test_axiom_superopt_loop.sh`（新規：擬似 AI エージェントによる誤パッチ→反例修復→受理 E2E テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1361-axiom-equiv-autonomous-superopt-cli`

> （`polish-issue` フェーズで詳細化予定）

1. 非 TCB の `src/axiom/superopt_loop.scm` に `(optimize-with-oracle orig-fn proposer-proc opts)` を実装する。1 試行ごとに `Stage 1 (VM Prefilter)` → `Stage 2 (TCB Equiv + Meets + SecurityCheck + 4-Stage Audit)` → `Stage 3 (任意統計ベンチゲート)` を実行し、失敗時は VM 再現済み反例モデル・失敗 Cut-point・制約ヒント入り `(diagnostic ...)` を提案器へ返して最大 `--max-rounds`（既定 8、CWE-400 上限）まで自動修復させる。
2. `proteus --superopt --fn <name> --proposer-cmd <exec> --out-patch <path>`（ゼロシェル `process-exec`・CWE-22/CWE-78 防御付き）と、外部プロセス不要で動く内蔵軽量列挙スーパーオプティマイザ（2〜4 命令の分岐レス・ビットトリック探索）を提供する。
3. 「1 回目に意図的なオーバーフロー誤パッチを提出 → 反例 `((%rdi . #xffffffffffffffff) (%rsi . 1))` を受け取って 2 回目で正当パッチへ自己修復 → `:equiv-verified` 封印＋実コード適用」を自動検証する E2E テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus --superopt` および `(optimize-with-oracle ...)` で、誤候補に対する反例フィードバック→自動再試行→正当候補の `:equiv-verified` 受理までが E2E で完走すること
- [ ] 悪意ある・破損した・偽造シール入り候補を提出する非信頼提案器に対しても、TCB カーネルが 100% Fail-Closed 拒否し、最大試行回数超過で安全に終了すること
- [ ] ゼロシェル実行（`process-exec`）および CWE-22/CWE-78/CWE-400 負例テストがすべて PASS すること
- [ ] `make test_axiom_superopt_pipeline`、`make test_ai_repair_protocol`、`make verify_kernel_boundary`、`./bootstrap.sh` がすべて PASS すること
