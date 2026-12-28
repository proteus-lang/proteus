---
ID: 1319
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] 共通 MIR / LIR データフロー・テイント連動および定数時間性 SAST ルールパック実装 (ID: 1319)

## 1. 概要 / Summary
共通 IR（`L_mir_ssa` / `L_lir_core`）上で動作する SAST ルールは、Scheme / C99 / ゲスト DSL の **全フロントエンドへ横断的に効く** という構造的強みがある。現在 [dataflow.scm](../../../../src/core/dataflow.scm) の `sast-analyze-mir-taint`（格子 `untainted < tainted < taint-top`、反復上限 `8`）と [security_check.scm](../../../../src/axiom/equiv/security_check.scm) の定数時間性検査（`AXIOM-SEC-003`、深度上限 `32`）は存在するが、通常の `--self-sast` 宣言的ルール群へは統合されていなかった。

先行完了した [Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) のルールエンジン上で以下の共通 IR テイント・定数時間性ルールパック（新規 [sast_mir_taint_rules.scm](../../../../src/core/sast_mir_taint_rules.scm)）を実装した：
1. `SAST-TAINT-001-ALLOC-SIZE`（未検証・未封印テイント値の `%alloc` / `%managed-alloc` / `malloc` / `calloc` / `realloc` サイズ流入・CWE-789）
2. `SAST-TAINT-002-INDEX`（境界チェックなしテイント値の配列オフセット・`%load` / `%store` / `%load-byte-zx` / `%store-byte` / `%load-typed` / `%store-typed` アドレス流入・CWE-129）
3. `SAST-TAINT-003-IND-CALL`（テイント値の `%call-indirect` 関数ポインタ流入・CWE-94）
4. `SAST-CRYPTO-001-TIMING`（`:secret` テイント変数の `%jump-cond` / `%jump-if-false` / `%jump-if-zero` / `%jump-if` / メモリアドレス計算流入・CWE-208）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.2.2, §11.3.5）
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1316 (宣言的 S 式 SAST ルールベースエンジン基盤)](./1316-declarative-sast-rule-engine-and-external-rule-packs.md)（先行完了）
  - [Issue #1317 (C99 セキュリティ SAST ルールパック)](./1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md)
  - [Issue #1318 (Polyglot FFI / Wasm / ネットワーク境界 SAST ルールパック)](./1318-polyglot-ffi-wasm-and-network-boundary-sast-rule-pack.md)

---

## 3. 影響範囲と実装内容 / Implementation Summary
- [x] [sast_mir_taint_rules.scm](../../../../src/core/sast_mir_taint_rules.scm)（新規）: 4 ルール（`SAST-TAINT-001-ALLOC-SIZE` / `SAST-TAINT-002-INDEX` / `SAST-TAINT-003-IND-CALL` / `SAST-CRYPTO-001-TIMING`）を `target-ir: lir` として宣言登録し、`sast-add-reset-hook!` で独立リセット対応。
- [x] [dataflow.scm](../../../../src/core/dataflow.scm): 既存 `sast-analyze-mir-taint` の後方互換 2 要素戻り値を維持したまま、`:secret` 伝播（`%secret-source` / `axiom-extract-secret-regs` 片方向連携）・境界検証（`%cmp` + `%jump-cond` / `%set-boolean` + `%jump-if-false`）・スタックスロット由来追跡（`r-org`）・`%sext` / `%zext` / `%trunc` 伝播・`%cmov` 定数時間選択・自己相殺（`%xor r r`）を備えた有界不動点解析 `sast-analyze-mir-taint-full` / `sast-analyze-mir-taint-ext`（`iter <= 8`、クリーン関数ゼロアロケーション）を追加。
- [x] [sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm): allowlist 述語に `(secret? ?x)`（`'%flags` 対応）と `(bounds-checked? ?x)`（`checked-regs` および正規 `*proof-seal-cap*` 検証済み `:bounds-checked` 封印参照）を追加。
- [x] [sast.scm](../../../../src/core/sast.scm): `*sast-current-secret-regs*` / `*sast-current-checked-regs*` / `*sast-current-lir-node-facts*`・`%sast-extract-secret-facts`・`atto-sast-declarative-lir` の高速事前短絡（未登録 op ゼロ割り当て）を統合。
- [x] [security_check.scm](../../../../src/axiom/equiv/security_check.scm): **無変更**（TCB カーネルの上向き依存ゼロ制約を厳守、`dataflow.scm` から片方向で `axiom-extract-secret-regs` を参照）。
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm): 新規公開シンボルを登録。
- [x] [sources.mk](../../../../mk/sources.mk): `COMPILER_BASE_CORE` へ `src/core/sast_mir_taint_rules.scm` を追加し、`WASM_COMPILER_BASE_SRCS` の `filter-out` へ追加（ブラウザ Wasm `+0 B` 維持）。
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk): `test_self_sast` / `test_sast_dast_advanced` の `LINT_SEXPR_CHECK` へ追加。
- [x] [test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm): Section 11（3 パック共存・マルチリセット・`secret?`/`bounds-checked?`・偽造封印 `PROOF-CWE-807` 拒否・単一走査不変条件）。
- [x] [test_sast_dast_advanced.scm](../../../../tests/compiler/test_sast_dast_advanced.scm): Group 5（`sast-analyze-mir-taint-ext` 4 タプル API・全 4 ルールの正例／負例・C99 実ローワリング `getenv -> atoi -> malloc` ガードなし／あり E2E・Scheme 実ローワリング E2E・SARIF 2.1.0 CWE 検証）。

