---
ID: 1455
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen 生成 <dsl>c への実 PEG パーサ直結埋込 ＆ LIR-LOOP / LIR-MEM-REF 実行コード生成実装 (ID: 1455)

## 1. 概要 / Summary
Issue #1369 完了時点で、Direct Cogen 生成 `<dsl>c` には以下 2 点の構造的ギャップが残っている。

1. **固定式パーサテンプレート依存**: [cogen.scm](../../../../src/workbench/cogen.scm) が生成する `<dsl>c` は固定の組み込み式パーサ（infix + S-expr）を埋め込んでおり、`--grammar <.peg>` から `src/peg/`（`emit-peg-string->scheme`）で生成した実 PEG パーサを使っていない。このため Mini-C のような命令型構文（`fn` / `while` / `int arr[N]`）は `minic_interp.scm --specialize` を経由する 2 段構成となっている。
2. **`LIR-LOOP` / `LIR-MEM-REF` のコード生成未接続**: `LIR-LOOP` および `LIR-MEM-REF` は `%cg-taint-check` / `%cg-budget-scan` によるセキュリティ検査対象にはなっているが、`%cg-lir->scheme` / `%cg-lir->scheme-params` / `%cg-lir->c-expr` / `%cg-lir-eval` での実行コード生成には未接続である。

