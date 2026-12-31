---
ID: 1419
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] bootstrap.sh ＆ Makefile / mk/*.mk の純粋 Scheme ビルドオーケストレータ化（脱 make / bash 検討・段階移行） (ID: 1419)

## 1. 概要 / Summary
現在のビルド・3 段階ブートストラップ・テスト実行・プリコミットゲートは、合計 **7,253 行** の Shell / GNU Make スクリプトに依存している。

| 種別 | 内訳（現行行数） | 合計 |
| :--- | :--- | :---: |
| GNU Make | `Makefile` (264), `mk/sources.mk` (472), `mk/build.mk` (1,289), `mk/bootstrap.mk` (365), `mk/test_compiler.mk` (1,472), `mk/test_runtime.mk` (1,689), `mk/test_c99.mk` (350), `mk/test_suites.mk` (218), `mk/bench.mk` (96) | **6,215 行** |
| Bash / POSIX sh | `bootstrap.sh` (934), `.githooks/pre-commit` (104) | **1,038 行** |

一方で、純粋 Scheme でのオーケストレーション基盤は既に揃っている:
- [`lib/proteus/process.sld`](../../../../lib/proteus/process.sld)（[`lib/core/process.scm`](../../../../lib/core/process.scm)）: `process-run`, `process-capture`, `process-run-parallel`（epoll ベース並列実行・タイムアウト・出力上限・SIGPIPE 保護・ゼロ `sh -c`）、`file-size`, `file-regular?`, `file-directory?`, `directory-walk`, `create-directory-parents`, `delete-directory-recursive`, `make-temp-directory`
- [`lib/core/posix_srfi170.scm`](../../../../lib/core/posix_srfi170.scm): `file-info` / `mtime`（`newfstatat`）
- [`scripts/verify_sha256_core.scm`](../../../../scripts/verify_sha256_core.scm): 純粋 Scheme SHA-256（増分キャッシュ鍵 ＆ `stage2 == stage3` 不動点比較）
- 既存 AOT ツール群（#1412/#1413/#1414/#1415/#1416/#1417）: `gen_stdlib_bundle`, `gen_interp_sbi`, `gen_lib_registry`, `embed_c99_grammar`, `emit_concurrency_asm`, `lint_sexpr`, `verify_*`、および内蔵 `--as` / `--ld` / `--strip` / `--ar` / `--wasm-ld` / `--batch`

本 Issue では **Phase 1（コアエンジン + `bootstrap` / `pre-commit` + マニフェスト整合性検証）→ Phase 2（ターゲット全面移行 + 薄ラッパ化）→ Phase 3（脱 `make` / `bash` 完全検証）** の 3 段階で、宣言的 S 式マニフェスト駆動の純粋 Scheme ビルドオーケストレータ（`build/proteus-build`）を段階導入する。Phase 1 および後方互換統合（`PROTEUS_SCHEME_ORCH=1`）を本コミットで完了した。

---

## 2. トレーサビリティ / Traceability
- 先行 Issue:
  - [Issue #1412](1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md)（`gen_stdlib_bundle.py` Scheme 化）
  - [Issue #1413](1413-port-remaining-verify-and-gen-python-scripts-to-scheme-aot.md)（`scripts/*.py` 残り 7 本 Scheme 化）
  - [Issue #1414](1414-default-builtin-as-ld-and-self-hosted-elf-strip-ar.md)（内蔵 `--as`/`--ld` 既定化・自前 `strip`/`ar`）
  - [Issue #1415](1415-eliminate-gauche-gosh-dependency-from-ci-and-precommit.md)（CI / `pre-commit` 脱 Gauche）
  - [Issue #1416](1416-migrate-synapse-concurrency-handwritten-asm-to-scheme-emit.md)（並行ランタイム手書き `.s` → Scheme DSL）
  - [Issue #1417](1417-self-hosted-dynamic-shared-library-linker-elf-macho-pe.md)（自前動的共有ライブラリリンカ ELF/Mach-O/PE）
- 基盤モジュール:
  - [lib/proteus/process.sld](../../../../lib/proteus/process.sld)
  - [lib/core/process.scm](../../../../lib/core/process.scm)
  - [lib/core/posix_srfi170.scm](../../../../lib/core/posix_srfi170.scm)
  - [scripts/verify_sha256_core.scm](../../../../scripts/verify_sha256_core.scm)
  - [src/driver/driver.scm](../../../../src/driver/driver.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 既存ファイル（変更対象）
- [x] [Makefile](../../../../Makefile)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [bootstrap.sh](../../../../bootstrap.sh)
- [x] [.githooks/pre-commit](../../../../.githooks/pre-commit)

### 新規作成ファイル
- [x] [`scripts/build_manifest.sexp`](../../../../scripts/build_manifest.sexp)（宣言的 S 式ビルドマニフェスト）
- [x] [`scripts/proteus_build_core.scm`](../../../../scripts/proteus_build_core.scm)（DAG 解決・増分キャッシュ・並列スケジューラ・検証ロジック本体）
- [x] [`scripts/proteus_build.scm`](../../../../scripts/proteus_build.scm)（AOT エントリポイント → `build/proteus-build`）
- [x] [`tests/compiler/test_proteus_build_orchestrator.scm`](../../../../tests/compiler/test_proteus_build_orchestrator.scm)（DAG / 循環 / キャッシュ / CWE 単体テスト）
- [x] [`tests/compiler/test_proteus_build_orchestrator.sh`](../../../../tests/compiler/test_proteus_build_orchestrator.sh)（`make`/`bash` 遮断 E2E・SHA-256 一致・ドリフトゼロ検証）

---

## 4. セキュリティ脅威モデル・制約 / Security Threat Model & Architectural Constraints
- **OS コマンドインジェクション根絶（CWE-78）**:
  - シェル経由（`sh -c` / `bash -c` / `system`）のコマンド連結を一切禁止し、すべての外部プロセス起動を明示 `argv` リストによる `process-run` / `process-run-parallel`（内部 `execve`）に限定した。
- **パストラバーサル／シンボリックリンク防御（CWE-22）**:
  - マニフェスト内パス・CLI ターゲット・キャッシュパス・一時ディレクトリに対し `..`・NUL バイト・制御文字・ワークスペース外書込みを Fail-Closed（`BLD-PATH-001`）で拒否した。
- **DAG 循環・リソース上限・並列度クランプ（CWE-400 / CWE-835）**:
  - 循環依存検出（`BLD-DAG-001`）、`-j` 並列度の `[1, 16]` クランプおよび `MemAvailable / 2000 MiB` による OOM 防止（`mk/bootstrap.mk:89` 準拠）、128 MiB 出力キャプチャ上限（切り捨て時 Fail-Closed）を強制した。
- **原子的キャッシュ書込み・安全な一時ファイル（CWE-362 / CWE-377）**:
  - 増分キャッシュ（`build/.proteus-build-cache.sexp`）は PID 付き一時ファイル経由の `sys-rename` 原子置換で更新し、並列実行時の競合・部分破損を防ぐ。
- **Zero-Gauche・セルフホスティング制約・Wasm 予算 `+0 B`**:
  - `scripts/proteus_build_core.scm` / `scripts/proteus_build.scm` は Proteus セルフホスティング Scheme サブセット・Self-SAST 0 violations・`lint_sexpr` PASS・`verify_zero_gauche` PASS を満たし、Wasm バイナリ予算影響 `+0 B` とした。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1419-pure-scheme-build-orchestrator-replacing-makefile-and-bootstrap-sh`

### Phase 1: Pure-Scheme コアオーケストレータ + `bootstrap` / `pre-commit` + ドリフト検証（完了）
1. **宣言的 S 式マニフェスト `scripts/build_manifest.sexp`**: `mk/sources.mk` / `mk/bootstrap.mk` / `mk/build.mk` と 1:1 整合（`check-manifest` ドリフト 0 件）。
2. **コアエンジン `scripts/proteus_build_core.scm` ＆ AOT エントリ `scripts/proteus_build.scm`（→ `build/proteus-build`）**:
   - Kahn トポロジカルソート＆循環検出（`BLD-DAG-001`）、`file-info:mtime`（`(sec . nsec)` → ns 整数変換）＋ `verify_sha256_core.scm` 増分キャッシュ、`process-run-parallel` 並列スケジューラ（128 MiB 上限）。
   - サブコマンド: `bootstrap`（Stage 0a/0b/0c・14 モジュール並列 Stage 1/2/3・`stage2 == stage3`・`--strip --strip-all`・スモーク `42`）、`pre-commit`（3 セクション・純粋 Scheme Dockerfile/YAML 監査・純粋 Scheme 残留チェック）、`check-manifest`、`build`、`graph`、`clean`。
3. **後方互換統合**: `bootstrap.sh` と `.githooks/pre-commit` に `PROTEUS_SCHEME_ORCH=1` オプトイン委譲を追加（既定挙動 100% 維持）。`mk/build.mk`・`mk/test_compiler.mk`・`Makefile` へ `build/proteus-build` および `test_proteus_build_orchestrator` を登録。
4. **検証スイート**: 単体（45 アサーション）＆ `make`/`bash` 遮断 E2E（6 グループ）。

### Phase 2 / Phase 3（今後のフォローアップ）
- `mk/build.mk` / `mk/test_*.mk` / `mk/bench.mk` の残ターゲット段階統合、`Makefile` / `bootstrap.sh` の薄ラッパ化、および CI での `make`/`bash` 非依存運用検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] **Phase 1**:
  - [x] `build/proteus-build bootstrap` 単体で 3 段階ブートストラップ（`stage2 == stage3` ビット完全一致）が完了し、`bootstrap.sh` 生成 `bin/proteus-boot` と SHA-256 が一致すること
  - [x] `make`・`bash` を遮断した `PATH` で `build/proteus-build pre-commit` 全 3 セクションが PASS すること
  - [x] `build/proteus-build check-manifest` が `mk/sources.mk` とドリフト 0 件で PASS すること
  - [x] `sh -c` / `bash -c` / `system` によるシェル連結が 0 件であり、全サブプロセス起動が `(process-run ...)` / `(process-run-parallel ...)` の `argv` リスト経由であること（CWE-78）
  - [x] `test_proteus_build_orchestrator`（DAG・循環 `BLD-DAG-001`・増分キャッシュ・CWE-22/78/400 負例・マスク環境 E2E）が全 PASS すること
- [x] **後方互換・Phase 2/3 設計**:
  - [x] 既存 `Makefile` / `bootstrap.sh` / `.githooks/pre-commit` の既定挙動と性能パリティが維持され、`PROTEUS_SCHEME_ORCH=1` 切替が動作すること
- [x] **品質ゲート**:
  - [x] 新規 Scheme モジュールの Self-SAST 0 violations ＆ Wasm 予算影響 `+0 B`
  - [x] `make lint_sexpr`、`make verify_zero_gauche`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression` がすべて PASS すること

---

## 7. 完了検証結果 / Verification Results (2026-12-31)
- `make build/proteus-build`: PASS（`--target=elf`）
- Self-SAST (`./bin/proteus-boot --self-sast --audit-only scripts/proteus_build_core.scm scripts/proteus_build.scm`): **0 violation(s)**（Wasm 予算影響 **`+0 B`**）
- `make test_proteus_build_orchestrator`: **6/6 グループ PASS**
  - `[1/6]` 純粋 Scheme 単体スイート: **45 passed, 0 failed**
  - `[2/6]` CLI / `graph` / `check-manifest`（ドリフト **0 件**） / 負例（`-j 0`, unknown cmd, CWE-22）: PASS
  - `[3/6]` `make`/`bash` 遮断 `PATH` での `build/proteus-build pre-commit` 全 3 セクション: PASS
  - `[4/6]` `make`/`bash` 遮断 `PATH` での `build/proteus-build bootstrap --quick --skip-stage0`（`output: 42`, `bin/proteus-boot` 不変）: PASS
  - `[5/6]` `PROTEUS_SCHEME_ORCH=1` 委譲（`.githooks/pre-commit --print-jobs` & 実行）: PASS
  - `[6/6]` 増分キャッシュ `[CACHE HIT]`: PASS
- フル 3 段階 `./build/proteus-build bootstrap`:
  - Stage 0a Self-SAST: **0 violation(s)**
  - Stage 0b Proof Contracts & 0-Byte Erasure: PASS
  - Stage 0c Self-DAST & 4-Way Oracle: **83/83 PASS**
  - Fixed-point (`stage2 == stage3`): 全 14 モジュール (`.s`/`.o`)、`proteus_kernel_stdlib` (`.s`/`.o`)、`stage2-modular == stage3-modular` ビット完全一致
  - スモークテスト: `output: 42`
  - `bin/proteus-boot` SHA-256: `4ec1a263d3c75a411c876b37b8ccf81ca22aa2a74e7252aee319b8cecf622b67`（`bootstrap.sh` 生成バイナリと完全一致）
- `bash .githooks/pre-commit`: PASS（`lint_sexpr` 792 ファイル・29/29、MD リンク 123 ファイル 0 エラー、`verify_module_headers` 17/17、`lint_dockerfile` 11/11、R7RS トレーサビリティ 100%、Wasm stubs parity、public claims、pages site、残留チェック）
- `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: **0 diff lines**）
- `make test_verify_regression`: **73 passed, 0 failed**
