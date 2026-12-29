---
ID: 1375
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] コンパイル時 Peak RSS 削減（cp0 / 0-CFA / cogen 特殊化共通予算・メモ表一本化 ＆ ソース文字列ピン留め・検証前コピー監査） (ID: 1375)

## 1. 概要 / Summary
大規模スクリプト（`compiler_r7rs_expanded.scm` で 2.35 GB 規模、単体モジュールでも 558〜798 MiB）のコールドコンパイル時における Peak RSS 膨張について、実測およびコード監査により 2 つの構造的要因と 4 件の具体的ピン留め／コピー箇所を特定した。

### 現状実測ベースライン（2026-12-29 実測、Linux x86-64、`/usr/bin/time -v`）
| 計測対象 | 入力サイズ | Wall 時間 | Peak RSS | 備考 |
| :--- | :---: | :---: | :---: | :--- |
| `build/stdlib_kernel_input.scm` | `1,207 B` (includes) | `6.96s` | **`798.1 MiB`** (`817,208 KB`) | Issue #1372 着手前ベースライン |
| `build/lir_passes_in.scm` | `516,235 B` | `6.60s` | **`649.4 MiB`** (`664,944 KB`) | Issue #1372 着手前ベースライン |
| `build/backend_x86_codegen_in.scm` | `461,644 B` | `6.43s` | **`557.6 MiB`** (`571,032 KB`) | Issue #1372 着手前ベースライン |
| `test_c99_large_tu_budget` 合成 10,322 行 TU (`-O`) | — | `3,507 ms` | **`310 MB`** | 上限: `512 MB` |
| `test_c99_large_tu_budget` 4 並列合成 TU (`-j4`) | — | — | **`1,242 MB`** | 上限: `< 2,560 MB` |
| `test_c99_large_tu_budget` CWE-400 構文不正入力 | `2,266,284 B` | `335 ms` | **`158 MB`** | 上限: `256 MB` |

### 監査で特定した根本原因
1. **特殊化・インライン予算とメモ表の分散**:
   - [048_inline.scm](../../../../src/frontends/scheme/048_inline.scm): 関数単位コスト制限（`*cp0-inline-max-total-growth* = 24`）はあるが、2 回のパイプライン実行をまたぐ **TU 全体の累積 AST ノード増加上限がない**。
   - [080b_cfa_monomorph.scm](../../../../src/frontends/scheme/080b_cfa_monomorph.scm): 独立した `*cfa-max-total-clones* = 32` / `*cfa-1cfa-max-total-clones* = 16` と線形 `assoc` の `clone-cache` を保持。
   - [eval_in_language.scm](../../../../src/core/eval_in_language.scm)（`<spec-memo-table>`、`*max-spec-instances* = 8`、線形 `assoc`）＆ [cogen.scm](../../../../src/workbench/cogen.scm): 独立した特殊化管理を持ち、TU 全体で共有される予算・メモ表が存在しない。
2. **ソース文字列ピン留め ＆ 検証前全文コピー（4 件の具体箇所）**:
   - **Finding A**: [diagnostic.scm](../../../../src/core/diagnostic.scm) の `diagnostic-register-source-string!` が、エラー 0 件の正常パスでも全文を行配列へ即時分割して `*diagnostic-source-cache*` へ永久ピン留めしていた（C99 では [lexer.scm](../../../../src/frontends/c99/lexer.scm) L575 と [parser.scm](../../../../src/frontends/c99/parser.scm) L2642 で **二重登録**、`*diagnostic-max-source-lines*` 上限も未適用）。実ファイルには遅延読込 `diagnostic-load-file-lines` を活用できる。
   - **Finding B**: [driver.scm](../../../../src/driver/driver.scm)（`read-all-chars-to-string`）および [c_driver.scm](../../../../src/driver/c_driver.scm)（`%c-drv-read-stdin-text`）が 1 文字ずつの `cons` リスト構築（`16 B/char`＋`reverse`＝一時 `32 B/char`）を行っており、さらに `*form-loc-table*` が `rewrap-forms-with-locs` 後もトップレベルフォーム参照を保持し続けていた。
   - **Finding C**: [helpers.scm](../../../../src/core/helpers.scm) の `sanitize-source-path` が、`make-source-span` / `make-dual-source-span` 呼び出しのたびに文字リスト＋新規文字列を複製割付していた（ファイルパス未インターン化）。
   - **Finding D**: [runtime.scm](../../../../src/peg/runtime.scm)（`<parse-context>`）が、パース完了／構文エラー早期終了後に `text` と `memo` バケット配列を解放するクリーンアップフック（`parse-ctx-release!`）を持っていなかった。

