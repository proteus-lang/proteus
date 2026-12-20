---
ID: 1148
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] 段階 2a: ライブラリ探索パス（PROTEUS_LIB_PATH / $PREFIX）・CWE-22 絶対パス修正・frozen-modules / 静的埋め込み切替基盤の実装 (ID: 1148)

## 1. 概要 / Summary

組み込みライブラリを外部 `.sld` として配布・開発時ホットリロードできるようにするため、ライブラリ探索順序（`-I` / `PROTEUS_LIB_PATH` / 開発リポジトリ `./lib/` / インストール先 `$PREFIX/lib/proteus/` / `-A`）、CWE-22 パストラバーサル保護を維持した絶対パス `.sld` 内 `include` 解決修正、実行時切り替えオプション（`-X frozen-modules=off` / `PROTEUS_FROZEN_MODULES=0`）、および単一バイナリ（Zero-libc）を保つ静的埋め込みビルドモード（`PROTEUS_STATIC_EMBED=1`）を整備する。

### 事前調査で判明した既存バグ 2 件（本 Issue で同時修正）
1. **先頭 `/` 欠落バグ**: [`lib/core/eval.scm`](../../lib/core/eval.scm#L1744-L1775) の `%eval-normalize-sld-include-path` および [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm#L226-L245) の `aot-normalize-relative-join` は、パス分割・再結合時に先頭 `/` を落とすため、`$PREFIX/lib/proteus/...` や絶対パスの `PROTEUS_LIB_PATH` 配下にある `.sld` からの `(include "tcp_impl.scm")` が誤解決または失敗する。
2. **絶対ベースパス時の `root-floor` 欠如（CWE-22 脱出リスク）**: 絶対パス（例: `/usr/local/lib/proteus/proteus/net/tcp.sld`）に対して `base-segs` を `'()` まで `cdr` できるようにすると、`../../../../../../etc/passwd` がライブラリ探索ルート `/usr/local/lib/proteus` を越えて脱出可能になる。両正規化関数には、マッチした探索ルートのディレクトリ深度を **`root-floor`（最小セグメント深度下限）** として強制するガードが必須である。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-33-31: Zero-libc Pure Scheme Bare-Metal Runtime](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-38: HTTP サーバ ＆ ネットワーク基盤アーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1147: 段階 1 `.sld` SSOT 登録表自動生成 (前提)](1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (後続)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1184: `bin/proteus` モジュラー分割ビルド化 ＆ プロファイル導入 (関連)](1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)

### 脅威分析・セキュリティ要件

- **CWE-22（パストラバーサル）**: NUL バイト、`\`、先頭 `/` の絶対 `raw-inc` 指定、および `..` によって探索ルート（`root-floor`）より上層へ遡る解決を、ランタイム（[`lib/core/eval.scm`](../../lib/core/eval.scm)）および AOT（[`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)）の双方で `"CWE-22"` エラーとして確実に拒否する。
- **CWE-400（リソース消費）**: `PROTEUS_LIB_PATH` エントリ数を最大 **64**（[`src/driver/cli_common.scm`](../../src/driver/cli_common.scm#L343) の `-I`/`-A` 上限と整合）、各セグメント長上限を 4,096 B とし、空セグメントを除外する。
- **CWE-426（信頼されない探索パス）**: 探索順序を `-I` > `PROTEUS_LIB_PATH` > `./` & `./lib/` > `<exe-dir>/../lib/proteus` & `$PREFIX/lib/proteus` > `-A` に厳格固定し、明示指定（`-I` / `PROTEUS_LIB_PATH`）が常に優先されるようにする。
- **3-Stage Bootstrap 固定点安全性**: 既定インストールプレフィックス定数（`"/usr/local"`、実行時 `PROTEUS_PREFIX` 環境変数で上書き可能）を用い、ホスト依存パスを `proteus_kernel_stdlib.o` へ焼き込まないことで `stage2 == stage3` ビット完全一致を保護する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`lib/core/posix.scm`](../../lib/core/posix.scm)（L756–775 `proteus-resolve-load-path` 拡張、`%posix-parse-colon-paths`、`%posix-exe-lib-dir`、`*proteus-default-prefix*` / `PROTEUS_PREFIX`、探索ルート深度を返す `%posix-resolve-load-path-with-root`）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（L1691 `%eval-find-library-sld`、L1744 `%eval-normalize-sld-include-path` の先頭 `/` 保持＋`root-floor` 強制、L1901 `%lookup-library-exports` の `*proteus-frozen-modules*` 分岐）
- [ ] [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)（L226 `aot-normalize-relative-join` の先頭 `/` 保持＋`root-floor` 強制）
- [ ] [`src/driver/cli_common.scm`](../../src/driver/cli_common.scm)（L334–360 付近へ `-X frozen-modules=off|on` パース追加・ヘルプ出力更新、`PROTEUS_FROZEN_MODULES=0|1` 環境変数読込）
- [ ] [`src/driver/vm_main.scm`](../../src/driver/vm_main.scm), [`src/driver/jit.scm`](../../src/driver/jit.scm), [`src/driver/driver.scm`](../../src/driver/driver.scm)（L964 付近の `-I`/`-A` 処理へ `-X` / `PROTEUS_LIB_PATH` 統一適用）
- [ ] [`Makefile`](../../Makefile), [`mk/build.mk`](../../mk/build.mk)（`PREFIX ?= /usr/local`, `PROTEUS_STATIC_EMBED ?= 0`, `install` ターゲット追加）
- [ ] `tests/runtime/test_library_search_path.scm`（新規：探索優先順位・絶対パス `include` 解決・`root-floor` `..` 脱出拒否・NUL/`\` 拒否・`PROTEUS_LIB_PATH` 64 上限・`-X frozen-modules=off` 検証）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1148-add-library-search-path-cwe22-and-frozen-modules-controls`

