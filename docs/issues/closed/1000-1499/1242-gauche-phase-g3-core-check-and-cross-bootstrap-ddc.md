---
ID: 1242
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Gauche 0.9.15 Phase G3: `make -C src check` 51 スイート完全通過およびクロス・ブートストラップ DDC 実証 (ID: 1242)

## 1. 概要 / Summary
[DSN-33-47](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G3 として、Phase G2（[Issue 1241](1241-gauche-phase-g2-core-91-tu-and-gosh-boot.md)）で起動した `proteus-cc` 製 Gauche `src/gosh` により **`make -C src check` 全 51 コアテストスイートを 100% PASS** させる。

さらにその `proteus-cc` 製 `gosh` 上で `build/c_driver_runner.scm` を実行して Lua 5.4.7 ELF をビルドし、GCC 製 `gosh` が生成した Lua 5.4.7 ELF とビット完全一致（SHA-256 一致）することを示す **異種処理系間 Diverse Double-Compiling（DDC）** を実証する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-47: Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
  - [DSN-33-44: Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](../../../designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md)
- 関連要件:
  - `REQ-FR-02`（[REQ-01-system_requirements.md](../../../requirements/REQ-01-system_requirements.md)）
  - `F-02`（[REQ-02-feature_list.md](../../../requirements/REQ-02-feature_list.md)）
- 前提 Issue: [1241](1241-gauche-phase-g2-core-91-tu-and-gosh-boot.md)
- 後続 Issue: [1243](../../1243-gauche-phase-g4-boehm-gc-self-compilation.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/frontends/c99/sema.scm](../../../../src/frontends/c99/sema.scm)・[src/frontends/c99/c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)・[src/frontends/c99/lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)・[src/frontends/c99/preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm)・[src/vm/lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（glibc `__sigsetjmp`/`siglongjmp` 外部 ABI 保持、`.sbi PCH` ホスト非依存 `float-lit` および C 型位置 `'f32` ↔ `'c-f32` コーデック）
- [x] [src/lir/132b_c99_mem2reg.scm](../../../../src/lir/132b_c99_mem2reg.scm)・[src/lir/133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm)・[src/lir/133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm)（`__sigsetjmp` の `returns_twice` / 最適化保護追加）
- [x] [src/backends/x86_64/140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)・[src/backends/x86_64/143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm)（`sigsetjmp`/`__sigsetjmp`/`longjmp`/`_longjmp`/`siglongjmp` のレイアウト・TCO 保護追加）
- [x] [mk/test_c99.mk](../../../../mk/test_c99.mk)・[Makefile](../../../../Makefile)
- [x] [DSN-33-47](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)（実証結果 §4.1 の反映）
- [x] 新規テスト・検証スクリプト: `tests/c99/test_gauche_core_check.sh`、`tests/c99/test_c99_gauche_g3_regressions.{scm,sh}`、`tests/c99/test_gauche_cross_bootstrap_ddc.sh`

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-494 / サプライチェーン信頼（DDC 完全性）** | ビルドディレクトリ混在やホスト依存パスの混入により、GCC 製 `gosh` と `proteus-cc` 製 `gosh` の出力比較が偽陽性・偽陰性になる | 両者のビルド出力先を完全分離し、`-ffile-prefix-map` でパスを正規化した上で SHA-256 を厳密比較する（不一致時は即非ゼロ終了 / Fail-Closed） |
| **CWE-704 / CWE-787**（サイレント誤コンパイル） | 最適化や型変換の誤りで一部テストがスキップ・誤通過、あるいは潜在的なメモリ破壊を見逃す | 全 51 スイートをスキップ 0 で実行し、失敗 TU は GCC ベースライン `.o` との二分探索差し替えで確実に切り分け、すべての修正に最小再現回帰テストを追加する |
| **CWE-119**（任意の `computed goto` 間接ジャンプ安全性） | `vm.c` 向けに `&&label` / `goto *expr` を導入する場合、任意アドレスへのジャンプや関数外ラベル漏出の危険がある | 標準 `switch` フォールバックで DDC 比 `1.39×`（206s vs 287s）と実用十分であったため、`computed goto` 導入は見送り攻撃面を増やさない |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1242-gauche-phase-g3-core-check-and-cross-bootstrap-ddc`

1. **Step G3-1: 再現可能な 51 スイート実行ハーネス作成**
   - `tests/c99/test_gauche_core_check.sh` を作成し、`Gauche-0.9.15.tgz` の SHA-256（`3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783`）検証、`proteus-cc` 製 `src/gosh` ビルド（`compile.c` 単独 `ulimit -s 8192`）、および全 51 スイートの実行・失敗分類ログ出力を自動化した。

2. **Step G3-2: 失敗スイートの原因切り分け・修正・回帰テスト化**
   - `thread.scm` の `SIGSEGV` を二分探索と `gdb` で切り分け、glibc `<pthread.h>` の `__sigsetjmp` / `siglongjmp` が `__proteus_setjmp` / `__proteus_longjmp` へ書き換えられて `PTR_MANGLE` 済み `jmp_buf` ABI を破壊していた根本原因を特定・修正した。
   - 最小再現ケースを `tests/c99/test_c99_gauche_g3_regressions.{scm,sh}` に追加し、`mk/test_c99.mk` / `Makefile` へ結線した。

3. **Step G3-3: `vm.c` 性能評価と `computed goto` 導入判断**
   - 標準 `switch` フォールバック（`-Ddispatch_table=vminsn_offsets`）で 51/51 PASS（37s）および Lua 5.4.7 DDC（GCC `gosh` 206s vs `proteus-cc` `gosh` 287s = **1.39×**）を達成したため、`computed goto` は導入不要と判断した。

4. **Step G3-4: クロス・ブートストラップ DDC ハーネス実装**
   - `tests/c99/test_gauche_cross_bootstrap_ddc.sh` および `mk/test_c99.mk` / `Makefile` の `test_gauche_cross_bootstrap_ddc` ターゲットを実装し、全 33 Lua `.o` と最終静的 ELF64 の SHA-256 ビット完全一致、および両 ELF での Lua 26 モジュール公式テスト PASS を確認した。

5. **Step G3-5: 実証結果の設計書同期**
   - `make -C src check` 51/51 結果・DDC ハッシュ値・所要時間を [DSN-33-47](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) §4.1 に記録した。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `proteus-cc` 製 `src/gosh` で `make -C src check` 全 **51/51 テストスイート PASS**（失敗 0・クラッシュ 0・スキップ 0）すること
- [x] `make test_gauche_cross_bootstrap_ddc` で、`proteus-cc` 製 `gosh` と GCC 製 `gosh` が `build/c_driver_runner.scm` から生成した Lua 5.4.7 ELF の SHA-256 がビット完全一致し、両バイナリで Lua テストスイートが PASS すること
- [x] 新規回帰 `test_c99_gauche_g3_regressions` および既存スイート（`test_c_ddc`、`test_proteus_cc_native`、`test_c99_gauche_g1_compat`、`test_c99_gauche_g2_features`）が全件 PASS すること
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が全件 PASS すること

---

## 7. 検証結果サマリー / Empirical Verification Summary
- **`make test_gauche_core_check`（最終 `bin/proteus-cc` 全 91 TU 再ビルド 120s）**: **51/51 スイート PASS**（`Total: 21439 tests, 21439 passed, 0 failed, 0 aborted, 0 crash, 0 skip`、`test-summary-check` exit 0、実行時間 37s、`compile.c` 5,872,832 B、`gosh-proteus` 14,277,848 B）。
- **`make test_gauche_cross_bootstrap_ddc`**: **PASS**
  - Chain A（GCC 製 `gosh`、`JOBS=4`）: `206s`（398,032 B）
  - Chain B（`proteus-cc` 製 `gosh`、`JOBS=4`）: `287s`（398,032 B、**1.39×**）
  - 全 33/33 Lua `.o` および最終静的 ELF64 SHA-256 **ビット完全一致**: `f642fe60c932920cb74070e47e3ba937a7ed306475e73887bec58745f0371c97`
  - Lua 5.4.7 公式テスト（`bwcoercion.lua` + `all.lua` 26/26 モジュール、`final OK !!!`）: 両 ELF で PASS
- **新規回帰 `test_c99_gauche_g3_regressions`**: Scheme **13/13**・E2E **6/6 PASS**（`pthread_cleanup_push` + `pthread_cancel`、`SIGUSR1` マスク復元、双方向クロス ABI `sigsetjmp`/`siglongjmp`）。
- **既存回帰**: `test_c99_setjmp_longjmp` PASS、`test_c99_gauche_g1_compat`（51/51 + 26/26）PASS、`test_c99_gauche_g2_features`（12/12 + 7/7）PASS、`test_c99_pch_opt`（28/28 + 18/18）PASS、`test_c_ddc`（Unit 18/18 + Tier 1–3 全件・`.sbi PCH` SHA-256 一致 `4debb7bbd5a0efe3f920b3e4a402b03d34ebd4dcbcd829733f52a3fcd53cee8f`）PASS、`test_proteus_cc_native`（全 33 Lua `.o` SHA-256 一致・19.56×/11.65×）PASS。
- **静的・セルフホスト・公開整合性ゲート**: `verify_zero_gauche` PASS、`lint_sexpr` 669 ファイル balanced PASS、`test_lint_sexpr` 27 PASS、`test_r7rs_traceability` 100% PASS、`check_scheme_no_diff` **0 diff lines**、`./bootstrap.sh` 全 14 モジュール + `proteus_kernel_stdlib` + 最終 ELF **`stage2 == stage3` SHA-256 完全一致**（`394a346753cb6aba122da89360154626b6445f44620bcc456b15b3758929c3ac`）、`verify_public_claims.py --sync && --check` PASS。
- **副次知見（後続課題）**: `bin/proteus-cc` コンパイル時 `intern-symbol`（`src/core/helpers.scm`）の DJB2 mod-`16777213` ハッシュ衝突（`"f32"` == `"dst"` == `8940465`）を検出。本 Issue では `check_scheme_no_diff` 0 diff 維持のため C99 PCH 側（`'f32` ↔ `'c-f32` コーデック）で局所解消しており、コンパイル時シンボル表の抜本対策は別 Issue で扱う。
