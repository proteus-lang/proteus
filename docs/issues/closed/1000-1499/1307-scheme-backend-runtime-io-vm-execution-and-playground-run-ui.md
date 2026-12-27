---
ID: 1307
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-27
---

# [BUG/SEC] Playground の R7RS Scheme バックエンド生成コードが Proteus VM で実行エラーになる (ID: 1307)

## 1. 概要 / Summary
Playground のコード生成プレビュー（「R7RS Scheme (Tier 1)」および「R7RS Scheme (High-Level)」）で生成された R7RS Scheme コードを Proteus の VM（`proteus-vm.wasm` およびネイティブ `bin/proteus-vm`）で実行すると、標準 I/O 呼び出しが未実装の `scm-unimpl-slow!` に落ちて実行エラーになる。また、`scm-run-main!` が末尾で `(exit 0)` を呼ぶため、戻り値（例: `(fib 10)` の `55`）が `0` として捨てられる問題と、文字タグ判定の誤り（`15` vs 実際の `14`）、Playground UI に生成 Scheme コードを直接 VM 実行するボタンがない問題があった。

### 再現手順 / Steps to Reproduce
1. Playground のコード生成プレビューで以下の Scheme プログラムを `scheme` または `scheme-high` ターゲットで生成する。
   ```scheme
   (define (fib n)
     (if (<= n 1)
         n
         (+ (fib (- n 1)) (fib (- n 2)))))

   (display "1 + 1 = ")
   (display (+ 1 1))
   (newline)
   (display "fib(10) = ")
   (display (fib 10))
   (newline)
   (fib 10)
   ```
2. 生成された R7RS Scheme コードを `proteus-vm.wasm` または `./bin/proteus-vm` で実行する。
3. `*** ERROR: Unsupported runtime slow-path in Scheme backend / Irritants: "proteus_fn_display"` で失敗する。

