---
ID: 1150
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 段階 3: 外部ライブラリ単位の .ubc / .ucng キャッシュによる起動高速化 ＆ AOT ライブラリ単位分割 .o リンク (ID: 1150)

## 1. 概要 / Summary

[Issue #1149](closed/1000-1499/1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)（段階 2b）で外部 `.sld` 化した `(proteus net tcp)` / `(proteus net http)` では、プロセス起動ごとの `.sld` / `*_impl.scm` パース＆コンパイルによりコールド起動遅延が増加した。

### `#1149` 定量ベースライン（最適化対象、5 回試行中央値）
`(import (scheme base) (proteus net tcp) (proteus net http))` 実行時（[`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md) 記録値）:
- **`proteus-vm`**: `8.51 ms`（埋め込み時 `1.15 ms`）
- **`proteus --mode=tiered`**: `12.44 ms`（埋め込み時 `3.35 ms`）
- **`proteus-cng`**: **`169.61 ms`**（埋め込み時 `16.89 ms` — 初回 whole-module W^X スラブコンパイルが支配的）
- **`proteus --mode=trace` / `eval`**: `8.35 ms` / `8.58 ms`（埋め込み時 `3.44 ms` / `3.70 ms`）

本 Issue（段階 3）では、以下の既存基盤を組み合わせて起動時間を大幅短縮するとともに、完了済みの [Issue #1182](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)（最小カーネル `build/proteus_kernel_stdlib{,_gc}.o`）を土台に AOT ライブラリ単位の `.o` + `.sbi` 分割コンパイル・リンクを実現する：
- `.ubc` v1 バイトコードコーデック（[`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm#L2225)、[Issue #1079](closed/1000-1499/1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)）
- `.ucng` v1 リロケータブル・スラブキャッシュ（[`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm)、[Issue #1087](closed/1000-1499/1087-implement-persistent-relocatable-slab-cache-ucng.md)）
- `.sbi` v2 IR シリアライザ（[`src/core/sbi.scm`](../../src/core/sbi.scm)）

### 事前調査で判明した必須設計ポイント（4 件）
1. **共有 Pure-Scheme SHA-256 ＆ `.ubc` キャッシュモジュール（`src/vm/ubc_cache.scm` 新設）**: `proteus-vm`（[`mk/build.mk`](../../mk/build.mk) の `build/proteus_vm_combined.scm`）には [`src/core/sbi.scm`](../../src/core/sbi.scm) がリンクされていないため SHA-256 関数が存在しない。59-bit fixnum 演算のみで完結するゼロ依存の `src/vm/ubc_cache.scm`（`%ubc-sha256-bv` / `%ubc-sha256-hex`・CWE-22/59/377 ガード付きアトミック保存・ライブラリ単位 `.ubc` ロード／セーブ）を新設し、`build/proteus_vm_combined.scm` と `build/proteus_jit_combined.scm` の両方へ組み込む。
2. **[`lib/core/eval.scm`](../../lib/core/eval.scm) ライブラリ単位キャッシュフック（パース＆バイトコードコンパイル完全スキップ）**: `%eval-load-dynamic-library` の `include` / `begin` 評価にライブラリ単位キャッシュキー（`lib-name`・`sld-path` バイト列・`include` ファイル群バイト列・推移的インポート済みライブラリのキャッシュキー・`*vm-op-max* = 81` ISA バージョン）を渡すフック（`*eval-library-cache-hooks*`）を追加し、`.ubc` ヒット時は `*_impl.scm` の `%eval-read-all-forms` およびバイトコードコンパイルを完全にスキップして `%vm-load-ubc-entries` → `vm-run` → `vm-bind-env-closures!` を実行する。
3. **`proteus-cng` 外部 `.sld` 向け `.ucng` 自動キャッシュ統合（`169.61 ms` → 数〜十数 ms）**: 現行 [`src/driver/jit.scm`](../../src/driver/jit.scm#L2097) は `--cng-whole-module` / `--cng-batch` 指定時のみ `eff-ucng-cache` を有効化し、`run-cng-execute-opts` の外部インポート自動 whole-module 経路では未使用。さらに `ucng-collect-include-deps`（[`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm#L1272)）は `(include ...)` のみ収集し、`(import ...)` 由来の外部 `.sld` ＆ その `include` ファイルを依存表へ記録していない。`ucng-collect-include-deps` を外部 `.sld`＋推移的 `include` 収集へ拡張し、`run-cng-execute-opts` の外部インポート経路へ `eff-ucng-cache`（`PROTEUS_LIB_CACHE_DIR` / `PROTEUS_CNG_CACHE_DIR` / `--no-lib-cache` / `--no-ucng-cache` 対応）を接続する。既存の `ucng-load-and-verify!` が全依存ファイルの SHA-256 を検証するため、1 バイト修正時も即時 `stale` 検知され `#1149` ホットリロード互換を維持する。
4. **AOT 最小カーネル＋ライブラリ別 `.o` / `.sbi` 分割リンク（`#1182` 連携）**: 完了済み `build/proteus_kernel_stdlib_gc.o`（16 本の最小カーネル）と既存の `(!module-name ...)` / `(!import-sbi ...)` / `.section .init_array, "aw"`（[`src/backends/x86_64/140d_x86_emit.scm`](../../src/backends/x86_64/140d_x86_emit.scm#L862)）を基盤に、外部／拡張ライブラリ（例: `proteus_net_tcp.o` + `.sbi`, `proteus_net_http.o` + `.sbi`）を個別 `.o`/`.sbi` コンパイルし、ユーザープログラム `.o` とトポロジカル順で静的分割リンクするターゲットおよび `test_split_link` 拡張テストを整備する。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-33-11: 多言語フロントエンド ＆ `.sbi` キャッシュアーキテクチャ](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1079: `.ubc` バイトコードキャッシュ (Closed)](closed/1000-1499/1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)
  - [Issue #1087: `.ucng` リロケータブルスラブキャッシュ (Closed)](closed/1000-1499/1087-implement-persistent-relocatable-slab-cache-ucng.md)
  - [Issue #1126: `(import ...)` 起動レイテンシ削減 (Closed)](closed/1000-1499/1126-optimize-trace-eval-startup-latency-and-rss-on-import.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1146: ユーザー R7RS `define-library` 分割コンパイル・増分ビルド (関連)](1146-implement-incremental-separate-compilation-for-user-r7rs-libraries.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (Closed / 前提)](closed/1000-1499/1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1151: 段階 4 カーネル ABI バージョニング ＆ 宣言的 JIT 昇格 (後続)](1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
  - [Issue #1183: 関数単位セクション ＆ `--gc-sections` Tree-Shaking 実効化 (関連)](1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
  - [benchmarks/BASELINE.md](../../benchmarks/BASELINE.md)

### 脅威分析・セキュリティ要件

- **CWE-502 / CWE-345（安全でないデシリアライズ／キャッシュ改ざん）**:
  - `.ubc`: 既存制限（`*ubc-max-depth* = 1024`, `*ubc-max-entries* = 65536`, `*ubc-max-code-len* = 524288`）および `verify-bytecode-proto` を維持し、加えてキャッシュヘッダまたはマニフェストに格納した SHA-256・ISA バージョン（`*vm-op-max*`）・依存キーを検証して 1 ビット改ざん・バージョン不一致時はフェイルクローズで再コンパイルする。
  - `.ucng`: 既存 `ucng-load-and-verify!` のマジック・フォーマット／ABI バージョン・ホスト ABI フィンガープリント・ペイロード SHA-256・全依存ファイル SHA-256 検証を厳格適用する。
- **CWE-22 / CWE-59 / CWE-377（キャッシュパス脱出／シンボリックリンク／TOCTOU）**:
  - `PROTEUS_LIB_CACHE_DIR` の NUL・`..`・危険パスを拒否し、`O_NOFOLLOW` で開くこと、`S_IFDIR` / `S_IFREG` 検証、`O_CREAT|O_EXCL` 一時ファイル作成＋アトミック `rename` で書き込むことを必須とする。
  - `.ucng` 依存パス検証に既存 `sbi-safe-dep-path?` を必ず通す。
- **CWE-200（ASLR 情報漏洩）**: `.ucng` 永続化前のリロケータブルスロットゼロ埋め不変条件（[Issue #1087](closed/1000-1499/1087-implement-persistent-relocatable-slab-cache-ucng.md)）を維持する。
- **キャッシュ無効化・環境制御**: `--no-lib-cache` または `PROTEUS_LIB_CACHE_DIR=off`（もしくは空文字）でキャッシュを完全無効化可能とし、`PROTEUS_LIB_PATH` 切替時（別ディレクトリの `.sld` 参照時）もパス＋内容 SHA-256 により誤ヒットしないことを保証する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `src/vm/ubc_cache.scm`（新規：59-bit fixnum Pure-Scheme SHA-256、CWE-22/59/377 アトミック読み書き、ライブラリ単位 `.ubc` キー算出＆キャッシュ API）
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm), [`src/vm/bytecode_vm.scm`](../../src/vm/bytecode_vm.scm)（`.ubc` ライブラリエントリ保存／検証復元、`*vm-op-max*` ISA バージョン連携）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（`%eval-load-dynamic-library` の `*eval-library-cache-hooks*` ルックアップ／ミス時保存＆推移的インポートキー伝播）
- [ ] [`src/driver/vm_main.scm`](../../src/driver/vm_main.scm), [`src/driver/cli_common.scm`](../../src/driver/cli_common.scm)（`PROTEUS_LIB_CACHE_DIR` / `--no-lib-cache` 解決、VM 起動時のライブラリ `.ubc` キャッシュフック登録・`guard` 解除）
- [ ] [`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm)（`ucng-collect-include-deps` の外部 `.sld`＋推移的 `include` 依存収集拡張、`PROTEUS_LIB_CACHE_DIR` フォールバック対応）
- [ ] [`src/driver/jit.scm`](../../src/driver/jit.scm)（Tiered JIT 向けライブラリ `.ubc` キャッシュフック登録、`run-cng-execute-opts` 外部インポート whole-module 経路への `.ucng` 自動キャッシュ接続）
- [ ] [`mk/build.mk`](../../mk/build.mk), [`mk/test_runtime.mk`](../../mk/test_runtime.mk), [`mk/test_compiler.mk`](../../mk/test_compiler.mk)（`src/vm/ubc_cache.scm` の `build/proteus_vm_combined.scm` / `build/proteus_jit_combined.scm` 編入、AOT 最小カーネル＋ライブラリ別 `.o`/`.sbi` 分割リンクターゲットおよび `test_split_link` 拡張、`test_lib_cache_and_split_aot` ターゲット新設）
- [ ] `tests/runtime/test_lib_cache_and_split_aot.scm`（新規：1 ライブラリ変更時の選択的無効化、依存上位無効化、改ざん `.ubc`/`.ucng` 拒否、CWE-22/59 シンボリックリンク・パストラバーサル拒否、`--no-lib-cache` 無効化、AOT 分割 `.o` リンク等価性テスト）
- [ ] [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md)（コールド vs ウォーム起動時間および AOT 分割リンクバイナリサイズ比較記録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking`

1. **Step 1: Pure-Scheme SHA-256 ＆ ライブラリ単位 `.ubc` キャッシュ基盤（`src/vm/ubc_cache.scm`）**:
   - 59-bit fixnum 演算のみで動作するゼロ依存 SHA-256（`%ubc-sha256-bv` / `%ubc-sha256-hex`）を実装する（`proteus-vm` は `src/core/sbi.scm` 非リンクのため）。
   - キャッシュキーを `SHA-256("proteus-lib-cache-v1" || abi-fingerprint || isa-version(*vm-op-max*) || lib-name || sld-path || sld-bytes || normalized-included-source-bytes || transitive-imported-lib-cache-keys)` と定義する。
   - `PROTEUS_LIB_CACHE_DIR` / `--no-lib-cache` 解決、NUL/`..` 拒否、`O_NOFOLLOW` 読込＋`S_IFDIR`/`S_IFREG` 検証、`O_CREAT|O_EXCL` 一時ファイル作成＋アトミック `rename` 書込を実装する。
   - [`mk/build.mk`](../../mk/build.mk) で `src/vm/ubc_cache.scm` を `build/proteus_vm_combined.scm` および `build/proteus_jit_combined.scm` の両方へ編入する。
2. **Step 2: [`lib/core/eval.scm`](../../lib/core/eval.scm) キャッシュフック ＆ VM / Tiered JIT 統合**:
   - `%eval-load-dynamic-library` に `*eval-library-cache-hooks*`（lookup / store）を追加し、推移的に読み込んだインポート先ライブラリのキャッシュキーを収集してキー計算へ渡す。
   - [`src/driver/vm_main.scm`](../../src/driver/vm_main.scm) および [`src/driver/jit.scm`](../../src/driver/jit.scm)（`run-tiered-jit-execute-ubc`）でフックを登録（`guard` 内で確実に `#f` 解除）し、`.ubc` ヒット時は `*_impl.scm` のパース・バイトコードコンパイルをスキップして `%vm-load-ubc-entries` → `vm-run` → `vm-bind-env-closures!` を即時実行する。
   - `http.sld` / `http_impl.scm` 変更時は `http` のみ、`tcp.sld` / `tcp_impl.scm` 変更時は `tcp` と依存上位 `http` の双方が選択的に再生成されることを保証する。
3. **Step 3: `proteus-cng` 外部 `.sld` 向け `.ucng` 自動キャッシュ統合**:
   - [`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm) の `ucng-collect-include-deps` を拡張し、`(import ...)` が解決する外部 `.sld` およびその配下の `(include ...)` / `(include-ci ...)` / `(include-library-declarations ...)` を依存表（`sbi-safe-dep-path?`・`*ucng-max-deps*` 制限付き）へ推移的に記録する。
   - `PROTEUS_LIB_CACHE_DIR` を `PROTEUS_CNG_CACHE_DIR` 未指定時のフォールバックとしてサポートし、`--no-lib-cache` / `--no-ucng-cache` で無効化できるようにする。
   - [`src/driver/jit.scm`](../../src/driver/jit.scm) の `run-cng-execute-opts` 外部インポート whole-module 経路へ `eff-ucng-cache` を接続し、ヒット時は `sys-mmap-file-ro`＋SHA-256 検証で `cng-compile-whole-module-slab` をスキップする（1 バイト変更時は既存 `stale` 検知で再生成し `#1149` ホットリロード互換を維持）。
4. **Step 4: AOT 最小カーネル＋ライブラリ別 `.o` / `.sbi` 分割リンク（`#1182` 連携）**:
   - [`mk/build.mk`](../../mk/build.mk) に `build/proteus_kernel_stdlib_gc.o` をベースとしたライブラリ単位 `.o` + `.sbi` ビルド規則（`(!module-name ...)` / `(!import-sbi ...)`、トポロジカル順 `.section .init_array, "aw"` 静的リンク）を追加し、`test_split_link` を拡張して `(proteus net tcp)` + `(proteus net http)` 分割リンクと一括コンパイル版の出力完全一致を検証する。
5. **Step 5: 単体・セキュリティ・統合テスト整備**:
   - `tests/runtime/test_lib_cache_and_split_aot.scm` と [`mk/test_runtime.mk`](../../mk/test_runtime.mk) の `test_lib_cache_and_split_aot` ターゲットを追加し、選択的無効化、依存上位無効化、改ざん `.ubc`/`.ucng` 1 ビット反転拒否、CWE-22/59 シンボリックリンク・`..` 拒否、`--no-lib-cache` 無効化、AOT 分割 `.o` リンク等価性を網羅検証する。
6. **Step 6: コールド vs ウォーム起動計測 ＆ 品質ゲート検証**:
   - `(import (scheme base) (proteus net tcp) (proteus net http))` のコールド／ウォーム 5 回中央値と AOT 分割リンクバイナリサイズを計測して [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md) へ記録し、全品質ゲートを通過させて完了とする。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 1 つの外部ライブラリ変更時、変更対象および依存上位ライブラリのキャッシュのみが無効化され、非依存ライブラリのキャッシュが再利用されること（`http_impl.scm` 変更で `tcp` 再利用・`http` 再生成、`tcp_impl.scm` 変更で `tcp`/`http` 双方無効化）。
- [ ] 改ざん `.ubc` / `.ucng`（1 ビット反転）や CWE-22/59 不正パス（`..` / シンボリックリンク）がフェイルクローズで拒否され、ソース変更時・`PROTEUS_LIB_PATH` 切替時に古いキャッシュが誤適用されず、`--no-lib-cache` で完全無効化できること。
- [ ] ウォームキャッシュ時の `(import (scheme base) (proteus net tcp) (proteus net http))` 起動時間が `#1149` コールド起動（`cng=169.61 ms`, `tiered=12.44 ms`, `vm=8.51 ms`）より大幅に短縮され（目安: `cng < 30 ms`、`vm`/`tiered` も明確に短縮）、前後数値が [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md) へ記録されること。
- [ ] `build/proteus_kernel_stdlib_gc.o`＋ライブラリ別 `.o` の AOT 静的分割リンク（`test_split_link` 拡張および `test_lib_cache_and_split_aot`）が動作し、一括コンパイル版と同一実行結果になること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make verify_compiler_kernel_boundary`, `make check_scheme_no_diff`, `make test_proteus_net_libs`, `make test_ucng_cache`, `make test_library_search_path`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_verify_regression`, `make test_r7rs_aot`（`923/923`）, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` が PASS すること。
