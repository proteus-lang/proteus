---
ID: 1436
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG/SEC] CNG `--cng-whole-module` / `--ucng-cache` の `-l` プリロード統合 ＆ VM / CNG / `--load-ubc` 組み込み環境パリティ修正 (ID: 1436)

## 1. 概要 / Summary
個別 AOT 検証・生成ツール群（14 本）および一般スクリプトを `bin/proteus`（`--mode=cng --cng-whole-module --ucng-cache`）へ統合するにあたり、以下 3 件の不具合・環境パリティ欠落が確認された。

1. **`-l <file>` プリロード指定時に `--ucng-cache` / whole-module キャッシュがバイパスされる**:
   [src/driver/jit.scm](../../src/driver/jit.scm) 2218 行目の `(null? (cli-opts-actions parsed))` ガードにより、全 14 本の `scripts/*_core.scm` + `scripts/*.scm` ツールのように `-l` を伴う実行では `--ucng-cache` 経路に入らない。
2. **`current-directory` 等の組み込み手続きが `--mode=cng`（非 whole-module）および `--load-ubc` で未定義エラーになる**:
   [src/driver/interpreter_large_libs.scm](../../src/driver/interpreter_large_libs.scm) 95 行目に `current-directory` は登録されており、単一ファイル結合＋`--cng-whole-module` では正常動作するにもかかわらず、`-l` 付き `--mode=cng` および `--load-ubc`（`bin/proteus-vm` / `bin/proteus`）では `unbound variable: current-directory` で失敗する。
3. **`bin/proteus-vm` での `verify_markdown_links` 実行時に偽陽性のリンク切れエラーが発生する**:
   `bin/proteus`（tiered）、`--cng-whole-module`、ネイティブ AOT（`build/verify_markdown_links`）では 0 エラーとなる同一入力に対し、`bin/proteus-vm` では文字列・UTF-8 インデックス差異に起因するとみられる誤検知（`MD-LINK-001`）が発生する。

### 再現手順 / Steps to Reproduce
1. `./bin/proteus --mode=cng -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm`
   → `*** ERROR: unhandled exception: (error-object "eval: unbound variable" current-directory)`
2. `./bin/proteus-vm --emit-ubc /tmp/vml.ubc <combined_vml.scm> && ./bin/proteus-vm --load-ubc /tmp/vml.ubc`（および `./bin/proteus --load-ubc /tmp/vml.ubc`）
   → `*** ERROR: unhandled exception: (error-object "proteus-vm: unbound variable" "current-directory")`
3. `./bin/proteus-vm -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm`
   → `docs/AI_AGENT_GUIDE.md:5: error[MD-LINK-001]: broken relative link: '-25 §3](designs/DSN-33-22-proteus_language_workbenc`（偽陽性）

### 再現環境 / Environment
- OS / Env: Linux x86-64（`bin/proteus`, `bin/proteus-vm`）
- File: [src/driver/jit.scm](../../src/driver/jit.scm), [src/driver/interpreter_large_libs.scm](../../src/driver/interpreter_large_libs.scm), [src/driver/vm_main.scm](../../src/driver/vm_main.scm)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/driver/jit.scm](../../src/driver/jit.scm)
- [ ] [src/driver/compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] [src/driver/ucng_cache.scm](../../src/driver/ucng_cache.scm)
- [ ] [src/driver/cli_common.scm](../../src/driver/cli_common.scm)
- [ ] [src/driver/vm_main.scm](../../src/driver/vm_main.scm)
- [ ] [src/driver/interpreter_large_libs.scm](../../src/driver/interpreter_large_libs.scm)
- [ ] [src/vm/bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [tests/compiler/test_compile_and_go_interp.scm](../../tests/compiler/test_compile_and_go_interp.scm)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- **仮説（`polish-issue` にて詳細確認）**:
  - `src/driver/jit.scm:2218` が `(null? (cli-opts-actions parsed))` を条件としており、`-l` プリロードファイルをキャッシュキー（SHA-256）計算および whole-module 結合対象に含めていない。
  - `src/driver/interpreter_large_libs.scm:95` の `current-directory` 登録が `--mode=cng` 通常経路および `--load-ubc` 起動時のグローバル環境初期化に配線されていない可能性がある。
  - `bin/proteus-vm` の文字列／UTF-8 処理またはバイトコード実行に、tiered / CNG whole-module / AOT と挙動が乖離する箇所がある。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 複数ファイルを 1 ファイルに手動結合して `bin/proteus --mode=cng --cng-whole-module --ucng-cache` に渡す。
* **恒久対策 (Permanent Fix)**: `-l` プリロードを含む `--cng-whole-module` / `--ucng-cache` キャッシュ統合、VM / CNG / `--load-ubc` 間の組み込み環境 SSOT 統一、および `bin/proteus-vm` の `MD-LINK-001` 偽陽性原因の修正を行う。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1436-cng-preload-ucng-cache-and-env-parity`

1. `polish-issue` にて 3 件それぞれの根本原因と変更箇所を確定する。
2. `-l` プリロード＋メインファイルのハッシュ合成と `.ucng` キャッシュ対応を実装する。
3. `--mode=cng` および `--load-ubc` の組み込み環境初期化を統一し、`bin/proteus-vm` の文字列走査差異を修正する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `./bin/proteus --mode=cng --cng-whole-module --ucng-cache <dir> -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm` がエラーなく完走し、2 回目以降キャッシュヒットする。
- [ ] `--load-ubc`（`bin/proteus-vm` / `bin/proteus`）で `current-directory` が正常に解決される。
- [ ] `./bin/proteus-vm -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm` が AOT 版と同じく 0 エラーで完走する。
- [ ] 回帰テストおよび品質ゲート（`pre-commit`, `test_fast`, `test_verify_regression`）が PASS する。
