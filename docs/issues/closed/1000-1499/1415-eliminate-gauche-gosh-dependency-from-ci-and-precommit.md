---
ID: 1415
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Linux x86-64 CI（静的・pre-commit・Bootstrap・CLI・SRFI・Wasm）および pre-commit ゲートからの Gauche (gosh) 導入・フォールバック依存の完全撤廃 (ID: 1415)

## 1. 概要 / Summary
コードベース監査により、Linux x86-64 CI とローカル環境の間で `gosh`（Gauche）依存が発生する正確な原因および残存境界が以下と特定された。

1. **`Makefile` における暗黙フォールバック（90–98 行）**: `HOST_NATIVE_X86_64=1` において `RUN_PROTEUS_SCRIPT` は `bin/proteus` が既存の場合のみ `./bin/proteus` を選び、未存在時は `$(RUN_SCHEME)`（`gosh`、または `USE_GOSH=0` 時は存在しない `python3 -m ilisp`）へ暗黙フォールバックしていた。
2. **CI 実行順序による乖離**: フレッシュな CI ランナーには git 管理の `bin/proteus-boot` は存在するが、`bin/proteus` は Step 7（`make -j4 jit cng vm proteus-cc`）までビルドされない。そのため Step 3（`Static, R7RS Traceability, Regression & Pre-Commit Gates`）はローカルでは `./bin/proteus`、CI では `gosh` 上で `scripts/embed_c99_grammar.scm` および 5 つのスクリプト単体テスト（`test_lint_sexpr`, `test_verify_module_headers`, `test_verify_md_links`, `test_verify_r7rs_traceability`, `test_verify_regression`）を実行してしまい、[`#1411`](./1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md) のような CI 専用失敗を招いていた。
3. **実測済み Zero-Gauche 互換性**:
   - Step 3 の全 5 スクリプト単体テストは、`bin/proteus-boot` から直接（循環依存ゼロ・Gauche ゼロで）ビルド可能な `./bin/proteus-vm` 上（`USE_GOSH=0`）で **5/5 すべて PASS**。
   - `scripts/embed_c99_grammar.scm`（136 行）は `bin/proteus-boot` からスタンドアロン AOT バイナリ `build/embed_c99_grammar` として直接ビルド可能。
4. **残存する下流 `gosh` 依存の正確な境界（`ci.yml` 下流ジョブ）**:
   - `build/compiler_passes.scm` をロードして `build/test_*_runner.scm` を実行するパス単体テスト群（`define-macro` 依存。完全脱 Gauche 化は [`#1066`](../../1066-implement-r6rs-syntax-case-and-native-define-macro.md) 完了後に実施）。
   - `test_scheme_backend_s2.sh` / `test_scheme_backend_s3.sh` における未改造の外部 R7RS-small 移植性オラクル（`gosh -r7` / `guile --r7rs` / `chibi-scheme`）。

以上を踏まえ、本 Issue では [`.github/workflows/ci.yml`](../../../../.github/workflows/ci.yml) を以下の 2 ジョブへ分離し、全ビルド・`pre-commit`・3 段階ブートストラップ・CLI・SRFI・Wasm 経路から `gosh` 導入と暗黙フォールバックを完全撤廃した。

- **Job 1 (`zero-gauche-static-bootstrap-and-core`)**: Gauche **非導入**（Fail-Closed `! command -v gosh` 強制）。静的ゲート・`pre-commit`・3 段階ブートストラップ・CLI/ランタイムビルド・シンボル衝突監査・SRFI 21 スイート・Wasm32 / Playground E2E を担当。
- **Job 2 (`compiler-pass-and-cross-backend-gates`)**: `needs: zero-gauche-static-bootstrap-and-core`。SHA-256 検証付き（CWE-494 対策）の Gauche tarball を導入し、残存用途（`#1066` 依存の `define-macro` パス単体テスト群および `s2`/`s3` 外部 R7RS オラクル）を明記した上で実行。

---

## 2. トレーサビリティ ＆ セキュリティ脅威分析 / Traceability & Security Analysis
- 関連 Issue:
  - [1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md](./1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md)（`gosh` フォールバックでの `string->utf8` 未定義障害）
  - [1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md](./1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md)（`build/gen_stdlib_bundle` AOT 化）
  - [1413-port-remaining-verify-and-gen-python-scripts-to-scheme-aot.md](./1413-port-remaining-verify-and-gen-python-scripts-to-scheme-aot.md)（残余 7 `scripts/*.py` の純 Scheme AOT 化）
  - [1066-implement-r6rs-syntax-case-and-native-define-macro.md](../../1066-implement-r6rs-syntax-case-and-native-define-macro.md)（下流 `define-macro` パス単体テスト群の完全脱 Gauche 化の前提）
  - Issue `#1422`（CI 全体安定化・Hadolint/Step 15 連携・別途起票中）
