---
ID: 1184
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] bin/proteus 統合インタプリタのモジュラー分割ビルド化 ＆ ライブラリ埋め込みプロファイル（minimal / standard / full）導入 (ID: 1184)

## 1. 概要 / Summary

現在 `bin/proteus`（24 MB）および `bin/proteus-vm`（8.4 MB）は、[`mk/build.mk`](../../mk/build.mk) で 50 本以上のライブラリ（約 35,685 行）およびコンパイラパス全体 `build/compiler_passes.scm`（108,148 行）を単一ファイルへ結合（`build/proteus_jit_combined.scm` 162,268 行・7.3 MB、`proteus_jit.o` 40 MB）してモノリシックに毎回再コンパイルしている。

コンパイラ本体側には既に 14 分割モジュラー並列ビルド（`MODULAR_COMPILER_OBJS`）が存在するにもかかわらず、インタプリタ側はその恩恵を受けられておらず、1 行の修正でも数万行〜16 万行の再コンパイルと巨大バイナリ生成が発生している。

本 Issue では、`#1147`〜`#1151` のライブラリ外部化基盤と連携して、(1) `bin/proteus` / `bin/proteus-vm` のモジュラー分割ビルド化（`.sbi`＋複数 `.o` 並列コンパイル＆静的リンク）、(2) ビルド時プロファイル `PROTEUS_LIB_PROFILE=minimal|standard|full`（既定は最小カーネルのみ、単一バイナリ配布向けに `standard`/`full` や `PROTEUS_STATIC_EMBED=1` を選択可能）、(3) 必要に応じたコンパイラ機能モジュール（Axiom 証明器・マルチターゲットバックエンド等）の最小ブートストラップ構成オプションを整備する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-12: 階層型パス ＆ 分割コンパイル基盤](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1148: 段階 2a 探索パス・frozen-modules・`PROTEUS_STATIC_EMBED` 切替基盤 (前提)](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1151: 段階 4 カーネル ABI バージョニング ＆ 残余ライブラリ外部化 (前提)](1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (関連)](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [sources.mk](../../mk/sources.mk)（プロファイル別ライブラリリストとインタプリタモジュール群定義）
- [ ] [build.mk](../../mk/build.mk)（`bin/proteus` / `bin/proteus-vm` の分割 `.o` ビルドターゲットと `PROTEUS_LIB_PROFILE` 分岐）
- [ ] [module_header.scm](../../src/core/module_header.scm) およびインタプリタ向け `.sbi` ヘッダ（新規または拡張）
- [ ] [jit.scm](../../src/driver/jit.scm), [vm_main.scm](../../src/driver/vm_main.scm), [compile_and_go.scm](../../src/driver/compile_and_go.scm)（モジュラーリンク対応：`proteus_host_export_table` / extern シンボル整合）
- [ ] `tests/compiler/` / `tests/runtime/`（`minimal` / `full` プロファイル別ビルド＆全 5 実行モード（`tiered`, `cng`, `vm`, `trace`, `eval`）スモーク検証）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1184-modularize-proteus-interpreter-build-and-add-lib-profiles`

1. （`polish-issue` にて GC 有効モジュラー `.o` と `proteus_host_export_table`・CNG スラブ呼出しの ABI 整合、および `PROTEUS_LIB_PROFILE` 境界仕様を詳細化する）
2. `build/proteus_jit_combined.scm` のコンパイラパス部・VM/CNG 部・カーネル stdlib 部を分割 `.o` 化し、`make -j4 jit vm` で並列＆増分ビルドが効くようにする。
3. `PROTEUS_LIB_PROFILE=minimal|standard|full` を導入し、`minimal` 既定ビルドでのバイナリサイズ・ビルド時間短縮と外部 `.sld` ロード時の全テスト互換を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `bin/proteus` および `bin/proteus-vm` がモジュラー分割ビルド（増分再ビルド対応）で生成でき、ビルド時間および `minimal` プロファイルのバイナリサイズが変更前（24 MB / 8.4 MB）から大幅に削減されること。
- [ ] `PROTEUS_LIB_PROFILE=minimal` および `full`（`PROTEUS_STATIC_EMBED=1`）の双方で `make test_r7rs_jit_cng`（`923/923×4`）および `make test_fast` が PASS すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `bash .githooks/pre-commit` が PASS すること。
