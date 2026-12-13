---
ID: 1086
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] bin/proteus-vm のループ不変状態レジスタ昇格・アキュムレータ（VAL0）導入 ＆ スーパー命令拡充 (ID: 1086)

## 1. 概要 / Summary
`bin/proteus-vm` の `vm-execute-proto-with-env` メインループでは、`consts`・`gcache` が毎命令 `vstate` 経由で二重間接参照されている点、`LREF0`/`LSET0` ごとに `(>= loc-base 0)` 分岐が発生する点、および純スタックマシン方式による `stack` ベクタへの境界チェック付き読み書き回数の多さが Tier-0 VM スループットを制約している（Suite 2: `16.57 s` vs Gauche `9.12 s`）。

ループ不変な `consts`/`gcache` のループ引数昇格、スタックフレームと環境フレームの局所変数参照命令の分離、レジスタ常駐アキュムレータ（`VAL0`）の導入、およびコンパイラ頻出パターンのスーパー命令（`LREF0_CAR`, `LREF0_CDR`, `LREF0_NULLP_JMPF`, `LREF0_PAIRP_JMPF`, `LREF0_EQ_CONST_JMPF`, `LREF0_ADD_IMM_LSET0` 等）＋ベリファイア検証済みアンチェック参照を実装し、VM 単体スループットの 2〜3 倍向上を目指す。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1030: VM 呼び出しフレームのゼロアロケーション化](closed/1000-1499/1030-zero-alloc-call-frames-for-proteus-vm-bytecode-interpreter.md)
  - [Issue #1079: `bin/proteus-vm` 命令ディスパッチ・スーパー命令・`.ubc` 最適化](closed/1000-1499/1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [bytecode_vm.scm](../../src/vm/bytecode_vm.scm)
- [ ] [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [bytecode_isa.scm](../../src/vm/bytecode_isa.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1086-optimize-proteus-vm-loop-registers-accumulator-and-superinstructions`

1. （`polish-issue` フェーズにて詳細設計を策定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 