1. **探索順序と環境変数・CLI 解析の統一仕様**:
   - [`lib/core/posix.scm`](../../lib/core/posix.scm#L756-L775) の探索順序を以下に固定し、マッチした探索ルートのセグメント数（`root-floor`）を同時に取得できる補助関数 `%posix-resolve-load-path-with-root` を提供する：
     1. `-I <dir>`（`*proteus-load-paths-prepend*`、指定順）
     2. `PROTEUS_LIB_PATH`（`:` 区切り、空セグメント除外、CWE-400 上限 64 エントリ、長さ > 4,096 B ＆ NUL 拒否）
     3. リポジトリ／CWD 相対（`./<rel>` および `./lib/<rel>`）
     4. インストール先（`<exe-dir>/../lib/proteus/<rel>` および `$PROTEUS_PREFIX/lib/proteus/<rel>`、既定 `"/usr/local"`）
     5. `-A <dir>`（`*proteus-load-paths-append*`）
2. **先頭 `/` 保持 ＋ `root-floor` 強制による CWE-22 修正**:
   - `%eval-normalize-sld-include-path`（[`lib/core/eval.scm`](../../lib/core/eval.scm#L1744)）および `aot-normalize-relative-join`（[`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm#L226)）で `is-abs?`（先頭 `#\/`）を保持したまま再結合する。
   - `..` 処理時に `(<= (length cur) root-floor)` なら即座に `"CWE-22"` エラー（AOT 側は `#f` → エラー）で拒否し、絶対ベースパスからのルート脱出を完全に遮断する。
3. **`-X frozen-modules=off|on` ＆ `PROTEUS_STATIC_EMBED=1` 切替機構**:
   - `-X frozen-modules=off`（または `PROTEUS_FROZEN_MODULES=0`）指定時は `%lookup-library-exports` の埋め込みバイパスをスキップし、探索パス上の `.sld` から動的ロードする（ただしカーネル基盤 `(scheme base)` 等の自己破壊防止範囲を明文化・保護）。
   - `PROTEUS_STATIC_EMBED=1` 指定時は [Issue #1147](1147-unify-builtin-library-registry-ssot-from-sld.md) の自動生成レジストリと実装をバイナリに埋め込み、外部ファイル不要の単一バイナリを構築可能にする。
4. **`make install` ＆ テスト検証**:
   - `make install DESTDIR=/tmp/proteus-stage PREFIX=/usr/local` でバイナリと `lib/` 配下 `.sld`・`*_impl.scm` を配置し、リポジトリ外カレントディレクトリから正常インポートできることを確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 探索優先順位（`-I` > `PROTEUS_LIB_PATH` > `./` & `./lib/` > `<exe>/../lib/proteus` & `$PREFIX/lib/proteus` > `-A`）が全インタプリタ（`proteus`, `proteus-cng`, `proteus-vm`, `--no-jit`）および AOT コンパイラで一貫動作すること。
- [ ] 絶対パス上の `.sld`（例: `/tmp/.../proteus/net/tcp.sld`）からの `(include "tcp_impl.scm")` が正常解決され、かつ `root-floor` 越えの `..` 脱出・絶対 `include`・`\`・NUL バイトが `CWE-22` で拒否されること。
- [ ] `PROTEUS_LIB_PATH` の 64 エントリ上限（CWE-400）および `-X frozen-modules=off` / `PROTEUS_FROZEN_MODULES=0` によるディスク `.sld` 優先読込が動作すること。
- [ ] `DESTDIR=/tmp/... PREFIX=/usr/local make install` 後のリポジトリ外ディレクトリから外部ライブラリインポートが動作すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` が PASS すること。
