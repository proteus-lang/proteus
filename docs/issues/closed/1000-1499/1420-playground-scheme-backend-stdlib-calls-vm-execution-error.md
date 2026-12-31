---
ID: 1420
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] Playground の R7RS Scheme 生成コードが標準ライブラリ手続き（filter / even? / fold-left / reverse 等）呼び出し時に VM 実行エラーになる (ID: 1420)

## 1. 概要 / Summary
Playground（[`site/playground.html`](../../../../site/playground.html)）のコード生成プレビューで、組み込みの高階関数サンプル（`filter` / `even?` / `map` / `fold-left` / `display` / `newline`）を **R7RS Scheme (Tier 1)**（`scheme`）および `scheme-high` で生成し、「VM で実行」（`proteus-vm.wasm`）すると以下の実行エラーで失敗する（`DCE: ON` / `DCE: OFF` の双方、`scheme` / `scheme-high` の双方で再現）。

```text
Error: Unsupported runtime slow-path in Scheme backend: "proteus_fn_filter"
```

加えて CLI 経路（`./bin/proteus --target=scheme` / `./bin/proteus-boot --target=scheme`）で同じ入力をコンパイルすると、LIR コンパイル段階で `Unbound variable in LIR: even?` となり生成自体が失敗する。

なお、元ソースの直接 VM 実行（`proteus-vm.wasm`）は正常に `evens   = (2 4 6 8 10)` / `squares = (4 16 36 64 100)` / `sum     = 220`、戻り値 `220` を返す。

### 再現手順 / Steps to Reproduce
1. Playground の共有 URL（`#v2:dZDdTsMwDIVf5chXDhSp24CxShMv0pvQuiJSknZLuhUh3h3RqGu3iTv_fT7H_qYTFeuMOiooVJ_ihDIKVBDX0hgv8L0LYGtCxAprbPCMF7xiizfssMqVKv00KifxAdwYG-U4Zu8jvpwJh14fJYCd7sBWu49agwcFfsCAQam0ZYnENmoLblpbP1lp4ozpqsIf-ogUKeSTQFpgQmf1F0pK1oA9SlK4NJIW2MvZGi_XzGT1hpkE_qN6B9wrjUdcMWOFMorz539-AQ`、プリセット `scheme`）を開く。デコード後のソースは以下の通り:
   ```scheme
   (define nums (list 1 2 3 4 5 6 7 8 9 10))
   (define evens (filter even? nums))
   (define squares (map (lambda (x) (* x x)) evens))
   (define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))
   (display "evens   = ") (display evens) (newline)
   (display "squares = ") (display squares) (newline)
   (display "sum     = ") (display total) (newline)
   total
   ```
2. コード生成プレビューでターゲットに **R7RS Scheme (Tier 1)**（`scheme`）を選択し、「生成」を押下する（`DCE: ON` / `DCE: OFF` とも、また `scheme-high` でも同症状）。
3. 「VM で実行」（`proteus-vm.wasm`）を押下する。
4. **期待結果**: stdout が `evens   = (2 4 6 8 10)\nsquares = (4 16 36 64 100)\nsum     = 220\n` となり、戻り値 `220` を返すこと（直接 VM 実行と一致）。
5. **実際結果**: `rc = -1`、`Error: Unsupported runtime slow-path in Scheme backend: "proteus_fn_filter"` でエラーになる。

### 再現環境・関連 Issue / Environment & Related Issues
- OS / Env: Linux (x86-64), Node.js v18.19.1, Browser Playground（`proteus-codegen-preview.wasm` + `proteus-vm.wasm`）, CLI `bin/proteus` / `bin/proteus-boot`
- Related closed issues:
  - [1307-scheme-backend-runtime-io-vm-execution-and-playground-run-ui.md](1307-scheme-backend-runtime-io-vm-execution-and-playground-run-ui.md)
  - [1408-playground-preview-wasm-budget-headroom-and-asset-resync.md](1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)（`stdlib-link-reachable-forms-scheme`、`shaker-scheme-host-sym?`、デシュガー暗黙シード、コンパクト定義）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（`shaker-scheme-host-sym?`・`stdlib-link-reachable-forms-scheme` エクスポート）
