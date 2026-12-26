---
ID: 1284
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Scheme Backend Phase S0（プロトタイプ実装）: src/backends/scheme/ 3 分割骨格・letrec 末尾呼出 CFG・bytevector リニアメモリ＆--target=scheme 最小 E2E (ID: 1284)

## 1. 概要 / Summary
[DSN-33-51](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) の Phase S0 として、第 5 のバックエンド `src/backends/scheme/` の **プロトタイプ実装** を行う。

フロントエンドでサポートされた言語（Scheme / C99）を統一 `%lir-program` 経由で純 R7RS-small 準拠の Scheme コードとして出力できる最小エンドツーエンド経路（`--target=scheme`）を構築し、`letrec` 末尾呼び出し CFG・レキシカル `set!` ゼロのレジスタ `vector`・R7RS `bytevector` リニアメモリ・`cond-expand` ビット演算シムの妥当性を実証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-51 Proteus R7RS Scheme バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-13 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 後続 Issue:
  - [Issue #1285 (Phase S1: 全 120 オペコード・C99 フル互換・Polyglot 混在対応)](./1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/backends/scheme/180a_scheme_runtime.scm`（新規）
- [ ] `src/backends/scheme/180b_scheme_isel.scm`（新規）
- [ ] `src/backends/scheme/180_backend_scheme.scm`（新規）
- [ ] [backend_driver.scm](../../src/backends/common/backend_driver.scm)
- [ ] [data_and_stubs.scm](../../src/backends/common/data_and_stubs.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [build.mk](../../mk/build.mk)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1284-scheme-backend-s0-prototype`

> （`polish-issue` フェーズで詳細化予定）

1. `src/backends/scheme/` に 3 分割骨格（`180a_scheme_runtime.scm` / `180b_scheme_isel.scm` / `180_backend_scheme.scm`）を新設し、`mk/sources.mk` / `mk/build.mk` に `BACKEND_SCHEME_PASSES` を接続する（`WASM_CC_SRCS` 等とは分離）。
2. `180a_scheme_runtime.scm` に最小 R7RS-small ランタイムヘッダ（64-bit 演算マスク、`cond-expand` ビット演算シム、`bytevector` リニアメモリ、load/store 境界チェック）を実装する。
3. `180b_scheme_isel.scm` に基本算術・比較・分岐・関数呼出・`letrec` 末尾呼出 CFG・識別子/文字列エスケープ（CWE-94）を実装し、レキシカル `set!` ゼロ・二項 `+`/`*` で出力する。
4. `driver.scm` / `c_driver.scm` に `--target=scheme` を接続し、最小 Scheme / C99 プログラムの E2E テストを追加して Proteus VM / AOT での一致実行を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `src/backends/scheme/` 3 分割が `make lint_sexpr` および `make verify_zero_gauche` に適合すること
- [ ] Scheme / C99 の最小サンプル（算術・分岐・ループ・再帰・局所メモリ）が `--target=scheme` で出力され、Proteus VM / AOT で `<lir-vm>` と一致実行されること
- [ ] 出力 Scheme がレキシカル `set!` ゼロ・純 R7RS-small 形式であること
- [ ] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
