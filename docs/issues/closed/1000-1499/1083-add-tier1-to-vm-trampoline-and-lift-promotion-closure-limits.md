---
ID: 1083
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-17
---

# [FEAT/ENH] Tier-1 → VM コールバック（呼び戻しスタブ）導入による高階関数・未昇格 callee の昇格 (ID: 1083)

## 1. 概要 / Summary

先行の [Issue #1091](./1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md) および [Issue #1092](./1092-review-tier1-promotion-minimum-size-condition.md) により、トップレベル非キャプチャクロージャの推移昇格バグが解消し、Suite 2 の昇格数は `119 → 175`（`callee-captured: 154 → 0`）へ増加した。しかし依然として、高階関数呼び出し（仮引数クロージャの適用）や BFS 閉包上限（`max-nodes` / `max-fns` / `callee-meta-missing`）を超える被呼び出し先を含む関数は Tier-0 VM に取り残されている。

### 実測ベースライン（`2026-12-17`、#1092 完了後）
- **`closure(1M)`**（`(define (iter n f acc) (if (= n 0) acc (iter (- n 1) f (f acc))))` + `(lambda (x) (+ x 1))`、3 回試行中央値）:
  - `bin/proteus --mode=tiered`: **`232.05 ms`**（`promotions=0 dispatches=0`, `[Tiered JIT Rejects] total=2 meta-missing=1 too-small=1`）
  - `bin/proteus-vm`: **`226.86 ms`**
  - `bin/proteus-cng --cng-whole-module`: **`18.48 ms`**
  - `Gauche (gosh)`: **`34.51 ms`**
- **Suite 2**（`build/compiler_driver_in.scm` 93,493 B → x86-64 `.s` 697,962 B、5 回試行中央値）:
  - `bin/proteus --mode=tiered (th=8192)`: **`13.680 s`**（Peak RSS `297.8 MiB` vs Gauche `9.315 s` = `1.47x`）
  - `[Tiered JIT Stats]`: `promotions=175 dispatches=11922275 tier2-promotions=137 tier2-dispatches=11819021 code-bytes=1257298`
  - `[Tiered JIT Rejects]`: `total=378 meta-missing=245 too-small=23 node-limit=43 fn-limit=6 callee-meta-missing=24 callee-unsafe-extern=10 compile-error=25 invalidated=2`
- **退行監視マイクロベンチ（`#1092` Cond A）**: `fib(36)` `125.50 ms`（#1083 当初 `115.94 ms`）、`loop(100M)` `182.60 ms`（当初 `182.01 ms`）。

### アーキテクチャ方針（バックエンド変更不要の Pure Scheme ホスト公開トランポリン）
現行の `any-allocs? = #t`（`tier1-host-gc? = #t`, `gc-mode = 'all`）でコンパイルされる Tier-1 スラブは、既にホスト Proteus のスタック・ヒープポインタ `r12`・`proteus_heap_limit`・`proteus_alloc_slow_trampoline`・保守的 GC スタック走査（`141_backend_x86_gc.scm` `.L_gc_dual_sm_not_found`）・`proteus_handler_chain`（`%raise` は `r12` 非破壊）をそのまま共有している。したがって **`src/backends/x86_64/` や `src/lir/` へのアセンブリスタブ追加は一切不要**であり、既存の `%cng-env-ref` と同型で Pure Scheme ホスト関数 `%vm-tier1-upcall-{0,1,2,3,n}` を `proteus_host_export_table` へ公開する方式を採用する：

1. **高階呼び出しの Tier-1 昇格**: `%vm-tier1-collect-callees-ctx` でレキシカル束縛変数（仮引数・局所変数）および複合式ヘッドの関数適用を許可し、`compile_and_go.scm` 側で `(%vm-tier1-upcall-{0,1,2,3,n} fn arg ...)` へ書き換えてホストトランポリンを呼び出す。callee が非アロケート昇格済み Tier-1 VM クロージャの場合は、`%vm-tier1-upcall-*` 内で VM ディスパッチを経由せず直接 `arg-buf` 書込＋`%jit-call-raw1` する超高速経路を通過し、アロケート／キャプチャ済みクロージャ／ホスト手続きの場合は `vm-apply-closure-*` または `%vm-export-arg` へ安全にフォールバックする。
2. **未インライングローバル VM callee の単体昇格フォールバック**: `%cng-collect-tier1-closure` の BFS 中に `callee-meta-missing`・`fn-limit`・callee 側 `node-limit`/`gvar-limit` に遭遇した非キャプチャ VM callee を、インライン展開せずライブセル経由 `(%vm-tier1-upcall-k (cdr (%cng-env-ref idx)) ...)` へ逃がし、呼び出し元を単体昇格させる（`set!` による再定義もライブセル参照で即追従する）。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1031: 階層型 JIT 実装 (Closed)](./1031-implement-tiered-jit-from-bytecode-vm-to-cng-native.md)
  - [Issue #1078: Tiered JIT 昇格カバレッジ拡大 (Closed)](./1078-expand-tiered-jit-promotion-coverage-for-bootstrap-compiler.md)
  - [Issue #1082: Tiered JIT 既定モード切替 (Closed)](./1082-switch-proteus-jit-default-mode-from-trace-to-tiered.md)
  - [Issue #1088: Fast-Compile Tier / 3-Tier 昇格 (Closed)](./1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit.md)
  - [Issue #1091: Suite 2 ベースライン固定と Tier-1 昇格拒否診断 (Closed)](./1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md)
  - [Issue #1092: Tier-1 昇格における極小関数除外条件の精査・推移昇格修正 (Closed)](./1092-review-tier1-promotion-minimum-size-condition.md)
  - [Issue #1084: キャプチャ済みクロージャ昇格 ＆ OSR (関連・後続)](../../1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)
  - [benchmarks/bench_suite2.py](../../../../benchmarks/bench_suite2.py)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `%vm-tier1-upcall-{0,1,2,3,n}`（高速非アロケート Tier-1 直接呼出経路＋インライン燃料検査含む）＆ `%vm-tier1-upcall-slow-{0,1,2,3}`、実行コンテキストボックス（`*vm-tier1-upcall-glob-env*`, `*vm-tier1-upcall-fuel-box*`, `*vm-tier1-upcall-has-fuel?*`, `*vm-tier1-upcall-depth*`, `*vm-tier1-upcalls*`）、`%vm-run-core` での退避・設定・復元 ＆ `CALL`/`TAILCALL` 燃料同期
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) — `%vm-tier1-collect-callees-ctx`: ローカル束縛変数（`bound-vars` かつ非 `loop-vars`）および複合式ヘッドの関数適用を許可し、`'%tier1-allocs` ＋ `'%tier1-upcall` フラグ・`has-upcall?` メタを付与
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `%cng-tier1-rewrite-upcalls` AST 書換パス、`%cng-collect-tier1-closure` での未インライングローバル VM callee 向けライブセル upcall フォールバック（上限 16 個）、`%cng-promote-vm-proto-with-tier!` での書換適用および強制 `any-allocs? = #t`、`%cng-register-live-val!` 64 エントリ超過リサイズ時の AOT CSE 回避修正
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — keep-list（L968 付近）への `%vm-tier1-upcall-{0,1,2,3,n}` 追加（`proteus_host_export_table` 登録）、コンテキスト初期化／クリーンアップ、`--stats` `[Tiered JIT Stats]` 末尾への `upcalls=<N>` 追加
- [x] [tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) — Group 17（17.1–17.7: 高階関数昇格、キャプチャ済み引数、ホスト手続き `abs` 引数、Tier-1/VM 境界例外アンワインド・深度復元、`--fuel`/`--max-stack 512` 停止、9 引数非インライングローバル callee 単体昇格＋`set!` 再定義追従、`>64` ライブセル配列リサイズ検証）追加
- [x] [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — `closure(1M)`, `compose(1M)`, `fib(36)`, `loop_count(100M)`, Suite 2（5 回中央値＋`[Tiered JIT Stats]` / `[Tiered JIT Rejects]` 差分）を追記
- **不変領域**: `src/backends/`、`src/lir/`、および `$(PASSES)` は一切変更せず、`make check_scheme_no_diff`（0 差分）および 3 段階ブートストラップ不動点を維持した。

---

## 4. セキュリティ脅威分析 ＆ 制約 / Threat Analysis & Constraints

- **CWE-674（再帰深度超過によるネイティブスタック破壊防止）**:
  - `%vm-tier1-upcall-slow-*` で `*vm-tier1-upcall-depth*` を `+1` し、`*vm-max-call-depth*`（`--max-stack`）を超えた場合は `"proteus-vm: call stack depth limit exceeded"` でフェイルクローズする（`guard` により例外発生時も確実にデクリメント復元）。非アロケート Tier-1 葉スラブ高速経路（`not (vector-ref t1 3)`）は upcall を一切含まないことが構造的に保証されるため再帰不能。
- **CWE-400（燃料制限 `--fuel` / `with-fuel-limit` ＆ リソース上限維持）**:
  - `--fuel` 有効時は `*vm-tier1-upcall-has-fuel?* = #t` として高速経路をバイパスし、`%vm-tier1-upcall-slow-*` で共有 `fuel-box` をデクリメント・検査する。
  - 単体関数サイズ上限（`init-nodes <= max-nodes`）および 1 proto あたりの upcall グローバル callee 上限（`<= 16`）、`cng-max-code-bytes` / `cng-max-native-cache-entries` を維持する。
- **GC ＆ `r12` ヒープポインタ・例外アンワインド安全性**:
  - upcall を含む Tier-1 スラブは必ず `any-allocs? = #t`（`tier1-host-gc? = #t`, `gc-mode = 'all`）でコンパイルし、`r12` がホスト `proteus_alloc_slow_trampoline`・再入 VM 実行・例外アンワインドを通じて一貫して保護される。GC 中は `.L_gc_dual_sm_not_found` がネイティブ＋VM スタック上の生ヒープポインタを保守スキャンしてルート更新する。
- **危険ホスト外部手続隔離（CWE-829 / 継続・ファイバ安全性）**:
  - `*cng-tier1-unsafe-host-externs*`（`call/cc`, `dynamic-wind`, `socket-recv`, `thread-yield!`, `process-fork` 等）および `callee-captured`（[Issue #1084](../../1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit.md) 領域・Group 15.5 契約）は引き続き BFS で拒否し、未検証の継続捕捉やファイバ切替をネイティブスラブ内へ取り込まない。
- **型・引数境界検証（CWE-787）**:
  - `%vm-tier1-upcall-*` は `callee` が非手続きなら `"proteus-vm: attempt to call non-procedure"`、引数個数不一致なら `"proteus-vm: arity mismatch"` を発生させ、ホスト手続き呼出時は `%vm-export-arg` で `vm-closure?` 引数を安全にラップする。
- **後方互換性 ＆ 自己ホスティング制約**:
  - `[Tiered JIT Stats]` は既存フィールド順を保ち末尾に `upcalls=<N>` のみを追加する（`--stats` 未指定時はカウンタ更新ゼロ・無出力）。2 引数 `+` / `*`、第一級 `car`/`cdr` 禁止（`make lint_sexpr` PASS）、Zero Gauche 依存（`make verify_zero_gauche` PASS）を厳守する。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits`

### Step 1: ホスト公開 Upcall トランポリン実装（[src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)）
1. コンテキストボックス群を追加する：
   - `*vm-tier1-upcall-glob-env*` (`(cons #f '())`)
   - `*vm-tier1-upcall-fuel-box*` (`(cons (cons #f '()) '())`)
   - `*vm-tier1-upcall-has-fuel?*` (`(cons #f '())`)
   - `*vm-tier1-upcall-depth*` (`(cons 0 '())`)
   - `*vm-tier1-upcalls*` (`(cons 0 '())`)
   - `vm-tier1-reset-stats!` で `*vm-tier1-upcalls*` と `*vm-tier1-upcall-depth*` を `0` に初期化する。
2. 高速＋フォールバック Upcall エントリポイント（0〜3 引数固定＋可変長 `%vm-tier1-upcall-n`）を定義する：
   - **高速経路 (`%vm-tier1-upcall-{0,1,2,3}`)**:
     `(and (not (car *vm-tier1-upcall-has-fuel?*)) (vm-closure? callee))` のとき、`(vm-closure-proto callee)` の `(vm-proto-tier1-entry p)` を参照し、`(and (vector? t1) (not (vector-ref t1 3)) (not (vm-proto-rest? p)) (= (vm-proto-arity p) k))` を満たす非アロケート葉 Tier-1 スラブ（`(lambda (x) (+ x 1))` 等）なら、直接 `arg-buf` へ引数を格納して `(%jit-call-raw1 (vector-ref t1 0) (vector-ref t1 1))` を実行する（統計有効時は `*vm-tier1-upcalls*`・`*vm-tier1-dispatches*`・tier2 カウンタを更新）。
   - **低速／汎用経路 (`%vm-tier1-upcall-slow-{0,1,2,3}` / `%vm-tier1-upcall-n`)**:
     - `(car *vm-tier1-upcall-depth*)` が `(car *vm-max-call-depth*)` 以上なら `"proteus-vm: call stack depth limit exceeded"` を送出。
     - `(car *vm-tier1-upcall-has-fuel?*)` が真なら共有 `fuel-box` の燃料をデクリメントし、`<= 0` で `*vm-fuel-limit*` 超過エラー送出。
     - `guard` で深度インクリメント／デクリメントを保護しつつ、`(vm-closure? callee)` なら `vm-apply-closure-{0,1,2,3}` / `vm-apply-closure`（アロケート Tier-1 スラブ・Tier-0 VM クロージャ・キャプチャ付きクロージャ全対応）、`(procedure? callee)` なら `%vm-export-arg` 経由のホスト手続き呼出（3 引数超は `%vm-export-arg` 変換後 `apply`）、それ以外は `"proteus-vm: attempt to call non-procedure"` を送出する。
3. `%vm-execute-proto-core` の入口で外側の `*vm-tier1-upcall-glob-env*` / `*vm-tier1-upcall-fuel-box*` / `*vm-tier1-upcall-has-fuel?*` を退避し、実行中のみ現在の `(glob-env, fuel-box, (not unlimited-fuel?))` を設定、`guard` を含む出口で確実に復元する。

### Step 2: バイトコードメタ収集の拡張（[src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)）
1. `%vm-tier1-collect-callees-ctx` (L824–848) を拡張し、特殊形式以外のアプリケ―ション `(head arg ...)` について以下を許可する：
   - `(and (symbol? head) (memq head bound-vars) (not (memq head loop-vars)))`: 高階パラメータや `let` 束縛されたローカルクロージャの呼び出し。引数を走査したうえで `'%tier1-allocs` と `'%tier1-upcall` を結果へ含める。
   - `(pair? head)`: `((car fns) x)` 等の複合式ヘッド。`head` 式と引数式の双方を再帰走査し、`'%tier1-allocs` と `'%tier1-upcall` を含める。
2. `set!`, `define`, `lambda`, `call/cc`, `dynamic-wind`, `guard`, `eval`, `apply` 等（L819–822）および `(%vm-tier1-no-lex-capture? ...)` は従来通り維持する。

### Step 3: AST 書換 ＆ BFS 未インライン callee フォールバック（[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)）
1. **AST Upcall 書換パス `%cng-tier1-rewrite-upcalls`** を実装する（引数：`expr`, `bound-vars`, `loop-vars`, `upcall-cell-map`）：
   - `quote` はそのまま、`if`・`begin`・`and`・`or`・`when`・`unless`・`cond`・`let` / named-`let`・`let*` は静的スコープ（`bound-vars`, `loop-vars`）を正確に追従しながら部分式を再帰書換する。
   - 関数適用 `(head . args)` は引数を再帰書換したうえで、
     - `head` が `bound-vars` かつ非 `loop-vars`、または `(pair? head)` の場合、`(%cng-tier1-wrap-upcall rewr-head rewr-args)` へ変換。
     - `(assq head upcall-cell-map)` に該当する場合、`(%cng-tier1-wrap-upcall (list 'cdr (list '%cng-env-ref idx)) rewr-args)` へ変換。
     - 引数 `0..3` 個は `%vm-tier1-upcall-{0,1,2,3}`、4 個以上は `(%vm-tier1-upcall-n callee (list arg0 ...))` を生成する。
2. **BFS 未インライン callee フォールバック (`%cng-collect-tier1-closure`)**:
   - 戻り値を `(list any-allocs? bindings gvar-binds upcall-cell-map)` に拡張。
   - BFS 中に `val` が `vm-closure?` かつ非キャプチャ（`%cng-tier1-env-empty?`）でありながら、`callee-meta-missing`・`fn-limit`・callee 側 `node-limit`・callee 側 `gvar-limit` に該当した場合、`(length upcall-cells) < 16` の範囲で拒否せず `(%cng-register-live-cell! cell)` による `(c . idx)` を `upcall-cell-map` へ登録し、`any-allocs? = #t`・`(append seen (list c))` 相当で残りの BFS を続行する。
   - `*cng-tier1-unsafe-host-externs*`（`callee-unsafe-extern`）、`callee-captured`、`callee-unbound`、`callee-non-proc`、およびルート自身の `init-nodes > max-nodes` は従来通り拒否を維持し、Group 15 診断契約を破壊しない。
3. **`%cng-promote-vm-proto-with-tier!`**:
   - `(has-upcall? (memq '%tier1-upcall raw-callees))` 相当の判定と `upcall-cell-map`（非空なら upcall あり）を用いて、各 `closure-bindings` の `lambda` 本体を `%cng-tier1-rewrite-upcalls` で変換し、`effective-allocs? = (or any-allocs? (pair? upcall-cell-map) has-upcall?)` により `tier1-host-gc? = #t` を強制する。

### Step 4: ホストエクスポート登録 ＆ `--stats` 出力（[src/driver/jit.scm](../../../../src/driver/jit.scm)）
1. L968 付近の `proteus_host_export_table` keep-list に `%vm-tier1-upcall-0`, `%vm-tier1-upcall-1`, `%vm-tier1-upcall-2`, `%vm-tier1-upcall-3`, `%vm-tier1-upcall-n` を追加する。
2. `emit-stats!` 内の `[Tiered JIT Stats]` 行末尾に `(display " upcalls=" ep) (display (car *vm-tier1-upcalls*) ep)` を追記する（既存テストの正規表現 `promotions=... dispatches=... tier2-promotions=... tier2-dispatches=... code-bytes=...` と完全後方互換）。
3. `run-tiered-jit-execute-ubc` 終了／例外時に upcall コンテキストが確実に初期値へ戻ることを確認する。

### Step 5: 回帰テスト追加（[tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh)）
末尾に `Group 17: Tier-1 to VM Upcall Trampoline & Higher-Order Promotion (#1083)` を追加し以下を検証する：
- **17.1**: 高階関数 `iter`（`(lambda (x) (+ x 1))` 引数渡し）が `promotions>=1`・`upcalls>=1`・`Rejects total=0`・結果 `10000` となること。
- **17.2**: キャプチャ済みクロージャ引数（`(let ((k 3)) (lambda (x) (+ x k)))`）を渡す高階ループが Tier-1 昇格し `1500` を返すこと。
- **17.3**: ネイティブホスト手続き（`abs`）を渡す高階ループが upcall 経由で `42` を返すこと。
- **17.4**: upcall 先から `raise` した例外を `guard` で捕捉でき、直後の高階呼び出しでも `*vm-tier1-upcall-depth*` が破損しないこと。
- **17.5**: `--fuel 2000` で無限再帰 upcall が `"fuel limit exceeded"` で停止し、`--max-stack 512 --fuel unlimited` で無限相互再帰 upcall が `"call stack depth limit exceeded"`（CWE-674）でフェイルクローズすること。
- **17.6**: 非インライン 9 引数グローバル VM callee（`meta-missing`）を呼ぶホット関数がライブセル upcall 経由で単体昇格し、`set!` 再定義に追従すること。
- **17.7**: 80 個の昇格関数＋グローバルセル登録で `*cng-live-env-vals*`（初期容量 64）の倍増リサイズが破損せず完了すること。

### Step 6: 実測ベンチマーク ＆ 全品質ゲート検証
1. `closure(1M)`、`compose(1M)`、`fib(36)`、`loop(100M)`、および Suite 2（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`）を実測し、[benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) へ結果を固定する。
2. 全ゲート検証：
   - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`
   - `./bootstrap.sh`（`stage2-modular == stage3-modular`）
   - `make -j4 jit cng vm build/proteus_stdlib.o build/proteus_stdlib_gc.o`
   - `make test_bootstrap_diagnostics test_tiered_tier1_srfi_promotion check_scheme_no_diff`
   - `make test_fast test_r7rs_jit_cng`（`923/923×4`）
   - `bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `closure(1M)` で高階関数 `iter` が Tier-1 昇格し、`bin/proteus --mode=tiered` の実行時間中央値が **`232.05 ms → 50 ms 以下`**（実測 **`35.85 ms`**、`6.47×`、目標: Gauche `33.95 ms` 近傍）へ改善し、`--stats` に `promotions=2` かつ `upcalls=999969` が出力されること。
- [x] キャプチャ済みクロージャ引数（`compose` / `make-adder`）および BFS 上限超過／`callee-meta-missing` グローバル callee を呼ぶ関数が upcall 経由で単体昇格・実行され、ループ内外の `set!` 再定義に追従すること。
- [x] Suite 2（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`）で `tiered == vm == gosh` SHA-256 ビット完全一致（`9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）を維持しつつ、`#1092` ベースライン（`13.680 s` / `promotions=175`）からの変化・`--stats` / `[Tiered JIT Rejects]` 内訳が [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録されていること。
- [x] `fib(36)`・`loop(100M)` が現行ベースライン（`125.50 ms` / `182.60 ms`）から 10% 超退行しないこと（実測 `117.48 ms` [`-6.4%`] / `175.80 ms` [`-3.7%`]）。
- [x] [test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) Group 17（17.1–17.7）および Group 1–16 が全 PASS（**71/71 PASS**）し、`make test_tiered_tier1_srfi_promotion` が PASS すること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）, `make check_scheme_no_diff`（0 差分）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて 100% PASS すること。

---

## 7. 検証結果サマリー / Verification Summary

- **マイクロベンチ（5 回中央値、`bin/proteus --mode=tiered`）**:
  - `closure(1M)`: `232.05 ms` → **`35.85 ms`**（**`6.47×` 高速化**、`promotions=2 dispatches=999970 code-bytes=5437 upcalls=999969`, `Rejects total=0`、vs Gauche `33.95 ms`）
  - `compose(1M)`: **`359.75 ms`**（`out=3000000`, `promotions=1 dispatches=1 upcalls=999969`, vs Gauche `52.12 ms`）
  - `fib(36)`: **`117.48 ms`**（vs `#1092` `125.50 ms` `-6.4%`, `code-bytes=2734 upcalls=0 Rejects total=0`）
  - `loop_count(100M)`: **`175.80 ms`**（vs `#1092` `182.60 ms` `-3.7%`, `code-bytes=2713 upcalls=0 Rejects total=0`）
- **Suite 2 5 回中央値（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`、`tier1-threshold=8192`）**:
  - `tiered`: **`13.424 s`**（mean `13.539 s`, Peak RSS **`291.7 MiB`**, **`1.44x vs Gauche`** `9.337 s`; vs `#1092` `13.680 s` / `297.8 MiB`）
  - `vm`: `17.984 s`（Peak RSS `187.8 MiB`, `1.93x vs Gauche`）
  - パリティ完全一致: `tiered == vm == gosh` SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`
  - `[Tiered JIT Stats]`: `promotions=228 dispatches=14726527 tier2-promotions=169 tier2-dispatches=13163883 code-bytes=1842899 upcalls=7830427`
  - `[Tiered JIT Rejects]`: `total=302 meta-missing=210 too-small=16 node-limit=16 callee-unsafe-extern=19 compile-error=38 invalidated=3`（`fn-limit: 6 -> 0`、`callee-meta-missing: 24 -> 0`）
- **既存 CSE リサイズ問題の副次的発見と修正**:
  - Suite 2 の 90 個目昇格関数（`contify-subst-bindings`）で `*cng-live-env-count*` が初期配列長 `64` に到達した際、AOT CSE が条件付き `(set-car! *cng-live-env-vals* new-vec)` を跨いで旧ベクタを再参照し範囲外書込→`type-error` を起こす事象を特定。`target-vec` 明示束縛（`compile_and_go.scm` `%cng-register-live-val!`）＋ Group 17.7 で解消済み（汎用コンパイラパス CSE の `set-car!`/`vector-set!` 側面効果追跡改善はスコープ外のため別課題観測事項として記録）。
- **品質ゲート実績**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: PASS（417 ファイル・23/23・124 `.sld`・56 `.scm`）
  - `./bootstrap.sh`: PASS（14 モジュール＋stdlib＋Stage 2 == Stage 3 ELF SHA-256 `650e7326e6371290ef124ce0a07924174d75fb4d51bd557b3999f195997463c4`）
  - `make check_scheme_no_diff`: PASS（0 diff lines across 2 Scheme suites vs `16d1747`）
  - `make test_bootstrap_diagnostics`: **71 / 71 PASS**（Group 1–17）
  - `make test_tiered_tier1_srfi_promotion`: PASS（4 モード＋Tier-1 stats＋AOT ELF）
  - `make test_fast`: PASS（Nanopass 39 パス＋C99/LIR/Runtime/Concur/CLI 全スイート）
  - `make test_r7rs_jit_cng`: **`923 / 923` × 4 エンジン完全一致 PASS** ＋ Issue `#1063` 4/4 PASS
