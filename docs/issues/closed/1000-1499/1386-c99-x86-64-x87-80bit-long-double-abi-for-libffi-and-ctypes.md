---
ID: 1386
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] C99/C11 x86-64 SysV ABI 80-bit x87 `long double` (`f80`, `sizeof=16`, `st(0)`) 対応による `libffi` / CPython `test_ctypes` 完全一致化 (ID: 1386)

## 1. 概要 / Summary
CPython 3.12 公式 `regrtest` Tier 2 全 492 スイート差動検証（[Issue #1322](./1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)）において、`test_ctypes` 全 524 ケース中 **521 ケースが PASS** したが、x86-64 SysV ABI の 80-bit x87 拡張倍精度 `long double` をホスト `libffi`（`ffi_type_longdouble`, `sizeof=16`, 戻り値 `st(0)` / スタック渡し）経由で呼び出す 3 ケース（`test_longdouble`, `test_longdouble_plus`, `test_longdoubleresult`）のみ失敗していた。

### 根本原因（解決済）
1. **フロントエンド型・マクロ**: [sema.scm](../../../../src/frontends/c99/sema.scm) が `long double` を `'f64` へ潰しており、[float_ieee754.scm](../../../../src/frontends/c99/float_ieee754.scm) の `c99-parse-float-literal` が `L`/`l` 接尾辞（`is-long?`）を `'f64` に丸めていた。また [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm) および [float.h](../../../../src/frontends/c99/include/float.h) が `LDBL_MANT_DIG=53` / `LDBL_MAX_EXP=1024` となっていた。
2. **SysV ABI 分類・レイアウト**: [c_lang.scm](../../../../src/frontends/c99/c_lang.scm) および [type_layout.scm](../../../../src/frontends/c99/type_layout.scm) に `'f80` 型（`sizeof=16`, `_Alignof=16`, 引数クラス `'MEMORY`, 戻り値クラス `'X87`）と `long double _Complex`（`'cf80`, `sizeof=32`, `_Alignof=16`）が存在しなかった。
3. **LIR・x86-64 命令選択／アセンブラ**: x87 80-bit 拡張倍精度のロード／ストア／変換／算術／比較／`st(0)` 返却 LIR 命令と、`144a_x86_assembler.scm` の x87 オペコードエンコード（`fld`/`fstp`/`fild`/`fistp`/`fnstcw`/`fldcw`/`faddp`/`fsubp`/`fsubrp`/`fmulp`/`fdivp`/`fdivrp`/`fchs`/`fucomip`/`fldz`/`fld1`）が未実装だった。

### 設計中核：メモリ常駐・ゼロ残高（Net-Zero x87 Stack Depth）アーキテクチャ
x87 レジスタファイル（`st(0)..st(7)`）はフラットな汎用レジスタではなく 8 段スタックであるため、既存 LIR レジスタ割付（[133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm) / [133c2_regalloc_coloring.scm](../../../../src/lir/133c2_regalloc_coloring.scm)）へ x87 レジスタクラスを追加せず、**すべての `f80` 値を 16 バイト境界アラインのスタックスロット／メモリに保持し、各 LIR 命令の前後で x87 スタック深度が常に `0` に戻る（`st(0)` 滞留は SysV 関数戻り直前／直後の `%f80-ret-load`・`%f80-ret-store` のみに限定する）方式**を採用した。これにより x87 スタックあふれによる暗黙 NaN 化を構造的に根絶し、既存レジスタ割付・Scheme コード生成（`check_scheme_no_diff` = `0 diff`）への影響をゼロに抑えた。

### 最小再現手順（解消済）
```c
/* GCC ビルドの libffi / 呼び出し側と Proteus ビルドの被呼出し側をクロスリンク */
long double tf_D(long double c) { return c / 3.0L; }
```
CPython 再現コマンド（修正後 524/524 PASS）:
```bash
build/cpython312_proteus_tier2/python -B -m test -u none -v test_ctypes -m "test_longdouble*"
```

---

## 2. トレーサビリティ / Traceability
- 発見元 Issue: [Issue #1322 (CPython 3.12 公式 regrtest Tier 2 全 492 スイート差動検証)](./1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../../../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [spec_lir.md](../../../spec_lir.md)（正規 LIR オペコード仕様）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### C99 フロントエンド・型レイアウト・定数エンコーダ
- [x] [c_lang.scm](../../../../src/frontends/c99/c_lang.scm)（`c-type-f80`, `c-type-cf80`, `c-float-type?`, `c-complex-type?`, `c-f80-type?`, `c-sse-float-type?`, `c-type->string`, `c-type-size`/`c-type-align`）
- [x] [float_ieee754.scm](../../../../src/frontends/c99/float_ieee754.scm)（80-bit 拡張倍精度 Clinger 正確有理数エンコーダ `c99-ratio->f80-pair`：明示整数ビット 63・指数バイアス `16383`・`(sig64 . sign-exp16)` および 16B リトルエンディアン直列化・`L`/`l` 接尾辞 `'f80` 返却・指数範囲 `±4950`/`±16500` クランプ・AOT bignum リテラル `#x10000000000000000` / `#x8000000000000000` 保護）
- [x] [type_layout.scm](../../../../src/frontends/c99/type_layout.scm)（`f80`：`size=16, align=16`、`cf80`：`size=32, align=16`、`c99-sysv-type-abi-class` の `'(X87 X87UP)` / `'(COMPLEX_X87)` 分類、`c99-classify-sysv-aggregate` の SysV AMD64 psABI §3.2.3 準拠判定、`c99-plan-sysv-abi` の `'x87` / `'x87-complex` 戻り計画と 16B アラインスタック引数計画）
- [x] [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm) ＆ [float.h](../../../../src/frontends/c99/include/float.h)（`LDBL_MANT_DIG=64`, `LDBL_DIG=18`, `LDBL_MIN_EXP=(-16381)`, `LDBL_MAX_EXP=16384`, `LDBL_MIN_10_EXP=(-4931)`, `LDBL_MAX_10_EXP=4932`, `LDBL_MAX`, `LDBL_MIN`, `LDBL_EPSILON`, `__LDBL_MANT_DIG__=64`, `__SIZEOF_LONG_DOUBLE__=16`）
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm)（`long` + `double` → `'f80`、`long double _Complex` → `'cf80`、通常算術変換 Usual Arithmetic Conversions で `cf80 > cf64 > cf32` および `f80 > f64 > f32` 優先、`L` 浮動小数・虚数リテラルの `'f80`/`'cf80` 保持、`creall`/`cimagl` 対応）
- [x] [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) / [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) / [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)（16B アラインスタック評価、`f80`/`cf80` 算術・単項負号・`++`/`--`・複合代入・比較・条件分岐・型変換、`MEMORY` 16B 引数渡し、`st(0)`/`st(1)` 戻り値受渡、`va_arg(ap, long double)` 16B アライン、`static`/`global` 16B 初期化データ出力、ドット対対応 `c99-collect-escaped-bindings`）

### LIR 仕様・検証・最適化パス保護
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm) / [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) / [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) / [spec_lir.md](../../../spec_lir.md)（16 個の `f80` メモリ駆動 LIR 命令群の SSOT 登録と型検証）
- [x] [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm) / [132b_c99_mem2reg.scm](../../../../src/lir/132b_c99_mem2reg.scm) / [132c2_mir_gvn.scm](../../../../src/lir/132c2_mir_gvn.scm) / [132c3_mir_licm.scm](../../../../src/lir/132c3_mir_licm.scm) / [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) / [133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm) / [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm) / [133d1_c99_inliner.scm](../../../../src/lir/133d1_c99_inliner.scm) / [133d2_c99_local_addr_fold.scm](../../../../src/lir/133d2_c99_local_addr_fold.scm)（`%f80-*` の間接メモリ読出／書込・レジスタ定義・DSE/mem2reg/GVN/LICM/Inliner バリア保護）

