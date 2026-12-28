---
ID: 1315
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] C99 sema 後 Self-SAST（Phase V3）の構造体メンバ配列・memcpy 長さ・単純ループ境界検査拡充 (ID: 1315)

## 1. 概要 / Summary
[Issue #1295](./closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md) で [sast.scm](../../src/core/sast.scm) の `sast-audit-c99-ast` を実 `sema` 型付き AST（`c-fn-ref`, `c-str-val`, `c-unop neg`, `c-implicit-cast`）へ完全対応させたが、現状の検査は定数配列添字 OOB や危険 API 呼び出し中心である。

本 Issue では (1) 構造体メンバ固定長配列の定数 OOB、(2) `memcpy`/`memmove`/`strncpy` の第 3 引数サイズと宛先配列長の静的整合性、(3) 単純 `for`/`while` ループの誘導変数境界チェックを [dataflow.scm](../../src/core/dataflow.scm) と連携して拡充する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)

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
Target Branch: `feat/1315-c99-sema-sast-buffer-audit`

> （`polish-issue` フェーズで詳細化予定）

1. 型付き AST 上で `struct.member[const]` / `ptr->member[const]` のメンバ配列長を解決し、定数 OOB（CWE-125/787）を診断する。
2. `memcpy` / `memmove` / `strncpy` 呼び出しに対し、宛先（またはコピー元）が既知サイズ配列かつ第 3 引数が定数・解析済み上限のときにサイズ超過（CWE-120/787）を検出する。
3. 単純カウンタループの配列添字上限を `dataflow.scm` の区間解析と連携して検証し、SARIF 2.1.0 出力・誤検知ゼロを維持しつつ [test_c99_sema_sast_v3.sh](../../tests/c99/test_c99_sema_sast_v3.sh) へ正例/負例を追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 構造体メンバ配列定数 OOB・`memcpy`/`memmove`/`strncpy` 長さ超過・単純ループ境界超過が `sast-audit-c99-ast` で検出され、SARIF 2.1.0 に正しく出力されること
- [ ] 既存 C99 テスト群（Lua 等含む）で誤検知（False Positive）が 0 件であること
- [ ] `make test_c99_sema_sast_v3`・`make test_self_sast`・`make self_sast`（`0 violation(s)`）・`make lint_sexpr`・`BOOTSTRAP_JOBS=2 ./bootstrap.sh` が PASS すること
