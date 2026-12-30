---
ID: 1411
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] GitHub Actions CI の pre-commit ゲートで test_verify_module_headers が gosh 上で unbound variable: string->utf8 により失敗する (ID: 1411)

## 1. 概要 / Summary
GitHub Actions ワークフロー（`Proteus CI & Self-Hosting Gates` / `Static, R7RS Traceability, Regression & Pre-Commit Gates` ステップ、Run `52856119495` / Job `163625700731`）において、`./bootstrap.sh` 実行前に走る `bash .githooks/pre-commit` の `make test_verify_module_headers` が `*** UNBOUND-VARIABLE-ERROR: unbound variable: string->utf8`（終了コード 70 / `make` Error 2）で失敗する不具合。

### 再現手順 / Steps to Reproduce
1. `bin/proteus` が未生成のクリーン環境（または `RUN_PROTEUS_SCRIPT` が `gosh` へフォールバックする環境）を用意する。
2. `bash .githooks/pre-commit` または `make test_verify_module_headers` を実行する。

### 再現環境 / Environment
- OS / Env: GitHub Actions `ubuntu-24.04`（`bin/proteus` 未ビルド状態、Gauche `gosh` フォールバック実行）。ローカル再現環境: Gauche `0.9.15 [utf-8,pthreads]`
- Command: `make test_verify_module_headers`（`.githooks/pre-commit` Section 1 経由）
- Failing Location: `scripts/verify_module_headers_core.scm:55` (`%vmh-string-has-nul?`) ← `scripts/verify_module_headers_core.scm:83` (`%vmh-safe-path?`) ← `tests/compiler/test_verify_module_headers.scm:74`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [scripts/verify_module_headers_core.scm](../../../../scripts/verify_module_headers_core.scm) — R7RS `(scheme base)` / `(scheme file)` 互換 `cond-expand` ガード追加（6 関数が `string->utf8` / `utf8->string` / `bytevector-*` を使用）
- [x] [scripts/gen_lib_registry_core.scm](../../../../scripts/gen_lib_registry_core.scm) — 同一原因の潜在 CI バグ予防（`scripts/*.scm` 全数監査で `bytevector-*` 使用かつ `cond-expand (gauche ...)` 欠落が判明したもう 1 件）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `test_verify_module_headers`（L30–41）へ `USE_GOSH=1` 時の `$(RUN_SCHEME)` フォールバック回帰検証を追加（Zero-Gauche ホストでは自動スキップ）
- [x] [tests/compiler/test_verify_module_headers.scm](../../../../tests/compiler/test_verify_module_headers.scm) — 17 件のユニットテスト（`bin/proteus`・`gosh` 双方で 17/17 PASS を確認、変更不要）
- [x] [Makefile](../../../../Makefile) — `RUN_SCHEME` / `RUN_PROTEUS_SCRIPT` / `VERIFY_MODULE_HEADERS_CMD`（参照のみ、既存 `-usrfi.9` との衝突回避のためグローバル `-uscheme.base` 追加は行わない）
- [x] [.githooks/pre-commit](../../../../.githooks/pre-commit)・[.github/workflows/ci.yml](../../../../.github/workflows/ci.yml) — CI 相当コマンド列の検証対象（変更不要）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
ホスト Gauche `0.9.15` 上で確認した 5 段階の因果連鎖：

1. `.github/workflows/ci.yml`（L31–36）の `Static, R7RS Traceability, Regression & Pre-Commit Gates` ステップは `./bootstrap.sh` より前に `bash .githooks/pre-commit` を実行するため、`bin/proteus` がまだ存在しない。
2. `Makefile`（L90–98）により、`bin/proteus` 不在時（および非 Linux x86-64 ホスト時）は `RUN_PROTEUS_SCRIPT` が `$(RUN_SCHEME)`（`gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I ...`）へフォールバックする。
3. `scripts/verify_module_headers_core.scm` は 6 箇所（L55 `%vmh-string-has-nul?`, L64 `%vmh-has-dotdot-segment?`, L105 `%vmh-sym->dash-string`, L116 `%vmh-sym->lower-dash-string`, L130 `%vmh-string<?`, L178 `%vmh-sym-hash`）で R7RS `(scheme base)` 由来の `string->utf8` / `utf8->string` / `bytevector-*` を使用しているにもかかわらず、兄弟スクリプトの [scripts/lint_sexpr_core.scm](../../../../scripts/lint_sexpr_core.scm)（L9–13）や [scripts/verify_r7rs_traceability_core.scm](../../../../scripts/verify_r7rs_traceability_core.scm)（L11–18）にある `(cond-expand (gauche (use scheme.base) (use scheme.file)) (else))` が欠落していた。
4. `scripts/*.scm` 全数監査の結果、`string->utf8` / `bytevector-*` を使う 4 スクリプトのうち 2 件（`lint_sexpr_core.scm`, `verify_r7rs_traceability_core.scm`）には既にガードがあり、残り 2 件（`verify_module_headers_core.scm`, `gen_lib_registry_core.scm`）のみ欠落していた。実際、ローカルの `gosh` で `test_verify_module_headers`・`verify_module_headers.scm`・`test_gen_lib_registry` を `$(RUN_SCHEME)` で実行するとすべて `UNBOUND-VARIABLE-ERROR: unbound variable: string->utf8` で再現し、`-uscheme.base` 付きでは `test_verify_module_headers`（17/17）および `verify_module_headers.scm`（0 errors）が即 PASS することを確認済み。
5. ローカル開発環境では `bin/proteus` が常駐するため `RUN_PROTEUS_SCRIPT=./bin/proteus` が選ばれ、`$(RUN_SCHEME)` フォールバック経路が `pre-commit` で一度も実行されなかったことが見逃しの原因。

