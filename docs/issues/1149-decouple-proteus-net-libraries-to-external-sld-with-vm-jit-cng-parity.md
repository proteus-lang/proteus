---
ID: 1149
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 段階 2b: (proteus net tcp/http) の外部 .sld 分離と VM/Tiered/CNG ネイティブ実行・性能回帰検証 (ID: 1149)

## 1. 概要 / Summary

最も新しくコンパイラ本体からも一切依存されていない `(proteus net tcp)` および `(proteus net http)` を、インタプリタ・VM・Tiered JIT・CNG のデフォルト埋め込みビルドおよびハードコード登録から外し、実行時に外部 `.sld`（[`lib/proteus/net/tcp.sld`](../../lib/proteus/net/tcp.sld) / [`http.sld`](../../lib/proteus/net/http.sld)）から読み込む構成へ完全に移行する。

### 性能劣化・退行を防ぐための必須設計ポイント
1. **VM / Tiered JIT の性能維持**: 現行 [`lib/core/eval.scm`](../../lib/core/eval.scm#L1875-L1885) の `%eval-load-dynamic-library` は `.sld` の `begin` / `include` をツリーウォーク `%eval-sequence` で評価するため、そのまま外出しすると全ネットワーク関数が `vm-closure`（`tier1-meta` 付き）にならず HTTP `req/s` が大幅低下する。そこで VM / Tiered 用評価フック（`*eval-library-body-eval-hook*`）を導入し、動的ロード時にもバイトコードコンパイル＋`vm-run` を通して **Tier-1 / Tier-2 JIT 昇格および [Issue #1083](closed/1000-1499/1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md) upcall が従来通り効く状態** を維持する。
2. **`proteus-cng` sticky `eval` フォールバック防止（[Issue #1123](closed/1000-1499/1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md) 非退行）**: [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm#L994-L1064) の `%cng-r7rs-small-builtin-import?` から `(proteus net ...)` を外すと `*cng-ssot-session-sticky*` が発火する恐れがあるため、CNG 向けにも外部 `.sld` のネイティブ・スラブコンパイル／展開統合経路を設ける。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-38: HTTP サーバ ＆ ネットワーク基盤アーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1123: `proteus-cng` sticky `eval` フォールバック解消 (Closed)](closed/1000-1499/1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md)
  - [Issue #1126: `--mode=trace/eval` `(import ...)` 起動時間・RSS 削減 (Closed)](closed/1000-1499/1126-optimize-trace-eval-startup-latency-and-rss-on-import.md)
  - [Issue #1130: M2 並行 HTTP スループット・RSS 最適化 (Closed)](closed/1000-1499/1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss.md)
  - [Issue #1131: `SO_REUSEPORT` マルチワーカー並列化 (Closed)](closed/1000-1499/1131-add-so-reuseport-multi-worker-parallelism-for-http-server.md)
  - [Issue #1133: `(proteus net tcp/http)` 2 層切り出し (Closed)](closed/1000-1499/1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)
  - [Issue #1147: 段階 1 `.sld` SSOT 登録表自動生成 (前提)](1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [Issue #1148: 段階 2a 探索パス・CWE-22・frozen-modules 基盤 (前提)](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ 分割 `.o` リンク (後続)](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [benchmarks/BASELINE.md](../../benchmarks/BASELINE.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`mk/build.mk`](../../mk/build.mk)（既定 `PROTEUS_STATIC_EMBED=0` 時に `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` から `$(PROTEUS_NET_LIBS)` と生成レジストリを外す）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（`*eval-library-body-eval-hook*` 追加、`(proteus net tcp/http)` のハードコード外出し）
- [ ] [`src/vm/bytecode_vm.scm`](../../src/vm/bytecode_vm.scm), [`src/driver/vm_main.scm`](../../src/driver/vm_main.scm), [`src/driver/jit.scm`](../../src/driver/jit.scm)（VM バイトコード評価フック登録、`jit.scm` `proteus_host_export_table` keep-list から `tcp-*` / `http-*` を既定時分離し `PROTEUS_STATIC_EMBED=1` 時のみ保持）
- [ ] [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)（`(proteus net ...)` の外部 `.sld` ネイティブ展開・実行、および [mk/test_runtime.mk](../../mk/test_runtime.mk#L1275-L1285) `#1130` コールバック昇格／`with-fuel-limit` 互換維持）
- [ ] `tests/runtime/test_proteus_net_libs.scm`（バイナリ無再ビルドで `http_impl.scm` 1 行修正が即反映されるホットリロード検証追加）
- [ ] [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md)（変更前後の起動時間・HTTP req/s・p50/p99・RSS 差分を記録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity`

1. **ビルド構成からの分離（静的埋め込みモード両立）**:
   - [`mk/build.mk`](../../mk/build.mk#L457), [`mk/build.mk`](../../mk/build.mk#L496) を `PROTEUS_STATIC_EMBED ?= 0` で分岐し、既定では `$(PROTEUS_NET_LIBS)` と段階 1 自動生成レジストリを連結しない。`PROTEUS_STATIC_EMBED=1` 指定時は単一バイナリとして埋め込む。
2. **外部 `.sld` ロード時の VM バイトコードコンパイル・Tier-1 維持**:
   - `%eval-load-dynamic-library` の `begin` / `include` 評価で `*eval-library-body-eval-hook*` を呼び出し、`proteus-vm` および `proteus --mode=tiered` ではフォーム列を `vm-compile-program` + `vm-run` で評価して `vm-closure` 群を構築する。
   - 外部ロードされた `http-router` / `http-text` 等が Tier-1 コールバック昇格（`#1130` / `#1083`）および `with-fuel-limit`・unsafe host extern 隔離契約を満たすことをテストで保証する。
3. **`proteus-cng` 向け外部 `.sld` ネイティブ・スラブ実行**:
   - `%cng-r7rs-small-builtin-import?` から `(proteus net ...)` を外し、外部 `.sld` インポート時に `eval` sticky モードへ落とさずスラブへ直接コンパイル・キャッシュ連携する経路を実装する。
4. **ホットリロード ＆ 前後ベンチマーク比較**:
   - ビルド済み `bin/proteus`・`bin/proteus-vm`・`bin/proteus-cng` を再ビルドせず、一時 `PROTEUS_LIB_PATH` 配下の `proteus/net/http_impl.scm` を 1 行修正して挙動が即時変化することを確認する。
   - 起動時間（キャッシュなし、vs `#1126` `~5.2-5.3 ms`）および M1/M2 HTTP ベンチ（`benchmarks/network/run_network_bench.py`, vs `#1131`）を計測して差分を報告・記録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 既定ビルドの `bin/proteus`・`bin/proteus-cng`・`bin/proteus-vm` に `(proteus net tcp)` / `(proteus net http)` が埋め込まれておらず、`PROTEUS_LIB_PATH`（または `lib/proteus/net/`）の `.sld` から動的に読み込まれること。
- [ ] `proteus/net/http_impl.scm` を 1 行変更した際、処理系バイナリを再ビルドせずに全 4 インタプリタ実行モード（`tiered`, `cng`, `trace`, `eval`, `vm`）へ変更が即時反映されること。
- [ ] `PROTEUS_STATIC_EMBED=1` ビルド時も正常に単一バイナリとして動作すること。
- [ ] `test_proteus_net_libs`、`test_tiered_tier1_srfi_promotion`、`test_m2_concurrent_http`、`test_m2_multiworker_http`（および `#1130` コールバック昇格・燃料隔離テスト）が全 PASS すること。
- [ ] キャッシュなし起動時間および HTTP ベンチマーク（req/s, p50/p99, RSS）の変更前後差分が計測・記録されていること（段階 3 [Issue #1150](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md) への定量引き継ぎを含む）。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて PASS すること。
