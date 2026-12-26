---
ID: 1258
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] CPython 3.12 Phase P2: GNU ビルトイン・_Atomic 暗黙 RMW 降下・fn-ptr⇄void*/[0] 互換およびドライバ互換拡張 (ID: 1258)

## 1. 概要 / Summary
CPython 3.12.12（Mode A: 155 C TU）で頻出する GNU ビルトイン関数、C11 `_Atomic T` 暗黙ロード／ストア／RMW 降下、および **Phase P0 実測で確定した最大ブロッカー 3 件** を解消し、`proteus-cc` を `./configure` からコア TU コンパイルまで実運用可能にする。

### 対象スコープ（5 領域）
1. **ドライバ self-exec フォーク爆弾修正（`configure` 120s タイムアウト根本原因）**
   - `src/driver/c_driver.scm` `%c-drv-find-host-cc` が環境変数 `CC` を無検証で採用するため、`CC=bin/proteus-cc ./configure` のリンク確認（`conftest.c`）で `proteus-cc` が自分自身を再帰起動する（CWE-674 / CWE-400）。
   - `PROTEUS_HOST_CC` を優先し、`CC` の basename が `"proteus-cc"` を含むか `command-line` の `argv[0]` と一致する場合は拒否して `/usr/bin/cc` → `/usr/bin/gcc` → `"cc"` にフォールバックする。
2. **POSIX 関数ポインタ ⇄ `void*` 互換（30 TU）＆ glibc `[0]` ゼロ長配列（9 TU）の互換ゲート**
   - `-std=c11`（`c99-gnu-extensions-enabled? == #f`）時に拒否されていた関数ポインタ ⇄ `void*` 代入・初期化・`==`/`!=` 比較、および glibc 由来 `[0]` ゼロ長配列（例: `Modules/_io/fileio.c:9963 unsigned char f_handle[0];`）を解消。
   - 厳格 C99 単体テストを壊さないよう既定 `#f` の `*c99-posix-compat*` を新設し、`c_driver.scm` で `(and (not (c-drv-pedantic-errors? opts)) (or (c-drv-gnu-ext? opts) (memq (c-drv-c-std opts) '(c11 gnu11))))` のときのみ有効化。
3. **GNU ビルトイン関数と `*cpp-supported-builtins*` 同期**
   - `__builtin_clz{,l,ll}`, `__builtin_ctz{,l,ll}`, `__builtin_popcount{,l,ll}`, `__builtin_bswap{16,32,64}`, `__builtin_unreachable`, `__builtin_constant_p`, `__builtin_types_compatible_p`, `__builtin_{add,sub,mul}_overflow` を実装し、`*cpp-supported-builtins*` へ全 18 件を登録。
4. **C11 `_Atomic T` 修飾型・`<stdatomic.h>` ＆ 暗黙 load/store/RMW 降下**
   - `stdatomic.h`（ファイル＆`preprocessor.scm` 組み込みミラー）を `typedef _Atomic <T> atomic_<T>;` に更新し、`(atomic inner-ty)` 表現・`c-strip-atomic`・`%c99-lvalue-conv` 分離により暗黙 load / store / 複合代入 / `++`・`--` / CAS ループを実装。
