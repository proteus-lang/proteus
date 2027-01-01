---
ID: 1439
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Pass 015 事前展開（`--expand-dsl`）による純粋 R7RS `build/compiler.scm` / パステスト生成 ＆ 脱 `define-macro` / `bin/proteus --mode=cng` 実行化 (ID: 1439)

## 1. 概要 / Summary
現在の `build/compiler.scm` およびコンパイラ内部テスト（`build/runner_*.scm` 等、`mk/test_compiler.mk` に残る `RUN_SCHEME` 参照 161 箇所）は、ソースファイルを単純 `cat` 結合しているため、約 200 箇所以上の未展開 Nanopass DSL 構文と 4 ファイルのホスト専用 `define-macro` ブリッジを含んだままであり、`bin/proteus` / `bin/proteus-vm` では `unbound variable: define-macro` で実行できない。

### リポジトリ内の主な `define-macro` 定義・利用規模
- 定義元（4 ファイル）:
  - [src/core/nanopass.scm](../../src/core/nanopass.scm)（`define-language` / `define-pass` / `define-picopass` / `define-femtopass` / `define-attopass` / `define-pipeline` 等）
  - [src/core/helpers.scm](../../src/core/helpers.scm)（`define-record-type`）
  - [src/core/value_repr.scm](../../src/core/value_repr.scm)（`define-value-repr`）
  - [src/vm/lir_interpreter.scm](../../src/vm/lir_interpreter.scm)（`define-mem-check`）
- 呼び出し件数（概算）:
  - `define-picopass`: `src/` 122 件 / `tests/` 52 件
  - `define-record-type`: `src/` 84 件 / `tests/` 31 件
  - `define-pass`: `src/` 25 件 / `tests/` 43 件
  - `define-language`: `src/` 22 件 / `tests/` 14 件
  - `define-attopass` / `define-femtopass`: `src/` 26 件 / `tests/` 7 件

R7RS 非標準かつ非衛生的な `define-macro` をランタイム（`bin/proteus` / `bin/proteus-vm`）へ追加する代わりに（Issue #1066 の言語機能拡張とは独立）、Pass 015（[src/frontends/scheme/015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm)）に事前展開モード（`--expand-dsl`）を追加し、`define-macro` を完全除去した純粋 R7RS `.scm` を出力する。これにより、`src/` の Nanopass DSL の表現力を損なわずに `build/compiler.scm` やパステスト（`tests/passes/*`, `tests/lir/*`）を `bin/proteus --mode=cng --cng-whole-module --ucng-cache` 上でゼロ `gosh`・ゼロ `define-macro` 実行できるようにする。

※ `test_c99_*` および `check_scheme_no_diff` のネイティブ AOT（`bin/proteus-cc` / `bin/proteus-boot`）移行は [closed/1000-1499/1434-perf-migrate-slow-test-fast-suites-from-gosh-to-native-aot.md](closed/1000-1499/1434-perf-migrate-slow-test-fast-suites-from-gosh-to-native-aot.md) で別途扱う。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 前提 Issue: [closed/1000-1499/1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](closed/1000-1499/1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - 相補 Issue: [closed/1000-1499/1434-perf-migrate-slow-test-fast-suites-from-gosh-to-native-aot.md](closed/1000-1499/1434-perf-migrate-slow-test-fast-suites-from-gosh-to-native-aot.md)
  - 関連 Issue: [1066-implement-r6rs-syntax-case-and-native-define-macro.md](1066-implement-r6rs-syntax-case-and-native-define-macro.md)
  - [src/frontends/scheme/015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/frontends/scheme/015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [src/core/nanopass.scm](../../src/core/nanopass.scm)
- [ ] [src/core/helpers.scm](../../src/core/helpers.scm)
- [ ] [src/core/value_repr.scm](../../src/core/value_repr.scm)
- [ ] [src/vm/lir_interpreter.scm](../../src/vm/lir_interpreter.scm)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1439-pass015-pre-expanded-pure-r7rs-compiler-and-pass-tests`

1. `polish-issue` にて `--expand-dsl` CLI 契約（Pass 015 出力の決定論性・`define-macro` ゼロ保証・`define-record-type` / `define-mem-check` の扱い）を確定する。
2. `src/driver/driver.scm` に `--expand-dsl` モードを配線し、`build/compiler.scm` およびコンパイラパステストの生成物から `define-macro` を除去する。
3. 展開済みパステストが `bin/proteus --mode=cng --cng-whole-module --ucng-cache` 上で `gosh` なしに動作・高速化することを確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--expand-dsl` 出力に `define-macro` 定義・未展開 Nanopass DSL 構文が一切残らない。
- [ ] 展開済み `build/compiler.scm` および対象パステスト（`tests/passes/*`, `tests/lir/*`）が `bin/proteus --mode=cng --cng-whole-module --ucng-cache` で完走する。
- [ ] `check_scheme_no_diff`（0 diff）、3 段階 `./bootstrap.sh`、および品質ゲート（`pre-commit`, `test_fast`, `test_verify_regression`）が PASS する。
