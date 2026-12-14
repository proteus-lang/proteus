---
ID: 1121
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 Step 2-3: guard / define-record-type / case-lambda / 文字列操作のインタプリタ eval フォールバック解消 ＆ ASCII O(1) 高速化 (ID: 1121)

## 1. 概要 / Summary
[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 2（Step 2-3）として、Web サーバ・TCP サーバのホットパス（`define-record-type` によるリクエスト/接続構造体、`guard`/`with-exception-handler`/`raise` による接続例外隔離、`case-lambda`、UTF-8 文字列操作）が VM / Tiered JIT / CNG で低速な tree-walk `eval` へフォールバックする問題を解消する。あわせて ASCII 文字列の `O(1)` 参照高速化および `(with-fuel-limit n thunk)` によるリクエスト単位の燃料隔離を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §2.2 / §2.3 / §5.3 / §7.3](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-33-43 3方式統合 Scheme インタプリタ設計書](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/driver/jit.scm](../../src/driver/jit.scm)
- [ ] [src/vm/bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [src/driver/compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] [src/vm/bytecode_vm.scm](../../src/vm/bytecode_vm.scm)
- [ ] [lib/core/string.scm](../../lib/core/string.scm)
- [ ] [lib/core/bytevector.scm](../../lib/core/bytevector.scm)
- [ ] `tests/r7rs/` / `tests/jit/`（フォールバック解消・fuel 隔離ベンチ/回帰テスト追加予定）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1121-eliminate-interpreter-eval-fallbacks-and-optimize-ascii-strings`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `define-record-type`, `guard`/`with-exception-handler`/`raise`, `case-lambda`, `string-ref`/`string-length`/`utf8->string`/`string->utf8` が tree-walk `eval` フォールバックなしで Bytecode VM / Tier-1 JIT / CNG 上で実行されること
- [ ] ASCII 文字列に対する `string-length` / `string-ref` が `O(1)` で実行されること
- [ ] `(with-fuel-limit n thunk)` により、常駐イベントループを無制限動作させつつ個別リクエストの無限ループを燃料超過で隔離できること
- [ ] 既存 923 R7RS テスト（全 4 インタプリタモード）および全品質ゲートを通過すること
