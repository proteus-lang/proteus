---
ID: 1088
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] proteus-cng / Tier-1 JIT 向け軽量ベースライン・コンパイル経路（Fast-Compile Tier）導入 (ID: 1088)

## 1. 概要 / Summary
現在、`proteus-cng` および Tier-1 JIT のネイティブスラブ生成は AOT コンパイラ向けの重量最適化パス（CP0 定数畳み込み、SSA 構築・最適化、フルレジスタ割付等）を経由しているため、コールドコンパイル時の所要時間（`compiler_r7rs_expanded.scm` で `~55 s`）およびピークメモリ使用量（`2.35 GB`）が大きくなっている。

重い最適化パスを省略し、線形スキャンまたは簡易レジスタ割付で 1 パス機械語生成を行う軽量ベースライン・コンパイル経路（Fast-Compile Tier: `VM → Fast CNG → Opt CNG`）を導入することで、初回ネイティブコンパイル速度とメモリフットプリントを 5〜10 倍改善し、極めてホットな関数のみ従来のフル最適化パイプライン（Tier-2）へ昇格させる 3 層構成を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1077: `bin/proteus-cng` Whole-Module ＆ バッチブートストラップ](closed/1000-1499/1077-implement-whole-module-cng-batch-bootstrap-to-beat-gauche.md)
  - [Issue #1078: Tiered JIT 昇格カバレッジ拡大](closed/1000-1499/1078-expand-tiered-jit-promotion-coverage-for-bootstrap-compiler.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit`

1. （`polish-issue` フェーズにて詳細設計を策定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 
