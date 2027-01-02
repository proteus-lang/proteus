---
ID: 1395
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Proteus Scheme フロントエンドの第2二村射影導出化（ステージ多相評価器 SSOT → `--frontend=cogen` 切替 ＆ 3-Stage セルフホスト不動点実証） (ID: 1395)

## 1. 概要 / Summary
現在の Proteus 本番コンパイラ（`bin/proteus` / `bin/proteus-modular`）は、R7RS Scheme の脱糖・部分評価・ANF 変換（`src/frontends/scheme/025..070`）を手書きのマルチパスコンパイラとして実装しており、[scheme_interp.scm](../../src/workbench/scheme_interp.scm) / [eval_in_language.scm](../../src/core/eval_in_language.scm) のステージ多相評価器とは二重管理（意味論ドリフトのリスク）になっている。

本 Issue では、[Issue #1394](./closed/1000-1499/1394-cogen-r7rs-full-semantics-and-production-mir-bridge.md) および [Issue #1363](./closed/1000-1499/1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)（PSDS BTA）を基盤に、**単一のステージ多相 Scheme 評価器（SSOT）へ第2二村射影（`futamura-second-projection` / Direct Cogen）を適用して Proteus 自身の Scheme フロントエンドコンパイラ（`L_src -> L_core -> L_anf`）を自動導出**し、`driver.scm` に `--frontend=cogen` 切替経路と手書きフロントエンドとの全量差分検証を導入する。最終目標として、第2射影導出フロントエンドを経由した Proteus 自身の 3-Stage セルフホスト不動点（`stage2 == stage3`）を実証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-11 多言語フロントエンド共通基盤設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
- 前提・連携 Issue:
  - [Issue #1363 (PSDS フィールド粒度 BTA ＆ Fast/Opt プロファイル)](./closed/1000-1499/1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)
  - [Issue #1369 (Direct Cogen 自己再生固定点 ＆ CI 必須ゲート化)](./closed/1000-1499/1369-cogen-multilang-fixpoint-and-quadruple-oracle-ci-gate.md)
  - [Issue #1394 (Direct Cogen の R7RS 実用意味論拡張 ＆ 本番 MIR/LIR 直結)](./closed/1000-1499/1394-cogen-r7rs-full-semantics-and-production-mir-bridge.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [eval_in_language.scm](../../src/core/eval_in_language.scm)
- [ ] [scheme_interp.scm](../../src/workbench/scheme_interp.scm)
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [070_anf.scm](../../src/frontends/scheme/070_anf.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/workbench/test_scheme_frontend_cogen_parity.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1395-scheme-frontend-second-futamura-derivation`

> （`polish-issue` フェーズで詳細化予定）

1. R7RS-small＋Proteus セルフホストサブセット（`syntax-rules` 展開後 `L_src`）を受理する単一のステージ多相評価器 SSOT を整備し、`Now` 辞書による参照評価と `Later` 辞書による `L_anf` 残余化を統合する。
2. `driver.scm` に `--frontend=handwritten|cogen` オプション（デフォルト互換維持）を追加し、`--frontend=cogen` 経路が第2二村射影で導出されたフロントエンドを用いて `L_anf` を生成し、下流の既存最適化・LIR・ネイティブバックエンドへ渡す構成を構築する。
3. 既存の `test_fast`・R7RS・SRFI 回帰テストおよび Proteus コンパイラ自身のセルフホストビルドに対し、`--frontend=handwritten` と `--frontend=cogen` の実行結果・生成コード品質・コンパイル時間／Peak RSS を比較検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--frontend=cogen` 経路が R7RS コア・SRFI テスト群において手書きフロントエンド（`--frontend=handwritten`）と 100% 同一の実行結果を返すこと
- [ ] 第2二村射影導出フロントエンド（`--frontend=cogen`）を用いて Proteus コンパイラ自身をセルフコンパイルし、Stage 2 == Stage 3 のビット完全一致不動点に到達すること
- [ ] デフォルト経路の回帰（`check_scheme_no_diff = 0 diff`）および CWE-400 リソースバウンド（コンパイル時間・Peak RSS 許容範囲内）を満たし、Proteus 5 大品質ゲートを全通過すること
