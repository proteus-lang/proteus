---
ID: 1370
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] `bitwise-arithmetic-shift` / `arithmetic-shift` の LIR 直接シフト命令（`shl`/`shr`/`sar`）インライン化による `proteus-vm` `.ubc` ウォーム起動高速化 (ID: 1370)

## 1. 概要 / Summary
`proteus-vm` の `.ubc` キャッシュウォーム起動がコールド起動より遅くなる逆転現象の実測プロファイルを行ったところ、以下の根本原因および潜在バグが判明した。

### 実装前ベースライン（2026-12-29 実測）
| 計測項目 | 中央値 (9 trials) | 備考 |
| :--- | :---: | :--- |
| `proteus-vm -e '(+ 1 2)'`（最小起動） | **`1.63 ms`** | プロセス起動＋VM 初期化のみ |
| `proteus-vm` 極小ライブラリ `.ubc` ウォーム（~100 B） | **`4.36 ms`** | `.sld` 読込＋小規模ハッシュ＋`.ubc` デコード |
| `proteus-vm --no-lib-cache` (`tcp`+`http`, 110 KB ソース) | **`16.28 ms`** | コールド起動（キャッシュなし） |
| `proteus-vm` `.ubc` コールド書込 (`tcp`+`http`) | **`39.34 ms`** | コンパイル＋SHA-256×2＋`.ubc` 書出 |
| `proteus-vm` `.ubc` ウォームヒット (`tcp`+`http`, 314 KB ハッシュ) | **`29.41 ms`** | **コールド比 +13.13 ms 逆転**（`3.29M` 回 `idiv` 実行） |
| `proteus --mode=tiered` 最小起動 / `.ubc` ウォーム（SHA-NI 使用） | `5.66 ms` / **`15.50 ms`** | SHA-NI 使用時のネット差分 `9.83 ms`（コールド `22.50 ms` 比 -31%） |

- **ボトルネックの正体**:
  - `objdump -d --disassemble=proteus_fn_ubc_sha256_bv bin/proteus-vm` 実測で **`44` 個の `idiv` 命令・`15` 個の `imul` 命令（`7,457` 行）** が生成されており、SHA-256 1 ブロック（64 B）あたり **`672` 回の `idiv`** を実行していた。
  - `tests/runtime/test_lib_cache_and_split_aot.py` のウォーム起動 1 回で、ソース `110,203 B`＋`.ubc` ペイロード `203,489 B`＝合計 **`313,692 B`（4,903 ブロック）** をハッシュするため、約 **329 万回の `idiv`** が実行されていた。
  - [ubc_cache.scm](../../../../src/vm/ubc_cache.scm) および [sbi.scm](../../../../src/core/sbi.scm) は、LIR レベルでビットシフト・XOR がインライン化されていなかったため `(quotient x 2^k)`（`%cqo`＋`%idiv`）・`(* x 2^k)`（`%mul-overflow`）・4 演算 XOR 展開で代替していた。
- **発見・同時修正した潜在不整合**:
  - [primitives.scm](../../../../src/core/primitives.scm)（`binop-prim?`）および [080a_absint_types.scm](../../../../src/frontends/scheme/080a_absint_types.scm) には既に `bitwise-arithmetic-shift` が登録されているにもかかわらず、[129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) に分岐が欠落していた。
  - [helpers.scm](../../../../src/core/helpers.scm) の `ctfe-arithmetic-shift` および [eval_in_language.scm](../../../../src/core/eval_in_language.scm) が、大きな定数左シフト（例: `(arithmetic-shift -2 61)`, `(arithmetic-shift 1 100)`, `(arithmetic-shift 1 1000000000)`）を非ボックス 64-bit ラップ＋CWE-400 スピンにより誤って `0` へ定数畳み込みする既存不具合、および `lir-imm32-constant`（[129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)）の `(exact? ...)` 欠落を発見し同時修正した。