### セキュリティ / 規約観点の検証
- `verify_zero_gauche`（`mk/test_compiler.mk` L1377–1385）は `src/core/`, `src/backends/`, `src/runtime/`, `src/driver/`, `src/workbench/`, `src/peg/`, `tests/compiler/test_self_dast.scm`, git 追跡 `build/*.scm` のみを対象としており、`scripts/*_core.scm` 内の `(cond-expand (gauche ...) (else))` は既存 `lint_sexpr_core.scm` / `verify_r7rs_traceability_core.scm` と同一の正規パターンで違反しない。
- AOT バイナリ生成（`build/verify_module_headers_input.scm` / `build/gen_lib_registry_input.scm`）時は Proteus コンパイラが `(else)` 枝（空）を選択するため、AOT 出力コード・ランタイム依存・CWE-22 パス検証意味論（NUL / `..` 拒否）への影響はゼロ。
- `Makefile` のグローバル `RUN_SCHEME` に `-uscheme.base` を直接追加しない理由: `-usrfi.9` や旧コンパイラテスト群とのシンボル衝突リスクを避け、R7RS モジュール依存を各 `scripts/*_core.scm` に局所化するため。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `RUN_PROTEUS_SCRIPT="$(RUN_SCHEME) -uscheme.base"` を指定するか、`./bootstrap.sh` 完了後に `pre-commit` を実行する。
* **恒久対策 (Permanent Fix)**:
  1. `scripts/verify_module_headers_core.scm` と `scripts/gen_lib_registry_core.scm` の先頭に標準 `(cond-expand (gauche (use scheme.base) (use scheme.file)) (else))` を追加し、AOT / `bin/proteus` / `gosh` 全経路で R7RS `string->utf8`・`bytevector-*` を一貫して利用可能にする。
  2. `mk/test_compiler.mk` の `test_verify_module_headers` に、ローカル環境で `USE_GOSH=1` かつ `RUN_PROTEUS_SCRIPT` が `$(RUN_SCHEME)` 以外（=`./bin/proteus`）の場合にも `$(RUN_SCHEME)` フォールバックで `test_verify_module_headers.scm` を追加実行する回帰ガードを入れ、CI 専用失敗を再発防止する（`USE_GOSH=0` の Zero-Gauche 環境では完全スキップ）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound`

1. **`scripts/verify_module_headers_core.scm` に R7RS 互換ガードを追加**:
   - 先頭ヘッダ直後（L12 付近、`*vmh-max-depth*` の前）に以下を追加する（`scripts/lint_sexpr_core.scm` L9–13 と完全同一パターン）：
     ```scheme
     (cond-expand
       (gauche
        (use scheme.base)
        (use scheme.file))
       (else))
     ```
   - 併せて先頭コメントに Gauche フォールバック時の R7RS モジュール読込方針を追記する。
2. **`scripts/gen_lib_registry_core.scm` に同一ガードを追加（潜在 CI バグ予防）**:
   - 先頭ヘッダ直後（L7 付近、`*gen-lib-max-exports*` の前）に同一の `(cond-expand (gauche (use scheme.base) (use scheme.file)) (else))` を追加する。
   - 注: `test_gen_lib_registry.scm` の `tcp.sld` / `http.sld` エクスポート件数期待値ドリフト（11→29, 17→24）は別件のため本 Issue のスコープ外とし、ここでは `string->utf8` 解決のみを修正対象とする。
3. **`mk/test_compiler.mk` の `test_verify_module_headers`（L30–41）へ回帰ガードを追加**:
   - `bin/proteus` での通常実行に加えて、`[ "$(USE_GOSH)" = "1" ] && [ "$(RUN_PROTEUS_SCRIPT)" != "$(RUN_SCHEME)" ]` の場合に `$(RUN_SCHEME) -l scripts/verify_module_headers_core.scm tests/compiler/test_verify_module_headers.scm >/dev/null` を実行する（`rm -rf build/tmp_vmh_test_1310` の前に実行し、終了後にクリーンアップ）。
4. **検証**（`src/`・`lib/` 変更なしのため `./bootstrap.sh` は不要）：
   - AOT 再ビルド確認: `make build/verify_module_headers build/gen_lib_registry`
   - `bin/proteus` 経路 + `gosh` 回帰ガード確認: `make verify_module_headers test_verify_module_headers`
   - `bin/proteus` 不在（CI 相当）の直接再現確認:
     - `RUN_PROTEUS_SCRIPT="$(gosh_cmd)" make test_verify_module_headers`（または `$(RUN_SCHEME) -l scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm build/meta/module_manifest.scm` が `[PASS] Module header verification passed (0 errors).` を返すこと）
     - `$(RUN_SCHEME) -l scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm --help` および `(string->utf8 "ok")` 解決確認
   - CI ステップ相当の一括ゲート検証:
     - `make verify_zero_gauche lint_sexpr test_lint_sexpr verify_md_links test_verify_md_links test_r7rs_traceability verify_wasm_stubs_parity test_verify_regression`
     - `bash .githooks/pre-commit`
     - `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff lines）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `scripts/verify_module_headers_core.scm` および `scripts/gen_lib_registry_core.scm` に `(cond-expand (gauche (use scheme.base) (use scheme.file)) (else))` が追加され、AOT バイナリ `build/verify_module_headers`・`build/gen_lib_registry` がエラーなく再ビルド・動作すること
