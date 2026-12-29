---
ID: 1299
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] 最適化基盤 Phase O3: 静的一意性解析（Femtopass）・GC 互換限定 FBIP（Drop-Reuse）＆ スコープリージョン推論 (ID: 1299)

## 1. 概要 / Summary
Proteus の Zero-libc 世代別コピー GC 特性に最適化した形で、**ヒープアロケーションと GC 停止時間を大幅削減する** 2 つのメモリ表現最適化を導入した（**最適化基盤 Phase O3**）。全面的な参照カウント型 Perceus ランタイムは採用せず、静的解析で証明可能な範囲のみをゼロコスト変換する（`-O3` ゲート付き、`check_scheme_no_diff` ベースライン `-O2` は **0 diff**）。

- **静的一意性解析 ＆ 抽象形状リージョン推論（[120c_uniqueness_region.scm](../../../../src/frontends/scheme/120c_uniqueness_region.scm)）**: `L_lifted` に対する非破壊 `define-femtopass` 互換解析を実装。(a) 静的単一所有のイミュータブル `cons` 束縛および `%cont-fun` ループ所有ペア引数、(b) 抽象値形状格子（`'scalar` / `'tree` / `'any`）＋関数戻りモード推論（`'scalar`, `'tree->scalar`, `(param-scalar idx)`, `'args->tree`）と `%cont-fun` ループスカラー環境伝播に基づく純粋・非エスケープ・ハザードフリーなスコープリージョンを推論する。
- **GC 互換限定 FBIP Drop-Reuse（[122_fbip_reuse.scm](../../../../src/frontends/scheme/122_fbip_reuse.scm)）**: 一意と証明された死に際のイミュータブル `cons`（ANF の `let` ラップ `(cons ...)` を含む）を `(%fbip-reuse-pair! p e1 e2)` へ書き換える。子式評価後に `p` を再ロードし、x86-64 ライトバリア slow-path の `%rdx` 破壊を回避しつつ世代別 GC ライトバリア（`proteus_gc_write_barrier`）を厳守する。また Axiom [typed_lir.scm](../../../../src/axiom/typed_lir.scm) の `:borrow` 排他契約（`AXIOM-MEETS-001`）を `uniqueness-export-fbip-contracts` 経由でエクスポート・検証する。
- **スコープリージョン巻き戻し（Arena Rewind）**: 非エスケープ・ハザードフリー・スカラー返却かつ確保を含む `let`（ループ内バインディング局所シンクを含む）を `(%region-scope ...)` で囲み、Managed Dialect 命令 `%managed-region-mark` / `%managed-region-rewind`（および `130_lir.scm` 直接降格）により `proteus_gc_state` エポック一致ガード付きの O(1) `%hp` 巻き戻しへ降格する。`call/cc`・`dynamic-wind`・`raise`・`%with-handler`・変異・エイリアス・クロージャ捕捉・GC エポック不一致時は Fail-Closed で通常ヒープ確保へ倒す。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-31 Zero-libc 純 Scheme ベアメタルランタイム設計書](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・連携 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1298 (Phase O2: MIR 有界 e-graph・C99 ローカル SRA・選択的 1-CFA)](./1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR Mutation DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)

---

## 3. 変更ファイル一覧 / Changed Files

### 新規モジュール・テスト
- [src/frontends/scheme/120c_uniqueness_region.scm](../../../../src/frontends/scheme/120c_uniqueness_region.scm) — 静的一意性・抽象形状・スコープリージョン閉包解析（`define-femtopass`、燃料上限・ゼロ `set!`）＋ Axiom `:borrow` コントラクト出力
- [src/frontends/scheme/122_fbip_reuse.scm](../../../../src/frontends/scheme/122_fbip_reuse.scm) — GC 互換 FBIP Drop-Reuse ＆ スコープリージョン巻き戻し変換（`define-picopass`、燃料上限・ゼロ `set!`）
- [tests/compiler/test_opt_o3_uniqueness_fbip_region.scm](../../../../tests/compiler/test_opt_o3_uniqueness_fbip_region.scm) — Phase O3 単体テスト 5 グループ（50 アサーション）
- [tests/runtime/test_opt_o3_fbip_region_e2e.sh](../../../../tests/runtime/test_opt_o3_fbip_region_e2e.sh) — `-O2` vs `-O3` ヒープ確保量実測＋`PROTEUS_GC_STRESS=1`（x86-64 & Portable C）＋敵対的境界負例 E2E

