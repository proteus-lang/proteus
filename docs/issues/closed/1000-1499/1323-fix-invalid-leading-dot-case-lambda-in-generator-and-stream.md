---
ID: 1323
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-28
---

# [BUG/SEC] GitHub Actions test_srfi_extended (test_srfi_190) で lib/core/generator.scm（および stream.scm）の先頭ドット ( . args) により read-error が発生する (ID: 1323)

## 1. 概要 / Summary
GitHub Actions の `make -j4 test_srfi_extended`（[run 52291373858 / job 161715494671](https://github.com/proteus-lang/proteus/actions/runs/52291373858/job/161715494671)）にて、`test_srfi_190` が以下の `read-error` で失敗した。

```text
=== Running test_srfi_190 across 6 interpreter modes + AOT ELF (#1216) ===
make: *** [mk/test_runtime.mk:1657: test_srfi_190] Error 1
*** ERROR: unhandled exception: (read-error "read: unexpected '.' at start of list" "lib/core/generator.scm")
FAIL: ./bin/proteus tests/srfi/test_srfi_190.scm
```

リポジトリ全体（`lib/`・`src/`・`tests/`・`scripts/`）を横展開調査した結果、同じ非 R7RS 構文 `( . <rest>)` は以下の **2 ファイル・計 7 箇所** のみに存在していた。

| ファイル | 行 | 定義名 | 現行（不正） | 修正後（R7RS 準拠） |
| :--- | :---: | :--- | :--- | :--- |
| [generator.scm](../../../../lib/core/generator.scm) | L28 | `generator` | `(( . args)` | `(args` |
| [generator.scm](../../../../lib/core/generator.scm) | L33 | `circular-generator` | `(( . args)` | `(args` |
| [generator.scm](../../../../lib/core/generator.scm) | L226 | `gcons*` | `(( . args)` | `(args` |
| [generator.scm](../../../../lib/core/generator.scm) | L249 | `gappend` | `(( . gens) (%gappend-list gens))` | `(gens (%gappend-list gens))` |
| [stream.scm](../../../../lib/core/stream.scm) | L224 | `stream-constant` | `(( . objs)` | `(objs` |
| [stream.scm](../../../../lib/core/stream.scm) | L274 | `stream-append` | `(( . strms)` | `(strms` |
| [stream.scm](../../../../lib/core/stream.scm) | L417 | `stream-zip` | `(( . strms)` | `(strms` |

さらに先頭ドット修正後の `test_srfi_190`（および `test_srfi_extended` 全 21 スイート）を実行したところ、VM / Tiered JIT 実行系に潜在していた以下 4 件の連動不具合が顕在化したため、本 Issue にて一括修正した。

---

## 2. 影響範囲と修正ファイル / Scope and Modified Files
- [x] [generator.scm](../../../../lib/core/generator.scm)（L28, L33, L226, L249 の 4 箇所修正）
- [x] [stream.scm](../../../../lib/core/stream.scm)（L224, L274, L417 の 3 箇所修正）
- [x] [lint_sexpr_core.scm](../../../../scripts/lint_sexpr_core.scm)（Pass 1 `%lint-pass1-bv` および Pass 2 `read-list` へ先頭ドットリスト拒否ルールを追加）
- [x] [test_lint_sexpr.scm](../../../../tests/compiler/test_lint_sexpr.scm)（先頭ドットリストの正例／負例単体テスト追加、29/29 PASS）
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)（VM ネイティブ `for-each`/`map`、`%vm-expand-walk` によるネストした純粋 `syntax-rules` 事前展開とライブラリ本体展開、重複 `(car bail-box)` 読取回避、空 tail による `epoch-tails-box` 退避抑止、`%vm-mv-host-proc?` による正規化済み複数値ホスト手続き認識）
- [x] [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)（`%vm-desugar-case-lambda` の `clause-body-expr` をホスト `apply` 経由からインライン `let*`/`let` 分配束縛へ置換し、同一 VM epoch を維持）
- [x] [jit.scm](../../../../src/driver/jit.scm)（`run-tiered-jit-execute-ubc` を `%vm-install-eval-hooks!` + `%vm-eval-forms-batched` に統合し、未使用の `%tiered-uses-dynamic-macro?` を削除）
- [x] [eval.scm](../../../../lib/core/eval.scm)（`%build-scheme-hash-table-bindings` / `%build-scheme-list-bindings` のクロージャ実体をキャッシュ化し、各 import には独立した束縛セルのコピーを返すことで `eq?` 同一性を保証）
- [x] [reader.scm](../../../../lib/core/reader.scm)（L688：R7RS §7.1.2 準拠のため **緩和せず厳格維持**）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

