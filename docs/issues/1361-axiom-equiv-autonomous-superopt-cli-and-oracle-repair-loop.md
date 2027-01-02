---
ID: 1361
種別: Feature
優先度: High
ステータス: Open (In Progress)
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
  - [DSN-33-46 埋込み証明検証器 ＆ 関係的等価性検証アーキテクチャ](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1043 (Profiler-Driven Verified LIR Patch Superopt Pipeline)](./closed/1000-1499/1043-build-profiler-driven-verified-lir-patch-superopt-pipeline.md)
  - [Issue #1137 (Unify Axiom AI Repair Protocol & Cogen Differential Oracle)](./closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)
  - [prefilter.scm](../../src/axiom/equiv/prefilter.scm)
- 連携 Issue:
  - [Issue #1356 ((proteus axiom equiv) R7RS 汎用ライブラリ化)](./closed/1000-1499/1356-proteus-axiom-equiv-standalone-r7rs-library-api.md)
  - [Issue #1346 (Axiom PCO の O4/O5・Superopt 全面接続)](./closed/1000-1499/1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)
  - [Issue #1348 (Axiom 信頼境界仕様 ＆ 統一 AI 自己修復 (diagnostic ...) プロトコル)](./closed/1000-1499/1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)
  - [Issue #1358 (事前条件付き書き換え補題 DSL ＆ 健全性ゲート)](./closed/1000-1499/1358-axiom-equiv-guarded-rewrite-lemma-dsl-and-soundness-gate.md)
  - [Issue #1359 (パス別ハイブリッド翻訳検証モード --tv-pass)](./closed/1000-1499/1359-axiom-equiv-per-pass-hybrid-translation-validation-mode.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/axiom/superopt_loop.scm`（新規：非 TCB 反復探索＆反例フィードバックオーケストレータ）
- [ ] [mk/sources.mk](../../mk/sources.mk) — `COMPILER_BASE_PROOF` 非 TCB 領域へ `src/axiom/superopt_loop.scm` を追加
- [ ] [module_header.scm](../../src/core/module_header.scm) — `superopt_loop.scm` 公開 API シンボルをエクスポート
- [ ] [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm) — 封印済みパッチ保存ヘルパ（CWE-22 `%proof-safe-io-path?` 検査付き）連携
- [ ] [prefilter.scm](../../src/axiom/equiv/prefilter.scm) — Stage 1 VM Prefilter および反例再現クロスチェック連携
- [ ] [driver.scm](../../src/driver/driver.scm) — `--superopt` / `--fn` / `--proposer-cmd` / `--out-patch` / `--max-rounds` CLI 解析＆ゼロシェル `process-exec` 起動
- [ ] [c_driver.scm](../../src/driver/c_driver.scm) — 必要に応じたホット LIR 抽出連携
- [ ] [jit.scm](../../src/driver/jit.scm) — `%proteus-has-verify-flag?` へ `--superopt` 転送追加
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk) — `test_axiom_superopt_loop` ターゲット追加および `lint_sexpr` 配線
- [ ] `tests/axiom/test_axiom_superopt_loop.scm` / `tests/axiom/test_axiom_superopt_loop.sh`（新規：擬似 AI エージェントによる誤パッチ→反例修復→受理 E2E テスト）

> **注記（TCB ラチェット維持）**: TCB 4 ファイル（`kernel.scm`, `lrat_checker.scm`, `obs_spec.scm`, `security_check.scm`、計 `1473/1600` 行）は無変更とする。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1361-axiom-equiv-autonomous-superopt-cli`

### 4.1 脅威分析・セキュリティ要件 (Threat Model & Security Requirements)
| 脅威ベクトル | CWE | 対策・要件 |
| :--- | :---: | :--- |
| **コマンドインジェクション** | CWE-78 | `--proposer-cmd` はシェルを介さずゼロシェル `process-exec`（argv 配列）で直接起動し、メタ文字を含むコマンド文字列・未検証パスを拒否する。 |
| **パストラバーサル / 任意ファイル書込み** | CWE-22 | `--out-patch`・入力バンドル・診断一時ファイルすべてに `%proof-safe-io-path?` 検証を必須適用する。 |
| **無限ループ / 提案器 DoS** | CWE-400 | `--max-rounds` を `[1, 64]`（既定 8）にクランプし、1 ラウンドあたり VM fuel・BV conflict 上限・出力 S 式サイズ上限を強制する。 |
| **非信頼提案器による偽造シール・不正 IR** | CWE-807 / CWE-345 | 外部提案器から返る S 式に対して必ず `axiom-forged-ast?` / `proof-scan-for-forged-seal!` および `L_lir_core` スキーマ検査を実行し、TCB カーネル検証通過後のみ `:equiv-verified` を付与する。 |

### 4.2 ステップ別実装手順 (Step-by-Step Changes)
1. **非 TCB オーケストレータ `src/axiom/superopt_loop.scm` 新設**:
   - `(optimize-with-oracle orig-fn proposer-proc opts)`: 各試行で Stage 1（VM Prefilter）→ Stage 2（TCB Equiv + Meets + SecurityCheck + 4-Stage Audit）→ Stage 3（任意統計ベンチゲート）を実行。
   - 失敗時は VM 再現済み反例モデル・失敗 Cut-point・制約ヒント入りの統一 `(diagnostic ...)` を提案器へ返却し、最大 `--max-rounds` 回まで再試行。
   - 外部プロセス不要で動く内蔵軽量列挙スーパーオプティマイザ（2〜4 命令の分岐レス・ビットトリック探索）を同梱。
2. **ゼロシェル外部提案器アダプタ & CLI 統合（`driver.scm` / `jit.scm`）**:
   - `proteus --superopt --fn <name> --proposer-cmd <exec> --out-patch <path> [--max-rounds <N>]` を追加し、argv 配列の `process-exec` のみで外部提案器（スクリプト／AI エージェント）と S 式 JSON/S-expr 入出力を行う。
   - 受理時は `:equiv-verified` 封印付きパッチバンドルを `--out-patch` へ安全保存する。
3. **単体・E2E テスト作成（`tests/axiom/test_axiom_superopt_loop.scm` / `.sh`）**:
   - 1 回目にオーバーフロー誤パッチを提出 → 反例 `((%rdi . #xffffffffffffffff) (%rsi . 1))` を受信 → 2 回目で正当パッチへ自己修復 → `:equiv-verified` 封印・実適用までの E2E を自動検証。
   - 悪意ある・破損した・偽造シール入り候補に対する 100% Fail-Closed 拒否、最大ラウンド超過時の安全終了、CWE-22 / CWE-78 / CWE-400 負例テストを網羅。

> **セルフホスト制約**: 2 引数 `+` / `*` のみ、ローカル `set!` 禁止、`car` / `cdr` の第一級使用禁止、ドット可変長引数禁止、ゼロ Gauche 依存を厳守する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus --superopt` および `(optimize-with-oracle ...)` で、誤候補に対する反例フィードバック→自動再試行→正当候補の `:equiv-verified` 受理・パッチ出力までが E2E で完走すること
- [ ] 悪意ある・破損した・偽造シール入り候補を提出する非信頼提案器に対しても、TCB カーネルが 100% Fail-Closed 拒否し、最大試行回数超過で安全に終了すること
- [ ] ゼロシェル実行（`process-exec`）および CWE-22 / CWE-78 / CWE-400 負例テストがすべて PASS すること
- [ ] `make test_axiom_superopt_loop test_axiom_superopt_pipeline test_ai_repair_protocol verify_tcb_ratchet verify_kernel_boundary verify_zero_gauche lint_sexpr verify_md_links` がすべて PASS すること
- [ ] `./bootstrap.sh && make -j4 jit cng vm`（3-stage `stage2 == stage3`）、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression` がすべて PASS すること
