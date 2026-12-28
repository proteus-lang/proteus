---
ID: 1317
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] C99 セキュリティ SAST ルールパック拡張（memcpy/sizeof・NULL・UAF/二重解放・realloc・除算/乗算・注入系） (ID: 1317)

## 1. 概要 / Summary
[Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) の宣言的 SAST ルールエンジンおよび `sema` / [dataflow.scm](../../src/core/dataflow.scm) の解析事実（型・定数範囲・CFG 到達情報・テイント）を活用し、実 C99 コードベースへの波及効果が最も高いメモリ安全・整数安全・注入系ルールパックを整備する。

対象ルール群：
- `SAST-CWE-120-MEMCPY`（`memcpy`/`memmove`/`memset`/`strncpy` の宛先サイズ超過・`sizeof(ptr)` 誤用）
- `SAST-CWE-476-NULL-DEREF`（`malloc`/`calloc`/`realloc`/`fopen` 戻り値の NULL 未検査参照）
- `SAST-CWE-415-416-UAF`（同一 CFG 内の `free(p)` 後参照および二重 `free`）
- `SAST-CWE-401-REALLOC`（`p = realloc(p, n)` 失敗時のリークパターン）
- `SAST-CWE-369-DIVZERO`（定数 0 除算・未検証テイント値の除算／剰余）
- `SAST-CWE-457-UNINIT`（MIR SSA 到達定義に基づく未初期化ローカル読出）
- `SAST-CWE-190-ALLOC-MUL`（未検査 `malloc(n * sz)` の乗算オーバーフロー）
- `SAST-CWE-78-CMD-INJ`（`system`/`popen`/`exec*` への非リテラル・テイント文字列渡し）
- `SAST-CWE-22-PATH-TRAV`（`fopen`/`open` への未検証テイントパス流入）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.2, §10.4）
  - [Issue #1295 (IR 検証 Phase V3: C99 sema 型付き AST / Self-SAST 監査)](./closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1315 (C99 sema 後 Self-SAST の構造体メンバ配列・memcpy 長さ・単純ループ境界検査拡充)](./1315-c99-sema-sast-struct-array-memcpy-and-loop-bound-audit.md)
  - [Issue #1316 (宣言的 S 式 SAST ルールベースエンジン基盤)](./1316-declarative-sast-rule-engine-and-external-rule-packs.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [dataflow.scm](../../src/core/dataflow.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)
- [ ] [test_c99_sema_sast_v3.sh](../../tests/c99/test_c99_sema_sast_v3.sh)
- [ ] [test_self_sast.scm](../../tests/compiler/test_self_sast.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1317-c99-security-sast-rule-pack`

> （`polish-issue` フェーズで詳細化予定）

1. [Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) のルールエンジン上へ、まず誤検知リスクの極めて低いルール（`sizeof(ptr)`・`p = realloc(p, n)`・定数 0 除算・`malloc` NULL 未検査・`system` 非リテラル等）を優先実装する。
2. [dataflow.scm](../../src/core/dataflow.scm) に軽量な関数内状態事実（freed / nullable / uninit / tainted）を追加し、UAF・二重 `free`・未初期化読出・`fopen` パストラバーサルを低オーバーヘッドで検出できるようにする。
3. 実 C99 コードベース（Lua 5.4.7 等の既存テスト入力）で False Positive 0 件を確認しつつ、全ルールの正例/負例および SARIF 2.1.0 出力を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 上記 C99 セキュリティルール群が宣言的ルールパックとして実装され、正例/負例テストが 100% PASS すること
- [ ] 既存 C99 テスト群（Lua 5.4.7 等）で False Positive が 0 件であること
- [ ] `make test_c99_sema_sast_v3`・`make test_self_sast`・`make test_c99_large_tu_budget`・`make lint_sexpr`・`BOOTSTRAP_JOBS=2 ./bootstrap.sh` が PASS すること
