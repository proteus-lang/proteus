---
ID: 1299
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 最適化基盤 Phase O3: 静的一意性解析（Femtopass）・GC 互換限定 FBIP（Drop-Reuse）＆ スコープリージョン推論 (ID: 1299)

## 1. 概要 / Summary
Proteus の Zero-libc 世代別コピー GC 特性に最適化した形で、**ヒープアロケーションと GC 停止時間を大幅削減する** 2 つのメモリ表現最適化を導入する（**最適化基盤 Phase O3**）。全面的な参照カウント型 Perceus ランタイムは採用せず、静的解析で証明可能な範囲のみをゼロコスト変換する。

- **静的一意性解析 ＆ リージョン推論（`define-femtopass`）**: [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)（O1 分割後の `120a_escape_analysis.scm`）を拡張し、(a) 静的単一所有（一意）値、(b) レキシカルスコープ外へ非エスケープな一時オブジェクト群（リージョン閉包）を推論する。
- **GC 互換限定 FBIP（Drop-Reuse `define-picopass`）**: 一意と証明されたイミュータブル `cons` / 小レコード更新をインプレース上書き再利用へ変換する。世代別 GC のライトバリア契約を厳守し、[typed_lir.scm](../../src/axiom/typed_lir.scm) の `:borrow` 排他契約（`AXIOM-MEETS-001`）と整合させる。
- **スコープリージョン巻き戻し（Arena Rewind `define-picopass`）**: 非エスケープな短命オブジェクト群を専用マーク付きバンプ領域へ配置し、スコープ離脱時に `%hp` 巻き戻しのみで O(1) 解放する。`call/cc`・例外送出・GC サイクルでスコープ境界を跨ぐ経路は Fail-Closed で通常ヒープ確保へ倒す。

### 現状ベースライン（2026-12-29 実測 / post-`#1311`）
- [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)（`738` 行）: `escape-lattice`, `alias-escape-all`, `sra-all`, `alias-export-borrow-hints`（L726）がすでに稼働。
- [pass_fbip.scm](../../lib/proteus/synapse/passes/pass_fbip.scm)（`253` 行: `fbip-transform-block`, `fbip-pass`, `synapse-fbip-descriptor`）および [pass_check_affine.scm](../../lib/proteus/synapse/passes/pass_check_affine.scm)（`896` 行）: Synapse カーネル向けにアフィン／FBIP のプロトタイプ実装が存在する。Phase O3 ではこれを汎用 Scheme HIR→LIR へ安全に一般化する。
- [131_lower_managed_dialect.scm](../../src/lir/131_lower_managed_dialect.scm)（`196` 行）: `managed-dialect-opcode?`, `lower-managed-inst`, `lower-managed-dialect`。
- [typed_lir.scm](../../src/axiom/typed_lir.scm): `:borrow` 排他性検査（`%tl-check-borrow-exclusivity` → `AXIOM-MEETS-001 mutable-borrow-alias`）およびフレームリージョン検査（`%tl-valid-frame-region?`）がすでに実装済み。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-31 Zero-libc 純 Scheme ベアメタルランタイム設計書](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・連携 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./closed/1000-1499/1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1298 (Phase O2: MIR 有界 e-graph・C99 ローカル SRA・選択的 1-CFA)](./closed/1000-1499/1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR Mutation DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./closed/1000-1499/1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 既存ファイル（更新対象）
- [ ] [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)（O1 分割後は `120a_escape_analysis.scm`）
- [ ] [130_lir.scm](../../src/lir/130_lir.scm)
- [ ] [131_lower_managed_dialect.scm](../../src/lir/131_lower_managed_dialect.scm)
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)
- [ ] [pass_fbip.scm](../../lib/proteus/synapse/passes/pass_fbip.scm)（設計整合・共通化参照）
- [ ] [pass_check_affine.scm](../../lib/proteus/synapse/passes/pass_check_affine.scm)（設計整合・共通化参照）
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [tests/compiler/](../../tests/compiler/)
- [ ] [tests/runtime/](../../tests/runtime/)

### 新規予定モジュール（未作成）
- `src/frontends/scheme/120c_uniqueness_region.scm`（静的一意性・リージョン閉包 `define-femtopass`）
- `src/frontends/scheme/122_fbip_reuse.scm`（GC 互換限定 FBIP / Region-rewind `define-picopass`）

---

## 4. セキュリティ・メモリ安全性脅威分析 / Security & Memory Safety Threat Analysis (CWE)

