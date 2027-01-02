---
ID: 1363
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen BTA 高度化（フィールド粒度 PSDS 追跡 ＆ 生成 <dsl>c の --cng-opt=fast|opt 2 段階プロファイル統合） (ID: 1363)

## 1. 概要 / Summary
現行コードベースの以下 2 つのギャップを解消した:
1. `(proteus workbench stage)`（[stage_impl.scm](../../../../lib/proteus/workbench/stage_impl.scm)）はスカラー 2 値タグ（`now` / `later`）のみ、コアの [eval_in_language.scm](../../../../src/core/eval_in_language.scm) `<stage-val>` PSDS もペア限定であったため、レコード・ベクタ・連想環境フレームのフィールド粒度 **部分静的データ構造（PSDS）** 追跡・畳み込み・オンデマンド具体化・SRA 平坦化を実装した。
2. [cogen.scm](../../../../src/workbench/cogen.scm) の `synthesize-compiler-cli-source` および [driver.scm](../../../../src/driver/driver.scm) に、`--cng-opt=fast|opt` 2 段階プロファイル（CWE-20 allowlist、`COGEN-INVALID-OPT` Fail-Closed）を統合し、高速コンパイル（`O0` / 畳み込みスキップ）と最適化コンパイル（`O2` / 完全畳み込み）を同一結果のまま切り替え可能にした。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #871 (PSDS & Dual Source Span Provenance)](../0500-0999/871-support-psds-and-dual-source-span-provenance.md)
  - [Issue #1088 (Fast Baseline Codegen Tier)](./1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit.md)
  - [test_psds_provenance.scm](../../../../tests/workbench/test_psds_provenance.scm)
- 連携 Issue:
  - [Issue #1362 (Stream / CPS 直結パース＆降格)](./1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)
  - [Issue #1366 (生成 <dsl>c マルチバックエンド輸出工場対応)](../../1366-cogen-generated-dslc-multi-backend-export-and-dsl-examples.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [stage_impl.scm](../../../../lib/proteus/workbench/stage_impl.scm)
- [x] [stage.sld](../../../../lib/proteus/workbench/stage.sld)
- [x] [workbench_impl.scm](../../../../lib/proteus/workbench/workbench_impl.scm)
- [x] [workbench.sld](../../../../lib/proteus/workbench.sld)
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)
- [x] [120c_uniqueness_region.scm](../../../../src/frontends/scheme/120c_uniqueness_region.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [test_psds_provenance.scm](../../../../tests/workbench/test_psds_provenance.scm)
- [x] [test_proteus_workbench_libs.scm](../../../../tests/workbench/test_proteus_workbench_libs.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [test_cogen_psds_bta_and_tiers.scm](../../../../tests/workbench/test_cogen_psds_bta_and_tiers.scm)（新規）

---

## 4. セキュリティ・脅威モデルと設計制約 / Security & Constraints
- **CWE-400（再帰的 PSDS 展開・具体化爆発）**: 深度 `64`・フィールド数 `256`・ノード数 `4096` の上限を `stage_impl.scm` と `eval_in_language.scm` 双方で Fail-Closed 強制。
- **CWE-20（CLI プロファイル引数バリデーション）**: `--cng-opt=<tier>` は `fast` / `opt` のみ厳格 allowlist 受理し、未知値・欠損値は `proteus --cogen` および生成 `<dsl>c` 双方で `COGEN-INVALID-OPT`（終了コード `1`）で Fail-Closed 拒否。
- **ゼロ埋込・Wasm 予算 ＆ Scheme 不変性**: `(proteus workbench)` ゼロ埋込・ホットリロード維持（`nm=0`）、`proteus-codegen-preview.wasm = 7,653,531 B`（`7.30 MiB < 7.5 MiB`, 余白 `205.8 KiB`）、`check_scheme_no_diff` 0 diff。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1363-cogen-psds-bta-and-fast-opt-tiers`

1. [stage_impl.scm](../../../../lib/proteus/workbench/stage_impl.scm) / [stage.sld](../../../../lib/proteus/workbench/stage.sld) / [workbench.sld](../../../../lib/proteus/workbench.sld): 第 3 ステージ表現 `#(%wb-stage psds <kind> <payload>)`（`record`/`vector`/`env`/`pair`）、`stage-psds-ref`/`set`/`has-field?`/`sra-flatten`/`residualize`、`stage-if` の同一スキーマフィールド単位マージ（`now`+`psds` 自動リフト含む）および不一致スキーマ安全具体化、`stage-verify-tower-collapse` 禁止シンボル拡張を実装。
2. [workbench_impl.scm](../../../../lib/proteus/workbench/workbench_impl.scm): `%wb-eval-ast` に `quote`/`make-record`/`record-ref`/`record-set`/`vector`/`vector-ref`/`env-extend`/`env-ref` を追加。
3. [eval_in_language.scm](../../../../src/core/eval_in_language.scm) / [120c_uniqueness_region.scm](../../../../src/frontends/scheme/120c_uniqueness_region.scm) / [module_header.scm](../../../../src/core/module_header.scm): コア `<stage-val>` PSDS API（`stage-make-record`/`record-ref`/`record-set`/`make-vector`/`vector-ref`/`make-env`/`env-ref`/`psds-residualize`）と読み取り専用 Phase O3 ヘルパ `uniqueness-psds-scalar-frame-safe?` を実装。
4. [cogen.scm](../../../../src/workbench/cogen.scm) / [driver.scm](../../../../src/driver/driver.scm): `cogen-cng-opt-tier`/`set-cogen-cng-opt-tier!`/`parse-cogen-cng-opt-str` および `--cng-opt=fast|opt`（`<dsl>c` の `*cg-fold*` 制御 + バックエンド `--opt-level O0|O2`、不正値 `COGEN-INVALID-OPT`）を統合。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] レコード・ベクタ・環境フレーム等の PSDS において、静的フィールドの参照・分岐が残余コードから完全に消滅し、`stage-verify-tower-collapse` が `#t` を返すこと
- [x] エスケープする PSDS や `stage-if` 不一致スキーマが安全に具体化され、`wb-eval-now` と残余コード実行結果が 100% 一致すること
- [x] CWE-400（深度／フィールド数／ノード数）および CWE-20（`--cng-opt=invalid` → `COGEN-INVALID-OPT`）の Fail-Closed ガードが機能すること
- [x] 生成 `<dsl>c` の `--cng-opt=fast` と `--cng-opt=opt` が同一結果を返し、残余コード削減（`fast=124 B vs opt=88 B`, `-29.0%`）が確認できること
- [x] `proteus-codegen-preview.wasm < 7.5 MiB`（`7.30 MiB`）および `(proteus workbench)` のゼロ埋込・ホットリロードが維持されること
- [x] 全品質ゲート PASS（下記検証サマリ参照）

---

## 7. 検証サマリ / Verification Summary
- **`make lint_sexpr` / `verify_module_headers` / `verify_zero_gauche`**: PASS（`818` ファイル, 0 errors）
- **`make test_psds_provenance`**: PASS（全 5 グループ）
- **`make test_cogen_psds_bta_and_tiers`**: PASS（全 4 グループ + E2E: `fast=42` / `opt=42`, residual Scheme `124 B -> 88 B` `-29.0%`, `COGEN-INVALID-OPT` rejected on both `<dsl>c` and `bin/proteus build --cogen`）
- **`make test_proteus_workbench_libs`**: PASS（5 実行モード + AOT ELF + zero-embed `nm=0` + hot-reload + Group 7 PSDS/SRA/merge/CWE-400）
- **`make test_workbench_cogen`** / **`make test_mini_rules_e2e`**: PASS
- **`make test_opt_o3`**: PASS（FBIP `99.998%`, Region `100.000%`, `PROTEUS_GC_STRESS=1` x86-64/C parity）
- **`make test_r7rs_traceability`**: PASS（`203` `.sld` / `86` `.scm`）
- **`make test_proteus_codegen_preview_wasm_e2e`**: PASS（全 8 グループ, `7,653,531 B` / `7.30 MiB < 7.5 MiB`, 余白 `+210,789 B / 205.8 KiB`）
- **3 段階 `./bootstrap.sh && make -j4 jit cng vm`**: PASS（Stage 0a `0 violations`, 0b PASS, 0c `83/83`, 全 18 モジュール + `proteus_kernel_stdlib` + ELF `stage2 == stage3` SHA-256 `c9ce8beb91764e71839de807e30b2f1c8bb0efadc4c16cad9280b510f5239cca`, `16,117,320 B`）
- **`make sync_public_claims` / `make verify_public_claims`**: PASS
- **`SKIP_STATIC_GATES=1 make test_fast`**: PASS（`check_scheme_no_diff`: 0 diff, Pass 120: `26/26`）
- **`make test_verify_regression`**: PASS（`73/73`）
- **`bash .githooks/pre-commit`**: PASS（コミット直前のクリーン #1363 ステージで確認）
