---
ID: 1260
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] CPython 3.12 Phase P4: 動的拡張モジュール (.so)・-fPIC ELF TLS (GOTTPOFF)・Computed Goto (&&label / goto *) 実装と性能実証 (ID: 1260)

## 1. 概要 / Summary
CPython 3.12 の完全なエコシステム互換性とインタプリタ実行性能を達成するため、Phase P3（[#1259](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)）で着地した静的コアビルドの上に以下 3 本柱を実装・実証する。

### 事前コードベース監査で確認済みの到達点（重複実装を回避）
- **Local-Exec (LE) ELF TLS は実装済み**: `_Thread_local` / `__thread` のフロントエンド解析（[parser.scm](../../../../src/frontends/c99/parser.scm), [sema.scm](../../../../src/frontends/c99/sema.scm)）、`'tdata`/`'tbss` 降下（[lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)）、`.tdata`/`.tbss`（`SHF_TLS`, `STT_TLS`）出力（[140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)）、`R_X86_64_TPOFF32`（`23`）再配置（[144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm), [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)）、および [test_c99_tls_le.sh](../../../../tests/c99/test_c99_tls_le.sh) は稼働済み。
- **残存ギャップ①（`-fPIC` ELF TLS）**: [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（L1825–1826）が `-fPIC` 時に `C99-TLS-001` で未対応エラーを返している。Initial-Exec (`R_X86_64_GOTTPOFF` = `22`) の命令生成・アセンブラエンコード・`SHT_RELA` 再配置（`local static _Thread_local` も `STT_TLS` シンボル経由で `GOTTPOFF` 出力）を追加する。
- **残存ギャップ②（Computed Goto `&&label` / `goto *expr` ＆ 静的ラベルテーブル）**: CPython 3.12 の `Python/ceval.c:663` (`#include "opcode_targets.h"`) は関数内 `static void *opcode_targets[256] = { &&TARGET_CACHE, ... };` と `goto *opcode_targets[opcode]` を使用する。単なるローカル変数 `void *p = &&L; goto *p;` だけでなく、**関数ローカル `static` 配列初期化子内の `&&label`（`.data`/`.data.rel.ro` の `R_X86_64_64` 再配置＝0 `TEXTREL`）** および **256-way ディスパッチ時の SSA/CFG 爆発防止（`#1278` の `ceval.c` RSS/時間予算維持）** を含めて完遂する。なお [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)（L1215–1221）はすでに `jmp reg`（`FF /4`）および `jmp mem64` をエンコード可能であることを確認済み。
- **残存ギャップ③（動的拡張 `.so` ＆ 性能実証）**: 既存 `-fPIC`/`-shared` 基盤（[#1244](./1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)）と上記 2 機能を結合し、`--with-computed-gotos` 有効 CPython 3.12 ビルド・主要動的拡張 `*.cpython-*.so`（0 `TEXTREL`）のビルド＆`import`・`python_proteus` vs `python_gcc` 性能ベースラインを記録する。

### セキュリティ脅威分析 ＆ 緩和策
- **CWE-94 / CWE-704（不正間接分岐・未定義/他関数ラベル参照）**: `&&label` の関数外使用および未定義ラベル参照を [sema.scm](../../../../src/frontends/c99/sema.scm) で `C99-SEMA-012` Fail-Closed 拒否。`<lir-vm>`（[lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)）の `%indirect-br` は明示許可されたアドレス取得済みラベル集合外へのジャンプを即座にトラップ拒否する。
- **CWE-400（256-way Computed Goto による SSA/CFG 二乗爆発）**: `Python/ceval.c` の ~200 個の `goto *` × ~200 個の `TARGET_*` ラベル（最大 ~40,000 辺）で Braun SSA / Dominance / Peephole が二乗時間・RSS 超過しないよう、多方向 `%indirect-br` 関数では SSA 昇格・臨界辺分割を安全バイパス／単一ハブ縮約し、`test_cpython_tu_budget`（`ceval.c < 1.5 GiB / 4.0s`）を厳守する。
- **0 `TEXTREL` 契約（W^X 保護）**: `-fPIC` での `&&label` 静的配列（`opcode_targets[256]`）は `.rodata` ではなく書き込み可能 `.data`（または `.data.rel.ro`）へ配置し、`readelf -d *.so | grep TEXTREL` が完全 0 件であることを強制検証する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../../../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-11 多言語フロントエンド設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1244 (Gauche Phase G5: `-fPIC`/`GOTPCREL`/`-shared` 基盤)](./1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)
  - [Issue #1259 (Phase P3: コア `libpython` ＆ `python` 実行ファイルビルドと基本回帰実証)](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)
- 後続 Issue:
  - [Issue #1321 (CPython 3.12 公式 Lib/test Tier 1)](../../1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md)
  - [Issue #1322 (CPython 3.12 公式 regrtest Tier 2: 全 406 スイート)](../../1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [c_lang.scm](../../../../src/frontends/c99/c_lang.scm)（`c-label-addr`, `c-computed-goto` AST ノード追加）
- [x] [c99.peg](../../../../src/peg/grammars/c99.peg) / [parser.scm](../../../../src/frontends/c99/parser.scm) / [generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm)（単項 `&&ident`・`goto *expr;` パース）
- [x] [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm)（C23/GNU `#warning` 互換追加）
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm)（ラベル解決・`void*` 型付け・関数ローカル `static` 初期化子内の `&&label` 許可・関数別 `addr-taken-labels` 記録・`C99-SEMA-012` 負例検証・ISO C99 §6.4.4.4p10 signed-`char` 文字リテラル符号拡張）
- [x] [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) / [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) / [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm)（`%blockaddr` / `%indirect-br` 降下、静的ラベル配列の `.data` `(reloc lbl 0)` 出力、Multi-TU ローカルラベル＆TLS リネーム伝播）
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm), [lir_semantics.scm](../../../../src/lir/lir_semantics.scm), [lir_verifier.scm](../../../../src/lir/lir_verifier.scm), [nanopass_meta.scm](../../../../src/core/nanopass_meta.scm)（`%blockaddr` / `%indirect-br` 登録・検証）
- [x] [132a_braun_ssa_core.scm](../../../../src/lir/132a_braun_ssa_core.scm), [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm), [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm), [132c2_mir_gvn.scm](../../../../src/lir/132c2_mir_gvn.scm), [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm), [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm), [133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm), [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm), [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm), [133d1](../../../../src/lir/133d1_c99_inliner.scm)–[133d6](../../../../src/lir/133d6_c99_entry_dedup.scm), [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（CFG エッジ保全・仮想ハブ縮約・`eq?` キャッシュ・256-way 爆発防止ガード）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm), [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm), [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm), [143b_x86_peephole_cf.scm](../../../../src/backends/x86_64/143b_x86_peephole_cf.scm), [143c1_x86_peephole_addr_cmp.scm](../../../../src/backends/x86_64/143c1_x86_peephole_addr_cmp.scm), [143c2_x86_peephole_spill_fwd.scm](../../../../src/backends/x86_64/143c2_x86_peephole_spill_fwd.scm)（`-fPIC` `GOTTPOFF`、`%blockaddr` / `%indirect-br`、アドレス取得ラベル保護、`mov-sized`/`movzx-sized`/`movsx` 宛先オペランド修正）
- [x] [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm), [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm), [data_and_stubs.scm](../../../../src/backends/common/data_and_stubs.scm)（`R_X86_64_GOTTPOFF (22)`、静的データ内 `(reloc ...)` の `.data` 強制＆`.text + off` `R_X86_64_64` 解決）
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm), [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm), [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm), [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm), [170a_wasm_stackifier.scm](../../../../src/backends/wasm/170a_wasm_stackifier.scm), [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm), [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm), [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（全 5 バックエンド＆`<lir-vm>` 同期）
- [x] [test_c99.mk](../../../../mk/test_c99.mk), [test_c99_tls_pic.sh](../../../../tests/c99/test_c99_tls_pic.sh), [test_c99_computed_goto.sh](../../../../tests/c99/test_c99_computed_goto.sh), [test_cpython_p4_ext_and_bench.sh](../../../../tests/c99/test_cpython_p4_ext_and_bench.sh)
- [x] [CS-03](../../../case_studies/CS-03-cpython_312_c11_compilation.md)（Phase P4 実績 ＆ 性能ベースライン記録）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1260-cpython-phase-p4-ext-so-elf-tls-computed-goto`

### Step 1: `-fPIC` ELF TLS Initial-Exec (`R_X86_64_GOTTPOFF`, Type 22)
1. [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) の `%c-tls-addr` で `(car *x86-fpic*)` が真のとき `C99-TLS-001` エラーを外し、Initial-Exec シーケンス（`mov r64, fs:0; add r64, qword ptr [rip + sym@GOTTPOFF]`）を出力。
2. [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) に `asm-strip-gottpoff-suffix`・`'gottpoff` エンコード・`R_X86_64_GOTTPOFF`（`22`, addend `-4`, `STT_TLS`）発行を実装（ローカル `static _Thread_local` も `STT_TLS` シンボル経由）。
3. [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) に静的リンク時の `r-type = 22` `.got` スロット TPOFF 解決を追加。
4. [test_c99_tls_pic.sh](../../../../tests/c99/test_c99_tls_pic.sh) を新設し、`-fPIC -shared` 0 `TEXTREL`・4 スレッド並列・`dlopen()`・IE→LE relaxation を検証。

### Step 2: Computed Goto（`&&label` / `goto *expr` / 静的ラベル配列）フロントエンド〜LIR
1. [c99.peg](../../../../src/peg/grammars/c99.peg) / [c_lang.scm](../../../../src/frontends/c99/c_lang.scm) / [parser.scm](../../../../src/frontends/c99/parser.scm) に `(c-label-addr label-sym)`・`(c-computed-goto expr)` を追加し [generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm) を再生成。
2. [sema.scm](../../../../src/frontends/c99/sema.scm) で `C99-SEMA-012` 負例検査・`(ptr void)` 型付け・`static` 配列初期化子内 `&&label`・`fn-addr-labels` メタデータを実装。
3. [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) / [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) / [data_and_stubs.scm](../../../../src/backends/common/data_and_stubs.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm) で `%blockaddr` / `%indirect-br`・`.data` `(reloc ...)`（0 `TEXTREL`）・Multi-TU リネーム伝播を実装。

### Step 3: LIR / SSA / Peephole / Regalloc / 全 5 バックエンド / `<lir-vm>` 同期
1. `%blockaddr` / `%indirect-br` を LIR 仕様・検証器・全 5 バックエンド（x86-64, AArch64, Portable C `-std=c99 -pedantic`, Wasm32, Scheme）・`<lir-vm>`（Fail-Closed `invalid-indirect-branch` トラップ）へ同期。
2. 仮想ハブブロック縮約＆`eq?` キャッシュを `133a`/`133`/`133c1`/`133d3`/`135`/`140a` に導入し、256-way `%indirect-br` の二乗爆発を防止。
3. [test_c99_computed_goto.sh](../../../../tests/c99/test_c99_computed_goto.sh) を新設し、7 カテゴリで GCC / Portable C / `<lir-vm>` 一致と負例 `C99-SEMA-012` を検証。

### Step 4: CPython 3.12 `--with-computed-gotos`・62/62 動的拡張 `.so`・性能実証
1. `build/cpython312_proteus_p4` で `--with-computed-gotos` 有効の `python` および **62/62 共有 C 拡張 `Modules/*.cpython-312-x86_64-linux-gnu.so`**（全 62 本 **0 `TEXTREL`**、`0 failed on import`）をビルド。
2. [test_cpython_p4_ext_and_bench.sh](../../../../tests/c99/test_cpython_p4_ext_and_bench.sh)（`make test_cpython_p4`）を構築し、40+ 拡張・4 スレッド TLS・バイトコード負荷テストで GCC P4 と 100% 差動一致および 4 バイナリ性能比較を記録。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `make test_c99_tls_le` および新規 `make test_c99_tls_pic`（`-fPIC -shared` 0 `TEXTREL`・4 スレッド並列・`dlopen` 含む）が 100% PASS すること
- [x] 新規 `make test_c99_computed_goto`（`&&label` / `goto *expr` / `static void *tbl[256]` / `-fPIC` 0 `TEXTREL` / 負例 `C99-SEMA-012` / `<lir-vm>`・C99 一致）が 100% PASS すること
- [x] CPython 3.12.12 が `--with-computed-gotos` 有効でビルド完了し、`test_cpython_tu_budget`（`Python/ceval.c` 時間・RSS 予算）を維持すること
- [x] 主要 CPython 動的拡張 `*.cpython-*.so`（10 モジュール以上）が 0 `TEXTREL` でビルド・`import`・GCC 差動一致すること
- [x] `python_proteus`（computed-goto 有無）vs `python_gcc` の性能ベースラインが [CS-03](../../../case_studies/CS-03-cpython_312_c11_compilation.md) に記録されること
- [x] 全必須品質ゲート（`make verify_zero_gauche`・`make lint_sexpr`・`make test_lint_sexpr`・`make verify_module_headers`・`make check_scheme_no_diff`・`make test_backend_opcode_conformance`・`./bootstrap.sh` `stage2 == stage3`）がすべて PASS すること

---

## 6. 完了・検証実績 / Verification Results
- `make test_c99_tls_le`: **15/15 ユニット + 10/10 E2E PASS**（`-fPIC` `R_X86_64_GOTTPOFF` 検証含む）
- `make test_c99_tls_pic`: **3/3 E2E PASS**（0 `TEXTREL`, 4 スレッド並列, `dlopen()`, IE→LE relaxation）
- `make test_c99_computed_goto`: **7/7 E2E PASS**（CPython `configure` プローブ, `opcode_targets[256]`, `-fPIC -shared` 0 `TEXTREL` + `dlopen`, `C99-SEMA-012` 3 負例, Portable C `-std=c99 -pedantic -fsanitize=undefined`, `<lir-vm>` 一致＋不正宛先トラップ, Multi-TU）
- `make test_cpython_p4`: **PASS**（`HAVE_COMPUTED_GOTOS=1` / `USE_COMPUTED_GOTOS=1`, **62/62 `.so` 0 `TEXTREL`**, 40+ 動的拡張・4 スレッド TLS・バイトコード負荷テスト GCC P4 完全一致、`proteus_p4_cgoto` 546.3ms / `proteus_p3_switch` 501.8ms / `gcc_p4_cgoto` 106.4ms / `gcc_p3_switch` 108.7ms — 5 回中央値）
- `make test_cpython_p3`: **PASS**（155/155 objs, 4/4 バッテリー GCC 完全一致）
- `make test_cpython_tu_budget`: **6/6 PASS**（`Python/ceval.c` P3: `264MB / 2884ms`, P4 computed-goto: `288MB / 3796ms` < 予算 `1536MB / 4000ms`）
- 必須品質ゲート:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers`: **PASS**（`745` ファイル、`29/29`、export エラー `0`）
  - `make test_r7rs_traceability`: **100% PASS**（`202` `.sld`、`86` `.scm`）
  - `make test_c99_generated_parser_freshness`: **PASS**
  - `make test_backend_opcode_conformance`: **PASS**（9/9 + 5/5 バックエンド + 3/3 自己テスト）
  - `make check_scheme_no_diff`: **0 diff**
  - `./bootstrap.sh`: **PASS**（`stage2 == stage3` ビット完全一致 SHA-256: `6352b07fa200664d8f8c57073041c8f9d5769929e4a58ca33b6c121fb8458007`）
  - `make -j4 jit cng vm && make test_fast && make test_verify_regression`: **100% PASS**（1097/1097 Nanopass + 73/73 統計回帰テスト）
