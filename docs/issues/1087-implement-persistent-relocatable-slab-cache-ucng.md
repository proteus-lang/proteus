---
ID: 1087
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] bin/proteus-cng のディスク永続化リロケータブル・スラブキャッシュ（.ucng）実装 (ID: 1087)

## 1. 概要 / Summary
`bin/proteus-cng --cng-whole-module` は生成コードの実行性能が AOT 並みである一方、単発の大規模スクリプト実行では毎回フルコンパイルが走るためコンパイル時間とメモリ消費が大きくなる。

実測ベースライン（2026-12-11）:
- Suite 2（`compiler_r7rs_expanded.scm` 3.2 MB 読込 → `compiler_driver_in.scm` コンパイル）単発実行: **`57.19 s`**、Peak RSS **`2,351.7 MB`**。
- 比較参考: Guile 3.0.9 は `.go` ディスクキャッシュにより `loop(10M)` で `--no-auto-compile` (`1,333.31 ms`) → warm cache (`55.54 ms`) と **24 倍高速化**。

ソース内容の SHA-256 ハッシュおよびコンパイラ ABI バージョンをキーとして、リロケータブルな W^X ネイティブスラブ＋シンボルパッチテーブルをディスクへ永続化する `.ucng` キャッシュ（既存の `.ubc` 検証付きロード機構と同等の CWE-502/CWE-829 フェイルクローズ検証を具備）を実装し、2 回目以降の大規模スクリプト実行を **`~0.7–1.0 s`**（Gauche `9.12 s` の約 10 倍高速）へ短縮する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1077: `bin/proteus-cng` Whole-Module ＆ バッチブートストラップ](closed/1000-1499/1077-implement-whole-module-cng-batch-bootstrap-to-beat-gauche.md)
  - [Issue #1079: `bin/proteus-vm` 最適化と `.ubc` キャッシュ](closed/1000-1499/1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] [cli_common.scm](../../src/driver/cli_common.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1087-implement-persistent-relocatable-slab-cache-ucng`

1. （`polish-issue` フェーズにて詳細設計を策定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 
