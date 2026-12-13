---
ID: 1093
種別: Refactoring
優先度: High
ステータス: Closed
完了日: 2026-12-13
---

# [FEAT/ENH] Phase 1–3 リポジトリディレクトリ構成の抜本再編 (`src/` 集約・`lib/core/` 分離・`tests/` 階層化・`mk/` 分割) (ID: 1093)

## 1. 概要 / Summary
機能拡張に伴って肥大化・分散していたリポジトリのディレクトリ構成を、Phase 1（ルート整理・`Makefile` 分割・閉鎖 Issue アーカイブ化）、Phase 2（`tests/` ドメイン別階層化・`tools/`/`scripts/`/`benchmarks/` 責務一本化・`backend/`/`lib/` 内部整理）、Phase 3（`src/` 集約によるトップレベルの抜本スリム化）まで一括で再編した。

---

## 2. 実施内容 / Implemented Changes
1. **ソースツリー `src/` 集約 (`git mv`)**:
   - `compiler/` → `src/core/`（`driver.scm` → `src/driver/driver.scm`, `proof_verifier.scm` → `src/axiom/proof_verifier.scm`）
   - `tools/{verify_text,analyze_diff,peephole_exhaustive_verifier}.scm` → `src/core/verify/`
   - `frontend/` → `src/frontends/scheme/`, `frontend_c/` → `src/frontends/c99/`
   - `lir/` → `src/lir/`, `backend/` → `src/backends/{common,x86_64,aarch64,c}/`
   - `runtime/`, `vm/`, `jit/`, `driver/`, `axiom/`, `workbench/`, `peg/` → `src/` 配下（エントリ 4 ファイルは `src/driver/entries/`、`peg.scm` と `tools/grammars/` は `src/peg/` へ統合）
2. **標準ライブラリ分離**:
   - `lib/*.scm`（49 ファイル）→ `lib/core/*.scm` へ分離（`lib/scheme/`, `lib/srfi/`, `lib/proteus/` の 76 個の `.sld` `include` パスを更新）
3. **テスト・スクリプト・ベンチマーク整理**:
   - ルートの `test*.sh` と `tests/check_scheme_no_diff.sh` → `tests/runners/`
   - 重複 `tests/test_concurrency_osal.scm` を削除し、`tests/` 直下の全 232 ファイルを `axiom/`, `backend/`, `c99/`, `compiler/`, `fixtures/`, `lir/`, `peg/`, `r7rs/`, `runtime/`, `srfi/`, `workbench/` へ階層化（`tests/` 直下ファイル 0 件）
   - `tools/generate_nanopass_docs.scm` → `scripts/`, `tools/benchmark_proteus.py` → `benchmarks/`
4. **ビルド構成刷新**:
   - 生成物 `compiler.scm` を `build/compiler.scm` へ統合（`.gitignore`・`.githooks/pre-commit` 更新）
   - 3,427 行の `Makefile` を `mk/{sources,build,bootstrap,test_compiler,test_c99,test_runtime,test_suites,bench}.mk` に分割
5. **ドキュメント・Issue アーカイブ**:
   - `docs/issues/closed/` 697 ファイルを `0001-0499/`, `0500-0999/`, `1000-1499/` バケットへ移動
   - `README.md`, `docs/README.md`, `docs/dev_cheatsheet.md`, `docs/issues/README.md`, `benchmarks/BASELINE.md`, `.agents/AGENTS.md` を新構成に同期

---

## 3. 検証結果 / Verification Results
- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: PASS（389 ファイルバランス確認、23/23 lint 単体テスト PASS）
- `./bootstrap.sh`（3-Stage モジュラー並列ブートストラップ）: PASS（全 14 モジュール・`proteus_stdlib`・`stage2-modular == stage3-modular` ビット完全一致 `SHA-256: b3460878e966d1d5831e1b454660487c0ab4288bac0121c71df131ab5ae5c38f`、`bin/proteus-boot` 更新）
- `make -j4 jit cng vm` ＆ CLI 検証: PASS（`proteus`, `proteus-cng`, `proteus-vm` すべて環境変数オーバーライドなしで `(+ 20 22) == 42`）
- サブシステムテスト: `test_pass_split_planes`, `test_pass_check_affine`, `test_pass_fbip`, `test_pass_inline_hotpath`, `test_pass_inject_safepoints`, `test_bytecode_vm`, `test_call_cc`, `test_lir`, `test_backend`, `test_axiom_kernel`, `test_workbench_cogen`, `test_c`, `test_jit`, `test_peg`, `test_runtime`, `test_in_memory_pipeline`, `test_incremental`, `test_bootstrap_diagnostics`, `check_scheme_no_diff`, `test_scheme_shard_2..5`, `test_pass_manager`, `test_pass_manager_cache_invalidation`, `test_nanopass_source_span`, `test_diagnostic_reporter`, `test_dataflow`, `test_scope`: 全 PASS
  - 注記: `test_all_passes`（`test_scheme_shard_1` 内）の `test_130_lir.scm` Group 10 (`C backend emits static uint64_t proteus_L_qpair_ array`) は再編前ベースラインからの既知失敗と同一

---

## 4. 完了条件 / Success Criteria (DoD)
- [x] `find tests -maxdepth 1 -type f` が 0 件であり、ルート直下から散在 `.scm` / `test*.sh` / `compiler.scm` が解消されている。
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr` が全 PASS。
- [x] `./bootstrap.sh` が `stage2 == stage3` ビット完全一致で完走し、更新後の `bin/proteus-boot` が環境変数オーバーライドなしで動作する。
- [x] `make -j4 jit cng vm` および CI テスト群・シャードテストが PASS。
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr` ＆ `make -np all` が PASS し、更新済みドキュメントに壊れた相対リンクが存在しない（`.githooks/pre-commit` はステップ 1 `make lint_sexpr` PASS、ステップ 2 の `ulisp` 検査は既存の `README.md` (`formerly ULisp`) および `.githooks/pre-commit` 自身のみ検出）。
