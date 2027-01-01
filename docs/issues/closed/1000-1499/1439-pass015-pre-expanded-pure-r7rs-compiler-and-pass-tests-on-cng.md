---
ID: 1439
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Pass 015 事前展開（`--expand-dsl`）による純粋 R7RS `build/compiler.scm` / パステスト生成 ＆ 脱 `define-macro` / `bin/proteus --mode=cng` 実行化 (ID: 1439)

## 1. 概要 / Summary
Pass 015（[src/frontends/scheme/015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)）および [src/driver/driver.scm](../../../../src/driver/driver.scm) に事前展開 CLI モード `--expand-dsl [input.scm] [-o output.scm]` を実装し、`define-macro` および未展開 Nanopass DSL 構文を完全除去したバイト決定論的な純粋 R7RS `.scm` を生成できるようにした。

### リポジトリ内の主な `define-macro` 定義元（4 ファイル）
- [src/core/nanopass.scm](../../../../src/core/nanopass.scm)（`define-language` / `define-pass` / `define-picopass` / `define-femtopass` / `define-attopass` / `define-pipeline` 等）
- [src/core/helpers.scm](../../../../src/core/helpers.scm)（`define-record-type`）
- [src/core/value_repr.scm](../../../../src/core/value_repr.scm)（`define-value-repr`）
- [src/vm/lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（`define-mem-check` — 本 Issue で Pass 015 展開を追加）

### 実測・検証結果
- `build/compiler_passes.scm`（9.0 MB）→ `build/compiler_passes_expanded.scm`（**8,571,733 B / 8.2 MB**）
  - バイト決定論性（2 回実行 `cmp -s`）: **PASS**
  - `(define-macro\b`: **0 件**
  - トップレベル未展開 DSL（`define-language` / `define-pass` / `define-picopass` / `define-femtopass` / `define-attopass` / `define-pipeline` / `define-value-repr` / `define-mem-check`）: **すべて 0 件**
  - CWE-22 `-o ../outside_1439.scm`: **Fail-Closed 拒否 PASS**
- 展開済み DSL フィクスチャの `bin/proteus --mode=cng --cng-whole-module --ucng-cache` 実行:
  - cold miss: **31.8 ms**（PASS）
  - warm hit: **21.5 ms**（PASS）
- 3 段階 `./bootstrap.sh`（`stage2-modular == stage3-modular`）: **PASS**（SHA-256: `ef8c16425ff83215977980308e5f554918cd624c150872c63715ebe0842cbab6`）
- `make -j4 jit cng vm`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`（73/73）、`tests/compiler/test_expand_dsl_cng.sh`: **すべて PASS**

### 調査で判明した既知制約（後続課題）
1. **モノリシック 8.2 MB whole-module CNG コンパイル時間**:
   - `build/compiler_passes_expanded.scm` + `tests/compiler/test_nanopass_framework.scm` を単一の `--cng-whole-module` JIT スラブとしてコンパイルすると、`PROTEUS_CNG_PROFILE=bootstrap` でも 180 秒超でタイムアウトする（`gosh` は 4.4 秒）。デフォルト上限では `CWE-400: Compile-and-Go slab size exceeds bound -> 1048584` で停止する。
   - そのため [mk/test_compiler.mk](../../../../mk/test_compiler.mk) のモノリシックパステストは `RUN_SCHEME` を維持し、分割モジュール `.ucng` キャッシュ化を後続課題として扱う。
2. **`.ucng` ウォームヒット時のシンボル名逆引き表示**:
   - 未登録シンボルリテラルを `.ucng` キャッシュからリロードした際、`eq?` 比較は `#t` で一致するものの `display` が `?` と出力される既存挙動を確認した（本 Issue の `--expand-dsl` とは無関係）。

---

## 2. 設計・CLI 契約 / `--expand-dsl` CLI Contract & Security
- **CLI**: `./bin/proteus-boot --expand-dsl [input.scm] [-o output.scm]`（省略時は `stdin` → `stdout`）
- **処理**: トップレベルフォーム読み込み → `expand-dsl-forms`（Pass 015） → AST スパン（`ast-has-span?` / `%source-loc`）再帰除去 → 正規化 `write` ＋改行出力
- **セキュリティ**: `-o` パスの `..` パストラバーサルおよび NUL バイトを Fail-Closed で拒否（CWE-22）
- **フォールバック**: `USE_NATIVE_BOOT != 1` 時は `build/compiler_passes_expanded.scm` をコピー生成し、[mk/test_compiler.mk](../../../../mk/test_compiler.mk) は `$(RUN_SCHEME)` を維持。

---

## 3. トレーサビリティ / Traceability
- 関連資料:
  - 前提 Issue: [1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - 関連 Issue: [1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md](1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md)
  - 関連 Issue: [1438-route-short-lived-unit-tests-and-scripts-to-proteus-vm.md](1438-route-short-lived-unit-tests-and-scripts-to-proteus-vm.md)
  - 相補 Issue: [1434-perf-migrate-slow-test-fast-suites-from-gosh-to-native-aot.md](1434-perf-migrate-slow-test-fast-suites-from-gosh-to-native-aot.md)
  - 関連 Issue: [../../1066-implement-r6rs-syntax-case-and-native-define-macro.md](../../1066-implement-r6rs-syntax-case-and-native-define-macro.md)

---

## 4. 変更ファイル / Changed Files
- [x] [src/frontends/scheme/015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)（`define-mem-check` の Pass 015 展開追加）
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)（`--expand-dsl` CLI モード、span 再帰除去、決定論的 `write`、CWE-22 `-o` 検証）
- [x] [mk/build.mk](../../../../mk/build.mk)（`build/compiler_passes_expanded.scm` 生成ルール）
- [x] [tests/compiler/test_expand_dsl_cng.sh](../../../../tests/compiler/test_expand_dsl_cng.sh)（新規 E2E テスト：決定論性・ゼロ `define-macro`・CWE-22・CNG cold/warm 実行）
- [x] `bin/proteus-boot` および公開ハッシュ同期ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `--expand-dsl` 出力に `define-macro` 定義・未展開 Nanopass DSL 構文が一切残らず、バイト単位で決定論的である（CWE-22 負テスト含む）。
- [x] `build/compiler_passes_expanded.scm` 生成ルールと展開済み DSL フィクスチャの `bin/proteus --mode=cng --cng-whole-module --ucng-cache`（cold 31.8 ms / warm 21.5 ms）実行が PASS し、モノリシック 8.2 MB whole-module 制約が実測記録されている。
- [x] `check_scheme_no_diff`（0 diff）、3 段階 `./bootstrap.sh`（`stage2 == stage3`）、`make -j4 jit cng vm`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`、および `tests/compiler/test_expand_dsl_cng.sh` がすべて 100% PASS する。