- [x] `bin/proteus` 不在相当（`gosh` フォールバック）で `test_verify_module_headers.scm`（17/17 PASS）および `verify_module_headers.scm build/meta/module_manifest.scm`（0 errors）が PASS すること
- [x] `mk/test_compiler.mk` の `test_verify_module_headers` が `USE_GOSH=1` 環境で `bin/proteus`・`gosh`・AOT `build/verify_module_headers` の 3 経路をすべて検証し、`USE_GOSH=0` 環境では Gauche に依存しないこと
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、および `make test_verify_regression`（73/73）がすべて 100% PASS すること
- [x] CWE-22 パストラバーサル・NUL バイト検査（`test_verify_module_headers.scm` 全 17 ケースおよび `build/verify_module_headers "../outside.scm"` 拒否）の意味論が維持されていること

---

## 7. 実装結果・検証エビデンス
- **修正内容**:
  - `scripts/verify_module_headers_core.scm`: 先頭に `(cond-expand (gauche (use scheme.base) (use scheme.file)) (else))` を追加し、先頭コメントへ AOT/Proteus `(else)` 空枝と Gauche フォールバック方針を明記。
  - `scripts/gen_lib_registry_core.scm`: 同一原因の潜在 CI 不具合予防として同一の `cond-expand` ガードを追加（`test_gen_lib_registry.scm` の `tcp.sld`/`http.sld` エクスポート件数期待値ドリフトはスコープ外）。
  - `mk/test_compiler.mk`: `test_verify_module_headers` に `USE_GOSH=1` かつ `RUN_PROTEUS_SCRIPT != RUN_SCHEME` 時の `$(RUN_SCHEME)` フォールバック回帰検証を追加。
- **検証結果**（`src/`・`lib/` 変更なしのため `./bootstrap.sh` スキップ）:
  - `make build/verify_module_headers build/gen_lib_registry`: **PASS**
  - `make verify_module_headers`: **PASS**（`[PASS] Module header verification passed (0 errors).`）
  - `make test_verify_module_headers`: **PASS**（`bin/proteus` + `gosh` フォールバック + AOT 3 経路、17/17 passed）
  - `USE_GOSH=0 make test_verify_module_headers`: **PASS**（17/17 passed、Zero-Gauche 維持）
  - `gosh` 直接実行 `verify_module_headers.scm build/meta/module_manifest.scm`: **PASS**（0 errors）
  - `gosh` 直接実行 `gen_lib_registry_core.scm` `(bytevector-length (string->utf8 "ok"))`: **`2`**
  - CI 相当一括ゲート（`verify_zero_gauche lint_sexpr test_lint_sexpr verify_md_links test_verify_md_links test_r7rs_traceability verify_wasm_stubs_parity test_verify_regression`）: **PASS**（`lint_sexpr` 765 files, `verify_md_links` 122 files 0 errors, `test_verify_regression` **73/73**）
  - `verify_public_claims.py --check` / `verify_pages_site.py`: **PASS**
  - `bash .githooks/pre-commit`: **PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff lines** across 2 Scheme suites, baseline=`1e8289d`）
