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

## クロス OS 共有ライブラリ (`.so` / `.dylib` / `.dll`) とビルド定義自動出力 (Issue #1326)

`--target=shared` は `--target-os=linux|macos|windows`（未指定時は出力拡張子 `.so` / `.dylib` / `.dll` から自動推定）と `--emit-build-files=cmake,pkgconfig` に対応します。

```bash
# Linux (.so + libdiscount.so.0 SONAME シンボリックリンク + libdiscount.map + CMake / pkg-config)
./bin/proteus export --target=shared --target-os=linux --emit-build-files=cmake,pkgconfig \
  --module-name discount -o build/libdiscount.so examples/export/discount_rules.scm

# macOS (.dylib: -dynamiclib -install_name @rpath/libdiscount.dylib)
./bin/proteus export --target=shared --target-os=macos --emit-build-files=cmake,pkgconfig \
  --module-name discount -o build/libdiscount.dylib examples/export/discount_rules.scm

# Windows (.dll + .dll.a インポートライブラリ + .def + PROTEUS_BUILD_DLL による dllexport/dllimport 切替)
PROTEUS_CC_HOST=/usr/bin/x86_64-w64-mingw32-gcc \
  ./bin/proteus export --target=shared --target-os=windows --emit-build-files=cmake,pkgconfig \
  --module-name discount -o build/libdiscount.dll examples/export/discount_rules.scm

# パッケージング E2E 検証
make test_shared_lib_packaging
```

## 多言語型付きバインディング自動生成 (`--emit-bindings=python,rust,go,cpp`, Issue #1327)

`export_abi.scm` SSOT から Python (`ctypes` + `.pyi` + `pyproject.toml`)・Rust (`-sys` + 安全 RAII クレート)・Go (`cgo`)・C++20 (move-only ヘッダオンリー `.hpp`) を一括生成できます。

```bash
./bin/proteus export --target=shared --target-os=linux \
  --module-name discount \
  --emit-bindings=python,rust,go,cpp \
  --bindings-dir=build/bindings \
  -o build/libdiscount.so examples/export/discount_rules.scm

# 4 言語 E2E 検証
make test_export_bindings_e2e
```

## Proof-Carrying ABI 証跡マニフェスト (`--emit-attestation`, Issue #1328)

`--self-sast --verify-proofs --emit-attestation` を指定すると、決定論的 RFC 8259 JSON 形式の `<mod>.proteus-attestation.json`（SHA-256・公開 ABI・隔離情報・SAST 監査・10 スロット PCO 統計）を同時出力します（SAST 無効/違反・`proof_errors > 0`・`PROOF-CWE-807` 偽造封印は Fail-Closed 拒否）。

```bash
./bin/proteus export --target=shared --target-os=linux \
  --self-sast --verify-proofs --emit-attestation \
  --module-name discount -o build/libdiscount.so examples/export/discount_rules.scm

# オフライン検証（外部ツール不要: SHA-256 / ポリシー / ELF64・Wasm32 公開シンボル & インポート照合）
./bin/proteus verify-attestation build/libdiscount.so build/discount.proteus-attestation.json

# E2E 検証
make test_export_attestation
```

- **CMake 利用例**: 生成された `ProteusDiscountConfig.cmake` は `${CMAKE_CURRENT_LIST_DIR}` ベースで再配置可能です（`find_package(ProteusDiscount REQUIRED CONFIG)` → `target_link_libraries(app PRIVATE Proteus::discount)`）。Windows では `IMPORTED_IMPLIB`、Linux では `IMPORTED_SONAME` が自動設定されます。
- **`pkg-config` 利用例**: `PKG_CONFIG_PATH=build pkg-config --cflags --libs discount`（`prefix=${pcfiledir}` で再配置可能）。
- **Windows `PROTEUS_API`**: DLL ビルド時のみ `-DPROTEUS_BUILD_DLL` が自動付与され `__declspec(dllexport)` となり、利用者側ヘッダ参照時は `__declspec(dllimport)` に切り替わります。

- [discount_rules.scm](discount_rules.scm): `(define-export ...)` サンプル（`i64`, `bytes-slice`, `bytes-out`, `status-i32`）
- [python/test_ffi.py](python/test_ffi.py): Python `ctypes` + `ThreadPoolExecutor`
- [go/main.go](go/main.go): Go `cgo` + `sync.WaitGroup`
- [rust/main.rs](rust/main.rs): Rust `extern "C"` + `std::thread`
- [wasm/](wasm/): WebAssembly (Wasm32) ブラウザ対話デモ `index.html`・`test_wasm.mjs`・`test_wasi.mjs`（`--target=wasm-via-c`, Issue #1140）
- [factory_showcase/](../factory_showcase/README.md): Direct Cogen × 輸出工場 1 コマンド E2E ショーケース＆マルチターゲット出荷パイプライン（Issue #1338）
- 設計仕様: [DSN-33-14](../../docs/designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
