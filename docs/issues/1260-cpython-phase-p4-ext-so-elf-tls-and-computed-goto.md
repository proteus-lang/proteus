---
ID: 1260
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] CPython 3.12 Phase P4: 動的拡張モジュール (.so)・-fPIC ELF TLS (GOTTPOFF)・Computed Goto (&&label / goto *) 実装と性能実証 (ID: 1260)

## 1. 概要 / Summary
CPython 3.12 の完全なエコシステム互換性とインタプリタ実行性能を達成するため、Phase P3（[#1259](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)）で着地した静的コアビルドの上に以下 3 本柱を実装・実証する。

### 事前コードベース監査で確認済みの到達点（重複実装を回避）
- **Local-Exec (LE) ELF TLS は実装済み**: `_Thread_local` / `__thread` のフロントエンド解析（[parser.scm](../../src/frontends/c99/parser.scm), [sema.scm](../../src/frontends/c99/sema.scm)）、`'tdata`/`'tbss` 降下（[lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)）、`.tdata`/`.tbss`（`SHF_TLS`, `STT_TLS`）出力（[140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)）、`R_X86_64_TPOFF32`（`23`）再配置（[144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm), [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)）、および [test_c99_tls_le.sh](../../tests/c99/test_c99_tls_le.sh) は稼働済み。
- **残存ギャップ①（`-fPIC` ELF TLS）**: [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（L1825–1826）が `-fPIC` 時に `C99-TLS-001` で未対応エラーを返している。Initial-Exec (`R_X86_64_GOTTPOFF` = `22`) の命令生成・アセンブラエンコード・`SHT_RELA` 再配置（`local static _Thread_local` も `STT_TLS` シンボル経由で `GOTTPOFF` 出力）を追加する。
- **残存ギャップ②（Computed Goto `&&label` / `goto *expr` ＆ 静的ラベルテーブル）**: CPython 3.12 の `Python/ceval.c:663` (`#include "opcode_targets.h"`) は関数内 `static void *opcode_targets[256] = { &&TARGET_CACHE, ... };` と `goto *opcode_targets[opcode]` を使用する。単なるローカル変数 `void *p = &&L; goto *p;` だけでなく、**関数ローカル `static` 配列初期化子内の `&&label`（`.data`/`.data.rel.ro` の `R_X86_64_64` 再配置＝0 `TEXTREL`）** および **256-way ディスパッチ時の SSA/CFG 爆発防止（`#1278` の `ceval.c` RSS/時間予算維持）** を含めて完遂する。なお [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)（L1215–1221）はすでに `jmp reg`（`FF /4`）および `jmp mem64` をエンコード可能であることを確認済み。
- **残存ギャップ③（動的拡張 `.so` ＆ 性能実証）**: 既存 `-fPIC`/`-shared` 基盤（[#1244](./closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)）と上記 2 機能を結合し、`--with-computed-gotos` 有効 CPython 3.12 ビルド・主要動的拡張 `*.cpython-*.so`（0 `TEXTREL`）のビルド＆`import`・`python_proteus` vs `python_gcc` 性能ベースラインを記録する。

### セキュリティ脅威分析 ＆ 緩和策
- **CWE-94 / CWE-704（不正間接分岐・未定義/他関数ラベル参照）**: `&&label` の関数外使用および未定義ラベル参照を [sema.scm](../../src/frontends/c99/sema.scm) で `C99-SEMA-012` Fail-Closed 拒否。`<lir-vm>`（[lir_interpreter.scm](../../src/vm/lir_interpreter.scm)）の `%indirect-br` は明示許可されたアドレス取得済みラベル集合外へのジャンプを即座にトラップ拒否する。
- **CWE-400（256-way Computed Goto による SSA/CFG 二乗爆発）**: `Python/ceval.c` の ~200 個の `goto *` × ~200 個の `TARGET_*` ラベル（最大 ~40,000 辺）で Braun SSA / Dominance / Peephole が二乗時間・RSS 超過しないよう、多方向 `%indirect-br` 関数では SSA 昇格・臨界辺分割を安全バイパス／単一ハブ縮約し、`test_cpython_tu_budget`（`ceval.c < 1.5 GiB / 4.0s`）を厳守する。
- **0 `TEXTREL` 契約（W^X 保護）**: `-fPIC` での `&&label` 静的配列（`opcode_targets[256]`）は `.rodata` ではなく書き込み可能 `.data`（または `.data.rel.ro`）へ配置し、`readelf -d *.so | grep TEXTREL` が完全 0 件であることを強制検証する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-11 多言語フロントエンド設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1244 (Gauche Phase G5: `-fPIC`/`GOTPCREL`/`-shared` 基盤)](./closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)
  - [Issue #1259 (Phase P3: コア `libpython` ＆ `python` 実行ファイルビルドと基本回帰実証)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
- 後続 Issue:
  - [Issue #1321 (CPython 3.12 公式 Lib/test Tier 1)](./1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md)
  - [Issue #1322 (CPython 3.12 公式 regrtest Tier 2: 全 406 スイート)](./1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [c_lang.scm](../../src/frontends/c99/c_lang.scm)（`c-label-addr`, `c-computed-goto` AST ノード追加）
- [ ] [parser.scm](../../src/frontends/c99/parser.scm)（単項 `&&ident`・`goto *expr;` パース）
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)（ラベル解決・`void*` 型付け・関数ローカル `static` 初期化子内の `&&label` 許可・関数別 `addr-taken-labels` 記録・`C99-SEMA-012` 負例検証）
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm) ＆ [c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)（`%blockaddr` / `%indirect-br` 降下、静的ラベル配列の `.data` `(reloc lbl 0)` 出力）
- [ ] [lir_lang.scm](../../src/lir/lir_lang.scm), [lir_semantics.scm](../../src/lir/lir_semantics.scm), [lir_verifier.scm](../../src/lir/lir_verifier.scm)（`%blockaddr` / `%indirect-br` 登録・検証）
- [ ] [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm), [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm), [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm), [133c1_regalloc_liveness.scm](../../src/lir/133c1_regalloc_liveness.scm), [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)（CFG エッジ保全・アドレス取得ラベル保護・256-way SSA 爆発防止ガード）
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（`-fPIC` `%c-tls-addr` → `GOTTPOFF`、`%blockaddr` → `lea [rip + lbl]`、`%indirect-br` → `jmp reg`）
- [ ] [143b_x86_peephole_cf.scm](../../src/backends/x86_64/143b_x86_peephole_cf.scm) ＆ [143d_x86_cfg_liveness.scm](../../src/backends/x86_64/143d_x86_cfg_liveness.scm)（`jmp reg` 終端認識・アドレス取得ラベル保護）
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm) ＆ [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（`asm-strip-gottpoff-suffix`、`mov`/`add reg, [rip + sym@GOTTPOFF]` → `R_X86_64_GOTTPOFF (22)`、静的データ内ローカル `.L*` ラベルの `.text + off` `R_X86_64_64` 解決）
- [ ] [160b_c_isel.scm](../../src/backends/c/160b_c_isel.scm) ＆ [lir_interpreter.scm](../../src/vm/lir_interpreter.scm)（`%blockaddr` / `%indirect-br` の Portable C ＆ `<lir-vm>` 同期）
- [ ] [test_c99.mk](../../mk/test_c99.mk) ＆ 新規テスト（`tests/c99/test_c99_tls_pic.sh`, `tests/c99/test_c99_computed_goto.sh`, `tests/c99/test_cpython_p4_ext_and_bench.sh`）
- [ ] [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md)（Phase P4 性能ベースライン記録）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1260-cpython-phase-p4-ext-so-elf-tls-computed-goto`

### Step 1: `-fPIC` ELF TLS Initial-Exec (`R_X86_64_GOTTPOFF`, Type 22)
1. [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（L1820–1832）の `%c-tls-addr` で `(car *x86-fpic*)` が真のとき `C99-TLS-001` エラーを外し、Initial-Exec シーケンスを出力する（`mov r64, fs:0; add r64, qword ptr [rip + sym@GOTTPOFF]`、メモリ宛先時は `rax` 経由で書戻し）。
2. [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm) に以下を追加する：
   - L1035 付近：`asm-strip-gottpoff-suffix`（`"@gottpoff"` 除去）。
   - `mov reg, [rip + sym@GOTTPOFF]`（L1611）および `add reg, [rip + sym@GOTTPOFF]` でリロケーション種別 `'gottpoff` を発行。
   - L4589–4605：`'gottpoff` はローカル定義 TLS シンボルであっても内部 `PC32` 解決をバイパスし、`SHT_RELA` の `R_X86_64_GOTTPOFF`（`22`、addend `-4`）を `STT_TLS` シンボルに対して必ず発行する。
3. [elf64_builder.scm](../../src/backends/common/elf64_builder.scm) の静的リンク経路でも `r-type = 22`（`R_X86_64_GOTTPOFF`）が入力された場合に `.got` スロットへ TPOFF 値を書き込んで解決できるよう対応する（`-fPIC` `.o` の静的リンク互換）。
4. `tests/c99/test_c99_tls_pic.sh` を新設し、`-fPIC -shared` の `.so` 内 `_Thread_local` / `static _Thread_local`（`.tdata` 初期値あり & `.tbss` ゼロ初期化）を 4 スレッド並列アクセス＋`dlopen()` ロード＋0 `TEXTREL` で検証する。

### Step 2: Computed Goto（`&&label` / `goto *expr` / 静的ラベル配列）フロントエンド〜LIR
1. [c_lang.scm](../../src/frontends/c99/c_lang.scm) に `(c-label-addr label-sym)` と `(c-computed-goto expr)` を追加。
2. [parser.scm](../../src/frontends/c99/parser.scm) で：
   - 単項式パースに `and-and`（`&&`）＋識別子 → `(c-label-addr ident)` を追加（二項論理積 `&&` と曖昧性なし）。
   - `goto` 文パースで次トークンが `*`（`star`）の場合に式をパースして `(c-computed-goto expr)` とする。
3. [sema.scm](../../src/frontends/c99/sema.scm) で：
   - `(c-label-addr lbl)` を `(ptr void)` 型付けし、関数スコープ外は `C99-SEMA-012` 拒否、関数末尾で全参照ラベルが同一関数内に定義済みか検証し、`addr-taken-labels` リストを関数ノードへ記録する。
   - 関数ローカル `static` 変数・配列（`static void *opcode_targets[256] = { &&TARGET_..., ... };`）の定数初期化子評価器で `(c-label-addr lbl)` を受理する。
4. [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm) / [c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm) で：
   - 関数ローカル `static` 初期化子内の `(c-label-addr lbl)` を、マングル済み関数ローカルラベルへの `(reloc <mangled-lbl> 0)` として `.data`（非 `.rodata`、`-fPIC` 時 0 `TEXTREL`）へ出力する。
   - 実行時 `(c-label-addr lbl)` → `(%blockaddr dst <mangled-lbl>)`、`(c-computed-goto expr)` → `(%indirect-br reg (<mangled-lbl-1> ...))` へ降下する。
   - `c99-rename-tu-local-labels` が `%blockaddr`・`%indirect-br`・`(reloc ...)` 内のローカルラベル名も一貫リネームすることを確認する。

### Step 3: LIR / SSA / Peephole / Regalloc / バックエンド / `<lir-vm>` 同期
1. [lir_lang.scm](../../src/lir/lir_lang.scm) / [lir_semantics.scm](../../src/lir/lir_semantics.scm) / [lir_verifier.scm](../../src/lir/lir_verifier.scm) に `%blockaddr` と `%indirect-br` を登録（`make test_backend_opcode_conformance` 整合維持）。
2. CFG 保全 ＆ 256-way 爆発防止：
   - [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm)・[132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)：`%indirect-br` を持つ関数（特に `addr-taken-labels` 数 × `%indirect-br` 数が多い場合）は `setjmp` 同等の安全メモリベース扱い（または単一ハブ縮約）とし、変数誤消去と `ceval.c` のコンパイル時間／RSS 爆発を確実に防ぐ。
   - [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)・[133c1_regalloc_liveness.scm](../../src/lir/133c1_regalloc_liveness.scm)・[135_lir_dce.scm](../../src/lir/135_lir_dce.scm)・[143b_x86_peephole_cf.scm](../../src/backends/x86_64/143b_x86_peephole_cf.scm)・[143d_x86_cfg_liveness.scm](../../src/backends/x86_64/143d_x86_cfg_liveness.scm)：`%indirect-br` の全候補ラベルへ後続辺を張り、アドレス取得済みラベルの削除・統合を禁止する。
3. コード生成：
   - [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)：`(%blockaddr dst lbl)` → `lea dst, [rip + lbl]`、`(%indirect-br reg lbls)` → `jmp reg`。
   - [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)：`.data` 内の `(reloc <local-text-lbl> 0)` を `.text` セクションシンボル＋関数内オフセットの `R_X86_64_64` へ解決（ローカル `.L*` シンボル未定義エラーを回避）。
   - [160b_c_isel.scm](../../src/backends/c/160b_c_isel.scm)（`-std=c99 -pedantic` 準拠ラベル ID `switch` ディスパッチ）および [lir_interpreter.scm](../../src/vm/lir_interpreter.scm)（アドレス取得ラベル ID マップ＋不正宛先 Fail-Closed トラップ）へ同期。
4. `tests/c99/test_c99_computed_goto.sh` を新設（直接 `&&L` / 静的ディスパッチテーブル 256 要素 / `-fPIC -shared` 0 `TEXTREL` / 未定義・関数外 `&&L` 負例 / `<lir-vm>` & Portable C 一致）。

### Step 4: CPython 3.12 `--with-computed-gotos`・主要動的拡張 `.so`・性能実証
1. `build/cpython312_proteus_p4` で `CC=bin/proteus-cc ./configure --with-computed-gotos --disable-test-modules --without-ensurepip` により `libpython3.12.a` + `python` + 主要動的拡張 `*.cpython-312-x86_64-linux-gnu.so`（`math`, `_struct`, `_random`, `_json`, `binascii`, `_csv`, `_bisect`, `_heapq`, `array`, `_datetime`, `unicodedata`, `_sha2`, `_md5`, `_socket` 等）をビルドする。
2. 全生成 `.so` に対し `readelf -d` で **0 `TEXTREL`** を検証し、C 拡張モジュールの `import` ＆ 演算結果を `python_gcc` と差動検証する。
3. バイトコードディスパッチ性能比較（`python_proteus` computed-goto あり vs なし vs `python_gcc`）を計測し、[CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md) に記録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `make test_c99_tls_le` および新規 `make test_c99_tls_pic`（`-fPIC -shared` 0 `TEXTREL`・4 スレッド並列・`dlopen` 含む）が 100% PASS すること
- [ ] 新規 `make test_c99_computed_goto`（`&&label` / `goto *expr` / `static void *tbl[256]` / `-fPIC` 0 `TEXTREL` / 負例 `C99-SEMA-012` / `<lir-vm>`・C99 一致）が 100% PASS すること
- [ ] CPython 3.12.12 が `--with-computed-gotos` 有効でビルド完了し、`test_cpython_tu_budget`（`Python/ceval.c` 時間・RSS 予算）を維持すること
- [ ] 主要 CPython 動的拡張 `*.cpython-*.so`（10 モジュール以上）が 0 `TEXTREL` でビルド・`import`・GCC 差動一致すること
- [ ] `python_proteus`（computed-goto 有無）vs `python_gcc` の性能ベースラインが [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md) に記録されること
- [ ] 全必須品質ゲート（`make verify_zero_gauche`・`make lint_sexpr`・`make test_lint_sexpr`・`make verify_module_headers`・`make check_scheme_no_diff`・`make test_backend_opcode_conformance`・`./bootstrap.sh` `stage2 == stage3`）がすべて PASS すること
