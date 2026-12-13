---
ID: 1005
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Lua 5.4.7 全 7 ワークロードにおける GCC 13.3 `-O2` 全面撃破 (`< 1.000x`) (ID: 1005)

## 1. 概要 / Summary

[Issue #992 (Closed 安定版)](../0500-0999/992-beat-gcc-execution-speed-on-lua-547-workloads.md) により、Lua 5.4.7 の実行速度は `all.lua` が `1.70x → 1.016x`、7 種ワークロード中 2 種（`string_pattern_pack` `0.948x`, `table_hash_array` `0.993x`）で既に GCC 13.3 `-O2` を撃破し、全テスト・3-Stage ブートストラップを完全通過する安定マイルストーンに到達した。

本 Issue では、#992 の安定版ベースライン（[BASELINE.md](../../../benchmarks/BASELINE.md) §16）および現行 `develop`（`4c7d098`）実測ベースラインからさらに踏み込み、残る 5 ワークロードを含む **全 7 種 Lua 5.4.7 ワークロードすべてで GCC 13.3 `-O2` 撃破（比率 `< 1.000x`）** を達成する。

### 現行 `develop` 実測ベースライン（1-Warmup + 7-Run 逐次中央値）と目標ギャップ

| ワークロード | `lua_gcc` (GCC 13.3 `-O2`, s) | `lua_proteus` (現行 `-O2`, s) | 現在比率 | 差分 (対 GCC) | #1005 目標 |
| :--- | ---: | ---: | :---: | ---: | :---: |
| **`string_pattern_pack`** | 0.088893 | 0.080355 | **0.904x** | -8.54 ms | 維持 (`< 1.000x`) |
| **`table_hash_array`** | 0.073788 | 0.067342 | **0.913x** | -6.45 ms | 維持 (`< 1.000x`) |
| **Official `all.lua` (`_U=true`)** | 0.413999 | 0.431848 | **1.043x** | +17.85 ms | **`< 1.000x`** |
| **`vm_arith_loop`** | 0.064576 | 0.079690 | **1.234x** | +15.11 ms | **`< 1.000x`** |
| **Heavy `big.lua` (`_soft=false`)** | 0.086569 | 0.092263 | **1.066x** | +5.69 ms | **`< 1.000x`** |
| **`fib_recursion`** | 0.071332 | 0.075797 | **1.063x** | +4.46 ms | **`< 1.000x`** |
| **`coroutine_gc_churn`** | 0.021810 | 0.024390 | **1.118x** | +2.58 ms | **`< 1.000x`** |

### アセンブリ詳細診断（`objdump -d -M intel` 実測）

1. **`luaV_execute` (`lvm.o`: `7,101` 命令 / `501` `%rsp` / `2,208` `nop`)**:
   - 全 opcode のディスパッチ末尾で `mov rdx, r12; mov eax, [r12]; add rdx, 4; mov r12, rdx; mov rbx, rax; and eax, 0x7f; jmp [rax*8+jt]` と 2 命令余分に消費している（`add r12, 4` の直接後置インクリメント融合が可能）。
   - `x86-align-hot-labels-insts` が `big-fn? (> 1000)` のみで全 post-`jmp` ラベルへ `%p2align 4` を挿入し、コールド分岐や合流ラベルまで含め **`2,208` 個の単バイト `nop`** を注入して I-Cache 局所性を阻害している。
   - `OP_SHRI` / `OP_BXOR` 等の整数高速パス＋例外ヘルパ呼出（`&local` アドレス渡し `lea rsi, [rsp+0xa0]; call ...`）を持つ CFG ダイヤモンドで、高速パスが `[rsp+0xa0]`・`[rsp+0x98]`・`[rsp]`・`[rsp+8]` を往復ロード／ストアし、さらに `jmp L_join` を踏んでいる。
   - 浮動小数点パス（`OP_ADDK` 等）で `movsd xmm0, [rsi]; movsd xmm8, xmm0` の冗長レジスタコピーや `[rbp + rcx*1 + 0]` の不要 `disp8=0` エンコーディングが残存している。
2. **呼出・復帰境界・GC ホットパス (`ldo.o`, `lgc.o`, `ltable.o`)**:
   - `luaD_poscall` (`163i`, `7 push`)、`luaD_precall` (`119i`, `6 push`)、`lua_yieldk` (`54i`, `5 push`)、`luaH_new` (`21i`, `1 push`)、`freeobj` (`158i`, `5 push`)、`luaH_setint` (`49i`, `4 push`) 等で、`call` を跨がない callee-saved レジスタの caller-saved 降格、同一値の多重 callee-saved コピー（`mov rbp, rbx` 等）、および呼び出し前高速パスの Shrink-Wrapping が未適用。
   - `lir-inl-inline-caller-fn` の単一呼出箇所 (`c-single?`) 上限が `<= 3` call に制限されており、`singlestep`（9 calls -> `luaC_step`）、`traversetable`（8 calls -> `propagatemark`）、`auxresume`（9 calls -> `luaB_coresume`）等の単一呼出 `static` 関数がインライン展開されていない。
3. **純 Scheme 高速ランタイム (`c99_fast_rt.scm`)**:
   - `malloc`（`141i, 0p`）・`free`（`31i, 0p`）・`realloc`（`58i, 0p`）で `u_flist[cls]` の RIP 相対アドレス計算＋シフト＋加算が 1 パス内で 2 度生成されており、`memcpy`（`112i, 1p`）にも 1 個の `push` が残っている。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [Issue #992 (Closed 安定版マイルストーン)](../0500-0999/992-beat-gcc-execution-speed-on-lua-547-workloads.md)
  - [BASELINE.md](../../../benchmarks/BASELINE.md) §16, §19
  - [ref_benchmarks.md](../../ref_benchmarks.md)
  - [Issue #999](../0500-0999/999-implement-in-memory-compiler-pipeline-and-batch-test-runner.md) / [Issue #1002](1002-add-scheme-mode-zero-diff-fast-gate.md)（高速検証基盤）

---

## 3. 全 16 大スペシャリストエージェント統合レビュー / Governance Review

| エージェント | 担当観点 | 指摘事項・設計合意 |
| :--- | :--- | :--- |
| **Project Manager (PM)** | 全体統括・DoD | 全 7 ワークロード `< 1.000x`（2 回独立 7-Run 中央値検証）および全品質ゲート・3-Stage ブートストラップ完走を貫徹する。 |
| **Information Security Specialist** | 安全性・CWE 防御 | コールド分岐アウトライン・末尾複製・callee-saved 降格で境界条件・スタック寿命・`setjmp` 保存則を厳守し、CWE-119/843 を防止する。 |
| **Systems Architect** | パイプライン責務分離 | LIR レベル単一呼出インライン・EBB ヒープ CSE は `133d`、x86 制御流・ポストインクリメント・Cold 複製・整列・降格は `143b`/`143c`/`144a`、ランタイムは `c99_fast_rt.scm` に分離する。 |
| **QA Specialist** | 再現性・パリティ検証 | 1-Warmup + 7-Run 逐次中央値計測に加え、171/171 `all.lua` チェックポイント、`test_emi_csmith_diff`、`test_sysv_abi_fuzz`、`test_c99_setjmp_longjmp` を必須とする。 |
| **Database / Data Infra Specialist** | I-Cache・ベンチ記録 | `x86-align-hot-labels-insts` の無差別 `nop` 注入を撤廃し I-Cache 局所性を回復するとともに、`BASELINE.md`・`ref_benchmarks.md` へ計測証跡を正確に記録する。 |
| **Network Specialist** | SysV ABI 整合 | `push`/`pop` 削減・降格・Shrink-Wrapping 時の `rsp % 16 == 8` 入口契約・`call` 前 16B 整列・8+ スタック引数を厳密検証する。 |
| **IT Specialist (IR)** | 汎用 IR パターン設計 | `luaV_execute` 等を関数名ハードコードなしで改善する汎用 CFG ダイヤモンド尾複製・アドレス計算融合を設計する。 |
| **IT Strategist** | 投資優先度 | 最大ギャップ `vm_arith_loop` (`1.234x`)、`coroutine_gc_churn` (`1.118x`)、`big.lua` (`1.066x`)、`fib_recursion` (`1.063x`)、`all.lua` (`1.043x`) へ順に集中投資する。 |
| **IT Service Manager** | ビルド・ブートストラップ | モジュラー `make -j4 proteus-cc` 高速反復と `REBUILD_MUSL=1` 再構築・`./bootstrap.sh` 固定点一致を両立する。 |
| **Embedded Systems Specialist** | IEEE-754・低レベル | XMM ロード移動融合・`movsxd` 削減で `-0.0`・`NaN`・`INT32_MIN` 符号境界を 1 bit 単位で保全する（`test_fuzz_xmm_float` 120/120）。 |
| **Systems Auditor** | 決定論・不変条件 | 関数名ハードコードゼロ、`.c` ランタイムゼロ、`'c-tu` / `c99?` 厳密ゲーティングによる `check_scheme_no_diff` 完全ゼロ差分を監査する。 |
| **UI/UX & Docs Designer** | 計測・台帳可視化 | 比較表・DoD・相対リンクを最新 Phase 3 構成へ整合させ、絶対パス参照 0 件を保証する。 |
| **Education Specialist** | 規則・契約明文化 | 各ピープホール・インライン・レジスタ降格の事前条件と安全証明コメントを明確化する。 |
| **Software Development (SWD)** | セルフホスト規約 | ローカル `set!` ゼロ、2 引数 `+`/`*`、`lint_sexpr.py` 完全適合を遵守する。 |
| **Application Specialist (APS)** | Lua 負荷検証 | `all.lua` 26 モジュール内訳（`calls.lua`, `cstack.lua`, `math.lua` 等）と 5 マイクロベンチを継続プロファイルする。 |
| **IT Specialist (PLC)** | アセンブラ・リンク整合 | 144a マルチバイト NOP（`'c-tu` 限定）・Cold 配置・ジャンプテーブル境界・3-Stage ELF 一致を保証する。 |

---

## 4. 脅威モデリングと安全性要件 / Threat Model & Safety Requirements

- **THREAT-1005-1 (Cold-Call ダイヤモンドの末尾複製・ストア削除によるメモリ破壊 / CWE-119)**:
  - 高速パスが `[rsp+off_x]` への書き込みを省略して `L_join` 以降を複製実行する際、`off_x` が複製末尾以降で生存している場合やスローパス側合流先と状態が食い違うと未初期化読み出しになる。
  - **緩和策**: `off_x` が複製される高速継続区間の出口以降で完全に死滅（後続リード前に上書きまたは `%return`/別オフセット）かつスローパス `L_cold -> L_join` 本体は一切改変しない場合のみ適用する。
- **THREAT-1005-2 (Call-Span-Aware Callee-Saved 降格・エイリアス消去による ABI 破壊 / CWE-843)**:
  - `call` を跨ぐ callee-saved レジスタの誤降格や、`push`/`pop` 削除に伴う 16B スタック整列崩れ・`[rsp+...]` 引数オフセットずれが発生するリスク。
  - **緩和策**: 保守的区間判定（最終 `call` より後、または最初の `call` より前で逆辺なし）かつ代替 caller-saved レジスタの完全空きを確認し、ペア削除または `sub rsp` 調整で 16B 整列を保持し `test_sysv_abi_fuzz`・`test_c99_e2e` で検証する。
- **THREAT-1005-3 (IEEE-754 浮動小数点・符号拡張短縮による意味論逸脱)**:
  - `movsd` 融合や `neg` 後の `movsxd` 省略が、レジスタエイリアスや `INT32_MIN` (`0x80000000`) で不正な 64-bit 値を生成するリスク。
  - **緩和策**: `xmmA` 死滅・介在メモリストアなしを確認したロード融合のみ行い、`movsxd` 省略は 32-bit 消費者または非オーバーフロー確定範囲に限定し `test_fuzz_xmm_float`・`test_emi_csmith_diff` で検証する。
- **THREAT-1005-4 (単一呼出 `static` インライン拡大による `setjmp`/`alloca`/コード肥大)**:
  - `c-single?` 閾値緩和により `setjmp`（`returns-twice`）や `alloca`、可変長引数関数が展開されるとスタック破損やビルド遅延を招く。
  - **緩和策**: 既存の `returns-twice`・`alloca`・stack-arg・`%inline-asm`・再帰除外に加え、`c-ind?` なし・`<= 12` calls・`<= 350` nonloc・`orig-len <= 2500` の予算上限を課す。
- **THREAT-1005-5 (Scheme モード混入・非決定性)**:
  - C99/x86 最適化が Scheme LIR へ混入したり、連想順・カウンタ非リセットでバイナリ非決定性を生じるリスク。
  - **緩和策**: すべて `'c-tu` / `c99?`（`(not (lir-body-scheme-lir? ...))`）に厳密ゲートし、`check_scheme_no_diff` 0 差分および `./bootstrap.sh` Stage 2 == Stage 3 完全一致を保証する。

---

## 5. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [module_header.scm](../../../src/core/module_header.scm) / [pass_manager.scm](../../../src/core/pass_manager.scm)
- [x] [sema.scm](../../../src/frontends/c99/sema.scm) / [c99_lower_mir.scm](../../../src/frontends/c99/c99_lower_mir.scm) / [c99_lower_abi.scm](../../../src/frontends/c99/c99_lower_abi.scm) / [lower_to_lir.scm](../../../src/frontends/c99/lower_to_lir.scm)
- [x] [133a_lir_window_dse.scm](../../../src/lir/133a_lir_window_dse.scm) / [133c_lir_regalloc.scm](../../../src/lir/133c_lir_regalloc.scm) / [133d_lir_c99_opt.scm](../../../src/lir/133d_lir_c99_opt.scm) / [133_lir_peephole.scm](../../../src/lir/133_lir_peephole.scm)
- [x] [143_backend_x86_peephole.scm](../../../src/backends/x86_64/143_backend_x86_peephole.scm) / [143a_x86_peephole_rules.scm](../../../src/backends/x86_64/143a_x86_peephole_rules.scm) / [143b_x86_peephole_cf.scm](../../../src/backends/x86_64/143b_x86_peephole_cf.scm) / [143c_x86_peephole_reg_mem.scm](../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) / [144a_x86_assembler.scm](../../../src/backends/x86_64/144a_x86_assembler.scm)
- [x] [c99_fast_rt.scm](../../../src/runtime/c99_fast_rt.scm)
- [x] [BASELINE.md](../../../benchmarks/BASELINE.md) / [ref_benchmarks.md](../../ref_benchmarks.md) / [proteus-boot](../../../bin/proteus-boot)

---

## 6. 実装方針 / Implementation Plan

Target Branch: `feat/1005-beat-gcc-o2-across-all-lua-547-workloads`

1. **Workstream A: `luaV_execute` ディスパッチ・Cold-Call 分岐・I-Cache 整列最適化 (`vm_arith_loop` `1.234x -> < 0.95x` & 全種目底上げ)**
   - **A1 (Post-Increment Load Coalescing, `143b_x86_peephole_cf.scm`)**: `x86-coalesce-postinc-and-lea-insts` にて `mov rTmp, rBase; <load dst, [rBase]>; add/sub/inc/dec rTmp, imm; mov rBase, rTmp`（`rTmp`/フラグ死滅時）を `<load dst, [rBase]>; add/sub/inc/dec rBase, imm` へ融合し、全 opcode ディスパッチの 2 命令/反復オーバーヘッドを削減する。
   - **A2 (Selective Hot-Label Alignment & Multi-Byte NOPs, `143c_x86_peephole_reg_mem.scm`, `144a_x86_assembler.scm`)**: `x86-align-hot-labels-insts` の無差別 `big-fn?` 全ラベル整列を廃止し、ループバック辺先・ジャンプテーブル case 先に限定（`luaV_execute` の `2,208` `nop` を大幅削減）。`'c-tu` 限定でマルチバイト NOP を検討する。
   - **A3 (Cold-Call Outlining / Fast-Path Tail-Duplication & XMM/LEA 最適化, `143b`, `143c`)**:
     - `jcc L_cold` が呼出含む単独前駆ブロックへ分岐し高速側が `jmp L_join` するパターンで、`L_cold` を関数末尾へ隔離し高速側をフォールスルー化。
     - `&local` スロットストア後に `L_join` へ飛ぶ短小ダイヤモンド（`OP_SHRI`/`OP_BXOR` 型）に対し、高速継続を尾複製＋不要 `[rsp+off]` ストア除去してホットパス上の `[rsp]` 往復を根絶。
     - `x86-forward-rsp-spills-insts` の単一分岐越え重複ロード削除、`movsd xmmA, [mem]; movsd xmmB, xmmA` 融合、`lea rDst, [rIdx + rbp*1]` による `disp8=0` 排除を実施する。
2. **Workstream B: 呼出／復帰プロローグ削減・Callee-Saved 降格・EBB Heap CSE (`fib_recursion` `1.063x -> < 0.96x`, `all.lua` `1.043x -> < 0.98x`)**
   - **B1 (Call-Span-Aware Callee-Saved Demotion, `143c_x86_peephole_reg_mem.scm`)**: `call` を跨がない（最終 `call` 後または最初 `call` 前の）callee-saved レジスタを空き caller-saved へ降格し、`push`/`pop` を削減（`luaH_new` `1p->0p`, `lua_yieldk` `5p->0-1p`, `freeobj`, `luaH_setint`, `luaB_coresume`）。
   - **B2 (Callee-Saved エイリアス削除 ＆ Fast-Region Shrink-Wrap, `143c`, `143`)**: `mov cs2, cs1` の不変エイリアスを `cs1` へ統合して重複 `push`（`luaD_precall`/`luaD_poscall`）を排除し、`luaD_poscall` の高速パス無プッシュ化を推進する。
   - **B3 (EBB Heap CSE ＆ Dead Copy DCE 拡充, `133d_lir_c99_opt.scm`, `143c`)**: sub-64-bit ヒープロード／重複ストア除去と死滅 `xor`/`mov` 除去を強化する。
3. **Workstream C: 純 Scheme 高速ランタイム・単一呼出 `static` インライン拡大・`musl` 再構築 (`coroutine_gc_churn` `1.118x -> < 0.95x`, `big.lua` `1.066x -> < 0.98x`)**
   - **C1 (`c99_fast_rt.scm` ホットパス圧縮)**: `malloc`/`free`/`realloc` 内で `&u_flist[cls]` をローカルポインタ変数に 1 回キャッシュ、単一スレッド判定の統合、`memcpy` の 0-push 化を実施する。`143c` にて `lea rA, [rip+sym]; ... [rA + rIdx*8]` 融合とグローバル `cmp byte/dword [rA+disp], 0` 融合を追加する。
   - **C2 (Single-Site `static` Inliner 緩和, `133d_lir_c99_opt.scm`)**: `c-single?` 上限を `(not c-ind?) (<= c-cc 12) (<= c-nl 350) (<= orig-len 2500)` へ拡大し `singlestep`・`traversetable`・`auxresume` を直接展開する。
   - **C3 (`musl` 再ビルド ＆ 残余モジュールプロファイル)**: `REBUILD_MUSL=1` で `math`/`setjmp` 経路へ最新最適化を反映し、全 7 種目が 2 回連続独立 7-Run 中央値で `< 1.000x` になるまでプロファイル駆動で仕上げる。
4. **不変原則（厳守）**:
   - 関数名ハードコードゼロ（`src/lir/`・`src/backends/`・`src/frontends/c99/` で一切禁止）
   - `src/runtime/` 内 `.c` ファイル 0 件（純 Scheme 実装維持）
   - 全 C99/LIR/Backend 最適化を `'c-tu` / `c99?` へ厳密ゲーティングし Scheme モード無影響を保証（`make check_scheme_no_diff` PASS）

---

## 7. 完了条件 / Success Criteria (DoD)

- [x] 2 回連続の独立した 1-Warmup + 7-Run 逐次中央値計測において、`string_pattern_pack`, `table_hash_array`, `all.lua`, `vm_arith_loop`, `big.lua`, `fib_recursion`, `coroutine_gc_churn` の **全 7 種目すべてで `< 1.000x`（GCC 13.3 `-O2` 全面撃破）** および 100% パリティ／チェックサム一致を達成すること（Run #1 & Run #2 ともに `ALL_WIN: True`）。
- [x] 修正後に `make test` を実施し、終了コード 0・エラー 0 件で完走すること（Phase 1〜7 全スイート＋3-Stage モジュラー固定点検証 PASS, `18m33s`）。
- [x] `tests/c99/test_compile_musl.sh`、`REBUILD_LUA=1 bash tests/c99/test_lua_selfhost_e2e.sh`（11/11 smoke・171/171 checkpoints 一致・`big.lua`・5 種チェックサム一致）、`test_c99_e2e`、`test_sysv_abi_fuzz` (48/48)、`test_c99_setjmp_longjmp` (24/24) が 100% PASS すること。
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`（Scheme 差分 0 行・393 ファイル整合・23/23 lint テスト）、および `bash .githooks/pre-commit` が 100% PASS すること。
- [x] `./bootstrap.sh`（3-Stage セルフホスティング固定点検証：`stage2-modular == stage3-modular` SHA-256 `0ba19aa71d7f56a97aa50c2387a843e053d7701dd1e417c217e2c04b3f8a0f47` ビット完全一致）および `make -j4 jit cng vm proteus-cc` が 100% PASS すること。
- [x] [BASELINE.md](../../../benchmarks/BASELINE.md) (§19) および [ref_benchmarks.md](../../ref_benchmarks.md) (§2.3 (A2)) を最新実測値で更新し、絶対パスリンク 0 件を確認すること。

---

## 8. 完了結果・検証サマリー / Verified Final Results (2026-12-15)

### (1) 2 回連続独立 `bench7.py 7` 逐次中央値計測（1-Warmup + 7-Run）

| ワークロード | Run #1 (`GCC` / `Proteus`, 比, 差分) | Run #2 (`GCC` / `Proteus`, 比, 差分) | チェックサム・判定 |
| :--- | :---: | :---: | :--- |
| **`string_pattern_pack`** | 0.083803 s / **0.076489 s** (**0.913x**, -7.31 ms) | 0.088985 s / **0.078667 s** (**0.884x**, -10.32 ms) | `16250125000` — **WIN (2/2)** |
| **`table_hash_array`** | 0.067215 s / **0.060798 s** (**0.905x**, -6.42 ms) | 0.068115 s / **0.063787 s** (**0.936x**, -4.33 ms) | `67500300000` — **WIN (2/2)** |
| **Official `all.lua` (`_U=true`, 26 modules)** | 0.427588 s / **0.420779 s** (**0.984x**, -6.81 ms) | 0.438083 s / **0.428140 s** (**0.977x**, -9.94 ms) | `final OK !!!` / 171/171 — **WIN (2/2)** |
| **`vm_arith_loop`** | 0.068775 s / **0.064602 s** (**0.939x**, -4.17 ms) | 0.068994 s / **0.067818 s** (**0.983x**, -1.18 ms) | `37491572188592:625001.50` — **WIN (2/2)** |
| **Heavy `big.lua` (`_soft=false`)** | 0.086286 s / **0.084133 s** (**0.975x**, -2.15 ms) | 0.089246 s / **0.085592 s** (**0.959x**, -3.65 ms) | `BIG_OK` — **WIN (2/2)** |
| **`fib_recursion`** | 0.068713 s / **0.066735 s** (**0.971x**, -1.98 ms) | 0.072241 s / **0.069566 s** (**0.963x**, -2.67 ms) | `1346269` — **WIN (2/2)** |
| **`coroutine_gc_churn`** | 0.021522 s / **0.020368 s** (**0.946x**, -1.15 ms) | 0.022723 s / **0.021770 s** (**0.958x**, -0.95 ms) | `40000600000` — **WIN (2/2)** |

### (2) 主な実装改善ポイント（すべて `'c-tu` 限定・関数名ハードコードなし）

1. **純 Scheme 高速ランタイム (`src/runtime/c99_fast_rt.scm`)**:
   - `u_lcache` 単一ブロック上限を `20 MB` へ引き上げ、`u_malloc_small` にて新規 `__mmap` 前に既存ページ障害済み `u_lcache` ブロックを再利用し、`cstack.lua` / `all.lua` のマイナーページフォールトを削減。
   - `realloc(NULL, n)` 内に `u_arena_cur` バンプ確保ファストパス（0-push リーフ）を直接展開。
2. **x86-64 コールド分岐アウトライン・CFG 整理・`rsp` ストアシンク (`143b` / `143c` / `143`)**:
   - `c99_lower_abi.scm` 経由のゼロスタック引数呼出追跡 (`x86-c99-call-zero-stack?`) と `setjmp` ガードを含む `x86-sink-cold-rsp-stores-insts` でホットパスの `[rsp]` ストアを消去。
   - Case A (`allow-conv?` `cvtsi2sd`/`cvtsi2ss` 許可)・Case B2（ゼロフォールバック分離）・およびポストクリーンアップ段階限定の `x86-outline-cold-calls-extra-insts`（Case B3/C2a/C2b）により高速パスを直列化。
   - `x86-reg-dead-dfs` / `x86-upper32-dead-dfs` における暗黙 `rax`/`rdx` 参照（`mul`/`div`/1-op `imul`）プレフィックス判定バグを修正。
   - 移動連鎖・`movsxd`/ゼロ拡張除去、選択的ホットラベル整列、短い移動リレー融合・加算順序正規化を拡充。
3. **LIR 静的インライン拡大・EBB ヒープ CSE・並列化制約維持 (`133c` / `133d`)**:
   - `'c-tu` 限定の `c-single?` インライン枠拡大、EBB 負荷転送、`make check_scheme_no_diff` 0 行差分保証。
