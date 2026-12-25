---
ID: 1245
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-25
---

# [BUG/SEC] Playground: Wasm VM・コンパイラでの継続（`call/cc`）未動作および R7RS 準拠テスト失敗・リンク不足の修正 (ID: 1245)

## 1. 概要 / Summary
Browser Playground の両 Scheme 実行系（`site/playground-assets/proteus-vm.wasm` および `site/playground-assets/proteus-compiler.wasm`）において、`RuntimeError: unreachable` トラップを起こしていた第一級継続（`call/cc` / `call-with-current-continuation`）および `dynamic-wind`・`raise-continuable`・Wasm 標準ライブラリリンク不足・R7RS 準拠不具合を修正・検証し、完了した。

### 最終検証結果サマリー

#### (1) `proteus-vm.wasm`（`7,687,335 B` / `7.33 MiB < 8 MiB`、4 imports）
- **`tests/r7rs/r7rs_tests.scm` 全 20 セクション実測**: **991 passed, 19 既知非ブロッキング差分, 0 Wasm traps, 0 hangs**（`test_playground_r7rs_wasm` で自動回帰ガード化）。
  - 完全 PASS（13）: `4.1` (27/27), `5` (15/15), `6.1` (25/25), `6.3` (18/18), `6.4` (65/65), `6.5` (17/17), `6.6` (79/79), `6.8` (43/43), `6.9` (39/39), `6.10` (**34/34**), `6.11` (**30/30**), `6.12` (4/4), `6.13` (**63/63**)。
  - 有界終了（1）: `6.2 Numbers`（`single-float-epsilon` の bignum 倍増ループを `*bignum-fuel-limit-hook*` で **752ms** にて安全停止）。
  - 既知非ブロッキング差分（6）: `4.2` (73/74), `4.3` (23/25), `6.7` (129/130), `Read syntax` (87/93), `Numeric syntax` (209/216), `6.14` (11/13: Wasm サンドボックス `PATH`/`.`)。
- **`tests/r7rs/test_call_cc.scm` 全シナリオ**: Wasm VM（Group 11）およびネイティブ `bin/proteus-vm`（22/22 PASS、Test 7 コルーチン含む）ともに完全 PASS。

#### (2) `proteus-compiler.wasm`（`9,217,607 B` / `8.79 MiB < 10 MiB`、4 imports）
- **Group 10 & `test_playground_r7rs_wasm` 13 プローブ全 PASS**:
  - 脱出 `call/cc` (`41`), 通常 `call/cc` (`42`), ネスト `call/cc` (`15`), `call/cc`+`values` (`30`), `dynamic-wind` 脱出 (`99`) / 通常 (`111`)
  - `raise-continuable` (`42`), `delay`/`force` (`84`), `make-parameter`/`parameterize` (`42`), `abs` (`42`), `(apply + ...)` (`20`), `(apply + 3)` `guard` 捕捉 (`77`)
  - マルチショット `call/cc`: `guard` 配下はトラップ 0・`rc=99` で R7RS エラー捕捉、裸（非 `guard`）実行は `stderr` へ `"Error: Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode"` を出力し、`site/playground-worker.js` → `site/playground.js` の VM 切替案内（`fallbackVmBtn`）へ連携。

#### (3) ネイティブ・セルフホスティング回帰確認
- `make test_r7rs_aot`（`cng --pure-aot --strict`）: **923 / 923 PASS (0 FAIL, 0 ERROR, 0 TIMEOUT)**
- `make test_exceptions` (11/11), `make test_values` (17/17), `make test_call_cc` (22/22)
- `make verify_zero_gauche lint_sexpr test_lint_sexpr check_scheme_no_diff`: PASS（`668` files balanced、`27` lint tests、`0 diff lines`）
- `./bootstrap.sh`（3-Stage Modular）: **`stage2-modular == stage3-modular`**（SHA-256: `ae6a6f98ceee4459c46bf44576d3628b5f002cb3c01fa6988a114e5e456dc24d`、全 14 モジュール・`proteus_kernel_stdlib.{s,o}` ビット完全一致）

---

