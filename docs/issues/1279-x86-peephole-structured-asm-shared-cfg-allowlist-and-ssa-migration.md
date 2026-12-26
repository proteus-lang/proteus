---
ID: 1279
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] x86-64 Peephole の %raw-asm 構造化移行・共通 CFG/Liveness 基盤・Allow-List Fail-Closed 化および LIR/SSA 集約 (ID: 1279)

## 1. 概要 / Summary
Gauche 0.9.15 Phase G5（`#1244`）から CPython 3.12 Phase P3（`#1259`）にかけて発生した致命的なサイレント誤コンパイルの大半は、6,856 行に肥大化した [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) を中心とする x86-64 Peephole 最適化パスに集中した。
- **Gauche G5 (`#1244`)**: `jmp r11` をテールコールと誤認し `va_list` 引数ストアを削除。
- **CPython P3 (`#1259`)**: `x86-fold-copy-test-jcc-insts` がフォールスルー先行辺を見落とし `docstring ? docstring : Py_None` のフォールバックを `NULL` へ書き換え。また `x86-rsp-slot-dead-dfs` が `%raw-asm` の間接ジャンプ（`jmp qword ptr [r11 + rax*8]`）を非制御フロー命令と誤認してすり抜け、`compiler_unwind_fblock` の引数スピルを `-O0` でも削除。

根本原因は、命令が構造化 AST ではなく `%raw-asm` 文字列のまま流れ、各 Peephole パスが独自に文字列パースと ad-hoc な CFG / deadness 解析（deny-list 方式）を再実装している点にある。本 Issue では `%raw-asm` の構造化移行、共通 CFG/Liveness 基盤の導入、allow-list（Fail-Closed）化、データフロー最適化の LIR/SSA 集約、および Axiom 等価性検証の適用を進める。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1244 (Gauche Phase G5)](./closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)
  - [Issue #1259 (CPython 3.12 Phase P3)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [backend_lang.scm](../../src/backends/common/backend_lang.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
- [ ] [143a_x86_peephole_rules.scm](../../src/backends/x86_64/143a_x86_peephole_rules.scm)
- [ ] [143b_x86_peephole_cf.scm](../../src/backends/x86_64/143b_x86_peephole_cf.scm)
- [ ] [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
- [ ] [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm)
- [ ] [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [src/axiom/equiv/](../../src/axiom/equiv/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1279-x86-peephole-structured-asm-and-shared-cfg`

> （`polish-issue` フェーズで詳細化予定）

1. 間接ジャンプ（`jmp [r11 + rax*8]`）・32 bit メモリストア・SSE/XMM 演算などの `%raw-asm` 出力を構造化 `L_asm_x86` オペコードへ段階的に移行し、`string-starts-with?` ベースの命令解析を排除する。
2. 明示的なフォールスルー辺とジャンプテーブル辺を持つ単一の共通 CFG / Liveness 解析基盤を構築し、各 Peephole パスの独自 CFG / deadness DFS を置換する。
3. 未知命令・インラインアセンブリを保守的（read-all / write-all / unknown-cf）に扱う allow-list（Fail-Closed）方式へ全面転換する。
4. x86 側の局所データフロー最適化（スピル転送・ストア沈降・コピー伝播等）を LIR / MIR SSA 側へ段階移管し、`143c` の規模・責務を縮小するとともに、Axiom 等価性検証（`src/axiom/equiv/`）を C99 最適化ルールへ適用する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Peephole の解析対象命令から制御フロー・メモリ演算の `%raw-asm` 文字列パース依存が撤廃されること
- [ ] 共通 CFG/Liveness 基盤と allow-list（Fail-Closed）検証テスト（未知命令・フォールスルー・ジャンプテーブル負例を含む）が PASS すること
- [ ] Lua / Gauche / CPython 性能・回帰および必須品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
