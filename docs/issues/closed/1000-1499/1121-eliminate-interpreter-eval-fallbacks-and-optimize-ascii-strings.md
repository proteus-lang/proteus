---
ID: 1121
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] DSN-38 Step 2-3: `guard` / `define-record-type` / `case-lambda` / 文字列操作のインタプリタ eval フォールバック解消 ＆ ASCII `O(1)` 高速化 (ID: 1121)

## 1. 概要 / Summary
[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 2（Step 2-3）として、Web サーバ・TCP サーバのホットパス（`define-record-type` によるリクエスト/接続構造体、`guard`/`with-exception-handler`/`raise`/`raise-continuable` による接続例外隔離、`case-lambda`、UTF-8 文字列操作）が Bytecode VM / Tiered JIT / CNG で低速な tree-walk `eval` へフォールバックする問題を解消する。あわせて ASCII 文字列に対する `O(1)` 参照高速化および `(with-fuel-limit n thunk)` によるリクエスト単位の燃料隔離を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §2.2 / §2.3 / §5.3 / §7.3](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-33-43 3方式統合 Scheme インタプリタ設計書](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1115 (Step 1-1: クローズ済み)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)
  - [Issue #1120 (Step 2-2: クローズ済み)](1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) — `define-record-type` を `%vm-uses-dynamic-macro?` から除外しバイトコード直コンパイル化
- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `%vm-consume-request-fuel!` によるリクエスト単位燃料制限および `string-set!` 時の ASCII キャッシュ無効化
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `*cng-r7rs-core-prelude*` (`string-copy!`) 拡充、`%ssot-uses-dynamic-macro-or-record?` / `%tiered-uses-dynamic-macro?` から `define-record-type`/`guard`/`raise`/`with-exception-handler` 除外、`keep-list` および `--mode=trace` 燃料隔離連携
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `*cng-ssot-fallback-syms*` から `define-record-type`, `case-lambda`, `string-copy!`, `utf8->string`, `string->utf8`, `string-ref`, `string-length`, `raise`, `raise-continuable`, `with-exception-handler`, `guard` を削除
- [x] [lib/core/exception.scm](../../../../lib/core/exception.scm) — `*proteus-fuel-limit*`, `(fuel-exhausted-error? obj)`, `(with-fuel-limit n thunk)` 実装
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm) — `with-fuel-limit` / `fuel-exhausted-error?` / `%utf8-invalidate-ascii-cache!` 公開および `%eval-core` 燃料消費検査
- [x] [src/core/eval_in_language.scm](../../../../src/core/eval_in_language.scm) — `ctfe-step-fuel` の動的評価モード向けリクエスト燃料消費対応
- [x] [lib/core/string.scm](../../../../lib/core/string.scm) — 8 スロット `eq?` 純 ASCII キャッシュ（`*utf8-ascii-cache*` / `*utf8-ref-probe*`）・`%utf8-string-length`/`%utf8-string-ref` `O(1)` 高速パス・ミューテーション時キャッシュ無効化
- [x] [tests/jit/test_eval_fallback_and_fuel.scm](../../../../tests/jit/test_eval_fallback_and_fuel.scm)（新規作成） — eval フォールバック非発生・ASCII `O(1)` 文字列性能/正当性・UTF-8 正当性・キャッシュ無効化・`(with-fuel-limit n thunk)` 隔離回帰テスト
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `test_eval_fallback_and_fuel` ターゲット登録
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) — Issue `#1121` 改善実績の記録

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

