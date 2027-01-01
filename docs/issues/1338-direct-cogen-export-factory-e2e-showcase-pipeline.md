---
ID: 1338
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 「Direct Cogen × 輸出工場」E2E ショーケース＆マルチターゲット出荷パイプライン（検証済み PEG / ルール DSL の一括製品輸出） (ID: 1338)

## 1. 概要 / Summary
Proteus の本質的差別化は単なる言語処理系ではなく、**「高水準 DSL / PEG 文法を Direct Cogen（[cogen.scm](../../src/workbench/cogen.scm)）で部分評価特化し、Self-SAST・Axiom 検証を通したうえで、既存チームがそのまま導入できる `.so` / Python / Go / Rust / Wasm 成果物へ一括輸出する工場」** である点にある。

しかし現状は Direct Cogen・PEG・SAST/Axiom・Export テンプレートが個別のテスト／サンプルとして点在しており、これらを一気通貫で体験・ベンチマークできる代表的な製品出荷デモが存在しない。

本 Issue では、実用ドメイン（例：検証済みプロトコル／設定パーサ PEG または高速価格・リスク評価 DSL）を題材に、`proteus cogen` → Self-SAST & Axiom PCO 検証 → `proteus export`（`.so` + バインディング + Wasm + 証跡マニフェスト、さらに将来 `rust-lib`/`go-lib`）を **1 コマンドで完走し、ホスト言語純粋実装との性能・バイナリサイズ比較を自動レポートする E2E ショーケースパイプライン** を整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [cogen.scm](../../src/workbench/cogen.scm)
  - [examples/export/README.md](../../examples/export/README.md)
- 連携 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](./closed/1000-1499/1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./closed/1000-1499/1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./closed/1000-1499/1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](./closed/1000-1499/1337-export-layer-cross-backend-differential-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `examples/factory_showcase/`（新規：PEG / ルール DSL ソース・1 コマンド出荷スクリプト・README・ホスト言語利用例）
- [ ] [examples/export/README.md](../../examples/export/README.md)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] `benchmarks/export_factory/`（新規：特化前後および Python/Go/Rust ホスト実装との性能・サイズ比較ハーネス）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1338-direct-cogen-export-factory-showcase`

> （`polish-issue` フェーズで詳細化予定）

1. Direct Cogen による部分評価の効果が顕著に出る実用題材（検証済み PEG ログ/プロトコルパーサ＋業務ルール評価器）を `examples/factory_showcase/` に構築する。
2. 1 コマンドで「Direct Cogen 特化 → Self-SAST（ReDoS / 境界ルール含む）＋ Axiom PCO 検証 → `.so` / CMake / 型付きバインディング / Wasm / 検証マニフェスト一括生成 → 差分一致テスト」を実行する出荷パイプラインを実装する。
3. 再現可能なベンチマーク比較スクリプト（ネイティブ `.so` vs Python 純粋実装 vs Wasm vs 特化前インタプリタ）を整備し、ドキュメントへ測定手順と結果を記載する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 単一コマンドで Direct Cogen 特化から検証・マルチターゲット輸出・各ホスト言語 E2E 実行までエラーなく完走すること
- [ ] Self-SAST 違反 0 件および Axiom 証跡マニフェスト検証 PASS が自動確認されること
- [ ] Direct Cogen 特化およびネイティブ輸出による高速化・出力 DCE によるサイズ削減が再現可能なベンチマークで示されること
- [ ] `make verify_md_links`、`make verify_zero_gauche`、`make lint_sexpr` がすべて PASS すること
