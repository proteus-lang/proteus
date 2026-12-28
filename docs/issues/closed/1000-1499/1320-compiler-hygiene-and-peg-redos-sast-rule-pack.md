---
ID: 1320
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] コンパイラ自己健全性（不動点 Fuel・export 整合）および PEG 文法 ReDoS 検出 SAST ルールパック実装 (ID: 1320)

## 1. 概要 / Summary
Proteus 自身の開発品質・信頼性・処理時間安定性を高めるため、コンパイラソース（`$(PASSES)`）および `src/peg/grammars/` 配下の全 15 個の PEG 文法（さらに `examples/dsl/mini_rules/rules.peg`・`src/workbench/examples/cti_ql.peg` を加えた全 17 文法）を対象とした自己健全性 SAST ルールパック（新規 [sast_hygiene_rules.scm](../../../../src/core/sast_hygiene_rules.scm)）を、先行完了した [Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) のルールエンジン上へ実装した。

実装ルール群（全 3 種）:
1. `SAST-PEG-001-REDOS`（PEG 文法 AST 内の空マッチ反復・ネストした非有界 `*`/`+` 量指定子による指数バックトラック危険パターン・CWE-1333）
2. `SAST-SELFHOST-007-EXPORT`（クロスモジュール参照シンボルの `module_header.scm` / `c_driver_module_header.scm` export 漏れ・重複・未定義 export・CWE-710・[Issue #1310](../../1310-static-module-header-export-checker-and-ssot-unification.md) 疎結合ブリッジ）
3. `SAST-SELFHOST-008-FUEL`（コンパイラパス／最適化器内の非構造的再帰・不動点ループにおける反復上限 Fuel 欠落パターン・CWE-400）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.2）
  - [Issue #1310 (モジュールヘッダ二重管理解消とクロスモジュール export 静的整合性ゲート)](../../1310-static-module-header-export-checker-and-ssot-unification.md)
  - [Issue #1316 (宣言的 S 式 SAST ルールベースエンジン基盤)](./1316-declarative-sast-rule-engine-and-external-rule-packs.md)
  - [Issue #1317 (C99 セキュリティ SAST ルールパック)](./1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md)
  - [Issue #1318 (Polyglot FFI / Wasm / ネットワーク境界 SAST ルールパック)](./1318-polyglot-ffi-wasm-and-network-boundary-sast-rule-pack.md)
  - [Issue #1319 (共通 MIR / LIR データフロー・テイント連動および定数時間性 SAST ルールパック)](./1319-mir-lir-taint-dataflow-and-constant-time-sast-rule-pack.md)

---

## 3. 影響範囲と実装内容 / Implementation Summary
- [x] [sast_hygiene_rules.scm](../../../../src/core/sast_hygiene_rules.scm)（新規）:
  - `src/peg/` への依存ゼロ（純粋 `ast->sexpr` S 式木を走査）。
  - `SAST-PEG-001-REDOS`（CWE-1333）: 有界 `nullable` 不動点計算（`iter <= 32`、深度上限 `16`）、非相互再帰の消費トークン判定 `%shr-peg-consuming-token?`（`scheme_s_expr.peg` / `search_query.peg` 等の貪欲文字クラス `+`・非 nullable 区切り子によるゼロ FP を保証しつつ、`("a"?)*` / `("a"*)*` / `("a"+)+` / 間接ルール参照ネストを検出）。
  - `SAST-SELFHOST-007-EXPORT`（CWE-710）: 256 バケットハッシュ集合による高速重複／未定義 export 検査（`sast-collect-defined-symbols` / `sast-audit-module-header-forms` / `sast-audit-module-header-file`）、および [Issue #1310](../../1310-static-module-header-export-checker-and-ssot-unification.md) 連携用ブリッジ `sast-report-export-mismatch!`。
  - `SAST-SELFHOST-008-FUEL`（CWE-400）: `fixpoint*` / `iter-loop` / `pass-loop` / `worklist-loop` に対する高速事前フィルタ・構造的縮小（`cdr` 等）および Fuel／カウンタ比較ガード免除、`:suppress-if-sealed :terminating`（`*proof-seal-cap*` 検証必須）。
- [x] [sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm): `*sast-rule-valid-target-irs*` へ `'peg` を追加。
- [x] [sast.scm](../../../../src/core/sast.scm): `%sast-eval-scheme-decl!` へ `hfacts` マージ統合（`bfacts` とのゼロオーバーヘッド高速パス）。
- [x] [module_header.scm](../../../../src/core/module_header.scm): 既存の重複 export 3 件（`*enable-lir-linear-scan*` / `lir-linear-scan-enabled?` / `set-lir-linear-scan-enabled!`）を除去し、新規公開シンボル 14 件を登録。
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm): 同一の新規公開シンボル 14 件を登録。
- [x] [sources.mk](../../../../mk/sources.mk): `COMPILER_BASE_CORE` へ `src/core/sast_hygiene_rules.scm` を追加し、`WASM_COMPILER_BASE_SRCS` の `filter-out` へ追加（ブラウザ Wasm `+0 B` 維持）。
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk): `test_self_sast` の `LINT_SEXPR_CHECK` へ追加、`test_peg_self_hosting` へ `build/compiler_passes.scm` を連携。
- [x] [test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm): Section 12（4 パック共存・マルチリセット・全 3 ルール正例／負例・実 `module_header.scm` / `c_driver_module_header.scm` 重複 0 件・偽造封印 `PROOF-CWE-807` 拒否・SARIF 2.1.0 検証）。
- [x] [test_peg_self_hosting.scm](../../../../tests/peg/test_peg_self_hosting.scm): CWE-400 深度ガード診断検証（`COMPILER_ERROR` `"Maximum parsing recursion depth exceeded"`）、および Group 6（合成 ReDoS 正例 3 件・負例 1 件・全 17 文法 raw/optimized **ゼロ FP**）。

---

## 4. 検証結果 / Verification Results
Target Branch: `feat/1320-compiler-hygiene-and-peg-redos-sast`

- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（`707 file(s)` 全バランス、`29/29`）
- `make test_r7rs_traceability`: **PASS**（`202 .sld`, `86 .scm`）
- `make verify_wasm_stubs_parity`: **PASS**（`21 / 30 / 3` stubs + `11` slim passes）
- `make test_self_sast`: **PASS**（`148/148`, 0 failed）
- `make test_peg_self_hosting`: **PASS**（Groups 1–6 全 PASS、Stage 1 == Stage 2 `35,821 bytes`、全 17 文法 raw + optimized **0 ReDoS FP**）
- `make test_sast_dast_advanced`: **PASS**（`83/83`, 0 failed）
- `make test_sast_boundary_pack`: **PASS**（`36/36`, 0 failed）
- `make self_sast`: **PASS**（`0 violation(s)`）
- `make test_c99_sast_pack`: **PASS**（`PASS=68 FAIL=0` — Lua 5.4.7 コア 20 TU + `lz4_block.c` + `json_scan.c` 0 FP）
- `make verify_kernel_boundary`: **PASS**（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`, 0 upward refs）
- `make check_scheme_no_diff`: **PASS**（`0 diff lines`, baseline `b98043d`）
- `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **PASS**（Stage 0a `0 violation(s)`, Stage 0b PASS, Stage 0c `83/83`, 全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF `stage2 == stage3` SHA-256 `0abbdb752d522fb0dea52eb1796a0b10bd407fafcdf43dccd1c869d2df58b54b`, `bin/proteus-boot` `12,754,448 B`）
- `python3 scripts/verify_public_claims.py --sync`: 同期完了
- `bash .githooks/pre-commit`: **PASS**
