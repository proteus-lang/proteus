---
ID: 1299
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 最適化基盤 Phase O3: 静的一意性解析（Femtopass）・GC 互換限定 FBIP（Drop-Reuse）＆ スコープリージョン推論 (ID: 1299)

## 1. 概要 / Summary
Proteus の Zero-libc 世代別コピー GC 特性に最適化した形で、**ヒープアロケーションと GC 停止時間を大幅削減する** 2 つのメモリ表現最適化を導入する（**最適化基盤 Phase O3**）。全面的な参照カウント型 Perceus ランタイムは採用せず、静的解析で証明可能な範囲のみをゼロコスト変換する。

- **静的一意性解析 ＆ リージョン推論（`define-femtopass`）**: [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm) のエスケープ解析を拡張し、(a) 静的単一所有（一意）値、(b) レキシカルスコープ外へ非エスケープな一時オブジェクト群（リージョン閉包）を推論する。
- **GC 互換限定 FBIP（Drop-Reuse `define-picopass`）**: 一意と証明されたイミュータブル `cons` / 小レコード更新をインプレース上書き再利用へ変換する。世代別 GC のライトバリア契約を厳守し、[typed_lir.scm](../../src/axiom/typed_lir.scm) の `borrow` 契約と整合させる。
- **スコープリージョン巻き戻し（Arena Rewind `define-picopass`）**: 非エスケープな短命オブジェクト群を専用マーク付きバンプ領域へ配置し、スコープ離脱時に `%hp` 巻き戻しのみで $O(1)$ 解放する。`call/cc`・例外送出でスコープ境界を跨ぐ経路は Fail-Closed で通常ヒープ確保へ倒す。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-31 Zero-libc 純 Scheme ベアメタルランタイム設計書](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)
- [ ] [130_lir.scm](../../src/lir/130_lir.scm)
- [ ] [131_lower_managed_dialect.scm](../../src/lir/131_lower_managed_dialect.scm)
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)
- [ ] [tests/compiler/](../../tests/compiler/)
- [ ] [tests/runtime/](../../tests/runtime/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1299-opt-o3-uniqueness-fbip-region`

> （`polish-issue` フェーズで詳細化予定）

1. `120a_escape_analysis.scm`（Phase O1 分割後）を拡張し、一意性（単一消費）とレキシカルリージョン閉包性を非破壊 `define-femtopass` として算出する。
2. 証明済み一意 `cons` / 小レコード更新に対する GC ライトバリア整合済み FBIP（Drop-Reuse）`define-picopass` を実装する。
3. `call/cc` / 例外境界を跨がないスコープ限定の `%hp` 巻き戻しリージョン `define-picopass` と `131_lower_managed_dialect.scm` 降格を実装する。
4. GC 強制発火ストレス・`call/cc`/例外脱出負例・リスト/木変換アロケーション削減ベンチマークを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 一意性/リージョン `femto` ＋ FBIP / Region-rewind `pico` によりリスト・木変換ベンチのヒープ確保量が実測で削減されること
- [ ] GC 強制発火ストレスおよび `call/cc`・例外脱出負例テストでメモリ破壊・UAF が 0 件であること
- [ ] `make test_r7rs_aot`、`make verify_kernel_boundary`、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
