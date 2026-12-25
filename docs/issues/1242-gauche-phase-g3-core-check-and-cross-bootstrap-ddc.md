---
ID: 1242
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] Gauche 0.9.15 Phase G3: `make -C src check` 51 スイート完全通過およびクロス・ブートストラップ DDC 実証 (ID: 1242)

## 1. 概要 / Summary
[DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G3 として、Phase G2（[Issue 1241](1241-gauche-phase-g2-core-91-tu-and-gosh-boot.md)）で起動した `proteus-cc` 製 Gauche `src/gosh` により **`make -C src check` 全 51 コアテストスイートを 100% PASS** させる。

さらにその `proteus-cc` 製 `gosh` 上で `build/c_driver_runner.scm` を実行して Lua 5.4.7 ELF をビルドし、GCC 製 `gosh` が生成した Lua 5.4.7 ELF とビット完全一致（SHA-256 一致）することを示す **異種処理系間 Diverse Double-Compiling（DDC）** を実証する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-47: Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
  - [DSN-33-44: Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](../designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md)
- 関連要件:
  - `REQ-FR-02`（[REQ-01-system_requirements.md](../requirements/REQ-01-system_requirements.md)）
  - `F-02`（[REQ-02-feature_list.md](../requirements/REQ-02-feature_list.md)）
- 前提 Issue: [1241](1241-gauche-phase-g2-core-91-tu-and-gosh-boot.md)
- 後続 Issue: [1243](1243-gauche-phase-g4-boehm-gc-self-compilation.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/frontends/c99/sema.scm](../../src/frontends/c99/sema.scm)・[src/frontends/c99/c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)・[src/frontends/c99/c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm)（テスト失敗から見つかった意味解析・Lowering・ABI バグの修正）
- [ ] [src/lir/132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm)・[src/lir/132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)・[src/lir/133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)（最適化誤変換の修正）
- [ ] [src/backends/x86_64/140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)・[src/backends/x86_64/143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)（必要時の `computed goto` 間接ジャンプ LIR および Peephole 修正）
- [ ] [mk/test_c99.mk](../../mk/test_c99.mk)・[Makefile](../../Makefile)
- [ ] [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)（実証結果の反映）
- [ ] 新規テスト・検証スクリプト（本 Issue 実装時に作成）: `tests/c99/test_gauche_core_check.sh`、`tests/c99/test_c99_gauche_g3_regressions.scm`、`tests/c99/test_gauche_cross_bootstrap_ddc.sh`

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-494 / サプライチェーン信頼（DDC 完全性）** | ビルドディレクトリ混在やホスト依存パスの混入により、GCC 製 `gosh` と `proteus-cc` 製 `gosh` の出力比較が偽陽性・偽陰性になる | 両者のビルド出力先を完全分離し、`-ffile-prefix-map` でパスを正規化した上で SHA-256 を厳密比較する（不一致時は即非ゼロ終了 / Fail-Closed） |
| **CWE-704 / CWE-787**（サイレント誤コンパイル） | 最適化や型変換の誤りで一部テストがスキップ・誤通過、あるいは潜在的なメモリ破壊を見逃す | 全 51 スイートをスキップ 0 で実行し、失敗 TU は GCC ベースライン `.o` との二分探索差し替えで確実に切り分け、すべての修正に最小再現回帰テストを追加する |
| **CWE-119**（任意の `computed goto` 間接ジャンプ安全性） | `vm.c` 向けに `&&label` / `goto *expr` を導入する場合、任意アドレスへのジャンプや関数外ラベル漏出の危険がある | ターゲットは同一関数内の `c-label` アドレスに限定し、`sema.scm` および `lir_verifier.scm` で検証した `c-tu` 限定実装とする |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1242-gauche-phase-g3-core-check-and-cross-bootstrap-ddc`

1. **Step G3-1: 再現可能な 51 スイート実行ハーネス作成**
   - `tests/c99/test_gauche_core_check.sh` を作成し、`Gauche-0.9.15.tgz` の SHA-256（`3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783`）検証、`proteus-cc` 製 `src/gosh` ビルド、および `make -C src check` 全 51 スイートの実行・失敗分類ログ出力を自動化する。

2. **Step G3-2: 失敗スイートの原因切り分け・修正・回帰テスト化**
   - 失敗またはクラッシュしたスイートに対し、GCC ベースラインの `.o` ファイル群との二分探索差し替えで原因 TU を特定する。
   - `sema.scm` / `c99_lower_mir.scm` / `c99_lower_abi.scm` / `132b_c99_mem2reg.scm` / `132c_mir_ssa_opts.scm` / `133d_lir_c99_opt.scm` / `140a_x86_isel.scm` / `143c_x86_peephole_reg_mem.scm` の根本原因を `c-tu` 限定で修正する。
   - 修正ごとに最小 C 再現ケースを `tests/c99/test_c99_gauche_g3_regressions.scm` に追加し、再発を防止する。

3. **Step G3-3: `vm.c` 性能評価と必要時の `computed goto` 導入判断**
   - まず標準 `switch` フォールバック構成で 51/51 PASS を確定させる。
   - 続く DDC 実行（`build/c_driver_runner.scm`）の所要時間を計測し、実用上ボトルネックとなる場合のみ `&&label` / `goto *expr`（`%jump-indirect`、`c-tu` 限定）を導入して高速化する。

4. **Step G3-4: クロス・ブートストラップ DDC ハーネス実装**
   - `tests/c99/test_gauche_cross_bootstrap_ddc.sh` および `mk/test_c99.mk` / `Makefile` の `test_gauche_cross_bootstrap_ddc` ターゲットを実装する。
   - 分離ディレクトリで (A) GCC 製 `gosh` と (B) `proteus-cc` 製 `gosh` のそれぞれから `build/c_driver_runner.scm` を実行して Lua 5.4.7 ELF を生成し、SHA-256 ビット完全一致と両 ELF での Lua 実行テスト PASS を検証する。

5. **Step G3-5: 実証結果の設計書同期**
   - `make -C src check` 51/51 結果・DDC ハッシュ値・所要時間を [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) に記録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `proteus-cc` 製 `src/gosh` で `make -C src check` 全 **51/51 テストスイート PASS**（失敗 0・クラッシュ 0・スキップ 0）すること
- [ ] `make test_gauche_cross_bootstrap_ddc` で、`proteus-cc` 製 `gosh` と GCC 製 `gosh` が `build/c_driver_runner.scm` から生成した Lua 5.4.7 ELF の SHA-256 がビット完全一致し、両バイナリで Lua テストスイートが PASS すること
- [ ] 新規回帰 `test_c99_gauche_g3_regressions` および既存スイート（`test_c_ddc`、`test_proteus_cc_native`、`test_c99_gauche_g1_compat`、`test_c99_gauche_g2_features`）が全件 PASS すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が全件 PASS すること
