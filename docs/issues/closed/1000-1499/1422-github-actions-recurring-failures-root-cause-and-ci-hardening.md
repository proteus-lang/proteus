---
ID: 1422
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] GitHub Actions CI 障害頻発の徹底分析と構造的改善（Hadolint / AArch64 5-Way / contrib .sld / common_shared / F4 Flake / 並列ジョブ分割） (ID: 1422)

## 1. 概要 / Summary
全 4 ワークフロー（[`ci.yml`](../../../../.github/workflows/ci.yml) / [`container.yml`](../../../../.github/workflows/container.yml) / [`os_matrix.yml`](../../../../.github/workflows/os_matrix.yml) / [`pages.yml`](../../../../.github/workflows/pages.yml)）の公開実行履歴調査およびローカルでの Step 15 全量再現により、[`#1415`](./1415-eliminate-gauche-gosh-dependency-from-ci-and-precommit.md)（`c89ae83`）で解消済みの Step 3 Zero-Gauche ↔ `gosh` 乖離（[`#1411`](./1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md)）の背後で潜伏・再発していた **5 件の現役 CI 失敗**（＋既存ドリフト 1 件）をすべて特定し、根本修正した。

### 特定・解消した障害一覧
1. **[`container.yml`](../../../../.github/workflows/container.yml) — 6 連続失敗（Hadolint `SC3011`）**: [`Dockerfile`](../../../../Dockerfile) 内の `<<< "${sections}"` / `<<< "${phdrs}"` 5 箇所（107, 113, 119, 124, 128 行）を POSIX 互換 `printf '%s\n' "${var}" | grep -qE ...` へ置換し、`lint_dockerfile` ゲートを追加。
2. **`test_backend_common_shared`（`48/51 → 51/51`）**: `*backend-stdlib-num-fns*`（13→15）、`*backend-slow-stub-names*`（27→31）、`arm-pmov-canon-loc (%reg i64 %tmp2)`（`x19`→`x23`）を SSOT へ同期。
3. **`test_c_derived_sld_factory`（`51/52 → 52/52`）**: `lib/proteus/contrib/{sha256,lz4,json}/portable.sld` を `PROTEUS_OFFLINE=1 bash scripts/gen_c_derived_sld.sh --build` で再生成し、`offline --check-fresh` を回復。
4. **`test_backend_5way_diff` — AArch64 実コード生成バグ（`scm_mutual_letrec` ハング）**: `select-instructions-aarch64`（[`150a_aarch64_isel.scm`](../../../../src/backends/aarch64/150a_aarch64_isel.scm)）の `%asm-main` が `asm-main-hot` からコールドスタブ `asm-main-cold`（`.L_sp_slow_...`）へフォールスルーして無限ループしていたバグを修正。`(b L_main_epilogue_...)` + 末尾 `(%label L_main_epilogue_...)` を挿入し、回帰テスト Step 11 を追加。
5. **`test_polyglot_f4_opt_and_shadow`（Flake 対策）**: `bench_inl` の `-v` 構造検証（`sites-inlined >= 1`）を追加し、`[2/5]` マイクロベンチマークをウォームアップ 1 回＋5 回中央値判定（`1.15x` 許容）へ改善。連続 3 回 `19/19 PASS`。
6. **`test_gen_lib_registry`（`41/43 → 43/43`）**: `lib/proteus/net/tcp.sld`（11→29）および `lib/proteus/net/http.sld`（17→24）の export 数期待値を同期。
7. **[`os_matrix.yml`](../../../../.github/workflows/os_matrix.yml) / 全ワークフロー衛生**: `ci.yml` 下流を 3 並列ジョブ＋スイート別ステップ粒度へ分割、全 4 ワークフローへ `timeout-minutes` 付与、`os_matrix.yml` の Ubuntu Gauche 取得を SHA-256 検証付き（CWE-494）へ変更、`macos-latest` に `HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1` を付与。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [Dockerfile](../../../../Dockerfile) / [verify_docker_hardening.sh](../../../../scripts/verify_docker_hardening.sh) / [container.yml](../../../../.github/workflows/container.yml)
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm) / [test_150_backend_aarch64.scm](../../../../tests/passes/test_150_backend_aarch64.scm)
- [x] [test_backend_common_shared.scm](../../../../tests/backend/test_backend_common_shared.scm)
- [x] `lib/proteus/contrib/{sha256,lz4,json}/portable.sld`（再生成同期）
- [x] [test_polyglot_f4_opt_and_shadow.sh](../../../../tests/c99/test_polyglot_f4_opt_and_shadow.sh)
- [x] [test_gen_lib_registry.scm](../../../../tests/compiler/test_gen_lib_registry.scm)
- [x] [ci.yml](../../../../.github/workflows/ci.yml) / [os_matrix.yml](../../../../.github/workflows/os_matrix.yml) / [pages.yml](../../../../.github/workflows/pages.yml)
- [x] [pre-commit](../../../../.githooks/pre-commit) / [Makefile](../../../../Makefile) / [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] `bin/proteus-boot` / `README.md` / `SECURITY.md` / `benchmarks/VERIFIED_MANIFEST.md` / `site/index.html` / `site/playground-assets/{proteus-codegen-preview.wasm,manifest.json}`（ブートストラップ・再同期）

