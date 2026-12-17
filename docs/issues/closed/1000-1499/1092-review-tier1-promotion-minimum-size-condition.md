---
ID: 1092
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-17
---

# [FEAT/ENH] Tier-1 昇格における極小関数の除外条件の精査 (ID: 1092)

## 1. 概要 / Summary

[Issue #1083](../../1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md) の調査で、5 段チェーン（`f5 → f4 → f3 → f2 → f1 → f0`、`run` が反復呼び出し）の末端関数本体が `(+ x 1)` のときだけ `promotions=0` となり、`(+ (* x 3) 1)` 等では `promotions=1` となる現象が確認された。

[Issue #1091](1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md) で実装した `--stats` 拒否理由診断（`[Tiered JIT Rejects]`）により同チェーンを実機診断した結果、現象を引き起こしていた**2 つの独立したメカニズム**が確定した：

- **実機診断出力 (`f5 = (+ x 1)`)**:
  - `[Tiered JIT Stats] tier=fast promotions=0 dispatches=0 tier2-promotions=0 tier2-dispatches=0 code-bytes=0`
  - `[Tiered JIT Rejects] total=6 too-small=1 callee-captured=5`
- **実機診断出力 (`f5 = (+ (* x 3) 1)`)**:
  - `[Tiered JIT Stats] tier=fast promotions=1 dispatches=469 tier2-promotions=0 tier2-dispatches=0 code-bytes=2526`
  - `[Tiered JIT Rejects] total=5 callee-captured=5`

### 切り分け結果（真のバグ vs スタンドアロン最小サイズ判定）

1. **真のバグ — トップレベル定義クロージャの `callee-captured` 全面誤拒否**:
   - [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) の `%vm-run-core` (L1597–1604) が、トップレベル実行時の初期環境を `(cons init-fvec '())`（`num-locals = 0` でも空ベクタ `'#()` を含む 1 要素リスト `(#())`）として渡している。
   - その結果、すべてのトップレベル `(define (f x) ...)` のクロージャが `vm-closure-env = (#())`（非空リスト）を保持する。
   - [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) の `%cng-collect-tier1-closure` (L1451–1453) は推移閉包 BFS で callee の非キャプチャ判定に `(null? (vm-closure-env val))` を要求しているため、**すべてのトップレベル定義 callee が常に `#f` となり `callee-captured` (index 12) で誤拒否**されていた。
   - このため 5 段チェーンでも呼び出し側 `f0..f4` 全 5 関数が `callee-captured=5` で弾かれ、単体末端 `f5` しか昇格を試行できなくなっていた。同様の誤拒否は [test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) Group 11（`pure-caller`）や Suite 2（全拒否 432 件中 **`callee-captured=154` [35.6%]**）にも波及している。
2. **スタンドアロン葉関数の最小サイズフィルタ (`(< sz 6)` → `too-small`)**:
   - `%cng-ast-size-bounded`（`compile_and_go.scm` L1332–1341）は AST 内の `pair?` コンスセル数を数えており、`(+ x 1)` は `sz = 3`（`< 6` → `too-small`）、`(+ (* x 3) 1)` は `sz = 6`（`>= 6`）となる。
   - この `(< sz 6)` 判定（L1409）は `(null? callees)` かつ `(not has-loop?)` かつ `(not (car *vm-tier1-allow-small*))` の**単体葉関数にのみ適用**され、推移閉包 BFS 経由でインライン展開される callee には適用されない。

したがって本 Issue では、(a) トップレベル `callee-captured` 誤拒否バグおよび内部 `define` シャドウイング健全性ガードを修正して `f0..f4` および Suite 2 の推移閉包昇格を回復させたうえで、(b) 単体葉関数の `(< sz 6)`（`too-small`）について定量 A/B 実測を行い、意図的コスト判定として維持すべきか調整すべきかを確定・文書化する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [Issue #1091 (Suite 2 ベースライン固定と Tier-1 昇格拒否診断: Closed)](1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md)
  - [Issue #1083 (Tier-1 → VM コールバック・トランポリン導入)](../../1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md)
  - [Issue #1130 (Tiered JIT ホストコールバック昇格 & *vm-tier1-allow-small*: Closed)](1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)
  - [benchmarks/bench_suite2.py](../../../../benchmarks/bench_suite2.py)
- **先行ベースライン ([Issue #1091](1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md), `2026-12-17`)**:
  - Suite 2（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`, `tier1-threshold=8192`）:
    - `Proteus --mode=tiered`: 中央値 **`13.704 s`**（Peak RSS `218.1 MiB`, vs Gauche `1.48x`）
    - `[Tiered JIT Stats]`: `promotions=119 dispatches=13211225 tier2-promotions=92 tier2-dispatches=13160257 code-bytes=689268`
    - `[Tiered JIT Rejects]`: `total=432 meta-missing=221 too-small=26 node-limit=19 gvar-unbound=2 callee-captured=154 callee-unsafe-extern=10`
  - 既存マイクロベンチ比較目安（[Issue #1083](../../1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md)）: `fib(36)` `115.94 ms`、`loop(100M)` `182.01 ms`

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `%vm-run-core` (L1601–1604): `(= num-locals 0)` 時に不要な空フレーム `'#()` を生成せず `init-env` を `'()` とする
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `%cng-tier1-env-empty?` 新設 ＆ `%cng-collect-tier1-closure` の `(null? (vm-closure-env val))` 置換、および A/B 評価結果に基づく `(< sz 6)` 維持と設計理由コメント明記
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) — `%vm-compile-lambda` (L1266–1268): `%vm-tier1-no-lex-capture?` チェックを無名ラムダだけでなく名前付き内部 `define` を含む全手続きへ無条件適用（レキシカルシャドウイング健全性保証）
- [x] [tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) — Group 11（`pure-caller` の実推移昇格・`callee-captured=0`）確認 ＆ Group 16（16.1–16.4: 5 段チェーン `(+ x 1)` / `(+ (* x 3) 1)`、推移的 callee `set!` 無効化、同名グローバルシャドウイング保護）追加
- [x] [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — #1092 完了後の Suite 2 5 回中央値再計測、`callee-captured` 解消 (`154 -> 0`)・`too-small` A/B 評価結果、`fib(36)` / `loop(100M)` 退行確認結果を追記
- 参考（確認対象）: [tests/jit/test_tiered_tier1_srfi_promotion.scm](../../../../tests/jit/test_tiered_tier1_srfi_promotion.scm) / [mk/test_runtime.mk](../../../../mk/test_runtime.mk)

---

## 4. セキュリティ脅威分析 ＆ 制約 / Threat Analysis & Constraints

- **レキシカルキャプチャ隔離 ＆ 健全性 (Soundness)**:
  - `%cng-tier1-env-empty?` は `'()` または「連鎖する全フレームベクタが `(= (vector-length frame) 0)` であるリスト」のみを非キャプチャとして受理し、1 スロットでもローカル束縛を持つ環境フレームを捕捉しているクロージャは引き続き `callee-captured` (index 12) として拒否しなければならない。
  - 併せて `%vm-compile-lambda`（`src/vm/bytecode_compiler.scm`）で `is-anon?` の除外を外し、`(and (%vm-tier1-no-lex-capture? gvars lex) (%vm-tier1-no-lex-capture? real-callees lex))` を全手続きへ適用することで、内部 `define` が外側のレキシカル変数（グローバル変数と同名を含む）を誤ってグローバルセル参照へ置換する不健全性を完全に防止する。
- **トップレベル `init-env = '()` のメモリ安全性**:
  - `verify-bytecode-proto` により `num-locals = 0` のトップレベル `proto` には `LREF0`/`LSET0`/`LREF`/`LSET` が存在しないため、`init-env = '()` 渡しは安全であり、評価ごとの不要な空ベクタコンス確保も削減する。
- **推移的無効化の健全性**:
  - 本修正により `f0..f4` や `pure-caller`、Suite 2 の推移的呼び出し元が実際に昇格するようになる。`(or (pair? callees) (pair? gvars))` による `vm-tier1-register-transitive-proto!` 登録および `GSET`/`GDEF` 実行時の `%vm-tier1-invalidate-transitive!` が漏れなく発火することを回帰テストで保証する。
- **CWE-400（JIT コードサイズ／リソース上限維持）**:
  - `max-nodes` (`360`/`480`)、`max-fns` (`6`/`8`)、`gvars <= 12`、`cng-max-native-cache-entries`、`cng-max-code-bytes` は不変とし、推移昇格の増加後も Suite 2 の `code-bytes` と Peak RSS が `PROTEUS_CNG_PROFILE=bootstrap` 上限内に収まることを確認する。
- **Proteus 自己ホスティング Scheme サブセット ＆ 不変条件**:
  - 2 引数 `+` / `*` のみ使用、第一級 `car`/`cdr` 回避（`make lint_sexpr` 100% PASS）、Zero Gauche 依存（`make verify_zero_gauche` PASS）、およびコンパイラパス出力不変（`make check_scheme_no_diff` 0 差分）を維持する。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1092-review-tier1-promotion-minimum-size-condition`

### Step 1: トップレベル非キャプチャクロージャの推移昇格バグ修正 ＆ シャドウイング健全化
1. [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) (`%vm-run-core`, L1602–1604):
   - `(= num-locals 0)` のとき空ベクタ `'#()` を積んだ `(cons '#() '())` ではなく `'()` を `init-env` として `vm-execute-proto-with-env` へ渡す：
     ```scheme
     (init-env (if (= num-locals 0)
                   '()
                   (cons (make-vector num-locals #f) '())))
     ```
2. [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) (`%cng-collect-tier1-closure`, L1451–1453 付近):
   - 念のため空フレーム列も許容する補助述語 `%cng-tier1-env-empty?` を定義し、`(null? (vm-closure-env val))` を置き換える：
     ```scheme
     (define (%cng-tier1-env-empty? env)
       (let loop ((cur env))
         (cond
           ((null? cur) #t)
           ((and (pair? cur) (vector? (car cur)) (= (vector-length (car cur)) 0))
            (loop (cdr cur)))
           (else #f))))
     ```
   - `(< sz 6)` 判定（L1409）には後続 Step 3 の評価結果に応じた判断・設計理由をコメントとして明記する。
3. [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) (`%vm-compile-lambda`, L1266–1269):
   - `%vm-tier1-no-lex-capture?` ガードから `(not is-anon?)` のバイパスを外し、内部 `define` 関数でもレキシカル変数がグローバルと同名の場合に誤昇格しないよう保護する。

### Step 2: ビルド ＆ 5 段チェーン・既存推移テスト検証
1. `make verify_zero_gauche lint_sexpr test_lint_sexpr && make -j4 jit cng vm` を実行する。
2. 再現実験（`--mode=tiered --stats`）を実行し、5 段チェーンの**双方**（`f5 = (+ x 1)` および `f5 = (+ (* x 3) 1)`）で `f0`（またはチェーン上位）が推移昇格（`promotions>=1`、`callee-captured=0`）することを確認する。
3. [test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) Group 11（`pure-caller`）と Group 15.5（実キャプチャクロージャ `cap-fn` が引き続き `callee-captured=1` を維持すること）を確認する。

### Step 3: 最小サイズ判定 `(< sz 6)` (`too-small`) の定量 A/B 評価 ＆ 方針確定
1. Step 1 適用後の環境（Condition A: 現行 `(< sz 6)` 維持）と、一時検証（Condition B: `(< sz 3)` または最小サイズ制限解除）で以下を実測比較する：
   - (1) 単体極小葉関数 `(define (inc x) (+ x 1))` 30 万回反復（コンパイル時間＋実行時間、`promotions`、`too-small` 件数）
   - (2) 5 段チェーン（`f5 = (+ x 1)` と `(+ (* x 3) 1)` の 30 万回反復）
   - (3) `fib(36)` ＆ `loop(100M)`（現行 `#1083` 値 `115.94 ms` / `182.01 ms` からの 10% 超退行なし確認）
   - (4) Suite 2（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`、`#1091` ベースライン `13.704 s`・`callee-captured=154`・`too-small=26` との差分）
2. **採否基準**:
   - Condition B が単体極小葉関数および Suite 2 の双方で明確な純増改善を示さず（または `fib`/`loop`/Suite 2 で悪化・コード肥大のみ招く場合）、`(< sz 6)` を**意図的なコスト対効果ガードとして維持**し、`src/driver/compile_and_go.scm` へ実測に基づく根拠コメントを明記する。
   - Condition B が双方で有意かつ安全に改善（`fib`/`loop` 退行 < 10%）した場合は新閾値を採用し、`test_bootstrap_diagnostics.sh` Group 15.2（`too-small` 検証用スニペット）を必要に応じ更新する。

### Step 4: 回帰テスト追加（[tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh)）
1. `Group 16: Transitive Closure Promotion & Minimum-Size / Shadowing Guards (#1092)` を末尾に追加し、以下を検証する：
   - **16.1**: 5 段チェーン（末端 `f5 = (+ x 1)`）で `promotions>=1` かつ `callee-captured=0` となること。
   - **16.2**: 5 段チェーン（末端 `f5 = (+ (* x 3) 1)`）で `promotions>=1` かつ `callee-captured=0` となること。
   - **16.3**: 5 段チェーン昇格後に `(set! f5 (lambda (x) (+ x 100)))` を実行した際、`invalidated>=1` が記録され出力値が正しく切り替わること。
   - **16.4**: 同名グローバルシャドウイング `(define k 999) (let ((k 7)) (define (inner x) (+ (* x 3) k)) ...)` がグローバル `999` ではなくレキシカル束縛 `7` を参照して正しい値を返すこと。

### Step 5: [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) 更新 ＆ 必須品質ゲート全検証
1. [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に `### Issue #1092 完了後再計測（推移閉包 Tier-1 昇格修正 ＆ \`(< sz 6)\` A/B 検証 — \`2026-12-17\`）` を追記し、Suite 2（5 回中央値、`callee-captured` 削減・`[Tiered JIT Stats]` / `[Tiered JIT Rejects]` 差分）、`(< sz 6)` A/B 実測表、および `fib(36)` / `loop(100M)` 比較結果を固定する。
2. 全必須ゲートを実行・通過する：
   - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`
   - `./bootstrap.sh`（`stage2-modular == stage3-modular` 不動点確認）
   - `make -j4 jit cng vm build/proteus_stdlib.o build/proteus_stdlib_gc.o`
   - `make test_bootstrap_diagnostics test_tiered_tier1_srfi_promotion check_scheme_no_diff`
   - `make test_fast test_r7rs_jit_cng`（`923/923×4`）
   - `bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] 5 段チェーン（`f5 = (+ x 1)` および `(+ (* x 3) 1)` の双方）における除外原因（`callee-captured` `(#())` バグ vs スタンドアロン葉関数 `(< sz 6)`）の切り分け・修正・設計理由がコードおよび本 Issue / [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録されていること。
- [x] トップレベル非キャプチャクロージャの推移昇格が機能し、5 段チェーン双方で `promotions>=1` かつ `callee-captured=0`、`set!` 再定義時の推移無効化（`invalidated>=1`）およびレキシカルシャドウイング保護が [test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) Group 16 で回帰テスト化されていること。
- [x] `(< sz 6)`（`too-small`）の定量 A/B 計測結果、Suite 2（5 回中央値＋`[Tiered JIT Rejects]` 内訳）、および `fib(36)` / `loop(100M)`（10% 超退行なし）が [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録されていること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_bootstrap_diagnostics`, `make test_tiered_tier1_srfi_promotion`, `make check_scheme_no_diff`（0 差分）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて 100% PASS すること。

---

## 7. 検証結果サマリー / Verification Summary

- **静的ゲート・自己ホスティング・回帰テスト**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: PASS（S 式括弧バランス 417 ファイル、Lint 単体 23/23、`.sld` 124 件・`.scm` 56 件トレーサビリティ 100%）
  - `./bootstrap.sh`: PASS（3 段階ブートストラップ不動点 `stage2-modular == stage3-modular` SHA-256 `650e7326e6371290ef124ce0a07924174d75fb4d51bd557b3999f195997463c4`、Stage 0b 5/5、Stage 0c 49/49、Stage 3 スモーク `42`）
  - `make test_bootstrap_diagnostics`: **63 / 63 PASS**（Group 15 15.1–15.7 および Group 16 16.1–16.4 を含む全グループ PASS）
  - `make test_tiered_tier1_srfi_promotion`: PASS（4 実行モード＋`--stats` ネイティブ昇格 `promotions=6 dispatches=438`, `callee-captured=0`＋AOT ELF）
  - `make check_scheme_no_diff`: PASS（0 diff lines across 2 Scheme suites、baseline `b266c90`）
  - `make test_fast`: PASS（39 Nanopass スイート、`pure-scheme-runtime` 27/27、In-Memory Pipeline 6/6＋CLI/CWE セキュリティ検証）
  - `make test_r7rs_jit_cng`: **923 / 923 × 4 エンジン**（`bin/proteus`, `bin/proteus-cng`, `proteus --no-jit`, `bin/proteus-vm`）＋ Issue #1063 4/4 PASS
- **マイクロベンチ ＆ `(< sz 6)` 定量 A/B 実測（5 回試行中央値、`bin/proteus --mode=tiered`）**:
  - `inc_300k`: Pre-fix `73.99 ms` → Cond A (`< 6` 維持) `71.75 ms` (`too-small=1`) vs Cond B (`< 0`) `64.33 ms` (`promotions=1`)
  - `chain_tiny_300k` (`f5 = (+ x 1)`): Pre-fix `207.86 ms` (`promotions=0, too-small=1 callee-captured=5`) → **Cond A `70.66 ms`（`2.94×`、`promotions=1 dispatches=299969`, `Rejects total=0`）** vs Cond B `72.50 ms`
  - `chain_larger_300k` (`f5 = (+ (* x 3) 1)`): Pre-fix `207.07 ms` (`promotions=1, callee-captured=5`) → **Cond A `69.25 ms`（`2.99×`、`promotions=1 dispatches=299969`, `Rejects total=0`）** vs Cond B `73.57 ms`
  - `fib_36`: Pre-fix `119.86 ms` → Cond A `125.50 ms`（`+4.7%`、`code-bytes=2734`, `<10%` 退行なし） vs Cond B `128.00 ms`
  - `loop_100m`: Pre-fix `192.28 ms` → Cond A `182.60 ms`（`-5.0%`、`code-bytes=2713`, `<10%` 退行なし） vs Cond B `191.43 ms`
- **Suite 2 5 回中央値 (`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`, Cond A 採用版)**:
  - `Proteus --mode=tiered (th=8192)`: 中央値 **`13.680 s`**（平均 `13.701s`, Peak RSS `297.8 MiB`, vs Gauche `1.47x`）
  - `Proteus --vm`: 中央値 `17.873 s`（Peak RSS `187.6 MiB`, `1.92x`） / `Gauche (gosh)`: 中央値 `9.315 s`（Peak RSS `206.9 MiB`）
  - アセンブリ一致性: `[PARITY] PASS: tiered == vm == gosh`（SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）
  - `[Tiered JIT Stats]`: `promotions=175`（`#1091` `119` 対比 `+47.1%`）、`tier2-promotions=137`（`+48.9%`）、`dispatches=11922275`、`code-bytes=1257298`
  - `[Tiered JIT Rejects]`: **`callee-captured=0`**（`#1091` `154` から **100% 解消**）、`total=378`（`meta-missing=245 too-small=23 node-limit=43 fn-limit=6 callee-meta-missing=24 callee-unsafe-extern=10 compile-error=25 invalidated=2`）
  - 確定結論: Cond B（`(< sz 6)` 解除）は Suite 2 のコードサイズ `+110 KB`・RSS `+5.1 MiB` 増に対して `13.249s` と限定的であり、`chain_*`/`fib_36`/`loop_100m` でも Cond A より優位性がないため、`(< sz 6)` は単体極小葉関数向けの意図的コスト対効果ガードとして維持（推移 BFS インライン展開は既に無制限で適用）と確定した。
