---
ID: 1314
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] build/ 共有制約の解消によるテスト並列実行化および検証ゲート高速化 (ID: 1314)

## 1. 概要 / Summary
現状ほぼ全てのテストターゲットが共有ディレクトリ `build/` 直下へ中間ランナー・生成物を書き出すため `make -j4` での並列実行時に競合リスクがあり、IR 検証 V1〜V4 関連ゲート一式を直列実行すると時間がかかっていた。また各テストが毎回巨大な `build/compiler_passes.scm` の連結・再読込と重複した `LINT_SEXPR_CHECK` を行っていた。

本 Issue では IR 検証・Axiom テスト群（`29` ターゲット）の一時生成物を `build/tests/<target>/` へ隔離し、CWE-22 検証付き `PROTEUS_TEST_BUILD_DIR` ヘルパー（[`common.scm`](../../../../tests/passes/common.scm)）を導入した。さらに読み取り専用成果物＋一括 `lint_sexpr` の事前ビルド（Phase 1）と `22` ターゲット並列実行（Phase 2）を分離する `test_ir_verify_parallel` ターゲットを追加し、CI（[`ci.yml`](../../../../.github/workflows/ci.yml)）の `IR Verification Gates` へ統合した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1293 (IR 検証 Phase V1: CI 統合＆ゼロ Gauche DAST)](./1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)
  - [Issue #1297 (最適化基盤 Phase O1: 6 大モノリス Pass の物理分割)](../../1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [test_suites.mk](../../../../mk/test_suites.mk)（既存 `TEST_JOBS` / `SKIP_PER_TEST_LINT` 規約）

---

## 3. 変更ファイル / Changed Files
- [tests/passes/common.scm](../../../../tests/passes/common.scm): CWE-22 安全パス検証 `%test-safe-build-dir?`、`test-build-dir`、`test-build-path` ヘルパー追加（空文字・先頭 `/`・NUL バイト・`..` セグメントを拒否して既定パスへフォールバック）
- [mk/test_compiler.mk](../../../../mk/test_compiler.mk):
  - `29` ターゲットを `build/tests/$@/` へ隔離し `PROTEUS_TEST_BUILD_DIR="build/tests/$@"` を渡すよう変更（`test_ai_repair_protocol`, `test_braun_ssa_arbitrary_cfg`, `test_loop_unswitch_bce`, `test_fuzz_lir`, `test_ir_mutation_dast_smoke`, `test_pass_vm_tv`, `test_self_sast`, `test_sast_dast_advanced`, `test_post_pass_checkers`, `test_ir_verify_v2_bridge`, `test_hir_verify_v3`, `test_sast_boundary_pack`, `self_sast`, `test_proof_dsl`, `test_proof_equiv_v2`, `test_axiom_kernel`, `test_axiom_simulation`, `test_axiom_bv_solver`, `test_axiom_security_check`, `test_axiom_prefilter`, `test_axiom_superopt_pipeline`, `test_axiom_typed_lir`, `test_axiom_equiv_of_meets`, `test_axiom_audit`, `test_axiom_trace_refinement`, `test_verify_text`, `test_analyze_diff`, `test_peephole_exhaustive`, `proof_check`）
  - 2 フェーズ並列ゲート `test_ir_verify_parallel`（`IR_VERIFY_PREBUILD_TARGETS` / `IR_VERIFY_CORE_18_TARGETS` / `IR_VERIFY_PARALLEL_TARGETS` 22 ターゲット）を追加
- [Makefile](../../../../Makefile): `test_ir_verify_parallel` を `.PHONY` へ追加
- [ci.yml](../../../../.github/workflows/ci.yml): `IR Verification Gates` を `make test_ir_verify_parallel` へ切替
- `PROTEUS_TEST_BUILD_DIR` 対応（未設定時は従来の `build/...` 既定値で単独実行互換を維持）:
  - [test_lir/test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm)（`*ir-dast-out-dir*`）
  - [test_lir/fuzz_lir_differential.scm](../../../../tests/lir/fuzz_lir_differential.scm)（`*out-dir*`）
  - [test_lir/test_fuzz_lir.sh](../../../../tests/lir/test_fuzz_lir.sh)（CWE-22 `case` 拒否、既存 `build/compiler_passes.scm` 時の再帰 `make` スキップ、`runner` 隔離）
  - [test_axiom/test_ai_repair_protocol.scm](../../../../tests/axiom/test_ai_repair_protocol.scm)（`test_1137_{valid,bad}_bundle.sexpr`）
  - [test_axiom/test_axiom_audit.scm](../../../../tests/axiom/test_axiom_audit.scm)（`test_audit_{valid,bad}_bundle.scm`）
  - [test_axiom/test_axiom_superopt_pipeline.scm](../../../../tests/axiom/test_axiom_superopt_pipeline.scm)（`test_1043_*`, `test_1062_*`；CWE-78 負例文字列は保持）
  - [test_compiler/test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm)（`test_{oversize,mixed_unsafe}_sast_pack_1316.*`；CWE-22 / SARIF 文字列アサーションは保持）

---

## 4. セキュリティ・脅威分析 / Security & Threat Analysis

| 脅威 / CWE | リスク内容 | 対策（実装済み） |
| :--- | :--- | :--- |
| **CWE-22**（パストラバーサル） | `PROTEUS_TEST_BUILD_DIR` に `..` やリポジトリ外パスが指定される | Make 側では固定 `build/tests/$@` のみ設定。Scheme 側 `%test-safe-build-dir?` で非文字列・空・先頭 `/`・NUL バイト・`..` セグメントを拒否し既定パスへフォールバック。シェル側（`test_fuzz_lir.sh`）は `/*`・`*..*`・空を `exit 1` で Fail-Closed 拒否 |
| **CWE-362**（競合状態 / TOCTOU） | 並列実行時に複数テストが同一の `build/test_*.scm` や生成物を上書き | 読み取り専用成果物（`build/compiler_passes.scm`, `build/c99_grammar_embedded.scm`, `build/proteus_stdlib.o`, `bin/proteus*`, `build/test_self_dast_smoke_bin`）は Phase 1 で直列事前生成し、Phase 2 の可変出力を `build/tests/<target>/` へ分離 |
| **CWE-377**（安全でない一時ファイル） | 予測可能な `/tmp/` 固定名の使用 | ワークスペース内隔離ディレクトリ `build/tests/<target>/` のみ使用 |
| **CWE-400**（メモリ枯渇 / OOM） | 過剰並列度で CI コンテナが OOM キル | 既存 [test_suites.mk](../../../../mk/test_suites.mk) の `TEST_JOBS`（`TEST_MEM_PER_JOB_MB=512` 準拠）を再利用 |

---

## 5. 実測ベンチマーク・`.ucng` 評価 / Benchmark & Cache Evaluation

事前ビルド済み読み取り専用成果物での実測（2026-12-29、`TEST_JOBS=4`）:

| 実行条件 | 対象ターゲット数 | real | user | sys | 直列 18 ターゲット比 |
| :--- | :---: | :---: | :---: | :---: | :---: |
| 直列ベースライン（`-j1`） | `18` | **`3m14.543s` (`194.54s`)** | `4m11.418s` | `0m8.285s` | `1.00×` |
| 並列（`-j4 SKIP_PER_TEST_LINT=1`） | `18` | **`2m20.199s` (`140.20s`)** | `4m52.315s` | `0m12.850s` | **`1.39×`（`-27.9%`, `-54.34s`）** |
| `make test_ir_verify_parallel`（Phase 1 + batch `lint_sexpr` + Phase 2） | **`22`** | **`2m22.002s` (`142.00s`)** | `5m16.137s` | `0m8.266s` | **`1.37×`（`+4` ターゲット＆一括 lint 包含で `-27.0%`）** |

- **`.ucng` キャッシュ再利用の採算性評価（見送り）**:
  - [Makefile](../../../../Makefile) L79 の通り `RUN_SCHEME` は `gosh`（Gauche）であり、`build/compiler_passes.scm` を連結したランナーを実行する構成のため、`proteus-cng` 固有の `.ucng` 永続化バイトコードキャッシュは本スイート群の起動経路には適用外。Phase 1 事前ビルド＋`SKIP_PER_TEST_LINT=1` 一括リント分離で既に競合ゼロかつ `-27.9%` 短縮を達成したため、今回の `.ucng` 導入は見送り。
- **検証済み隔離ディレクトリ**: `build/tests/{proof_check,self_sast,test_axiom_*,test_ai_repair_protocol,test_fuzz_lir,test_ir_mutation_dast_smoke,test_pass_vm_tv,test_peephole_exhaustive,test_post_pass_checkers,test_self_sast}/` へ出力が完全分離され、直近の並列・単独実行で `build/` 直下の旧テスト出力ファイルは一切更新されなかった。

---

## 6. 完了条件・検証結果 / Success Criteria (DoD)
- [x] `29` の IR 検証・Axiom ターゲットの出力先を `build/tests/<target>/` へ隔離し、`make test_ir_verify_parallel`（`22` ターゲット）で相互干渉・失敗 **`0` 件**（PASS）
- [x] 改善前（`3m14.543s`）vs 改善後（18 ターゲット `-j4`: `2m20.199s` / `-27.9%`、22 ターゲット+Phase 1: `2m22.002s` / `-27.0%`）の実測値を記録
- [x] 単独実行確認: `make test_fuzz_lir`（**`66/66 PASS`**、`build/tests/test_fuzz_lir/` 隔離）、`make test_ai_repair_protocol`（**PASS**、`build/tests/test_ai_repair_protocol/` 隔離）、`make test_ir_mutation_dast_smoke`（**`179/179 PASS`**、`[TRIPLE-LIR] 42/42/42`, `[TRIPLE-MIR] 42/42/42`）、`test_ir_verify_fast`（**`25/25 PASS`**）
- [x] 静的・契約ゲート: `verify_zero_gauche` PASS、`lint_sexpr`（`710` files balanced）PASS、`test_lint_sexpr`（`29/29`）PASS、`verify_module_headers`（`0 errors`）PASS、`test_verify_module_headers`（`17/17`）PASS、`verify_md_links`（`85 files, 0 errors`）PASS、`test_verify_md_links`（`7/7`）PASS、`ci.yml` YAML 構文 OK
