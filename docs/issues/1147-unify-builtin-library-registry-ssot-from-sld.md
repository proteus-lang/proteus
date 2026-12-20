---
ID: 1147
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] 段階 1: .sld を SSOT とした組み込みライブラリ登録表の自動生成化（多重管理の廃止） (ID: 1147)

## 1. 概要 / Summary

現在、組み込みライブラリ（`(proteus net tcp)` / `(proteus net http)` や Workbench・R7RS-large ライブラリ群）の情報は **4 箇所に分散・手書き重複管理** されている：
1. `.sld`（例: [`lib/proteus/net/tcp.sld`](../../lib/proteus/net/tcp.sld), [`lib/proteus/net/http.sld`](../../lib/proteus/net/http.sld), [`lib/proteus/workbench.sld`](../../lib/proteus/workbench.sld) の `(export ...)` 一覧）
2. `*_impl.scm`（実装本体）
3. 手書き登録表（[`src/driver/proteus_net_libs.scm`](../../src/driver/proteus_net_libs.scm)、[`src/driver/proteus_workbench_libs.scm`](../../src/driver/proteus_workbench_libs.scm)、[`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)）
4. [`src/driver/jit.scm`](../../src/driver/jit.scm#L1062-L1070) の `proteus_host_export_table` keep-list および [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm#L994-L1018) の `%cng-r7rs-small-builtin-import?`

事前調査の結果、[`lib/proteus/net/tcp.sld`](../../lib/proteus/net/tcp.sld)・[`lib/proteus/net/http.sld`](../../lib/proteus/net/http.sld)・[`lib/proteus/workbench.sld`](../../lib/proteus/workbench.sld) は既に完全な `(export ...)` 一覧（`workbench.sld` のファサード再エクスポート含む）を備えており、単一の Zero-Gauche ジェネレータ `scripts/gen_lib_registry.scm` で登録コード生成および `jit.scm` keep-list 整合検証を一元化できる。

本 Issue（段階 1）では、`.sld` を唯一の情報源（SSOT: Single Source of Truth）とし、ビルド時に Proteus Scheme スクリプトから `%eval-register-library!` 登録コードを自動生成して手書きの登録表を廃止する（この段階では従来のバイナリ埋め込みビルドを維持し、低リスクに二重・三重管理を解消する）。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-38: HTTP サーバ ＆ ネットワーク基盤アーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1133: `(proteus net tcp)` / `(proteus net http)` 2 層標準ライブラリ切り出し (Closed)](closed/1000-1499/1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)
  - [Issue #1134: Direct Cogen ＆ `(proteus workbench)` 標準ライブラリ整備 (Closed)](closed/1000-1499/1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1148: 段階 2a 探索パス・CWE-22・frozen-modules 切替基盤 (後続)](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (後続)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)

### セキュリティ・整合性評価

- **CWE-22（パストラバーサル）**: `scripts/gen_lib_registry.scm` の `--input` / `--output` および `.sld` 内 `(include ...)` 解析では、`..` 脱出・バックスラッシュ・NUL バイトを拒否し、生成先を `build/` 配下に限定する。
- **CWE-400（リソース消費）**: `.sld` パース時のネスト深度上限およびエクスポート数上限（1 ライブラリあたり最大 4,096 シンボル）を設け、異常入力でフェイルクローズする。
- **再現可能ビルド**: 出力順序を `.sld` 記述順で決定的（deterministic）に固定し、`make lint_sexpr` セルフホスティング制約（2 引数 `+`/`*` 等）に適合させる。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `scripts/gen_lib_registry.scm`（新規：`--mode=registry` / `--mode=verify-keep-list` / `--mode=keep-list`、`.sld` ＋ `(include ...)` アリティ解析対応）
- [ ] [`src/driver/proteus_net_libs.scm`](../../src/driver/proteus_net_libs.scm)（廃止 → `build/gen_proteus_net_registry.scm` へ置換）
- [ ] [`src/driver/proteus_workbench_libs.scm`](../../src/driver/proteus_workbench_libs.scm)（同一ジェネレータ適用で `build/gen_proteus_workbench_registry.scm` へ統合、または拡張導線確定）
- [ ] [`src/driver/jit.scm`](../../src/driver/jit.scm)（L1062–1070 `proteus_host_export_table` keep-list との SSOT 整合チェック統合）
- [ ] [`mk/build.mk`](../../mk/build.mk)（`build/gen_proteus_net_registry.scm` 生成ターゲット、L457 `build/proteus_jit_combined.scm` および L496 `build/proteus_vm_combined.scm` 依存更新）
- [ ] [`mk/test_compiler.mk`](../../mk/test_compiler.mk)（`lint_sexpr` 対象へ `scripts/gen_lib_registry.scm` 追加、廃止 `src/driver/proteus_net_libs.scm` 整理、`test_gen_lib_registry` ターゲット追加）
- [ ] [`lib/proteus/net/tcp.sld`](../../lib/proteus/net/tcp.sld), [`lib/proteus/net/http.sld`](../../lib/proteus/net/http.sld), [`lib/proteus/workbench.sld`](../../lib/proteus/workbench.sld)（SSOT 入力）
- [ ] `tests/compiler/test_gen_lib_registry.scm`（新規：`.sld` ↔ 生成登録表 ↔ `jit.scm` keep-list 整合、`rename`・0 引数ラップ・CWE-22 拒否単体テスト）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1147-unify-builtin-library-registry-ssot-from-sld`

1. **Zero-Gauche `.sld` 解析＆アリティ対応ジェネレータ `scripts/gen_lib_registry.scm` の実装**:
   - [`scripts/embed_c99_grammar.scm`](../../scripts/embed_c99_grammar.scm) と同様、`$(RUN_PROTEUS_SCRIPT)` で動作する純粋 Proteus Scheme スクリプトとして実装する。
   - 1 つ以上の `.sld` から `(define-library <name> ... (export <spec> ...) (include <file> ...) ...)`（`(rename <internal> <external>)` 対応）を読み取り、`(%eval-register-library! '<name> (lambda () (list ...)))` 形式のコードを出力する。
   - **重要設計点（0 引数手続き対応）**: 現行 [`src/driver/proteus_net_libs.scm`](../../src/driver/proteus_net_libs.scm) の `tcp-active-connections` / `get-rfc9110-date-bv` のような 0 引数手続き（`(define (f) ...)`）は、`(include ...)` 先定義の簡易アリティ解析で自動検出し `(lambda () (f))` として安全にラップする（通常手続き・定数は `(cons '<ext> <int>)` として出力）。
2. **生成物配置とビルドシステム統合 ([`mk/build.mk`](../../mk/build.mk), [`mk/test_compiler.mk`](../../mk/test_compiler.mk))**:
   - 生成ファイルは必ず `build/` 配下（`build/gen_proteus_net_registry.scm`、および Workbench 適用時は `build/gen_proteus_workbench_registry.scm`）へ出力する。
   - [`mk/build.mk`](../../mk/build.mk) の `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` で手書き `src/driver/proteus_net_libs.scm` を `build/gen_proteus_net_registry.scm` に置換する（将来の [Issue #1148](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md) / [Issue #1149](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md) の `PROTEUS_STATIC_EMBED=1` 静的埋め込みビルドでそのまま再利用する）。
3. **`jit.scm` keep-list 整合監査の自動化**:
   - `scripts/gen_lib_registry.scm --mode=verify-keep-list --keep-file src/driver/jit.scm <sld>...` を実装し、`.sld` のエクスポート集合と [`src/driver/jit.scm`](../../src/driver/jit.scm#L1062-L1070) の `proteus_host_export_table` 間の欠落・余剰をビルド／テスト時に即座に検出してフェイルクローズする。
4. **単体・回帰テストの追加**:
   - `tests/compiler/test_gen_lib_registry.scm` で正常生成、`(rename int ext)`、0 引数手続きラップ、CWE-22 不正パス拒否、エクスポート上限（CWE-400）、および `jit.scm` keep-list 整合を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 手書きの [`src/driver/proteus_net_libs.scm`](../../src/driver/proteus_net_libs.scm) が廃止され、[`lib/proteus/net/tcp.sld`](../../lib/proteus/net/tcp.sld)・[`lib/proteus/net/http.sld`](../../lib/proteus/net/http.sld) から `build/gen_proteus_net_registry.scm` が自動生成されること（Workbench 登録表も同一ジェネレータへ統合または適用結果を明記）。
- [ ] `make test_gen_lib_registry` が PASS し、`.sld` ↔ 生成登録表（`rename`・0 引数ラップ含む）↔ `jit.scm` keep-list の完全一致および CWE-22/400 ガードが検証されること。
- [ ] 以下の全品質ゲートが PASS すること：
  - `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`
  - `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）
  - `make test_proteus_net_libs`, `make test_proteus_workbench_libs`, `make test_fast`
  - `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit`
