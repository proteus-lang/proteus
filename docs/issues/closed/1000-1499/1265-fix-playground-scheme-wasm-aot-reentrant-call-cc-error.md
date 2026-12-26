---
ID: 1265
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [BUG/SEC] Playground Scheme の Wasm 生成（Wasm32 AOT）で再入可能・保存済み継続 (call/cc) の呼び出しがエラー (unreachable) になる不具合の修正 (ID: 1265)

## 1. 概要 / Summary
Playground の Scheme モードにおいて、以下の `call/cc` サンプルコードを実行するとエラー（`unreachable`）が発生していた不具合を解消し、併せてリファクタリング済みの継続サンプル（例1: 大域脱出・例2: 保存済み継続の再利用、英語コメント・英語出力）を Playground Scheme モード（`cat: "lang"`）の公式サンプルスニペット（`callcc`）として追加した。

- **`proteus-vm.wasm`（Playground「実行」ボタン）**: [Issue #1255](./1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md) の修正により **PASS**（`rc=0`、例1: `24`, `0`、例2: `15`, `110`）。
- **`proteus-compiler.wasm`（Playground「Wasm 生成」ボタン → Wasm32 AOT 実行）**: 修正前は例2 の保存済み継続 `(k 100)` 呼び出し時に `RuntimeError: unreachable`（`stderr`: `Error: Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode`）で停止していたが、**選択的オプトイン Whole-User-Program CPS 変換 ＋ O(1) スタック Trampoline** の導入により **PASS**（`463,077 B`、例1: `24`, `0`、例2: `15`, `110`、`ret=#f(47)`、`stderr=""`、0 traps）。

### 再現手順 / Steps to Reproduce
1. Playground を Scheme モードで開く。
2. 以下のコードを入力し、「Wasm 生成」（`proteus-compiler.wasm`）を実行する。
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
3. 修正前は例1 の出力と例2 の初回結果 `15` および `保存した継続を 100 で呼び出します...` の直後に、`unreachable` でトラップし、`stderr` に上記エラーが出力されていた。

### 再現環境 / Environment
- OS / Env: Browser Playground（`proteus-compiler.wasm` / Wasm32 AOT）および Node.js によるローカル `site/playground-assets/proteus-compiler.wasm` 再現
- File: [lib/core/wasm_continuation.scm](../../../../lib/core/wasm_continuation.scm), [src/backends/wasm/170e_wasm_cps.scm](../../../../src/backends/wasm/170e_wasm_cps.scm), [src/backends/wasm/170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/backends/wasm/170e_wasm_cps.scm](../../../../src/backends/wasm/170e_wasm_cps.scm)（新規: 選択的オプトイン Whole-User-Program CPS 変換パス、`%r7rs-with-exception-handler` 対応含む）
- [x] [lib/core/wasm_continuation.scm](../../../../lib/core/wasm_continuation.scm)（CPS ランタイム: `%cps-trampoline`, `%cps-wrap`, `%cps-call0..8`, `%cps-call-list`, `%cps-callcc`, `%cps-dynamic-wind`, `%cps-wind-to`, `%cps-cwv`, `%cps-with-handler`, `%cps-with-exception-handler`, `%cps-raise`, `%cps-raise-continuable`, `%cps-map-1/n`, `%cps-for-each-1/n`, `%cps-procedure?`, `%cps-pair?`, `%cps-force`；`--gc-sections` で非使用時は 0 B）
- [x] [src/backends/wasm/170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm)（`wasm-pipeline-slim-compile-to-lir` の `desugar-fn` 直後に `wasm-cps-transform-if-needed` 接続）
- [x] [src/core/pass_manager.scm](../../../../src/core/pass_manager.scm)（`*wasm-cps-post-desugar-hook*` 経由で CLI `--target=wasm-js` にも接続、モジュラー分割ビルド循環依存回避）
- [x] [mk/sources.mk](../../../../mk/sources.mk)（`BACKEND_WASM_PASSES` へ `src/backends/wasm/170e_wasm_cps.scm` 追加）
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)（必要シンボルエクスポート同期）
- [x] [site/playground-assets/proteus-compiler.wasm](../../../../site/playground-assets/proteus-compiler.wasm) ＆ [site/playground-assets/manifest.json](../../../../site/playground-assets/manifest.json)（再ビルド＆`9,493,060 B` / `9.05 MiB < 10 MiB`・厳格 4 imports 検証）
- [x] [site/playground.js](../../../../site/playground.js)（`I18N.{ja,en}.snippets.scheme` へ `callcc` スニペット追加：`継続 (call/cc)` / `Continuations (call/cc)`、`cat: "lang"`、`applySnippet` へ例1・例2 を簡潔な R7RS Scheme にリファクタリングした**英語コメント・英語出力**サンプルを実装、`set!` 化により VM/AOT 表示順一致、`fuel=100000`）
- [x] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh) ＆ [tests/backend/test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh)（multi-shot 成功期待値更新＋ユーザーサンプル全文・`dynamic-wind` 再入・ネスト／多値・`guard`/`raise-continuable`・`map`/`apply`/`case-lambda`・CWE-400 反復再入 3,000 回テスト追加、Scheme スニペットパリティ `10 → 11` 更新）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh) ＆ [tests/backend/test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)（スニペット数 `35 → 36`・実行 `34 → 35`・ライブコンパイル `22 → 23` 更新、既知の `#1261` 行数閾値 `300 → 400` ＆ `proteus-vm.wasm` サイズ上限 `3.15 MiB → 8 MiB` を `test_playground_r7rs_wasm.sh` に整合）
- [x] [bin/proteus-boot](../../../../bin/proteus-boot) および公開ハッシュ（[README.md](../../../../README.md), [SECURITY.md](../../../../SECURITY.md), [site/index.html](../../../../site/index.html), [benchmarks/VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)）を `verify_public_claims.py --sync` で同期
- [x] [1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md](./1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md)（関連・VM 側修正済み）