本 Issue では、コンパイル単位ごとの共通特殊化予算＆固定バケット共通メモ表を導入し、あわせて上記 Finding A〜D を解消してコンパイル時 Peak RSS を削減した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 コンパイラ最適化・パス分割アーキテクチャ](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [048_inline.scm](../../../../src/frontends/scheme/048_inline.scm) / [050_cp0.scm](../../../../src/frontends/scheme/050_cp0.scm)
  - [080_annotator.scm](../../../../src/frontends/scheme/080_annotator.scm) / [080b_cfa_monomorph.scm](../../../../src/frontends/scheme/080b_cfa_monomorph.scm)
  - [eval_in_language.scm](../../../../src/core/eval_in_language.scm) / [cogen.scm](../../../../src/workbench/cogen.scm)
  - [diagnostic.scm](../../../../src/core/diagnostic.scm) / [helpers.scm](../../../../src/core/helpers.scm)
  - [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm)
  - [lexer.scm](../../../../src/frontends/c99/lexer.scm) / [parser.scm](../../../../src/frontends/c99/parser.scm)
  - [runtime.scm](../../../../src/peg/runtime.scm)
- 連携 Issue:
  - [Issue #1372 (コンパイラ内部 O(1) ハッシュ化 ＆ ポート直接書出し)](./1372-perf-compiler-o1-hash-tables-and-zero-alloc-asm-port-emit.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [helpers.scm](../../../../src/core/helpers.scm)（共通特殊化予算 `reset-spec-budget!` / `spec-budget-try-consume!` / `spec-budget-record-hit!` / `spec-budget-stats`・固定バケットメモ表 `spec-memo-ht-*` / `cu-spec-memo-*`・`intern-source-path` ファイル名インターン化）
- [x] [048_inline.scm](../../../../src/frontends/scheme/048_inline.scm)（TU 共通特殊化ノード予算消費フック接続）
- [x] [080b_cfa_monomorph.scm](../../../../src/frontends/scheme/080b_cfa_monomorph.scm)（共通予算＋固定バケット `clone-cache` 接続）
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)（`<spec-memo-table>` 6 フィールド固定バケット化＋共通予算連携）
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)（`cogen-lower-ast` 共通特殊化予算連携・`cogen-budget-fallback` Fail-Closed）
- [x] [diagnostic.scm](../../../../src/core/diagnostic.scm) / [lexer.scm](../../../../src/frontends/c99/lexer.scm) / [parser.scm](../../../../src/frontends/c99/parser.scm)（Finding A：実ファイルの遅延読込化・Gauche/Proteus 両互換 `%diagnostic-read-line`・二重登録撤廃・行数上限＆キー重複排除・`diagnostic-release-source-cache!`・`diagnostic-register-source-string-force!`・`env`/`ctx` 解放）
- [x] [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm)（Finding B：64 KiB チャンク読取＋64 MiB CWE-400 上限＋`*form-loc-table*` 即時解放）
- [x] [runtime.scm](../../../../src/peg/runtime.scm)（Finding D：`parse-ctx-release!` による `text`/`memo`/各種リスト解放）
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（新規公開ヘルパー同期・重複ゼロ）
- [x] [test_compile_peak_rss_and_spec_budget.sh](../../../../tests/compiler/test_compile_peak_rss_and_spec_budget.sh) ＆ [mk/test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)（特殊化予算上限・診断抜粋同一性・パスインターン `eq?`・Peak RSS 回帰テスト）

---

## 4. セキュリティ ＆ 正当性不変条件 / Security & Correctness Invariants

| 脅威 / リスク | CWE / 仕様 | 実装対策（Fail-Closed） |
| :--- | :--- | :--- |
| **AST 多重特殊化・インライン爆発** | CWE-400（Resource Exhaustion） | TU 単位で共有する累積ノード予算（`*cu-spec-node-budget-default* = 65536`）を導入し、予算枯渇時はクラッシュ／OOM せず未特殊化呼び出し・widening・`cogen-budget-fallback` へ安全にフォールバック（Fail-Closed）し、`spec-budget-stats` にカットオフを記録。 |
| **構文不正入力での過大コピー / stdin DoS** | CWE-400 | `read-all-chars-to-string` / `%c-drv-read-stdin-text` を 64 KiB チャンク読取＋64 MiB 上限付きへ置換し、実ファイルに対する事前全文行分割（Finding A）を撤廃。stdin/inline 登録時は `*diagnostic-max-source-lines*`（4096 行）上限とキー重複排除を適用。 |
| **診断抜粋の退行** | Diagnostic Fidelity | 実ファイルは `diagnostic-load-file-lines`（R7RS `read-char` ベース `%diagnostic-read-line` で Gauche/Proteus 両互換・行長クランプ）による遅延読込、C99 構文エラー時のみ `diagnostic-register-source-string-force!` で抜粋登録し、`file:line:col` とソース抜粋出力を 100% 維持。 |
| **通常ワークロードのコード生成退行・不動点** | Codegen Invariance | 既定予算 65536 により通常モジュールは枯渇せず、`make check_scheme_no_diff` == `0 diff` および `./bootstrap.sh` `stage2 == stage3` を維持。 |

---

## 5. 実測結果 / Measured Results (Before / After, 2026-12-29)

最終ブートストラップ済み `bin/proteus-boot`（SHA-256 `a41f1c96181867be5f3c88efe932f918772c1af1583f1b058676c6c0639c6f0f`、`13,951,400 B`）および `bin/proteus-cc` での単独計測結果：