- 関連ファイル:
  - [ci.yml](../../../../.github/workflows/ci.yml), [os_matrix.yml](../../../../.github/workflows/os_matrix.yml), [pre-commit](../../../../.githooks/pre-commit), [Dockerfile](../../../../Dockerfile)
- **セキュリティ脅威モデルと対策**:
  - **CWE-494（完全性検証なしのコードダウンロード）**: Job 1 から外部 Gauche ダウンロードを完全撤廃。Job 2 では未検証の `curl -sL ... | sudo tar -xz -C /` を廃止し、`curl -fsSL` + `sha256sum -c`（[Dockerfile](../../../../Dockerfile) の `GAUCHE_TARBALL_SHA256 = c781fee5210d851723a79b2aab6629351e638d24ea171c36387a781f9f705dd8` とピン留め一致）を必須化。
  - **CWE-22 / CWE-400（パストラバーサル / 無制限読込）**: AOT 化後の `build/embed_c99_grammar` でも既存 `safe-path?`（空文字・NUL・`..` 拒否）および `*max-input-chars*`（`5242880` = 5 MiB 上限）を完全維持。
  - **CWE-755（Fail-Closed）**: Job 1 で `! command -v gosh >/dev/null 2>&1` と `USE_GOSH=0` を強制し、`Makefile`（`HOST_NATIVE_X86_64=1`）で `RUN_PROTEUS_SCRIPT` が `gosh` へ暗黙フォールバックしない設計とした。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [Makefile](../../../../Makefile) — `RUN_PROTEUS_SCRIPT` / `RUN_PROTEUS_SCRIPT_DEP`（`./bin/proteus` → `./bin/proteus-vm` 自動ビルド優先、Linux x86-64 での暗黙 `gosh` フォールバック廃止）、`VERIFY_GOSH_COMPAT ?= 0`、`EMBED_C99_GRAMMAR_DEP` / `EMBED_C99_GRAMMAR_CMD` 追加