本 Issue では、ホストフック経由での実 PEG パーサ直結埋め込みと、Fuel ガード付き `LIR-LOOP`・境界検査付き `LIR-MEM-REF` / `LIR-MEM-SET!` の実行コード生成を実装し、Mini-C 等の命令型 DSL を `<dsl>c` 1 コマンドでネイティブ ELF 化可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-22 Language Workbench・インタプリタ生成器 ＆ ゲストランタイム設計書](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [Issue #1362 (Stream / CPS 直結パース＆降格)](./1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)
  - [Issue #1368 (DSL 特化セキュリティ検証パス自動合成)](./1368-cogen-auto-synthesized-dsl-security-const-time-and-fuel-passes.md)
  - [Issue #1369 (Direct Cogen 多言語固定点 ＆ CI 必須ゲート化)](./1369-cogen-multilang-fixpoint-and-quadruple-oracle-ci-gate.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../../../src/workbench/cogen.scm)
- [ ] [peg.scm](../../../../src/peg/peg.scm)
- [ ] [emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm)
- [ ] [driver.scm](../../../../src/driver/driver.scm)
- [ ] [module_header.scm](../../../../src/core/module_header.scm)
- [ ] `tests/fixtures/cogen_minic/`
- [ ] [test_cogen_second_lang_fixpoint.sh](../../../../tests/workbench/test_cogen_second_lang_fixpoint.sh)
- [ ] [test_cogen_dsl_security_policy.sh](../../../../tests/workbench/test_cogen_dsl_security_policy.sh)
- [ ] `tests/workbench/test_cogen_peg_loop_mem.scm` / `.sh`（新規）
- [ ] [test_compiler.mk](../../../../mk/test_compiler.mk)

---

## 4. セキュリティ・運用制約 / Security & Operational Constraints
- **Wasm プレビュー予算（`< 7.5 MiB`）**: `PEG_SOURCES`（[emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm) = 約 68 KB）を `proteus-codegen-preview.wasm` に引き込まないこと。Issue #1368 の `cogen-register-axiom-ct-hook!` と同様にホストフック `cogen-register-peg-emitter-hook!` を介して登録し、Wasm サイズへの影響を `+0 B`（最小差分）に抑える。
- **CWE-94（文法経由コードインジェクション防止）**: 埋め込まれる PEG ルール名・生成関数識別子はすべて [emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm) の `%emit-assert-valid-ident!` / `%emit-assert-valid-fn-ident!` 検証を通すこと。
- **CWE-400（無限ループ・過大配列確保防止）**: `LIR-LOOP` コード生成は必ず決定論的 Fuel カウントダウンガード（既定上限またはポリシー `:max-fuel`、超過時 `COGEN-FUEL-EXCEEDED` で非 0 終了）を注入し、`LIR-MEM-ALLOC` 固定長配列には要素数上限 `*cogen-max-array-elems*` を適用する。
- **CWE-125 / CWE-787（配列境界外読み書き防止）**: `%cg-lir->scheme`・`%cg-lir->c-expr`・`%cg-lir-eval` が出力するすべての `LIR-MEM-REF` / `LIR-MEM-SET!` に `0 <= idx < len` 境界検査（違反時 `COGEN-BOUNDS-ERROR` Fail-Closed トラップ）を含める。
- **定数時間性保存（#1368）**: `:const-time #t` 時、`:secret` 汚染された `LIR-LOOP` 条件および `LIR-MEM-REF` / `LIR-MEM-SET!` インデックスは従来どおり `AXIOM-SEC-003` で Fail-Closed 拒否すること。
- **ゼロ Gauche・決定論性**: 埋め込み PEG コード・生成 `<dsl>c`・ゲスト ELF のすべてでゼロ Gauche 依存および 2 パス SHA-256 ビット完全一致を維持する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1455-cogen-real-peg-and-loop-mem-codegen`

1. **Phase 1: `LIR-LOOP` および `LIR-MEM-ALLOC` / `LIR-MEM-REF` / `LIR-MEM-SET!` 実行コード生成（[cogen.scm](../../../../src/workbench/cogen.scm)）**
   - 正規 LIR ノード形式を定義する:
     `(LIR-LOOP cond-lir body-lir fuel-limit)`、`(LIR-MEM-ALLOC name size init-lirs)`、`(LIR-MEM-REF name idx-lir size)`、`(LIR-MEM-SET! name idx-lir val-lir size)`。
   - `%cg-specialize`・`%cg-lir-eval`・`%cg-lir->scheme`・`%cg-lir->scheme-params`・`%cg-lir->c-expr` を拡張し、Fuel ガード付き有界ループと境界検査付き固定長配列を `elf` / `eval` / `scheme` / `c` 各ターゲットで実行可能にする。
   - `%cg-taint-check` / `%cg-budget-scan` が `:secret` 依存ループ条件・配列インデックス（`AXIOM-SEC-003`）および `COGEN-FUEL-EXCEEDED` / `COGEN-HEAP-FORBIDDEN` を引き続き Fail-Closed 拒否することを確認する。
2. **Phase 2: ホストフック経由での実 PEG パーサ埋め込み（`emit-peg-string->scheme`）**
   - [cogen.scm](../../../../src/workbench/cogen.scm) に `cogen-register-peg-emitter-hook!` を追加して [module_header.scm](../../../../src/core/module_header.scm) に公開し、[driver.scm](../../../../src/driver/driver.scm) 側で `emit-peg-string->scheme` を登録する（`proteus-codegen-preview.wasm` への `PEG_SOURCES` 混入を防止）。
   - `synthesize-compiler-cli-source-with-policy` を拡張し、オプションのコンパイル済み PEG パーサ Scheme ソース（`--embed-peg-parser` または `stmt`/`while`/`fn` 等を含む命令型文法検出時）を埋め込み、CST→LIR 降格パス `%cg-peg-cst->lir` と接続する。既存の式 DSL（`mini_rules`, `cti_ql`）は高速 Stream-CPS 経路を維持する。
3. **Phase 3: 1 ステップ Mini-C コンパイル固定点 ＆ セキュリティテスト**
   - [test_cogen_second_lang_fixpoint.sh](../../../../tests/workbench/test_cogen_second_lang_fixpoint.sh) を拡張し、`minic_c tests/fixtures/cogen_minic/p*.mc -o <elf>`（`minic_interp.scm --specialize` 非経由の 1 コマンド直接コンパイル）で全 6 プログラムの `Now == ELF64` 一致および 2 パス SHA-256 ビット完全一致を検証する（残差 S 式入力互換性も維持）。
   - 新規単体＋E2E テスト `tests/workbench/test_cogen_peg_loop_mem.{scm,sh}` を追加し（[test_compiler.mk](../../../../mk/test_compiler.mk)・`lint_sexpr` 登録）、以下を検証する：
     - 有界 `while` ループ正常実行と CWE-400 Fuel 超過トラップ
     - 固定長配列読み書きと CWE-125 / CWE-787 境界外トラップ
     - `:secret` ループ条件・配列インデックスに対する `AXIOM-SEC-003` 拒否
     - CWE-94 不正文法識別子の拒否

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `minic_c` が全 6 Mini-C フィクスチャ（`p1`–`p6.mc`）を 1 コマンドでネイティブ ELF64 へ直接コンパイルし、`Now == ELF64` 100% 一致および 2 パス決定論的 SHA-256 ビット完全一致を達成すること
- [x] `LIR-LOOP`（Fuel ガード付き）・`LIR-MEM-REF`/`LIR-MEM-SET!`（境界検査付き）が `--target=elf` / `eval` / `c` の正例および負例（CWE-400 / CWE-125 / CWE-787 / CWE-94 / `AXIOM-SEC-003`）すべてで PASS すること
- [x] `USE_GOSH=0 make test_cogen_fixpoint` が完全ゼロ Gauche かつ 60 秒以内で PASS すること（実測 `27,157 ms`）
- [x] `proteus-codegen-preview.wasm` が 7.5 MiB 未満を維持すること（実測 `7,658,241 B` / `7.30 MiB`, headroom `206,079 B`, `make test_proteus_codegen_preview_wasm_e2e` PASS）
- [x] 3 段階 `./bootstrap.sh`（`stage2 == stage3` SHA-256 `149206502b8001c2861a136efd5aac0677354d15860add7290b55334057d30d5`）＋ `make -j4 jit cng vm` ＋ `make test_cogen_dsl_security_policy` ＋ `make test_workbench_cogen` ＋ `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）＋ `make test_verify_regression`（73/73）＋ `bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 実装・検証サマリー / Implementation & Verification Summary
- **実 PEG パーサ直結埋め込み (`BACKEND_MULTI_TOOLS_PASSES` 隔離)**:
  - `src/peg/compiler/emit_scheme.scm` にオプション `(tag-rules? . #t)`（既定 `#f`、既存 C99 パーサ出力はビット完全一致維持）を追加。
  - `PEG_SOURCES` と新規 `src/workbench/cogen_peg.scm` を `BACKEND_MULTI_TOOLS_PASSES` に配置（`proteus-codegen-preview.wasm` へ `PEG_SOURCES` 非混入、`bin/proteus-cc` とは単一コピー共有、`WASM_CC_SRCS` に `$(PEG_SOURCES)` を明示追加）。
  - `src/core/module_header.scm` / `src/core/c_driver_module_header.scm` で PEG 外部識別子 317 件を移動し、`*cogen-peg-emitter-hook*` と 7 件の `cogen-peg` エクスポートを追加。
  - `src/driver/driver.scm` で `emit-peg-string->scheme` / `cogen-build-peg-cli-extensions` をフック登録し、`--embed-peg-parser` / `--no-embed-peg-parser` を追加。
  - `tests/fixtures/cogen_minic/minic.peg` の空白・キーワード境界・EOF コメントを整備。
- **実行可能 `LIR-LOOP` / `LIR-MEM-ALLOC` / `LIR-MEM-REF` / `LIR-MEM-SET!` コード生成**:
  - `src/workbench/cogen.scm` で 4 引数 `LIR-LOOP`（Fuel カウントダウン・超過時 `COGEN-FUEL-EXCEEDED`, CWE-400）、`LIR-MEM-ALLOC`（静的上限 `*cogen-max-array-elems* = 4096`）、`LIR-MEM-REF` / `LIR-MEM-SET!`（`0 <= idx < len` 境界検査・違反時 `COGEN-BOUNDS-ERROR`, CWE-125/787）を `eval` / `scheme` / `elf` / `c` 全ターゲットへ実装。
  - `#1368` の定数時間検証・バジェット検査を維持し、`:secret` ループ条件・配列読み書きインデックスを `AXIOM-SEC-003` で Fail-Closed 拒否。
- **注記（既存 `src/peg/*` の Stage 0a 監査項目）**:
  - `PEG_SOURCES` の `BACKEND_MULTI_TOOLS_PASSES` 移動により、Stage 0a (`--self-sast --audit-only`) が `src/peg/{runtime.scm,compiler/ast.scm,peg.scm}` 内の既存 `SAST-SELFHOST-001/003/004` 12 件を検出（`audit-only` で exit 0、`stage2 == stage3` ビット完全一致は影響なし）。本 Issue スコープ外のため別 Issue での整理を推奨。
- **検証結果**:
  - `./bootstrap.sh`: PASS（全 18 モジュール + `proteus_kernel_stdlib` + 最終 ELF 完全一致、`stage2 == stage3` SHA-256: `149206502b8001c2861a136efd5aac0677354d15860add7290b55334057d30d5`, `16,648,800 B`）
  - `make -j4 jit cng vm` / `make bin/proteus-cc` / `make sync_public_claims && make verify_public_claims`: PASS
  - `make test_proteus_codegen_preview_wasm_e2e`: PASS (`7,658,241 B`, 7.5 MiB 未満, headroom `206,079 B`)
  - `make test_cogen_peg_loop_mem`: PASS（単体 4 グループ + E2E 5 グループ: `elf`/`eval`/`c` + CWE-400/125/787/94 + `AXIOM-SEC-003`）
  - `USE_GOSH=0 make test_cogen_fixpoint`: PASS (`27,157 ms`, Zero-Gauche, Mini-C 全 6 フィクスチャ 1 ステップ直接 ELF64 + 残差 S 式互換)
  - `make test_cogen_dsl_security_policy` / `make test_workbench_cogen` / `make test_peg_emit_scheme` / `make test_c99_peg_grammar` / `make verify_module_headers` / `make verify_zero_gauche`: PASS
  - `SKIP_STATIC_GATES=1 make test_fast` (`check_scheme_no_diff`: 0 diff) / `make test_verify_regression` (73/73): PASS
