---
ID: 1255
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [BUG/SEC] Playground Wasm VM の (import (scheme base)) による call/cc 上書き (unreachable) とトップレベル継続再突入不具合の修正 (ID: 1255)

## 1. 概要 / Summary
Browser Playground の継続サンプルコード（`product-until-zero` 大域脱出 + `saved-cont` トップレベル継続保存・再利用、先頭に `(import (scheme base) (scheme write))` を含む）を `proteus-vm.wasm` で実行すると、例1 の `(product-until-zero '(2 3 4))` 呼び出し時点で `RuntimeError: unreachable` トラップが発生する。

同一コードの切り分け検証により、以下の関連する 3 件の不具合を特定した:

1. **`(import (scheme base))` による VM ネイティブ `call/cc` の上書き（`unreachable` トラップ）**
   - `%vm-make-global-env` で登録した VM ネイティブ `*vm-callcc-prim*` 等の束縛が、`(import (scheme base))`（および `(scheme r5rs)`）の `%lookup-library-exports` → `%build-scheme-base-bindings` によってホスト AOT 側 `call/cc`（`%raw-call/cc` → `%capture-cc` → Wasm32 `0x00 unreachable`）で上書きされる。
   - `(import (scheme base))` を省くと例1 は `24` / `0` で正常動作する。
2. **トップレベル式を跨いだマルチショット継続再突入の失敗**
   - `(import (scheme base))` を省いた場合でも、例2（トップレベル式 A で `saved-cont` に捕捉した継続 `k` を後続のトップレベル式 B で `(k 100)` として再突入）が `%vm-wasm-eval-body` の式単位 `vm-epoch` 終了により捕捉されず、`Error: (%vm-cont-invoke #(%vm-continuation ...) . 100)` として未処理エラーになる（期待出力: `15` → `保存した継続を 100 で呼び出します...` → `110`）。
3. **`proteus-compiler.wasm`（`#!mode=scheme` AOT Wasm）でのリンクエラー（副次発見）**
   - 同一サンプルを `proteus-compiler.wasm` でコンパイルすると `Error: wasm-linker: unresolved global symbol: "proteus_gvar_set_excl"` で失敗する。

### 再現手順 / Steps to Reproduce
1. Playground（`profile: scheme`, `fuel: 10000`）で以下の継続サンプルコードを実行する:
   ```scheme
   (import (scheme base)
           (scheme write))

   ;; 例1: 大域脱出（Early Return）
   (define (product-until-zero lst)
     (call/cc
      (lambda (exit)
        (let loop ((xs lst) (acc 1))
          (cond
            ((null? xs) acc)
            ((= (car xs) 0)
             (display "  [0を検出！残りをスキップします]")
             (newline)
             (exit 0))
            (else
             (loop (cdr xs) (* acc (car xs)))))))))

   (display "=== 例1: 大域脱出 ===\n")
   (display "結果1 (2 3 4): ")
   (display (product-until-zero '(2 3 4)))
   (newline)

   (display "結果2 (2 3 0 99): ")
   (display (product-until-zero '(2 3 0 99)))
   (newline)
   (newline)

   ;; 例2: 継続の保存と再利用（タイムトラベル / 再開）
   (define saved-cont #f)

   (display "=== 例2: 継続の保存と再利用 ===\n")
   (let ((result (+ 10 (call/cc
                        (lambda (k)
                          (set! saved-cont k)
                          5)))))
     (display "計算結果 (+ 10 x): ")
     (display result)
     (newline))

   (when saved-cont
     (display "保存した継続を 100 で呼び出します...\n")
     (let ((k saved-cont))
       (set! saved-cont #f)
       (k 100)))
   ```
