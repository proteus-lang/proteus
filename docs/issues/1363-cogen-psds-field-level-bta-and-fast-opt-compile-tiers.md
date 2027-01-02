---
ID: 1363
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen BTA 高度化（フィールド粒度 PSDS 追跡 ＆ 生成 <dsl>c の --cng-opt=fast|opt 2 段階プロファイル統合） (ID: 1363)

## 1. 概要 / Summary
現行の `(proteus workbench stage)`（[stage_impl.scm](../../lib/proteus/workbench/stage_impl.scm)）はスカラー値の 2 値タグ（`now` / `later`）のみを扱っており、レコード・環境フレーム・スキーマ・リスト等のデータ構造が「一部フィールドはコンパイル時確定（`Now`）、一部フィールドは実行時値（`Later`）」となる **部分静的データ構造（PSDS: Partially Static Data Structures）** をフィールド単位で保持・畳み込みできていない。その結果、構造体全体が `Later` に降格し、残余コードに不要なヒープ確保・フィールド探索・型タグ検査が残存する。

また、Direct Cogen が生成するスタンドアロン `<dsl>c` には Fast-Compile Tier（[Issue #1088](./closed/1000-1499/1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit.md)）の 2 段階プロファイル（`--cng-opt=fast|opt`）が未接続であり、開発時の即時実行と出荷時のフル最適化を切り替えられない。

本 Issue では、`stage_impl.scm` と `derive-cogen-compiler` の BTA をフィールド粒度 PSDS 追跡へ高度化し、エスケープ解析（Phase O3）および `--cng-opt=fast|opt` プロファイルと協調させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #871 (PSDS & Dual Source Span Provenance)](./closed/0500-0999/871-support-psds-and-dual-source-span-provenance.md)
  - [Issue #1088 (Fast Baseline Codegen Tier)](./closed/1000-1499/1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit.md)
  - [stage_impl.scm](../../lib/proteus/workbench/stage_impl.scm)
- 連携 Issue:
  - [Issue #1362 (Stream / CPS 直結パース＆降格)](./closed/1000-1499/1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)
  - [Issue #1366 (生成 <dsl>c マルチバックエンド輸出工場対応)](./1366-cogen-generated-dslc-multi-backend-export-and-dsl-examples.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [stage_impl.scm](../../lib/proteus/workbench/stage_impl.scm)
- [ ] [workbench_impl.scm](../../lib/proteus/workbench/workbench_impl.scm)
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [120c_uniqueness_region.scm](../../src/frontends/scheme/120c_uniqueness_region.scm)
- [ ] `tests/workbench/test_cogen_psds_bta_and_tiers.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1363-cogen-psds-bta-and-fast-opt-tiers`

> （`polish-issue` フェーズで詳細化予定）

1. [stage_impl.scm](../../lib/proteus/workbench/stage_impl.scm) に第 3 のステージ表現 `psds`（レコード・ベクタ・連想環境のフィールドごとに `now` / `later` / ネスト `psds` を保持するハイブリッドノード）を追加し、静的フィールド参照の即値化・固定オフセット化・不要ラッパ構造体のスカラー分解（SRA 協調）を実装する。
2. 動的コンテキストへエスケープする PSDS のみオンデマンドに具体化（Residualize）し、再帰的展開の無限化を深度・サイズ上限（CWE-400）で Fail-Closed ガードする。
3. 生成される `<dsl>c` CLI に `--cng-opt=fast|opt` オプションを組み込み、`fast`（軽量ベースラインコード生成）と `opt`（フル PSDS 畳み込み＋O2/O3 最適化）を結果同一のまま切り替え可能にする。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] ルール定義・スキーマ構造体・環境フレーム等の PSDS において、静的フィールドの参照・分岐が残余コードから完全に消滅すること
- [ ] エスケープする PSDS が安全に具体化され、通常評価（`Now`）と残余コード実行結果が 100% 一致すること
- [ ] 生成 `<dsl>c` の `--cng-opt=fast` と `--cng-opt=opt` が同一結果を返し、`fast` のコンパイル時間短縮および `opt` の実行高速化・コード削減が確認できること
- [ ] `make test_psds_provenance`、`make test_workbench_cogen`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
