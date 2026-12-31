---
ID: 1433
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Speed Up Builtin x86-64 Assembler (`--as`), Static Linker (`--ld`), and Direct `--emit-obj` (ID: 1433)

## 1. 概要 / Summary
Issue #1414 で既定化した内蔵 `--as` / `--ld` は GNU binutils 比で大幅な速度差があり、全モジュールビルドにおける固定オーバーヘッドとなっている。また直接 `--emit-obj` も `.s` 出力 + `--as` とほぼ同等の時間にとどまっている。

### 実測ベースライン
- **内蔵 `--as` vs GNU `as`（15 モジュール合計）**:
  - 内蔵 `--as`: **42.67s**
  - GNU `as`: **5.17s**（**8.25 倍**の速度差）
  - 最大単体: `backend_multi_tools` で内蔵 `7.98s` vs GNU `0.83s`（Asm 15.4 MB）、`compiler_base_runtime` で内蔵 `5.76s` vs GNU `0.38s`（Asm 6.4 MB）。
- **内蔵 `--ld` vs GNU `ld`（15 `.o` 静的リンク）**:
  - 内蔵 `--ld`: **2.06s**
  - GNU `ld`: **0.11s**（**18.7 倍**の速度差）
- **直接 `--emit-obj` の現状**:
  - `backend_x86_elf`: 直接 `--emit-obj` **11.02s** vs `.s` + `--as` **11.49s**（差分わずか 0.47s）。

### 目標値
- 内蔵 `--as`（15 モジュール合計）: **42.67s → <10s**
- 内蔵 `--ld`（15 `.o` 静的リンク）: **2.06s → <0.5s**
- `.s` 文字列化・再パースを回避する直接 `--emit-obj` の実効高速化

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [src/backends/x86_64/144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
  - [src/backends/x86_64/144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)
  - [src/backends/common/elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
  - [mk/bootstrap.mk](../../mk/bootstrap.mk)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/backends/x86_64/144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [src/backends/x86_64/144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)
- [ ] [src/backends/common/elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] [mk/bootstrap.mk](../../mk/bootstrap.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1433-perf-speedup-builtin-as-ld-emit-obj`

1. `polish-issue` フェーズにて、`144a_x86_assembler.scm` のレクサ/パーサ・シンボル検索・バイト列エンコードのホットスポット（再帰走査・文字列生成・線形探索）をプロファイルする。
2. `elf64_builder.scm` でのセクションマージ・シンボル解決・リロケーション適用のアルゴリズム改善（ハッシュ表化・バッファ事前確保）および `--emit-obj` の `.s` 中間経由解消方針を策定する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 15 モジュール合計で内蔵 `--as` が `<10s`、15 `.o` 静的リンクで内蔵 `--ld` が `<0.5s` を達成する。
- [ ] `test_builtin_as`、`test_elf_static_linker`、`test_pure_bootstrap`、3 段階 `./bootstrap.sh`（`stage2 == stage3`・`BOOTSTRAP_HOST_TOOLS=0`）、および `pre-commit` が 100% PASS する。