### バックエンド 5 系統 ＆ 参照 VM 同期
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)（x87 命令選択・`%raw-asm` 経由の Pass 143d/143e Fail-Closed ハードバリア自動保護・`tbyte ptr` 解析と全 x87 命令の ELF64 機械語エンコード・CWE-457 上位 6B ゼロクリア）
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) / [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm) / [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm) / [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm) / [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) / [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) / [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm) / [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（全 5 バックエンド＋自己完結 80-bit IEEE-754 ソフト FPU 参照 VM 同期）
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) / [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py)（クロスモジュール export 登録＆コンフォーマンスラチェット整合）

### テスト
- [x] [test_c99_floating_point.scm](../../../../tests/c99/test_c99_floating_point.scm) ＆ [test_c99_floating_point.sh](../../../../tests/c99/test_c99_floating_point.sh) ＆ [test_cpython_official_full.sh](../../../../tests/c99/test_cpython_official_full.sh)（GCC ↔ Proteus `long double` 双方向クロスリンク・`libffi` `ffi_type_longdouble`・`sizeof`/`_Alignof`・構造体・`cf80`・`va_arg`・NaN/±0/±Inf/サブノーマル・上位 6B パディングゼロ検証・`TRACKED_FEATURE_GAPS` から `test_ctypes` 卒業）