本 Issue では、`arithmetic-shift`・`bitwise-arithmetic-shift` および `bitwise-xor` を [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) でネイティブ LIR 命令（`%shl` / `%sar` / `%bit-xor`）へ直接インライン展開し、さらに健全な符号なし fixnum ビット幅推論（`lir-known-u-bits`＋`%cont-fun` ループ引数不動点伝播 `cont-infer-param-ubits`）および VM 専用オペコード `*vm-op-ash2*` (`82`)・`*vm-op-bitwise-xor2*` (`83`) を導入した。これにより [ubc_cache.scm](../../../../src/vm/ubc_cache.scm) および [sbi.scm](../../../../src/core/sbi.scm) の Pure-Scheme SHA-256・バイナリデコーダから `idiv` / `imul` を完全撤廃し、Pure-Scheme SHA-256 を **3.01× 高速化（`19.61 ms → 6.52 ms`, `45.9 MiB/s`）**、`proteus-vm` の `.ubc` ウォーム起動のコールド逆転を完全に解消した（`29.41 ms → 15.53–15.83 ms`, コールド `16.26–17.25 ms` を下回る水準）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1150 (Per-Library .ubc/.ucng Cache & AOT Split Object Linking)](./1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) / [130_lir.scm](../../../../src/lir/130_lir.scm) / [126_lir_control.scm](../../../../src/lir/126_lir_control.scm) / [125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm)
  - [primitives.scm](../../../../src/core/primitives.scm) / [eval_in_language.scm](../../../../src/core/eval_in_language.scm) / [helpers.scm](../../../../src/core/helpers.scm)
  - [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm) / [data_and_stubs.scm](../../../../src/backends/common/data_and_stubs.scm)
  - [ubc_cache.scm](../../../../src/vm/ubc_cache.scm) / [sbi.scm](../../../../src/core/sbi.scm)
  - [bitwise.scm](../../../../lib/core/bitwise.scm) / [math.scm](../../../../lib/core/math.scm) / [bignum.scm](../../../../lib/core/bignum.scm)
  - [bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm) / [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) / [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)
