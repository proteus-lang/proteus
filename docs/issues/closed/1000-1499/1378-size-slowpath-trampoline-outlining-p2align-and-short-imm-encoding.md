---
ID: 1378
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] ネイティブバイナリ・コードサイズ圧縮（スローパス共有トランポリン集約・ループ限定 .p2align・32-bit 短縮即値エンコード・strip / 分割 .o/.sbi 展開） (ID: 1378)

## 1. 概要 / Summary
Proteus のセルフホストネイティブバイナリ（`bin/proteus-boot` 実測 **14,077,288 B**）および生成実行ファイルの `.text` サイズ・L1 I-Cache 密度について、実コード監査から以下の状態が確認された：

1. **スローパスの各地点インライン重複**: [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) および [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) において、算術オーバーフローや GC 割付上限超過時の退避・引数セット・ランタイム呼出しコードが各演算地点に展開され、`.text` サイズの大きな割合を占めている。
2. **不要な `.p2align` NOP パディング**: [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm):434 (`%p2align`), :813 (関数先頭 `.p2align 4`), :888 (`.L_c99_tu_init`), :892 (`.init_array` `.p2align 3`) のほか、バックエッジを持たない内部ラベルへのアラインメント挿入により不要な `nop` バイトが蓄積している。
3. **即値ロード短縮エンコードの残差（重要監査結果）**: [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm):1638-1650 は既に `0 <= imm <= 0xFFFFFFFF` を 32-bit ゼロ拡張 `B8+rd imm32`、負の 32-bit 符号拡張即値を `REX.W C7 /0 imm32` でエンコードしている（Issue #953）。一方、**`mov r64, 0` / `mov r32, 0` → `xor r32, r32`（2〜3 B 短縮）はフラグ（`OF/SF/ZF/AF/PF/CF`）を破壊するためアセンブラ単体ではなく `143` 番台 Peephole（[143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm) のフラグ非生存判定下）で行う必要**があり、また `[mem]`/シンボル即値・冗長 `movabs` の残存箇所監査が未完。
4. **明示 `--strip` フラグと分割 `.o`/`.sbi` 横展開**: [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm):157-159, 3653 は既定で `*elf64-keep-symtab* = #f`（strip 済み）であり、[driver.scm](../../../../src/driver/driver.scm):727, 1003, 2715, 2963 に `--keep-symtab` がある。出荷／監査時の意図を明確化する **`--strip` フラグ（`--keep-symtab` と排他エラー）** と、最小カーネル＋分割 `.o`/`.sbi` ライブラリリンクの残存ライブラリ横展開を実施する。

