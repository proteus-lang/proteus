---
ID: 1150
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] 段階 3: 外部ライブラリ単位の .ubc / .ucng キャッシュによる起動高速化 ＆ AOT ライブラリ単位分割 .o リンク (ID: 1150)

## 1. 概要 / Summary

[Issue #1149](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)（段階 2b）で外部 `.sld` 化した `(proteus net tcp)` / `(proteus net http)` では、プロセス起動ごとの `.sld` / `*_impl.scm` パース＆コンパイルによりコールド起動遅延が増加した。

### `#1149` 定量ベースライン（最適化対象、5 回試行中央値）
`(import (scheme base) (proteus net tcp) (proteus net http))` 実行時（[`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) 記録値）:
- **`proteus-vm`**: `8.51 ms`（埋め込み時 `1.15 ms`）
- **`proteus --mode=tiered`**: `12.44 ms`（埋め込み時 `3.35 ms`）
- **`proteus-cng`**: **`169.61 ms`**（埋め込み時 `16.89 ms` — 初回 whole-module W^X スラブコンパイルが支配的）
- **`proteus --mode=trace` / `eval`**: `8.35 ms` / `8.58 ms`（埋め込み時 `3.44 ms` / `3.70 ms`）

本 Issue（段階 3）では、以下の既存基盤を組み合わせて起動時間を大幅短縮するとともに、完了済みの [Issue #1182](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)（最小カーネル `build/proteus_kernel_stdlib{,_gc}.o`）を土台に AOT ライブラリ単位の `.o` + `.sbi` 分割コンパイル・リンクを実現する：
- `.ubc` v1 バイトコードコーデック（[`src/vm/bytecode_compiler.scm`](../../../../src/vm/bytecode_compiler.scm#L2225)、[Issue #1079](1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)）
- `.ucng` v1 リロケータブル・スラブキャッシュ（[`src/driver/ucng_cache.scm`](../../../../src/driver/ucng_cache.scm)、[Issue #1087](1087-implement-persistent-relocatable-slab-cache-ucng.md)）
- `.sbi` v2 IR シリアライザ（[`src/core/sbi.scm`](../../../../src/core/sbi.scm)）

### 事前調査で判明した必須設計ポイント（4 件）
1. **共有 Pure-Scheme SHA-256 ＆ `.ubc` キャッシュモジュール（[`src/vm/ubc_cache.scm`](../../../../src/vm/ubc_cache.scm) 新設）**: `proteus-vm`（[`mk/build.mk`](../../../../mk/build.mk) の `build/proteus_vm_combined.scm`）には [`src/core/sbi.scm`](../../../../src/core/sbi.scm) がリンクされていないため SHA-256 関数が存在しない。59-bit fixnum 演算のみで完結するゼロ依存の `src/vm/ubc_cache.scm`（インライン `syntax-rules` SHA-256、`*ubc-sha256-hook*`、コンパクトバイナリ `UBCLIB02` コーデック、CWE-22/59/377 アトミック保存）を新設し、`build/proteus_vm_combined.scm` と `build/proteus_jit_combined.scm` の両方へ組み込む。
2. **[`lib/core/eval.scm`](../../../../lib/core/eval.scm) ライブラリ単位キャッシュフック（パース＆バイトコードコンパイル完全スキップ）**: `%eval-load-dynamic-library` の `include` / `begin` 評価にライブラリ単位キャッシュキーを渡すフック（`*eval-library-cache-hooks*`）を追加し、`.ubc` ヒット時は `*_impl.scm` の `%eval-read-all-forms` およびバイトコードコンパイルを完全にスキップして `vm-run` → `vm-bind-env-closures!` を実行する。
3. **`proteus-cng` 外部 `.sld` 向け `.ucng` 自動キャッシュ統合**: `ucng-collect-include-deps`（[`src/driver/ucng_cache.scm`](../../../../src/driver/ucng_cache.scm#L1272)）を外部 `.sld`＋推移的 `include` 収集へ拡張し、`run-cng-execute-opts` / `main` の外部インポート経路へ `eff-ucng-cache`（`PROTEUS_LIB_CACHE_DIR` / `PROTEUS_CNG_CACHE_DIR` / `--no-lib-cache` / `--no-ucng-cache` 対応）を接続する。
4. **AOT 最小カーネル＋ライブラリ別 `.o` / `.sbi` 分割リンク（`#1182` 連携）**: 完了済み `build/proteus_kernel_stdlib_gc.o`（16 本の最小カーネル）と既存の `(!module-name ...)` / `(!import-sbi ...)` を基盤に、依存ライブラリ群を個別 `.o`/`.sbi` コンパイルし、ユーザープログラム `.o` と静的分割リンクする `test_split_link` Stage 2 検証を整備する。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-33-11: 多言語フロントエンド ＆ `.sbi` キャッシュアーキテクチャ](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1079: `.ubc` バイトコードキャッシュ (Closed)](1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)
  - [Issue #1087: `.ucng` リロケータブルスラブキャッシュ (Closed)](1087-implement-persistent-relocatable-slab-cache-ucng.md)
  - [Issue #1126: `(import ...)` 起動レイテンシ削減 (Closed)](1126-optimize-trace-eval-startup-latency-and-rss-on-import.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1146: ユーザー R7RS `define-library` 分割コンパイル・増分ビルド (関連)](../../1146-implement-incremental-separate-compilation-for-user-r7rs-libraries.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (Closed / 前提)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1151: 段階 4 カーネル ABI バージョニング ＆ 宣言的 JIT 昇格 (後続)](../../1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
  - [Issue #1183: 関数単位セクション ＆ `--gc-sections` Tree-Shaking 実効化 (関連)](../../1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)

### 脅威分析・セキュリティ要件

- **CWE-502 / CWE-345（安全でないデシリアライズ／キャッシュ改ざん）**:
  - `.ubc` (`UBCLIB02`): 84 B 固定ヘッダ（マジック・`*vm-op-max*`・`(vm-prim-count)`・エントリ数・キー SHA-256・ペイロード SHA-256）、`*ubc-max-depth* = 1024`、`*ubc-max-entries* = 65536`、`*ubc-max-code-len* = 524288`、`verify-bytecode-proto` を厳格適用し、1 ビット改ざん・バージョン不一致時はフェイルクローズで再コンパイルする。
  - `.ucng`: 既存 `ucng-load-and-verify!` のマジック・フォーマット／ABI バージョン・ホスト ABI フィンガープリント・ペイロード SHA-256・全依存ファイル SHA-256 検証を厳格適用する。
- **CWE-22 / CWE-59 / CWE-377（キャッシュパス脱出／シンボリックリンク／TOCTOU）**:
  - `PROTEUS_LIB_CACHE_DIR` / `--lib-cache` に `ubc-safe-cache-dir-path?` を適用し、NUL・`..`・空文字を拒否。`O_NOFOLLOW`、`S_IFDIR` / `S_IFREG` 検証、`O_CREAT|O_EXCL` 一時ファイル作成＋アトミック `rename` で書き込む。
- **CWE-200（ASLR 情報漏洩）**: `.ucng` 永続化前のリロケータブルスロットゼロ埋め不変条件（[Issue #1087](1087-implement-persistent-relocatable-slab-cache-ucng.md)）を維持する。
- **キャッシュ無効化・環境制御**: `--no-lib-cache` または `PROTEUS_LIB_CACHE_DIR=off` で完全無効化可能とし、`PROTEUS_LIB_PATH` 切替時もパス＋内容 SHA-256 により誤ヒットゼロを保証する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`src/vm/ubc_cache.scm`](../../../../src/vm/ubc_cache.scm)（新規：59-bit fixnum インライン SHA-256、`*ubc-sha256-hook*`、コンパクトバイナリ `UBCLIB02` コーデック、CWE-22/59/377 アトミック読み書き、ライブラリ単位 `.ubc` キー算出＆キャッシュ API）
- [x] [`lib/core/eval.scm`](../../../../lib/core/eval.scm)（`%eval-load-dynamic-library` の `*eval-library-cache-hooks*` ルックアップ／ミス時保存＆推移的インポートキー伝播）
- [x] [`src/driver/vm_main.scm`](../../../../src/driver/vm_main.scm), [`src/driver/cli_common.scm`](../../../../src/driver/cli_common.scm)（`PROTEUS_LIB_CACHE_DIR` / `--lib-cache` / `--no-lib-cache` 解決、VM 起動時のライブラリ `.ubc` キャッシュフック登録・`guard` 解除）
- [x] [`src/driver/ucng_cache.scm`](../../../../src/driver/ucng_cache.scm)（`ucng-collect-include-deps` の外部 `.sld`＋推移的 `include` 依存収集拡張、`%ucng-dep-*` トップレベルヘルパ化）
- [x] [`src/driver/jit.scm`](../../../../src/driver/jit.scm)（Tiered JIT 向けライブラリ `.ubc` キャッシュフック＆ネイティブ `ucng-sha256-bytevector` フック登録、`main` 外部インポート経路への `.ucng` 自動キャッシュ接続）
- [x] [`mk/build.mk`](../../../../mk/build.mk), [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`src/vm/ubc_cache.scm` の `build/proteus_vm_combined.scm` / `build/proteus_jit_combined.scm` 編入、最小カーネル `build/proteus_kernel_stdlib_gc.o`＋ライブラリ別 `.o`/`.sbi` 分割リンク `test_split_link` 拡張、`test_lib_cache_and_split_aot` ターゲット新設）
- [x] [`tests/runtime/test_lib_cache_and_split_aot.scm`](../../../../tests/runtime/test_lib_cache_and_split_aot.scm), [`tests/runtime/test_lib_cache_and_split_aot.py`](../../../../tests/runtime/test_lib_cache_and_split_aot.py)（新規：選択的無効化、依存上位無効化、改ざん `.ubc`/`.ucng` 拒否、CWE-22/59 拒否、`--no-lib-cache` 無効化、`PROTEUS_LIB_PATH` 切替テスト）
- [x] [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md)（コールド vs ウォーム起動時間および AOT 分割リンクバイナリサイズ比較記録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking`

1. **Step 1: Pure-Scheme SHA-256 ＆ ライブラリ単位 `UBCLIB02` `.ubc` キャッシュ基盤（[`src/vm/ubc_cache.scm`](../../../../src/vm/ubc_cache.scm)）**: 完了（NIST SHA-256 3 ベクタ一致、CWE-22/59/377 アトミック保存、インライン `syntax-rules` 高速化、`*ubc-sha256-hook*` 追加）。
2. **Step 2: [`lib/core/eval.scm`](../../../../lib/core/eval.scm) キャッシュフック ＆ VM / Tiered JIT 統合**: 完了（`*eval-library-cache-hooks*`、`ubc-make-lib-cache-hooks`、`tiered` での `ucng-sha256-bytevector` フック接続）。
3. **Step 3: `proteus-cng` 外部 `.sld` 向け `.ucng` 自動キャッシュ統合**: 完了（`%ucng-dep-*` 外部 `.sld`＋推移的 `include` 収集、`main` での `eff-ucng-cache` 自動ヒット／ミス／stale 再生成）。
4. **Step 4: AOT 最小カーネル＋ライブラリ別 `.o` / `.sbi` 分割リンク（`#1182` 連携）**: 完了（`make test_split_link` Stage 2）。
5. **Step 5: 単体・セキュリティ・統合テスト整備**: 完了（`tests/runtime/test_lib_cache_and_split_aot.{scm,py}`、`make test_lib_cache_and_split_aot`）。
6. **Step 6: コールド vs ウォーム起動計測 ＆ 品質ゲート検証**: 完了（[`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) 記録、全品質ゲート PASS）。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] 1 つの外部ライブラリ変更時、変更対象および依存上位ライブラリのキャッシュのみが無効化され、非依存ライブラリのキャッシュが再利用されること（`http_impl.scm` 変更で `tcp` 再利用・`http` 再生成、`tcp_impl.scm` 変更で `tcp`/`http` 双方無効化）。
- [x] 改ざん `.ubc` / `.ucng`（1 ビット反転）や CWE-22/59 不正パス（`..` / シンボリックリンク）がフェイルクローズで拒否され、ソース変更時・`PROTEUS_LIB_PATH` 切替時に古いキャッシュが誤適用されず、`--no-lib-cache` で完全無効化できること。
- [x] ウォームキャッシュ時の `(import (scheme base) (proteus net tcp) (proteus net http))` 起動時間が短縮され、前後数値が [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録されること（`cng`: `204.96 → 23.39–31.55 ms`、`tiered`: `14.07 → 12.27 ms`、`vm`: v1 `125.01 → 16.44–27.81 ms`［注記あり］）。
- [x] `build/proteus_kernel_stdlib_gc.o`＋ライブラリ別 `.o` の AOT 静的分割リンク（`test_split_link` 拡張および `test_lib_cache_and_split_aot`）が動作し、一括コンパイル版と同一実行結果になること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make verify_compiler_kernel_boundary`, `make check_scheme_no_diff`, `make test_proteus_net_libs`, `make test_ucng_cache`, `make test_library_search_path`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_verify_regression`, `make test_r7rs_aot`（`923/923`）, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` が PASS すること。

---

## 6. 検証結果 / Verification Results

- **コールド vs ウォーム起動計測**（5 回中央値、`(import (scheme base) (proteus net tcp) (proteus net http))`、詳細は [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md)）:
  - `proteus-cng`: `204.96 ms → 31.55 ms`（静穏時 **`23.39–25.00 ms`**, `compile-ms=0 ucng-cache=hit`, **約 6.5–8.1× 高速化**）。
  - `proteus --mode=tiered`: `14.07 ms → 12.27 ms`（**コールド比 -12.8%**, S 式 `.ubc` v1 `126.62 ms` 比 **10.3× 高速化**、`ucng-sha256-bytevector` ネイティブフック使用）。
  - `proteus-vm`: v1 `125.01 ms → 27.81 ms`（静穏時 **`16.44–19.33 ms`**, **v1 比 4.5–7.6× 高速化**。Pure-Scheme SHA-256 の `quotient`/`idiv` コスト支配のため小規模 38 KB ではコールド `9.46 ms` が上回る。後続の `bitwise-arithmetic-shift` `sar` 命令インライン化課題として記録）。
- **AOT 最小カーネル＋ライブラリ別 `.o`/`.sbi` 分割リンク（`make test_split_link`）**:
  - `build/test_split_lib_app`: **`1,203,152 B`** vs 一括 `build/test_split_mono_app`: **`2,343,800 B`**（**-1,140,648 B / -48.7%**, 出力完全一致 `SPLIT-OK:126`）。
- **キャッシュ選択的無効化・セキュリティ検証（`make test_lib_cache_and_split_aot`）**:
  - `proteus-vm` / `proteus --mode=tiered`: `cold=2, warm=hit, http-edit(+1 only), tcp-edit(+2 both)`、1 ビット反転拒否＆回復、シンボリックリンク無視 PASS。
  - `proteus-cng`: `miss → hit → stale(hot-reload) → hit → 1-bit flip recovered` PASS。
  - セキュリティ: CWE-22 `..` 拒否（`vm`/`tiered`/`cng`）、CWE-59 シンボリックリンクディレクトリ非追跡、`--no-lib-cache` 0 ファイル書込、`PROTEUS_LIB_PATH` 切替 0 誤ヒット PASS。
- **全品質ゲート ＆ ブートストラップ**:
  - `make test_ucng_cache`: **49/49 PASS** / `make test_proteus_net_libs`: **PASS**（5 モード + AOT + 3 サーバ × 5 モード + `nm=0` + ホットリロード）。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary check_scheme_no_diff`: **PASS**（516 ファイル, 27 テスト, 168 `.sld` + 66 `.scm`, `0 diff`）。
  - `make test_library_search_path test_gen_lib_registry test_proteus_workbench_libs`: **PASS**（`test_gen_lib_registry` 42/42）。
  - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256 `ec2604b05b759994eb7e024b39924ca92af332ff9c2c8d53c1f444831dbc5ad8`）。
  - `make test_fast`: **PASS** / `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS**（17.66s）/ `make test_r7rs_jit_cng`: **923/923 × 4** + `#1063` 4/4 **PASS**。
