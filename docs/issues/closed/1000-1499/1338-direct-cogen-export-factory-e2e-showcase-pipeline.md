---
ID: 1338
種別: Feature
優先度: P1 (High)
カテゴリ: Workbench / Export / Showcase
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] 「Direct Cogen × 輸出工場」E2E ショーケース＆マルチターゲット出荷パイプライン（検証済み PEG / ルール DSL の一括製品輸出） (ID: 1338)

## 1. 概要 / Summary
高水準の価格・プロトコル検証ルール DSL を **Direct Cogen（[cogen.scm](../../../../src/workbench/cogen.scm) の部分評価特化アプローチ）** で特化し、**Self-SAST / Axiom オフライン証跡検証** を通したうえで、5 つの実運用ターゲット（`.so` + バインディング + CMake/`pkg-config`、Wasm32、Wasm Component Model/WIT、Safe Rust、Zero-`cgo` Pure Go）へ **1 コマンドで一括出荷・5 ホスト一致検証・性能/サイズ比較レポート生成** する E2E ショーケースパイプラインを整備した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [cogen.scm](../../../../src/workbench/cogen.scm)
  - [examples/factory_showcase/README.md](../../../../examples/factory_showcase/README.md)
  - [examples/export/README.md](../../../../examples/export/README.md)
  - [test_compiler.mk](../../../../mk/test_compiler.mk)