| CWE / 脅威 | 発生シナリオ | 必須対策（Fail-Closed） |
|---|---|---|
| **CWE-416**（Use-After-Free / 早期再利用） | エイリアス残存セル、`set-car!`/`set-cdr!`/`vector-set!` による可変更新、クロージャ捕捉、複数分岐での多重参照、あるいは **`call/cc` 継続再突入** によって上書き済みセルが再参照される | 静的一意性 `femto` は上記いずれか 1 つでも検知した時点で Fail-Closed（通常新規 `cons` 確保）へ倒す。解析不動点ループは `#1320` `SAST-SELFHOST-008-FUEL` 準拠の明示燃料上限付き |
| **CWE-787**（世代別 GC ライトバリア違反） | 旧世代（tenured）へ昇格済みセルを FBIP でインプレース上書きし、nursery ポインタをライトバリアなしで書き込むと Remembered Set が破損する | FBIP フィールド書込みには必ず `%gc-write-barrier` を発行するか、同一 nursery 生存を静的証明する。`#1294` `verify-safepoint-stackmaps` および [typed_lir.scm](../../src/axiom/typed_lir.scm) の `AXIOM-MEETS-001` `:borrow` 排他検査を通過させる |
| **CWE-416 / CWE-704**（リージョン巻き戻し境界越え） | リージョン内で GC サイクルが発生して nursery `%hp` がリセットされた後、または `call/cc` / `dynamic-wind` / `raise` / `with-exception-handler` で脱出・再突入する経路、あるいは戻り値・クロージャ・外側コンテナ変異でリージョン外へ脱出する場合のダングリング参照 | `%hp` 巻き戻しは **非エスケープ・セーフポイントなし（または GC エポック一致ガード付き）・`call/cc`／例外非通過** が証明されたレキシカル領域のみに限定し、違反時は通常 GC ヒープ確保へ Fail-Closed フォールバック |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1299-opt-o3-uniqueness-fbip-region`

1. **Phase 1 — 静的一意性＆リージョン閉包解析（`src/frontends/scheme/120c_uniqueness_region.scm`）**:
   - O1 分割後の `120a_escape_analysis.scm` を拡張し、[pass_check_affine.scm](../../lib/proteus/synapse/passes/pass_check_affine.scm) の知見を参照して非破壊 `define-femtopass` として実装する。
   - エイリアス・可変プリミティブ・クロージャ捕捉・`call/cc`・`dynamic-wind`・例外境界を保守的に Fail-Closed 判定し、`#1320` 燃料上限付き不動点で収束させる。
2. **Phase 2 — GC 互換限定 FBIP（Drop-Reuse `src/frontends/scheme/122_fbip_reuse.scm`）**:
   - 証明済み一意かつ死に際のイミュータブル `cons` / 小レコード更新をインプレース再利用へ書き換える `define-picopass` を実装する。
   - 全再利用ストアに世代別 GC ライトバリア契約を付与し、`:borrow` 契約アノテーションを出力して [typed_lir.scm](../../src/axiom/typed_lir.scm)（`test_axiom_typed_lir`）で検証する。
3. **Phase 3 — スコープリージョン巻き戻し ＆ Managed Dialect 降格**:
   - 非エスケープ・セーフポイントなし（または GC エポックガード付き）・`call/cc`/例外境界非通過の短命領域に `%hp` マーク＆巻き戻し `define-picopass` を適用する。
   - [131_lower_managed_dialect.scm](../../src/lir/131_lower_managed_dialect.scm) でネイティブ x86-64 / AArch64 および `<lir-vm>` / Portable C フォールバックへ安全に降格する。
4. **Phase 4 — GC ストレス・境界負例・性能測定**:
   - 毎アロケーション強制 GC 発火ストレス、`call/cc` マルチショット再突入負例、例外アンワインド負例、リスト／木変換ヒープ確保量削減ベンチマークを追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] 一意性/リージョン `femto` ＋ FBIP / Region-rewind `pico` によりリスト・木変換マイクロベンチのヒープ確保量が実測で削減されること
- [ ] 強制 GC ストレスおよび `call/cc`・`dynamic-wind`・例外脱出負例テストでメモリ破壊・UAF が 0 件であること
- [ ] `make test_axiom_typed_lir`、`make test_ir_verify_parallel`、`make test_r7rs_aot`、`make verify_kernel_boundary` が PASS すること
- [ ] `make verify_module_headers`、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make test_self_sast`、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
