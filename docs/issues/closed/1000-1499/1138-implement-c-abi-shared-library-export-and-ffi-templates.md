---
ID: 1138
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] C ABI ライブラリ輸出工場（define-export・--target=c-lib / --target=shared・.h 自動生成・ホスト非干渉アリーナ）＆ Python/Go/Rust FFI テンプレート実装 (ID: 1138)

## 1. 概要 / Summary
Proteus で開発・検証した DSL や高速コア処理だけを既存システム（Python / Go / Rust 等）へ摩擦ゼロで組み込めるよう、C ABI ライブラリ輸出工場を構築する。[`src/backends/c/160_backend_c.scm`](../../../../src/backends/c/160_backend_c.scm) には既に `#ifndef PROTEUS_NO_MAIN` 境界が存在しており、また検証環境には `gcc`, `clang`, `python3`, `go`, `rustc` が全て導入済みのため、3 言語 FFI の実実行 E2E テストまで完遂可能である。

本 Issue では `main()` 非生成・`static` 内部シンボル化のライブラリ出力モード（`--target=c-lib`）および `--target=shared`（`-fPIC -shared -fvisibility=hidden .so`）を追加し、`(define-export ...)` 宣言からの型安全な C99 ヘッダ（`.h`）自動生成、ホスト非干渉の独立バンプアリーナ `proteus_ctx_t`、ならびに Python (`ctypes`) / Go (`cgo`) / Rust (`extern "C"`) の実証テンプレートを実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 §2 / §3 (C ABI 輸出契約・`--target=c-lib` / `--target=shared`)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-13 (型付き機械語 LIR ＆ 多重バックエンド)](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-45 (ハードニング C99 パイプライン)](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [REQ-01 (REQ-FR-03)](../../../requirements/REQ-01-system_requirements.md)
  - 前提完了 Issue:
    - [Issue #1134 (Zero-Gauche Direct Cogen ＆ `(proteus workbench)`)](1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
    - [Issue #1135 (`examples/dsl/mini_rules/` ＆ 統一 `proteus` サブコマンド)](1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)
    - [Issue #1136 (`README.md`・`site/index.html` 刷新 ＆ `VERIFIED_MANIFEST.md`)](1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md)
    - [Issue #1137 (Axiom × AI 自律修復プロトコル統一 ＆ `--verify-oracle`)](1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)（既存 `proteus export` ディスパッチ経由で統合、`jit.scm` 変更不要）
- [x] `examples/export/discount_rules.scm`, `examples/export/python/test_ffi.py`, `examples/export/go/main.go`, `examples/export/rust/main.rs`, `examples/export/README.md`, [examples/README.md](../../../../examples/README.md)
- [x] [tests/backend/test_c_lib_ffi_e2e.sh](../../../../tests/backend/test_c_lib_ffi_e2e.sh), [mk/test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1138-implement-c-abi-shared-library-export-and-ffi-templates`

### 4.1 `(define-export ...)` 構文 ＆ ABI 型マッピング
```scheme
(define-export (eval-discount (tier i64) (amount i64)) -> i64
  ...)
```
| Proteus 型 | 生成 C99 シグネチャ（`.h`） | 境界・所有権契約 |
| :--- | :--- | :--- |
| `i32` / `i64` / `u64` / `f64` | `int32_t` / `int64_t` / `uint64_t` / `double` | 値渡し。Tagged Fixnum ⇔ C99 変換は自動生成ラッパが実施 |
| `bool` | `int32_t`（`0` = `#f`, 非 `0` = `#t`） | ABI 安定性のため固定幅 `int32_t` |
| `bytes-slice`（入力） | `const uint8_t* ptr, size_t len` | 借用限定。`NULL && len > 0` / 上限超過は `-1` / `-2` で拒否 |
| `bytes-out`（出力） | `uint8_t* out_ptr, size_t out_cap, size_t* out_len` | 境界検査付き書込。容量不足時は `-5` (`BUFFER_TOO_SMALL`) |
| `status-i32`（戻り値） | `int32_t` | `0 = PROTEUS_OK`, `< 0 = エラーコード` |

- `driver.scm` 側でゲート付き抽出（通常 Scheme ビルドには影響ゼロ、`make check_scheme_no_diff` 0 差分を維持）。`define-export` メタデータを `*c-export-specs*` へ記録しつつ、通常の `(define (fn args...) body...)` へ降格して既存の Scheme → LIR → C99 パイプラインを通す。

### 4.2 ホスト非干渉 `proteus_ctx_t` ＆ バンプアリーナ ([160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm))
- `*c-backend-lib-mode*`（`enable-c-lib-mode!` / `c-lib-mode?`）および `*c-export-specs*` / `*c-export-module-name*` を追加。
- ライブラリモード時:
  - `main()` および `sigaction` シグナルハンドラを生成しない。
  - 内部関数・データ・グローバル配列を `static` 化し、`-fvisibility=hidden` ビルドで外部シンボル衝突をゼロにする。
  - 独立コンテキスト `proteus_ctx_t` と以下のライフサイクル API を `PROTEUS_API` 付きでエクスポートする:
    - `<mod>_ctx_sizeof(void)`
    - `<mod>_ctx_create(size_t arena_bytes, uint64_t fuel_limit)`
    - `<mod>_ctx_init_static(void* buf, size_t cap, uint64_t fuel_limit)`
    - `<mod>_ctx_reset(proteus_ctx_t* ctx)`
    - `<mod>_ctx_destroy(proteus_ctx_t* ctx)`
    - `<mod>_ctx_last_error(const proteus_ctx_t* ctx)`
  - 各 `(define-export ...)` 関数に対し、`NULL` チェック（`-1`）・`bytes-slice`/`bytes-out` 境界検査（`-2`/`-5`）・Fuel 上限（`-3`）・アリーナ OOM（`-4`）を行う `PROTEUS_API` ラッパ `<mod>_<fn>(proteus_ctx_t* ctx, ...)` を生成する（可変グローバル共有ゼロ＝マルチスレッド安全）。
  - 自動生成 C99 ヘッダ `<base>.h`（`#ifndef PROTEUS_MOD_<MOD>_H`、`extern "C"`、`PROTEUS_API`、エラーコード enum、`proteus_ctx_t` 前方宣言、エクスポート関数プロトタイプ）を同時出力する。

### 4.3 `--target=c-lib` ＆ `--target=shared` CLI 統合 ([driver.scm](../../../../src/driver/driver.scm), `proteus export`)
- `--target=c-lib -o <base> [--module-name <mod>] <input.scm>`: `<base>.c` と `<base>.h` を出力する。
- `--target=shared -o <out.so> [--module-name <mod>] <input.scm>`: 一時 `.c` と `<out_stem>.h` を出力し、`process-exec`（シェル不使用・CWE-78 防御）で `cc -fPIC -shared -fvisibility=hidden -O2 -std=c99` を起動して `.so`（macOS では `.dylib`）を生成する。
- `proteus export --target=c-lib ...` / `proteus export --target=shared ...` 経由でも動作する。

### 4.4 Python / Go / Rust FFI テンプレート (`examples/export/`)
- `examples/export/discount_rules.scm`: `(define-export ...)` を備えた最小・実用サンプル。
- `examples/export/python/test_ffi.py`: 標準 `ctypes` のみ + `concurrent.futures.ThreadPoolExecutor` 並列テスト。
- `examples/export/go/main.go`: `cgo` + `sync.WaitGroup` 並列 goroutine テスト。
- `examples/export/rust/main.rs`: `extern "C"` + `std::thread` マルチスレッド並列テスト。

### 4.5 セキュリティ脅威分析 ＆ 緩和策 (Threat Model)
| 脅威 / CWE | 発生箇所 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-125 / CWE-787** (境界外読取・書込) | `bytes-slice` / `bytes-out` FFI 引数 | C ABI ラッパ先頭で `NULL`・`len > MAX_SLICE`・`out_cap` 検査を強制。 |
| **CWE-400** (CPU/メモリ枯渇) | ホスト内 DSL 呼び出し | `ctx` 作成時の `arena_bytes` / `fuel_limit` ハードキャップ（`-3`/`-4` 返却）。 |
| **CWE-416** (解放後使用) | FFI 境界・`ctx_destroy` | `bytes-slice` 借用スコープ限定、`ctx_destroy` の静的/動的フラグ安全管理。 |
| **CWE-78 / CWE-22** (コマンド注入・トラバーサル) | `--target=shared` の C コンパイラ起動 | シェル不使用 `process-exec` 直接起動＋出力パス検証、`-fvisibility=hidden` による公開シンボル最小化。 |

### 4.6 E2E テスト ＆ Makefile 統合
- `tests/backend/test_c_lib_ffi_e2e.sh` を新設し、`--target=c-lib` 生成物検証（`main` 非存在・`nm -D` シンボル衛生）、`--target=shared` `.so` 生成、NULL/境界/バッファ不足/Fuel 超過テスト、および Python/Go/Rust 3 言語マルチスレッド FFI 往復テストを一括検証する。
- [mk/test_compiler.mk](../../../../mk/test_compiler.mk) および [Makefile](../../../../Makefile) に `test_c_lib_ffi_e2e` を登録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `--target=c-lib` が外部依存ゼロ・シンボル衝突ゼロの `.c` + `.h` を生成し（`main` 非存在）、`--target=shared` で `-fvisibility=hidden` 適用済み `.so` を出力できること。
- [x] NULL 引数・`bytes-slice`/`bytes-out` 境界異常・Fuel 超過・アリーナ OOM 時に安全に負のエラーコード（`< 0`）を返しホストプロセスをクラッシュさせないこと。
- [x] `examples/export/{python,go,rust}/` の FFI 往復テスト（マルチスレッド並列含む）が全件 PASS すること。
- [x] 必須品質ゲートを全件 PASS すること:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: PASS（525 files, 27 lint tests, 168 `.sld`, 67 `.scm`）
  - `make check_scheme_no_diff`: PASS（0 diff lines, baseline=`32a50c4`）
  - `./bootstrap.sh`: PASS（`stage2-modular == stage3-modular`, SHA-256: `85fa3088e0340ac6766ca1ca4a8f8069f0cfb252efb2eae9023e9815aaa614d2`）
  - `make -j4 jit cng vm`: PASS
  - `python3 scripts/verify_public_claims.py --sync && make verify_public_claims && python3 scripts/verify_pages_site.py`: PASS
  - `make test_c_lib_ffi_e2e`: PASS（6/6 groups: `c-lib`, `shared`+`nm -D`, Python/Go/Rust, `proteus-modular`）
  - `make test_c`: PASS（143/143 `-Werror`）
  - `make test_mini_rules_e2e test_cogen_verify_oracle test_verify_regression test_fast`: PASS
  - `bash .githooks/pre-commit`: PASS

## 6. 検証結果・主な修正点 / Verification Notes
- `src/backends/c/160_backend_c.scm`:
  - `%c-export-sanitize-ident` / `%c-export-upper` の 2 引数 `make-string` をセルフホスティング互換の 1 引数 `(make-string len)` に修正。
  - `%c-export-resolve-fn-label` を追加し、リフト済み LIR 関数ラベル `proteus_fn_<name>` を正しく解決するよう修正。
  - `(c-lib-mode?)` 時は `int main(...)` ブロックそのものを非出力化。
- `examples/export/go/main.go` & `tests/backend/test_c_lib_ffi_e2e.sh`:
  - Go cgo の allowlist 制約に対応するため `#cgo LDFLAGS: -L. -ldiscount` とし、実行時に `LD_LIBRARY_PATH` を渡す形へ調整。
