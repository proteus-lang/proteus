---
ID: 1433
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Speed Up Builtin x86-64 Assembler (`--as`), Static Linker (`--ld`), and Direct `--emit-obj` (ID: 1433)

## 1. 概要 / Summary
Issue #1414 で既定化した内蔵 `--as` / `--ld` は GNU binutils 比で大幅な速度差・高メモリ消費（Peak RSS **1.2〜1.65 GB**）があり、全モジュールビルドにおける主要オーバーヘッドとなっている。また直接 `--emit-obj` も一部エミッタがテキスト経由のままで再パース負荷が残っている。

### A. 実測ベースライン（Pre-#1432 / Post-#1432）

- **Pre-#1432（15 モジュール参考値）**: 内蔵 `--as` **42.67s** vs GNU `as` **5.17s**（**8.25×**）、内蔵 `--ld` **2.06s** vs GNU `ld` **0.11s**（**18.7×**）。
- **Post-#1432（19 モジュール合計 `89.5 MB`）**:
  - **内蔵 `--as`**: **`36.26s`** vs GNU `as`: **`4.67s`**（**7.8×**）
  - **最悪異常値**: `compiler_base_runtime.s`（`1,675.3 KB`）が内蔵 **`2.93s` / Peak RSS `1.21 GB`** vs GNU `0.06s`（**49.5×**）
  - **最大 `.s`**: `compiler_base_core.s`（`8,292.7 KB`, 384,084 行）が内蔵 **`3.16s–6.45s` / Peak RSS `1.65 GB`** vs GNU `0.37s–0.50s`（`121 MB` RSS）
- **内蔵 `--ld` vs GNU `ld`（19 `.o` 静的リンク → `15.5 MB` ELF）**:
  - 内蔵 `--ld`: **`1.72s`**（`user=1.51s`, `sys=0.21s`, `maxrss=400 MB`）vs GNU `ld`: **`0.10s`**（`maxrss=57 MB`, **17.2×**）
- **直接 `--emit-obj` vs `.s + --as`（Post-#1432 実測）**:
  - `compiler_base_core`: `.s + --as` `9.01s + 4.93s` = **`13.94s`**（Peak RSS **`1.65 GB`**） vs `--emit-obj` **`10.67s`**（`+1.66s` over `.s`, Peak RSS **`881 MB`**, **`.o` ビット完全一致**）
  - `compiler_base_runtime`: `--emit-obj` **`3.16s`**（**`EMIT_OBJ_RT == BUILTIN_AS_RT` ビット完全一致**）

