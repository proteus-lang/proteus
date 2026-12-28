---
ID: 1316
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 宣言的 S 式 SAST ルールベースエンジン基盤（ゼロ eval・head-tag 単一走査融合・外部ルールパック対応） (ID: 1316)

## 1. 概要 / Summary
現在の [sast.scm](../../src/core/sast.scm) は検出ロジックを `define-attopass` 内に手続きとして直書きしており、ルール拡充に伴って肥大化・保守コスト増大を招きやすい。一方で Proteus はすでに `head-tag` ディスパッチ融合（`define-attopass-suite`）、`sema` 型情報、[dataflow.scm](../../src/core/dataflow.scm) のテイント解析、および `*proof-seal-cap*`（[proof_verifier.scm](../../src/axiom/proof_verifier.scm)）による証明事実を備えている。

これらコンパイラ事実（Fact）に対して **ゼロ `eval`・CWE-400 Fuel 上限付き** の宣言的 S 式ルールエンジン（`(define-sast-rule ...)`・外部ルールパック読込・Proof-Guided Suppression・SARIF 2.1.0 / `fix-hint` 統合）を構築し、コンパイラ本体とセキュリティ／品質ルールパックを疎結合化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.2, §10.5.1）
  - [Issue #1295 (IR 検証 Phase V3: C99 sema 型付き AST / Self-SAST 監査)](./closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
- 後続ルールパック:
  - [Issue #1315 (C99 sema 後 Self-SAST バッファ境界検査拡充)](./1315-c99-sema-sast-struct-array-memcpy-and-loop-bound-audit.md)
  - [Issue #1317 (C99 セキュリティ SAST ルールパック)](./1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md)
  - [Issue #1318 (Polyglot FFI / Wasm / ネットワーク境界 SAST ルールパック)](./1318-polyglot-ffi-wasm-and-network-boundary-sast-rule-pack.md)
  - [Issue #1319 (MIR / LIR テイント・定数時間性 SAST ルールパック)](./1319-mir-lir-taint-dataflow-and-constant-time-sast-rule-pack.md)
  - [Issue #1320 (コンパイラ自己健全性・PEG ReDoS SAST ルールパック)](./1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [dataflow.scm](../../src/core/dataflow.scm)
- [ ] [diagnostic.scm](../../src/core/diagnostic.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm)
- [ ] [test_self_sast.scm](../../tests/compiler/test_self_sast.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1316-declarative-sast-rule-engine`

> （`polish-issue` フェーズで詳細化予定）

1. **宣言的ルールスキーマ**: `id` / `cwe` / `severity` / `target-ir` / `head-tags` / `:match`（ワイルドカード `?x`・反復 `...`） / `:where`（固定安全述語） / `:suppress-if-sealed` / `message` / `fix-hint` を備えたデータ駆動 S 式ルール形式を定義する。
2. **Fail-Closed 安全評価器**: 外部ルールファイルに対する `eval` を完全禁止（CWE-94 防御）し、固定組み込み述語（`type-is?`, `tainted?`, `const-int?`, `const-<`, `sealed?`, `in-loop?` 等）＋ステップ Fuel 上限（CWE-400 防御）＋安全なパス検証（CWE-22 防御）で評価する。
3. **単一走査 `head-tag` 融合＆出力統合**: 登録ルールを `head-tag` でインデックス化して `O(N)` 単一走査に融合し、既存 [diagnostic.scm](../../src/core/diagnostic.scm) の SARIF 2.1.0 および `(ast-path / fix-hint)` 出力へ統一接続する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] ゼロ `eval`・CWE-400 Fuel 上限・CWE-22 パス検証付きの宣言的 S 式ルールエンジンが実装され、`head-tag` 単一走査で評価されること
- [ ] `:suppress-if-sealed`（`*proof-seal-cap*` 検証済み）による Proof-Guided Suppression および偽造封印拒否（`PROOF-CWE-807`）が PASS すること
- [ ] 外部ルールパック読込（例：`--sast-rules=<path>` / `--sast-only` 方針含む）の正例/負例テスト・SARIF 2.1.0 出力テストが PASS すること
- [ ] `make test_self_sast`・`make self_sast`（`0 violation(s)`）・`make test_c99_large_tu_budget`・`make lint_sexpr`・`BOOTSTRAP_JOBS=2 ./bootstrap.sh` が PASS すること
