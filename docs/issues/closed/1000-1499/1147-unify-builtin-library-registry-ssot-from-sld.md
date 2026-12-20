---
ID: 1147
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] 段階 1: .sld を SSOT とした組み込みライブラリ登録表の自動生成化（多重管理の廃止） (ID: 1147)

## 1. 概要 / Summary

現在、組み込みライブラリ（`(proteus net tcp)` / `(proteus net http)` や Workbench・R7RS-large ライブラリ群）の情報は **4 箇所に分散・手書き重複管理** されている：
1. `.sld`（例: [`lib/proteus/net/tcp.sld`](../../../../lib/proteus/net/tcp.sld), [`lib/proteus/net/http.sld`](../../../../lib/proteus/net/http.sld), [`lib/proteus/workbench.sld`](../../../../lib/proteus/workbench.sld) の `(export ...)` 一覧）
2. `*_impl.scm`（実装本体）
3. 手書き登録表（旧 `src/driver/proteus_net_libs.scm`、旧 `src/driver/proteus_workbench_libs.scm`、[`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)）
4. [`src/driver/jit.scm`](../../../../src/driver/jit.scm#L1062-L1070) の `proteus_host_export_table` keep-list および [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm#L994-L1018) の `%cng-r7rs-small-builtin-import?`

本 Issue（段階 1）では、`.sld` を唯一の情報源（SSOT: Single Source of Truth）とし、ビルド時に Zero-Gauche Proteus Scheme スクリプトから `%eval-register-library!` 登録コードを自動生成して、`(proteus net ...)` および `(proteus workbench ...)` 双方の手書き登録表を完全廃止した。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-38: HTTP サーバ ＆ ネットワーク基盤アーキテクチャ](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1133: `(proteus net tcp)` / `(proteus net http)` 2 層標準ライブラリ切り出し (Closed)](1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)
  - [Issue #1134: Direct Cogen ＆ `(proteus workbench)` 標準ライブラリ整備 (Closed)](1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1148: 段階 2a 探索パス・CWE-22・frozen-modules 切替基盤 (後続)](../../1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (後続)](../../1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)

### セキュリティ・整合性評価

- **CWE-22（パストラバーサル）**: `scripts/gen_lib_registry.scm` の `--input` / `--output` および `.sld` 内 `(include ...)` 解析では、`..` 脱出・バックスラッシュ・NUL バイトを拒否し、生成先を `build/` 配下に限定する。
- **CWE-400（リソース消費）**: `.sld` パース時のネスト深度上限（64）、ファイル数上限（128）、ファイルサイズ上限（5 MiB）、エクスポート数上限（1 ライブラリあたり最大 4,096 シンボル）を設け、異常入力でフェイルクローズする。
- **再現可能ビルド**: 出力を 100% ASCII・`.sld` 記述順で決定的（deterministic）に固定し、差分がない場合は上書きをスキップして `make` の不要再ビルドを防止する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`scripts/gen_lib_registry_core.scm`](../../../../scripts/gen_lib_registry_core.scm)（新規：`.sld` パーサ・`(rename ...)`・0 引数アリティ解析・`jit.scm` keep-list 検証・CWE-22/400 ガード）
- [x] [`scripts/gen_lib_registry.scm`](../../../../scripts/gen_lib_registry.scm)（新規：`--mode=registry|keep-list|verify-keep-list` CLI エントリ）
- [x] `src/driver/proteus_net_libs.scm`（`git rm` 廃止 → `build/gen_proteus_net_registry.scm` 置換）
- [x] `src/driver/proteus_workbench_libs.scm`（`git rm` 廃止 → `build/gen_proteus_workbench_registry.scm` 置換）
- [x] [`src/driver/jit.scm`](../../../../src/driver/jit.scm)（L1062–1086 `proteus_host_export_table` keep-list の SSOT 整合を自動検証）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`PROTEUS_NET_SLDS` / `PROTEUS_WORKBENCH_SLDS`、`build/gen_proteus_net_registry.scm` / `build/gen_proteus_workbench_registry.scm` 生成ターゲット、`build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` 更新）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象更新、`test_gen_lib_registry` ターゲット追加）
- [x] [`Makefile`](../../../../Makefile)（`.PHONY` へ `test_gen_lib_registry` 追加）
- [x] [`tests/compiler/test_gen_lib_registry.scm`](../../../../tests/compiler/test_gen_lib_registry.scm)（新規：39 アサーション単体テスト）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1147-unify-builtin-library-registry-ssot-from-sld`

1. [x] Zero-Gauche `.sld` 解析＆アリティ対応ジェネレータ [`scripts/gen_lib_registry_core.scm`](../../../../scripts/gen_lib_registry_core.scm) / [`scripts/gen_lib_registry.scm`](../../../../scripts/gen_lib_registry.scm) の実装（`tcp-active-connections`, `get-rfc9110-date-bv`, `wb-frame-empty` 等の 0 引数手続き自動ラップおよびファサード再エクスポート対応）。
2. [x] 手書き `proteus_net_libs.scm` / `proteus_workbench_libs.scm` の完全廃止と `build/gen_proteus_{net,workbench}_registry.scm` 生成・連結統合。
3. [x] `jit.scm` keep-list 整合監査（`--mode=verify-keep-list`）の自動化。
4. [x] 単体・CWE-22/400・回帰・移植性（`proteus`, `proteus-vm`, `gosh`）テストの実装と全ゲート検証。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] 手書きの `src/driver/proteus_net_libs.scm` および `src/driver/proteus_workbench_libs.scm` が廃止され、5 つの `.sld` から `build/gen_proteus_net_registry.scm`・`build/gen_proteus_workbench_registry.scm` が自動生成されること。
- [x] `make test_gen_lib_registry` が PASS し、`.sld` ↔ 生成登録表（`rename`・0 引数ラップ含む）↔ `jit.scm` keep-list の完全一致および CWE-22/400 ガードが検証されること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make verify_compiler_kernel_boundary`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_proteus_net_libs`, `make test_proteus_workbench_libs`, `make test_fast`, `make test_verify_regression`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて PASS すること。