---

## 3. 根本原因分析 (RCA) ＆ セキュリティ脅威分析 / RCA & Security Threat Model
### 根本原因
- Wasm32 MVP にはコールスタックをスナップショット・復元する命令が存在しないため、[lib/core/wasm_continuation.scm](../../../../lib/core/wasm_continuation.scm) は例外巻き戻しベースの脱出専用（single-shot / escape-only）`call/cc` として実装されており、`call/cc` 正常リターン時に `(set-car! alive #f)` されていた。その後に保存済み継続 `k` を呼び出すと `%wasm-cc-reentrant-error` が送出され、最終的に Wasm `unreachable` トラップとなっていた。
- また CPS 変換時に `029_desugar_dynamic.scm` が `with-exception-handler` を `%r7rs-with-exception-handler` へリライトしていたため、`170e_wasm_cps.scm` で両名を扱う必要があった。

### セキュリティ脅威分析と対策
| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-400**（無限再入継続ループによるスタック溢れ） | 保存済み継続の反復呼び出しで Wasm/JS コールスタック枯渇 | `%cps-trampoline` の末尾再帰 `let loop`（Wasm `loop`/`br`）により **O(1) コールスタック深さ**を保証（3,000 回反復バウンス実証済み）。ブラウザ側 2 フェーズ実行タイムアウト（`#1261`）で安全に強制停止可能 |
| **CWE-20**（タグ偽装・不正関数呼出） | ユーザーデータによる CPS 内部タグ偽造 | `*cps-fn-tag*` / `*cps-bounce-tag*` / `*cps-done-tag*` / `*cps-mv-tag*` にユニークなヒープコンスセル同一性（`eq?`）を使用 |
| **CWE-125 / サンドボックス境界** | 新規ランタイムによる import 増加・バイナリ肥大 | 既存の厳格 4-import ホワイトリスト（`proteus_host_{write,read,clock_ns,io}`）と `proteus-compiler.wasm < 10 MiB` 上限（実測 `9.05 MiB`）を厳守 |
| **非干渉性（Zero Regression）** | 非 `call/cc` プログラムや他バックエンドへの副作用 | `wasm-cps-needed?` により `call/cc` / `call-with-current-continuation` 自由参照がない全プログラム・`module-mode?`・`define-export`・非 Wasm バックエンド（x86-64/AArch64/C）は完全無改変（`check_scheme_no_diff` 0 diff） |

---

## 4. 検証結果 / Verification Results
- **アーティファクト計測**:
  - `site/playground-assets/proteus-compiler.wasm`: **`9,493,060 B`**（`9.05 MiB < 10 MiB`）、imports=`4`（`env.proteus_host_{write,read,clock_ns,io}`）
  - 3-Stage ブートストラップ不動点 (`./bootstrap.sh`): **`stage2-modular == stage3-modular`**（全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・最終 ELF ビット完全一致、SHA-256: `299f478c1d327d679a8fda83adc51a32753938724103db4ee26360b5ed1f1e31`、`11,016,328 B`）