---

## 4. セキュリティ／脅威防御確認
- **CWE-789 / CWE-129 / CWE-94 / CWE-208**: 全 4 ルールが `L_mir_ssa` / `L_lir_core` 共通 IR で動作し、SARIF 2.1.0 へ各 CWE タグ・`astPath`・`fixHint` を出力。
- **CWE-400**: `sast-analyze-mir-taint-full` は反復上限 `iter <= 8` を維持し、クリーン関数ではノードファクト割り当てゼロ（`test_c99_large_tu_budget` 単体 `-O`: `329MB` / `3420ms`）。
- **CWE-807**: `:suppress-if-sealed` は `*proof-seal-cap*` 検証済み封印のみ受理し、偽造封印は `PROOF-CWE-807` で Fail-Closed 拒否。

---

## 5. 検証結果 / Verification Results
Target Branch: `feat/1319-mir-lir-taint-and-timing-sast-rules`

- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（`706 file(s)` 全バランス、`29/29`）
- `make test_r7rs_traceability`: **PASS**（`202 .sld`, `86 .scm`）
- `make verify_wasm_stubs_parity`: **PASS**（`21 / 30 / 3` stubs + `11` slim passes）
- `make test_self_sast`: **PASS**（`120/120`, 0 failed）
- `make test_sast_dast_advanced`: **PASS**（`83/83`, 0 failed）
- `make test_sast_boundary_pack`: **PASS**（`36/36`, 0 failed）
- `make test_axiom_security_check`: **PASS**（`48/48`, 0 failed）
- `make self_sast`: **PASS**（`0 violation(s)`）
- `make test_c99_sast_pack`: **PASS**（`PASS=68 FAIL=0`）
- `make test_c99_sema_sast_v3`: **PASS**（`PASS=30 FAIL=0`）
- `make test_c99_large_tu_budget`: **PASS**（single `-O`: `329MB` / `3420ms`, 4-way: `1317MB`, CWE-400: `328ms` / `158MB`, `string-length`: `19ms`）
- `make verify_kernel_boundary`: **PASS**（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`, 0 upward refs）
- `make check_scheme_no_diff`: **PASS**（`0 diff lines`, baseline `d1ba575`）
- `src/axiom/equiv/security_check.scm`: 変更なし（`git diff --stat` 空出力）
- `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **PASS**（Stage 0a `0 violation(s)`, Stage 0b PASS, Stage 0c `83/83`, 全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF `stage2 == stage3` SHA-256 `ac39de671cc95d302b68f48cfa0beb7072958932f2d4b05bc25811da320c2996`, `bin/proteus-boot` `12,740,672 B`）
- `python3 scripts/verify_public_claims.py --sync`: 同期完了
- `bash .githooks/pre-commit`: **PASS**
