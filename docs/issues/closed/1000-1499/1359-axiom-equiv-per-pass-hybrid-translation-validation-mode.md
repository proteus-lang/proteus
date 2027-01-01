---
ID: 1359
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Axiom equiv パス別ハイブリッド翻訳検証モード（--tv-pass=128,132c,133: Reference VM Prefilter → 記号実行・LRAT 等価証明の 2 段階自動 TV） (ID: 1359)

## 1. 概要 / Summary
現状のパス検証（`test_pass_vm_tv` や `--verify-ir`）は、構造不変条件チェックまたは小規模フィクスチャに対する Reference VM 実行テストに留まっており、実プログラムのコンパイル時に **Pass 128（[128_lir_branch_fusion.scm](../../../../src/lir/128_lir_branch_fusion.scm)）・Pass 132c（[132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)）・Pass 133（[133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm)）** 等の変換前後 `(before-lir, after-lir)` を自動的に等価性証明する **オンライン翻訳検証（Translation Validation）モード** が [pass_manager.scm](../../../../src/core/pass_manager.scm) に統合されていない。

本 Issue では、オプトイン CLI **`--tv-pass=<pass-list>`** を実装し、対象パスの入出力関数ペアに対し、
1. **Stage 1（ミリ秒高速フィルタ）**: [prefilter.scm](../../../../src/axiom/equiv/prefilter.scm)（Reference VM 境界値＋乱数差分ファジング）で明白なミスコンパイルを即座に弾き、
2. **Stage 2（全入力数学証明）**: `L_lir_core` 適格関数について [kernel.scm](../../../../src/axiom/equiv/kernel.scm) ＋ [normalize.scm](../../../../src/axiom/equiv/normalize.scm) ＋ [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)（LRAT 検証）による翻訳検証を自動実行するハイブリッド TV パイプラインを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-46 埋込み証明検証器 ＆ 関係的等価性検証アーキテクチャ](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1042 (LIR VM Differential Prefilter & CEX Cross-Check)](./1042-integrate-lir-vm-differential-prefilter-and-counterexample-crosscheck.md)
  - [pass_manager.scm](../../../../src/core/pass_manager.scm)
  - [prefilter.scm](../../../../src/axiom/equiv/prefilter.scm)