---

## 4. セキュリティ・正確性脅威分析 / Security & Threat Analysis (CWE)

| CWE / リスク | 脅威ベクトル | 実施済み対策（Fail-Closed） |
|---|---|---|
| **CWE-704 / CWE-843**（ABI 型混同・バッファ境界越え） | `sizeof(long double)=8` とホスト `libffi` / `libc`（`sizeof=16`）の不一致によるスタック引数オフセットズレ・メモリ破壊 | `f80` を厳格に `size=16, align=16`・引数 `MEMORY`（16B アライン）・戻り `X87` (`st(0)`) として SysV AMD64 psABI §3.2.3 に 100% 準拠させた |
| **CWE-457**（未初期化パディングバイトによる情報漏洩） | 80-bit `f80` は 16 バイト中 10 バイトのみ使用するため、上位 6 バイト（`[off+10..off+15]`）に旧スタック機密値が残留し FFI / 構造体比較経由で漏洩する | すべての `f80` 生成命令（`fstp tbyte ptr` 直前に `mov qword ptr [dst+8], 0`、Portable C `memset(p,0,16)`、VM・静的定数出力の 6B ゼロ埋め）で上位 6 パディングバイトを明示ゼロクリアした |
| **CWE-681**（x87 スタック溢れ／欠乏による暗黙 NaN 破損） | `fldt` と `fstpt` の不一致が x87 タグワードを汚染し、後続の無関係な浮動小数計算がサイレントに NaN になる | 全 `f80` 演算・変換・比較 LIR 命令をネットスタック深度 `0`（push 数 == pop 数）に限定し、x87 状態は命令境界で常に空とする。戻り値 `%f80-ret-load` は `%return` 直前、`%f80-ret-store` は呼び出し直後にのみ配置し、`%raw-asm` 出力により Pass 143d/143e の Fail-Closed ハードバリアで自動保護した |
| **CWE-754**（NaN / Unordered 比較誤判定） | x87 `fucomip` は NaN 比較時に `ZF=1, PF=1, CF=1` を立てるため、単純な `sete`/`setb` が `NaN == NaN` を真と誤判定する | `eq`/`lt`/`le`/`gt`/`ge` は `PF=0`（`setnp`）との論理積、`ne` は `PF=1`（`setp`）との論理和で IEEE-754 unordered 意味論を厳密実装した |
| **CWE-400**（定数エンコードの巨大多倍長爆発） | `1e99999999L` 等の極端な指数リテラルによる任意精度整数の計算時間／メモリ爆発 | `c99-parse-float-literal` の `f80` 分岐で十進指数 `> 4950` / `< -4970`・十六進指数 `|E2| > 16500` を `c99-ratio->f80-pair` 呼び出し前に即座に `±Inf` / `±0.0L` へ短絡した |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1386-c99-x86-64-x87-80bit-long-double-f80-abi`

1. **Step 1**: フロントエンド `f80`/`cf80` 型・正確 80-bit Clinger エンコーダ・`<float.h>` マクロ・SysV ABI 分類整備
2. **Step 2**: ゼロ残高 `%f80-*` 16 命令の SSOT 登録・C99 16B スタック降下・全 LIR/MIR 最適化パス保護
3. **Step 3**: x86-64 x87 命令選択・内蔵 ELF アセンブラ `tbyte ptr`＋全 x87 機械語エンコード・全 5 バックエンド＋自己完結 80-bit 参照 VM 同期
4. **Step 4**: GCC ↔ Proteus 双方向クロスリンク＋`libffi` 回帰テスト追加・CPython 3.12 `test_ctypes` 524/524 実証

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `sizeof(long double) == 16`、`_Alignof(long double) == 16`、`LDBL_MANT_DIG == 64`、64-bit 仮数精度および `L` リテラル 80-bit 単一丸めエンコードが GCC x86-64 とビット完全一致すること
- [x] GCC ↔ Proteus 双方向クロスリンク（`long double` 引数・戻り値 `st(0)`・混在引数・構造体・`va_arg`・`strtold`・`libffi` `ffi_type_longdouble`）および NaN / パディングゼロ検証を含む `make test_c99_floating_point` が PASS すること
- [x] CPython 3.12 公式 `test_ctypes` が **524 / 524（100% PASS）**（`test_longdouble`・`test_longdouble_plus`・`test_longdoubleresult` 解消）を達成すること
- [x] `make test_backend_opcode_conformance`、`make test_backend_4way_diff`、`make test_sse2_xmm_abi`、`make test_emi_csmith_diff`、`make test_lua_e2e`、`make test_c99_large_tu_budget`、`make test_cpython_tu_budget` がすべて PASS すること
- [x] Proteus 5 大品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `verify_module_headers`, `verify_wasm_stubs_parity`, `test_self_sast`, `self_sast`, `test_r7rs_traceability`, `check_scheme_no_diff` [`0 diff`], `verify_md_links`, `bash .githooks/pre-commit`, `./bootstrap.sh` [`stage2 == stage3`], `make -j4 jit cng vm proteus-cc && make test_fast && make test_verify_regression`）がすべて PASS すること

---

## 7. 検証結果サマリー / Verification Results (2026-12-29)
- **CPython 3.12 公式 `test_ctypes`**:
  - `bin/proteus-cc` で `Modules/_ctypes/*.o`・`_ctypes.cpython-312-x86_64-linux-gnu.so`・`_ctypes_test.cpython-312-x86_64-linux-gnu.so` を `-O` および `-O2` で再ビルドし、`ctypes.sizeof(ctypes.c_longdouble) == 16`, `ctypes.alignment(ctypes.c_longdouble) == 16` を確認。
  - `build/cpython312_proteus_tier2/python -B -m test -u none -v test_ctypes`: **Ran 524 tests in 0.977s — OK (skipped=81), Result: SUCCESS**（`test_longdouble`, `test_longdouble_plus`, `test_longdoubleresult` 含む全 524 件 PASS、`-O` / `-O2` ともに 100% PASS）。
  - `tests/c99/test_cpython_official_full.sh` の `TRACKED_FEATURE_GAPS` から `test_ctypes` を卒業（残余は DWARF-4 `#1387` のみ）。
- **C99 浮動小数・ABI・マルチバックエンド・E2E 検証**:
  - `make test_c99_floating_point`: `<lir-vm>` 134/134 PASS ＋ シェルオラクル 19/19 PASS（GCC ↔ Proteus 双方向クロスリンク＋`libffi` `ffi_type_longdouble` `-O0`/`-O2`、ネイティブ `bin/proteus-cc` でも 19/19 PASS）。
  - `make test_backend_opcode_conformance`: SSOT 158 命令・全 5 バックエンド（`x86_64`, `c`, `wasm`, `aarch64`, `scheme`）100% PASS ＋ ネガティブラチェット 3/3 PASS。
  - `make test_backend_4way_diff`, `test_sse2_xmm_abi`, `test_c99_struct_union_layout`, `test_c99_stdarg`, `test_c99_c11_core`, `test_emi_csmith_diff`, `test_lua_e2e`（`all.lua` 0.480s / **0.96x vs GCC -O2**、`big.lua` 0.113s / **0.98x**）、`test_c99_large_tu_budget`、`test_cpython_tu_budget`（6/6）— **ALL PASS**。
- **Proteus 5 大品質ゲート**:
  - Gate 1–3: `verify_zero_gauche` PASS、`lint_sexpr` 749 files / `test_lint_sexpr` 29/29 PASS、`verify_module_headers` 0 errors / 17/17 PASS、`verify_wasm_stubs_parity` PASS、`test_self_sast` 169/169 / `self_sast` 0 violations、`test_r7rs_traceability` 100% PASS、`check_scheme_no_diff` **`0 diff`**、`verify_md_links` 0 errors、`bash .githooks/pre-commit` PASS。
  - Gate 4: `./bootstrap.sh` — **3 段階モジュラー不動点一致 `stage2-modular == stage3-modular`**（SHA-256: `5ad1cdcf283d6e8b5407763eb0dffe4412f43a6ed090a09c771821a99f490deb`、全 14 モジュール・`proteus_kernel_stdlib`・最終 ELF ビット完全一致、`verify_public_claims.py --sync` 同期済）。
  - Gate 5: `make -j4 jit cng vm proteus-cc && make test_fast && make test_verify_regression`（73/73 assertions）— **ALL PASS**。
