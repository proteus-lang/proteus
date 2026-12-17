---
ID: 1148
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 段階 2a: ライブラリ探索パス（PROTEUS_LIB_PATH / $PREFIX）・CWE-22 絶対パス修正・frozen-modules / 静的埋め込み切替基盤の実装 (ID: 1148)

## 1. 概要 / Summary

組み込みライブラリを外部 `.sld` として配布・開発時ホットリロードできるようにするため、ライブラリ探索順序（`-I` / `PROTEUS_LIB_PATH` / 開発リポジトリ `./lib/` / インストール先 `$PREFIX/lib/proteus/` / `-A`）、CWE-22 パストラバーサル保護を維持した絶対パス `.sld` 内 `include` 解決修正、実行時切り替えオプション（`-X frozen-modules=off` / `PROTEUS_FROZEN_MODULES=0`）、および単一バイナリ（Zero-libc）を保つ静的埋め込みビルドモード（`PROTEUS_STATIC_EMBED=1`）を整備する。

### 事前調査で判明した既存バグ（本 Issue で同時修正）
[`lib/core/eval.scm`](../../lib/core/eval.scm#L1744-L1775) の `%eval-normalize-sld-include-path` および [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm#L226-L244) の `aot-normalize-relative-join` は、パス分割・再結合時に先頭 `/` を落としてしまうため、`$PREFIX/lib/proteus/...` や絶対パスの `PROTEUS_LIB_PATH` 配下にある `.sld` からの `(include "tcp_impl.scm")` が誤解決または失敗する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-31: Zero-libc Pure Scheme Bare-Metal Runtime](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-38: HTTP サーバ ＆ ネットワーク基盤アーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1147: 段階 1 `.sld` SSOT 登録表自動生成 (前提)](1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (後続)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`lib/core/posix.scm`](../../lib/core/posix.scm)（`proteus-resolve-load-path` へ `PROTEUS_LIB_PATH` ＆ `$PREFIX/lib/proteus` / 実行ファイル相対探索順序統合）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（`%eval-find-library-sld`、先頭 `/` を保持する `%eval-normalize-sld-include-path` CWE-22 強化、`-X frozen-modules=off` / `PROTEUS_FROZEN_MODULES` に応じた `%lookup-library-exports` の外部 `.sld` 優先解決）
- [ ] [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)（AOT 側 `aot-normalize-relative-join` の先頭 `/` 保持と `base-dir` 外 `..` 脱出拒否維持）
- [ ] [`src/driver/cli_common.scm`](../../src/driver/cli_common.scm), [`src/driver/vm_main.scm`](../../src/driver/vm_main.scm), [`src/driver/jit.scm`](../../src/driver/jit.scm), [`src/driver/driver.scm`](../../src/driver/driver.scm)（`-X frozen-modules=off` / `-X frozen-modules=on` パース、`PROTEUS_LIB_PATH` パース上限 64 ＆ NUL 拒否）
- [ ] `Makefile` / [`mk/build.mk`](../../mk/build.mk)（`PREFIX ?= /usr/local`, `PROTEUS_STATIC_EMBED ?= 0`, `make install` ライブラリ配置ルール）
- [ ] `tests/compiler/` / `tests/runtime/`（探索優先順位、CWE-22 境界・絶対ベースパス内 `include`・`..` 脱出拒否、`frozen-modules=off` 検証）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1148-add-library-search-path-cwe22-and-frozen-modules-controls`

1. **探索順序と環境変数・CLI 解析の統一仕様**:
   - 探索順序を以下に固定する：
     1. `-I <dir>`（`*proteus-load-paths-prepend*`、指定順）
     2. `PROTEUS_LIB_PATH`（`:` 区切り、空セグメント除外、CWE-400 上限 64 エントリ、NUL・危険文字検査）
     3. リポジトリ／CWD 相対（`./<rel>` および `./lib/<rel>`）
     4. インストール先（`<exe-dir>/../lib/proteus/<rel>` およびコンパイル時注入 `$PREFIX/lib/proteus/<rel>`）
     5. `-A <dir>`（`*proteus-load-paths-append*`）
2. **CWE-22 絶対ベースパス `include` 正規化修正**:
   - `%eval-normalize-sld-include-path` および `aot-normalize-relative-join` で `base-dir` が `/` で始まる場合は `/` を保持したまま相対 `..` 解決を行う。
   - 同時に、`..` によって探索ルートまたは安全境界を越える解決、先頭 `/` の絶対 `include` 指定、`\ `・NUL バイトは従来通り `"CWE-22"` エラーで確実に拒否する。
3. **`-X frozen-modules=off` ＆ `PROTEUS_STATIC_EMBED=1` 切替機構**:
   - `-X frozen-modules=off`（または `PROTEUS_FROZEN_MODULES=0`）指定時は `%lookup-library-exports` の埋め込みバイパスをスキップし、探索パス上の `.sld` から動的ロードする。
   - `PROTEUS_STATIC_EMBED=1` 指定時は段階 1（[Issue #1147](1147-unify-builtin-library-registry-ssot-from-sld.md)）の自動生成レジストリと実装をバイナリに埋め込み、外部ファイル不要の単一バイナリを構築可能にする。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 探索優先順位（`-I` > `PROTEUS_LIB_PATH` > `./` & `./lib/` > `<exe>/../lib/proteus` & `$PREFIX/lib/proteus` > `-A`）が全インタプリタ（`proteus`, `proteus-cng`, `proteus-vm`, `--no-jit`）および AOT コンパイラで一貫して動作すること。
- [ ] 絶対パス上の `.sld`（例: `/tmp/.../proteus/net/tcp.sld`）からの `(include "tcp_impl.scm")` および同階層サブパスが正常解決され、かつ `..` 脱出・絶対 `include`・NUL バイトが `CWE-22` で拒否されること。
- [ ] `-X frozen-modules=off` / `PROTEUS_FROZEN_MODULES=0` でディスク上 `.sld` 優先読み込みへ切り替わること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` が PASS すること。
