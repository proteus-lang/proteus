# Direct Cogen × Export Factory Showcase (`examples/factory_showcase/`)

高水準の価格・プロトコル検証ルール DSL を **Direct Cogen（部分評価特化）** で特化し、**Self-SAST / Axiom 証跡検証** を通したうえで、5 つの実運用ターゲット（`.so` + バインディング + CMake/`pkg-config`、Wasm32、Wasm Component Model/WIT、Safe Rust、Zero-`cgo` Pure Go）へ 1 コマンドで一括出荷する E2E ショーケースです（Issue #1338）。

## クイックスタート（1 コマンド）

```bash
# 全工程実行（Stage 1 特化等価 → Stage 2 5ターゲット輸出 → Stage 3 オフライン証跡検証 → Stage 4 5ホスト一致検証）
make test_factory_showcase

# またはスクリプト直接実行
bash examples/factory_showcase/ship_factory.sh

# 性能・バイナリサイズ比較ベンチマーク生成（build/factory_showcase/BENCHMARK_REPORT.md）
bash benchmarks/export_factory/bench_factory.sh
```

## パイプライン構成

1. **Stage 1 — Direct Cogen 特化検証**
   - [pricing_rule_dsl.scm](pricing_rule_dsl.scm) で宣言的ルールテーブルを畳み込み、特化前インタプリタとの全テストベクタ一致を検証します。
2. **Stage 2 — マルチターゲット一括輸出**（全成果物は `build/factory_showcase/` 配下に隔離）
   - [pricing_rules_export.scm](pricing_rules_export.scm) を `--self-sast --verify-proofs --emit-attestation` 付きで以下へ輸出します：
     - `shared/libpricing.so` + `.h` + CMake / `pkg-config` + `--emit-bindings=python,rust,go,cpp`
     - `wasm/pricing.wasm`（0 imports）
     - `component/pricing.component.wasm` + `pricing.wit`（`--wit-package proteus:pricing@0.1.0`）
     - `rust/crate/`（`#![forbid(unsafe_code)]`, `#![no_std]`）
     - `go/pkg/`（Zero-`cgo`, stdlib-only）
3. **Stage 3 — オフライン証跡検証**
   - `bin/proteus verify-attestation` で `.so` / `.wasm` / `.component.wasm` の SHA-256・SAST 違反 0 件・Proof エラー 0 件・改竄シール 0 件・Wasm 0 host imports を確認します。
4. **Stage 4 — 5 ホスト E2E パリティ**
   - C99 (`gcc`)・Python 3 (`ctypes`)・Node.js (`WebAssembly`)・Rust (`rustc`)・Go (`CGO_ENABLED=0 go test`) から同一ベクタを実行し、完全一致を検証します。

## 関連資料

- [examples/export/README.md](../export/README.md): 個別エクスポートテンプレート
- [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../docs/designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- [cogen.scm](../../src/workbench/cogen.scm): Direct Cogen 部分評価基盤
- [bench_factory.sh](../../benchmarks/export_factory/bench_factory.sh): 再現可能ベンチマークハーネス
