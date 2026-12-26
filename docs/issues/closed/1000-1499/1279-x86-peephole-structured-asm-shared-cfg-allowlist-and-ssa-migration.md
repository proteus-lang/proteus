---
ID: 1279
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] x86-64 Peephole の %raw-asm 構造化移行・共通 CFG/Liveness 基盤・Allow-List Fail-Closed 化および LIR/SSA 集約 (ID: 1279)

## 1. 概要 / Summary
Gauche 0.9.15 Phase G5（[Issue #1244](./1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)）から CPython 3.12 Phase P3（[Issue #1259](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)）にかけて発生した致命的なサイレント誤コンパイルは、肥大化した x86-64 Peephole パス群に集中している。

### 現状の定量インベントリ（2026-12-26 時点）
| ファイル | 行数 | `%raw-asm` 出現数 | 主な責務 |
| :--- | ---: | ---: | :--- |
| [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) | 2,504 | **614** | 命令選択（上位: `mov` 94, `cmp` 35, `call` 26, `lea` 23, `add` 17, `xor` 12, `test` 9, `shl`/`ja`/`and` 各 8, `jmp` 4） |
| [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm) | 1,481 | 27 | パイプライン統合（`x86-post-peephole-insts` に約 60 段の入れ子呼び出し） |
| [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm) | 1,618 | 41 | 局所ルール・レジスタ/フラグ deadness |
| [143b_x86_peephole_cf.scm](../../../../src/backends/x86_64/143b_x86_peephole_cf.scm) | 2,099 | 37 | ジャンプスレッディング・switch ディスパッチ・`udiv` 強度低減 |
| [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) | **6,869** | **158** | スピル転送・ストア沈降・XMM 合体・copy-test-jcc 畳み込み・callee-saved 削減 |
| **合計（`143*.scm`）** | **12,067** | **263** | — |

### 過去の重大なサイレント誤コンパイル事例
- **Gauche G5 (`#1244`)**: `jmp r11` をテールコールと誤認し `va_list` 引数ストアを削除。
- **CPython P3 (`#1259`)**:
  - `x86-fold-copy-test-jcc-insts`（`143c:6047`）がフォールスルー先行辺を見落とし、`docstring ? docstring : Py_None` のフォールバックを `NULL` へ書き換え。
  - `x86-rsp-slot-dead-dfs`（`143c:2021`）が `%raw-asm` の間接ジャンプ（`jmp qword ptr [r11 + idx*8]`）を非制御フロー命令と誤認してすり抜け、`compiler_unwind_fblock` の引数スピルを `-O0` でも削除。

### 構造的根本原因
1. **命令の文字列表現（`%raw-asm`）**: 制御フロー（ジャンプテーブル・間接ジャンプ）・型付きロード/ストア・SSE/XMM 演算が `%raw-asm` 文字列のまま流れ、各パスが `string-starts-with?` 等の文字列パースに依存している。
2. **8 系統超の独自 CFG / deadness 解析**: `x86-collect-label-tails` (`143a:760`), `x86-rsp-collect-label-pred-info` (`143c:1282`), `x86-rsp-slot-dead-dfs` (`143c:2021`), `x86-reg-dead-dfs` (`143c:4551`), `x86-reg-dead-all-paths?` (`143c:4737`), `x86-upper32-dead-dfs` (`143c:4947`), `x86-asm-reg-dead-next?` (`143a:376`), `x86-udiv-reg-dead?` (`143b:1010`), `x86-xmm-dead-next?` (`143c:26`) が独自実装かつ deny-list 方式（未知命令を無害と仮定）になっている。
3. **x86 側へのデータフロー最適化過集中**: `132c_mir_ssa_opts.scm`（1,928 行）/ `133d_lir_c99_opt.scm`（2,461 行）と責務が重複している。

本 Issue では `%raw-asm` の構造化移行、単一の共通 CFG / Liveness 基盤（`143d_x86_cfg_liveness.scm`）、strict allow-list（Fail-Closed）化、LIR/MIR SSA へのデータフロー集約、および Axiom 等価性検証の拡充を段階的に遂行する。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue・設計資料:
  - [Issue #1244 (Gauche Phase G5)](./1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)
  - [Issue #1259 (CPython 3.12 Phase P3)](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1278 (proteus-cc 世代別 GC・O(1) 文字列長・大型 TU ゲート)](./1278-proteus-cc-arena-gc-o1-string-length-and-large-tu-budget.md)
    - **継続性**: `#1278` で `143a`/`143c` にゼロ割当スライス解析を導入して緊急の性能/メモリ改善を完了。本 Issue (#1279) では `%raw-asm` 文字列パース依存そのものを構造的に撤廃する。
  - [Issue #1280 (仮想 FrameIndex・単一パス Frame Finalization)](../../1280-virtual-frame-index-single-pass-finalization-and-lir-stack-verifier.md)
    - **スコープ境界**: `[rsp]` フレームスロット全体の仮想化・単一パス確定は `#1280` が担当し、本 Issue (#1279) は共通 CFG / Liveness 基盤と Fail-Closed 化を担当する。
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 実行可能意味論 ＆ 変換検証設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- ビルド・モジュール定義:
  - [mk/sources.mk](../../../../mk/sources.mk)
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
  - [module_header.scm](../../../../src/core/module_header.scm)
  - [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- バックエンド中間言語・命令選択・出力:
  - [backend_lang.scm](../../../../src/backends/common/backend_lang.scm)
  - [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
  - [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)
- x86-64 Peephole ＆ 新規共通 CFG/Liveness 基盤:
  - [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm)
  - [143b_x86_peephole_cf.scm](../../../../src/backends/x86_64/143b_x86_peephole_cf.scm)
  - [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
  - [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm)
  - 新規追加予定: `src/backends/x86_64/143d_x86_cfg_liveness.scm`
- LIR / MIR SSA 集約先:
  - [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm)
  - [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)
  - [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm)
- 形式検証・テスト:
  - [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)
  - [src/axiom/equiv/](../../../../src/axiom/equiv/)
  - [tests/backend/](../../../../tests/backend/)（新規 `test_x86_peephole_cfg_failclosed.scm`）

---

## 4. セキュリティ・脅威モデル分析 / Threat Model & Security Requirements

| 脅威 / CWE | 発生経路 | セキュリティ要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-119 / CWE-416 / CWE-476 / CWE-843**（サイレント誤コンパイルによるメモリ安全破壊） | deny-list 方式の deadness 解析が `%raw-asm` 間接ジャンプやフォールスルー辺を見落とし、必要なスピル・`va_list`・境界チェック・フォールバック値を削除 | 構造化オペコード移行の上で、厳格な allow-list（Fail-Closed）`x86-inst-semantics` を導入し、未知命令・`%raw-asm`・インラインアセンブリを read-all / write-all / `unknown-cf` として扱う |
| **CWE-400**（Peephole CFG 解析の計算量 DoS） | 大型 `switch` / 巨大関数（`Parser/parser.c`, `unicodeobject.c` 等）での線形 `assoc` や指数的 DFS による時間・メモリ膨張 | 共通 CFG を O(1) ベクタ添字・ビットマスク liveness で構築し、`x86-peephole` の反復・探索上限（budget）を超過した場合は安全に最適化を打ち切る（Fail-Closed） |
| **CWE-116 / CWE-94**（`%raw-asm` / インラインアセンブリ文字列誤解釈） | 文字列中のレジスタ名・ラベル断片・カンマ等を命令として誤パースし、制御フローやデータ依存を改変 | Peephole の解析ロジックで `%raw-asm` 文字列を一切パースしないことを構造的に保証し、不透明なインラインアセンブリは最適化障壁として隔離 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1279-x86-peephole-structured-asm-and-shared-cfg`

### WP1: `L_asm_x86` 構造化オペコード拡張 ＆ `140a`/`140d` 移行
1. **[backend_lang.scm](../../../../src/backends/common/backend_lang.scm) 拡張**:
   - 16 bit レジスタ（`ax..sp`, `r8w..r15w`）および XMM レジスタ（`xmm0..xmm15`）を追加。
   - 制御フロー・サイズ付きメモリ・SSE 命令を構造化オペコードとして追加:
     - 制御フロー: `(jmp-jt idx-reg jt-lbl pic?)`, `(jmp-ind opnd)`, `(call-ind opnd)`, `(ud2)`
     - サイズ付きメモリ・拡張: `(mov-sized width dst src)`, `(movsx dst src width)`, `(movsxd dst src)`, `(movzx-sized width dst src)`
     - SSE/XMM: `(movsd dst src)`, `(movss dst src)`, `(addsd dst src)`, `(subsd dst src)`, `(mulsd dst src)`, `(divsd dst src)`, `(ucomisd lhs rhs)`, `(cvtsi2sd dst src)`, `(cvttsd2si dst src)`
2. **[140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) 移行**:
   - ジャンプテーブル間接分岐（L639–648: no-PIE `[idx*8 + jt]`, `-fPIC` 相対 32 bit 表 + `jmp r11`, 既定 `[r11 + idx*8]`）を構造化命令へ移行。
   - 型付きロード/ストア（L1091–1197: `byte`/`word`/`dword`/`qword ptr`）および SSE/XMM 命令出力を構造化オペコードへ移行。
   - 既存の `call` / `mov` / `cmp` / `lea` / `add` / `xor` / `test` の `%raw-asm` 出力のうち、Peephole が参照する箇所を優先的に移行。
3. **[140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm) 対応**:
   - `emit-x86-asm-inst`（L413 以降）に全追加オペコードのテキスト出力および `*emit-structured-mode*`（ビルトインアセンブラ `144a` 連携）サポートを追加。
   - Scheme AOT コード生成差分ゼロ（`make check_scheme_no_diff` == 0 diff）を確認。

### WP2: 共通 CFG / Liveness 基盤 `143d_x86_cfg_liveness.scm` ＆ Allow-List Fail-Closed 化
1. **新規モジュール `src/backends/x86_64/143d_x86_cfg_liveness.scm` の構築**（[mk/sources.mk](../../../../mk/sources.mk), [module_header.scm](../../../../src/core/module_header.scm), [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) へ登録）:
   - **`x86-inst-semantics`（strict allow-list / Fail-Closed）**: 構造化オペコードごとに `(reads writes flags-read flags-written mem-read mem-write cf-kind)` を厳密定義。`%raw-asm`・未知オペコード・インラインアセンブリは既定で `read-all / write-all / mem-all / 'unknown-cf` を返す。
   - **`x86-build-cfg`**: 基本ブロック・ラベル ID をベクタ添字化し、明示的分岐辺・**暗黙のフォールスルー辺**・**ジャンプテーブル辺**（`*x86-switch-jump-tables*` 参照）・保守的 `'unknown-cf` 障壁を明示表現する。
   - **`x86-compute-liveness` / `x86-cfg-total-pred-count`**: 固定長ビットマスクによる後退 liveness 解析と、フォールスルー辺を必ず含む先行辺カウントを提供する。
2. **既存 ad-hoc 解析の置換（[143a](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm), [143b](../../../../src/backends/x86_64/143b_x86_peephole_cf.scm), [143c](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)）**:
   - `x86-rsp-slot-dead-dfs`（`143c:2021`）
   - `x86-rsp-collect-label-pred-info`（`143c:1282`）
   - `x86-fold-copy-test-jcc-insts`（`143c:6047`）
   - `x86-reg-dead-dfs` / `x86-reg-dead-all-paths?` / `x86-upper32-dead-dfs`（`143c:4551, 4737, 4947`）
   - `x86-asm-reg-dead-next?` / `x86-dead-both?`（`143a:376, 769`）
   - `x86-udiv-reg-dead?`（`143b:1010`）
   - `x86-xmm-dead-next?`（`143c:26`）
   - **重要順序**: 必ず WP1（構造化命令出力）完了後に WP2 の Fail-Closed 切替を実施し、正当な最適化が不要に無効化される性能退行を防ぐ。

### WP3: データフロー最適化の LIR / MIR SSA 集約 ＆ `143c` 縮小
1. [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) / [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) へ、重複拡張除去・コピー伝播・単純な dead slot store 除去・copy-test-jcc 等価変換を段階移管。
2. [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm) `x86-post-peephole-insts`（L1339–1408）の重複パス再実行を削減し、[143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) の行数を **25% 以上削減**（6,869 行 → 5,150 行以下）。
3. 移管前後で Lua / CPython 大型 TU のコンパイル時間・生成コードサイズ・実行性能が退行しないことを計測する。

### WP4: Fail-Closed 負例テスト ＆ Axiom / 網羅的 Peephole 等価性検証
1. **新規負例テスト `tests/backend/test_x86_peephole_cfg_failclosed.scm`**（[mk/test_compiler.mk](../../../../mk/test_compiler.mk) 登録）:
   - Gauche G5 (`#1244`) 再現: `jmp r11`（間接ジャンプ）手前の `va_list` / `[rsp]` ストアが保持されること。
   - CPython P3 (`#1259`) 再現 1: フォールスルー先行辺を持つ合流ラベルに対して `x86-fold-copy-test-jcc-insts` が誤畳み込みしないこと。
   - CPython P3 (`#1259`) 再現 2: `jmp-jt` / 間接ジャンプ手前の引数スピルが削除されないこと。
   - 未知オペコード / 不透明 `%raw-asm` / インラインアセンブリが read-all / write-all / `unknown-cf` 障壁として機能し、前後のレジスタ/メモリストア・フラグ定義を誤削除しないこと。
2. **形式等価性検証の拡充**:
   - [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm)（L1448 以降）の `register-peephole-verif-rule!` へ C99 頻出最適化ルールを追加し、[peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)（`test_peephole_exhaustive`）で検証。
   - [src/axiom/equiv/](../../../../src/axiom/equiv/) の等価性検証テスト（`test_axiom_kernel`, `test_axiom_simulation`, `test_axiom_bv_solver`, `test_axiom_security_check`）で C99 移管ルールを検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `143*.scm` の解析ロジック（CFG / liveness / deadness）から制御フロー・型付きメモリ・SSE/XMM 演算に対する `%raw-asm` 文字列パース依存が撤廃されていること
- [x] `src/backends/x86_64/143d_x86_cfg_liveness.scm` による共通 CFG / Liveness 基盤および allow-list（Fail-Closed）負例テスト（`test_x86_peephole_cfg_failclosed`：Gauche `#1244`・CPython `#1259`・未知命令/インラインアセンブリ障壁）が 100% PASS すること
- [x] [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) がデータフロー移管・重複整理により 25% 以上縮小（6,869 行 → **4,792 行 / -30.2%**）されていること
- [x] 拡充後の `test_peephole_exhaustive` および Axiom 等価性テスト群が PASS すること
- [x] C99 / Lua / Gauche / CPython 回帰および予算ゲート（`test_c99_e2e`, `test_c99_funcptr_and_switch_cfg`, `test_c99_large_tu_budget`, `test_cpython_tu_budget`, `test_lua_e2e`, `test_cpython_p3`, `test_backend_4way_diff`）が 100% PASS すること
- [x] 必須 5 品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `check_scheme_no_diff` == 0 diff, `./bootstrap.sh` 3 段階不動点 `stage2 == stage3`）がすべて PASS すること

---

## 7. 実装結果・実測検証サマリー (2026-12-26)

### 定量比較（Before → After）
| 指標 | Before (`934f985`) | After (Issue #1279) | 変化 |
| :--- | ---: | ---: | ---: |
| `143c_x86_peephole_reg_mem.scm` 行数 | 6,869 行 | **4,792 行** | **-2,077 行 (-30.2%)** |
| `143*.scm` 合計行数（新規 `143d` 979 行含む） | 12,067 行 | **10,879 行** | **-1,188 行 (-9.8%)** |
| `140a_x86_isel.scm` `%raw-asm` 出現数 | 614 | **579** | **-35** |
| `143*.scm` `%raw-asm` 出現数 | 263 | **223** | **-40 (-15.2%)** |
| `check_scheme_no_diff` | 0 diff | **0 diff** | 差分ゼロ維持 |
| `./bootstrap.sh` (`stage2-modular == stage3-modular`) | — | **BIT-FOR-BIT 一致** | SHA-256: `2cd62111f425b55405c6cd2e8a1d4c29a8b85e0aca2a7f2fe0de479026224dd7` |

### 検証結果
- 静的・自己ホスティング品質ゲート: `verify_zero_gauche`, `lint_sexpr` (683 files), `test_lint_sexpr` (27/27), `test_r7rs_traceability` (100% PASS), `verify_wasm_stubs_parity`, `check_scheme_no_diff` (0 diff vs `934f985`), `./bootstrap.sh` (`stage2==stage3` 全 14 モジュール + `proteus_kernel_stdlib` + 最終 ELF 一致、スモーク出力 `42`): **ALL PASS**
- x86 Peephole・Fail-Closed・形式検証: `test_143` (49/49), `test_x86_peephole_cfg_failclosed` (36/36), `test_peephole_exhaustive` (20/20, +7 ルール), `test_axiom_kernel` (42/42), `test_axiom_simulation` (52/52), `test_axiom_security_check` (48/48): **ALL PASS**
- C99 / Lua / CPython / クロスバックエンド: `test_c99_e2e` (14/14 + 60/60), `test_c99_funcptr_and_switch_cfg` (28/28 + `-O0`/`-O2` Oracle `vm=3499`), `test_c99_tls_le` (15/15 + 10/10), `test_c99_floating_point` (17/17), `test_sse2_xmm_abi` (48/48 + 9/9), `test_c99_pch_opt`, `test_c99_large_tu_budget` (`310 MB / 3,170 ms`, 4 並列 `1,240 MB`, CWE-400 `293 ms / 157 MB`), `test_cpython_tu_budget` (6 大型 TU: `parser.c` `451 MB/5.2s`, `unicodeobject.c` `424 MB/5.1s`, `posixmodule.c` `396 MB/3.6s`, `pylifecycle.c` `315 MB/3.0s`, `pystate.c` `349 MB/2.9s`, `ceval.c` `274 MB/2.8s`), `test_lua_e2e` (`all.lua` `final OK !!!`, `big.lua` GCC `0.1001s` vs Proteus `0.0967s`), `test_cpython_p3`, `test_backend_4way_diff` (24/24 + 負例 3/3), `test_in_memory_pipeline` (6/6 + CLI/CWE), `test_verify_regression` (73/73): **ALL PASS**
- 既存・本 Issue 外の検出事項（未変更）:
  - `tests/backend/test_builtin_as.sh:132,136`: `set -euo pipefail` 下で `readelf -r | grep -q` がマッチ後に SIGPIPE (`exit=141`) を返す既知シェル挙動（`mod_a.o` 自体は `.rela.init_array`・`.rela.proteus_globals_sec` を保持確認済み）。
  - `test_axiom_bv_solver` `3.3d fix-hint`: 本ブランチ未変更の `bv_solver.scm` / `diagnostic.scm`（最終変更 `2670f28` / `e112358`）による既存不一致。
  - Stage 0a Self-SAST 監査出力（audit-only）: `143d_x86_cfg_liveness.scm` のローカル `set!` に対する `SAST-SELFHOST-005` 通知（`./bootstrap.sh` での 3 段階コンパイル・不動点一致には影響なし、将来のクリーンアップ候補）。

---

## 7. リスクと緩和策 / Risks & Mitigations
- **Fail-Closed 厳格化による最適化機会喪失・性能退行**: WP1 で構造化オペコードを先行移行してから WP2 で Fail-Closed 切替を行い、`test_c99_large_tu_budget` / `test_cpython_tu_budget` / Lua ベンチで退行がないことを確認する。
- **`*emit-structured-mode*` / ビルトイン x86 アセンブラとの不整合**: `140d_x86_emit.scm` でテキスト出力と構造化モードの両経路を同時実装し、`test_builtin_as` / `test_in_memory_pipeline` でバイト完全一致を検証する。
- **Scheme AOT コード生成の意図しない差分**: C99 最適化ルール追加・構造化移行は `make check_scheme_no_diff` == 0 diff を各 WP 終了時に確認する。
- **自己ホスティング制約違反**: 新規 `143d_x86_cfg_liveness.scm` を含む全ファイルは `lint_sexpr` 制約（2 引数 `+`/`*`、first-class `car`/`cdr` 回避等）に準拠させる。
