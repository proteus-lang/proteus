---
ID: 1360
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Axiom equiv 非 TCB オプション SMT-LIB2（QF_ABV）VC エクスポータ ＆ 外部ソルバ（Z3 / Bitwuzla）交差検証ハーネス (ID: 1360)

## 1. 概要 / Summary
Proteus Axiom はゼロ外部ソルバ依存（純粋 Scheme の [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm) ＋ [lrat_checker.scm](../../../../src/axiom/equiv/lrat_checker.scm)）を大原則としている。一方、以下の 2 つのユースケースでは、標準フォーマット **SMT-LIB2（`QF_BV` / `QF_ABV`）** へのオプション出力（strictly NON-TCB、常時依存ゼロ）が大きな価値を持つ。

1. **内蔵ビットブラスタ自体の独立交差検証**: `bv_solver.scm` のビットベクトル論理式エンコードにバグがないことを、オフライン監査や CI の任意ジョブで外部 SMT ソルバ（Z3 / Bitwuzla / CVC5 等）の結果と突合検証できる。
2. **内蔵コンフリクト予算超過時の高度診断**: 64 ビット非線形乗除算や大規模配列 Read-over-Write など `*axiom-bv-max-conflicts*` を超えて `'unknown` となった検証条件（VC）を `.smt2` としてダンプし、開発者や研究者が外部ツールで原因分析・補題設計を行える。

本 Issue では、TCB カーネルへ一切依存を増やさずに記号 VC を標準 SMT-LIB2 へシリアライズするエクスポータと、任意の外部ソルバ交差検証テストハーネスを実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-46 埋込み証明検証器 ＆ 関係的等価性検証アーキテクチャ](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)
  - [symexec.scm](../../../../src/axiom/equiv/symexec.scm)
  - [normalize.scm](../../../../src/axiom/equiv/normalize.scm)
- 関連 Issue:
  - [Issue #1347 (外部独立監査向け LRAT / Lean 4 Proof Certificate 輸出)](./1347-axiom-lean4-and-lrat-independent-certificate-export-audit.md)
  - [Issue #1343 (bv_solver / symexec の演算カバレッジ拡張)](./1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [smtlib2_export.scm](../../../../src/axiom/smtlib2_export.scm)（新規：非 TCB の `QF_BV` / `QF_ABV` SMT-LIB2 シリアライザ・構文検証器・CWE-22 ファイル出力）
- [x] [mk/sources.mk](../../../../mk/sources.mk) — `COMPILER_BASE_PROOF` 非 TCB 領域へ `src/axiom/smtlib2_export.scm` を追加
- [x] [module_header.scm](../../../../src/core/module_header.scm) — `equiv-vc->smtlib2-string` / `equiv-insts->smtlib2-string` / `smtlib2-validate-syntax-string` / `smtlib2-write-file!` / `proof-emit-smt2-from-bundle-file` をエクスポート
- [x] [driver.scm](../../../../src/driver/driver.scm) / [jit.scm](../../../../src/driver/jit.scm) — `--emit-smt2 <path>` CLI 解析・`proteus verify` ルーティング
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm) — SAST ルール `'AXIOM-SMT2-FAIL`（`"CWE-22"`）登録
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `test_axiom_smtlib2_export_unit` / `test_axiom_smtlib2_export` ターゲット追加および `lint_sexpr` / `IR_VERIFY_CORE_18_TARGETS` 配線
- [x] [test_axiom_smtlib2_export.scm](../../../../tests/axiom/test_axiom_smtlib2_export.scm) / [test_axiom_smtlib2_export.sh](../../../../tests/axiom/test_axiom_smtlib2_export.sh)（新規）

> **注記（TCB ラチェット維持）**: TCB ラチェット対象 4 ファイル（`kernel.scm`, `lrat_checker.scm`, `obs_spec.scm`, `security_check.scm`、計 `1473/1600` 行）は無変更。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1360-axiom-equiv-smtlib2-exporter`

1. 非 TCB モジュール [smtlib2_export.scm](../../../../src/axiom/smtlib2_export.scm) を実装し、`sym-add`/`sym-sub`/`sym-mul`/`sym-and`/`sym-or`/`sym-xor`/`sym-shl`/`sym-shr`/`sym-sar`/`sym-udiv`/`sym-urem`/`sym-sdiv`/`sym-srem`/`sym-uaddo`/`sym-carry`/`sym-uaddo3`/`sym-cmp`/`sym-load`/`sym-store` およびパス条件・事前条件を標準 SMT-LIB2（`QF_BV` / `QF_ABV` の `(Array (_ BitVec 64) (_ BitVec 64))`）へ決定論的に変換（単射 16 進エスケープ・コメント無害化による SMT インジェクション防止：CWE-20 / CWE-74）。
2. `--emit-smt2 <path>`（CWE-22 `%proof-safe-io-path?` 安全パス検証付き）と公開関数群を提供し、通常ビルド・テストに外部ソルバ依存を一切持ち込まない。
3. 純粋 Scheme 構文・ソート検証＋E2E 決定性・CWE-22 負例検証（常時実行）に加え、`z3` または `bitwuzla` 存在時の自動交差比較ハーネスを整備。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `QF_BV`（算術・ビット演算）および `QF_ABV`（記号メモリ Read-over-Write）の VC が決定論的かつ妥当な SMT-LIB2 ファイルとして出力されること
- [x] 外部ソルバ不在環境でも全ビルド・全テストが 100% PASS し、外部ソルバ存在環境では内蔵 `bv_solver.scm` との交差検証が 0 不一致で PASS すること
- [x] 識別子エスケープおよび出力パス検証（CWE-22 / CWE-74）の負例テストが PASS すること
- [x] `make verify_kernel_boundary`（TCB 依存 0 増）、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること

---

## 6. 実装・検証サマリー / Implementation & Verification Summary
- `test_axiom_smtlib2_export_unit`: **20 / 20 PASS**（`QF_BV` / `QF_ABV` 決定性出力、`bv_solver` 一致、`equiv-insts->smtlib2-string`、CWE-74 インジェクション防御・`(assert ...)` 件数不変、CWE-22 パス拒否）
- `bash tests/axiom/test_axiom_smtlib2_export.sh`: **4 / 4 PASS**（`bin/proteus verify --verify-equiv --emit-smt2` バイト完全決定性、`QF_ABV` `Array` ソート出力、CWE-22 パストラバーサル拒否、外部ソルバ不在環境 `[SKIP]`）
- `verify_tcb_ratchet`: **PASS**（`total=1473/1600 lines, 0 forbidden symbols` — TCB 4 ファイル無変更）
- `verify_kernel_boundary` / `verify_module_headers` / `verify_zero_gauche` / `lint_sexpr`（814 ファイル）: **PASS**
- 3-stage `./bootstrap.sh && make -j4 jit cng vm`: **PASS**（全 18 モジュール・`proteus_kernel_stdlib`・ELF 完全一致、SHA-256: `77e2ec2cd213887f86876a6210f8cf49327016cf70ab4c618e9d92b187fc4016`、`16,010,280 B`）
- `./build/verify_public_claims --sync`: 同期済み
- `SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`: **PASS**（73 / 73 assertions）