### 更新ファイル
- [src/frontends/scheme/frontend_lang.scm](../../../../src/frontends/scheme/frontend_lang.scm) — `L_lifted` に `%fbip-reuse-pair!` / `%region-scope` 追加
- [src/core/verifier.scm](../../../../src/core/verifier.scm) — `verify-alias-escape-ast` にて `%fbip-reuse-pair!` / `%region-scope` 検証対応
- [src/lir/130_lir.scm](../../../../src/lir/130_lir.scm) — `%fbip-reuse-pair!`（ライトバリア `%rdx` 破壊対策リロード付き）＆ `%region-scope`（GC エポック一致ガード付き `%hp` 巻き戻し）降格
- [src/lir/lir_lang.scm](../../../../src/lir/lir_lang.scm), [src/lir/lir_verifier.scm](../../../../src/lir/lir_verifier.scm), [src/lir/lir_semantics.scm](../../../../src/lir/lir_semantics.scm), [src/lir/131_lower_managed_dialect.scm](../../../../src/lir/131_lower_managed_dialect.scm) — `%managed-region-mark` / `%managed-region-rewind` 追加・降格
- [src/core/nanopass_meta_extra.scm](../../../../src/core/nanopass_meta_extra.scm), [src/lir/132b_c99_mem2reg.scm](../../../../src/lir/132b_c99_mem2reg.scm), [src/lir/133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm), [src/lir/133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm), [src/lir/133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm) — バリア扱い登録
- [src/vm/lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm) — `<lir-vm>` 向け `%managed-region-mark` / `%managed-region-rewind` 実装
- [src/core/pass_manager.scm](../../../../src/core/pass_manager.scm), [src/driver/driver.scm](../../../../src/driver/driver.scm), [src/driver/entries/compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm), [src/core/module_header.scm](../../../../src/core/module_header.scm), [mk/sources.mk](../../../../mk/sources.mk), [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `pass-122-fbip-reuse`（`opt-level 3`）、`-O3`/`!-O3`、`test_opt_o3` 配線（`WASM_*` 無変更 `+0 B`）
- [tests/axiom/test_axiom_typed_lir.scm](../../../../tests/axiom/test_axiom_typed_lir.scm) — Group 9（FBIP `:borrow` / `AXIOM-MEETS-001` 検証）追加

---

## 4. セキュリティ・メモリ安全性脅威分析 / Security & Memory Safety Threat Analysis (CWE)

| CWE / 脅威 | 発生シナリオ | 実装済み対策（Fail-Closed） |
|---|---|---|
| **CWE-416**（Use-After-Free / 早期再利用） | エイリアス残存、`set-car!`/`set-cdr!`/`vector-set!` 変異、クロージャ捕捉、`call/cc` 再突入 | 静的一意性解析でいずれか 1 つでも検知時は Fail-Closed（通常 `cons`）。全解析ループに明示燃料カウンタを付与（`SAST-SELFHOST-005` / `008-FUEL` **0 違反**） |
| **CWE-787**（世代別 GC ライトバリア違反） | tenured セル上書き時の Remembered Set 破損、または x86-64 WB slow-path による `%rdx` 破壊 | `%fbip-reuse-pair!` は子式評価後に `p` を保存・各 `%store` 後に再ロードして `proteus_gc_write_barrier` を安全に発行。`PROTEUS_GC_STRESS=1`（x86-64 & C）および Axiom `AXIOM-MEETS-001`（`:borrow` 24B `rw` 排他）で検証 |
| **CWE-416 / CWE-704**（リージョン巻き戻し境界越え） | リージョン内 GC 発生後の `%hp` 巻き戻し、`call/cc`/`dynamic-wind`/`raise` 脱出、ヒープ値返却 | `proteus_gc_state` エポック（`[32]+[56]+[64]`）一致＋`%hp >= saved_hp` の両条件成立時のみ巻き戻し。抽象形状 `'scalar` 証明とハザード非存在を必須化 |

---

## 5. 検証結果 / Verification Results (2026-12-29)
- **静的ゲート・Zero-Diff**:
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: **745 files PASS** / `make test_lint_sexpr`: **29 tests PASS**
  - `make verify_module_headers`: **0 errors** / `make test_verify_module_headers`: **17 / 17 PASS**
  - `make verify_wasm_stubs_parity`: **26/35/7 + 11 PASS**
  - `PROTEUS_BASELINE_REF=68d17e4 make check_scheme_no_diff`: **0 diff lines**
- **Phase O3 単体・E2E・ヒープ確保量実測（`PROTEUS_GC_STATS=1`, 空 `(main)` 起動ベースライン = `478,768 B`）**:
  - `test_opt_o3_uniqueness_fbip_region.scm`: **50 / 50 PASS**
  - **FBIP Drop-Reuse（`transform-pair-chain 50000`, 結果 `150001`）**:
    - 全体確保量: `1,678,792 B`（`-O2`）→ `478,792 B`（`-O3`）（**-71.5%**）
    - ワークロード純増: `1,200,024 B` → **`24 B`**（**-99.998%**）
  - **Scoped Region Rewind（`build-tree 5` + `build-range 20` × 500, 結果 `4217000`）**:
    - 全体確保量: `1,090,768 B`（`-O2`）→ `478,768 B`（`-O3`）（**-56.1%**）
    - ワークロード純増: `612,000 B` → **`0 B`**（**-100.000%**）
  - **`PROTEUS_GC_STRESS=1`（`-O3`）**: Native x86-64 `24800` / Portable C `24800`（`-O2` `24800` と完全一致）
  - **敵対的ハザード負例（`call/cc`・`dynamic-wind`・`with-exception-handler`/`raise`・alias/mutation under `-O3` + `PROTEUS_GC_STRESS=1`）**: `-O2=407`, `-O3(GC_STRESS)=407`（完全一致）
- **Axiom / LIR / Pass Manager / R7RS / 境界ゲート**:
  - `make test_axiom_typed_lir`: **94 / 94 PASS**
  - `make test_lir_dialect_separation`: ALL PASS
  - `make test_lir_semantics`: **141 / 141 PASS**
  - `make test_pass_manager`: **214 / 214 PASS**
  - `make test_pass_manager_cache_invalidation`: **85 / 85 PASS**
  - `make test_self_sast`: **169 / 169 PASS**
  - `make test_gc_stress`: Native x86-64 **23/23** + `(!gc stress)` **23/23** PASS（注: 既存の Portable C ターゲット `mk/test_runtime.mk:795` は `bignum.scm` 未ロードの無関係既存不具合あり）
  - `make verify_kernel_boundary`: PASS（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`）
  - `make test_r7rs_aot`: **923 / 923 PASS**（`12.08s`, `#1064` 回帰含む）
  - `make test_post_pass_checkers`: **32 / 32 PASS**
  - `make test_ir_verify_fast`: PASS
  - `make test_ir_mutation_dast_smoke`: **179 / 179 PASS**（triple oracle 一致）
  - `make proof_check`: PASS（0-byte theorem erasure 確認）
  - `make test_axiom_kernel`: **42 / 42 PASS** / `test_axiom_security_check`: **48 / 48 PASS** / `test_axiom_simulation`: **52 / 52 PASS**
- **3 段階セルフホスティングブートストラップ ＆ バイナリ**:
  - Stage 0a Self-SAST: `120c_uniqueness_region.scm` / `122_fbip_reuse.scm` ともに **0 違反**
  - `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **stage2-modular == stage3-modular ビット完全一致**（SHA-256: `122de4211235138194d562a16a028bd2bf7fb4c041b0c440b6b9dac5c2865fe2`, `bin/proteus-boot`: `13,096,592 B`, Stage 3 smoke test `output: 42`）
  - `make -j4 jit cng vm`: PASS

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 一意性/リージョン `femto` ＋ FBIP / Region-rewind `pico` によりリスト・木変換マイクロベンチのヒープ確保量が実測で削減されること（FBIP: `-99.998%`, Region-rewind: `-100.000%`）
- [x] 強制 GC ストレスおよび `call/cc`・`dynamic-wind`・例外脱出負例テストでメモリ破壊・UAF が 0 件であること
- [x] `make test_axiom_typed_lir`、`make test_r7rs_aot`、`make verify_kernel_boundary`、および関連 IR 検証スイートが PASS すること
- [x] `make verify_module_headers`、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make test_self_sast`、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
