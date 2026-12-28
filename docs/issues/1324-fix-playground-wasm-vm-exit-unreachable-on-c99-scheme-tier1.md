---
ID: 1324
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG/SEC] Playground の C99「Hello + fib(10)」→「R7RS Scheme (Tier 1)」生成コードを「VM で実行」すると (scm-c-exit) / (exit) により proteus-vm.wasm が RuntimeError: unreachable で失敗する (ID: 1324)

## 1. 概要 / Summary
Browser Playground において、C99 プリセットの「Hello + fib(10) (printf/puts)」（`c99-hello`）でターゲット「R7RS Scheme (Tier 1)」（`target=scheme`）を生成し、「VM で実行」を実行するとエラーになる。

Node.js で Playground と同一の 3 段 Wasm パイプライン（`site/playground-assets/proteus-cc.wasm` → `proteus-codegen-preview.wasm` → `proteus-vm.wasm`）を再現した結果、`dce=false` / `dce=true` の双方で **100% 再現** した：
- `fn_main` 自体は最後まで正常に実行され、stdout へ `"Hello from Proteus C99 in Wasm32!\nfib(10) = 55\n!\n"` を出力済み。
- その直後に呼ばれる `(scm-c-exit (vector-ref regs 0))`（`= (exit 55)`）で **`RuntimeError: unreachable`** トラップが発生する。
- 一方、ネイティブ CLI（`./bin/proteus-cc --target=scheme` → `./bin/proteus-vm`）は `rc=55`・同一 stdout で正常終了する。

### 再現手順 / Steps to Reproduce
1. Browser Playground でモード `C99`・サンプル「Hello + fib(10) (printf/puts)」（`c99-hello`）を選択する。
2. コード生成プレビューで `R7RS Scheme (Tier 1)` を選び「生成」をクリックする。
3. 「VM で実行」をクリックすると `RuntimeError: unreachable` で失敗する（`dce=0/1` とも再現）。

### 再現環境 / Environment
- OS / Env: Browser Playground（Wasm32）および Node.js `v18.19.1` での 3 段 Wasm 再現
- File: [vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm), [bytecode_vm.scm](../../src/vm/bytecode_vm.scm), [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm), [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm), [playground-worker.js](../../site/playground-worker.js), [playground.js](../../site/playground.js)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm)
- [ ] [bytecode_vm.scm](../../src/vm/bytecode_vm.scm)
- [ ] [process.scm](../../lib/core/process.scm)
- [ ] [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)（L344–352：`(scm-c-exit (vector-ref regs 0))`）
- [ ] [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)（`scm-c-exit`）
- [ ] [playground-worker.js](../../site/playground-worker.js)
- [ ] [playground.js](../../site/playground.js)
- [ ] [proteus-vm.wasm](../../site/playground-assets/proteus-vm.wasm) / [manifest.json](../../site/playground-assets/manifest.json)
- [ ] [test_proteus_vm_wasm_e2e.sh](../../tests/backend/test_proteus_vm_wasm_e2e.sh)
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm) L344–352 は、C99 翻訳単位（`main` 関数あり）のエントリポイントとして末尾に `(scm-c-exit (vector-ref regs 0))` を生成し、内部で R7RS `(exit code)` を呼び出す。
2. ネイティブ環境では `exit` がプロセス終了システムコールとして正常に終了コード `55` を返すが、`proteus-vm.wasm`（[vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm)）内では `(exit <code>)` が Wasm の `unreachable` 命令（生トラップ）として終了してしまう。
3. その結果、`proteus_main()` から通常の `\x1f<result>` 応答を返せず、JS 側へ `RuntimeError: unreachable` 例外が送出される。
4. この問題は `c99-hello` の Tier 1（`target=scheme`）に限らず、C99→R7RS Scheme 生成コード全般（Tier 1 / Tier 2）およびユーザー Scheme コードの `(exit ...)` 呼び出しにも波及する。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 生成コード末尾の `(scm-c-exit (vector-ref regs 0))` を `(vector-ref regs 0)` に手動置換して実行する（非実用的）。
* **恒久対策 (Permanent Fix)**:
  1. `proteus-vm.wasm`（[vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm) / [bytecode_vm.scm](../../src/vm/bytecode_vm.scm)）内で `(exit [obj])` を Wasm `unreachable` ではなく **制御された脱出**（例外／継続経由でトップレベルへ戻り、そこまでの stdout 出力を保持したまま終了ステータス・戻り値を正常返却）として処理する。
  2. [playground-worker.js](../../site/playground-worker.js) / [playground.js](../../site/playground.js) で終了コード表示と正常終了扱いを整合させ、[proteus-vm.wasm](../../site/playground-assets/proteus-vm.wasm) および [manifest.json](../../site/playground-assets/manifest.json) を再生成・同期する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1324-playground-wasm-vm-exit-unreachable`

> （`polish-issue` フェーズで詳細化予定）

1. [vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm) および [bytecode_vm.scm](../../src/vm/bytecode_vm.scm) の `(exit [obj])` 実装経路を確認し、Wasm 実行時のみ非トラップの制御脱出（例：専用センチネル例外を `vm_wasm_main.scm` トップレベルで捕捉し、stdout＋`\x1f<exit-code>` または正常終了コードを返す）を実装する。
2. `c99-hello`（`target=scheme` / `scheme-high`、`dce=0/1`）とユーザー Scheme `(exit)` / `(exit 0)` / `(exit 42)` / `(exit #f)` を検証する。
3. `make wasm-vm` で `build/proteus-vm.wasm` を再生成し、`site/playground-assets/proteus-vm.wasm` と `manifest.json` を再同期する。
4. [test_proteus_vm_wasm_e2e.sh](../../tests/backend/test_proteus_vm_wasm_e2e.sh) および [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh) に C99→Scheme→VM 実行と `(exit n)` の E2E 回帰テストを追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] Playground の 3 段パイプライン（`proteus-cc.wasm` → `proteus-codegen-preview.wasm` → `proteus-vm.wasm`）で `c99-hello`（`target=scheme` / `scheme-high`, `dce=0/1`）が `RuntimeError: unreachable` なしで完了し、stdout（`"Hello from Proteus C99 in Wasm32!\nfib(10) = 55\n!\n"`）と終了コード `55` が正常表示されること
- [ ] ユーザー Scheme コードの `(exit)` / `(exit 0)` / `(exit 42)` / `(exit #f)` も `proteus-vm.wasm` 上で正常終了すること
- [ ] `make test_proteus_vm_wasm_e2e`・`make test_proteus_codegen_preview_wasm_e2e`・`make test_playground_site_e2e`・`make verify_pages`・`make verify_wasm_stubs_parity`・`make lint_sexpr`・`make verify_zero_gauche`・`bash .githooks/pre-commit` が PASS すること
