---
ID: 1329
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DSN-33-14 Phase F4: Scheme↔C99 言語境界越え LIR 最適化（インライン展開・box/unbox 除去）＆ Shadow Memory 保護 (ID: 1329)

## 1. 概要 / Summary
[DSN-33-14](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) の Phase F1〜F3（[Issue #1306](./closed/1000-1499/1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md) 完了）に続く最終フェーズ **Phase F4** として、Scheme ↔ C99 間の双方向連携における**性能オーバーヘッドの極小化**と**メモリ安全境界の強制**を実現する。

1. **言語境界越え LIR 最適化**: 同一統合ビルド内の純粋（`no-callback`）な C99 葉関数および小規模 Scheme コールバックを共通 LIR / MIR SSA 上でインライン展開し、FFI 境界の冗長な fixnum/flonum タグ付け・アンボックス（box/unbox）およびレジスタ退避を除去する。
2. **Shadow Memory 保護**: Scheme から C99 外部関数へ渡す生ポインタ・スライス（`bytes-slice` / `bytes-out`）に対し、Native AOT および Wasm32 実行環境でガードページ／境界シャドウチェックを有効化し、C99 側のバッファオーバーランによる Scheme ヒープ・GC メタデータ破壊（CWE-119 / CWE-787）を防止する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1306 (Polyglot ドライバ統合 ＆ Phase F3 双方向コールバック)](./closed/1000-1499/1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)
- 前提・関連 Issue:
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ --target=obj 輸出)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm)
- [ ] [124b_lir_foreign_call.scm](../../src/lir/124b_lir_foreign_call.scm)
- [ ] [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] `tests/c99/test_polyglot_f4_opt_and_shadow.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1329-polyglot-phase-f4-cross-lang-opt-shadow`

> （`polish-issue` フェーズで詳細化予定）

1. 統合ビルド時の LIR パイプラインに、`(callback #f)` が静的に証明された C99 葉関数向けのクロス言語インライン＆ box/unbox 除去パスを追加する（Scheme 単独コンパイルの出力には影響しないよう厳格にゲート）。
2. Scheme → C99 呼出し用の `--ffi-shadow-guard`（ガードページ＋シャドウ境界長テーブル、Wasm32 ではリニアメモリ範囲検証）を実装し、意図的 OOB 書き込みを確実にトラップする。
3. 境界越えマイクロベンチマーク（FFI 呼出しコスト削減率計測）と OOB 攻撃負例テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 小規模 C99 葉関数の境界越えインライン＋box/unbox 除去により、ループ内 FFI 呼出しのオーバーヘッドが有意に削減され、`<lir-vm>` と実行結果が完全一致すること
- [ ] `--ffi-shadow-guard` 有効時に C99 側の 1 バイト OOB 読み書きが Native / Wasm32 双方で即座にトラップされ、Scheme GC ヒープ破壊が発生しないこと
- [ ] `make check_scheme_no_diff`（0 diff）、`make test_polyglot_f1_f2`、`make test_polyglot_f3_callbacks`、`./bootstrap.sh` がすべて PASS すること