- 連携 Issue:
  - [Issue #1357 (O(1) Hash-Consing DAG ＆ キャリー正規化)](./1357-axiom-equiv-o1-hash-consing-dag-and-carry-normalizer.md)
  - [Issue #1358 (事前条件付き書き換え補題 DSL ＆ 健全性ゲート)](./1358-axiom-equiv-guarded-rewrite-lemma-dsl-and-soundness-gate.md)
  - [Issue #1343 (bv_solver / symexec の演算カバレッジ拡張 ＆ LRAT キャッシュ)](./1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [hybrid_tv.scm](../../../../src/axiom/equiv/hybrid_tv.scm)（新規・非 TCB）— `--tv-pass` / `--tv-strict` / `--tv-budget-ms` 設定・パーサ（CWE-20）、パス ID マッピング（`128` / `132c` / `133` / `all`）、関数単位ペア抽出、`L_lir_core` 適格性判定、Stage 1（`prefilter.scm` フック＋`proteus-boot` 向け `lir_semantics.scm` ベース高速具象差 Evaluator フォールバック）、Stage 2（`axiom-equiv-verify`＋`bv_solver` 出力・パス条件等価検査、予算制御付き）、統計サマリー出力・`AXIOM-TV-FAIL` / `AXIOM-TV-BUDGET` 構造化診断出力
- [x] [mk/sources.mk](../../../../mk/sources.mk) / [mk/build.mk](../../../../mk/build.mk) — `src/axiom/equiv/hybrid_tv.scm` を `PASSES`（`compiler_base_proof` 非 TCB 領域）へ追加、`src/axiom/equiv/prefilter.scm` を `c99_vm`（`build/c99_vm_in.scm` / `build/gc_c99_vm_in.scm`）へ組み込み `bin/proteus-cc` から Stage 1 Reference VM Prefilter を常時利用可能化
- [x] [prefilter.scm](../../../../src/axiom/equiv/prefilter.scm) / [equiv_compat.scm](../../../../lib/proteus/axiom/equiv_compat.scm) — `axiom-register-hybrid-tv-prefilter-hook!` への自動登録およびスタンドアロン互換スタブ
- [x] [pass_manager.scm](../../../../src/core/pass_manager.scm) — `run-single-pass` の `finalize-pass-output` にオプトイン `*hybrid-tv-hook*`（既定 OFF でオーバーヘッドゼロ）を追加
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm) — SAST ルール `'AXIOM-TV-FAIL`（`"CWE-345"`）および `'AXIOM-TV-BUDGET`（`"CWE-400"`）を登録
- [x] [module_header.scm](../../../../src/core/module_header.scm) — `hybrid_tv.scm` / `pass_manager.scm` フックおよび `c99_vm` 参照 `obs_spec` 7 シンボルをエクスポート登録
- [x] [driver.scm](../../../../src/driver/driver.scm) — `--tv-pass=<list>` / `--tv-strict` / `--tv-budget-ms=<N>` CLI 解析（CWE-20 `DRV-TV-001`）、終了時サマリー出力、Polyglot C99 転送
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm) — `--tv-pass=<list>` / `--tv-strict` / `--tv-budget-ms=<N>` CLI 解析（CWE-20 `DRV-TV-001`）、`-O1` 直接 `optimize-peephole-fixpoint` 接続、終了時サマリー出力
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `test_pass_hybrid_tv_unit` / `test_pass_hybrid_tv` ターゲット追加および `lint_sexpr` / `IR_VERIFY_CORE_18_TARGETS` 登録
- [x] [test_pass_hybrid_tv.scm](../../../../tests/axiom/test_pass_hybrid_tv.scm) / [test_pass_hybrid_tv.sh](../../../../tests/axiom/test_pass_hybrid_tv.sh)（新規）

> **注記（非侵襲ラッパー・TCB ラチェット維持）**: TCB ラチェット対象 4 ファイル（`kernel.scm`, `lrat_checker.scm`, `obs_spec.scm`, `security_check.scm`、計 `1473/1600` 行）および [128_lir_branch_fusion.scm](../../../../src/lir/128_lir_branch_fusion.scm) / [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) / [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) 本体は無変更。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1359-axiom-equiv-per-pass-hybrid-tv`

### 4.1 脅威分析・セキュリティ要件 (Threat Model & Security Requirements)
| 脅威ベクトル | CWE | 対策・要件 |
| :--- | :---: | :--- |
| **CLI インジェクション / 不正フラグ引数** | CWE-20 | `--tv-pass` は許可リスト（`128`, `132c`, `133`, `all`, または登録済みパス ID、最大 32 トークン）のみ受理し、不正値は `DRV-TV-001` で即時拒否。`--tv-budget-ms` は `[1, 60000]` の整数に厳格制限。 |
| **検証 DoS / コンパイル時間無制限化** | CWE-400 / CWE-835 | 関数あたり `--tv-budget-ms`（既定 500 ms）を `current-time-monotonic-us` で監視。超過は `timeout-unknown` に分類し、`--tv-strict` 指定時は `AXIOM-TV-BUDGET` で Fail-Closed 拒否。 |
| **ミスコンパイルの見逃し** | CWE-345 | Stage 1 具象差不一致または Stage 2 記号/BV 反例（出力・パス条件とも）は必ず構造化 `(diagnostic (code AXIOM-TV-FAIL) ...)` 具体反例付きで Fail-Closed 停止。 |
| **TCB 肥大化・既定ビルドへの副作用** | CWE-807 / CWE-269 | `hybrid_tv.scm` は非 TCB に分離（TCB ラチェット 4 ファイル無変更、`1473/1600` 行維持）。`--tv-pass` 未指定時は完全 no-op（`make check_scheme_no_diff` 0 diff）。 |

### 4.2 ステップ別実装手順 (Step-by-Step Changes)
1. **非 TCB ハイブリッド TV エンジン `src/axiom/equiv/hybrid_tv.scm` 新設**: 完了
2. **`prefilter.scm`・`mk/sources.mk`・`mk/build.mk`・`module_header.scm` 配線**: 完了
3. **`pass_manager.scm` & `proof_verifier.scm` 統合**: 完了
4. **`driver.scm` & `c_driver.scm` CLI 配線**: 完了
5. **単体・E2E テスト作成（`test_pass_hybrid_tv.scm` / `.sh` / `mk/test_compiler.mk`）**: 完了

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `bin/proteus build --tv-pass=128,132c,133` および `bin/proteus-cc -O2 --tv-pass=132c,133` が実プログラムに対して誤検知ゼロで完走し、`proved` / `vm-only-unsupported-op` / `timeout-unknown` / `counterexample-failed` の `[axiom-tv]` サマリーを出力すること
- [x] 意図的に注入した誤最適化（定数誤り・境界条件ミス・符号ミス）を Stage 1 / Stage 2 で検出し、`(diagnostic (code AXIOM-TV-FAIL) ...)` 具体反例付きで Fail-Closed 停止すること
- [x] 不正な `--tv-pass` / `--tv-budget-ms` 引数が CWE-20（`DRV-TV-001`）で拒否され、`--tv-strict` が `timeout-unknown` を Fail-Closed 拒否すること
- [x] `--tv-pass` 未指定時の通常ビルドと出力が 1 ビットも変わらないこと（`make check_scheme_no_diff` 0 diff）および TCB ラチェット無増（`make verify_tcb_ratchet` 1473/1600 行維持）
- [x] `make test_pass_hybrid_tv test_pass_vm_tv test_axiom_prefilter test_axiom_kernel test_axiom_rewrite_lemmas` がすべて PASS すること
- [x] `make verify_tcb_ratchet verify_kernel_boundary verify_zero_gauche lint_sexpr verify_md_links` がすべて PASS すること
- [x] `./bootstrap.sh && make -j4 jit cng vm proteus-cc`（3-stage `stage2 == stage3`）、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression` がすべて PASS すること

---

## 6. 実装・検証サマリー / Implementation & Verification Summary
- **主な技術ポイント**:
  - `stage2-bv-path-cond` を実装し、`axiom-equiv-verify` が `path-cond-mismatch`（例：`%jb` vs `%jbe` の 1 境界値オフバイワン）を返した際にも `axiom-bv-check-formula` で `(p1 <=> p2)` を厳密検証して具体反例付き `AXIOM-TV-FAIL` を検出可能化（ガード等価でも共同封印なしの場合は `vm-only-unsupported-op` へ安全分類し偽陽性・偽証明ともにゼロ）
  - `verify_module_headers` で検出した `c99_vm` → `compiler_base_proof` の `obs_spec` 7 シンボルを `src/core/module_header.scm` に追記し 0 エラー化
- **検証結果**:
  - `test_pass_hybrid_tv_unit`: **30 / 30 PASS**（定数誤り・境界ミス `%jb`/`%jbe`・符号ミス `sar`/`shr`・非コア分類・`proteus-boot` フォールバック・`--tv-strict`）
  - `test_pass_hybrid_tv.sh` E2E: **6 / 6 PASS**（`bin/proteus build --tv-pass=128,132c,133` → 19、`bin/proteus-cc -O2 --tv-pass=132c,133` → 33、不正引数 `DRV-TV-001`）
  - 回帰 Axiom: `test_axiom_prefilter` **23 / 23**、`test_pass_vm_tv` **12 / 12**、`test_axiom_kernel` **53 / 53**、`test_axiom_rewrite_lemmas` **49 / 49**、`test_proteus_axiom_equiv_lib` **8 / 8**（全 5 モード各 **13 / 13**）
  - `verify_tcb_ratchet`: **PASS**（`total=1473/1600 lines, 0 forbidden symbols`） / `verify_kernel_boundary`: **PASS** / `verify_module_headers`: **PASS**（0 エラー） / `lint_sexpr`: **812 file(s) PASS**
  - 3-stage `./bootstrap.sh && make -j4 jit cng vm proteus-cc`: **PASS**（全 18 モジュール・`proteus_kernel_stdlib`・ELF 完全一致、SHA-256: `ce5fe1cb5fa25e07106ea0c26fdb15bf90f6f149b846b8361204617200db2e53`、`15,966,560 B`）
  - `./build/verify_public_claims --sync`: 同期済み
  - `SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`: **PASS**