- 連携 Issue:
  - [Issue #1365 (Direct Cogen 生成 `<dsl>c` の `.rodata` 辞書凍結 ＆ キャッシュ高速化)](../../1365-cogen-rodata-frozen-tables-and-fast-sha256-cache-startup.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/math.scm](../../../../lib/core/math.scm)（`num-arithmetic-shift`・`num-bitwise-xor` 定義追加：bignum 昇格・CWE-20 型検査・CWE-400 シフト上限防御、非再帰）
- [x] [lib/core/bignum.scm](../../../../lib/core/bignum.scm)（`bignum-shift-left` に `make-vector` 前の `nres > *bignum-max-limbs*` CWE-400 事前検証追加）
- [x] [lib/core/bitwise.scm](../../../../lib/core/bitwise.scm)（`arithmetic-shift` を `num-arithmetic-shift`、`%bitwise-xor2` を `num-bitwise-xor` へ委譲し Stage 1・第一級手続き値両立）
- [x] [src/core/primitives.scm](../../../../src/core/primitives.scm)（`binop-prim?` に `arithmetic-shift`・`bitwise-xor` を追加）
- [x] [src/frontends/scheme/080a_absint_types.scm](../../../../src/frontends/scheme/080a_absint_types.scm)（`abstract-eval-prim` に `arithmetic-shift`・`bitwise-xor` を追加）
- [x] [src/frontends/scheme/029b_desugar_boxing.scm](../../../../src/frontends/scheme/029b_desugar_boxing.scm)（`%desugar-eta-unary-or-binary` に `arithmetic-shift`・`bitwise-arithmetic-shift` を追加し第一級値利用を保証）
- [x] [src/frontends/scheme/110_closure_convert.scm](../../../../src/frontends/scheme/110_closure_convert.scm)（`cc-mark-implicit-prim!` ＆ `prune-unreachable-top-level-defs` に `num-arithmetic-shift`・`num-bitwise-xor` を追加）
- [x] [src/core/stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)（`num-arithmetic-shift`・`num-bitwise-xor` を numeric slow-fn 保持リストへ追加）
- [x] [src/backends/common/data_and_stubs.scm](../../../../src/backends/common/data_and_stubs.scm)（`*backend-stdlib-num-fns*` に `"proteus_fn_num_bitwise_xor"`・`"proteus_fn_num_arithmetic_shift"` を追加）
- [x] [src/core/helpers.scm](../../../../src/core/helpers.scm) / [lib/core/string.scm](../../../../lib/core/string.scm)（スロースタブシンボルキャッシュ登録および `ctfe-arithmetic-shift` の安全化）
- [x] [src/core/eval_in_language.scm](../../../../src/core/eval_in_language.scm)（`%ctfe-safe-arithmetic-shift`・`%ctfe-safe-bitwise` により 64-bit ラップ誤畳み込み＆CWE-400 スピンを防止）
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm) / [scripts/verify_module_headers_core.scm](../../../../scripts/verify_module_headers_core.scm)（`num-bitwise-xor`・`num-arithmetic-shift` ＆ マングル名エクスポート登録）
- [x] [src/lir/130_lir.scm](../../../../src/lir/130_lir.scm) / [src/lir/126_lir_control.scm](../../../../src/lir/126_lir_control.scm) / [src/lir/125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm)（健全な符号なし fixnum ビット幅追跡 `lir-known-u-bits` ＆ `%cont-fun` ループ引数不動点伝播 `cont-infer-param-ubits`）
- [x] [src/lir/129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)（`arithmetic-shift`/`bitwise-arithmetic-shift` 定数ゼロスピル＆動的シフト高速パス、`bitwise-and`/`bitwise-ior`/`bitwise-xor`/`+`/`-` のゼロスピル＆`u-bits` 証明済み高速パス、`lir-imm32-constant` の `exact?` 厳格化）
- [x] [src/backends/x86_64/140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（`%shl` / `%shr` / `%sar` の可変シフトレジスタ認識に `%arg3` → `cl` を追加）
- [x] [src/vm/bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm) / [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) / [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)（`*vm-op-ash2* = 82`, `*vm-op-bitwise-xor2* = 83`, `*vm-op-max* = 83`）
- [x] [src/vm/ubc_cache.scm](../../../../src/vm/ubc_cache.scm) / [src/core/sbi.scm](../../../../src/core/sbi.scm)（SHA-256 ＆ LE/BE エンコード/デコード・`.ubc` バイトコード配列読込から `idiv`/`imul`/冗長マスクを完全撤廃）
- [x] [tests/srfi/test_srfi_151.scm](../../../../tests/srfi/test_srfi_151.scm) / [tests/backend/test_backend_4way_diff_emit.scm](../../../../tests/backend/test_backend_4way_diff_emit.scm) / [tests/compiler/test_bytecode_vm_verifier.scm](../../../../tests/compiler/test_bytecode_vm_verifier.scm)（境界値・負数・bignum 昇格・5 系統バックエンド差分 `scm_bitwise_shift_xor`・VM 検証器テスト拡充）
- [x] [tests/compiler/test_bitwise_shift_inline_perf.sh](../../../../tests/compiler/test_bitwise_shift_inline_perf.sh) / [mk/test_compiler.mk](../../../../mk/test_compiler.mk)（新規 `test_bitwise_shift_inline_perf`：`idiv`/`imul` 0 件逆アセンブリ検証・x86-64/AArch64 直接シフト検証・51 境界値 AOT/VM/CNG 一致・NIST SHA-256 ＆ `.ubc` ウォーム起動回帰検証）
- [x] [bin/proteus-boot](../../../../bin/proteus-boot) / [README.md](../../../../README.md) / [SECURITY.md](../../../../SECURITY.md) / [benchmarks/VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md) / [site/index.html](../../../../site/index.html)（3-Stage 不動点シード更新 ＆ `verify_public_claims.py --sync` 同期）

---

## 4. セキュリティ ＆ 正当性不変条件 / Security & Correctness Invariants

| 脅威 / リスク | CWE / 仕様 | 実装対策（Fail-Closed） |
| :--- | :--- | :--- |
| **符号付きオーバーフローによる Fixnum タグ破壊** | CWE-190（Integer Overflow） | 62-bit 符号付き fixnum `T(x) = x << 2`（`x ∈ [-2^61, 2^61 - 1]`）に対し、左シフト `1 <= k <= 61` では `S = T << k`, `R = S >>_arith k`, `R == T` を検査する（`u1 + k <= 60` が静的証明済みの場合のみ省略）。不一致時は `proteus_fn_num_arithmetic_shift` へフォールバックする |
| **負数右シフトの丸め方向不整合** | SRFI 151 / R7RS | `1 <= s <= 61` の右シフトで `(%sar %ret s)`＋`(%bit-and %ret -4)`、`s >= 62` で `(%sar %ret 63)`＋`(%bit-and %ret -4)` を適用し、全 fixnum（`-1`, `-3`, `-2^61`, `2^61 - 1` 含む）で厳密に `T(floor(x / 2^s))` となる |
| **シフト幅 `>= 64` / `< 0` の未定義動作** | CWE-758（C99 UB / Wasm mod-64 / `<lir-vm>` `%poison`） | 定数・動的両パスともハードウェア `%shl` / `%sar` に渡すシフト幅を厳密に `[1, 61]`（または定数 `63`）へ制限し、全 5 バックエンド（`<lir-vm>` / x86-64 / AArch64 / Portable C UBSan / Scheme）で 100% 同一挙動を保証 |
| **巨大シフト量によるメモリ枯渇・コンパイル時 DoS** | CWE-400（Resource Exhaustion） | `bignum-shift-left` ＆ `num-arithmetic-shift` の割当前 `*bignum-max-limbs*` 上限防御に加え、`%ctfe-safe-arithmetic-shift` により定数 `count > 60` の CTFE スピン＆64-bit ラップ誤畳み込みを遮断して実行時 Fail-Closed エラーへ委譲 |
| **非整数・非厳密オペランド入力** | CWE-20（Improper Input Validation） | 高速パスは fixnum タグ検査＋`lir-imm32-constant` の `exact?` 厳格検査を行い、非 fixnum は `num-arithmetic-shift` へフォールバックして非厳密整数を明示エラー拒否する |
| **セルフホスティング Stage 1 ブートストラップ破壊** | 3-Stage Fixed Point | コンパイラ／ランタイム自身は `arithmetic-shift` を使用し、Stage 1（旧シード）→ Stage 2 → Stage 3 で `stage2 == stage3` ビット完全一致不動点（`bin/proteus-boot` SHA-256 `48566e0ab3e9...`）を達成 |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `arithmetic-shift` および `bitwise-arithmetic-shift` の定数シフト（ゼロスピル）および動的シフトが x86-64（`shl`/`sar`）・AArch64（`lsl`/`asr`）で `idiv` を使わず直接シフト命令へ展開され、`proteus_fn_ubc_sha256_bv`（`bin/proteus-vm`）内の `idiv` 命令数が `44 → 0`（`imul` も `15 → 0`、ASM 行数 `7,457 → 2,961` 行 [-60.3%]）になること
- [x] 負数（`-1`, `-3`, `-4`）・`0`・境界値（`fixnum-min = -2^61`, `fixnum-max = 2^61 - 1`, `1 << 60`, `1 << 61`, `-1 << 61`, `-2 << 61`）・大シフト量（bignum 昇格・右シフト飽和）・第一級手続き値・CWE-400 上限エラーの全ケースが 5 系統バックエンド（`<lir-vm>` / x86-64 / AArch64 / Portable C / Scheme）＋VM/CNG/JIT で 100% 結果一致すること
- [x] `proteus-vm` の `.ubc` ウォーム起動のコールド逆転（実装前 `29.41 ms` vs コールド `16.28 ms`）が完全に解消され、ウォーム起動がコールド起動を下回り（極小ライブラリ `4.36 ms → 1.82 ms`、`tcp`+`http` 110 KB `29.41 ms → 15.53–15.83 ms` vs コールド `16.26–17.25 ms`）、SHA-256 スループットの改善幅（314 KB `19.61 ms → 6.52 ms`, `45.9 MiB/s`, **3.01×**）が実測記録されること
- [x] `./bootstrap.sh`（3-Stage `stage2 == stage3` ビット完全一致不動点）、`make test_backend_5way_diff`、`make test_srfi_151`、`make test_r7rs_aot`、`make test_r7rs_vm_cng`、`tests/runtime/test_lib_cache_and_split_aot.py`、`make test_bytecode_vm`、`make verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers test_verify_module_headers test_r7rs_traceability verify_wasm_stubs_parity test_fast test_verify_regression`、および新規 `tests/compiler/test_bitwise_shift_inline_perf.sh` がすべて PASS すること

---

## 6. 実測検証結果 / Verification Results (2026-12-29)

### 6.1 性能 ＆ コードサイズ実測（9 trials 中央値）
| 計測項目 | 実装前 (Baseline) | 実装後 (Issue #1370) | 改善幅 |
| :--- | :---: | :---: | :---: |
| `proteus_fn_ubc_sha256_bv` ASM 行数 | `7,457` 行 | **`2,961` 行** | **-60.3%** |
| `proteus_fn_ubc_sha256_bv` `idiv` / `imul` | `44` / `15` | **`0` / `0`** | **完全撤廃 (-100%)** |
| Pure-Scheme SHA-256 (314 KB, 4,903 ブロック) | `19.61 ms` (`15.3 MiB/s`) | **`6.52 ms` (`45.9 MiB/s`)** (`min 6.34 ms`) | **3.01× (-66.8%)** |
| `proteus-vm` 極小ライブラリ `.ubc` ウォーム (~100 B) | `4.36 ms` | **`1.82 ms`** (コールド `2.01 ms` 比 -9.5%) | **-58.3%** |
| `proteus-vm` `.ubc` コールド書込 (`tcp`+`http`, 110 KB) | `39.34 ms` | **`26.07 ms`** | **-33.7%** |
| `proteus-vm` `.ubc` ウォームヒット (`tcp`+`http`, 314 KB) | `29.41 ms` (コールド比 +13.13 ms 逆転) | **`15.53–15.83 ms`** (コールド `16.26–17.25 ms` を下回る) | **-46.2%（逆転完全解消）** |
| `proteus --mode=tiered` `.ubc` ウォーム (`tcp`+`http`) | `15.50 ms` | **`15.91 ms`** (`min 15.12 ms`) | 維持（`vm` が肉薄〜逆転） |

### 6.2 品質ゲート ＆ テストスイート結果
- `./bootstrap.sh`（3-Stage Modular Bootstrap）: **PASS**（`stage2 == stage3` ビット完全一致不動点、`bin/proteus-boot` SHA-256 `48566e0ab3e9a2a82d278c7b62a243a75401eff6bdff08c53d2560b46e408f82` / `13,951,008 B`）
- `make test_bitwise_shift_inline_perf`: **5/5 PASS**（`proteus_fn_ubc_sha256_bv` `idiv=0, imul=0, sar=131, shl=25, xor=27`、x86-64/AArch64 直接シフト、AOT==VM==CNG 51 境界/bignum/CWE-400 ケース完全一致、NIST SHA-256＋64 KiB 一致、`.ubc` ウォーム `15.53 ms` < コールド `16.26 ms`）
- `make test_backend_5way_diff`: **27/27 PASS**（新規 `scheme/scm_bitwise_shift_xor` 含む全 5 バックエンド完全一致）＋負例自己検証 **5/5 PASS**
- `make test_srfi_151`: **151/151 PASS**（Group 8 境界・bignum・第一級・CWE-400 42 ケース追加）
- `make test_srfi_143`: **165/165 PASS** / `make test_bignum`: **161/161 PASS**
- `make test_bytecode_vm`: **4/4 PASS**（静的バイトコード検証器 11/11 含む）
- `python3 tests/runtime/test_lib_cache_and_split_aot.py`: **全セクション PASS**（`.ubc`/`.ucng` 選択的無効化・1-bit 改ざん Fail-Closed・CWE-22/59）
- `make test_r7rs_aot` (`cng --pure-aot`): **923/923 PASS** / `make test_r7rs_vm_cng`: **`bin/proteus` 923/923, `bin/proteus-cng` 923/923, `bin/proteus-vm` 923/923（3 系統 100% 一致）**
- `make verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers test_verify_module_headers verify_wasm_stubs_parity test_r7rs_traceability verify_md_links test_verify_md_links test_verify_regression`: **全 PASS**（750 ファイル S 式均衡・29/29・0 エラー・17/17・202 `.sld`/86 `.scm`・147 MD 0 エラー・73/73 回帰単体テスト）
- `ALLOW_SCHEME_CODEGEN_DIFF=1 make test_fast`: **全 3 Tier PASS**（C99 `.sbi` PCH 28/28 + E2E 18/18, runtime 27/27, in-memory pipeline 6/6）
- `python3 scripts/verify_public_claims.py --check` / `python3 scripts/verify_pages_site.py`: **PASS**