---

## 3. 根本原因分析 (RCA) ＆ セキュリティ脅威分析 / Root Cause Analysis & Security
- **`Dockerfile` SC3011**: Hadolint の ShellCheck が POSIX sh 規約で `<<<` here-string を警告し、`failure-threshold: warning` で停止していた。
- **AArch64 `scm_mutual_letrec` ハング**: `150a_aarch64_isel.scm` の `%asm-main` は `asm-main-hot` 末尾に `asm-main-cold`（`.L_sp_slow_...` → `b .L_sp_done_...`）をそのまま連結していたため、通常経路が末尾からコールドスタブへ落下し `.L_sp_done_...` へ戻る無限ループを形成していた（`test_backend_5way_diff` で `timeout 15s` = exit `124`）。
- **テスト期待値・生成物ドリフト**: `test_backend_common_shared.scm`、`lib/proteus/contrib/*.sld`、`test_gen_lib_registry.scm` が先行変更後に未同期。
- **マイクロベンチマーク Flake**: 単発ウォールクロック判定（余白 0.8 ms）が共有ランナー負荷で不安定だった。
- **セキュリティ対策**: CWE-494（`os_matrix.yml` Ubuntu Gauche tarball の SHA-256 ピン留め検証）、CWE-400（全 4 ワークフローへの `timeout-minutes` 付与）、CWE-755（Hadolint `failure-threshold: warning`・`PROTEUS_REQUIRE_AARCH64_TOOLS=1`・`PROTEUS_REQUIRE_4WAY_TOOLS=1` 厳格維持）。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: Flake の手動再実行および失敗ログの手動切り分け。
* **恒久対策 (Permanent Fix)**: 全 6 確定障害（AArch64 `%asm-main` コールドスタブ落下バグ含む）を修正し、`ci.yml` 下流を 3 並列ジョブ＋スイート別ステップへ分割、`lint_dockerfile`（POSIX `<<<` 拒否＋`hadolint` 連携＋4 ワークフロー YAML 構文検証）を `.githooks/pre-commit` Section 1 へ常設化。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1422-github-actions-ci-stability-and-hardening`

1. `Dockerfile` `<<<` 5 箇所の POSIX 化＋`lint_dockerfile`（`Makefile`, `mk/test_compiler.mk`, `.githooks/pre-commit`, `verify_docker_hardening.sh`）
2. `src/backends/aarch64/150a_aarch64_isel.scm` `%asm-main` コールドスタブ飛び越し修正＋`tests/passes/test_150_backend_aarch64.scm` Step 11 回帰テスト
3. `test_backend_common_shared.scm` / `test_gen_lib_registry.scm` SSOT 同期＋`test_polyglot_f4_opt_and_shadow.sh` `-v` 構造検証＆中央値化
4. 全 4 ワークフロー（`ci.yml` 3 並列ジョブ分割、`os_matrix.yml` SHA-256 検証＆ `HOMEBREW_NO_AUTO_UPDATE=1`、全ジョブ `timeout-minutes`）
5. フル 3 段階 `./bootstrap.sh`＋`make -j4 jit cng vm proteus-cc`＋`contrib/*.sld` 再生成＋`proteus-codegen-preview.wasm` 再同期＋`make sync_public_claims`
6. 全修復対象スイート＆必須品質ゲート完走検証

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `Dockerfile` から POSIX 非互換の `<<<` here-string が全廃され、`lint_dockerfile`（および `.githooks/pre-commit`）で再発防止されていること
- [x] AArch64 の `scheme/scm_mutual_letrec` ハングが根本修正され、`make test_backend_5way_diff`（`27/27 + 5/5`）および `make test_aarch64 test_aarch64_b3 test_aarch64_elf_e2e test_aarch64_qemu test_aarch64_parity` が 100% PASS すること
- [x] `make test_backend_common_shared`（`51/51`）、`make test_c_derived_sld_factory`（`52/52`、`--check-fresh` 含む）、`make test_gen_lib_registry`（`43/43`）が 100% PASS すること
- [x] `make test_polyglot_f4_opt_and_shadow` が構造検証＋ウォームアップ付き中央値判定へ改善され、連続 3 回実行すべて PASS すること（`19/19 × 3`）
- [x] `.github/workflows/ci.yml` の下流ゲートが 3 並列ジョブ＋粒度細分化ステップへ移行し、`os_matrix.yml` の Gauche 導入が SHA-256 検証付き（CWE-494）＆ macOS `HOMEBREW_NO_AUTO_UPDATE=1` 化され、全 4 ワークフローに `timeout-minutes` が設定され YAML 構文検証を PASS すること
- [x] 3 段階セルフホストブートストラップ（`stage2 == stage3`）、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`、`make verify_public_claims`、`make verify_pages`、`make test_quality_gates_parallel` がすべて 100% PASS すること

---

## 7. 実装結果・検証エビデンス
- **3 段階ブートストラップ固定点（`./bootstrap.sh`）**:
  - `stage2-modular == stage3-modular` 完全一致（`bin/proteus-boot` SHA-256: `70fff6784271493668af0ed51b1e919ae761a24ae338a5d1085d9314b88133e3`, `15,189,160 B`）
  - Stage 0a Self-SAST: `0 violation(s)`、Stage 0b Proof Contracts: `total-proved=6 theorem-erased=4`、Stage 0c Self-DAST: `83/83 PASS`
- **修復対象スイート結果**:
  - `make lint_dockerfile`: PASS（`Dockerfile` `<<<` 0 件、4 ワークフロー YAML 構文 PASS）
  - `make test_backend_common_shared`: **`51/51 PASS`**
  - `make test_gen_lib_registry`: **`43/43 PASS`**
  - `make test_c_derived_sld_factory`: **`52/52 PASS`**（`offline --check-fresh` 3/3 SHA-256 一致含む）
  - `make test_dual_mode_sld`: **`25/25 PASS`**
  - `3x make test_polyglot_f4_opt_and_shadow`: **`19/19 × 3 PASS`**（`sites-inlined >= 1` 検証、中央値 `24.96 vs 24.43` / `24.15 vs 25.60` / `22.56 vs 23.47 ms`）
  - `make test_aarch64`: **`80/80`**、`test_aarch64_b3`: **`38/38`**、`test_aarch64_elf_e2e`: **`9/9`**、`test_aarch64_qemu`: **`206/206`**、`test_aarch64_parity`: **`20/20`**
  - `make test_backend_5way_diff`: **`27/27 + 5/5 self-tests PASS`**（`scheme/scm_mutual_letrec (val=169, arm64_exit=169)`）
- **Wasm・サイト・公開クレーム・品質ゲート**:
  - `CHECK_SITE_SYNC=1 make test_proteus_codegen_preview_wasm_e2e`: **`7/7 PASS`**（`7,399,673 B` / `7.06 MiB < 7.50 MiB`, 余白 `+464,647 B / 453.8 KiB`）
  - `make test_playground_site_e2e`: **`4/4 groups PASS`**
  - `make test_verify_regression`: **`73/73 PASS`**
  - `make test_quality_gates_parallel`: **`54/54 PASS`**
  - `bash .githooks/pre-commit`: PASS（`lint_sexpr` 784 files、`lint_dockerfile`、29 unit tests、17 module header tests、Zero Gauche、R7RS traceability 100%、wasm stubs parity `31/54/7` & `13` passes、public claims、markdown links 0 errors、pages static、residual `ulisp`）
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: `0 diff lines`）