- **テスト・品質ゲート（全件 PASS）**:
  - `make test_proteus_compiler_wasm_e2e`: **PASS**（全 12 グループ、Scheme スニペット VM vs AOT パリティ `11/11`［`callcc`: `479,454 B`, `(24 0 (15 110))`］、multi-shot 基本 `=> 2`、`dynamic-wind` 再入 `=> (in out first in out second)`、CPS コンボ `mv + guard + raise-continuable + case-lambda + map => ((30 70) #t 42 (2 4 6))`、CWE-400 trampoline 3,000 回バウンス `=> 2999`、元日本語ユーザーサンプル `463,077 B`, `ret=#f(47)`, `stderr=""`, 0 traps）
  - `make test_proteus_vm_wasm_e2e`: **PASS**（全 12 グループ、`7,757,427 B`, 4 imports）
  - `bash tests/backend/test_playground_r7rs_wasm.sh`: **PASS**（VM R7RS 20 セクション `991 passed / 19 known diffs / 0 traps`、Compiler プローブ `13/13`［multi-shot & `dynamic-wind` 再入含む］、`#1267` `r7rs_aot_sample.scm` `234/0` & `r7rs_full_sample.scm` `991/19`）
  - `bash tests/backend/test_playground_site_e2e.sh`: **PASS**（全 4 グループ、`35/35` 実行、`23/23` ライブコンパイル、`15/15` C99 3 ターゲット、HTTP 200 × 25）
  - `make test_wasm_pipeline_parity_e2e`: **PASS**（全 4 グループ、CLI vs Browser パリティ、`hof` `483.82 ms < 750 ms`）
  - `make verify_wasm_stubs_parity`: **PASS**（17 + 23 + 3 stubs + 11 slim passes）
  - `make check_scheme_no_diff`: **PASS**（0 diff lines）
  - `python3 scripts/verify_pages_site.py`: **PASS**
  - `python3 scripts/verify_public_claims.py --check`: **PASS**
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（672 files balanced, 27 lint tests, 196 `.sld` + 86 `.scm`）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 上記サンプルコード（例1: `24`, `0` / 例2: `15`, `110`, `stderr=""`, 0 traps）が Playground Scheme の「実行」（`proteus-vm.wasm`）および「Wasm 生成」（`proteus-compiler.wasm` → Wasm32 AOT）の両方で期待出力を返すこと
- [x] Playground Scheme モードにリファクタリング済み（英語コメント・英語出力）の継続サンプル `callcc`（JA: `継続 (call/cc)` / EN: `Continuations (call/cc)`）が追加され、`test_proteus_compiler_wasm_e2e`（`11/11` スニペットパリティ）および `test_playground_site_e2e`（`36` スニペット・`35/35` 実行・`23/23` ライブコンパイル）で VM・Wasm32 AOT 両 PASS が確認されること
- [x] Multi-shot `call/cc`（`msInner => 2`、カウンタ／再入、`dynamic-wind` unwind+rewind、多値 `call/cc`、`guard`/`raise`/`raise-continuable`、`map`/`apply`/`case-lambda` 併用）が `proteus-compiler.wasm` → Wasm32 AOT で全件 PASS すること
- [x] 数千回の反復再入継続バウンス（3,000 回）でスタックオーバーフロー（`RangeError`）が発生せず O(1) スタック深さが実証されること
- [x] 非 `call/cc` プログラムに回帰がないこと（`test_proteus_compiler_wasm_e2e` 10 スニペットパリティ、`r7rs_aot_sample.scm` `234/0`）
- [x] `proteus-compiler.wasm` が `< 10 MiB`（`9.05 MiB`）かつ厳格 4 imports を維持していること
- [x] 全品質ゲート（`test_proteus_compiler_wasm_e2e`、`test_proteus_vm_wasm_e2e`、`test_playground_r7rs_wasm`、`test_playground_site_e2e`、`test_wasm_pipeline_parity_e2e`、`verify_wasm_stubs_parity`、`verify_pages_site.py`、`verify_public_claims.py --check`、`verify_zero_gauche`、`lint_sexpr`、`test_lint_sexpr`、`test_r7rs_traceability`、`check_scheme_no_diff` 0 diff、`./bootstrap.sh` `stage2 == stage3`）が PASS すること
