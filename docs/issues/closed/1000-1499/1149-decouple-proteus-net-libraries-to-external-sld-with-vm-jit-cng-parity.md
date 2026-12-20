---
ID: 1149
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] 段階 2b: (proteus net tcp/http) の外部 .sld 分離と VM/Tiered/CNG ネイティブ実行・性能回帰検証 (ID: 1149)

## 1. 概要 / Summary

コンパイラ本体からも一切依存されていない `(proteus net tcp)` および `(proteus net http)` を、インタプリタ・VM・Tiered JIT・CNG のデフォルト埋め込みビルド（`PROTEUS_STATIC_EMBED=0`）およびハードコード登録から外し、実行時に外部 `.sld`（[`lib/proteus/net/tcp.sld`](../../../../lib/proteus/net/tcp.sld) / [`lib/proteus/net/http.sld`](../../../../lib/proteus/net/http.sld)）から読み込む構成へ完全に移行する。

### 事前調査で判明した必須設計ポイント（4 件）
1. **SSOT keep-list の条件分岐化**: [`src/driver/jit.scm`](../../../../src/driver/jit.scm#L1062-L1071) の `run-cng-execute-opts` 内 keep-list に `tcp-*` / `http-*` が直接ハードコードされているため、`PROTEUS_STATIC_EMBED=0` で `$(PROTEUS_NET_LIBS)` を除外するとリンクエラーになる。[`scripts/gen_lib_registry.scm`](../../../../scripts/gen_lib_registry.scm) に `--mode=keep-fn` を追加して `build/gen_proteus_net_keep.scm`（`(proteus-net-static-keep-list)`：`PROTEUS_STATIC_EMBED=0` 時は `'()`、`=1` 時は `(list tcp-active-connections ...)` を返す）を自動生成し、[`mk/test_compiler.mk`](../../../../mk/test_compiler.mk#L476-L481) の `test_gen_lib_registry` も整合させる。
2. **VM / Tiered JIT のバイトコード評価フック（性能維持）**: 現行 [`lib/core/eval.scm`](../../../../lib/core/eval.scm#L1855-L1920) の `%eval-load-dynamic-library` は `.sld` の `begin` / `include` をツリーウォーク `%eval-sequence` で評価するため、そのまま外出しすると全ネットワーク関数が `vm-closure`（`tier1-meta` 付き）にならず HTTP `req/s` が大幅低下する。そこで `*eval-library-body-eval-hook*` / `%eval-set-library-body-eval-hook!` および `*eval-library-finalize-hook*` / `%eval-set-library-finalize-hook!` を追加し、[`src/driver/vm_main.scm`](../../../../src/driver/vm_main.scm) / [`src/driver/jit.scm`](../../../../src/driver/jit.scm)（`run-tiered-jit-execute-ubc`）でバイトコードコンパイル＋`vm-run` と `vm-bind-env-closures!` を登録（`guard` 内で確実に解除）して、動的ロード時にも **Tier-1 / Tier-2 JIT 昇格および [Issue #1083](1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md) upcall が従来通り効く状態** を維持する。
3. **`proteus-cng` 外部 `.sld` ネイティブ・スラブ展開（[Issue #1123](1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md) 非退行）**: [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm#L994-L1069) の `%cng-r7rs-small-builtin-import?` から `(proteus net tcp/http)` を外すと（`PROTEUS_STATIC_EMBED=0` 時）`*cng-ssot-session-sticky*` が発火する。そこで `*helpers-extra-baked-library-pred*` フックと `%cng-has-ext-import-for-whole-module?` を導入し、外部インポートを含むプログラムを `cng-compile-whole-module-slab` へ自動ルーティングして単一ネイティブ W^X スラブで実行する（`118.4k req/s`）。
4. **外部 `.sld` 実行環境のシンボルパリティ検証**: [`lib/proteus/net/tcp_impl.scm`](../../../../lib/proteus/net/tcp_impl.scm) および [`lib/proteus/net/http_impl.scm`](../../../../lib/proteus/net/http_impl.scm) が参照するランタイム手続き（`sys-nanosleep`, `green-wait-fd-readable!`, `green-wait-fd-writable!`, `green-epoll-unregister-fd!`, `socket-set-wait-hooks!`, `socket-set-nodelay!`, `socket-set-nonblocking!`, `socket-local-port`, `process-kill` 等）が `%eval-make-library-eval-env`＋`(srfi 18)` / `(srfi 106)` / `(srfi 170)` / `(srfi 19)` / `(srfi 207)` / `(scheme json)` 経由で不足なく解決されることを実機検証する（`lib/scheme/json.sld` / `lib/srfi/180.sld` へ `(scheme write)`、`lib/proteus/net/http.sld` へ `(scheme cxr)` を補完し、`lib/proteus/net/tcp_impl.scm:263` の `(thread-sleep! 0.01)` を `(%tcp-sleep-ms 10)` へ統一）。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-38: HTTP サーバ ＆ ネットワーク基盤アーキテクチャ](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1121: `eval` フォールバック解消 ＆ `with-fuel-limit` (Closed)](1121-eliminate-interpreter-eval-fallbacks-and-optimize-ascii-strings.md)
  - [Issue #1123: `proteus-cng` sticky `eval` フォールバック解消 (Closed)](1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md)
  - [Issue #1126: `--mode=trace/eval` `(import ...)` 起動時間・RSS 削減 (Closed)](1126-optimize-trace-eval-startup-latency-and-rss-on-import.md)
  - [Issue #1130: M2 並行 HTTP スループット・RSS 最適化 (Closed)](1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss.md)
  - [Issue #1131: `SO_REUSEPORT` マルチワーカー並列化 (Closed)](1131-add-so-reuseport-multi-worker-parallelism-for-http-server.md)
  - [Issue #1133: `(proteus net tcp/http)` 2 層切り出し (Closed)](1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)
  - [Issue #1147: 段階 1 `.sld` SSOT 登録表自動生成 (Closed)](1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [Issue #1148: 段階 2a 探索パス・CWE-22・frozen-modules 基盤 (Closed)](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ 分割 `.o` リンク (後続)](../../1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)

### セキュリティ・隔離評価

- **Unsafe Host Extern 隔離維持**: 外部 `.sld` からロードされた `tcp-*` / `http-*` 手続きがブロッキング／ファイバ操作（`socket-accept`, `socket-recv`, `socket-send`, `green-wait-fd-*`, `process-fork` 等）を呼び出す場合、[`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm#L1381-L1410) の `*cng-tier1-unsafe-host-externs*` により Tier-1 スラブ昇格から確実に隔離されフェイルクローズすることを保証する。
- **CWE-22 / CWE-400 非退行**: 外部 `.sld` 探索および `(include "tcp_impl.scm")` / `(include "http_impl.scm")` 解決は [Issue #1148](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md) の統一 5 段探索エンジンおよび `root-floor` 保護を必ず経由する。
- **燃料隔離維持**: 外部ロード後も `with-fuel-limit`（[Issue #1121](1121-eliminate-interpreter-eval-fallbacks-and-optimize-ascii-strings.md)）が正常に動作することを検証する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`mk/build.mk`](../../../../mk/build.mk)（既定 `PROTEUS_STATIC_EMBED=0` 時に `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` から `$(PROTEUS_NET_LIBS)` と `build/gen_proteus_net_registry.scm` を除外し、`build/gen_proteus_net_keep.scm` を条件生成）
- [x] [`scripts/gen_lib_registry_core.scm`](../../../../scripts/gen_lib_registry_core.scm), [`scripts/gen_lib_registry.scm`](../../../../scripts/gen_lib_registry.scm), [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`--mode=keep-fn`［`(proteus-net-static-keep-list)` 生成・空リスト切替対応］追加および `test_gen_lib_registry` 更新）
- [x] [`lib/core/eval.scm`](../../../../lib/core/eval.scm)（`*eval-library-body-eval-hook*` / `%eval-set-library-body-eval-hook!` / `*eval-library-finalize-hook*` / `%eval-set-library-finalize-hook!` 追加、`%eval-load-dynamic-library` の `begin` / `include` 評価および export 収集直前ファイナライズで使用、例外時 `*eval-loading-libraries*` クリーンアップ維持）
- [x] [`src/vm/bytecode_vm.scm`](../../../../src/vm/bytecode_vm.scm), [`src/driver/vm_main.scm`](../../../../src/driver/vm_main.scm), [`src/driver/jit.scm`](../../../../src/driver/jit.scm)（`vm-bind-env-closures!` / `vm-proto-find-gcache-cell` による `gcache` 事前束縛、VM / Tiered JIT でバイトコードコンパイル＋`vm-run` フックを登録・`guard` 解除、[`src/driver/jit.scm`](../../../../src/driver/jit.scm#L1062-L1071) の `tcp-*` / `http-*` keep-list を `(proteus-net-static-keep-list)` 呼出へ置換）
- [x] [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm), [`src/core/helpers.scm`](../../../../src/core/helpers.scm), [`src/core/module_header.scm`](../../../../src/core/module_header.scm), [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)（`%cng-r7rs-small-builtin-import?` 静的埋め込みゲート、`*helpers-extra-baked-library-pred*`、`%cng-has-ext-import-for-whole-module?` による whole-module ネイティブ W^X スラブ自動ルーティング、`*cng-tier1-unsafe-host-externs*` 整合維持）
- [x] [`lib/proteus/net/http.sld`](../../../../lib/proteus/net/http.sld), [`lib/proteus/net/tcp_impl.scm`](../../../../lib/proteus/net/tcp_impl.scm), [`lib/scheme/json.sld`](../../../../lib/scheme/json.sld), [`lib/srfi/180.sld`](../../../../lib/srfi/180.sld)（不足インポート `(scheme write)` / `(scheme cxr)` 補完、`(thread-sleep! 0.01)` → `(%tcp-sleep-ms 10)` 置換）
- [x] [`tests/compiler/test_gen_lib_registry.scm`](../../../../tests/compiler/test_gen_lib_registry.scm), [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（バイナリ無再ビルドでの `PROTEUS_LIB_PATH` 配下 `http_impl.scm` 1 行修正ホットリロード検証、`nm` ゼロ埋め込み確認、`keep-fn` 単体テストを追加）
- [x] [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md)（変更前後の起動時間・HTTP req/s・p50/p99・RSS 差分を記録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity`

1. **Step 1: ビルド構成・keep-list 条件分離（`PROTEUS_STATIC_EMBED=0` 既定 / `=1` 両立）**:
   - [`scripts/gen_lib_registry_core.scm`](../../../../scripts/gen_lib_registry_core.scm) / [`scripts/gen_lib_registry.scm`](../../../../scripts/gen_lib_registry.scm) に `--mode=keep-fn`（`--fn-name`、`--flag-name` および `--empty` オプション対応）を追加し、`build/gen_proteus_net_keep.scm` を生成する。
   - [`mk/build.mk`](../../../../mk/build.mk) を `PROTEUS_STATIC_EMBED ?= 0` で分岐し、既定では `$(PROTEUS_NET_LIBS)` と `build/gen_proteus_net_registry.scm` を連結せず、`proteus-net-static-keep-list` が `'()` を返すようにする（`=1` 時は従来通り完全静的埋め込み）。
   - [`src/driver/jit.scm`](../../../../src/driver/jit.scm#L1062-L1071) のハードコード `tcp-*` / `http-*` keep-list を `(proteus-net-static-keep-list)` 参照へ置き換え、[`mk/test_compiler.mk`](../../../../mk/test_compiler.mk#L476-L481) の `test_gen_lib_registry` も整合させる。
2. **Step 2: 外部 `.sld` 実行環境のシンボルパリティ確認**:
   - 先に `-X frozen-modules=off` 下で [`tests/runtime/test_proteus_net_libs.scm`](../../../../tests/runtime/test_proteus_net_libs.scm) および 3 サーバサンプルを実行し、[`lib/proteus/net/tcp_impl.scm`](../../../../lib/proteus/net/tcp_impl.scm) / [`http_impl.scm`](../../../../lib/proteus/net/http_impl.scm) が参照する全ランタイム手続き（`sys-nanosleep`, `green-*`, `socket-*`, `process-kill` 等）が不足なく解決することを確認・不足があれば補完する。
3. **Step 3: 外部 `.sld` ロード時の VM バイトコードコンパイル・Tier-1 維持**:
   - [`lib/core/eval.scm`](../../../../lib/core/eval.scm) に `*eval-library-body-eval-hook*` と `%eval-set-library-body-eval-hook!` を定義し、`%eval-load-dynamic-library` の `begin` / `include` / `include-ci` 評価でフックが設定されていれば呼び出す（未設定時は `%eval-sequence`）。
   - [`src/driver/vm_main.scm`](../../../../src/driver/vm_main.scm) および [`src/driver/jit.scm`](../../../../src/driver/jit.scm)（`run-tiered-jit-execute-ubc`）で `%eval-set-library-body-eval-hook!` にバイトコードコンパイル＋`vm-run` を登録し、`%eval-set-foreign-apply-hook!` と同様に `guard` 内で必ず `#f` に戻す。動的マクロ展開を伴うフォームのみ安全に `%eval-sequence` へフォールバックし、生成される `tcp_*` / `http_*` が `tier1-meta` 付き `vm-closure` になることを保証する。
4. **Step 4: `proteus-cng` 向け外部 `.sld` ネイティブ・スラブ実行**:
   - [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm#L994-L1069) の `%cng-r7rs-small-builtin-import?` から `(proteus net tcp/http)` を除外し、外部 `.sld` インポート時に whole-module `cng-compile-whole-module-slab` へ自動ルーティングしてネイティブ W^X スラブへ展開・コンパイルして `*cng-ssot-session-sticky*` 発火を防止する（[Issue #1123](1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md) 非退行）。
   - `*cng-tier1-unsafe-host-externs*` によるブロッキング／ファイバ操作隔離を維持する。
5. **Step 5: ホットリロード・埋め込みゼロ・`PROTEUS_STATIC_EMBED=1` 検証**:
   - ビルド済み `bin/proteus`・`bin/proteus-vm`・`bin/proteus-cng` を再ビルドせず、一時 `PROTEUS_LIB_PATH` 配下の `proteus/net/http_impl.scm` を 1 行修正して全 5 実行モード（`tiered`, `cng`, `trace`, `eval`, `vm`）へ即時反映されることを検証する。
   - `nm` 等で既定ビルドバイナリに `tcp_serve_*` / `http_serve_*` が 0 件であることを確認する。
   - `PROTEUS_STATIC_EMBED=1` ビルドでも単一バイナリとして正常動作することを確認する。
   - 外部ロードされた `http-router` / `http-text` の Tier-1 コールバック昇格（`#1130` / `#1083`）および `with-fuel-limit`・unsafe host extern 隔離を確認する。
6. **Step 6: 前後ベンチマーク比較 ＆ ドキュメント反映**:
   - キャッシュなし起動時間および M2 HTTP ベンチを計測して [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録し、[Issue #1150](../../1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md) へ定量引き継ぎする。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] 既定ビルド（`PROTEUS_STATIC_EMBED=0`）の `bin/proteus`・`bin/proteus-cng`・`bin/proteus-vm` に `(proteus net tcp)` / `(proteus net http)` が埋め込まれていないこと（`nm` 等で `tcp_serve_*` / `http_serve_*` が 0 件）。
- [x] `proteus/net/http_impl.scm` を 1 行変更した際、再ビルドなしで全 5 モード（`tiered`, `cng`, `trace`, `eval`, `vm`）へ即時反映されること。
- [x] `PROTEUS_STATIC_EMBED=1` ビルド時も単一バイナリとして正常動作すること。
- [x] `test_proteus_net_libs`、`test_tiered_tier1_srfi_promotion`、`test_m2_concurrent_http`、`test_m2_multiworker_http`、`test_eval_fallback_and_fuel`、`test_gen_lib_registry`、`test_library_search_path` が全 PASS すること。
- [x] キャッシュなし起動時間および HTTP ベンチマーク（req/s, p50/p99, RSS）の変更前後差分が [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録されていること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make verify_compiler_kernel_boundary`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_r7rs_aot`（`923/923`）, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` が PASS すること。

---

## 6. 検証結果 / Verification Results

- **ゼロ埋め込み ＆ `PROTEUS_STATIC_EMBED` 切替**:
  - `PROTEUS_STATIC_EMBED=0`: `bin/proteus` `25,034,512 B`（`-149,488 B` / `-0.59%`, `nm` `tcp_serve_|http_serve_` = **0**）、`bin/proteus-vm` `8,643,496 B`（`-168,480 B` / `-1.91%`, `nm` = **0**）。
  - `PROTEUS_STATIC_EMBED=1`: `bin/proteus-vm` `nm` = **14**、`test_proteus_net_libs.scm` **PASS**（検証後 `PROTEUS_STATIC_EMBED=0` へ復元確認）。
- **ホットリロード ＆ E2E**:
  - `make test_proteus_net_libs`: **PASS**（ユニット 5 モード + AOT、3 サーバ × 5 モード E2E、ゼロ埋め込み `nm`: `bin/proteus=0, bin/proteus-vm=0`、無再ビルド 5 モードホットリロード `x-hr=1149`）。
- **性能計測サマリー**（詳細は [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)）:
  - M2 HTTP（`c=64`, `warmup=300ms`, `duration=1500ms`, `errors=0`）:
    - `cng`: **118,437.1 req/s**（p50 `493.1 us`, p99 `1,140.4 us`, RSS `26.5 MiB` — 埋め込み AOT 比 **90.4%**）
    - `tiered`: **39,506.3 req/s**（p50 `1,583.0 us`, p99 `2,636.6 us`, RSS `25.8 MiB` — `vm` 比 **1.91×**）
    - `vm`: **20,722.0 req/s**（p50 `3,112.2 us`, p99 `5,138.4 us`, RSS `13.7 MiB` — Before 比 **-4.7 MiB**）
  - コールド起動（5 回中央値、`(import (scheme base) (proteus net tcp) (proteus net http))`）: `tiered=12.44 ms`, `cng=169.61 ms`, `trace=8.35 ms`, `eval=8.58 ms`, `vm=8.51 ms`（後続 [Issue #1150](../../1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md) `.ubc`/`.ucng` キャッシュの定量ベースライン）。
- **全品質ゲート ＆ ブートストラップ**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary check_scheme_no_diff`: **PASS**（516 ファイル, 27 テスト, 168 `.sld` + 66 `.scm`, `0 diff`）。
  - `make test_gen_lib_registry test_library_search_path test_proteus_workbench_libs`: **PASS**（`library_search_path` 全 6 セクション含む）。
  - `make test_tiered_tier1_srfi_promotion test_m2_concurrent_http test_m2_multiworker_http test_eval_fallback_and_fuel`: **PASS**。
  - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256 `ec2604b05b759994eb7e024b39924ca92af332ff9c2c8d53c1f444831dbc5ad8`）。
  - `make test_fast`: **PASS** / `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS**（16.10s）/ `make test_r7rs_jit_cng`: **923/923 × 4**（`proteus` 6.35s, `cng` 15.27s, `--no-jit` 7.26s, `vm` 6.67s）+ `#1063` 4/4 **PASS**。