- [x] [110_closure_convert.scm](../../../../src/frontends/scheme/110_closure_convert.scm)（`host-extern-symbol?` 許可による未到達定義剪定の両立）
- [x] [wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm)（`scheme` / `scheme-high` / `scheme-lib` ターゲット限定での stdlib tree-shaking ＆ `host-extern-symbol?` 接続）
- [x] [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)（`*proteus-stdlib-bundle-blob*` / `*proteus-stdlib-bundle-index*` 空スタブ撤去）
- [x] [driver.scm](../../../../src/driver/driver.scm)（`forms-pre` に `scheme-target?` 分岐を追加し、`set-host-extern-symbol-pred!` + `stdlib-link-reachable-forms-scheme` を接続）
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) / [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) / [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)（`proteus_fn_error` → `scm-proteus-error` シム、および統一 `%str-ref` `+11` / `scm-str-len` ヒープ＆静的文字列デコード修正）
- [x] [sources.mk](../../../../mk/sources.mk) / [build.mk](../../../../mk/build.mk)（`WASM_PREVIEW_STDLIB_SRCS` と `build/wasm_preview_stdlib_bundle.scm` 生成・リンク）
- [x] [proteus-codegen-preview.wasm](../../../../site/playground-assets/proteus-codegen-preview.wasm) / [manifest.json](../../../../site/playground-assets/manifest.json)（生成 Wasm アセットとバイト長再同期）
- [x] [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)（Group 8 追加: `hof` / 純粋 stdlib / `string-append` / `vector-map` / `shadow-filter` / `scheme-lib` / 未バンドル POSIX fail-closed）
- [x] [test_scheme_backend_s1.sh](../../../../tests/backend/test_scheme_backend_s1.sh) / [test_scheme_backend_s3.sh](../../../../tests/backend/test_scheme_backend_s3.sh)（CLI `--target=scheme` / `scheme-high` `hof`・`string-append`・`--nostdlib`・typo 拒否・`gosh -r7` 検証）
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（サイト統合 E2E）

---

## 3. 根本原因分析 (RCA) & セキュリティ脅威分析 / Root Cause & Security Analysis

1. **Playground Wasm プレビュー経路の stdlib 欠落（直接呼出 + 第一級値の両方）**:
   - `wasm_codegen_preview_stubs.scm` が `*proteus-stdlib-bundle-blob*` / `*proteus-stdlib-bundle-index*` を空スタブ化しており、`filter`/`reverse`/`fold-left` 等の直接呼出が未解決 `%direct-call` として `scm-unimpl-slow!` に落ち、`even?` 等の第一級手続き値が未初期化ボックス `(car gb_even_x3f_)`（値 `0`）に降格されていた。
2. **CLI `--target=scheme*` 経路の stdlib 解決欠落 & ホスト提供 I/O 未許可**:
   - `driver.scm` で `scheme`/`scheme-high`/`scheme-lib` が `else raw-forms` へ素通しされており、`Unbound variable in LIR: even?` となっていた。また `allow-extern-symbols` が `#f` のため `display`/`write-char` 等も未許可だった。
3. **`stdlib_shaker.scm` の I/O・数値タワー・デシュガー結合**:
   - `display`/`write` が `*shaker-numeric-slow-fns*` を牽引する結合、`predicates.scm` が `bignum?` を定義するため `bignum-add` で `bignum.scm` 有無を判定する必要、`map → reverse` / `gcd → gcd-2` / `lcm → lcm-2` / `min → min-2` / `max → max-2` / `make-list → make-list-fill` / `quasiquote` 内ベクタ → `list->vector` の暗黙デシュガー依存を解消した。
4. **ブラウザ 256 KiB 出力制限 & `helpers.scm` 2 引数 `append` シャドーイング**:
   - `fold-left` / `vector-map` の可変長分岐が `%apply-list` 連鎖（~330–490 KB）を牽引するため、非可変長呼出時はゼロ `apply` のコンパクト定義を供給。また `wasm_codegen_preview_main.scm` で `scheme*` の `allow-extern-symbols` を `#f`＋`host-extern-symbol?` に狭め、未到達定義剪定を有効化した。さらに `src/core/helpers.scm:244` が `append` を 2 引数でシャドーイングしていたため、コンパクト定義列構築は `let*` + `cons` 積み上げに変更した。
5. **追加修正: Scheme バックエンドの文字列レイアウト統一**:
   - `180b_scheme_isel.scm` の `%str-ref` が非 C-TU 時に `+3` を使っており、`make-string` ヒープ文字列の tag-3 ヘッダ（`[payload - 8]`）と不整合を起こしていた（`string-append "a" "b" "c"` が 65,536 バイトの `\x0;` を返す不具合）。`%str-ref` を `(+ s_<lbl> 11)` に統一し、`180a_scheme_runtime.scm` に `scm-str-len` を追加して静的・ヒープ双方の文字列デコードを修正した。

---

