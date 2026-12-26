---
ID: 1197
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [FEAT/ENH] Wasm32 単一正本 `lib/core/` 定義単位 Tree-Shaker 統合・重複プレリュード撤廃 ＆ Playground 全スニペット完全パリティ (ID: 1197)

## 1. 概要 / Summary

Browser Playground の「Wasm へコンパイル (`proteus-compiler.wasm`)」において、組み込みスニペット 12 個中 4 個（`hof`［`filter`/`even?`/`map`/`fold-left`］、`qsort`［3 引数 `append`/`filter`/`length`］、`tower`［`inexact`・多倍長整数・有理数］、`guard`［`remainder`・リスト戻り値表示］）がコンパイルエラーで失敗し、さらに CLI の `./bin/proteus build --target=wasm-js` 自体も `even?` / `filter` / `symbol->string` 等が未束縛エラーになっていた。

根本原因は、[driver.scm](../../../../src/driver/driver.scm) と [wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm) の双方が手書きの簡易プレリュード（`display`/`newline` のみ）と `define-export` 抽出を**二重実装**しており、正本 `lib/core/` を参照していなかったことである。

本 Issue では処理系の二重化を**増やすのではなく減らす**方針で、以下を単一正本（SSOT）として統合した:

1. **正本 `lib/core/` からのビルド時自動生成バンドル ＆ 共通 AST Tree-Shaker（`src/core/stdlib_shaker.scm`）**:
   - `scripts/gen_stdlib_bundle.py` が `WASM_STDLIB_SRCS`（`$(PROTEUS_KERNEL_LIBS) lib/core/values.scm`、計 18 ファイル）から `build/stdlib_bundle.scm`（4 KiB チャンク分割 `(vector ...)` 定数 2 本: blob + index）をビルド時自動生成する。S 式トークナイザで `quote` / `'` リテラルをスキップし、`*known-runtime-symbols*` 経由の不要引き込みを遮断（`display+newline`: `327 defs / 89,291 B` → `88 defs / 35,976 B`）。
   - 共有 `stdlib-link-reachable-forms` がユーザーコードの未定義参照を起点に定義単位で BFS 探索し、到達可能な正本定義のみを宣言順で先頭に結合する（インデックス構築とチャンク結合は遅延化し、`(+ 1 1)` や 0-import ライブラリでは抽出 0 個で軽量性を維持）。
2. **重複コードの完全撤廃**:
   - `driver.scm` と `wasm_compiler_main.scm` の手書き `display`/`newline` プレリュードおよび重複 `define-export` 抽出を削除し、`src/core/stdlib_shaker.scm` 1 箇所へ集約した。
   - `src/driver/vm_wasm_main.scm` の局所 `%vm-wasm-fold-left` を削除し、正本 `lib/core/list.scm` の `fold-left` に統合した。
3. **R7RS アリティ・数値タワー DCE・結果出力・GC・TCO の統一**:
   - `src/core/primitives.scm`: `append` を 2 引数固定から可変長（`min-arity 0`）へ修正し、`tests/passes/test_040_analysis.scm` の期待値を R7RS §6.4 準拠に更新。
   - `src/frontends/scheme/110_closure_convert.scm`: `prune-unreachable-top-level-defs` で数値タワー暗黙スローパス 13 関数（`num+` 等）を到達可能シードに含めた（`math.scm` 未導入時は影響 0）。
   - `src/backends/wasm/170_backend_wasm.scm`: Mode B（`:wasm-js`）の `scheme_entry` に stdout フラッシュラッパ（`f-sentry`）を追加し、`proteus_fn_write` / `proteus_fn_display` が存在する場合に最小ラッパ `proteus_print_val(val)` を輸出して正本 `lib/core/printer.scm` をそのまま再利用する（`--target=wasm` 0-import は完全非変更）。
   - `src/backends/wasm/170c_wasm_wat.scm` + `src/driver/wasm_compiler_main.scm`: `wasm32-bv->wat-string-bounded` と有界 LIR プリンタ `%wc-write-bounded!` でプレビュー生成時のメモリ暴走を防止し、`100_contify.scm` を `WASM_COMPILER_FRONTEND_SRCS` に組み込んで `lib/core/string.scm` の 16,384 回シンボル表初期化ループを Wasm `loop` 化、非 `define-export` モードの GC モードを `'hybrid` に切替えた。
   - `src/core/helpers.scm`: コンパイラ内部 `append` を末尾再帰（`reverse` + `let loop`）化し、Wasm32 の 256 KiB シャドウスタック溢れを防止した。