| モジュール (Post-#1432) | Asm (KB) | Builtin `--as` | GNU `as` | Ratio |
| :--- | ---: | ---: | ---: | ---: |
| `backend_aarch64_c` | 4,910.5 | 1.98s | 0.24s | 8.3× |
| `backend_multi_tools` | 5,359.9 | 2.32s | 0.26s | 8.9× |
| `backend_wasm` | 5,277.6 | 1.83s | 0.28s | 6.5× |
| `backend_x86_codegen` | 4,149.1 | 1.60s | 0.18s | 9.1× |
| `backend_x86_elf` | 5,676.0 | 3.40s | 0.39s | 8.8× |
| `backend_x86_peephole` | 7,828.5 | 3.34s | 0.44s | 7.5× |
| `compiler_base_core` | 8,292.7 | 3.16s | 0.50s | 6.4× |
| `compiler_base_eval` | 4,752.2 | 1.85s | 0.27s | 6.9× |
| `compiler_base_proof` | 4,542.9 | 1.82s | 0.24s | 7.5× |
| `compiler_base_runtime` | 1,675.3 | **2.93s** | 0.06s | **49.5×** |
| `compiler_driver` | 1,549.5 | 0.55s | 0.08s | 6.7× |
| `frontend_desugar_passes` | 3,780.2 | 1.28s | 0.20s | 6.6× |
| `frontend_expand_passes` | 4,327.1 | 1.43s | 0.22s | 6.5× |
| `frontend_opt_passes` | 4,406.0 | 1.45s | 0.21s | 6.7× |
| `lir_c99_opt_passes` | 4,984.6 | 1.64s | 0.24s | 6.9× |
| `lir_passes` | 5,488.1 | 1.80s | 0.25s | 7.2× |
| `lir_peep_passes` | 2,507.2 | 0.57s | 0.13s | 4.6× |
| `lir_ssa_passes` | 4,521.0 | 1.51s | 0.23s | 6.7× |
| `proteus_kernel_stdlib` | 5,424.9 | 1.80s | 0.27s | 6.7× |
| **合計 (19 モジュール)** | **89,453.6** | **36.26s** | **4.67s** | **7.8×** |

### B. プロファイルで特定した 5 大ボトルネック（RCA）
1. **`asm-rewrite-line-numrefs` の `O(L²)` `string-append` 爆発**（`144a_x86_assembler.scm:680-732`）: 全 19 モジュールの `.s` にランタイム数値ローカルラベル（`1:`..`5:`）が含まれるため、**全行（89.5 MB）**で 1 文字ずつ `(string c)` を生成して `O(L²)` `string-append` 結合している。`compiler_base_runtime.s` の 4,571 B `.asciz` 行（~100 行）単体で **~1.04 GB** のゴミを生成し `1.21 GB` RSS・**49.5×** 遅延の主因となっている。
2. **`read-asm-lines-from-stdin` の 1 バイト読み込み＋文字毎 `cons`/`reverse`**（`144_backend_x86_elf.scm:159-197`）: 8.1 MB `.s` で `port-read-char` を約 850 万回呼び、文字毎に `cons`＋`reverse`＋`list->string` を行っている（`(!gc none)` アリーナ ~280 MB 消費＋大量マイナーページフォールト `sys=1.7–4.2s`）。
3. **Pass 1 レキサ・パーサ・ハッシュの重複走査と過剰割付**（`144a_x86_assembler.scm`）: `asm-strip-comment`＋`asm-trim-string` の 1 行 2 重実行（4425 行 & 475 行）、`safe-string-downcase` の常時新規割付、`parse-operand-str` の二重 `lookup-x86-reg` ＆ 非 `@` シンボルへの 5 連 suffix 検査、`.asciz`/`.ascii` の `asm-string->bytes` バイト毎 cons リスト化、`elf64-string-hash` 内の文字毎 `modulo 1000000007`。
4. **`--ld` の 1 バイト `read-u8` 読み込み・`O(F × R)` GC BFS・1 バイトコピー**（`elf64_builder.scm`）:
   - `read-binary-file-to-bytevector`（1887 行）が 19 `.o`（計 ~25 MB）を `(read-u8 port)` 1 バイトずつ読み込み＋2 倍拡張コピー。
   - `elf64-gc-parsed-objects!`（2629–2665 行）の BFS が各ライブ関数スライスごとに `.text` 全リロケーション（~20,000 件）を線形走査する **`O(F × R)`**（1 オブジェクト当たり ~2,000 万反復）。
   - `elf64-copy-bytes!`（43 行）が計 ~75 MB を 1 バイトずつコピー、`elf64-read-string-from-strtab`（1773 行）がシンボル文字毎に `cons`/`reverse`。
5. **`--emit-obj` 構造化 IR 未対応エミッタ**（`140d_x86_emit.scm`）: `x86-emit-ir`（19 箇所）に対し `emit-inst`（47 箇所）やデータ／ディレクティブ（`.quad`/`.asciz`/`.globl`/`.weak`/`.type`）が依然テキスト経由で `144a` に再パースされている。

### C. 目標値
- 内蔵 `--as`（19 モジュール合計）: **`36.26s → <10.0s`**（Peak RSS `1.65 GB → <350 MB`、`compiler_base_runtime` `<0.30s`）
- 内蔵 `--ld`（19 `.o` 静的リンク）: **`1.72s → <0.50s`**
- 直接 `--emit-obj`: 構造化 IR カバレッジ拡大により `.s` 出力比の追加コストを大幅に縮小し、`.o` ビット完全一致（`--emit-obj == .s -> --as`）を維持。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
  - [src/backends/x86_64/144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm)
  - [src/backends/common/elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
  - [src/backends/x86_64/140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)
  - [src/backends/x86_64/140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
  - [lib/core/posix.scm](../../../../lib/core/posix.scm)
  - [mk/bootstrap.mk](../../../../mk/bootstrap.mk)
  - [tests/backend/test_builtin_as.sh](../../../../tests/backend/test_builtin_as.sh)
  - [tests/backend/test_elf_static_linker.sh](../../../../tests/backend/test_elf_static_linker.sh)
  - [tests/compiler/test_compiler_emit_perf_and_determinism.sh](../../../../tests/compiler/test_compiler_emit_perf_and_determinism.sh)
  - [1432-perf-rebalance-modular-bootstrap-split-and-lpt-schedule.md](1432-perf-rebalance-modular-bootstrap-split-and-lpt-schedule.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
- [x] [src/backends/x86_64/144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm)
- [x] [src/backends/common/elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
- [x] [src/backends/x86_64/140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [x] [tests/compiler/test_compiler_emit_perf_and_determinism.sh](../../../../tests/compiler/test_compiler_emit_perf_and_determinism.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1433-perf-speedup-builtin-as-ld-emit-obj`

### セキュリティ・不変条件・制約
- **Scheme コード生成完全不変（`check_scheme_no_diff`: 0 diff）**、および **`.o` / ELF 出力の完全互換・決定論性（3 段階 `stage2 == stage3` ビット完全一致、`--emit-obj == .s -> --as` ビット完全一致）**。
- **CWE-125 / CWE-190 / CWE-400 防御**: `sys-lseek` / `sys-read-bv` 一括読み込みにはサイズ上限チェック（最大 512 MiB、`size < 0` の非 seekable 時はパイプ向けチャンク読み込みへフォールバック）と部分 read / `EINTR`（`-4`）再試行ループを必須とする。`%raw-load` / `%raw-store!` 64-bit コピーは `count >= 8` かつ境界検証済み範囲内のみ実行し、ループ内にアロケーションを挟まない。
- **`140d_x86_emit.scm` 静的 `string-append` ラチェット遵守**: `test_compiler_emit_perf_and_determinism.sh`（`140d + 150b <= 39`）を超過しないこと。
- **Wasm 予算・セルフホスト制約遵守**: `make lint_sexpr`・`make verify_zero_gauche`・`make verify_module_headers`・`cond-expand (proteus ...)` による `gosh`/`ilisp` ポータブル互換維持。

### Batch A: 内蔵 `--as` 高速化 ＆ Peak RSS 削減（`144a_x86_assembler.scm`, `144_backend_x86_elf.scm`, `elf64_builder.scm`）
1. `asm-rewrite-line-numrefs`（`144a:680-732`）: クォート・コメント外の `[0-9]+[bBfF]` 有無をゼロ割付で先行判定し、該当無しなら `str` を無変換返却。書換発生時もスパン単位 `(substring str seg-start i)` を集めて `make-string` へ線形 `O(L)` コピー（`O(L²)` `string-append` 全廃）。
2. `read-asm-lines-from-stdin`（`144:159-197`）: `cond-expand (proteus ...)` で fd 0 の `sys-lseek` 探索（seekable なら一括 `sys-read-bv`、パイプなら 256 KiB チャンク `sys-read-bv` ループ、`EINTR=-4` リトライ）により生バイトベクタを取得し、`\n`（`10`）/`\r`（`13`）を直接走査して `make-string`＋`string-set!` で行リスト化（文字毎 `cons`/`reverse` 全廃）。
3. `144a` Pass 1 レキサ・パーサ最適化:
   - 既クリーン文字列用 `%asm-tokenize-clean-line` を分離し、`asm-strip-comment`＋`asm-trim-string` の二重呼び出しを解消。
   - `safe-string-downcase`（`144a:376`）に大文字非存在時のゼロ割付高速パスを追加。
   - `parse-operand-str`（`144a:1096`）で `lookup-x86-reg` を 1 回に統合し、`#\@` 非含有シンボルでは `@tpoff`/`@plt`/`@gotpcrel`/`@gottpoff`/`@tlsgd` の `substring`＋`downcase` を即スキップ。
   - `.asciz`/`.ascii`/`.string` を `asm-string->bytes` 経由の整数 cons リストではなく `(cons 'raw-str s)` / `(cons 'raw-str-z s)` として保持し、`asm-copy-section-ops!` で `rodata-bv` へ直接コピー。
   - `opnd-strs` 結合（`144a:4720`）と `asm-tokens->string` の `O(k²)` `string-append` を線形化。
   - `asm-relax-and-materialize-text-sec!`（`144a:3960`）で `compute-offsets!` の不変オフセット時再割付回避およびブランチのローカル判定キャッシュ。
4. `elf64-string-hash`（`elf64_builder.scm:1786`）と `symbol-map-*`: `modulo ... 1000000007` を `bitwise-and`（`536870911`）へ置換し、2 の冪サイズマップのバケット計算を `bitwise-and` 化（`(- size 1)`）。

### Batch B: 内蔵 `--ld` 高速化（`elf64_builder.scm`）
1. `read-binary-file-to-bytevector`（`1887` 行）: `cond-expand (proteus ...)` で `sys-open` + `sys-lseek`（`SEEK_END`/`SEEK_SET`、上限 512 MiB CWE-400 ガード）+ 単一 `make-bytevector` + `sys-read` オフセットループによる一括読み込みを実装（非 seekable 時は 64 KiB チャンク、`else` は既存 `read-u8` 維持）。
2. `elf64-gc-parsed-objects!`（`2629–2665` 行）: BFS 前にマルチスライス `.text` セクションのリロケーションをスライス番号別ベクタ `slice-relocs-vec`（長さ `n-sl`）へ 1 パス分類（単調増加ヒント付き `O(R)` / フォールバック `O(R log F)`）し、BFS を `O(F × R)` から `O(R)` へ削減。
3. `elf64-copy-bytes!`（`43` 行）: `cond-expand (proteus ...)` で 8 バイト単位の `%raw-load` / `%raw-store!` ワードコピーループ＋残余バイトコピーを実装（`else` は既存ループ維持）。
4. `elf64-read-string-from-strtab`（`1773` 行）: NUL 終端位置を先に走査して `make-string` へ直接充填（文字毎 `cons`/`reverse` 全廃）。

### Batch C: 直接 `--emit-obj` 構造化 IR カバレッジ拡大 ＆ 回帰検証（`140d_x86_emit.scm`, `144a_x86_assembler.scm`, `144_backend_x86_elf.scm`, `mk/bootstrap.mk`）
1. `144a` の `%assemble-x86-relocatable-impl` 構造化 IR 分岐に `%ir-quad`・`%ir-asciz`・`%ir-globl`・`%ir-weak`・`%ir-type` 等を追加し、`140d_x86_emit.scm` の残余ホットエミッタ（`emit-inst` 群およびデータ・ディレクティブ出力）を `*emit-structured-mode*` 対応化（`string-append` ラチェット増加ゼロ）。
2. 全 18 モジュール＋`proteus_kernel_stdlib` で `--emit-obj` と `.s -> --as` の `.o` ビット完全一致および実測所要時間を比較し、`BOOTSTRAP_IN_MEMORY=1` の動作・性能も計測記録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 19 モジュール合計で内蔵 `--as` が **`36.26s → <10.0s`**（実測 **`9.400s`**、`compiler_base_runtime` **`0.138s` / `58.9 MB`**、`compiler_base_core` **`0.875s` / Peak RSS `275.8 MB`**）を達成し、実測表が記録されている。
- [x] 19 `.o` 静的リンクで内蔵 `--ld` が **`1.72s → <0.50s`**（実測 **`0.449s` / `203.5 MB`**、`LD_NEW == LD_BOOT EXACT`）を達成し、実測比較が記録されている。
- [x] 直接 `--emit-obj` の構造化 IR 化により `.s` 出力比の追加コストが縮小され、`.o` 出力が `.s -> --as` とビット完全一致する（`test_compiler_emit_perf_and_determinism`・`test_in_memory_pipeline` 全 PASS 含む）。
- [x] `make test_builtin_as`、`make test_elf_static_linker`、`make test_pure_bootstrap`（20/20 PASS、10 ツール遮断）、フル 3 段階 `./bootstrap.sh`（`stage2 == stage3`、`141.55s`、promoted `bin/proteus-boot` `15,576,824 B` / SHA-256 `0fb8e47ebfebc0618a5cb662161b446a755b592f4bbb5eeba18b931c89691c83`）、`make check_scheme_no_diff`（0 diff）が 100% PASS する。
- [x] `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`、`make -j4 jit cng vm proteus-cc` が 100% PASS する。

---

## 6. 実測結果 / Verification Results (2026-12-31)

### A. 19 モジュール内蔵 `--as` Before vs After（`PROTEUS_GC_PROFILE=compiler`、非競合計測）

| モジュール | Asm (KB) | Before (Post-#1432) | After (Issue #1433) | After RSS | 倍率 | バイト一致 |
| :--- | ---: | ---: | ---: | ---: | ---: | :---: |
| `backend_aarch64_c` | 4,910 | 1.98s | **0.501s** | 176.0 MB | 4.0× | EXACT |
| `backend_multi_tools` | 5,359 | 2.32s | **0.553s** | 189.0 MB | 4.2× | EXACT |
| `backend_wasm` | 5,277 | 1.83s | **0.567s** | 184.7 MB | 3.2× | EXACT |
| `backend_x86_codegen` | 4,149 | 1.60s | **0.401s** | 149.6 MB | 4.0× | EXACT |
| `backend_x86_elf` | 5,676 | 3.40s | **0.623s** | 200.7 MB | 5.5× | EXACT |
| `backend_x86_peephole` | 7,828 | 3.34s | **0.919s** | 275.4 MB | 3.6× | EXACT |
| `compiler_base_core` | 8,292 | 3.16s (RSS 1.65 GB) | **0.875s** | **275.8 MB** | 3.6× (6.0× RSS) | EXACT |
| `compiler_base_eval` | 4,752 | 1.85s | **0.483s** | 166.8 MB | 3.8× | EXACT |
| `compiler_base_proof` | 4,542 | 1.82s | **0.468s** | 161.1 MB | 3.9× | EXACT |
| `compiler_base_runtime` | 1,675 | 2.93s (RSS 1.21 GB) | **0.138s** | **58.9 MB** | **21.2× (20.5× RSS)** | EXACT |
| `compiler_driver` | 1,549 | 0.55s | **0.152s** | 65.0 MB | 3.6× | EXACT |
| `frontend_desugar_passes` | 3,780 | 1.28s | **0.408s** | 143.0 MB | 3.1× | EXACT |
| `frontend_expand_passes` | 4,327 | 1.43s | **0.449s** | 160.2 MB | 3.2× | EXACT |
| `frontend_opt_passes` | 4,406 | 1.45s | **0.453s** | 159.2 MB | 3.2× | EXACT |
| `lir_c99_opt_passes` | 4,984 | 1.64s | **0.535s** | 179.8 MB | 3.1× | EXACT |
| `lir_passes` | 5,488 | 1.80s | **0.552s** | 195.1 MB | 3.3× | EXACT |
| `lir_peep_passes` | 2,507 | 0.57s | **0.246s** | 94.7 MB | 2.3× | EXACT |
| `lir_ssa_passes` | 4,521 | 1.51s | **0.471s** | 162.0 MB | 3.2× | EXACT |
| `proteus_kernel_stdlib` | 5,424 | 1.80s | **0.606s** | 188.9 MB | 3.0× | EXACT |
| **合計 (19 モジュール)** | **89,454** | **36.26s** | **9.400s** | — | **3.86×** | **19/19 EXACT** |

### B. 19 `.o` 静的リンク内蔵 `--ld` Before vs After

| 指標 | Before (Post-#1432) | After (Issue #1433) | 改善 |
| :--- | ---: | ---: | :---: |
| Wall Time | 1.72s (`u=1.51s, s=0.21s`) | **0.449s** (`u=0.36s, s=0.07s`) | **3.83×** |
| Peak RSS | 400 MB | **203.5 MB** | **1.97×** |
| 出力 ELF (`15,535,552 B` pre-promote) | — | `LD_NEW == LD_BOOT` | **EXACT** |

### C. 直接 `--emit-obj` vs `.s -> --as`（`--nostdlib --module --gc=none`）

| モジュール | `.s` | `--as` | `.s + --as` 合計 | `--emit-obj` | Peak RSS (`--emit-obj`) | 一致 |
| :--- | ---: | ---: | ---: | ---: | ---: | :---: |
| `compiler_base_core` | 8.926s | 0.911s | 9.837s | **8.245s** | 864.3 MB | EXACT |
| `compiler_base_runtime` | 1.026s | 0.139s | 1.165s | **0.981s** | 175.0 MB | EXACT |
| `backend_x86_elf` | 7.963s | 0.721s | 8.684s | **6.742s** | 612.1 MB | EXACT |

### D. 3 段階ブートストラップ & 品質ゲート
- **フル 3 段階 `./bootstrap.sh`**: `141.55s`（Stage 0a/0b/0c PASS、18 モジュール + `proteus_kernel_stdlib` `.s/.o` + ELF `stage2 == stage3` ビット完全一致）
- **Promoted `bin/proteus-boot`**: `15,576,824 B`、SHA-256 `0fb8e47ebfebc0618a5cb662161b446a755b592f4bbb5eeba18b931c89691c83`
- **`bash .githooks/pre-commit`**: PASS（792 ファイル S 式均衡、128 Markdown ファイルリンクエラー 0、ゼロ Gauche、R7RS トレーサビリティ 202/202 & 86/86、Wasm スタブ整合）
- **`SKIP_STATIC_GATES=1 make test_fast`**: PASS（`check_scheme_no_diff`: **0 diff lines**）
- **`make test_in_memory_pipeline`**: 6/6 PASS + CLI & セキュリティ検証 PASS
- **`make test_builtin_as`**: 6/6 PASS / **`make test_elf_static_linker`**: 31/31 PASS / **`make test_compiler_emit_perf_and_determinism`**: PASS / **`make test_pure_bootstrap`**: 20/20 PASS / **`make test_verify_regression`**: PASS