- 連携 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](./1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1333 (Safe Rust ソース輸出)](./1333-proof-carrying-safe-rust-source-export-backend.md)
  - [Issue #1334 (Pure Go ソース輸出)](./1334-zero-cgo-pure-go-source-export-backend.md)
  - [Issue #1336 (Wasm Component Model / WIT 輸出)](./1336-wasm-component-model-wit-export-target.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](./1337-export-layer-cross-backend-differential-oracle.md)

---

## 3. 実装内容 / Implementation Summary
- **Branch**: `feat/1338-direct-cogen-export-factory-showcase`（`src/` / `lib/` 無変更）
- **[pricing_rule_dsl.scm](../../../../examples/factory_showcase/pricing_rule_dsl.scm)**（新規）:
  - 宣言的価格ルールテーブル・特化前インタプリタ・静的ポリシーを畳み込む `specialize-pricing-policy`・8 ベクタ等価検証
- **[pricing_rules_export.scm](../../../../examples/factory_showcase/pricing_rules_export.scm)**（新規）:
  - 全 5 ターゲット共通の `(define-export ...)` モジュール（`eval-order-price`, `validate-header-checksum`, `echo-payload`）
- **[ship_factory.sh](../../../../examples/factory_showcase/ship_factory.sh)**（新規・`build/factory_showcase/` 完全隔離）:
  - Stage 1: Direct Cogen 特化前後等価検証（`8/8 vectors`）
  - Stage 2: 5 ターゲット一括輸出（`--self-sast --verify-proofs --emit-attestation`: `shared` + `--emit-bindings=python,rust,go,cpp` + `--emit-build-files=cmake,pkgconfig`、`wasm`、`wasm-component` + `.wit`、`rust-lib`、`go-lib`）
  - Stage 3: `bin/proteus verify-attestation` オフライン検証（`.so` / `.wasm` / `.component.wasm`、`sast.enabled=true` / `violations=0` / `proof_errors=0` / `forged_seals=0` / `imports=[]`）
  - Stage 4: 5 ホスト（C99 / Python 3 `ctypes` / Node.js Wasm32 / Rust `rustc` / Go `CGO_ENABLED=0`）E2E パリティ検証
- **[bench_factory.sh](../../../../benchmarks/export_factory/bench_factory.sh)**（新規）:
  - `100,000` 回 `eval-order-price` のレイテンシ・スループット・成果物サイズを比較し、絶対パスを含まない `build/factory_showcase/BENCHMARK_REPORT.md` を生成
- **[examples/factory_showcase/README.md](../../../../examples/factory_showcase/README.md)**（新規）・**[examples/export/README.md](../../../../examples/export/README.md)**・**[test_compiler.mk](../../../../mk/test_compiler.mk)**（`test_factory_showcase`）

---

## 4. 検証・実測ベンチマーク結果 / Verification & Benchmark Results
- `make test_factory_showcase`: **PASS**
  - Stage 1: `PASS: Direct Cogen specialization equivalence verified (8/8 vectors match unspecialized DSL interpreter)`
  - Stage 2: All 5 target bundles + bindings + CMake/`pkg-config` emitted under `build/factory_showcase`
  - Stage 3:
    - `PASS: attestation verified (elf64, sha256=ecc602a376b2b3a47bd7542530fea09492c995979e8ff7ac80e9bb031e58b49f, exports=3)`
    - `PASS: attestation verified (wasm32, sha256=6e0fb5b7511e2a36e0e438b08d30b1e0feb530ab771d2f1fc521a678534c2591, exports=3, imports=0)`
    - `PASS: attestation verified (wasm32-component, sha256=b72fb6b0452e04d2187e8638bbfb0cb6a5a1b046a02894a6d8e7676c651af9d2, exports=3, imports=0)`
  - Stage 4: C99 / Python 3 `ctypes` / Node.js Wasm32 / Rust `no_std` / Go `CGO_ENABLED=0` (`ok proteus/pricing 0.002s`) 全 5 ホスト一致 PASS
- `bash benchmarks/export_factory/bench_factory.sh`（`100,000` evals・絶対パス漏洩ゼロ確認済み）:

| Target / Host | Time | Throughput | Artifact Size |
| :--- | ---: | ---: | ---: |
| Unspecialized DSL (`bin/proteus-vm`) | 102.00 ms | 980,392 eval/s | — |
| Pure Python 3 Reference | 29.24 ms | 3,419,972 eval/s | — |
| Python 3 `ctypes` → `.so` | 316.66 ms | 315,796 eval/s | 280,064 B |
| C99 Native → `.so` (`-O2`) | 201.78 ms | 495,589 eval/s | 280,064 B |
| Wasm32 → Node.js (0 imports) | 44.61 ms | 2,241,649 eval/s | 8,284 B |
| Wasm Component (`.component.wasm` + `.wit`) | 44.61 ms | 2,241,649 eval/s | 8,741 B + 431 B |
| Safe Rust (`rust-lib`, `-O`) | 0.39 ms | 256,410,256 eval/s | 7,756 B (source) |
| Zero-`cgo` Pure Go (`go-lib`, `CGO_ENABLED=0`) | 0.33 ms | 303,030,303 eval/s | 2,521 B (source) |

  > 所見: 特化前 DSL インタプリタ比で `rust-lib` は約 **261×**、`go-lib` は約 **309×** 高速。Wasm32 バイナリは `8,284 B`（`.so` 比 33.8× 小型）。一方 `.so` 経路は細粒度呼出し時のコンテキスト／Fuel 境界オーバーヘッドが大きく、今後の最適化余地として可視化された。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `make test_factory_showcase`（`examples/factory_showcase/ship_factory.sh`）の 1 コマンドで、Direct Cogen 特化前後等価確認・5 ターゲット一括輸出・オフライン証跡検証・5 ホスト（C99 / Python / Node.js / Rust / Go）E2E パリティがすべてエラーなく完走する
- [x] `.so` / `.wasm` / `.component.wasm` すべてで Self-SAST 違反 0 件・Proof エラー 0 件・改竄シール 0 件・Wasm 0 host imports の証跡検証（`verify-attestation`）が PASS する
- [x] `bash benchmarks/export_factory/bench_factory.sh` が再現可能に完走し、`build/factory_showcase/BENCHMARK_REPORT.md` に特化前後・ホスト言語比較・バイナリサイズの Markdown 表が絶対パス漏洩なしで出力される
- [x] 全成果物が `build/factory_showcase/` に隔離され、リポジトリルートやソースツリーを汚染しない
- [x] [examples/factory_showcase/README.md](../../../../examples/factory_showcase/README.md) と [examples/export/README.md](../../../../examples/export/README.md) のリンクを含め、`bash .githooks/pre-commit`（`verify_zero_gauche`・`lint_sexpr`・`verify_md_links` 含む）がすべて PASS する