サーバのホットパス構文直結および燃料制限・ASCII 高速パス導入にあたり、以下の脅威と防御要件を必須とする：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-835 / CWE-400**<br>Infinite Loop / Algorithmic DoS | 悪意あるクライアント入力・スクリプトにより 1 リクエストのハンドラが無限ループまたは暴走再帰に陥り、イベントループ全体を停止させる | `(with-fuel-limit n thunk)` により、常駐イベントループ本体は無制限で動作させつつ、各リクエスト `thunk` のみを燃料予算 `n` で安全中断し、外側ループの燃料状態を汚染しない。 |
| **CWE-400 / CWE-125**<br>`O(n^2)` UTF-8 Scan DoS & Bounds | 長大な HTTP ヘッダ・ボディ解析で `string-length` / `string-ref` が毎回 `O(n)` UTF-8 デコードを実行し CPU 枯渇を招く問題、および ASCII 高速パスでのマルチバイト境界誤認 | 文字列が純 ASCII であるか（先頭バイト／ビット検査等）を厳格に検証した上で `O(1)` パスへ分岐し、非 ASCII 文字を含む文字列は必ず従来の完全 UTF-8 デコード＋境界チェック経路を通す。 |
| **CWE-703**<br>Improper Exception Handling Across Engines | `guard` / `raise` / `with-exception-handler` が実行エンジン（tree-walk `eval` vs VM vs JIT vs CNG vs AOT）間で異なる巻き戻し挙動・未捕捉例外漏れを起こす | すべての実行系で共通の R7RS 例外ハンドラスタックおよび `dynamic-wind` セマンティクスを通過させ、フォールバック撤廃後も全 923 R7RS テストが全エンジンで完全一致することを検証する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1121-eliminate-interpreter-eval-fallbacks-and-optimize-ascii-strings`

### Phase 1: インタプリタ `eval` フォールバック解消 ([src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm), [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm))
1. **`bytecode_compiler.scm` / `jit.scm` のフォールバックリスト整理**:
   - `bytecode_compiler.scm`（1791 行付近）および `jit.scm`（1050 行付近）のフォールバック対象から `define-record-type`, `guard` 等を除外し、既に実装済みの `%vm-desugar-guard`, `%vm-desugar-case-lambda`, `define-record-type` 展開と直接連携してバイトコード化／JIT 化されるようにする。
2. **`compile_and_go.scm` (`*cng-ssot-fallback-syms*`) 削減**:
   - `*cng-ssot-fallback-syms*`（83–90 行付近）に含まれる `define-record-type`, `case-lambda`, `raise`, `raise-continuable`, `with-exception-handler`, `guard` について、CNG AOT パイプラインで直接処理できるものはリストから削除し、tree-walk `eval` (`%cng-invoke-ssot-fallback!`) 経由を排除する。
3. **例外・レコード・多引数クロージャの動作一致検証**:
   - 既存 `test_r7rs_jit_cng` 全 923 テストおよび新規フォールバック非発生検証テストで、VM / Tiered JIT / CNG / AOT ELF 間の完全一致を確認する。

### Phase 2: ASCII 文字列 `O(1)` 高速パス ([lib/core/string.scm](../../../../lib/core/string.scm), [lib/core/bytevector.scm](../../../../lib/core/bytevector.scm))
1. **ASCII `O(1)` 高速判定とインデックス参照**:
   - [lib/core/string.scm](../../../../lib/core/string.scm) の文字列長・参照・スライス・結合パス（`string-length`, `string-ref`, `substring`, `string-append2`, `string-copy-range` 等）で、純 ASCII 文字列に対してバイト長／バイト直接参照による `O(1)` パスを導入する（非 ASCII を含む場合は既存 UTF-8 パスを維持）。
2. **`string->utf8` / `utf8->string` 高速変換**:
   - [lib/core/bytevector.scm](../../../../lib/core/bytevector.scm) / [lib/core/string.scm](../../../../lib/core/string.scm) の UTF-8 相互変換で ASCII 範囲一括コピーパスを最適化し、HTTP ヘッダパース等のスループットを改善する。

### Phase 3: `(with-fuel-limit n thunk)` リクエスト単位燃料隔離 ([src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm), [lib/core/eval.scm](../../../../lib/core/eval.scm))
1. **燃料制限スコーププリミティブの実装**:
   - Bytecode VM（`src/vm/bytecode_vm.scm`）および JIT / CNG / `eval.scm` において、外側コードの実行時間を無制限に保ったまま内側 `thunk` のステップ／バックエッジ燃料を `n` に制限し、超過時に隔離された例外／シグナルで安全に復帰できる `(with-fuel-limit n thunk)` を提供する。
   - ネスト呼び出し・`guard` 捕捉・正常終了後の燃料状態復元の安全性を確保する。

### Phase 4: 回帰テスト ＆ 品質ゲート
1. `tests/jit/test_eval_fallback_and_fuel.scm` を作成し、以下を検証する：
   - `define-record-type` / `guard` / `with-exception-handler` / `raise` / `case-lambda` / 文字列操作がフォールバックなしで VM / Tiered / CNG 上で正しく動作すること
   - 純 ASCII・混在 UTF-8・境界テストでの `string-length` / `string-ref` / `substring` / `string->utf8` / `utf8->string` 正当性 ＆ 大規模 ASCII 文字列のスキャン性能
   - `(with-fuel-limit n thunk)` による無限ループリクエストの確実な中断と常駐ループ継続
2. [mk/test_runtime.mk](../../../../mk/test_runtime.mk) に `test_eval_fallback_and_fuel` を登録し、`docs/ref_r7rs_compliance.md` を更新して全品質ゲートを実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `define-record-type`, `guard`/`with-exception-handler`/`raise`/`raise-continuable`, `case-lambda`, `string-ref`/`string-length`/`utf8->string`/`string->utf8` が tree-walk `eval` フォールバックなしで Bytecode VM / Tiered JIT / CNG 上で実行されること
- [x] ASCII 文字列に対する `string-length` / `string-ref` が `O(1)` で実行され、非 ASCII UTF-8 文字列の R7RS 正当性を維持すること
- [x] `(with-fuel-limit n thunk)` により、常駐イベントループを無制限動作させつつ個別リクエストの無限ループを燃料超過で安全に隔離できること
- [x] 新規 `test_eval_fallback_and_fuel` が全実行系で PASS し、以下すべての品質ゲートを最終修正後に実行して 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr && make test_lint_sexpr`
  - `make test_r7rs_traceability`
  - `make check_scheme_no_diff`
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm build/proteus_stdlib_gc.o && make test_r7rs_jit_cng`（全 4 エンジン 923/923 PASS）
  - `make test_fast`
  - `bash .githooks/pre-commit`