### 3.1 Root Cause 1: 非 R7RS 先頭ドット `case-lambda` 節と Linter 検査漏れ
1. [generator.scm](../../../../lib/core/generator.scm)（4 箇所）および [stream.scm](../../../../lib/core/stream.scm)（3 箇所）の `case-lambda` 節が、標準 R7RS の裸レスト引数 `(args ...)` ではなく不正な `(( . args) ...)` で記述されていた。
2. [reader.scm](../../../../lib/core/reader.scm) L688 は R7RS §7.1.2 に準拠し、先頭ドットを正当に拒否していた。
3. [lint_sexpr_core.scm](../../../../scripts/lint_sexpr_core.scm) の Pass 1（`%lint-pass1-bv`）は括弧バランスのみを検査し、Pass 2（`read-list`）も先頭 `DOT` を黙って受理していた。

### 3.2 Root Cause 2: VM / Tiered JIT でのマクロ・高階手続き・`case-lambda` による VM epoch 分断
先頭ドット修正後、`./bin/proteus` と `./bin/proteus-vm` で `test_srfi_190` が失敗した（`--no-jit` / `--mode=eval` / `proteus-cng` / AOT ELF は PASS）。原因は以下の複合要因であった：
1. **ネストした `syntax-rules` マクロの未展開**: `%vm-try-expand-top-macro` が先頭位置のみ展開していたため、`(let ((g (coroutine-generator (yield 42)))) ...)` や `(define-coroutine-generator ...)` がホスト `eval` へフォールバックし、ホストクロージャ→VM `yield` で別 epoch `E2` が生成されて `call/cc` 継続が破綻していた。
2. **Tiered JIT 実行ループの未統合**: [jit.scm](../../../../src/driver/jit.scm) の `run-tiered-jit-execute-ubc` がトップレベル式ごとに個別に `vm-run` を呼び、`(%vm-cont-invoke ...)` トランポリンを持っていなかった。
3. **ホスト `for-each` / `map` と `case-lambda` の `apply`**: `(for-each yield xs)` や `generator->list`（`case-lambda` がホスト `apply` へ脱糖）が VM epoch を跨いで再突入し、継続 epoch を分断していた。
4. **`epoch-tails-box` の空 tail 汚染（Wasm E2E Group 12 `rInf` で検出）**: `%vm-record-epoch-tail!` が空 `tail`（`'()`）も記録していたため、1024 反復目で有効な継続 epoch エントリが退避・消失していた。
5. **ホスト複数値手続きのクロージャ同一性（`test_srfi_225` で検出）**: `%build-scheme-hash-table-bindings` が import ごとに新規クロージャを割り当てていたため、`(srfi 225)` の `hash-table-dto` が参照する `hash-table-pop!` が `glob-env` の `hash-table-pop!` と `eq?` 一致せず、複数値 `(values k v)` が単一値に落ちていた。

---

## 4. 実施した恒久対策 / Implemented Fixes
1. **[generator.scm](../../../../lib/core/generator.scm)（4 箇所）・[stream.scm](../../../../lib/core/stream.scm)（3 箇所）**: `(( . <rest>)` を裸レスト引数 `(<rest>` へ修正。
2. **[lint_sexpr_core.scm](../../../../scripts/lint_sexpr_core.scm) / [test_lint_sexpr.scm](../../../../tests/compiler/test_lint_sexpr.scm)**: Pass 1 `%lint-pass1-check-leading-dot` と Pass 2 `read-list` 先頭 `DOT` 拒否を追加し、正例（`(...)`, `(.5)`, `(.foo)`, `(a . b)`, 文字列・文字・コメント内）・負例テストを追加。
3. **[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)**:
   - `%vm-make-global-env` と `%vm-build-scheme-base-overrides` に VM ネイティブ `for-each` / `map` を追加。
   - `%vm-try-expand-top-macro` を `%vm-expand-walk` によるネストした純粋 `syntax-rules` 事前展開へ一般化し、`%eval-set-library-body-eval-hook!` でも展開を試行。
   - AOT の重複 `(car bail-box)` 読取に伴うスタック・スロット再利用バグを回避するため、各 walker の再帰後冗長チェックを削除し、`(car steps-box)` も入口で 1 回のみ読取るよう整理。
   - `%vm-record-epoch-tail!` に `(if (pair? tail) ...)` ガードを追加し、空 tail による継続退避を抑止。
   - `%vm-mv-host-proc?` が正規化済み `%build-scheme-hash-table-bindings` / `%build-scheme-list-bindings` から `hash-table-pop!`, `car+cdr`, `split-at`, `partition`, `span`, `break` を収集するよう更新。
