---
ID: 1286
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Scheme Backend Phase S2: 5-way クロスバックエンド差動オラクル統合・Proteus ラウンドトリップ＆外部 R7RS 処理系互換実証 (ID: 1286)

## 1. 概要 / Summary
[DSN-33-51](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) の Phase S2 として、既存 4-way クロスバックエンド差動オラクル（24+ コーパス：Scheme 10 / C99 10 / Polyglot 4）へ R7RS Scheme バックエンドを組み込み、**5-way 差動オラクル（`<lir-vm>` / x86-64 / Portable C / AArch64 / R7RS Scheme）** として常設検証する。

あわせて、`C99/Scheme/DSL → R7RS Scheme 出力 → Proteus AOT / VM / Wasm` のラウンドトリップおよび外部 R7RS-small 処理系（Chibi / Gauche 等）での無改変実行を実証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-51 Proteus R7RS Scheme バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1276 (Backend B4: 4-way 差動オラクル＆CI ゲート)](./closed/1000-1499/1276-backend-b4-cross-backend-4way-differential-oracle-and-ci-gate.md)
- 前提 Issue:
  - [Issue #1285 (Phase S1: 全 120 オペコード・C99 フル互換・Polyglot 混在対応)](./closed/1000-1499/1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)
- 関連 Issue:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
- 後続 Issue:
  - [Issue #1287 (Phase S3: 高水準可読 `--target=scheme-high` ＆ Playground プレビュー)](./1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)
  - [Issue #1290 (C 由来外部 .sld ライブラリ量産パイロット＆ガバナンスゲート)](./1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [test_backend_4way_diff_emit.scm](../../tests/backend/test_backend_4way_diff_emit.scm)
- [ ] [test_backend_4way_diff.sh](../../tests/backend/test_backend_4way_diff.sh)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1286-scheme-backend-s2-5way-diff-and-roundtrip`

> （`polish-issue` フェーズで詳細化予定）

1. 既存 4-way 差動ハーネスへ Scheme バックエンド出力・実行経路を追加し、24+ コーパス全件で 5 エンジン間の stdout・終了コード完全一致を確認する。
2. 出力された R7RS Scheme ソースを Proteus AOT（`bin/proteus`）、Proteus VM（`bin/proteus-vm`）、Wasm32 ターゲットへ再入力するラウンドトリップ回帰テストを追加する。
3. 外部 R7RS-small 処理系（環境に存在する Gauche / Chibi 等）での無改変実行テストと、`--self-test` 負例検査（意図的な不一致検出）を整備し、CI ゲートへ接続する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 5-way 差動オラクル全 24+ コーパスで 5 エンジン完全一致 PASS（負例検査も PASS）すること
- [ ] `C99/Scheme/DSL → Scheme → Proteus AOT / VM` ラウンドトリップが一致 PASS すること
- [ ] 外部 R7RS 処理系での無改変実行が実証されること
- [ ] `make check_scheme_no_diff`（0 diff）および必須品質ゲートが PASS すること
