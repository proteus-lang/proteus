---
ID: 1147
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 段階 1: .sld を SSOT とした組み込みライブラリ登録表の自動生成化（多重管理の廃止） (ID: 1147)

## 1. 概要 / Summary

現在、組み込みライブラリ（`(proteus net tcp)` / `(proteus net http)` や Workbench・R7RS-large ライブラリ群）の情報は **複数ファイルに分散・手書き重複管理** されている：
1. `.sld`（例: [`lib/proteus/net/tcp.sld`](../../lib/proteus/net/tcp.sld), [`lib/proteus/net/http.sld`](../../lib/proteus/net/http.sld) の `(export ...)` 一覧）
2. `*_impl.scm`（実装本体）
3. 手書き登録表（[`src/driver/proteus_net_libs.scm`](../../src/driver/proteus_net_libs.scm)、[`src/driver/proteus_workbench_libs.scm`](../../src/driver/proteus_workbench_libs.scm)、[`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)）
4. [`src/driver/jit.scm`](../../src/driver/jit.scm) の `proteus_host_export_table` keep-list および [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm) の `%cng-r7rs-small-builtin-import?`

本 Issue（段階 1）では、`.sld` を唯一の情報源（SSOT: Single Source of Truth）とし、ビルド時に Proteus Scheme スクリプトから `%eval-register-library!` 登録コードを自動生成して手書きの登録表を廃止する（この段階では従来のバイナリ埋め込みビルドを維持し、低リスクに二重・三重管理を解消する）。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-38: HTTP サーバ ＆ ネットワーク基盤アーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1133: `(proteus net tcp)` / `(proteus net http)` 2 層標準ライブラリ切り出し (Closed)](closed/1000-1499/1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)
  - [Issue #1134: Direct Cogen ＆ `(proteus workbench)` 標準ライブラリ整備 (Closed)](closed/1000-1499/1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
  - [Issue #1148: 段階 2a 探索パス・CWE-22・frozen-modules 切替基盤 (後続)](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (後続)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `scripts/gen_lib_registry.scm`（新規：`.sld` の `(define-library ...)` / `(export ...)` から `build/` 配下へ登録 Scheme コードを自動生成）
- [ ] [`src/driver/proteus_net_libs.scm`](../../src/driver/proteus_net_libs.scm)（廃止または `build/gen_proteus_net_registry.scm` へ置換）
- [ ] [`src/driver/proteus_workbench_libs.scm`](../../src/driver/proteus_workbench_libs.scm) / [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)（同一ジェネレータ適用可能性の評価・拡張導線整備）
- [ ] [`src/driver/jit.scm`](../../src/driver/jit.scm)（keep-list / host export の `.sld` 整合チェックまたは生成連動）
- [ ] [`mk/build.mk`](../../mk/build.mk)（`build/gen_proteus_net_registry.scm` 生成ターゲットと `proteus_jit_combined.scm` / `proteus_vm_combined.scm` 依存更新）
- [ ] [`mk/test_compiler.mk`](../../mk/test_compiler.mk)（`lint_sexpr` 対象へ `scripts/gen_lib_registry.scm` を追加し旧 `proteus_net_libs.scm` 参照を整理）
- [ ] [`lib/proteus/net/tcp.sld`](../../lib/proteus/net/tcp.sld), [`lib/proteus/net/http.sld`](../../lib/proteus/net/http.sld)（SSOT 入力）
- [ ] `tests/runtime/` または `tests/compiler/`（`.sld` ↔ 生成登録表 SSOT 整合テスト）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1147-unify-builtin-library-registry-ssot-from-sld`

1. **Zero-Gauche `.sld` 解析ジェネレータ `scripts/gen_lib_registry.scm` の実装**:
   - 既存 [`scripts/embed_c99_grammar.scm`](../../scripts/embed_c99_grammar.scm) と同様、`$(RUN_PROTEUS_SCRIPT)` で動作する純粋 Proteus Scheme スクリプトとして実装する。
   - 引数で渡された 1 つ以上の `.sld` から `(define-library <name> ... (export <spec> ...) ...)`（`(rename <internal> <external>)` および 0 引数手続き／可変長ラップ指定を含む）を読み取り、`(%eval-register-library! '<name> (lambda () (list ...)))` 形式のコードを `build/gen_proteus_net_registry.scm` へ出力する。
2. **ビルドシステム統合 (`mk/build.mk`, `mk/test_compiler.mk`)**:
   - 生成ファイルは `.agents/AGENTS.md` §5 に従い必ず `build/` 配下へ出力し、リポジトリルートや `src/` に生成物を残さない。
   - `build/proteus_jit_combined.scm`（[`mk/build.mk`](../../mk/build.mk#L457)）および `build/proteus_vm_combined.scm`（[`mk/build.mk`](../../mk/build.mk#L496)）で手書き `src/driver/proteus_net_libs.scm` の代わりに `build/gen_proteus_net_registry.scm` を連結する（将来の外部化後も `PROTEUS_STATIC_EMBED=1` 静的バイナリ生成で再利用する）。
3. **不整合検出と回帰テスト**:
   - `.sld` にエクスポートを追加・削除した場合に自動生成結果へ即座に追従すること、および [`src/driver/jit.scm`](../../src/driver/jit.scm#L1054-L1063) の `proteus_host_export_table` keep-list との齟齬を静的テストで検出できるようにする。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 手書きの [`src/driver/proteus_net_libs.scm`](../../src/driver/proteus_net_libs.scm) が廃止され、[`lib/proteus/net/tcp.sld`](../../lib/proteus/net/tcp.sld)・[`lib/proteus/net/http.sld`](../../lib/proteus/net/http.sld) から `build/gen_proteus_net_registry.scm` が自動生成されること。
- [ ] `.sld` と生成結果のエクスポート一覧（`rename` 含む）および `jit.scm` keep-list の整合性を検証するテストが PASS すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_proteus_net_libs`, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて PASS すること。