4. **[bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)**: `%vm-desugar-case-lambda` の `clause-body-expr` を fresh gensym を用いたインライン `let*`/`let` 分配束縛に書き換え、ホスト `apply` 呼び出しを排除。
5. **[jit.scm](../../../../src/driver/jit.scm)**: `run-tiered-jit-execute-ubc` を `%vm-install-eval-hooks!` + `%vm-eval-forms-batched` に統合し、重複ヘルパー `%tiered-uses-dynamic-macro?` を削除。
6. **[eval.scm](../../../../lib/core/eval.scm)**: `*eval-hash-table-bindings-cache*` / `*eval-list-bindings-cache*` と `%eval-copy-binding-cells` を追加し、同一手続きオブジェクト・独立束縛セルを実現。

---

## 5. 検証結果サマリー / Verification Summary

| コマンド / スイート | 結果 | 備考 |
| :--- | :---: | :--- |
| `make verify_zero_gauche` | PASS | 0 Gauche 依存 |
| `make lint_sexpr` | PASS | 702 ファイル括弧整合・先頭ドット 0 件 |
| `make test_lint_sexpr` | PASS | 29/29（新規正例・負例テスト含む） |
| `make -j4 jit cng vm` | PASS | `bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm` 正常リンク |
| `make test_srfi_190` | PASS | 全 6 インタプリタモード + AOT ELF（各 `31 passed, 0 failed`） |
| `make test_srfi_225` | PASS | 全 6 インタプリタモード + AOT ELF |
| `make -j4 test_srfi_extended` | PASS | 全 21 SRFI スイート × 6 インタプリタモード + AOT ELF |
| `make test_srfi_41_streams` | PASS | 37/37 |
| `make test_list_queue_lseq` | PASS | 38/38 |
| `make test_r7rs_vm_cng` | PASS | 923/923（3 エンジン完全一致） |
| `make test_r7rs_jit_cng` | PASS | 923/923（4 エンジン完全一致 + Issue #1063 回帰 PASS） |
| `make test_r7rs_traceability` | PASS | 202 `.sld`, 86 `.scm` |
| `make check_scheme_no_diff` | PASS | 0 diff lines（baseline `5eeaa5b`） |
| `make verify_kernel_boundary` | PASS | `nm zero-embed: 0` |
| `make verify_compiler_kernel_boundary` | PASS | 0 Layer 1 symbols |
| `make verify_wasm_stubs_parity` | PASS | 21 / 30 / 3 シグネチャ + 11 slim passes 一致 |
| `build/proteus-vm.wasm` Group 12 & Playground E2E | PASS | `7,446,484 B`, 4 imports, Group 1–12（11f 除く）& Playground snippet 2 件 PASS |
| `bash .githooks/pre-commit` | PASS | Gate 1/3–3/3 全通過 |

### 確認された既存の無関係事項（本 Issue 範囲外）
- `tests/srfi/test_generator.scm:146`: 初期コミット `7c97d3f` からのリネーム漏れ（`Expected: proteus, Actual: ulisp`、他 52/53 項目は PASS）。
- `tests/backend/test_proteus_vm_wasm_e2e.sh:330`（Group 11f）: `#1304`（`468b2a2`）での IEEE-754 binary64 flonum 化により `(do ((eps 1.0 (* eps 2.0))) ((= eps (+ eps 1.0)) eps))` が燃料枯渇前に `9007199254740992.0`（$2^{53}$）で正当に終了する（変更前の `site/playground-assets/proteus-vm.wasm` でも同様に発生）。
- AOT コンパイラで同一関数内の呼出を跨いで `(car box)` を 2 回読むと、2 回目が先行する `(pair? xs)` 等のスタック・スロットを参照し得る潜在不具合を `interp_vm_gc.s` にて確認（`bytecode_vm.scm` 側では単一読取で回避済み）。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `lib/core/generator.scm`（L28, L33, L226, L249）および `lib/core/stream.scm`（L224, L274, L417）の計 7 箇所を裸レスト引数節へ修正済み
- [x] `lib/core/reader.scm` L688 の厳格拒否を変更せず維持済み
- [x] `make test_srfi_190` および `make -j4 test_srfi_extended`（21 SRFI スイート × 6 インタプリタモード + AOT ELF）が 100% PASS
- [x] `scripts/lint_sexpr_core.scm` の Pass 1 / Pass 2 先頭ドット拒否と `tests/compiler/test_lint_sexpr.scm` 正例・負例テスト（29/29）および `make lint_sexpr`（702 ファイル）が PASS
- [x] `make verify_zero_gauche`・`make test_r7rs_traceability`・`make check_scheme_no_diff`（0 diff）・`bash .githooks/pre-commit` が PASS
- [x] `test_r7rs_vm_cng` / `test_r7rs_jit_cng`（全エンジン 923/923）および `build/proteus-vm.wasm` Group 12（`rInf` CWE-400 fuel bound）が PASS
