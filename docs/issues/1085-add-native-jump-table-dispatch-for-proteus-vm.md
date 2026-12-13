---
ID: 1085
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] bin/proteus-vm 命令ディスパッチのネイティブ・ジャンプテーブル化（x86-64 バックエンド連携） (ID: 1085)

## 1. 概要 / Summary
`bin/proteus-vm` は起動速度で全比較処理系中最速（`1.44–1.48 ms` vs Gauche `13.55 ms`）である一方、純バイトコード実行スループットは Gauche VM 比でタイトループ約 5.5 倍・実コンパイラ約 1.82 倍の差がある。

実測ベースライン（2026-12-11）:
- `loop(100M)`: `proteus-vm` **`11,188.91 ms`** vs Gauche **`2,045.92 ms`**。
- Suite 2（`compiler_driver_in.scm`）: `proteus-vm` **`16.57 s`** vs Gauche **`9.12 s`**。

`bytecode_vm.scm` の `vm-execute-proto-with-env` メインループでは全オペコードのディスパッチに 5〜6 段の二分木分岐（`(if (< op 32) (if (< op 16) ...))`）を使用しており、毎命令の分岐命令数および分岐予測ミスがボトルネックとなっている。x86-64 バックエンドに密な整数ジャンプテーブル（`%jump-table` / 密 `case` 降格）を追加し、VM ディスパッチを 1 命令間接ジャンプ（または Threaded Code）へ置き換える。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1079: `bin/proteus-vm` 命令ディスパッチ・スーパー命令・`.ubc` 最適化](closed/1000-1499/1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [bytecode_vm.scm](../../src/vm/bytecode_vm.scm)
- [ ] [bytecode_isa.scm](../../src/vm/bytecode_isa.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1085-add-native-jump-table-dispatch-for-proteus-vm`

1. （`polish-issue` フェーズにて詳細設計を策定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 
