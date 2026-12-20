---
ID: 1150
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 段階 3: 外部ライブラリ単位の .ubc / .ucng キャッシュによる起動高速化 ＆ AOT ライブラリ単位分割 .o リンク (ID: 1150)

## 1. 概要 / Summary

[Issue #1149](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)（段階 2b）で外部 `.sld` 化したライブラリ群では、プロセス起動ごとの `.sld` / `*_impl.scm` パース＆コンパイルによりコールド起動遅延が増加しうる。本 Issue（段階 3）では、以下の既存基盤を組み合わせて起動時間を [Issue #1126](closed/1000-1499/1126-optimize-trace-eval-startup-latency-and-rss-on-import.md) 水準（数 ms 台）へ回復するとともに、完了済みの [Issue #1182](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)（最小カーネル `build/proteus_kernel_stdlib{,_gc}.o`）を土台に AOT ライブラリ単位の `.o` + `.sbi` 分割コンパイル・リンクを実現する：
- `.ubc` v1 バイトコードコーデック（[`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm#L2225)、[Issue #1079](closed/1000-1499/1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)）
- `.ucng` v1 リロケータブル・スラブキャッシュ（[`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm)、[Issue #1087](closed/1000-1499/1087-implement-persistent-relocatable-slab-cache-ucng.md)）
- `.sbi` v2 IR シリアライザ・SHA-256 エンジン（[`src/core/sbi.scm`](../../src/core/sbi.scm)）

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
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (前提)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1151: 段階 4 カーネル ABI バージョニング ＆ 宣言的 JIT 昇格 (後続)](1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
  - [Issue #1183: 関数単位セクション ＆ `--gc-sections` Tree-Shaking 実効化 (関連)](1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)

### 脅威分析・セキュリティ要件

- **CWE-502 / CWE-345（安全でないデシリアライズ／キャッシュ改ざん）**: `.ubc` の既存制限（`*ubc-max-depth* = 1024`, `*ubc-max-code-len* = 524288`）および `.ucng` のマジック／ABI／ISA バージョン／SHA-256 検証を厳格適用し、1 ビット改ざん・バージョン不一致時はフェイルクローズして安全に再コンパイルする。
- **CWE-22 / CWE-59 / CWE-377（キャッシュパス脱出／シンボリックリンク／TOCTOU）**: `PROTEUS_LIB_CACHE_DIR` の NUL・危険パスを拒否し、`O_NOFOLLOW` で開くこと・`O_CREAT|O_EXCL` 一時ファイル作成＋アトミック `rename` で書き込むことを必須とする。
- **CWE-200（ASLR 情報漏洩）**: `.ucng` 永続化前のリロケータブルスロットゼロ埋め不変条件（[Issue #1087](closed/1000-1499/1087-implement-persistent-relocatable-slab-cache-ucng.md)）を維持する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm)（ライブラリ単位 `.ucng` キャッシュキー算出・格納・検証読込・個別無効化）
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm)（L2225 `.ubc` コーデックのライブラリ単位保存／読込ラッパ・`PROTEUS_LIB_CACHE_DIR` 解決）
- [ ] [`src/vm/bytecode_vm.scm`](../../src/vm/bytecode_vm.scm)（ライブラリ `.ubc` ロード時の `vm-proto` 復元・実行統合）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（`%eval-load-dynamic-library` のキャッシュルックアップ／ミス時保存フック）
- [ ] [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)（`%cng-try-compile-external-library!` からの `.ucng` 自動参照・更新）
- [ ] [`mk/build.mk`](../../mk/build.mk), [`src/core/sbi.scm`](../../src/core/sbi.scm), [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm), [`src/driver/driver.scm`](../../src/driver/driver.scm)（`build/proteus_kernel_stdlib_gc.o`＋ライブラリ別 `.o`/`.sbi` 生成とトポロジカル `.init_array` 静的分割リンク、[Issue #1146](1146-implement-incremental-separate-compilation-for-user-r7rs-libraries.md) 統合）
- [ ] `tests/runtime/test_lib_cache_and_split_aot.scm`（新規：1 ライブラリ変更時の選択的無効化、改ざん `.ubc`/`.ucng` 拒否、CWE-22/59 検証、AOT 分割 `.o` リンク等価性テスト）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking`

1. **決定的ライブラリ単位キャッシュキー ＆ 安全な格納先管理**:
   - キャッシュキーを `SHA-256("proteus-lib-cache-v1" || abi-fingerprint || isa-version || lib-name || sld-bytes || normalized-included-source-bytes || transitive-imported-lib-cache-keys)` と定義する。
   - `http.sld` のみ変更した場合は `http` キャッシュだけが無効化され、非依存の `tcp` キャッシュが再利用されることを保証する。
   - 格納先（`PROTEUS_LIB_CACHE_DIR` / 既定キャッシュディレクトリ）へ CWE-22/59/377 ガードを適用する。
2. **VM / Tiered JIT 向け `.ubc` ライブラリキャッシュ統合**:
   - `%eval-load-dynamic-library` にキャッシュフックを追加し、`proteus-vm` および `proteus --mode=tiered` ではヒット時に `.sld` パース・コンパイルをスキップして `.ubc` から `vm-proto` を即時復元する。
3. **`proteus-cng` 向け `.ucng` ライブラリキャッシュ統合**:
   - `%cng-try-compile-external-library!` でライブラリ単位 `.ucng` を自動参照・更新し、`sys-mmap-file-ro`＋SHA-256 検証で高速ウォーム起動を実現する。
4. **AOT ライブラリ単位 `.o` / `.sbi` 分割リンク（`#1182` 連携）**:
   - [Issue #1182](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md) の `build/proteus_kernel_stdlib_gc.o` を最小ベースに、外部／拡張ライブラリごとの `.o` + `.sbi` を個別生成し、依存トポロジカル順（`.init_array`）で静的分割リンクする経路を実装する（[Issue #1146](1146-implement-incremental-separate-compilation-for-user-r7rs-libraries.md) 基盤と統合）。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 1 つの外部ライブラリ変更時、変更対象および依存上位ライブラリのキャッシュのみが無効化され、非依存ライブラリのキャッシュが再利用されること。
- [ ] 改ざん `.ubc` / `.ucng` や CWE-22/59 不正パス・シンボリックリンクがフェイルクローズで拒否され、ソース変更時に古いキャッシュが誤適用されないこと。
- [ ] ウォームキャッシュ時の `(import (proteus net http))` 起動時間がコールド初回起動より大幅に短縮され、前後数値が [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md) へ記録されること。
- [ ] `build/proteus_kernel_stdlib_gc.o`＋ライブラリ別 `.o` の AOT 静的分割リンク（`test_split_link` 拡張）が動作し、一括コンパイル版と同一実行結果になること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` が PASS すること。
