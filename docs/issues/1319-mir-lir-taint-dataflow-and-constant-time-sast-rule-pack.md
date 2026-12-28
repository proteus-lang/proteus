---
ID: 1319
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 共通 MIR / LIR データフロー・テイント連動および定数時間性 SAST ルールパック実装 (ID: 1319)

## 1. 概要 / Summary
共通 IR（`L_mir_ssa` / `L_lir_core`）上で動作する SAST ルールは、Scheme / C99 / ゲスト DSL の **全フロントエンドへ横断的に効く** という構造的強みがある。現在 [dataflow.scm](../../src/core/dataflow.scm) の `sast-analyze-mir-taint` と [security_check.scm](../../src/axiom/equiv/security_check.scm) の定数時間性検査（`AXIOM-SEC-003`）は存在するが、通常の `--self-sast` 宣言的ルール群へは十分に横展開されていない。

[Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) のルールエンジン上で以下の共通 IR テイント・定数時間性ルールパックを実装する：
- `SAST-TAINT-001-ALLOC-SIZE`（未検証・未封印テイント値の `%alloc` / `malloc` サイズ流入・CWE-789）
- `SAST-TAINT-002-INDEX`（下限/上限チェックなしテイント値の配列オフセット・`%load`/`%store` 流入・CWE-129）
- `SAST-TAINT-003-IND-CALL`（テイント値の `%call-indirect` 関数ポインタ流入・CWE-94）
- `SAST-CRYPTO-001-TIMING`（`:secret` テイント変数の `%jump-cond` / メモリアドレス計算流入・CWE-208）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.2.2, §11.3.5）
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1316 (宣言的 S 式 SAST ルールベースエンジン基盤)](./1316-declarative-sast-rule-engine-and-external-rule-packs.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [dataflow.scm](../../src/core/dataflow.scm)
- [ ] [security_check.scm](../../src/axiom/equiv/security_check.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [test_sast_dast_advanced.scm](../../tests/compiler/test_sast_dast_advanced.scm)
- [ ] [test_self_sast.scm](../../tests/compiler/test_self_sast.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1319-mir-lir-taint-and-timing-sast-rules`

> （`polish-issue` フェーズで詳細化予定）

1. `sast-analyze-mir-taint` の格子情報に `:secret` タグと境界検証済みサニタイザ事実（`*proof-seal-cap*` 検証済み `:bounds-checked` 含む）を接続する。
2. `SAST-TAINT-001〜003` および `SAST-CRYPTO-001-TIMING` を宣言的ルールとして登録し、Scheme / C99 両経路の `--self-sast` で動作させる。
3. [test_sast_dast_advanced.scm](../../tests/compiler/test_sast_dast_advanced.scm) および [test_self_sast.scm](../../tests/compiler/test_self_sast.scm) に正例（検証済みサニタイズ・定数時間選択）と負例（各テイント流入・秘密分岐）を追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `SAST-TAINT-001〜003` および `SAST-CRYPTO-001-TIMING` が Scheme / C99 両フロントエンド由来の共通 IR に対して機能すること
- [ ] 検証済み `%proof-seal` または明示境界チェック経由の正当コードは抑制され、未検証テイント／秘密分岐は確実に拒否されること
- [ ] `make test_sast_dast_advanced`・`make test_self_sast`・`make self_sast`（`0 violation(s)`）・`make lint_sexpr`・`BOOTSTRAP_JOBS=2 ./bootstrap.sh` が PASS すること