5. **ドライバ互換フラグ追加（`src/driver/c_driver.scm`）**
   - 既受理の `-rdynamic`, `-fwrapv`, `-fvisibility=*`, `-fno-*` に加え、`-pedantic`, `-pedantic-errors`（PCH シグネチャ `c99-pch-opts-v3` 反映）, `-fexcess-precision={standard,fast,16}`（Fail-Closed `C99-DRV-002`）を追加。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-49 Proteus CPython 3.12 (C11) コンパイル設計書（Phase P0 実測ベースライン）](../../../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md)
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1256 (Phase P0: ベースライン実測・ギャップ台帳化)](./1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)
  - [Issue #1257 (Phase P1: C11 中核構文・意味解析拡張)](./1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)
- 後続 Issue:
  - [Issue #1259 (Phase P3: コア `libpython` ＆ `python` 実行ファイルビルドと基本回帰実証)](../../1259-cpython-phase-p3-core-libpython-build-and-regression.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm)
- [x] [stdatomic.h](../../../../src/frontends/c99/include/stdatomic.h)
- [x] [c99.peg](../../../../src/peg/grammars/c99.peg)
- [x] [parser.scm](../../../../src/frontends/c99/parser.scm)
- [x] [generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm)
- [x] [c_lang.scm](../../../../src/frontends/c99/c_lang.scm)
- [x] [type_layout.scm](../../../../src/frontends/c99/type_layout.scm)
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm)
- [x] [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)
- [x] [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm)
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)
- [x] [backend_lang.scm](../../../../src/backends/common/backend_lang.scm)
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)
- [x] [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm)
- [x] [154a_aarch64_assembler.scm](../../../../src/backends/aarch64/154a_aarch64_assembler.scm)
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)
- [x] [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)
- [x] [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)
- [x] [test_c99.mk](../../../../mk/test_c99.mk)
- [x] [test_c99_c11_p2.scm](../../../../tests/c99/test_c99_c11_p2.scm)
- [x] [test_c99_c11_p2.sh](../../../../tests/c99/test_c99_c11_p2.sh)

---

## 4. セキュリティ / 脅威分析 (Threat Analysis)
- **CWE-674 / CWE-400（Self-Exec Fork Bomb）**: `%c-drv-self-cc-path?` で `proteus-cc` basename および `command-line` `argv[0]` を拒否し、`CC=./bin/proteus-cc` 環境下でも 10s 以内に正常終了することを実証。
- **CWE-78（OS Command Injection）**: `PROTEUS_HOST_CC` / `-fexcess-precision=*` / `-pedantic` を `c99-safe-cli-arg?` / `c99-assert-safe-arg!` で検証し、不正値を `C99-DRV-002` で Fail-Closed 拒否。
- **CWE-190（Integer Overflow）**: `__builtin_{add,sub,mul}_overflow` を全符号・幅・混在 64-bit 組合せで厳密実装（Portable C バックエンドの `%neg` における `INT64_MIN` 符号付き否定 UB も `(uint64_t)(0ULL - (uint64_t)x)` へ修正済み）。
- **CWE-758 / CWE-362（UB / Data Race）**: `clz`/`ctz(0)` を全 4 バックエンド + `<lir-vm>` で決定論的に `32`/`64` へ統一、`__builtin_constant_p` は副作用ゼロ、`_Atomic` 禁止型（`void`/配列/関数）を Fail-Closed 拒否、4 スレッド `pthread` 競合テストで欠損 0（`600000` 完全一致）。

---