2. 観測結果:
   - `proteus-vm.wasm`（`(import (scheme base) (scheme write))` あり）:
     - 出力: `=== 例1: 大域脱出 ===\n結果1 (2 3 4): ` の後に `trap: 'unreachable'`。
     - 最小再現: `(import (scheme base) (scheme write)) (display (call/cc (lambda (k) 42))) (newline)` でも `trap: 'unreachable'`。
   - `proteus-vm.wasm`（`(import (scheme base) (scheme write))` なし）:
     - 例1 のみ: `24\n0\n`（正常終了 `rc: 0`）。
     - 例2: `15\n` の後に `rc: -1` / `Error: (%vm-cont-invoke #(%vm-continuation ...) . 100)`。
   - `proteus-compiler.wasm`（`#!mode=scheme`）:
     - `rc: -1` / `Error: wasm-linker: unresolved global symbol: "proteus_gvar_set_excl"`。
     - 最小再現: `(define x 1) ((lambda () (set! x 2))) (display x)` でも同一の未解決シンボルで失敗。

### 再現環境 / Environment
- OS / Env: Browser Playground / Node.js (`site/proteus-wasm-host.js`)
- Assets: `site/playground-assets/proteus-vm.wasm`, `site/playground-assets/proteus-compiler.wasm`
- Related Closed Issue: [1245-fix-playground-wasm-continuations-and-r7rs-conformance.md](1245-fix-playground-wasm-continuations-and-r7rs-conformance.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [eval.scm](../../../../lib/core/eval.scm)（`*eval-scheme-base-overrides*` フック、`%eval-set-scheme-base-overrides!`、`%eval-apply-scheme-base-overrides`、`%build-scheme-base-bindings`）
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)（`%vm-make-global-env`, `%vm-build-scheme-base-overrides`, `%vm-install-eval-hooks!`, `%vm-clear-eval-hooks!`, `%vm-exec-ubc-entries!`, `%vm-resume-continuation`, `%vm-eval-forms-batched` SSOT）
- [x] [vm_wasm_main.scm](../../../../src/driver/vm_wasm_main.scm)（`%vm-wasm-eval-body` / `%vm-wasm-eval-forms` の `%vm-eval-forms-batched` 委譲）
- [x] [net_wasm_main.scm](../../../../src/driver/net_wasm_main.scm)（`%net-wasm-eval-body` / `%net-wasm-eval-forms` の同等委譲）
- [x] [vm_main.scm](../../../../src/driver/vm_main.scm)（`%vm-eval-forms-incremental` の `%vm-eval-forms-batched` 委譲）
- [x] [jit.scm](../../../../src/driver/jit.scm)（L1824–1890 の eval フック直書き経路へ `%eval-set-scheme-base-overrides!` の設定・解放を追加）
- [x] [040_analysis.scm](../../../../src/frontends/scheme/040_analysis.scm)（`free-vars-acc`, `analyze-escapes`, `tail-calls-only-impl`, `check-arity-expr` の `(set! ,x ,e)` 対応）
- [x] [playground.js](../../../../site/playground.js)（共有 `fuel-box` 下で `tak` スニペットを 2 回実行するため `fuelInput.value` を `100000` → `200000` に更新）
- [x] [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（`proteus-vm.wasm`, `proteus-net-vm.wasm`, `proteus-compiler.wasm` 再ビルド＆`site/playground-assets/` 同期）
- [x] [test_040_analysis.scm](../../../../tests/passes/test_040_analysis.scm)
- [x] [test_call_cc.scm](../../../../tests/r7rs/test_call_cc.scm)
- [x] [test_proteus_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_vm_wasm_e2e.sh)
- [x] [test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh)
- [x] [test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **`(import (scheme base))` / `(scheme r5rs)` による VM ネイティブ束縛の一括上書き（`unreachable` トラップ）**:
   - `src/vm/bytecode_vm.scm` の `%vm-make-global-env`（L832–875）は、VM ネイティブの `call/cc`・`call-with-current-continuation`（`*vm-callcc-prim*`）、`dynamic-wind`・`call-with-values`（VM コンパイル済みクロージャ）、`values`（`%vm-make-mv`）、`procedure?`（`vm-closure?` / `vm-continuation?` / `*vm-callcc-prim*` 対応）、および UTF-8 `cp >= 256` 対応の `list->string` / `string` / `read-char` / `peek-char` / `write-char` を登録している。
   - しかし、ユーザーコードが `(import (scheme base))`・`(import (scheme r5rs))`・`(import (rename (scheme base) ...))`・`(define-library ... (import (scheme base)) ...)`・`(environment '(scheme base))` を実行すると、`lib/core/eval.scm` の `%lookup-library-exports`（L2118）→ `%build-scheme-base-bindings`（L1324）がホスト AOT 側の束縛（`call/cc` → `%raw-call/cc` → `%capture-cc` → `170b_wasm_isel.scm` の `0x00 unreachable`、および非 VM 版 `dynamic-wind` / `values` / `call-with-values` / `procedure?` / UTF-8 I/O）を返却し、環境上の VM ネイティブ束縛を上書きする。
2. **トップレベル式を跨いだマルチショット継続再突入の失敗**:
   - `src/driver/vm_wasm_main.scm`（`%vm-wasm-eval-body`, L164–180）、`src/driver/net_wasm_main.scm`（L441–457）、`src/driver/vm_main.scm`（`%vm-eval-forms-incremental`, L14–38）がトップレベル式を 1 式ずつ `%vm-eval-form-with-fallback` → `vm-run` で実行しているため、各トップレベル式ごとに `vm-epoch`（`src/vm/bytecode_vm.scm:1318`）が新規作成され、式の完了と同時に終了する。
   - そのため、トップレベル式 A で捕捉した `%vm-continuation` を後続のトップレベル式 B から `(k 100)` で呼び出すと、`vm-cont-epoch` 不一致により `(%vm-cont-invoke k . 100)` が送出され（L1753 / L2069）、捕捉するエポックが存在せず未処理エラーとなる。さらに、R7RS §5.1 のプログラム意味論では式 A の継続は後続のトップレベル式列全体を含む必要がある。
3. **`proteus-compiler.wasm` での `proteus_gvar_set_excl` 未解決シンボル（`040_analysis.scm` の `set!` 漏れ）**:
   - 最小再現: `(define x 1) ((lambda () (set! x 2))) (display x)` でも `Error: wasm-linker: unresolved global symbol: "proteus_gvar_set_excl"` が再現（`(set! x 2)` がトップレベル直接なら成功、`lambda` 内部にあると失敗）。
   - 原因: `src/frontends/scheme/frontend_lang.scm:59` で `L_core` に `(set! x e)` が定義されているにもかかわらず、`src/frontends/scheme/040_analysis.scm` の `free-vars-acc`（L10–80）・`analyze-escapes`（L86–154）・`tail-calls-only-impl`（L163–220）・`check-arity-expr`（L380–550）に `(set! ,x ,e)` 節が欠落している。
   - 結果、`lambda` 内の `(set! saved-cont k)` が `free-vars-acc` のデフォルト節 `((,op ,args ...))` に落ち、特殊形式名 `'set!` 自体が自由変数としてクロージャ捕捉リストに混入し、`110_closure_convert.scm` が `(%global-ref set!)` → `170b_wasm_isel.scm` が外部グローバル `"proteus_gvar_set_excl"` を出力していた。

---

## 4. セキュリティ・脅威モデル分析と恒久対策 / Security Analysis & Permanent Fix
### セキュリティ要件と緩和策
- **CWE-400（無限継続ループによる DoS / Fuel 迂回防止）**:
  - ユーザーが `(set! saved-cont #f)` を書き忘れて無限に `(k 100)` を再突入した場合でも、`#!fuel=N` 上限が回避されないよう、トップレベル実行全体（バッチ実行およびクロスエポック再開を含む）で **単一の共有 `fuel-box`** を消費する。
  - 既存の `*vm-cont-max-stack*`（65536）・`*vm-cont-max-frames*`（4096）スナップショット上限を維持する。
- **フック隔離・状態リーク防止**:
  - `%eval-set-scheme-base-overrides!` は `%vm-install-eval-hooks!` で設定し、必ず `guard` の解放経路（`%vm-clear-eval-hooks!`）で `'()` へリセットする。`make-interaction-environment` の共有キャッシュ `*r7rs-interaction-base-template*` を汚染しない。
- **CWE-20 / Wasm インポート境界不変性**:
  - 再ビルド後の `proteus-vm.wasm`（`< 8 MiB`）・`proteus-net-vm.wasm`・`proteus-compiler.wasm`（`< 10 MiB`）は厳格な 4-import ホワイトリスト（`proteus_host_{write,read,clock_ns,io}`）と `WebAssembly.validate` を維持する。

### 暫定対処と恒久対策 / Workaround & Permanent Fix
- **暫定対処 (Workaround)**: `proteus-vm.wasm` では `(import (scheme base) (scheme write))` を省くことで例1（大域脱出）は動作するが、例2 のトップレベル式を跨ぐ継続再突入および `proteus-compiler.wasm` のリンクエラーは恒久対策が必要。
- **恒久対策 (Permanent Fix)**: 下記 §5 の Step 1〜Step 3（`(scheme base)` オーバーライドフック、トップレベルバッチ実行＆クロスエポック再開、`040_analysis.scm` の `(set! ,x ,e)` 漏れ修正）により 3 件を一括解消する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1255-fix-playground-wasm-call-cc-import-and-toplevel-reentry`

1. **Step 1: `(scheme base)` / `(scheme r5rs)` VM オーバーライドフック（`lib/core/eval.scm`, `src/vm/bytecode_vm.scm`）**
   - `lib/core/eval.scm` に `*eval-scheme-base-overrides*` ボックス（`(cons '() '())`）、`(%eval-set-scheme-base-overrides! alist)`、`(%eval-apply-scheme-base-overrides bindings)` を追加し、`%build-scheme-base-bindings` の戻り値へ適用する（`overrides` が空ならゼロコストで即返却）。これにより `(scheme base)`・`(scheme r5rs)`・`rename` / `prefix` / `only` / `except`・`define-library`・`(environment '(scheme base))` のすべてに一貫適用される。
   - `src/vm/bytecode_vm.scm` に `%vm-build-scheme-base-overrides`（`glob-env` から `call/cc`, `call-with-current-continuation`, `dynamic-wind`, `values`, `call-with-values`, `procedure?`, `list->string`, `string`, `read-char`, `peek-char`, `write-char` の 11 束縛を収集）を追加し、`%vm-install-eval-hooks!` および `%vm-exec-ubc-entries!` で登録、`%vm-clear-eval-hooks!`（および `%vm-exec-ubc-entries!` の `guard` 後処理）で `'()` にクリアする。
   - `src/driver/jit.scm`（L1824–1828, L1844–1857, L1886–1890）は `%vm-install-eval-hooks!` を呼ばず eval フックを直書きしているため、通常終了・`guard` 異常終了の両経路で `(%eval-set-scheme-base-overrides! (%vm-build-scheme-base-overrides glob-env))` の設定および `'()` クリアを追加する。
2. **Step 2: トップレベル継続対応バッチ実行 ＆ クロスエポック再開（`src/vm/bytecode_vm.scm`, `src/driver/{vm_wasm_main,net_wasm_main,vm_main}.scm`）**
   - `src/vm/bytecode_vm.scm` で約 1,300 行のディスパッチループを複製せず（`proteus-vm.wasm` 肥大化防止）、既存 `%vm-execute-proto-core` を `resume-k-pair`（`#f` または `(cons k val)`）と `epoch-out-box`（チャンク実行前に `(cons vm-epoch remaining-forms)` を登録するための出力ボックス）でパラメータ化する。あわせて `%vm-run-core-with-fuel-box`（既存 `vm-run` シグネチャは後方互換維持）および `%vm-resume-continuation`（終了済みエポックの `%vm-continuation` を `(vm-cont-epoch k)` 再利用・`%vm-wind-to` 実行・スナップショット復元の上で再開。末尾位置 `(vm-cont-top-ret? k)` の場合は `%vm-wind-to` 後に `val` を返して後続 `remaining-forms` へ進む）を追加する。未捕捉例外の送出時も `%vm-release-buf!` を必ず実行しバッファプールリークを防ぐ。
   - 共通 SSOT `%vm-eval-forms-batched`（`forms glob-env fuel define-lib-fn verify-only? multi-values?`）を実装する:
     - `begin` を平坦化し、単一の共有 `fuel-box`（`(cons fuel '())`）を生成する。
     - 構造境界フォーム（`define-library`, `import`, `define-syntax`, 展開不能な動的マクロフォーム）でチャンクを区切り、連続する VM コンパイル可能フォーム列（必要に応じて `%vm-try-expand-top-macro` 事前展開済み）を `vm-compile-program` で単一プロトタイプ・単一 `vm-epoch` として実行する。`vm-compile-program` が失敗したチャンクのみ従来の 1 式単位 `%vm-eval-form-with-fallback` へ安全フォールバックする。
     - 各チャンクの `vm-epoch -> remaining-forms` をローカル連想リストへ記録し、トップレベル `guard` で未捕捉の `(%vm-cont-invoke k . val)` を捕捉した場合は `%vm-resume-continuation` で再開後、該当エポックの `remaining-forms` 評価へトランポリン継続する（共有 `fuel-box` により無限ループは確実に `fuel limit exceeded` で停止）。
   - `src/driver/vm_wasm_main.scm`・`src/driver/net_wasm_main.scm`・`src/driver/vm_main.scm` のトップレベル評価ループを `%vm-eval-forms-batched` へ統一する。
3. **Step 3: `040_analysis.scm` の `(set! ,x ,e)` 漏れ修正（`proteus_gvar_set_excl` 解消）**
   - `src/frontends/scheme/040_analysis.scm`:
     - `free-vars-acc`（`L_core`）に `((set! ,x ,e) (free-vars-acc e bound acc))` を追加（`029b_desugar_boxing.scm` でローカル `set!` はボックス化済みのため、残存 `set!` は大域変数代入のみであり `x` をクロージャ捕捉してはならない。また `L_core` に存在しない `%global-set!` は `define-pass : L_core` へ入れないこと）。
     - `analyze-escapes`（`L_core`）に `((set! ,x ,e) (Expr e var))` を追加。
     - `tail-calls-only-impl`（`L_core`）に `((set! ,x ,e) (tail-calls-only-impl e var #f))` を追加。
     - `check-arity-expr`（`case`）に `((set! %global-set!) (check-arity-expr (caddr expr) top-env local-env))` を追加。
   - 制約確認: `make lint_sexpr`（Proteus セルフホストサブセット準拠）および `make check_scheme_no_diff`（0 diff）を厳守する。
4. **Step 4: Wasm 成果物・Playground アセット再ビルド**
   - `./bootstrap.sh` 完了後、`make -j4 vm wasm-vm wasm-net-vm wasm-compiler` および `bash scripts/build_playground_assets.sh` を実行し、`site/playground-assets/{proteus-vm.wasm,proteus-net-vm.wasm,proteus-compiler.wasm,manifest.json}` 等を同期する。
5. **Step 5: 回帰テスト拡充**
   - `tests/passes/test_040_analysis.scm`: `(lambda (k) (set! g k) 5)` に対する `free-vars` が `'set!` を含まないこと、`escapes?`・`tail-calls-only?`・`check-arity-all` の回帰テストを追加。
   - `tests/r7rs/test_call_cc.scm`: `(import (scheme base))` 併用・トップレベル跨ぎ継続再突入ケースの動作を確認（ネイティブ `bin/proteus-vm` 含む）。
   - `tests/backend/test_proteus_vm_wasm_e2e.sh` ＆ `tests/backend/test_playground_r7rs_wasm.sh`:
     - ユーザー報告の継続サンプルコード全文（`(import (scheme base) (scheme write))` + 例1 `24` / `0` + 例2 `15` / `110`）の完全一致テスト。
     - `(import (rename (scheme base) (call/cc my-cc)))`・`(import (scheme r5rs))`・`define-syntax` 境界跨ぎ継続再突入テスト。
     - CWE-400 負例テスト: `(set! saved-cont #f)` を省いた無限継続ループが `#!fuel=10000` で `fuel limit exceeded` として停止すること。
   - `tests/backend/test_proteus_compiler_wasm_e2e.sh`:
     - `(define x 1) ((lambda () (set! x 2))) (display x)` のコンパイル＆実行結果 `2` を検証。
     - 継続サンプル全文が `proteus-compiler.wasm` でリンクエラー無くコンパイル成功すること、および例1 相当の脱出 `call/cc` 実行成功＋例2 相当の再突入が Issue #1245（`lib/core/wasm_continuation.scm:68`）の明示エラー `"Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode"`（`unreachable` や未解決シンボルでないこと）を返すことを検証。
6. **Step 6: 品質ゲート一括検証**
   - §6 の全テスト・静的ゲート・3-Stage ブートストラップ不動点一致を実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `proteus-vm.wasm` でユーザー報告の継続サンプルコード全文（`(import (scheme base) (scheme write))` 含む、`fuel=10000`）が `rc=0` で完走し、例1（`24`, `0`）および例2（`15`, `保存した継続を 100 で呼び出します...`, `110`）の全期待出力と完全一致すること
- [x] `(import (scheme base))`・`(import (scheme r5rs))`・`(import (rename (scheme base) (call/cc my-cc)))`・`define-library` 内で VM ネイティブ `call/cc`・`dynamic-wind`・`values`・`call-with-values`・`procedure?` が維持されること
- [x] トップレベル式跨ぎ継続再突入（同チャンクおよび `define-syntax` 境界跨ぎ）が `proteus-vm.wasm`・`proteus-net-vm.wasm`・ネイティブ `bin/proteus-vm` で正常動作すること
- [x] CWE-400 負例（`(set! saved-cont #f)` なしの無限トップレベル継続ループ）が `#!fuel=10000` でハングせず `fuel limit exceeded` で安全終了すること
- [x] `proteus-compiler.wasm` で `(define x 1) ((lambda () (set! x 2))) (display x)` および継続サンプルコード全文が `proteus_gvar_set_excl` リンクエラーなくコンパイル成功し、例2 再突入時は `"Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode"` を明示出力すること
- [x] `proteus-vm.wasm`（`< 8 MiB`）・`proteus-net-vm.wasm`・`proteus-compiler.wasm`（`< 10 MiB`）が `WebAssembly.validate` と厳格な 4-import ホワイトリストを満たすこと
- [x] 以下のテスト・品質ゲートがすべて PASS すること:
  - `make test_all_passes`（`tests/passes/test_040_analysis.scm` 含む）
  - `make test_call_cc`（ネイティブ `bin/proteus-vm` 含む）
  - `make test_proteus_vm_wasm_e2e` / `make test_proteus_net_vm_wasm_e2e` / `make test_proteus_compiler_wasm_e2e` / `make test_playground_r7rs_wasm`（20 sections, 0 Wasm traps） / `make test_playground_site_e2e`
  - `python3 scripts/verify_pages_site.py` / `make verify_wasm_stubs_parity`
  - `make verify_zero_gauche` / `make lint_sexpr` / `make test_lint_sexpr` / `make test_r7rs_traceability` / `make check_scheme_no_diff`（0 diff） / `./bootstrap.sh`（`stage2 == stage3`）

---

## 7. 検証実績 / Verification Results
- **追加対応（実装中発見）**:
  - `src/vm/bytecode_vm.scm`: Wasm32 ホストスタック上で `fuel=4000..10000` の無限クロスエポック再突入が `RangeError` とならないよう、`%vm-eval-batch-step!` を抽出して O(1) スタック深さの単一ステートマシン `let loop` へ整理（AST `bad=0 consumed=900/900`）。
  - `src/driver/jit.scm`: ネイティブ `bin/proteus`（Tiered JIT/VM）の `foreign-apply` フックがインライン版で `*vm-callcc-prim*` を拒否していたため、`%vm-foreign-apply` 委譲へ統一。
  - `site/playground.js` / `tests/backend/test_proteus_compiler_wasm_e2e.sh`: 共有 `fuel-box` 下で `tak(12, 6, 0)` を 2 回実行する `tak` スニペットの Fuel 予算を `100000` → `200000` に調整。
- **成果物サイズ・ハッシュ**:
  - `bin/proteus-boot`: `10,951,584 B` / `stage2-modular == stage3-modular` SHA-256 `988e7e60b5314cd3c3f13b163e901fd0a94ffeac1c3731199cf3831bc3edb147`
  - `site/playground-assets/proteus-vm.wasm`: `7,757,427 B` (`< 8 MiB`, 4 imports)
  - `site/playground-assets/proteus-net-vm.wasm`: `4,470,044 B` (4 imports)
  - `site/playground-assets/proteus-compiler.wasm`: `9,234,546 B` (`8.81 MiB < 10 MiB`, 4 imports)
  - `site/playground-assets/proteus-cc.wasm`: `5,786,729 B` (4 imports)
- **テスト・品質ゲート結果**:
  - `make test_proteus_vm_wasm_e2e`: **12/12 グループ PASS**（Group 12: ユーザー報告サンプル全文・`rename`/`r5rs`/`define-library`・クロスチャンク/末尾継続再突入・CWE-400 `fuel=10000` 無限ループ安全停止・`vm-json-regex`/`vm-srfi-pure`）
  - `make test_proteus_net_vm_wasm_e2e`: **5/5 グループ PASS**
  - `make test_proteus_compiler_wasm_e2e`: **11/11 グループ PASS**（Group 11: `lambda set!` → `"2"`・ユーザーサンプル全文リンク成功＆例2 明示エラー）
  - `make test_playground_r7rs_wasm`: **VM 20 セクション（`991 passed, 19 known non-blocking diffs, 0 Wasm traps`）＋ Compiler 13 プローブ PASS**
  - `make test_playground_site_e2e`: **4/4 グループ PASS**（DOM `207/207`、CSS `394==394`、`#1247` 32/32 + 20/20 + 15/15、`#1248`、`#1249`、HTTP 200×23）
  - `python3 scripts/verify_pages_site.py` / `python3 scripts/verify_public_claims.py --check`: **PASS**
  - ネイティブ `bin/proteus-vm --fuel 10000` ユーザーサンプル全文: **PASS**（`24`, `0`, `15`, `保存した継続を 100 で呼び出します...`, `110`）
  - ネイティブ `bin/proteus` `(import (scheme base) (scheme write))` + `call/cc`: **PASS**（`24`, `0`）
  - `make test_call_cc`: **22/22 PASS**
  - `make verify_zero_gauche` / `make lint_sexpr` (`671` files) / `make test_lint_sexpr` (`27` tests) / `make test_r7rs_traceability` / `make verify_wasm_stubs_parity` / `make check_scheme_no_diff` (`0 diff`): **ALL PASS**
  - `make test_all_passes` / `make test_fast`: Tier 1/3 PASS、Pass 000–133 ALL PASS（Pass 040 Group 4 `+6` 含む）。*(注記: Pass 140 の `inline_asm_fn opts out and retains per-call sub rsp, 24` は本 Issue とは無関係な既存コミット `953b891` [Issue #1243] 由来で未修正)*