- [x] [mk/build.mk](../../../../mk/build.mk) — AOT バイナリ `build/embed_c99_grammar`（`bin/proteus-boot --target=elf` + `build/proteus_stdlib_gc.o` リンク）ターゲット追加、`build/c99_grammar_embedded.scm` を `$(EMBED_C99_GRAMMAR_DEP)` / `$(EMBED_C99_GRAMMAR_CMD)` へ切替
- [x] [scripts/embed_c99_grammar.scm](../../../../scripts/embed_c99_grammar.scm) — `%ecg-concat-rev-chunks` 導入によりセルフホスト準拠 AOT コンパイル対応（`lint_sexpr` 合格・既存 `--input`/`--output`/`--help` CLI・CWE-22/400 維持）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `test_lint_sexpr`, `test_verify_module_headers`, `test_verify_md_links`, `test_gen_lib_registry`, `test_gen_stdlib_bundle` へ `$(RUN_PROTEUS_SCRIPT_DEP)` 依存追加、`test_verify_module_headers` / `test_verify_md_links` / `test_gen_stdlib_bundle` の暗黙 `USE_GOSH=1` 副次実行を明示 `VERIFY_GOSH_COMPAT=1`（既定 `0`）ゲートへ分離
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `test_verify_r7rs_traceability` へ `$(RUN_PROTEUS_SCRIPT_DEP)` 依存追加
- [x] [mk/bench.mk](../../../../mk/bench.mk) — `bench_concurrency_gate` / `test_verify_regression` へ `$(RUN_PROTEUS_SCRIPT_DEP)` 依存追加
- [x] [.githooks/pre-commit](../../../../.githooks/pre-commit) — `USE_GOSH=0` を明示指定して Section 1 および Section 2 フォールバックを呼び出し
- [x] [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml) — `zero-gauche-static-bootstrap-and-core` ジョブ（Gauche 非導入＋`! command -v gosh` 強制＋Step 3 重複実行解消）と `compiler-pass-and-cross-backend-gates` ジョブ（`needs:` 接続・SHA-256 検証付き Gauche 導入・用途明記）へ分離

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1415-eliminate-gauche-gosh-dependency-from-ci-and-precommit`

1. `build/embed_c99_grammar` の AOT 化（[`scripts/embed_c99_grammar.scm`](../../../../scripts/embed_c99_grammar.scm), [`mk/build.mk`](../../../../mk/build.mk), [`Makefile`](../../../../Makefile)）
2. `Makefile` の `RUN_PROTEUS_SCRIPT` / `RUN_PROTEUS_SCRIPT_DEP` 規則を `USE_NATIVE_BOOT` 評価後へ移設し Zero-Gauche 化
3. 各テストターゲットへの `$(RUN_PROTEUS_SCRIPT_DEP)` 配線 ＆ 暗黙 `gosh` 副次実行の `VERIFY_GOSH_COMPAT ?= 0` 分離（[`mk/test_compiler.mk`](../../../../mk/test_compiler.mk), [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk), [`mk/bench.mk`](../../../../mk/bench.mk)）
4. [`.githooks/pre-commit`](../../../../.githooks/pre-commit) の `USE_GOSH=0` 固定
5. [`.github/workflows/ci.yml`](../../../../.github/workflows/ci.yml) の 2 ジョブ分離＆ CWE-494 SHA-256 検証強化
6. `gosh` 除外 `PATH` ＆ `bin/proteus` 非存在環境での Zero-Gauche 再現テスト
7. 品質ゲート検証（`src/`・`lib/` 変更なしのため `./bootstrap.sh` 不要）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `build/embed_c99_grammar` が `bin/proteus-boot` から AOT ビルドされ、`PATH=/nonexistent` 下で `build/c99_grammar_embedded.scm` と 0-byte diff 一致（CWE-22 `..` 拒否・`--help` 確認含む）すること
- [x] `gosh` を除外した `PATH` かつ `USE_GOSH=0`（および `bin/proteus` 未存在相当での `bin/proteus-vm` 自動ビルド経路）で、CI Job 1 の静的ゲート群（`pre-commit`, `test_lint_sexpr`, `test_verify_module_headers`, `test_verify_md_links`, `test_verify_r7rs_traceability`, `test_verify_regression`, `verify_public_claims`, `verify_pages`）が 100% PASS すること
- [x] `.githooks/pre-commit` が `USE_GOSH=0` で実行され、ローカルに `gosh` があっても暗黙フォールバックしないこと
- [x] `.github/workflows/ci.yml` の Job 1（`zero-gauche-static-bootstrap-and-core`）から Gauche 導入が完全撤廃され、`! command -v gosh` アサーションが組み込まれ、Step 3 の重複実行が解消されていること
- [x] `.github/workflows/ci.yml` の Job 2（`compiler-pass-and-cross-backend-gates`）の Gauche 導入が SHA-256 検証付き（CWE-494 対策）になり、残存用途（`#1066` 依存の `define-macro` テストランナーおよび `s2`/`s3` 外部 R7RS オラクル）が明記され、YAML 構文検証を PASS すること
- [x] `bash .githooks/pre-commit`、`make verify_zero_gauche`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`、`make test_quality_gates_parallel` がすべて PASS すること

---

## 6. 実装結果・検証エビデンス
- **`build/embed_c99_grammar`（AOT バイナリ）**:
  - `PATH=/nonexistent` 下で `--help` PASS、CWE-22 `..` トラバーサル（`--input` / `--output` 両方）拒否、出力 `build/c99_grammar_embedded.scm`（`18,441 B`）と **0-byte diff**。
- **Zero-Gauche フレッシュ CI シミュレーション（`NO_GOSH_BIN` + `bin/proteus` 一時退避 + `USE_GOSH=0`）**:
  - `Makefile` 自動解決確認: `USE_GOSH=0`, `USE_NATIVE_BOOT=1`, `RUN_PROTEUS_SCRIPT=./bin/proteus-vm`, `RUN_PROTEUS_SCRIPT_DEP=bin/proteus-vm`, `EMBED_C99_GRAMMAR_DEP=build/embed_c99_grammar`, `EMBED_C99_GRAMMAR_CMD=./build/embed_c99_grammar`。
  - `bash .githooks/pre-commit`: PASS（`lint_sexpr` 784 files、`test_lint_sexpr` 29/29、`test_verify_module_headers` 17/17、`verify_zero_gauche`、`verify_module_headers` 0 errors、`test_r7rs_traceability` 100%、`verify_wasm_stubs_parity` 31/54/7 & 13 slim passes、`verify_public_claims` PASS、`verify_markdown_links` 127 files 0 errors、`verify_pages_site` 3 HTML / 5 JS / 11 required assets、residual `ulisp` check PASS）。
  - `make -j4 test_verify_md_links test_verify_r7rs_traceability test_verify_regression test_gen_stdlib_bundle`: `test_verify_md_links` `10/10`、`test_verify_r7rs_traceability` `9/9`、`test_verify_regression` `73/73`、`test_gen_stdlib_bundle` `34/34` PASS。
  - 注記（既存差分・本 Issue スコープ外）: `test_gen_lib_registry` は `bin/proteus`・`bin/proteus-vm` の両方で同一の 2 件（`net tcp export count: expected 11, actual 29`、`net http export count: expected 17, actual 24`）が既存不一致のため未変更。
- **標準品質ゲート・YAML 検証**:
  - `.github/workflows/ci.yml` YAML 構文検証: PASS（jobs: `['zero-gauche-static-bootstrap-and-core', 'compiler-pass-and-cross-backend-gates']`）。
  - `make check_scheme_no_diff`: PASS（`0 diff lines`, baseline `74546ff`）。
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS。
  - `make test_quality_gates_parallel`: PASS（`54/54`）。
  - `src/`・`lib/` への変更はないため、`./bootstrap.sh` は不要。