## 5. 実装中に発見・修正した実バグ
1. `c99_lower_mir.scm` `c-overflow-op`: 4 引数 `%udiv` が `%rax`/`%ret` を破壊していたため、`%udiv` 前に `%ret` を `r-si` に退避・復元するよう修正（`o11`/`o18`/`o19` で検出）。
2. `c99_lower_mir.scm` `c-overflow-op`: `%set-boolean` が Scheme タグ付き真偽値（`#f=47`/`#t=111`）を出力する仕様のため、C の `0`/`1` を出力する `emit-set-cond-01!` に置換。
3. `160b_c_isel.scm` `%neg`: `(uint64_t)(-(int64_t)reg)` が `INT64_MIN` で UBSan トラップを起こしていたため、UB フリーの `(uint64_t)(0ULL - (uint64_t)reg)` に修正。
4. `sema.scm` `%c99-init-positional-subobject!`: `c-scalar-type?` 判定で `c-strip-atomic` が抜けており `_Atomic` メンバ／配列要素の初期化子が拒否されていた不具合を修正。
5. `lir_semantics.scm`: `%c-bitop`/`%c-unreachable` の `:category` を正規名（`arithmetic-logic` / `control-flow`）に修正。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_c99_c11_p2` が 100% PASS（Unit **21/21**、E2E **10/10**：GNU ビルトイン・23 ケースオーバーフロー行列 GCC 一致・Portable C UBSan 一致・`clz/ctz(0)==32/64`・4 スレッド `pthread` **`counter=600000`**・`-std=c99 -pedantic-errors` 拒否）
- [x] `CC=./bin/proteus-cc` で `%c-drv-find-host-cc` が自己再帰起動しないことを検証し、CPython 3.12 `./configure` が `checking whether the C compiler works... yes` を通過
- [x] 実 CPython 3.12.12 Mode A（155 C TU）で **`146/155` PASS (94.2%) / `5` FAIL / `4` TIMEOUT**（Wall: `238.73s`、P0 `102/155` から **+44 TU**、`C99-SEMA-003`・`C99-SEMA-005` は **0 件**、目標 `145+/155` 達成）
  - 残存 5 FAIL: `Python/pystate.c`（TLS: `#1260`）、`Python/perf_trampoline.c`（`void* - void*`）、`Modules/faulthandler.c`（`rlimit64*` vs `rlimit*`）、`Modules/getpath.c` / `Python/frozen.c`（生成済み frozen ヘッダ不在）
  - 残存 4 TIMEOUT: `Parser/parser.c`, `Objects/unicodeobject.c`, `Python/dynload_shlib.c`, `Modules/posixmodule.c`
- [x] 既存 C99 / Gauche / Lua 回帰 10 スイート全件 PASS:
  - `test_c99_c11_core`: **33/33 + 14/14**
  - `test_c99_gauche_g1_compat`: **PASS + 26/26**
  - `test_c99_funcptr_and_switch_cfg`: **28/28**
  - `test_c99_lua_idioms`: **20/20**
  - `test_c99_bounds_sanitizer`: **106/106 + Lua 5.4.7 フル 33 TU `all.lua` (`final OK !!!`)**
  - `test_c99_pch_opt`: **28/28 + 18/18**（100% bit-identical）
  - `test_c99_gnu_ext`: **22/22 + native freestanding exit 42**
  - `test_c99_stdlib_headers`: **PASS**
  - `test_c99_parse_sema_standalone`: **16/16**（ELF 境界リーク 0 件、`proteus-compiler.wasm` `9,656,838 B` / `9.21 MiB < 10 MiB`、`proteus-cc.wasm` `6,529,420 B` / `6.23 MiB`）
  - `test_c99_generated_parser_freshness`: **PASS**
- [x] バックエンド整合ゲート＆0 diff 検証全件 PASS:
  - `test_backend_opcode_conformance`: **SSOT 119 opcodes**（`x86_64 114/119`, `c 110/119`, `wasm 102/119`, `aarch64 110/119`、新規 deferred 0 件）
  - `test_backend_4way_diff`: **24/24 + 負例 3/3**
  - `test_c_ubsan_diff`: **6/6**（GCC & Clang UBSan clean）
  - `test_aarch64_b3`: **PASS**
  - `test_lir_verifier`: **79/79**
  - `make check_scheme_no_diff`: **0 diff**（baseline=`0d8e983`）
- [x] 必須品質ゲート全件 PASS:
  - `make verify_zero_gauche` PASS / `make lint_sexpr` **682 files** PASS / `make test_lint_sexpr` **27** PASS / `make test_r7rs_traceability` **196 `.sld` + 86 `.scm`** PASS
  - `./bootstrap.sh`: **`stage2-modular == stage3-modular`**（SHA-256: `c2e08948f9cc22736a9cced41c34abc311f5aec43d87b1a215b775c1b91e6ff0`、全 14 モジュール + `proteus_kernel_stdlib.{s,o}` 完全一致、smoke test `42`）
  - `make -j4 jit cng vm proteus-cc`: **PASS**
