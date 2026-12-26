---
ID: 1144
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen 導出ゲスト評価器へのメタトレーシング JIT (`jit-merge-point!` / `jit-guard-type!`) 自動接続 (ID: 1144)

## 1. 概要 / Summary
現在 [`src/jit/core/annotations.scm`](../../../../src/jit/core/annotations.scm) の `(jit-merge-point! pc state-env)` / `(jit-guard-type! val type-sym fail-k)`、[`src/jit/runtime/deopt.scm`](../../../../src/jit/runtime/deopt.scm) のスナップショット＆仮想オブジェクト再実体化機構、および [`src/jit/case_b_eval.scm`](../../../../src/jit/case_b_eval.scm) の Case-B メタトレーシング JIT 評価器は実装済みであるが、[`src/workbench/`](../../../../src/workbench/) 側との間に以下の 3 つの接続ギャップが存在する。

1. **ワークベンチアノテーション未配線**: [`cogen.scm`](../../../../src/workbench/cogen.scm) は `@loop-header` / `@guard` アノテーションを認識せず、`jit-merge-point!` / `jit-guard-type!` への自動ローワリングおよび LIR ノードへのメタデータ保持ができない。
2. **`<guest-frame-descriptor>` ↔ Deopt スナップショット変換未実装**: [`frame.scm`](../../../../src/workbench/frame.scm) の静的ゲストフレーム（スロット番号管理ベクトル）を [`deopt.scm`](../../../../src/jit/runtime/deopt.scm) の `%deopt-snapshot` 形式へ双方向変換・境界検証付きで復元するブリッジが存在しない。
3. **2 引数 `jit-guard-type!` および `@loop-header` / `@guard` の評価器非対応**: [DSN-33-22 §6.1](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md#61-インタプリタへの-loop-header--guard-アノテーションによる-jit-自動有効化) が示す `(jit-guard-type! lhs 'fixnum)`（`fail-k` 省略形）が `annotations.scm` および `case_b_eval.scm` で未サポート。

本 Issue ではこれら 3 点を最小・疎結合（`compiler_base_core.o` に JIT ランタイム依存を持ち込まない設計）で接続し、ゲスト評価器の `@loop-header` / `@guard` アノテーションから内因的メタトレーシング JIT（IDLE → RECORDING → COMPILED → PE/Virtuals → W^X `jit_buffer`）と損失ゼロのゲストフレーム Deopt 復元を自動有効化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 §6.1 (インタプリタへの `@loop-header` / `@guard` アノテーションによる JIT 自動有効化)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md#61-インタプリタへの-loop-header--guard-アノテーションによる-jit-自動有効化)
  - [DSN-33-23 (内因的メタトレーシング JIT アーキテクチャ設計書)](../../../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [REQ-01 (REQ-FR-04, REQ-FR-05)](../../../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [frame.scm](../../../../src/workbench/frame.scm) — `gfd-frame-vec->alist`、`gfd-alist->frame-vec`、`gfd->deopt-snapshot`（純データ `%deopt-snapshot` 生成、JIT 依存ゼロ）、スロット境界・サイズ上限チェック（CWE-125/787/400）。
- [x] [cogen.scm](../../../../src/workbench/cogen.scm) — `cogen-lower-jit-annotations`（`@loop-header` → `jit-merge-point!`、`@guard` → `jit-guard-type!` への冪等ローワリング、再帰上限 CWE-400）、`cogen-lower-ast` での `@loop-header` / `@guard` / `jit-merge-point!` / `jit-guard-type!` ノード保持（`LIR-CALL` 経由）。
- [x] [annotations.scm](../../../../src/jit/core/annotations.scm) — `jit-guard-type!` マクロの 2 引数形式 `(jit-guard-type! val type-sym)` 追加（既定 bailout タグ `'deopt-bailout`）。
- [x] [deopt.scm](../../../../src/jit/runtime/deopt.scm) — `deopt-restore-guest-frame`（スナップショット＋マシン状態から `<guest-frame-descriptor>` 準拠ベクトルフレームを境界検査付きで無損失復元）。
- [x] [case_b_eval.scm](../../../../src/jit/case_b_eval.scm) — `%case-b-eval` への `@loop-header` / `@guard` 分岐および 2 引数 `jit-guard-type!` 対応、ならびに `case-b-eval-guest-with-stats`（`<guest-frame-descriptor>` とフレームベクトルを伴うゲスト評価・Deopt 復元統合エントリ）。
- [x] [test_workbench_frame.scm](../../../../tests/workbench/test_workbench_frame.scm), [test_workbench_cogen.scm](../../../../tests/workbench/test_workbench_cogen.scm), [test_jit_annotations.scm](../../../../tests/jit/test_jit_annotations.scm), [test_case_b_meta_tracing_jit_eval.scm](../../../../tests/workbench/test_case_b_meta_tracing_jit_eval.scm) — 単体・境界・`Now` vs JIT 意味論一致テスト。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1144-connect-cogen-guest-evaluators-to-meta-tracing-jit-guards`

### 4.1 アノテーション構文仕様（DSN-33-22 §6.1 準拠）
- `(@loop-header <pc-expr> <state-expr>)` / `(@loop-header <pc-expr> <state-expr> <body-expr> ...)`
  - → `(jit-merge-point! <pc-expr> <state-expr>)`（ボディ付き時は `(begin (jit-merge-point! ...) <body> ...)`）へローワリング。
- `(@guard <val-expr> <type-sym>)` / `(@guard <val-expr> <type-sym> <fail-k>)`
  - → `(jit-guard-type! <val-expr> <type-sym> <fail-k>)`（`fail-k` 省略時は `'deopt-bailout`）へローワリング。
- 既存の `(jit-merge-point! ...)` / `(jit-guard-type! ...)` もそのまま受理（冪等性保証）。`quote` 内は書き換えない。

### 4.2 Guest Frame Descriptor ↔ Deopt スナップショット変換 (`frame.scm` / `deopt.scm`)
- `frame.scm`（`compiler_base_core.o` 側、JIT ランタイム非依存）に純粋データ変換を追加:
  - `gfd-frame-vec->alist (gfd vec)`: ベクトル長が `gfd-slot-count` 以上であることを検査し（CWE-125/787）、`((slot-name . val) ...)` を生成。
  - `gfd-alist->frame-vec (gfd alist . opt-base-vec)`: ベースベクトルをシャローコピー（無指定時は `make-vector`）した上で `gfd-lookup-slot` で境界検査しつつ各スロットへ復元し、未記載スロットを保持。
  - `gfd->deopt-snapshot (pc gfd slot-state . opt-virtuals)`: `slot-state`（alist またはベクトル）から `(%deopt-snapshot (%pc pc) (%frame-vars ...) (%virtual-objects ...))` を生成。
  - CWE-400 防御として `*gfd-max-snapshot-slots*`（1024）を超えるスロット数の変換をエラー拒否。
- `deopt.scm` に `deopt-restore-guest-frame (snapshot machine-state gfd . opt-base-vec)` を追加し、`restore-interpreter-frame` + `gfd-alist->frame-vec` で型／範囲検証付きの無損失ベクトル復元を行う。

### 4.3 Direct Cogen アノテーションローワリング (`cogen.scm`)
- `cogen-lower-jit-annotations`（`case-lambda`: 既定 `depth=0`）を追加し、再帰上限 `*cogen-max-recursion-depth*`（CWE-400）を強制しつつ `@loop-header` / `@guard` を `jit-merge-point!` / `jit-guard-type!` へ変換する。
- `cogen-lower-ast` の `case tag` に `@loop-header` / `jit-merge-point` / `jit-merge-point!` および `@guard` / `jit-guard-type` / `jit-guard-type!` を追加し、子式をスロット化した上で `make-lir-call` として保持（既存の `mini_rules` / `cti_ql` / `scheme_interp` 残余コードは不変）。
- `cogen-prepare-jit-evaluator` ヘルパー（`derive-cogen-compiler` 利用前に `@loop-header` / `@guard` を展開するラッパー）を提供。

### 4.4 JIT アノテーション ＆ Case-B 評価器統合 (`annotations.scm` / `case_b_eval.scm`)
- `annotations.scm`: `jit-guard-type!` マクロに 2 引数ルール `((jit-guard-type! val type-sym) ...)` を追加（`fail-k` = `'deopt-bailout`）。
- `case_b_eval.scm`:
  - `jit-guard-type` / `jit-guard-type!` 分岐で 2 引数形式（`(null? (cdddr expr))` → `'deopt-bailout`）を許容。
  - `@loop-header` / `@guard` 分岐を追加し、`%case-b-handle-merge-point!` およびガード／Deopt 経路へ直結。
  - `case-b-eval-guest-with-stats (expr gfd frame-vec)` を追加:
    - 実行中は `with-guest-frame-descriptor` で `gfd` を束縛し、初期 `frame-vec` を `gfd-frame-vec->alist` で評価環境へ展開。
    - `cogen-lower-jit-annotations` → `auto-instrument-form` → `%case-b-eval` の順に実行。
    - Deopt 発生時は `gfd->deopt-snapshot` ＆ `deopt-restore-guest-frame` を通じて復元済みゲストフレームベクトル `restored-frame` を統計 alist に含めて返却。
    - 非 JIT（`set-jit-enabled! #f`）実行と JIT 実行の結果・復元フレームが 100% 一致することを保証。

### 4.5 セキュリティ脅威モデル (Threat Model)

| 脅威 / CWE | 攻撃面・発生箇所 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-400** (Resource Exhaustion) | 深くネストした `@loop-header`/`@guard` AST や過大スロット数の GFD スナップショット、暴走トレース／ガード | `cogen-lower-jit-annotations` は `*cogen-max-recursion-depth*`（500）、`frame.scm` は `*gfd-max-snapshot-slots*`（1024）、JIT 側は `*jit-max-trace-length*`（1000）・`*jit-max-guard-count*`（256）でフェイルクローズ停止。 |
| **CWE-125 / CWE-787** (Out-of-Bounds Frame Slot Access) | `gfd-frame-vec->alist` / `gfd-alist->frame-vec` での不正スロット番号・短すぎるベクトル | 全アクセスで `(and (integer? idx) (>= idx 0) (< idx (vector-length vec)))` および `gfd` レコード型チェックを強制し、範囲外は即座にエラー停止する。 |
| **CWE-617 / CWE-674** (Speculation Bailout Failure / Deopt Thrashing) | 型ガード失敗時の不整合フレーム復帰、または同一ループの無限 Deopt | `trigger-guard-deopt!` と `deopt-restore-guest-frame` で無損失復元し、`*jit-max-deopt-thrash*`（3）到達でトレースを自動ブラックリスト化。 |

### 4.6 検証計画 (Verification Plan)
1. `make test_workbench_frame`: GFD↔alist / GFD→`%deopt-snapshot` / `gfd-alist->frame-vec` / スロット範囲外＆上限超過拒否。
2. `make test_workbench_cogen`: `cogen-lower-jit-annotations`（`@loop-header` / `@guard` / `quote` 保護 / 冪等性 / CWE-400 深度上限）、`cogen-lower-ast` での JIT ノード保持。
3. `make test_jit`: 2 引数 `jit-guard-type!`（`test_jit_annotations.scm`）を含む全 JIT 単体テスト PASS。
4. `make test_case_b_meta_tracing_jit_eval`: `@loop-header` + `@guard` 付きゲストループの COMPILED 到達、途中型変化（`fixnum` → `flonum`）での Deopt 無損失復元（GFD ベクトル復元確認）、`Now`（JIT 無効） vs JIT 実行の出力意味論 100% 一致。
5. 必須品質ゲート: `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`（0 diff）, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make test_fast`, `bash .githooks/pre-commit`。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `cogen-lower-jit-annotations` が `@loop-header` / `@guard` を `jit-merge-point!` / `jit-guard-type!` へ冪等かつ CWE-400 深度上限付きでローワリングし、`cogen-lower-ast` が該当ノードを保持できること。
- [x] `<guest-frame-descriptor>` ↔ `%deopt-snapshot` 変換および境界検査付き無損失ゲストフレームベクトル復元（`gfd-frame-vec->alist`, `gfd-alist->frame-vec`, `gfd->deopt-snapshot`, `deopt-restore-guest-frame`）が実装・テストされていること。
- [x] 2 引数 `jit-guard-type!` および `@loop-header` / `@guard` 付きゲスト評価器ループが Case-B JIT でトレースコンパイルされ、型ガード失敗時に損失ゼロでインタプリタ状態・ゲストフレームへ Deopt 復元すること。
- [x] 非 JIT 実行（`Now`）と JIT トレース実行の出力意味論が 100% 一致すること。
- [x] `make test_workbench_frame`, `make test_workbench_cogen`, `make test_jit`, `make test_case_b_meta_tracing_jit_eval` がすべて PASS すること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make test_fast`, `bash .githooks/pre-commit` をすべて PASS すること。

---

## 6. 実装・検証結果サマリー

### 主な実装点
- [`frame.scm`](../../../../src/workbench/frame.scm): `gfd-frame-vec->alist`, `gfd-alist->frame-vec`, `gfd->deopt-snapshot` を追加（`*gfd-max-snapshot-slots* = 1024` の CWE-400 上限と CWE-125/787 境界チェック、`*compiler-abort-on-error* = #f` 時の早期リターンを実装。JIT ランタイム依存ゼロ）。
- [`cogen.scm`](../../../../src/workbench/cogen.scm): `cogen-lower-jit-annotations`（`'depth-limit-exceeded` 伝播・冪等性・`quote` 保護）、`cogen-prepare-jit-evaluator` を追加し、`cogen-lower-ast` で `@loop-header` / `@guard` / `jit-merge-point!` / `jit-guard-type!` を `LIR-CALL` として保持。
- [`annotations.scm`](../../../../src/jit/core/annotations.scm): 2 引数 `jit-guard-type!` 省略形（既定 `'deopt-bailout`）を追加。
- [`deopt.scm`](../../../../src/jit/runtime/deopt.scm): `deopt-restore-guest-frame` を追加。
- [`case_b_eval.scm`](../../../../src/jit/case_b_eval.scm): `@loop-header` / `@guard` / 2 引数 `jit-guard-type!` 分岐および `case-b-eval-guest-with-stats`（`<guest-frame-descriptor>` とフレームベクトルによる JIT コンパイル・無損失 Deopt 復元・`Now` vs JIT 一致検証）を実装。
- [`test_workbench_cogen.scm`](../../../../tests/workbench/test_workbench_cogen.scm): Group 7 追加にあわせ、#1137 以降 `src/core/diagnostic.scm` の出力形式（`(guest-file ...)` を含む）と乖離していた Group 6 の `dual-span` アサーションを更新。

### 検証結果
- `make lint_sexpr`: **PASS** (536 files balanced)
- `make test_lint_sexpr`: **PASS** (27 tests)
- `make verify_zero_gauche`: **PASS**
- `make test_r7rs_traceability`: **100% PASS** (168 `.sld`, 67 `.scm`)
- `make test_workbench_frame`: **PASS** (Group 6 GFD↔Deopt & CWE-125 含む)
- `make test_workbench_cogen`: **PASS** (0 FAIL lines、Group 7 `@loop-header`/`@guard` & CWE-400、`proteus-cogen` E2E 含む)
- `make test_jit`: **PASS** (2 引数 `jit-guard-type!` 含む、auto-instrument 24/24・trace opt 14/14・deopt 35/35・jit_buffer 27/27・guard elim 18/18・bridge 20/20・examples 7/7)
- `make test_case_b_meta_tracing_jit_eval`: **49/49 PASS** (Group 7 `@loop-header` / `@guard` COMPILED 到達、fixnum→flonum Deopt 無損失復元、`Now` vs JIT 意味論一致含む)
- `make check_scheme_no_diff`: **PASS** (0 diff vs `e3ec2f2`)
- `./bootstrap.sh`: **SUCCESS** (全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・最終 ELF ビット完全一致)
  - `stage2-modular == stage3-modular` SHA-256: `6a7a6058d740efca35ad6b02194364953bf436241cb09c82144f9caff60dcf97`
  - 補足: Stage 0a `--audit-only` で `src/workbench/frame.scm` のドット可変長引数 2 箇所（`SAST-SELFHOST-001`、既知 10 件 → 12 件）が報告されたが、ビルド・不動点には影響なし（`case-lambda` 化は今後の軽微な改善候補）。
- `make -j4 jit cng vm`: **PASS**
- `make test_fast`: **PASS**
- `bash .githooks/pre-commit`: **PASS**