4. **Playground フォールバック UX ＆ 全 10 スニペット 1:1 パリティ E2E**:
   - コンパイルエラー時に内部識別子を整形した診断とワンクリック「`proteus-vm (R7RS)` で実行」フォールバック導線（`#pg-fallback-vm`）を表示し、Fuel / Timeout の適用範囲を明記した。
   - `test_proteus_compiler_wasm_e2e.sh` に全 10 非無限スニペット（`add`, `fib`, `closure`, `hof`, `qsort`, `tak`, `macro`, `library`, `tower`, `guard`）の `proteus-vm.wasm` == `proteus-compiler.wasm` 完全パリティ検証を追加した。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 前提 Issue:
  - [#1195 (Stage 3: `proteus-compiler.wasm` ＆ ライブコンパイル)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張 ＆ ゼロツールチェーン移行)](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Closed）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-22 (パストラバーサル防御)**:
  - `scripts/gen_stdlib_bundle.py` は出力パス `-o` の `..` セグメントおよび非安全パスを拒否する。
- **CWE-400 (リソース・サイズ上限制御)**:
  - 定義単位 Tree-Shaking により `(+ 1 1)` や 0-import `define-export` ライブラリへの不要 stdlib 混入を防ぐ。
  - `build/proteus-compiler.wasm` `< 10 MiB`、`site/playground-assets/` `< 16 MiB`、`hof` コンパイル時間 `< 5s` を予算上限とし、実測で全条件を余裕で満たした。
  - `site/playground-worker.js` の `compHost` `maxOutputBytes` は `4 MiB` の明示上限を維持する。
  - `wasm32-bv->wat-string-bounded` / `%wc-write-bounded!` でプレビュー文字列バッファの上限を強制する。
- **CWE-79 / CSP 準拠 (Playground UI)**:
  - `#pg-fallback-vm` ボタン・診断表示は `textContent` のみを使用し、`innerHTML` / インライン script / インライン style を一切導入しない。
- **CWE-20 (モード分離・Fail-Closed)**:
  - `--target=wasm`（`'standalone`）および `define-export` 0-import ライブラリでは stdlib 自動注入を行わず、0-import を厳守する。
  - `--nostdlib` 指定時は stdlib 自動注入を抑止する。
- **自己ホスティング・非回帰制約**:
  - `src/core/stdlib_shaker.scm`・`src/core/helpers.scm`・`src/frontends/scheme/110_closure_convert.scm`・`src/backends/wasm/170_backend_wasm.scm`・`src/backends/wasm/170c_wasm_wat.scm` は `lint_sexpr` 準拠。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [lib/core/list.scm](../../../../lib/core/list.scm)
- [x] [src/driver/vm_wasm_main.scm](../../../../src/driver/vm_wasm_main.scm)
- [x] [src/core/primitives.scm](../../../../src/core/primitives.scm)
- [x] [src/core/helpers.scm](../../../../src/core/helpers.scm)
- [x] [src/frontends/scheme/110_closure_convert.scm](../../../../src/frontends/scheme/110_closure_convert.scm)
- [x] [scripts/gen_stdlib_bundle.py](../../../../scripts/gen_stdlib_bundle.py)（新規）
- [x] [src/core/stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)（新規）
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [src/driver/wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)
- [x] [src/driver/wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm)
- [x] [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
- [x] [src/backends/wasm/170c_wasm_wat.scm](../../../../src/backends/wasm/170c_wasm_wat.scm)
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)
- [x] [site/playground.html](../../../../site/playground.html)
- [x] [site/playground.js](../../../../site/playground.js)
- [x] [site/styles.css](../../../../site/styles.css)
- [x] [site/index.html](../../../../site/index.html)
- [x] `site/playground-assets/*`（再生成）
- [x] [tests/backend/test_wasm_native_e2e.sh](../../../../tests/backend/test_wasm_native_e2e.sh)
- [x] [tests/backend/test_wasm_via_c_runtime_e2e.sh](../../../../tests/backend/test_wasm_via_c_runtime_e2e.sh)
- [x] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)
- [x] [tests/passes/test_040_analysis.scm](../../../../tests/passes/test_040_analysis.scm)
- [x] [bin/proteus-boot](../../../../bin/proteus-boot)・[benchmarks/VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)・[README.md](../../../../README.md)・[SECURITY.md](../../../../SECURITY.md)（ブートストラップ＆公開ハッシュ同期）

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity`

1. **正本 `lib/core/` SSOT 整理 ＆ フロントエンド修正**（完了）
2. **ビルド時チャンク分割バンドル生成 ＆ 共通 Tree-Shaker**（完了）
3. **重複プレリュード撤廃・有界プレビュー・`contify` 組込み・`scheme_entry` フラッシュ＆結果出力統一**（完了）
4. **Playground フォールバック UX ＆ 全 10 スニペットパリティ E2E**（完了）
5. **全品質ゲート検証・アーカイブ・ローカルコミット**（完了）

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] ご提示 URL の `hof` を含む全 10 非無限 Playground スニペット（`add`, `fib`, `closure`, `hof`, `qsort`, `tak`, `macro`, `library`, `tower`, `guard`）が `proteus-compiler.wasm` でコンパイル＆実行でき、`proteus-vm.wasm` と出力が 1:1 一致すること。
- [x] CLI `PATH=/nonexistent ./bin/proteus build --target=wasm-js` で `filter` / `even?` / `map` / `fold-left` / 3 引数 `append` / `symbol->string` がそのままコンパイル・実行できること。
- [x] `driver.scm` / `wasm_compiler_main.scm` の手書き `display`/`newline` プレリュード・重複 `define-export` 抽出、および `vm_wasm_main.scm` の重複 `%vm-wasm-fold-left` が撤廃されていること。
- [x] `(+ 1 1)` および `define-export` 0-import ライブラリで不要 stdlib 抽出が 0 個であること。
- [x] Playground でコンパイルエラー時に「`proteus-vm (R7RS)` で実行」フォールバックボタン（`#pg-fallback-vm`）が表示され、CSP 違反なく動作すること。
- [x] `build/proteus-compiler.wasm < 10 MiB` かつ `site/playground-assets/ < 16 MiB` であること。

