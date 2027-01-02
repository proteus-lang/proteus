---
ID: 1361
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Axiom equiv 自律 AI スーパーオプティマイザ CLI（proteus --superopt）＆ optimize-with-oracle 反例フィードバック反復ループ基盤 (ID: 1361)

## 1. 概要 / Summary
現行の [patch_apply.scm](../../../../src/axiom/equiv/patch_apply.scm) および [driver.scm](../../../../src/driver/driver.scm) には、すでに作成済みの静的パッチバンドルファイルを検証する `--superopt-verify <file>` が実装されている（[Issue #1043](./1043-build-profiler-driven-verified-lir-patch-superopt-pipeline.md)）。

しかし、NoCompiler 型ワークフローの醍醐味である **「ホット関数抽出 → 候補探索器／AI エージェントによる LIR 書き換え提案 → VM Prefilter＋TCB 証明＋統計ベンチゲート → 失敗時の具体反例 `(diagnostic ...)` 即時返却 → 最大 K 回リトライ → 証明済みパッチ自動保存」** を自律的に回すライブオーケストレータ（`proteus --superopt` CLI および `(optimize-with-oracle ...)` エンジン）がまだ未実装である。

本 Issue では、特定の AI ベンダーに依存しない標準 S 式プロトコル（ローカル探索器・スクリプト・外部 AI エージェントのいずれも接続可能）上で動く自律スーパーオプティマイザ反復ループを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-46 埋込み証明検証器 ＆ 関係的等価性検証アーキテクチャ](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1043 (Profiler-Driven Verified LIR Patch Superopt Pipeline)](./1043-build-profiler-driven-verified-lir-patch-superopt-pipeline.md)
  - [Issue #1137 (Unify Axiom AI Repair Protocol & Cogen Differential Oracle)](./1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [patch_apply.scm](../../../../src/axiom/equiv/patch_apply.scm)
  - [prefilter.scm](../../../../src/axiom/equiv/prefilter.scm)
- 連携 Issue:
  - [Issue #1356 ((proteus axiom equiv) R7RS 汎用ライブラリ化)](./1356-proteus-axiom-equiv-standalone-r7rs-library-api.md)
  - [Issue #1346 (Axiom PCO の O4/O5・Superopt 全面接続)](./1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)
  - [Issue #1348 (Axiom 信頼境界仕様 ＆ 統一 AI 自己修復 (diagnostic ...) プロトコル)](./1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)
  - [Issue #1358 (事前条件付き書き換え補題 DSL ＆ 健全性ゲート)](./1358-axiom-equiv-guarded-rewrite-lemma-dsl-and-soundness-gate.md)
  - [Issue #1359 (パス別ハイブリッド翻訳検証モード --tv-pass)](./1359-axiom-equiv-per-pass-hybrid-translation-validation-mode.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [superopt_loop.scm](../../../../src/axiom/superopt_loop.scm)（新規：非 TCB 反復探索＆反例フィードバックオーケストレータ）
- [x] [mk/sources.mk](../../../../mk/sources.mk) — `COMPILER_BASE_PROOF` 非 TCB 領域へ `src/axiom/superopt_loop.scm` を追加
- [x] [module_header.scm](../../../../src/core/module_header.scm) — `superopt_loop.scm` 公開 API シンボルおよび `axiom-register-patch-prefilter!` をエクスポート
- [x] [prefilter.scm](../../../../src/axiom/equiv/prefilter.scm) / [equiv_compat.scm](../../../../lib/proteus/axiom/equiv_compat.scm) — Stage 1 VM Prefilter 自動登録および互換スタブ
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm) — SAST ルール `'AXIOM-SUPEROPT-FAIL`（`"CWE-345"`）登録
- [x] [driver.scm](../../../../src/driver/driver.scm) / [jit.scm](../../../../src/driver/jit.scm) — `--superopt` / `superopt` / `--fn` / `--in-lir` / `--proposer-cmd` / `--out-patch` / `--max-rounds` CLI 解析＆ゼロシェル `process-exec` 起動
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `test_axiom_superopt_loop_unit` / `test_axiom_superopt_loop` ターゲット追加および `lint_sexpr` / `IR_VERIFY_CORE_18_TARGETS` 配線
- [x] [test_axiom_superopt_loop.scm](../../../../tests/axiom/test_axiom_superopt_loop.scm) / [test_axiom_superopt_loop.sh](../../../../tests/axiom/test_axiom_superopt_loop.sh)（新規）

> **注記（TCB ラチェット維持）**: TCB 4 ファイル（`kernel.scm`, `lrat_checker.scm`, `obs_spec.scm`, `security_check.scm`、計 `1473/1600` 行）は無変更。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1361-axiom-equiv-autonomous-superopt-cli`

### 4.1 脅威分析・セキュリティ要件 (Threat Model & Security Requirements)
| 脅威ベクトル | CWE | 対策・要件 |
| :--- | :---: | :--- |
| **コマンドインジェクション** | CWE-78 | `--proposer-cmd` はシェルを介さずゼロシェル `process-exec`（argv 配列）で直接起動し、メタ文字・`..`・空白・不存在パスを拒否。 |
| **パストラバーサル / 任意ファイル書込み** | CWE-22 | `--out-patch`・入力 LIR・一時ファイルすべてに `%proof-safe-io-path?` 検証を必須適用。 |
| **無限ループ / 提案器 DoS** | CWE-400 | `--max-rounds` を `[1, 64]`（既定 8）にクランプし、応答 S 式サイズ上限（64 KiB）を強制。 |
| **非信頼提案器による偽造シール・不正 IR** | CWE-807 / CWE-345 | 外部提案器からの S 式に `axiom-forged-ast?` / `proof-scan-for-forged-seal!` および `L_lir_core` スキーマ検査を実行し、TCB カーネル検証通過後のみ `:equiv-verified` を付与。 |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `proteus --superopt` および `(optimize-with-oracle ...)` で、誤候補に対する反例フィードバック→自動再試行→正当候補の `:equiv-verified` 受理・パッチ出力までが E2E で完走すること
- [x] 悪意ある・破損した・偽造シール入り候補を提出する非信頼提案器に対しても、TCB カーネルが 100% Fail-Closed 拒否し、最大試行回数超過で安全に終了すること
- [x] ゼロシェル実行（`process-exec`）および CWE-22 / CWE-78 / CWE-400 負例テストがすべて PASS すること
- [x] `make test_axiom_superopt_loop test_axiom_superopt_pipeline test_ai_repair_protocol verify_tcb_ratchet verify_kernel_boundary verify_zero_gauche lint_sexpr verify_md_links` がすべて PASS すること
- [x] `./bootstrap.sh && make -j4 jit cng vm`（3-stage `stage2 == stage3`）、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression` がすべて PASS すること

---

## 6. 実装・検証サマリー / Implementation & Verification Summary
- `test_axiom_superopt_loop_unit`: **28 / 28 PASS**（`xor`/`add` 反例修復＋`equiv-proof` BV-CDCL/LRAT 封印＋Pass 133 適用、内蔵 `imul 2 -> shl 1` 探索、偽造シール `PROOF-CWE-807` / 破損候補 `AXIOM-PATCH-FAIL` / 秘密分岐漏洩拒否、CWE-78 / CWE-22 / CWE-400 負例）
- `bash tests/axiom/test_axiom_superopt_loop.sh`: **5 / 5 PASS**（擬似 AI エージェントが Round 0 誤パッチ → `AXIOM-EQUIV-CEX` 受信 → Round 2 正当パッチ自己修復＋保存、内蔵 `imul 2 -> shl 1`、CWE-78 / CWE-22 / CWE-400 CLI 拒否）
- 回帰 Axiom: `test_axiom_superopt_pipeline` **48 / 48**、`test_ai_repair_protocol` **PASS**
- `verify_tcb_ratchet`: **PASS**（`total=1473/1600 lines, 0 forbidden symbols` — TCB 4 ファイル無変更）
- `verify_kernel_boundary` / `verify_module_headers` / `verify_zero_gauche` / `lint_sexpr`（816 ファイル）: **PASS**
- 3-stage `./bootstrap.sh && make -j4 jit cng vm`: **PASS**（全 18 モジュール・`proteus_kernel_stdlib`・ELF 完全一致、SHA-256: `d38fff44fb7bdc01d745c81a26e0270497d917f9c1de97686d4ce0183f02fe03`、`16,050,672 B`）
- `./build/verify_public_claims --sync`: 同期済み
- `SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`: **PASS**（73 / 73 assertions）
