# WebAssembly (Wasm32 / Browser & WASI) Export (`examples/export/wasm/`)

`(define-export ...)` 宣言を付けた Scheme / DSL ソースを `--target=wasm-via-c` で外部 `libc` / `env` インポートゼロのスタンドアロン `.wasm` へ輸出し、ブラウザおよび WASI ランタイムで実行するテンプレート集です。

```bash
# 1. Wasm32 モジュール (.wasm + .h) を生成
./bin/proteus export --target=wasm-via-c --module-name discount \
  -o examples/export/wasm/libdiscount.wasm examples/export/discount_rules.scm

# 2. ブラウザで開く（ローカル HTTP サーバ）
python3 -m http.server 8000 -d examples/export/wasm
# -> http://localhost:8000/index.html

# 3. Node.js ブラウザ標準 WebAssembly API / WASI 検証
node examples/export/wasm/test_wasm.mjs examples/export/wasm/libdiscount.wasm
node examples/export/wasm/test_wasi.mjs examples/export/wasm/libdiscount.wasm

# 4. Makefile E2E 検証
make test_wasm_via_c_e2e
```

- [index.html](index.html): 依存ゼロのブラウザ対話デモ（`WebAssembly.compile` / `instantiate`）
- [test_wasm.mjs](test_wasm.mjs): ブラウザ互換 WebAssembly API E2E（0 インポート・スカラー・`bytes-slice`・`bytes-out`・境界エラー検証）
- [test_wasi.mjs](test_wasi.mjs): Node.js `node:wasi` preview1 ホスト実行検証
- 設計仕様: [DSN-33-14 §4.1](../../../docs/designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#41-phase-1-zero-dep-c99-経由輸出targetwasm-via-c)