### 品質・セキュリティゲート
- [x] `make test_wasm_native_e2e test_wasm_js_e2e test_wasm_via_c_e2e test_wasm_via_c_runtime_e2e` PASS
- [x] `make test_proteus_vm_wasm_e2e test_proteus_compiler_wasm_e2e test_playground_site_e2e` PASS
- [x] `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check` PASS
- [x] `make test_r7rs_aot && make test_r7rs_jit_cng && make test_interp_profiles`（923/923×5 回帰なし）PASS
- [x] `make check_scheme_no_diff`（0 差分）＆ `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）PASS
- [x] `make test_fast test_verify_regression` PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit` PASS

---

## 7. 検証結果 / Verification Results

- **アーティファクトサイズ**:
  - `build/proteus-vm.wasm`: `2,942,575 B`（`2.81 MiB`, 4 imports）
  - `build/proteus-compiler.wasm`: `6,365,310 B`（`6.07 MiB`, 4 imports, 予算 `< 10 MiB`）
  - `site/playground-assets/`: `9.9 MiB`（予算 `< 16 MiB`）
  - `build/stdlib_bundle.scm`: `995 defs`（`blob=252,167 B`, `index=54,496 B`, `4 KiB` チャンク分割）
- **`test_proteus_compiler_wasm_e2e`（8/8 PASS, 全 10 スニペット 1:1 パリティ）**:
  - `add`: `5,930 B`, `34.05 ms`, `result=2`
  - `fib`: `388,624 B`, `2,121.39 ms`, `result=55`
  - `closure`: `388,042 B`, `1,990.73 ms`, `result=42`
  - `hof`: `457,147 B`, `2,239.58 ms`（予算 `< 5s`）, `result=220`
  - `qsort`: `398,573 B`, `2,015.79 ms`, `result=8`
  - `tak`: `388,620 B`, `2,008.66 ms`, `result=1`
  - `macro`: `387,994 B`, `1,931.46 ms`, `result=42`
  - `library`: `388,414 B`, `1,971.38 ms`, `result=25`
  - `tower`: `389,663 B`, `1,994.31 ms`, `result=1/2`
  - `guard`: `391,810 B`, `2,061.19 ms`, `result=(5 caught-zero)`
- **Wasm / Playground / Pages スイート**:
  - `test_wasm_js_e2e` 4/4 PASS（`basic.wasm` `342,334 B`, `stdin.wasm` `21,963 B`, 0-import `--target=wasm` `3,073 B`, WAT `159,231` 行）
  - `test_wasm_native_e2e` 4/4 PASS（`r7rs_shaker.wasm` `179,376 B` = `220`, `gc_exn_sym.wasm` `11,699 B`）
  - `test_wasm_via_c_e2e` 5/5 PASS（`libdiscount.wasm` `4,476 B`）
  - `test_wasm_via_c_runtime_e2e` 6/6 PASS（`gc_stress.wasm` `348,062 B` < `512 KiB`, 0-import `discount_rules.wasm` `4,476 B`）
  - `test_proteus_vm_wasm_e2e` 7/7 PASS
  - `test_playground_site_e2e` 4/4 PASS（DOM ID `90/90`, 負例 8 件, HTTP 200×17）
  - `python3 scripts/verify_pages_site.py` PASS
- **R7RS / 回帰 / 自己ホスティング / 静的ゲート**:
  - `test_r7rs_aot`: `923/923`（`13.39s`）
  - `test_r7rs_jit_cng`: `923/923×4`（`bin/proteus` `4.56s`, `bin/proteus-cng` `12.80s`, `--no-jit` `6.45s`, `bin/proteus-vm` `4.81s`）
  - `test_interp_profiles`: PASS
  - `check_scheme_no_diff`: 0 差分
  - `./bootstrap.sh`: `stage2-modular == stage3-modular`（全 14 モジュール・`proteus_kernel_stdlib`・ELF ビット完全一致、SHA-256: `0736373a606bcc3eb1ff2cb8a9949537721c494d2e4e99a367d04b87178732be`）
  - `verify_public_claims.py --check`: PASS（`bin/proteus-boot` SHA-256=`0736373a606b...`, `10,792,792 B`, `fib_30=1.81 ms`, `loop_10m=0.31 ms`, `ELF=11,400 B`）
  - `test_fast`: PASS（Nanopass `1048/1048`）
  - `test_verify_regression`: PASS（`73/73`）
  - `verify_zero_gauche`, `lint_sexpr`（`542` ファイル）, `test_lint_sexpr`（`27/27`）, `test_r7rs_traceability`, `.githooks/pre-commit`: ALL PASS
