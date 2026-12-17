---
ID: 1151
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 段階 4: カーネル層 ABI バージョニング・宣言的 JIT 昇格契約（intrinsic 方式）および残余外部ライブラリの段階的分離 (ID: 1151)

## 1. 概要 / Summary

[Issue #1149](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)（段階 2b）および [Issue #1150](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)（段階 3）で確立した外部 `.sld`＋キャッシュ基盤を処理系全体へ拡張するため、以下を実施する：
1. **カーネル層 vs ライブラリ層の厳格な境界策定**: コンパイラ本体およびブートストラップ（`stage2 == stage3`）が依存する最小カーネル層（`list`, `string`, `char`, `bignum`, `gc`, `continuation`, `exception`, `port`, `reader`, `eval`, `posix` 等）と、外部ライブラリ層（`json`, `regex`, `format`, `sort`, `socket`, `posix_srfi170`, `bytestring`, `time_srfi19`, `random`, `green_thread`, `proteus/workbench/*`, その他 `PROTEUS_LARGE_LIBS`）の依存 DAG を確立する。
2. **バージョン付きカーネルプリミティブ ABI**: カーネル層がライブラリ層へ提供するプリミティブ（`sys-*` や `%*`）の仕様とバージョン定数（`*proteus-kernel-abi-version*`）を定義し、非互換な外部ライブラリ読み込みをロード時に明確なエラーで拒否する。
3. **宣言的 JIT 昇格契約（HotSpot intrinsic 方式）**: 現在 [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm)（`*vm-tier1-alloc-prims*`）や [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)（`%cng-tier1-safe-host-extern?` / `*cng-tier1-unsafe-host-externs*`）で「バイナリ埋め込み済みか」に依存してハードコードされている Tier-1 昇格許可・不安全隔離判定を、ライブラリ（`.sld`）側の明示的宣言＋検証ゲートへ移行し、外部化後も安全に JIT 昇格性能を引き出せるようにする。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1124: Tier-1 JIT 昇格拡大 (Closed)](closed/1000-1499/1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (前提)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ 分割 `.o` リンク (前提)](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `src/core/` または `lib/core/kernel_abi.scm`（カーネル公開プリミティブ表と `*proteus-kernel-abi-version*` 定義・検証）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)（`.sld` の ABI バージョン要求検証と非互換エラー拒否、および `PROTEUS_LARGE_LIBS` ハードコード `cond` 段階的縮小）
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm), [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm), [`src/driver/jit.scm`](../../src/driver/jit.scm)（宣言的 Tier-1 昇格属性・安全／不安全外部手続契約の検証統合）
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm), [`src/driver/proteus_workbench_libs.scm`](../../src/driver/proteus_workbench_libs.scm), [`mk/sources.mk`](../../mk/sources.mk), [`mk/build.mk`](../../mk/build.mk)（残余非カーネルライブラリの外部 `.sld` 化と依存検証スクリプト追加）
- [ ] `docs/specifications/` / `tests/compiler/`（カーネル層依存禁止検査・ABI 不一致拒否・宣言的 intrinsic 昇格セキュリティ検証）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling`

1. **依存 DAG 静的監査ゲートの導入**:
   - コンパイラ本体およびカーネル層が外部ライブラリ層を誤って参照していないことを自動検証するターゲット（例: `make verify_kernel_boundary`）を Makefile に追加し、3 段階ブートストラップ（`./bootstrap.sh`）を恒久的に保護する。
2. **バージョン付きカーネル ABI コントラクト**:
   - カーネル公開 `sys-*` / `%*` プリミティブ一覧とバージョンを単一ソースで定義し、`.sld` の拡張宣言（例: `(cond-expand ...)` / `(proteus-abi ...)`）または生成メタデータとの互換性をロード時に検査する。非互換なら不明瞭な未定義エラーではなく、要求バージョンと処理系バージョンを明示したエラーでフェイルクローズする。
3. **宣言的 JIT 昇格契約（セキュリティフェイルクローズ維持）**:
   - 外部ライブラリ手続きに対して、`pure` / `host-gc-safe` / `unsafe-io-or-continuation` 等の昇格属性宣言を受理する機構を設計し、カーネル公開プリミティブ以外の低水準操作や `call/cc`・ブロッキング I/O・ファイバ切替が宣言詐称によって Tier-1 スラブへ誤混入しない静的／SAST 検査を組み込む。
4. **残余外部ライブラリの段階的移行**:
   - [`mk/sources.mk`](../../mk/sources.mk) の `PROTEUS_WORKBENCH_LIBS`・`PROTEUS_LARGE_LIBS`・非必須 SRFI 群を段階 1–3 の仕組みで外部化し、`PROTEUS_STATIC_EMBED=1` 静的埋め込みオプションも維持する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] カーネル層最小ファイル集合と外部ライブラリ層の境界が明文化され、`make verify_kernel_boundary`（カーネル層がライブラリ層へ非依存）と `./bootstrap.sh`（`stage2 == stage3`）が PASS すること。
- [ ] カーネル ABI バージョン不一致の外部ライブラリがロード時に明示的エラーで拒否される検証テストが PASS すること。
- [ ] 宣言的 JIT 昇格契約により、外部化されたライブラリ（SRFI / Workbench / Net 等）でも安全な手続きの Tier-1 昇格が効き、危険手続きはフェイルクローズ隔離されることが検証テストおよびベンチマークで確認されること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて PASS すること。