## 4. 検証結果・最終メトリクス / Verification & Final Metrics
- **Wasm プレビューサイズ**: `build/proteus-codegen-preview.wasm` = **`7,641,003 B`**（`7.29 MiB < 7.50 MiB` 予算、ヘッドルーム **`+223,317 B` / `+218.1 KiB`**）、`imports=4`、`site/playground-assets/proteus-codegen-preview.wasm` および `manifest.json` 同期済み。
- **プレビュー stdlib バンドル**: `build/wasm_preview_stdlib_bundle.scm`（純粋 R7RS 12 ファイル、`545 defs`、`blob = 149,961 B`, `index = 27,283 B`）。
- **生成コードサイズ（`hof` サンプル・`trunc=0`）**:
  - `scheme` `dce=0`: `67,078 B` → `proteus-vm.wasm` `rc=0`, `220`
  - `scheme` `dce=1`: `59,693 B` → `proteus-vm.wasm` `rc=0`, `220`
  - `scheme-high` `dce=0`: `67,169 B` → `proteus-vm.wasm` `rc=0`, `220`
  - `scheme-high` `dce=1`: `59,784 B` → `proteus-vm.wasm` `rc=0`, `220`
  - `scheme-lib` `dce=1`: `50,186 B`（`trunc=0`、未解決 `(scm-unimpl-slow! "proteus_fn_...")` ゼロ）
- **3-Stage セルフホスティング不動点**: `./bootstrap.sh` `stage2-modular == stage3-modular`（SHA-256: `4a83f5023b702b028c0ca74a24281758b10d94d397fab01f512a10aaf456cc64`、`bin/proteus-boot`: `15,207,224 B`）。
- **品質ゲート & E2E 結果**:
  - `bash .githooks/pre-commit`: **PASS**（Zero Gauche、`lint_sexpr` 784 files、`verify_module_headers` 0 errors / 17/17、`verify_r7rs_traceability` 100%、`verify_wasm_stubs_parity` 31/54/7/13、`verify_public_claims`、`verify_markdown_links` 128 files / 0 errors、`verify_pages_site`）
  - `CHECK_SITE_SYNC=1 bash tests/backend/test_proteus_codegen_preview_wasm_e2e.sh`: **PASS（全 8 グループ）**（`map-alone` `19,140 B`, `filter-alone` `24,796 B`, `odd?/abs/min/max/gcd` `27,728 B`, `append/assoc/member` `130,587 B`, `string-append` `33,816 B`, `vector-map` `57,969 B`, `fold-left-2list` `37,730 B`, `shadow-filter` `14,377 B`, `scheme-lib hof`, 未バンドル POSIX `open-input-file` fail-closed）
  - `bash tests/backend/test_playground_site_e2e.sh`: **PASS（全 4 グループ / 25 アセット HTTP 200）**
  - `tests/backend/test_scheme_backend_s1.sh`: **49 passed, 0 failed**
  - `tests/backend/test_scheme_backend_s3.sh`: **71 passed, 0 failed**（`gosh -r7` 完全一致）
  - `SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`: **PASS（73/73 assertions、`check_scheme_no_diff` 0 diff lines）**

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 再現コード（`filter` / `even?` / `map` / `fold-left` / `display` / `newline`）を `proteus-codegen-preview.wasm` の `scheme` および `scheme-high`（`DCE: ON` / `DCE: OFF` 双方）で生成し、`proteus-vm.wasm` で実行すると `rc = 0`・stdout `evens   = (2 4 6 8 10)\nsquares = (4 16 36 64 100)\nsum     = 220\n`・戻り値 `220` を返すこと
- [x] `scheme-lib` ターゲットで stdlib ヘルパ利用コードを生成しても未解決 `proteus_fn_*` トラップを含まない妥当な R7RS `.sld` が得られること
- [x] CLI `./bin/proteus --target=scheme` および `--target=scheme-high`（`bin/proteus-boot` 含む）で同一の `hof` コードが `Unbound variable in LIR: even?` を起こさずコンパイル・実行成功すること（`bin/proteus-vm` および `gosh -r7` で確認）、かつ `--nostdlib` 指定時は stdlib 自動リンクが無効のままであること
- [x] プリミティブのみの Scheme プログラムで抽出される stdlib 定義が 0 件であり、`x86-64` / `aarch64` / `c` のプレビュー出力が変わらないこと
- [x] 未バンドルのホスト専用 POSIX シンボルをブラウザプレビューで呼び出した場合、fail-closed に明確な診断で拒否されること
- [x] `site/playground-assets/proteus-codegen-preview.wasm` が **`< 7.50 MiB`（`7,864,320 B`）** 予算内に収まり、`manifest.json` のハッシュ・サイズと一致すること（`./build/verify_pages_site` PASS）
- [x] 全品質ゲートが PASS すること: `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`、`make verify_wasm_stubs_parity`、`make check_scheme_no_diff`、`tests/backend/test_proteus_codegen_preview_wasm_e2e.sh`、`tests/backend/test_playground_site_e2e.sh`、`tests/backend/test_scheme_backend_s1.sh`、`tests/backend/test_scheme_backend_s3.sh`、3-Stage `./bootstrap.sh`（`stage2 == stage3`）