本 Issue ではこれら 4 施策を安全に統合し、L1 I-Cache 密度向上とバイナリサイズ削減を両立する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1182 (Split Std Libs into Minimal Kernel & Extra Layers)](./1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1183 (Per-Function .text Sections & --gc-sections Tree-Shaking)](./1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
  - [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
  - [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)
  - [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)
  - [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm)
  - [driver.scm](../../../../src/driver/driver.scm)
  - [c_driver.scm](../../../../src/driver/c_driver.scm)
- 連携 Issue:
  - [Issue #1301 (最適化基盤 Phase O5: 宣言的 Peephole)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
  - [Issue #1373 (単一スレッド時 Safepoint 消去 ＆ コールドアウトライン化)](../../1373-perf-single-thread-safepoint-elision-and-budget-poll.md)

---

## 3. 脅威モデルと設計制約 / Threat Model & Constraints
| 観点 / 脅威 | CWE / 制約 | 防御設計 |
| :--- | :--- | :--- |
| **`mov r, 0` → `xor r32, r32` によるフラグ破壊** | CWE-682 / 誤コンパイル | アセンブラ（`144a`）では無条件変換せず、`143` 番台 Peephole で `143d_x86_cfg_liveness.scm` によりフラグ非生存（直後が `cmp`/`test`/`jmp`/無条件 `mov` 等で `jcc`/`cmov`/`setcc`/`adc`/`sbb` 到達なし）を確認できた地点にのみ適用（Fail-Closed）。 |
| **共有スローパスの ABI・GC ルート破損** | CWE-787 / CWE-843 | トランポリン集約時も SysV AMD64 スタック 16 B アラインメント・callee-saved レジスタ保存・GC セーフポイントスタックマップ（`%direct-call` 境界）を完全維持する。 |
| **`--strip` / `--keep-symtab` 曖昧指定** | CWE-20 / 監査不整合 | `--strip` と `--keep-symtab` の同時指定を Fail-Closed エラーで拒否する。既定（strip 済み）互換性は維持し、`-g` DWARF 出力との衝突も明示検査する。 |
| **C99 出力・`0 diff`・セルフホスト不動点** | 必須ゲート | `143`/`144a` 変更が C99 / Scheme の意味論・`test_backend_4way_diff`・`./bootstrap.sh`（`stage2 == stage3`）を破壊しないことを保証。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（非 stress 時デッド `proteus_gc_stress_mode` 検査削除、`chk24`/`chk40` 共有トランポリン呼出し、冷初期化ループ `.p2align 4` 除外）
- [x] [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)（pair タグ検査 14B→12B `lea ecx, [rax - 1]; test cl, 7` 短縮、関数先頭以外の `.p2align 4` を実バックエッジ標的に限定）
- [x] [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)（共有 `proteus_alloc_slow_trampoline_chk24` / `chk40` 追加）
- [x] [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm)（`rule-x86-zero-xor` のフラグ生存判定を `x86-asm-flags-dead?` へ強化）
- [x] [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm)（`--strip` フラグ追加、`--keep-symtab` / `-g` 排他エラー、`proteus-cc` 転送）
- [x] [test_binary_code_size_compression.sh](../../../../tests/backend/test_binary_code_size_compression.sh)（新規・21/21 PASS）
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk)（`test_binary_code_size_compression` 登録）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1378-binary-code-size-compression`

1. **Step 1 — 即値ゼロ／フラグ安全性強化 ＆ pair タグ検査短縮 ([143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm) / [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm))**:
   - 全 15 モジュール監査で `mov $0x0, %reg = 0`・`movabs <= 0xFFFFFFFF = 0` を確認。
   - `rule-x86-zero-xor` のフラグ保護を単一命令確認から `(x86-asm-flags-dead? rest)`（Fail-Closed CFG 生存解析）へ強化。
   - `car`/`cdr` pair タグ検査を `mov ecx, eax; and ecx, 7; cmp ecx, 1; jne`（4 命令 / 14 B）から `lea ecx, [rax - 1]; test cl, 7; jne`（3 命令 / 12 B）へ短縮（構造化 IR `sink` およびテキスト出力双方）。
2. **Step 2 — ループヘッダ限定 `.p2align 4` ([140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm))**:
   - `x86-loop-header-label?` から冷初期化ループ（`.strlen_loop_` / `.vec_init_loop_` / `.bv_zero_loop_`）を除外。
   - `emit-x86-asm-function` で関数先頭以外の `.p2align 4` を実バックエッジ標的ラベルのみに限定（`x86-collect-backedge-labels`）。
3. **Step 3 — 共有スローパストランポリン集約 ＆ デッド stress 検査撤去 ([140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm))**:
   - リポジトリ全体で書き込みゼロの `proteus_gc_stress_mode` 検査（13 B × 84,128 箇所 = 約 1.04 MiB）を非 stress 割付パスから撤去（`(!gc stress)` / `--gc-stress` コンパイル時分岐は維持）。
   - `%alloc` の 99.6% を占める 24 B（および 40 B）割付用に `proteus_alloc_slow_trampoline_chk24` / `chk40` を共有化し、各スローパスの 17 B 境界検査・OOM 分岐をトランポリンへアウトライン化（同一 120 B GPR 保存フレーム／`[rsp + 120]` 戻り番地を維持、JIT スラブは既存 `proteus_alloc_slow_trampoline` を維持）。
4. **Step 4 — `--strip` CLI 排他制御 ([driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm))**:
   - `proteus` と `proteus-cc` に `--strip` を追加し、`--keep-symtab` および `-g` との同時指定を Fail-Closed エラーで拒否（CWE-20）。`driver.scm` から `proteus-cc` への `--strip` 転送も実装。
5. **Step 5 — サイズ計測・回帰テスト**:
   - [test_binary_code_size_compression.sh](../../../../tests/backend/test_binary_code_size_compression.sh)（21/21 PASS）を作成・登録し、全バイナリの before/after を実測。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `bin/proteus-boot`（ベースライン `14,077,288 B`）および代表バイナリの `.text` サイズ・総ファイルサイズが有意に削減されること（実測 before/after を記録）
- [x] フラグ生存性を壊さない `xor r32, r32` 変換と共有スローパストランポリンで全 GC ストレス・オーバーフロー昇格テスト・4/5-way 差分テストが 100% PASS すること
- [x] `--strip` と `--keep-symtab` / `-g` の排他エラーおよびシンボル保持／除去検証（`test_dual_mode_sld` 含む）が PASS すること
- [x] 新規 `tests/backend/test_binary_code_size_compression.sh` および以下全ゲート PASS：
  - `bash .githooks/pre-commit`
  - `make test_r7rs_aot test_elf_static_linker test_dual_mode_sld test_lua_e2e`
  - `ALLOW_SCHEME_CODEGEN_DIFF=1 SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`
  - `make -j2 test_gc_stress test_backend_4way_diff`
  - `./bootstrap.sh`（`stage2 == stage3` SHA-256 `b5dfa39a16883e5620eb2c5d1d34a9054c53b3492ea43088462a38e964d13911`）＆ `make -j4 jit cng vm proteus-cc`

---

## 7. 実測結果 / Measured Results
| バイナリ | Before | After | 削減量 |
| :--- | ---: | ---: | ---: |
| `bin/proteus-boot` (total, GC=`none`) | `14,077,288 B` | **`13,984,864 B`** | **`−92,424 B` (−0.66%)** |
| `bin/proteus` (total, GC=`hybrid`) | `29,002,104 B` | **`26,819,304 B`** | **`−2,182,800 B` (−2.08 MiB / −7.5%)** |
| `bin/proteus` (`.text`) | `21,064,407 B` | **`18,876,743 B`** | **`−2,187,664 B` (−2.09 MiB / −10.4%)** |
| `bin/proteus-vm` (total, GC=`hybrid`) | `10,477,400 B` | **`9,838,544 B`** | **`−638,856 B` (−624 KiB / −6.1%)** |
| `bin/proteus-vm` (`.text`) | `6,925,653 B` | **`6,289,557 B`** | **`−636,096 B` (−621 KiB / −9.2%)** |
| `bin/proteus-cc` (total, GC=`hybrid`) | `~23 MB` | **`20,997,400 B`** | GC 有効再ビルド完了 |

### コード生成カウンタ変化 (`build/gc_*.s` + `build/interp_*.s`)
- `proteus_gc_stress_mode`: `84,128 → 78`（非 stress 割付パス 0 件）
- `call proteus_alloc_slow_trampoline_chk24`: `0 → 79,899`（plain: `84,053 → 3,500`）
- pair タグ検査: `and ecx, 7` `85,732 → 0` / `lea ecx, [rax - 1]` `0 → 85,745`
- `.p2align 4`: `38,664 → 21,416`（**−17,248 / −44.6%**）

### 検証結果
- `test_binary_code_size_compression`: `21/21` assertions PASS
- `test_gc_stress`: 4 モード × `23/23` PASS
- `test_backend_4way_diff` (5-way oracle): `27/27` + `5/5` self-tests PASS
- `test_r7rs_aot`: `923/923` PASS (`12.48s`)
- `test_elf_static_linker`: PASS (`t1_exit42`, `t2_cyclic_ar`, `t3_common_weak_got`, `t4_tls_synth`, `c_freestanding_bin`, `--linker=proteus -static -nostdlib`)
- `test_dual_mode_sld`: `PASS=25 FAIL=0`
- `test_lua_e2e`: ALL PASS (`all.lua` `0.460s` / `0.96x` vs GCC `-O2`)
- `test_verify_regression`: `73/73` assertions PASS
