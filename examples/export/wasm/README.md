# WebAssembly (Wasm32 / Browser & WASI) Export (`examples/export/wasm/`)

`(define-export ...)` 宣言を付けた Scheme / DSL ソースを外部 `libc` / `env` インポートゼロのスタンドアロン `.wasm` へ輸出し、ブラウザおよび WASI ランタイムで実行するテンプレート集です。以下の 2 経路をサポートします。

- `--target=wasm`（または `--target=wasm32`, Issue #1141）: 外部ツールチェーン完全不要（`clang` / `wasm-ld` 不要）の純粋 Scheme LIR 直接出力ネイティブ Wasm32 バックエンド（0-import 固定）。
- `--target=wasm-js`（または `--target=wasm32-js`, Issue #1188）: 標準入出力・単調クロック・仮想 I/O を `env.*` ホスト関数へ抽象化するターゲット（`--emit-wat <path>` / `-o <path>.wat` による純粋 Scheme WAT プレビュー出力対応）。
- `--target=wasm-via-c`（Issue #1140）: Zero-dep C99 バックエンド＋純粋 Scheme Wasm リンカ経由の互換経路。

```bash
# 1a. ネイティブ Wasm32 バックエンドで .wasm + .h を生成（外部ツールチェーン不要）
./bin/proteus export --target=wasm --module-name discount \
  -o examples/export/wasm/libdiscount.wasm examples/export/discount_rules.scm

# 1b. ホスト抽象化ターゲット (--target=wasm-js) と WAT プレビューを同時生成
./bin/proteus build --target=wasm-js \
  -o examples/export/wasm/app.wasm --emit-wat examples/export/wasm/app.wat app.scm

# 1c. WAT テキストプレビューのみ生成（外部ツール不要）
./bin/proteus build -o examples/export/wasm/app.wat -e '(+ 1 1)'

# 1d. Zero-dep C99 経由で .wasm + .h を生成
./bin/proteus export --target=wasm-via-c --module-name discount \
  -o examples/export/wasm/libdiscount.wasm examples/export/discount_rules.scm

# 2. ブラウザで開く（ローカル HTTP サーバ）
python3 -m http.server 8000 -d examples/export/wasm
# -> http://localhost:8000/index.html

# 3. Node.js ブラウザ標準 WebAssembly API / WASI 検証
node examples/export/wasm/test_wasm.mjs examples/export/wasm/libdiscount.wasm
node examples/export/wasm/test_wasi.mjs examples/export/wasm/libdiscount.wasm
node examples/export/wasm/test_wasm_js.mjs host-bounds examples/export/wasm/libdiscount.wasm

# 4. Makefile E2E 検証
make test_wasm_native_e2e
make test_wasm_js_e2e
make test_wasm_via_c_e2e
```

- [index.html](index.html): 依存ゼロのブラウザ対話デモ（`WebAssembly.compile` / `instantiate`）
- [proteus-wasm-host.js](proteus-wasm-host.js): ブラウザ・Node.js 共通ゼロ依存 ES Module ホストシム（線形メモリ境界検証・出力上限防御・UTF-8 デコード）
- [test_wasm.mjs](test_wasm.mjs): ブラウザ互換 WebAssembly API E2E（0 インポート・スカラー・`bytes-slice`・`bytes-out`・境界エラー検証）
- [test_wasm_js.mjs](test_wasm_js.mjs): `--target=wasm-js` I/O・`%raw-syscall`・`mini_rules`・ホストシム境界テスト
- [test_wasi.mjs](test_wasi.mjs): Node.js `node:wasi` preview1 ホスト実行検証
- 設計仕様: [DSN-33-14 §4.1](../../../docs/designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#41-phase-1-zero-dep-c99-経由輸出targetwasm-via-c) / [DSN-33-14 §4.2](../../../docs/designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#42-phase-2-ネイティブ-wasm32-バックエンドsrcbackendswasm)