### 再現環境 / Environment
- OS / Env: Linux (x86-64), Node.js v18.19.1, `proteus-vm.wasm` / `bin/proteus-vm`
- Files: [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm), [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm), [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm), [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm), [playground.html](../../../../site/playground.html), [playground.js](../../../../site/playground.js)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) — 有界深さ `scm-decode-val`/`scm-decode-value`（vector `u - 13`、bytevector `u - 15` 修正含む）、`scm-proteus-display`/`write`/`newline`/`write-u8` シム、`scm-print-value` 文字タグ `14` 修正
- [x] [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm) — `*scheme-direct-call-runtime*` ディスパッチ表を `%direct-call` へ追加
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) — `scm-run-main!` で非 `PROTEUS_PRINT_RESULT=1` 時に `(scm-decode-value res)` を返す
- [x] [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm) — `scm-print-value` 文字タグ `14` 修正、`scm-decode-value` 追加、`scm-run-main!` 戻り値返却
- [x] [playground.html](../../../../site/playground.html) — `#pg-codegen-exec-vm` ボタン追加
- [x] [playground.js](../../../../site/playground.js) — `runGeneratedSchemeInVm()`・表示制御・JA/EN I18N ラベル追加・`.scm` ダウンロード拡張子修正
- [x] [test_scheme_backend_s1.sh](../../../../tests/backend/test_scheme_backend_s1.sh) / [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh) / [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh) — 生成コード→VM 往復実行テスト追加

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **標準 I/O `%direct-call` の未ディスパッチ**: `180b_scheme_isel.scm` の `%direct-call` はユーザ定義関数・`weak-fns`・`setjmp`/`longjmp`/`san_trap` のみを扱い、`proteus_fn_display` / `proteus_fn_newline` / `proteus_fn_write` / `proteus_fn_port_*` 等をすべて `(scm-unimpl-slow! ...)` へ落としていた。
2. **`scm-run-main!` の戻り値破棄と文字タグ不一致**: `180_backend_scheme.scm` と `180c_scheme_high.scm` は `PROTEUS_PRINT_RESULT=1` 以外の経路で `(exit 0)` を呼んでいたため、`proteus-vm.wasm` 等で最終評価値（例: `55`）が `0` になっていた。また `scm-print-value` が文字タグを `15` と誤認していた（正しくは `14`、[value_repr.scm](../../../../src/core/value_repr.scm) 準拠）。
3. **Playground UI の実行導線欠如**: `#pg-panel-codegen` に生成コードの Copy / Download はあったが、`proteus-vm.wasm` へそのまま投入して実行するボタンがなかった。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `display`/`newline` 等の I/O を除いた純計算コードのみを実行する。
* **恒久対策 (Permanent Fix)**: Scheme バックエンドの `%direct-call` に標準 I/O ランタイムディスパッチを追加し、リニアメモリ上のヒープ値（string/pair/vector/bytevector）を安全にデコード（深さ上限 16、CWE-674 対策）して出力・返却する。あわせて Playground UI に「VM で実行 / Run in VM」ボタン（CSP 準拠・非破壊実行）を追加し、ネイティブ＋Wasm E2E テストで往復検証を恒久化した。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1307-scheme-backend-vm-exec-and-ui`

1. `180a_scheme_runtime.scm` に `scm-decode-val`/`scm-decode-value`・I/O シム・文字タグ `14` 修正を追加する。
2. `180b_scheme_isel.scm` に `*scheme-direct-call-runtime*` ディスパッチを追加する。
3. `180_backend_scheme.scm` / `180c_scheme_high.scm` の `scm-run-main!` を修正し、`(scm-decode-value res)` を返却する。
4. `site/playground.html` / `site/playground.js` に `#pg-codegen-exec-vm` ボタンを追加し、`proteus-vm.wasm` で生成コードを非破壊実行できるようにする。
5. `test_scheme_backend_s1.sh` / `test_proteus_codegen_preview_wasm_e2e.sh` / `test_playground_site_e2e.sh` に往復実行テストを追加する。
6. ブートストラップ・全関連スイート・Wasm サイズ予算・Playground/公開ハッシュ再同期を検証する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `fib(10)` + `display` + `newline` を含むユーザ再現コード（および `write`/`write-char`/list/vector/bytevector/bool/`'()`）を `scheme`/`scheme-high` で生成し、`bin/proteus-vm` と `proteus-vm.wasm` の両方で `1 + 1 = 2\nfib(10) = 55\n` と戻り値 `55` を返すこと
- [x] 純計算 `fib(10)` の生成コードが `proteus-vm.wasm` で `0` ではなく `55` を返すこと
- [x] Playground UI に `#pg-codegen-exec-vm`（JA: `VM で実行` / EN: `Run in VM`）が表示され、CSP 違反なく生成コードを実行できること
- [x] `test_scheme_backend_s0`〜`s15`、`test_backend_5way_diff`、`test_proteus_codegen_preview_wasm_e2e`、`test_playground_site_e2e` が PASS すること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2-modular == stage3-modular`、新規 `SAST-SELFHOST-*` 警告 `0`）、`check_scheme_no_diff`（`0 diff`）、`verify_public_claims.py`、`verify_pages_site.py`、`bash .githooks/pre-commit` が PASS し、`build/proteus-codegen-preview.wasm <= 7.10 MiB` を維持すること

---

## 7. 検証結果 / Verification Summary
- **3-stage self-hosting bootstrap (`JOBS=2 ./bootstrap.sh`)**:
  - `stage2-modular == stage3-modular` bit-exact fixed point (`bin/proteus-boot` SHA-256: `9a27093fa6f33d3c7da100bd93c3997c36fb4a0e888ab10adf1164393e417f6e`)
  - 新規 `SAST-SELFHOST-*` 警告 in `180*.scm`: `0`
- **Scheme バックエンド・5-Way Differential スイート**:
  - `test_scheme_backend_s0`: `17/17 unit + 36/36 E2E PASS`
  - `test_scheme_backend_s1`: `17/17 unit + 42/42 E2E PASS`（新規 `io-vm/scheme` / `io-vm/scheme-high` 含む）
  - `test_scheme_backend_s2`: `66/66 PASS`
  - `test_scheme_backend_s3`: `22/22 unit + 67/67 E2E PASS`
  - `test_scheme_backend_s15`: `21/21 unit + 39/39 E2E PASS`
  - `test_backend_5way_diff`: `24/24 + 5/5 negative self-tests PASS`
- **Wasm・Playground・公開クレーム・静的ゲート**:
  - `build/proteus-codegen-preview.wasm`: `7,264,847 B` (`6.93 MiB <= 7.10 MiB` 予算内)
  - `test_proteus_codegen_preview_wasm_e2e`: `6/6 PASS`（純計算 `fib(10)->55`、ユーザ再現 I/O `1 + 1 = 2\nfib(10) = 55\n\x1f55`、`write`/`write-char`/`#t`/`#f`/`()`/list/vector/bytevector `-> 99`）
  - `test_playground_site_e2e`: `4/4 PASS`（DOM ID `208/208`、`#1307` round-trip + UI ボタン、HTTP 200 on all 25 assets）
  - `check_scheme_no_diff`: `0 diff lines`（`runtime_smoke` + `arith_control`）
  - `verify_symtab_collisions` (`0` collisions) / `test_r7rs_traceability` / `verify_kernel_boundary` / `verify_zero_gauche` / `lint_sexpr` (`698` files) / `test_lint_sexpr` (`27` tests) / `verify_wasm_stubs_parity` / `verify_public_claims.py` / `verify_pages_site.py`: 全て `PASS`
