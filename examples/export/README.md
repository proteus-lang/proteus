# C ABI Library Export Templates (`examples/export/`)

`(define-export ...)` 宣言を付けた Scheme / DSL ソースを `--target=c-lib`（依存ゼロ `.c` + `.h`）または `--target=shared`（`-fPIC -shared -fvisibility=hidden .so`）として輸出し、Python / Go / Rust からロックフリー・ホスト非干渉で呼び出すテンプレート集です。

```bash
# 1. C99 ライブラリ (.c + .h) 出力
./bin/proteus export --target=c-lib --module-name discount \
  -o build/libdiscount examples/export/discount_rules.scm

# 2. ネイティブ共有ライブラリ (.so + .h) 出力
./bin/proteus export --target=shared --module-name discount \
  -o build/libdiscount.so examples/export/discount_rules.scm

# 3. 3 言語 FFI E2E 自動検証
make test_c_lib_ffi_e2e
```

- [discount_rules.scm](discount_rules.scm): `(define-export ...)` サンプル（`i64`, `bytes-slice`, `bytes-out`, `status-i32`）
- [python/test_ffi.py](python/test_ffi.py): Python `ctypes` + `ThreadPoolExecutor`
- [go/main.go](go/main.go): Go `cgo` + `sync.WaitGroup`
- [rust/main.rs](rust/main.rs): Rust `extern "C"` + `std::thread`
- [wasm/](wasm/): WebAssembly (Wasm32) ブラウザ対話デモ `index.html`・`test_wasm.mjs`・`test_wasi.mjs`（`--target=wasm-via-c`, Issue #1140）
- 設計仕様: [DSN-33-14](../../docs/designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
