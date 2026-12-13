---
ID: 1084
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Tiered JIT の自由変数キャプチャ済みクロージャ昇格 ＆ ループバックエッジ OSR 実装 (ID: 1084)

## 1. 概要 / Summary
現行の Tier-1 昇格条件は「自由変数を持たないトップレベルクロージャ（`(null? (vm-closure-env val))`）の入口 `CALL` 回数」のみに限定されているため、1 回だけ呼ばれる関数内のローカル `(define ...)` や名前付き `let` ループが一切 Tier-1 昇格されず Tier-0 VM のまま実行される。

実測ベースライン（2026-12-11）:
- `sieve(1M)`（局所 `define` ループによる 100 万要素ベクタ篩）: `proteus --mode=tiered` **`427.11 ms`** vs `proteus-cng --cng-whole-module` **`39.35 ms`** / Gauche **`66.86 ms`** / Guile **`30.95 ms`**。

本 Issue では、(1) `%cng-env-ref` 機構を拡張して自由変数をキャプチャしたレキシカル環境クロージャを Tier-1 スラブへ橋渡しし、(2) `bytecode_vm.scm` の `JMP` / `TAILCALL` バックエッジにカウンタを導入してホットループの OSR（On-Stack Replacement）または包含クロージャ昇格を行うことで、`sieve(1M)` 等の局所ループ性能を約 9〜10 倍（Gauche 超え）へ引き上げる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1031: 階層型 JIT 実装](closed/1000-1499/1031-implement-tiered-jit-from-bytecode-vm-to-cng-native.md)
  - [Issue #1078: Tiered JIT 昇格カバレッジ拡大](closed/1000-1499/1078-expand-tiered-jit-promotion-coverage-for-bootstrap-compiler.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] [bytecode_vm.scm](../../src/vm/bytecode_vm.scm)
- [ ] [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit`

1. （`polish-issue` フェーズにて詳細設計を策定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 
