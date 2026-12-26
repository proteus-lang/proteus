---
ID: 1278
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] proteus-cc コンパイラの世代別 GC 移行・O(1) 文字列長および大型 TU メモリ・時間回帰ゲート (ID: 1278)

## 1. 概要 / Summary
現在 `bin/proteus-cc` は `(!gc none)`（32 GB `MAP_NORESERVE` バンプヒープ）でビルド・実行されており、コンパイル中の一時 AST・LIR・Peephole 割当が TU 完了まで一切回収されない。

[Issue #1259](./1259-cpython-phase-p3-core-libpython-build-and-regression.md) で緊急の O(N²) 修正を適用した後でも、CPython 3.12.12 コアの主要 6 大型 TU（`-O`）は以下の Peak RSS を消費する:

| TU | Peak RSS | コンパイル時間 |
| :--- | ---: | ---: |
| `Parser/parser.c` | 3.36 GB | 9.24s |
| `Objects/unicodeobject.c` | 3.30 GB | 7.60s |
| `Modules/posixmodule.c` | 2.78 GB | 4.46s |
| `Python/pylifecycle.c` | 2.33 GB | 3.33s |
| `Python/pystate.c` | 2.20 GB | 3.63s |
| `Python/ceval.c` | 2.07 GB | 3.42s |

このため、WSL2（12 GB RAM / 8 GB Swap）環境で `make -j4` を実行すると `4 × 3.3 GB > 12 GB` に達し、RAM 枯渇・Swap スラッシング・IDE 切断を引き起こすリスクが残存していた。

また、調査により以下の 2 つの構造的ボトルネックが特定された:

1. **O(N) `string-length`**: [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) の `string-length` は、ヒープ上の `make-string` が既に `[payload - 8]` に 8 バイト GC ヘッダを持つにもかかわらず NUL 終端を 1 バイトずつ走査するループ（`strlen_loop`）を出力していた。一方静的文字列リテラル（[140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) 等）は直前にヘッダを持たない裸の `.asciz` として出力されていたため、統一ヘッダ設計が必要であった。
2. **LIR / x86 Peephole ホットパスの残存割当・線形走査**: `substring` / `string-append` / `assq` / `assoc` の出現数は [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) で 164 件、[133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) で 64 件、[143b_x86_peephole_cf.scm](../../../../src/backends/x86_64/143b_x86_peephole_cf.scm) で 34 件、[133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm) で 29 件、[143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm) で 26 件、[133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) で 18 件、[133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) で 17 件、[133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm) で 16 件となっていた。

**アーキテクチャ選定**: 関数境界での生バンプポインタ巻き戻し（`set-hp!`）は、インターン済みシンボル・型環境・PCH スナップショット・`*utf8-ascii-cache*` 等のエスケープ参照による **CWE-416（ダングリングポインタ）** リスクが高い。したがって本 Issue では、既存基盤である **世代別コピー GC（`(!gc hybrid)` + チューニング済み `cc` プロファイル + `MADV_DONTNEED` + フェーズ境界フレーム分割）** を `bin/proteus-cc` に導入し、O(1) 文字列バイト長化・ホットパス割当削減・大型 TU RSS/時間/CWE-400 自動回帰ゲートを統合的に実装した。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue・設計資料:
  - [Issue #1259 (CPython 3.12 Phase P3)](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [CS-03 Proteus CPython 3.12 (C11) コンパイル設計書](../../../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [Issue #1279 (x86-64 Peephole 構造化移行・SSA 集約)](../../1279-x86-peephole-structured-asm-shared-cfg-allowlist-and-ssa-migration.md)
    - **スコープ境界**: 本 Issue (#1278) はメモリ回収・O(1) 文字列長・実測ホットパスの割当/O(N²) 削減・予算ゲートを担当する。`%raw-asm` 文字列表現の構造化 IR への抜本移行および共通 CFG 集約は Issue #1279 が担当する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- ビルド・テスト定義:
  - [mk/build.mk](../../../../mk/build.mk)
  - [mk/test_c99.mk](../../../../mk/test_c99.mk)
  - [Makefile](../../../../Makefile)
- ドライバ・GC ランタイム・文字列プリミティブ:
  - [c_driver_entry.scm](../../../../src/driver/entries/c_driver_entry.scm)
  - [c_driver.scm](../../../../src/driver/c_driver.scm)
  - [helpers.scm](../../../../src/core/helpers.scm)
  - [module_header.scm](../../../../src/core/module_header.scm)
  - [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
  - [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
  - [150c_aarch64_runtime_stubs.scm](../../../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm)
  - [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)
  - [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
  - [170a_wasm_stackifier.scm](../../../../src/backends/wasm/170a_wasm_stackifier.scm)
  - [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)
- x86 Peephole ホットパス:
  - [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm)
  - [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
- 回帰テスト（新規追加）:
  - [test_c99_large_tu_budget.sh](../../../../tests/c99/test_c99_large_tu_budget.sh)

---

## 4. セキュリティ・脅威モデル分析 / Threat Model & Security Requirements

| 脅威 / CWE | 攻撃・発生経路 | セキュリティ要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-400** (Uncontrolled Resource Consumption / Algorithmic Complexity DoS) | 巨大な C 入力や悪意ある構文エラー入力による RAM/Swap 枯渇・PEG 診断（`calc-line-col` 等）の O(N²) 停滞 | 世代別 GC + `max_mature` 上限 + `MADV_DONTNEED` による物理ページ返却、O(1) `string-length`、線形走査排除、CI での RSS/時間予算ゲート強制 |
| **CWE-416** (Use-After-Free / Dangling Pointer) | 生バンプポインタ巻き戻し（`set-hp!`）を関数境界に適用した場合、エスケープしたシンボル・型環境・PCH・`*utf8-ascii-cache*` が解放済み領域を参照する恐れ | 生アリーナ巻き戻しを採用せず、トレーシング世代別 GC によって到達可能性に基づく安全な回収を保証 |
| **CWE-190 / CWE-787** (Integer Overflow / Heap Buffer Overflow) | `make-string` ヘッダビットパック時の長さオーバーフロー、または環境変数指定値によるヒープサイズ計算破綻 | [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) で `PROTEUS_COMPILER_ARENA_MB` を `[64, 1024]` MB へクランプし、`pad_delta` を `[1, 8]`・8B 整列境界チェック付きで検証 |
| **CWE-703 / CWE-755** (OOM Handling Fail-Closed) | `mmap` 失敗・Nursery 拡張失敗・Mature 上限到達時に部分出力や破損 `.o` を残して継続するリスク | `emit-oom-panic` による即時異常終了（非 0 終了コード）を維持 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1278-proteus-cc-arena-gc-and-large-tu-budget`

1. **WP1**: `(!gc cc)` プロファイル（128 MiB Nursery / 256 MiB 初期 Mature / 4 GiB 上限）を [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) に追加し、[mk/build.mk](../../../../mk/build.mk) に `PROTEUS_CC_GC ?= 1` と 5 つの `gc_c99_*.o` ターゲットを整備（`GC_COMPILER_PASS_OBJS` を `C_DRIVER_GC_OBJS` より前へ移動）。[c_driver.scm](../../../../src/driver/c_driver.scm) のフロントエンドをフェーズ別ヘルパー関数（`%c99-fe-parse-phase`, `%c99-fe-sema-lower-phase`, `%c99-fe-opt-mach-phase`）に分割して保守的スタック GC の回収性を最大化。
2. **WP2A**: [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm) にゼロ割当 `x86-asm-reg-slice-canon64` を実装して `x86-raw-asm-mentions-reg?` / `x86-raw-asm-split-lhs-rhs` の `substring` 割当を排除。[143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) にゼロ割当 `x86-parse-uint-slice` を実装。`src/peg/runtime.scm` の `calc-line-col` / `%peg-ds-extract-line-excerpt` / `peg-ds:parse-result` に O(N²) 走査が残っていないことを監査。
3. **WP2B**: [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) の `make-string` で単一 `(%store %hp 0 %arg2)` 前に `pad_delta` をヘッダ bits `[17:10]` にパックし、`string-length` をオフセット `0` ロードの O(1) 高速経路＋レガシー `strlen_loop` フォールバックへ置換。[helpers.scm](../../../../src/core/helpers.scm) に `backend-string-literal-byte-len` / `backend-string-literal-gc-header` を追加し、x86-64・AArch64・C・Wasm の `*strings*` 出力に統一ヘッダを付与。`170a_wasm_stackifier.scm` の `%wasm-match-dynamic-hp-alloc` を 5/9 命令両対応へ更新。
4. **WP3**: [test_c99_large_tu_budget.sh](../../../../tests/c99/test_c99_large_tu_budget.sh) を追加し、[mk/test_c99.mk](../../../../mk/test_c99.mk) と [Makefile](../../../../Makefile) に `test_c99_large_tu_budget` および `test_cpython_tu_budget` を登録（`Makefile:99` の `PROTEUS_GC_PROFILE=compiler` 継承を抑止するため `env -u PROTEUS_GC_PROFILE` を適用）。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `bin/proteus-cc` が世代別 GC（チューニング済み `cc` プロファイル + `MADV_DONTNEED` + フェーズ境界回収）で動作し、`make test_c99_large_tu_budget`（単体 RSS `<= 512 MB` / 時間 `<= 15s`、4 並列 RSS 合計 `< 2.5 GB`）が PASS すること
- [x] CPython 3.12 代表 6 大型 TU（`Parser/parser.c`, `Objects/unicodeobject.c`, `Modules/posixmodule.c`, `Python/pylifecycle.c`, `Python/pystate.c`, `Python/ceval.c`）の `-O` ビルドが全 TU Peak RSS `<= 1.5 GB`（`make -j4` で 12 GB RAM / 0 Swap 収容可能）かつコンパイル時間悪化 `+15%` 以内で完走すること
- [x] `string-length` が O(1) で動作し、CWE-400 診断回帰テスト（2.27 MB 不正 C 入力で `332ms` / `157MB`）および `test_gc_hybrid` / `test_gc_growth` / `test_gc_profile` / `test_backend_4way_diff` / `test_c_ubsan_diff` が 100% PASS すること
- [x] 既存 C99 回帰群（`test_c99_e2e`, `test_c99_struct_union_layout`, `test_c99_pointers_and_escape`, `test_c99_funcptr_and_switch_cfg`, `test_lua_e2e`, `test_cpython_p3`）が 100% PASS すること
- [x] 必須品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `verify_wasm_stubs_parity`, `test_verify_regression`, WP2A 時点の `check_scheme_no_diff` 0 diff, `make -j4 jit cng vm`, `./bootstrap.sh` 3 段階不動点 `stage2 == stage3`）がすべて PASS すること

---

## 7. リスクと緩和策 / Risks & Mitigations
- **GC 一時停止・ライトバリアによるコンパイル時間悪化**: 128 MB Nursery によりキャッシュ局所性が向上し、逆に最大 -30.5% の高速化を達成。
- **`.rodata` 文字列リテラルへのヘッダ付与漏れ・UTF-8 バイト長誤計算**: `test_r7rs_traceability` で `*aot-fast-sym-hash?*` が AOT バイナリ内で `#f` となるエッジケース（`"あ"` → 6）を検出し、`(> (string-length "あ") 1)` 判定とクリーンな再シード・再ブートストラップで解消。
- **`Makefile:99` の `PROTEUS_GC_PROFILE=compiler` 継承**: `test_c99_large_tu_budget`・`test_cpython_tu_budget`・`test_cpython_p3` で `env -u PROTEUS_GC_PROFILE` を適用し、`(!gc cc)` 既定プロファイルを正確に検証。

---

## 8. 実測結果・検証サマリー / Verification Summary (2026-12-26)

### CPython 3.12.12 代表 6 大型 TU（`-O`, `env -u PROTEUS_GC_PROFILE`, `/usr/bin/time -v`）
| TU | 改善前 (`!gc none`) | 改善後 (`!gc cc`, #1278) | RSS 削減率 | 結果 |
| :--- | :---: | :---: | :---: | :---: |
| `Parser/parser.c` | 3.36 GB / 9.24s | **451 MB / 7.32s** | **-86.9%** | PASS (`x86_peephole`: 2.56s → 2.10s) |
| `Objects/unicodeobject.c` | 3.30 GB / 7.60s | **424 MB / 6.41s** | **-87.5%** | PASS |
| `Modules/posixmodule.c` | 2.78 GB / 4.46s | **395 MB / 4.12s** | **-86.1%** | PASS |
| `Python/pylifecycle.c` | 2.33 GB / 3.33s | **315 MB / 3.06s** | **-86.8%** | PASS |
| `Python/pystate.c` | 2.20 GB / 3.63s | **349 MB / 3.02s** | **-84.5%** | PASS |
| `Python/ceval.c` | 2.07 GB / 3.42s | **274 MB / 3.37s** | **-87.1%** | PASS |

### 新規ゲート `make test_c99_large_tu_budget`
- 合成大型 TU（10,322 行）単体 `-O`: **310 MB / 3,010 ms**（上限 `512 MB / 15,000 ms`）
- 合成大型 TU 4 並列 `-O`: **合計 1,243 MB**（上限 `< 2,560 MB`）
- CWE-400 診断（2,266,284 B 不正 C 入力）: **`C99-PARSE-001` / 332 ms / 157 MB**（上限 `< 2,000 ms / < 256 MB`）
- O(1) `string-length`（2 MB × 10,000 回 + 埋め込み `#\null` + 境界リテラル）: **19 ms**（上限 `< 500 ms`）

### 品質ゲート・回帰結果
- `./bootstrap.sh` 3 段階不動点（`stage2-modular == stage3-modular`）: **PASS**（SHA-256: `49dde399821118dd47087c1f47321fb861e449006733d35125071aa4365e622e`）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity test_verify_regression`: **ALL PASS**（682 files / 27 lint / 4/4 R7RS / 73/73 regression）
- `make test_gc_hybrid test_gc_growth test_gc_profile test_backend_4way_diff test_c_ubsan_diff`: **ALL PASS**（17/17×2, 21/21, 25/25×5, 24/24+3/3, 28/28+6/6）
- `make test_c99_e2e test_c99_struct_union_layout test_c99_pointers_and_escape test_c99_funcptr_and_switch_cfg test_lua_e2e test_cpython_p3 test_runtime test_in_memory_pipeline`: **ALL PASS**
- 既知の既存不具合（本 Issue 変更外）: `test_gc_stress` の Portable C バックエンド（`mk/test_runtime.mk:795` で `lib/core/bignum.scm` 未連結による `bignum?` 未定義。Native x86-64 は 23/23×2 PASS）、Pass 140 `inline_asm_fn`（`140a_x86_isel.scm` 無変更、コミット `1470e5d` 由来）。