## 2. 主な変更ファイル / Scope and Affected Files
- [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm):
  - VM ネイティブ第一級継続 `%vm-continuation`（12 スロット・`stack`/`frames` ディープコピー・上限強制）、`OP_CALL`/`OP_TAIL_CALL` 直接ディスパッチ、epoch トランポリン、`%vm-wind-to`、多値ラッパ `%vm-mv`、VM コンパイル済み `dynamic-wind`/`call-with-values`
  - `%vm-export-arg-deep` メモ化による `(apply eqv? (list g g))` クロージャ同一性保持（`(#t #t #t #t)`）
  - `*vm-mv-host-syms*` 多値ホストブリッジ（`exact-integer-sqrt` 等）
  - `%vm-try-expand-top-macro` によるトップレベルマクロ展開結果の VM 実行
  - 共有 `%vm-foreign-apply`（`vm-closure?` / `vm-continuation?` / `*vm-callcc-prim*`）
  - VM ユーザー環境限定 `cp >= 256` UTF-8 補助平面 I/O ヘルパー（`%vm-list->string`, `%vm-string`, `%vm-read-char`, `%vm-peek-char`, `%vm-write-char`）— ホスト `vm_wasm_main.scm` / `reader.scm` やネイティブ AOT フラット文字列セマンティクスへの二重エンコード副作用を回避
- [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm): `%vm-uses-dynamic-macro?` から `call/cc`・`call-with-current-continuation` を除外
- [lib/core/exception.scm](../../../../lib/core/exception.scm): `%wasm-cc-escape` / `%vm-cont-invoke` の透過再送出
- [lib/core/list.scm](../../../../lib/core/list.scm): `%apply-check-proper-list` 追加（不正リスト `apply` での Wasm OOB トラップ防止）
- [lib/core/eval.scm](../../../../lib/core/eval.scm): `%eval-call-with-values` による `%vm-mv` アンラップ（`define-values`/`let-values`/`let*-values`）
- [lib/core/bignum.scm](../../../../lib/core/bignum.scm): `*bignum-fuel-limit-hook*` / `%bignum-charge-fuel!` による fuel 消費・256 limb 上限（CWE-400）
- [lib/core/wasm_continuation.scm](../../../../lib/core/wasm_continuation.scm): Wasm32 脱出 `call/cc`・`dynamic-wind`・多値・マルチショット再突入時の明示 R7RS エラー（非 `guard` 時 `stderr` 出力）
- [lib/core/wasm_stdlib_shims.scm](../../../../lib/core/wasm_stdlib_shims.scm): Wasm32 stdlib 用 `(define (abs x) (%math-abs x))`
- [mk/sources.mk](../../../../mk/sources.mk): `WASM_STDLIB_SRCS` から `lib/core/continuation.scm` を除外し、`wasm_continuation.scm`, `promise.scm`, `parameter.scm`, `wasm_stdlib_shims.scm` を追加
- [src/frontends/scheme/029_desugar_dynamic.scm](../../../../src/frontends/scheme/029_desugar_dynamic.scm): Wasm ターゲットでの `with-exception-handler` → `%r7rs-with-exception-handler`
- [src/frontends/scheme/029b_desugar_boxing.scm](../../../../src/frontends/scheme/029b_desugar_boxing.scm)・[src/frontends/scheme/030_desugar.scm](../../../../src/frontends/scheme/030_desugar.scm): `desugar-eta-expand-value-prims-with` を `desugar-nonfused-all` へ統合（`(apply + ...)` 等の第一級プリミティブ解決）
- [site/playground-worker.js](../../../../site/playground-worker.js)・[site/playground.js](../../../../site/playground.js): 実行時トラップ時の `stderr` 診断転送と `fallbackVmBtn` 案内
- [tests/backend/test_proteus_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_vm_wasm_e2e.sh)（Group 11）・[tests/backend/test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)（Group 10）・[tests/backend/test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh)（新設）・[mk/test_compiler.mk](../../../../mk/test_compiler.mk)・[Makefile](../../../../Makefile)

---

