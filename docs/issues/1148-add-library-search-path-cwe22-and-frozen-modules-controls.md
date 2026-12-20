---
ID: 1148
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] 段階 2a: ライブラリ探索パス（PROTEUS_LIB_PATH / $PREFIX）・CWE-22 絶対パス修正・frozen-modules / 静的埋め込み切替基盤の実装 (ID: 1148)

## 1. 概要 / Summary

組み込みライブラリを外部 `.sld` として配布・開発時ホットリロードできるようにするため、ライブラリ探索順序（`-I` / `PROTEUS_LIB_PATH` / 開発リポジトリ `./lib/` / インストール先 `$PREFIX/lib/proteus/` / `-A`）、CWE-22 パストラバーサル保護を維持した絶対パス `.sld` 内 `include` 解決修正、実行時切り替えオプション（`-X frozen-modules=off|on` / `PROTEUS_FROZEN_MODULES=0|1`）、および単一バイナリ（Zero-libc）を保つ静的埋め込みビルドモード（`PROTEUS_STATIC_EMBED=1`）を整備する。

### 事前調査で判明した既存バグ・設計上の要点 5 件（本 Issue で一括解決）
1. **先頭 `/` 欠落バグ**: [`lib/core/eval.scm`](../../lib/core/eval.scm#L1744-L1775) の `%eval-normalize-sld-include-path` および [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm#L226-L245) の `aot-normalize-relative-join` は、パス分割・再結合時に先頭 `/` を落とすため、`$PREFIX/lib/proteus/...` や絶対パスの `PROTEUS_LIB_PATH` 配下にある `.sld` からの `(include "tcp_impl.scm")` が誤解決または失敗する。
2. **絶対ベースパス時の `root-floor` 欠如（CWE-22 脱出リスク）**: [`lib/srfi/160/internal.sld`](../../lib/srfi/160/internal.sld#L177) や [`lib/srfi/159/base.sld`](../../lib/srfi/159/base.sld#L49) は合法的に `(include "../../core/...")`（2 階層上＝探索ルート直下）を使うため `..` を全面禁止にはできない。一方、絶対ベースパス（例: `/usr/local/lib/proteus/srfi/160/internal.sld`, `root-floor = 4`）で `cur` を `'()` までポップできると `../../../etc/passwd` が探索ルート外へ脱出する。ゆえに **`(<= (length cur) root-floor)` で `..` を拒否**し、`root-floor` までの合法な相対移動は許可しつつルート外脱出を厳格遮断する。
3. **`(include "lib/core/...")` インストール先互換**: 既存の [`lib/srfi/1.sld`](../../lib/srfi/1.sld#L113)・[`lib/srfi/28.sld`](../../lib/srfi/28.sld#L11)・[`lib/srfi/69.sld`](../../lib/srfi/69.sld#L45) 等は `(include "lib/core/...")` 形式を含むため、インストール先 `$PREFIX/lib/proteus/`（直下に `core/`, `srfi/`, `proteus/` を配置）でも解決できるよう、`"lib/"` 接頭辞フォールバック（`..` 不含・安全文字列時のみ）を備える。
4. **実行ファイルパス捕捉タイミングの落とし穴**: [`src/driver/cli_common.scm`](../../src/driver/cli_common.scm#L739) の `cli-apply-runtime-env!` は末尾で `(command-line eff)` により `(car (command-line))` をスクリプトパスへ上書きする。そのため `<exe-dir>/../lib/proteus` 解決用の実行ファイルパスは、必ず `(command-line eff)` 上書き**前**に `proteus-capture-exe-path!` で捕捉しておく。
5. **AOT 経路の単一探索エンジン統一**: [`src/driver/driver.scm`](../../src/driver/driver.scm#L964-L978) は従来 `helpers-add-prepend-path!` / `helpers-add-append-path!` を呼び、[`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm#L191) のローカル `find-included-file` と二重化していた。[`lib/core/posix.scm`](../../lib/core/posix.scm)（Layer 0 `PROTEUS_KERNEL_LIBS` 内）の統一探索エンジンを [`src/core/module_header.scm`](../../src/core/module_header.scm) に公開し、`driver.scm` からも `(set-helpers-include-path-hook! proteus-resolve-load-path)` を接続して全 5 インタプリタモードと AOT コンパイラで完全一致させる。

---

## 2. トレーサビリティ ＆ 脅威分析 / Traceability & Threat Model

- 関連資料:
  - [DSN-33-31: Zero-libc Pure Scheme Bare-Metal Runtime](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-38: HTTP サーバ ＆ ネットワーク基盤アーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1147: 段階 1 `.sld` SSOT 登録表自動生成 (Closed)](closed/1000-1499/1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (後続)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1184: `bin/proteus` モジュラー分割ビルド化 ＆ プロファイル導入 (関連)](1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)

### 脅威分析・セキュリティ要件

- **CWE-22（パストラバーサル）**: NUL バイト、`\`、先頭 `/` の絶対 `raw-inc` 指定、および `..` によって探索ルート（`root-floor`）より上層へ遡る解決を、ランタイム（[`lib/core/eval.scm`](../../lib/core/eval.scm)）および AOT（[`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)）の双方で `"CWE-22"` エラーとして確実に拒否する。
- **CWE-400（リソース消費）**: `PROTEUS_LIB_PATH` エントリ数を最大 **64**（[`src/driver/cli_common.scm`](../../src/driver/cli_common.scm#L343) の `-I`/`-A` 上限と整合）、各セグメント長上限を 4,096 B とし、空セグメントを除外する。
- **CWE-426（信頼されない探索パス）**: 探索順序を `-I` > `PROTEUS_LIB_PATH` > `./` & `./lib/` > `<exe-dir>/../lib/proteus` & `$PROTEUS_PREFIX/lib/proteus` > `-A` に厳格固定し、明示指定（`-I` / `PROTEUS_LIB_PATH`）が常に優先されるようにする。
- **3-Stage Bootstrap 固定点安全性**: 既定インストールプレフィックス定数（`"/usr/local"`、実行時 `PROTEUS_PREFIX` 環境変数で上書き可能）を用い、ホスト依存パスを `proteus_kernel_stdlib.o` へ焼き込まないことで `stage2 == stage3` ビット完全一致を保護する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`lib/core/posix.scm`](../../lib/core/posix.scm)（L727–775 拡張：`*proteus-exe-path*`, `*proteus-default-prefix*`, `*proteus-frozen-modules*`, `proteus-capture-exe-path!`, `proteus-set-frozen-modules!`, `proteus-frozen-modules?`, `%posix-parse-lib-path-env`, `%posix-exe-lib-dir`, `proteus-resolve-load-path-with-root`, `proteus-resolve-load-path`）
- [ ] [`src/core/module_header.scm`](../../src/core/module_header.scm)（上記新規 `posix.scm` 公開シンボル群の `.sbi` 宣言追加：モジュラービルドリンク整合）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（L1691 `%eval-find-library-sld` ＋ `(cons sld-path root-floor)` を返す `%eval-find-library-sld-with-root`、L1744 `%eval-normalize-sld-include-path` の `is-abs?`＋`root-floor`＋`"lib/"` 互換、L1901 `%lookup-library-exports` の非カーネル `*proteus-frozen-modules*` 分岐）
- [ ] [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)（`*include-root-floor-stack*` 追加［既存 `*include-path-stack*` 循環検出を非破壊維持］、L226 `aot-normalize-relative-join` の `is-abs?`＋`root-floor` 対応、L246 `resolve-include-path` の `root-floor` 引き渡し＋`"lib/"` 互換、L427 `try-load-external-library` の `proteus-resolve-load-path-with-root` 連携）
- [ ] [`src/driver/cli_common.scm`](../../src/driver/cli_common.scm)（`-X frozen-modules=off|on` パース追加［既存 `ubc-box` / `cng-box` と同方式の拡張スロットで `cli-make-opts` 15 引数署名を維持］、`PROTEUS_FROZEN_MODULES=0|1` 読込、`cli-apply-runtime-env!` 先頭で `proteus-capture-exe-path!` と `proteus-set-frozen-modules!` を適用、ヘルプ文字列更新）
- [ ] [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)（L1049 `cng-eval-with-stats` で `(not (proteus-frozen-modules?))` 時に非カーネル `import` を frozen バイパスさせず外部 `.sld` 経由へ流す）
- [ ] [`src/driver/driver.scm`](../../src/driver/driver.scm)（L964 付近で `proteus-capture-exe-path!`・`-I`/`-A` の `proteus-set-load-paths-*` 反映・`-X frozen-modules=off|on` 受理・`(set-helpers-include-path-hook! proteus-resolve-load-path)` 接続）
- [ ] [`Makefile`](../../Makefile), [`mk/build.mk`](../../mk/build.mk), [`mk/test_runtime.mk`](../../mk/test_runtime.mk)（`PREFIX ?= /usr/local`, `DESTDIR ?=`, `PROTEUS_STATIC_EMBED ?= 0`, `install` ターゲット、`test_library_search_path` ターゲット追加および `.PHONY` 登録）
- [ ] `tests/runtime/test_library_search_path.scm`（新規：5 段優先順位・絶対パス `include` ＆ `../../core/...` 合法解決・`root-floor` 越え `..` 拒否・`\`/NUL/絶対 `include` 拒否・`PROTEUS_LIB_PATH` 64 上限・`-X frozen-modules=off` 全 5 モード検証）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1148-add-library-search-path-cwe22-and-frozen-modules-controls`

1. **Step 1: 統一 5 段探索エンジン ＆ 制御状態（[`lib/core/posix.scm`](../../lib/core/posix.scm), [`src/core/module_header.scm`](../../src/core/module_header.scm)）**:
   - `*proteus-exe-path*`, `*proteus-default-prefix*`（`"/usr/local"`）, `*proteus-frozen-modules*`（既定 `#t`）, `proteus-capture-exe-path!`, `proteus-set-frozen-modules!`, `proteus-frozen-modules?` を定義。
   - `proteus-resolve-load-path-with-root` の探索順序を以下に厳格固定し、マッチした探索ルートのセグメント深度（`root-floor`）を同時に返す（既存 `proteus-resolve-load-path` は `(car ...)` の薄いラッパで完全後方互換）：
     1. `-I <dir>`（`*proteus-load-paths-prepend*`、指定順）
     2. `PROTEUS_LIB_PATH`（`:` 区切り、空セグメント除外、CWE-400 上限 64 エントリ、長さ > 4,096 B ＆ NUL 拒否）
     3. リポジトリ／CWD 相対（`./<rel>` および `./lib/<rel>`）
     4. インストール先（`<exe-dir>/../lib/proteus/<rel>` および `$PROTEUS_PREFIX/lib/proteus/<rel>`、既定 `"/usr/local"`）
     5. `-A <dir>`（`*proteus-load-paths-append*`）
   - [`src/core/module_header.scm`](../../src/core/module_header.scm) に新規公開シンボルを追加。
2. **Step 2: ランタイム `.sld` ローダ修正 ＆ frozen-modules 切替（[`lib/core/eval.scm`](../../lib/core/eval.scm)）**:
   - `%eval-find-library-sld-with-root` を追加し、`(cons sld-path root-floor)` を `%eval-load-dynamic-library` → `%eval-normalize-sld-include-path` へ伝播する。
   - `%eval-normalize-sld-include-path` で `is-abs?`（先頭 `#\/`）を保持し、`..` 処理時に `(<= (length cur) root-floor)` なら即座に `"CWE-22"` エラーを発生させる。安全文字列かつ `..` 不含の `(include "lib/core/...")` が見つからない場合は先頭 `"lib/"` を除去した相対パスを同一 `root-floor` 内でフォールバック探索する。
   - `%lookup-library-exports` で `(not (proteus-frozen-modules?))` の場合、カーネル基盤（`(scheme base)` 等 16 ライブラリ）以外の外部／登録済みライブラリについて `%eval-find-library-sld` が見つかればディスク `.sld` を優先動的ロードする。
3. **Step 3: AOT フロントエンド修正（[`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)）**:
   - `*include-root-floor-stack*` を追加し、既存 `*include-path-stack*` の循環依存検出を非破壊維持。
   - `aot-normalize-relative-join` に `is-abs?` 保持と `root-floor` 引数を追加し、`resolve-include-path`・`try-load-external-library` で `proteus-resolve-load-path-with-root` の `root-floor` を push/pop する。
4. **Step 4: CLI ＆ ドライバ統一結線（[`src/driver/cli_common.scm`](../../src/driver/cli_common.scm), [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm), [`src/driver/driver.scm`](../../src/driver/driver.scm)）**:
   - `-X frozen-modules=off|on` と `PROTEUS_FROZEN_MODULES=0|1` をパースし、`cli-apply-runtime-env!` の **`(command-line eff)` 上書き前**に `proteus-capture-exe-path!` と `proteus-set-frozen-modules!` を適用する。
   - [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm#L1049) で `(not (proteus-frozen-modules?))` 時に非カーネル `import` の frozen バイパスをスキップする。
   - [`src/driver/driver.scm`](../../src/driver/driver.scm#L964) で `proteus-capture-exe-path!`・`-I`/`-A`・`-X frozen-modules=off|on`・`(set-helpers-include-path-hook! proteus-resolve-load-path)` を接続する。
5. **Step 5: `install` ターゲット ＆ 静的埋め込みフラグ（[`Makefile`](../../Makefile), [`mk/build.mk`](../../mk/build.mk)）**:
   - `PREFIX ?= /usr/local`, `DESTDIR ?=`, `PROTEUS_STATIC_EMBED ?= 0` を追加し、`make install` でバイナリと `lib/` 配下 `.sld`・`*_impl.scm`・`lib/core/*.scm` を `$(DESTDIR)$(PREFIX)/lib/proteus/` へ配置する。
6. **Step 6: 単体・結合・インストールスモークテスト（`tests/runtime/test_library_search_path.scm`, [`mk/test_runtime.mk`](../../mk/test_runtime.mk)）**:
   - 5 段優先順位、絶対パス `.sld` 内 `include` と合法 `../../core/...` 解決、`root-floor` 越え `..` 拒否、`\`/NUL/絶対 `include` 拒否、`PROTEUS_LIB_PATH` 64 エントリ上限、`-X frozen-modules=off` 全 5 モード反映、および `DESTDIR=/tmp/... PREFIX=/usr/local make install` 後のリポジトリ外実行を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 探索優先順位（`-I` > `PROTEUS_LIB_PATH` > `./` & `./lib/` > `<exe>/../lib/proteus` & `$PREFIX/lib/proteus` > `-A`）が全インタプリタ（`proteus`, `proteus-cng`, `proteus-vm`, `--no-jit`）および AOT コンパイラで一貫動作すること。
- [ ] 絶対パス上の `.sld`（例: `/tmp/.../proteus/net/tcp.sld`）からの `(include "tcp_impl.scm")` および合法な `../../core/...` が正常解決され、かつ `root-floor` 越えの `..` 脱出・絶対 `include`・`\`・NUL バイトが `CWE-22` で拒否されること。
- [ ] `PROTEUS_LIB_PATH` の 64 エントリ上限（CWE-400）および `-X frozen-modules=off` / `PROTEUS_FROZEN_MODULES=0` によるディスク `.sld` 優先読込が動作すること。
- [ ] `DESTDIR=/tmp/... PREFIX=/usr/local make install` 後のリポジトリ外ディレクトリから外部ライブラリインポートが動作すること。
- [ ] 以下の全品質ゲートが PASS すること：
  - `make test_library_search_path`
  - `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`
  - `make verify_compiler_kernel_boundary`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）
  - `make -j4 jit cng vm proteus-cc`, `make test_proteus_net_libs`, `make test_proteus_workbench_libs`
  - `make test_fast`, `make test_r7rs_aot`（`923/923`）, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit`
