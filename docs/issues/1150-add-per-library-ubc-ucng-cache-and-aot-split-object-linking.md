---
ID: 1150
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 段階 3: 外部ライブラリ単位の .ubc / .ucng キャッシュによる起動高速化 ＆ AOT ライブラリ単位分割 .o リンク (ID: 1150)

## 1. 概要 / Summary

[Issue #1149](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)（段階 2b）で外部 `.sld` 化したライブラリ群（および今後外出しする SRFI・Workbench 群）では、プロセス起動ごとの `.sld` / `*_impl.scm` パース＆コンパイルによりコールド起動遅延が増加しうる。本 Issue（段階 3）では、既存の [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm) `.ubc` キャッシュ（[#1079](closed/1000-1499/1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)）および [`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm) リロケータブル `.ucng` キャッシュ（[#1087](closed/1000-1499/1087-implement-persistent-relocatable-slab-cache-ucng.md)）をライブラリ単位のオンディスクキャッシュへ拡張して起動時間を [Issue #1126](closed/1000-1499/1126-optimize-trace-eval-startup-latency-and-rss-on-import.md) 水準（数 ms 台）へ回復するとともに、AOT 向けに `test_split_link`（[`mk/build.mk`](../../mk/build.mk#L134)）と [Issue #1146](1146-implement-incremental-separate-compilation-for-user-r7rs-libraries.md) を統合してライブラリ単位の `.o` + `.sbi` 分割コンパイル・リンクを実現する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-11: 多言語フロントエンド ＆ `.sbi` キャッシュアーキテクチャ](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1079: `.ubc` バイトコードキャッシュ (Closed)](closed/1000-1499/1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)
  - [Issue #1087: `.ucng` リロケータブルスラブキャッシュ (Closed)](closed/1000-1499/1087-implement-persistent-relocatable-slab-cache-ucng.md)
  - [Issue #1126: `(import ...)` 起動レイテンシ削減 (Closed)](closed/1000-1499/1126-optimize-trace-eval-startup-latency-and-rss-on-import.md)
  - [Issue #1146: ユーザー R7RS `define-library` 分割コンパイル・増分ビルド (関連)](1146-implement-incremental-separate-compilation-for-user-r7rs-libraries.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (前提)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1151: 段階 4 カーネル ABI バージョニング ＆ 宣言的 JIT 昇格 (後続)](1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm)（ライブラリ単位 `.ucng` キャッシュキー：`SHA-256(処理系 ABI/ISA バージョン + .sld + include 先 + 依存ライブラリハッシュ)` と個別無効化）
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm), [`src/vm/bytecode_vm.scm`](../../src/vm/bytecode_vm.scm)（ライブラリ単位 `.ubc` 自動保存・検証読込と `PROTEUS_LIB_CACHE_DIR` 管理）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（`%eval-load-dynamic-library` からのキャッシュヒット時 `.ubc`/`.ucng` バイパスロードと改ざん／ハッシュ不一致時の安全リビルド）
- [ ] [`mk/build.mk`](../../mk/build.mk), [`src/core/sbi.scm`](../../src/core/sbi.scm), [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm), [`src/driver/driver.scm`](../../src/driver/driver.scm)（`test_split_link` 細分化：標準・外部ライブラリごとの `.o` + `.sbi` 生成と静的リンク、[Issue #1146](1146-implement-incremental-separate-compilation-for-user-r7rs-libraries.md) 統合）
- [ ] `tests/compiler/` / `tests/runtime/`（1 ライブラリ変更時の限定無効化、キャッシュ改ざん拒否、`CWE-22` パス検証、キャッシュ有無での起動時間比較）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking`

1. **ライブラリ単位キャッシュキー設計と安全検証**:
   - キャッシュキーを `SHA-256(proteus ABI/ISA version || kernel primitives hash || .sld bytes || normalized included source bytes || transitive imported library cache keys)` とし、`http.sld` のみ変更した場合は `http` キャッシュだけが無効化され `tcp` キャッシュは再利用されるようにする。
   - キャッシュ格納先解決（`PROTEUS_LIB_CACHE_DIR` / デフォルトキャッシュディレクトリ）に CWE-22 パストラバーサル防止、および読込時のマジック／ISA バージョン／SHA-256 改ざん拒否を適用する。
2. **起動時間補償（ウォームキャッシュロード）**:
   - `--mode=tiered` / `proteus-vm` は `.ubc`、`-cng` 系は `.ucng`（#1087）をライブラリロード時に自動参照・更新し、`import` を伴う起動時間をキャッシュなし比較で計測・回復させる。
3. **AOT ライブラリ単位 `.o` / `.sbi` 分割リンク**:
   - `proteus_stdlib.o` 単一オブジェクト一括から段階的に外部ライブラリの `.o` + `.sbi` を個別生成・依存解決してリンクする経路を実装する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 外部ライブラリ変更時、変更されたライブラリ（およびそれに依存する上位ライブラリのみ）のキャッシュが無効化され、非依存ライブラリのキャッシュは維持されること。
- [ ] 改ざん `.ubc` / `.ucng` や CWE-22 不正パスがフェイルクローズで拒否され、ソース変更時に古いキャッシュが誤適用されないこと。
- [ ] キャッシュヒット時の `(import (proteus net http))` 起動時間がキャッシュなし初回起動より大幅に短縮され、前後数値が [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md) へ記録されること。
- [ ] AOT 向けライブラリ別 `.o` 生成＆静的分割リンク（`test_split_link` 拡張）が動作し、一括コンパイルと同一結果となること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` が PASS すること。