## 3. 設計上の判断・ハマりポイントの記録
1. **`lib/core/port.scm` `port-write-char` への直接 UTF-8 化は回避**: `vm_wasm_main.scm` / `wasm_compiler_main.scm` 等が生 UTF-8 バイト（`>= 128`）を `open-output-string` へコピーするため二重エンコードとなり、`proteus-vm.wasm` `6.7`/`6.9` および `test_r7rs_aot` で 26 件のリグレッションが発生した。コア 4 ファイル（`string.scm`, `port.scm`, `reader.scm`, `026_desugar_constructors.scm`）を `HEAD` に戻し、VM ユーザー環境（`%vm-make-global-env`）でのみ `cp >= 256` UTF-8 ヘルパーを提供することで、`proteus-vm.wasm` `6.13` 63/63 と `test_r7rs_aot` 923/923 を両立させた。
2. **Wasm32 裸マルチショット `call/cc`**: `(guard ...)` は `%with-handler` を直接使用し `*r7rs-handler-stack*` を積まないため、非 `guard` 時の `stderr` 出力＋`site/playground-worker.js` での捕捉転送でブラウザ UX を確保した。

---

## 4. 検証ゲート結果 / Verification Results
| ゲート | 結果 |
| :--- | :--- |
| `make test_proteus_vm_wasm_e2e` | PASS (11/11 groups + 2 Playground snippets, `7,687,335 B`, 4 imports) |
| `make test_proteus_net_vm_wasm_e2e` | PASS (5/5 groups, `4,399,952 B`, 4 imports) |
| `make test_proteus_compiler_wasm_e2e` | PASS (10/10 groups, `9,217,607 B` / `8.79 MiB`, 4 imports) |
| `make test_playground_r7rs_wasm` | PASS (VM 20 sections: 991 pass, 0 traps, 6.2 bounded 752ms; Compiler 13/13 probes) |
| `make test_playground_site_e2e` | PASS (4/4 groups, DOM `206/206`, HTTP 200×23, zero-CLS `384==384`) |
| `python3 scripts/verify_pages_site.py` | PASS |
| `make verify_wasm_stubs_parity` | PASS (17 + 23 + 3 stubs + 10 slim passes) |
| `make test_r7rs_aot` | PASS (`923/923`, 0 FAIL, 0 ERROR, 0 TIMEOUT) |
| `make test_exceptions` / `test_values` / `test_call_cc` | PASS (`11/11` / `17/17` / `22/22`) |
| Native `bin/proteus-vm` `test_call_cc.scm` | PASS (`22/22`, Tests 1–7) |
| `make verify_zero_gauche lint_sexpr test_lint_sexpr check_scheme_no_diff` | PASS (`668` balanced, `27` lint tests, `0 diff lines`) |
| `./bootstrap.sh` (3-Stage Modular) | PASS (`stage2-modular == stage3-modular`, SHA-256 `ae6a6f98ceee...`) |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `proteus-vm.wasm` で [tests/r7rs/test_call_cc.scm](../../../../tests/r7rs/test_call_cc.scm) 全 6 テスト（単純脱出・通常復帰・ネスト・マルチショット再突入・`dynamic-wind` 脱出/再突入・多値 `call/cc`）が 100% PASS すること
- [x] `proteus-vm.wasm` で `r7rs_tests.scm` の `6.10 Control Features`（34/34）・`6.11 Exceptions`（30/30）・`6.1 Equivalence`（25/25）・`6.13 Input and output`（63/63）がトラップ 0・PASS となり、`6.2 Numbers` がハングせず bounded（752ms）に終了すること
- [x] `proteus-compiler.wasm` で脱出 `call/cc`（`dynamic-wind` 含む）・`raise-continuable`（`42`）・`delay`/`force`・`make-parameter`/`parameterize`・`abs`・`(apply + ...)` がコンパイル＆実行 PASS し、マルチショット `call/cc` は `guard` 配下で明示 R7RS エラー、非 `guard` でも `stderr` へ明示メッセージを出力すること
- [x] `proteus-vm.wasm`（`7,687,335 B < 8 MiB`）・`proteus-compiler.wasm`（`9,217,607 B < 10 MiB`）が 4-import ホワイトリストおよび `WebAssembly.validate` を満たし、`site/playground-assets/` と同期されていること
- [x] `make test_proteus_vm_wasm_e2e`、`make test_proteus_compiler_wasm_e2e`、`make test_playground_r7rs_wasm`、`make test_playground_site_e2e`、`python3 scripts/verify_pages_site.py`、`make verify_wasm_stubs_parity`、`make test_exceptions`、`make test_values`、`make test_call_cc`、`make test_r7rs_aot`（923/923）、`make check_scheme_no_diff`（0 diff）、`make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、および `./bootstrap.sh`（`stage2 == stage3`）が全件 PASS すること
