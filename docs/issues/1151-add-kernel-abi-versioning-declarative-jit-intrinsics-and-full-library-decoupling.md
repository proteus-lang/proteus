---
ID: 1151
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 段階 4: カーネル層 ABI バージョニング・宣言的 JIT 昇格契約（intrinsic 方式）および残余外部ライブラリの段階的分離 (ID: 1151)

## 1. 概要 / Summary

完了済みの [Issue #1182](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)（コンパイラ向け最小カーネル `PROTEUS_KERNEL_LIBS` 16 ファイル分離 ＆ `make verify_compiler_kernel_boundary`）および [Issue #1147](1147-unify-builtin-library-registry-ssot-from-sld.md)〜[Issue #1150](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md) で確立した外部 `.sld`＋キャッシュ基盤を処理系全体へ拡張するため、以下を実施する：
1. **カーネル層 vs ライブラリ層の厳格な境界監査の拡張**: `#1182` のコンパイラ境界をインタプリタ／ランタイムカーネル全体へ拡張し、`make verify_kernel_boundary` で非巡回 DAG（カーネル層 → 外部ライブラリ層参照 0 件）を恒久保証する。
2. **バージョン付きカーネルプリミティブ ABI**: カーネル層がライブラリ層へ提供するプリミティブ（`sys-*`, `%*`）とバージョン定数（`*proteus-kernel-abi-version*`）を `lib/core/kernel_abi.scm` に単一定義し、非互換な外部ライブラリ読み込みをロード時に明示エラーで拒否する。
3. **宣言的 JIT 昇格契約（静的検証付き HotSpot intrinsic 方式）**: 現在 [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm#L608)（`*vm-tier1-alloc-prims*`）および [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm#L1381-L1410)（`*cng-tier1-unsafe-host-externs*` / `%cng-tier1-safe-host-extern?`）でハードコードされている昇格許可・隔離判定を、`.sld` 側の宣言＋静的呼び出しグラフ検証ゲートへ移行する。
4. **残余外部ライブラリの段階的分離**: `PROTEUS_WORKBENCH_LIBS` および `PROTEUS_LARGE_LIBS`（計約 3.5 万行規模）を段階的に外部 `.sld` 化し、バイナリ肥大化とビルド時間を解消する。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1124: Tier-1 JIT 昇格拡大 (Closed)](closed/1000-1499/1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (前提)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ 分割 `.o` リンク (前提)](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [Issue #1184: `bin/proteus` モジュラー分割ビルド化 ＆ プロファイル導入 (関連)](1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)

### 脅威分析・セキュリティ要件

- **偽装 JIT 昇格ヒント（メモリ破壊・燃料迂回リスク）**: 外部 `.sld` が `(proteus-jit-hints (safe foo))` と宣言しても無条件に信頼してはならない。静的呼び出しグラフ／SAST 検証により、`foo` が推移的にカーネルの `pure` / `alloc-gc-safe` プリミティブおよび検証済み安全手続のみを呼ぶこと（`sys-accept`, `call/cc`, `eval`, `green-wait-*`, `process-fork` 等の `unsafe-io-or-control` 呼び出しが 0 件）を証明できなければ、ヒントを拒否して `unsafe` にフェイルクローズ降格する。
- **ABI バージョン不一致（未定義動作・クラッシュ）**: `.sld` の `(proteus-abi <min> [<max>])` がホストの `*proteus-kernel-abi-version*` と非互換な場合、曖昧な未定義シンボルエラーではなく、ライブラリ名・要求範囲・ホストバージョンを明示した構造化エラーでロード時にフェイルクローズ拒否する。
- **カーネル境界ドリフト**: `make verify_kernel_boundary`（`#1182` の `make verify_compiler_kernel_boundary` を拡張）で、カーネル層から Layer 1 / Large / Net / Workbench への逆依存を CI で自動遮断する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/kernel_abi.scm`（新規：`*proteus-kernel-abi-version*` ＆ カーネル公開プリミティブ分類表 `pure` / `alloc-gc-safe` / `unsafe-io-or-control` の SSOT）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（`.sld` の `(proteus-abi ...)` 検証、`(proteus-jit-hints ...)` パース、`%lookup-library-exports` ハードコード `cond` の段階的縮小）
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm)（L608 `*vm-tier1-alloc-prims*` と `kernel_abi.scm` 統合＋静的検証済み intrinsic 受理）
- [ ] [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)（L1381 `*cng-tier1-unsafe-host-externs*` / L1405 `%cng-tier1-safe-host-extern?` を宣言的契約＋静的検証ゲートへ移行）
- [ ] [`src/driver/jit.scm`](../../src/driver/jit.scm)（`proteus_host_export_table` から外部化済みライブラリの既定除外、`PROTEUS_STATIC_EMBED=1` 互換維持）
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm), [`src/driver/proteus_workbench_libs.scm`](../../src/driver/proteus_workbench_libs.scm)（外部化完了分の登録縮小／`PROTEUS_STATIC_EMBED=1` 生成移行）
- [ ] [`mk/sources.mk`](../../mk/sources.mk), [`mk/build.mk`](../../mk/build.mk), [`mk/test_compiler.mk`](../../mk/test_compiler.mk), [`Makefile`](../../Makefile)（`verify_kernel_boundary` ゲート追加、残余ライブラリの外部化切替）
- [ ] `tests/compiler/test_kernel_abi_and_jit_intrinsics.scm`（新規：ABI 不一致拒否、偽装 `safe` ヒントの静的拒否、`verify_kernel_boundary` 検証）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling`

1. **依存 DAG 静的監査ゲート `make verify_kernel_boundary` の導入**:
   - `#1182` の `make verify_compiler_kernel_boundary` を拡張し、カーネル層（コンパイラカーネル＋最小ランタイム／`eval`/VM/JIT 基盤）が外部ライブラリ層（Net / Workbench / Large）を一切参照していないことを自動検証する。
2. **バージョン付きカーネル ABI コントラクト (`lib/core/kernel_abi.scm`)**:
   - `*proteus-kernel-abi-version*` およびカーネル公開 `sys-*` / `%*` プリミティブ分類表を単一ソースで定義し、`.sld` の `(proteus-abi <min> [<max>])` 宣言をランタイム（`eval.scm`）・AOT（`010_library.scm`）双方で検証する。
3. **静的検証付き宣言的 JIT 昇格契約**:
   - `.sld` の `(proteus-jit-hints ...)` を受理しつつ、推移的呼び出しグラフ検証で `pure` / `alloc-gc-safe` 閉包を満たす手続きのみ Tier-1 昇格を許可し、違反や詐称は診断付きで `unsafe` にフェイルクローズ降格する。
4. **残余外部ライブラリの段階的移行（`PROTEUS_STATIC_EMBED=1` / `#1184` 両立）**:
   - 低リスク順に 3 バッチで外部化する：
     1. `PROTEUS_WORKBENCH_LIBS`（`stage`, `frame`, `workbench`）
     2. 純 Scheme 中心の `PROTEUS_LARGE_LIBS`（`json`, `regex`, `show*`, `homovector`, `flonum`, `text`, `flexvector`, `property*`, `shrink`）
     3. OS／並行性系の `PROTEUS_LARGE_LIBS`（`socket`, `posix_srfi170`, `process`, `bytestring`, `bytevector_r6rs`, `time_srfi19`, `random*`, `green_thread`）
   - 各バッチでバイナリサイズ・コールド／ウォーム起動時間・`923/923×4` 非退行を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] カーネル層最小ファイル集合と外部ライブラリ層の境界が明文化され、`make verify_kernel_boundary` および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること。
- [ ] カーネル ABI バージョン不一致の外部ライブラリがロード時に明示エラーで拒否されるテストが PASS すること。
- [ ] 偽装 `safe` ヒントを含むテスト `.sld` が静的検証ゲートで確実に拒否・降格され、正規の安全手続きは外部化後も Tier-1 昇格が効くことがテスト・ベンチマークで確認されること。
- [ ] 外部化前後の `bin/proteus`・`bin/proteus-vm` バイナリサイズおよび起動時間・主要ベンチマーク差分が [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md) へ記録されていること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて PASS すること。