| 計測対象 | Baseline（#1372 前 / #1375 監査時） | After（#1375 完了） | 差分 | 備考 |
| :--- | :---: | :---: | :---: | :--- |
| `test_c99_large_tu_budget` CWE-400 不正入力 (`2,266,284 B`) | `335 ms` / **`158 MB`** | **`215 ms`** / **`55 MB`** | **`-120 ms` (-35.8%), `-103 MB` (-65.2%)** | 上限: `< 2,000 ms` / `< 256 MB` |
| `test_c99_large_tu_budget` 合成 10,322 行 TU (`-O`) | `3,507 ms` / **`310 MB`** | `3,652 ms` / **`280 MB`** | **`-30 MB` (-9.7%)** | 上限: `15,000 ms` / `512 MB` |
| `test_c99_large_tu_budget` 4 並列合成 TU (`-j4`) | **`1,242 MB`** | **`1,123 MB`** | **`-119 MB` (-9.6%)** | 上限: `< 2,560 MB` |
| `build/stdlib_kernel_input.scm` | `6.96s` / **`798.1 MiB`** | `6.58s` / **`694.6 MiB`** (`711,264 KB`) | **`-0.38s`, `-103.5 MiB` (-13.0%)** | #1372 後: `711,356 KB` |
| `build/lir_passes_in.scm` | `6.60s` / **`649.4 MiB`** | `6.38s` / **`623.3 MiB`** (`638,292 KB`) | **`-0.22s`, `-26.1 MiB` (-4.0%)** | #1372 後: `638,168 KB` |
| `build/backend_x86_codegen_in.scm` | `6.43s` / **`557.6 MiB`** | `5.56s` / **`510.5 MiB`** (`522,788 KB`) | **`-0.87s`, `-47.1 MiB` (-8.4%)** | #1372 後: `522,884 KB` |
| `build/backend_x86_codegen_in.scm`（`-g` stdin） | `6.06s` / `526,680 KB`（#1372 後 base） | **`5.46s` / `526,328 KB`** | **`-0.60s` (-9.9%), `-352 KB`** | 64 KiB チャンク＋即時解放 |

### 検証ゲート結果
- `./bootstrap.sh`（3-stage `stage2 == stage3`・Stage 0a/0b/0c・14 モジュール＋`proteus_kernel_stdlib.{s,o}`＋最終 ELF 完全一致）: **PASS**（SHA-256 `a41f1c96181867be5f3c88efe932f918772c1af1583f1b058676c6c0639c6f0f`）
- `make -j4 jit cng vm`・`make -j4 proteus-cc`・`verify_public_claims.py --sync`: **PASS**
- `bash .githooks/pre-commit`（`verify_zero_gauche`, `lint_sexpr` 750/750, `verify_module_headers` 0 errors, `verify_r7rs_traceability`, `verify_wasm_stubs_parity`, `verify_public_claims`, `verify_md_links` 145 files / 0 errors, `verify_pages_site`）: **PASS**
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**
- `make test_verify_regression`: **PASS**
- `make test_compile_peak_rss_and_spec_budget`: **PASS**（共通予算カットオフ、メモヒット、`048_inline`/`080b`/`eval_in_language`/`cogen`、Finding A/B/C/D、`-g` stdin 診断）
- `make test_c99_large_tu_budget`: **PASS**（合成 TU `280 MB`、4 並列 `1,123 MB`、CWE-400 `55 MB` / `215 ms`、`O(1)` strlen `21 ms`）
- `make test_workbench_cogen`・`test_0cfa_devirt_monomorph`（35/35）・`test_general_inliner_fixpoint`（27/27）・`test_diagnostic_reporter`（45/45）・`test_peg`: **全 PASS**
- `make check_scheme_no_diff`: **PASS**（`0 diff`）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `048_inline`・`080b_cfa_monomorph`・`eval_in_language`・`cogen` が共通特殊化予算＆固定バケットメモ表へ統合され、病的ケースでノード爆発なくカットオフが発動すること
- [x] Finding A〜D（`diagnostic-register-source-string!` 即時分割／二重登録、char-by-char stdin 読取＋`*form-loc-table*` 保持、`sanitize-source-path` 未インターン化、`<parse-context>` 未解放）がすべて解消され、診断抜粋が 100% 維持されること
- [x] 大規模 Scheme モジュールおよび `test_c99_large_tu_budget`（特に `2.27 MB` CWE-400 不正入力・デバッグモード stdin）の Peak RSS 削減幅が `/usr/bin/time -v` で実測記録されること
- [x] `make test_compile_peak_rss_and_spec_budget`・`make test_c99_large_tu_budget`・`make test_workbench_cogen`・`make test_0cfa_devirt_monomorph`・`make test_general_inliner_fixpoint`・`make test_diagnostic_reporter`・`make test_peg`・`make check_scheme_no_diff`（`0 diff`）・`./bootstrap.sh`（`stage2 == stage3`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`・`make test_verify_regression` がすべて PASS すること