---

## 6. 実施結果・検証サマリー / Results & Verification

### 生成結果

- **Net ライブラリ登録表 (`build/gen_proteus_net_registry.scm`)**: `(proteus net tcp)` **11 エクスポート** + `(proteus net http)` **17 エクスポート** = **28 エクスポート**（0 引数自動ラップ: `tcp-active-connections`, `get-rfc9110-date-bv`）
- **Workbench ライブラリ登録表 (`build/gen_proteus_workbench_registry.scm`)**: `(proteus workbench stage)` **25** + `(proteus workbench frame)` **15** + `(proteus workbench)` **46** = **86 エクスポート**（0 引数自動ラップ: `wb-frame-empty` — ファサード再エクスポート含む）
- **移植性**: `bin/proteus`, `bin/proteus-vm`, `gosh`（`Makefile` `RUN_SCHEME` 同一フラグ）の全 3 エンジンで `--mode=verify-keep-list` **0 欠落 PASS**

### 品質ゲート検証結果

- **`make test_gen_lib_registry`**: PASS（39/39 アサーション + 5 ファイル S 式リント + `jit.scm` keep-list 0 欠落）
- **CWE-22 CLI 拒否テスト**: `build/` 外出力（`src/evil.scm`）および `..` 入力（`../evil.sld`）の拒否 PASS
- **`make -j4 jit cng vm`**: PASS（自動生成レジストリ連結済み）
- **`make test_proteus_net_libs`**: PASS（全 5 インタプリタモード + AOT ELF + 3 サーバ×5 モード E2E）
- **`make test_proteus_workbench_libs`**: PASS（全 5 インタプリタモード + AOT ELF）
- **`make verify_zero_gauche` / `make lint_sexpr` (515 ファイル) / `make test_lint_sexpr` (27/27) / `make test_r7rs_traceability` (168 `.sld` + 66 `.scm`)**: PASS
- **`make verify_compiler_kernel_boundary` / `make check_scheme_no_diff` (0 差分)**: PASS
- **`./bootstrap.sh`**: PASS（`stage2-modular == stage3-modular` SHA-256: `5764888077bf9cd9b03a641bd7f0be1c274b02d6fe7ee3efc9fb78d2e471bafe`）
- **`make test_fast` / `make test_verify_regression` (73/73) / `make test_r7rs_jit_cng` (923/923×4)**: PASS
