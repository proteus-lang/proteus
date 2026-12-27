---
ID: 1285
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Scheme Backend Phase S1: LIR 全 120 オペコード網羅・C99 フル互換（構造体/FP/関数ポインタ/call/cc setjmp/TLS/libc シム）・Polyglot 混在対応 (ID: 1285)

## 1. 概要 / Summary
[DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.6 Scheme バックエンド・Phase S1）として、Phase S0（[Issue #1284](./1284-scheme-backend-s0-prototype-letrec-cfg-and-linear-memory.md)）のプロトタイプを拡張し、SSOT LIR 全 120 オペコードの網羅と C99 / Polyglot 混在モジュールの完全互換を実現した。

- **LIR オペコード網羅率の定量引き上げ**:
  - `src/lir/lir_semantics.scm` SSOT **120** オペコードに対し、Phase S0 の **73/120**（`%inline-asm` Fail-Closed 含む）から、残余 **38** オペコード（FP/SSE2 **23**・C11 Atomics **6**・GNU Bitop **1**・Scheme 例外/継続/多値/Syscall **8**）を追加実装し、**111/120（deferred 9、Portable C / AArch64 と完全同水準）** を達成した。
  - [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py) に第 5 バックエンド `"scheme"` を登録し、Fail-Closed 双方向ラチェット（`unexpected_missing == 0`, `stale_allowlist == 0`）を常時維持した。
- **C99 フル互換 ＆ Polyglot 混在対応**:
  - 構造体/配列/過大アライメント、純 R7RS-small ビット演算＋算術による IEEE-754 浮動小数点（Proteus ソフトウェア浮動小数点環境でも厳密 NaN/Inf/-0.0 再現）、関数ポインタテーブル、`call/cc` による `setjmp`/`longjmp`、`.tdata`/`.tbss` TLS ＆ 逐次 RMW Atomics、純 Scheme libc/libm シム、C99 メタ句（`aliases` / `weak-fns` / `weak-data` / `top-asm` Fail-Closed）、複数 TU マージ、および `(lang scheme)` / `(lang c99)` Polyglot 混在ディスパッチを仕上げた。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 (§5.6 Scheme バックエンド)](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 実行可能形式意味論・参照 VM ＆ 翻訳検証設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-14 (Polyglot FFI)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 前提 Issue:
  - [Issue #1284 (Phase S0 プロトタイプ実装)](./1284-scheme-backend-s0-prototype-letrec-cfg-and-linear-memory.md)
  - [Issue #1269 (Polyglot F0-b 関数単位ディスパッチ)](./1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)
  - [Issue #1272 (LIR オペコード網羅契約ゲート)](./1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)
- 後続 Issue:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](../../1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](../../1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)
- [x] [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)
- [x] [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py)
- [x] [test_backend_opcode_conformance.scm](../../../../tests/backend/test_backend_opcode_conformance.scm)
- [x] [test_polyglot_dispatch.scm](../../../../tests/compiler/test_polyglot_dispatch.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)（`c99-merge-lir-programs` 既存実装で `weak-fns`/`weak-data`/`aliases` 保持を確認）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（参照仕様: IEEE-754・`setjmp`/`longjmp`・libc シム）
- [x] [test_scheme_backend_s1.scm](../../../../tests/backend/test_scheme_backend_s1.scm) / [test_scheme_backend_s1.sh](../../../../tests/backend/test_scheme_backend_s1.sh)

---

## 4. セキュリティ脅威モデル ＆ 制約事項 / Security Threat Model & Constraints

| CWE / 制約 | 脅威・リスク | 対策方針 |
| :--- | :--- | :--- |
| **CWE-94 / CWE-116** | 識別子・文字列・インライン asm による任意 S 式注入 | `scheme-sanitize-ident` / `scheme-escape-string` を維持。`%inline-asm` および C99 メタ句 `top-asm` は Fail-Closed 拒否。 |
| **CWE-119 / CWE-125 / CWE-787** | ポインタ・libc シム・Atomic 操作での NULL 参照 / 境界外 R/W | 全 load/store・Atomics・`memcpy`/`memmove`/`memset`/`strcpy`/`snprintf` で NULL ガード `[0, 4096)` ＋ 上限境界チェックを強制。 |
| **CWE-415 / CWE-416** | `free` / `realloc` の二重解放・不正解放・UAF | `malloc`/`calloc`/`realloc`/`free` にチャンク管理テーブル（head/live/freed 状態追跡）と `*scm-freed-ranges*` を持たせ、double-free / invalid-free / UAF をトラップ。 |
| **CWE-190** | 整数幅乖離・`calloc` 乗算オーバーフロー・FP→整数変換 UB | 整数幅マスク正規化、`calloc` の `nmemb * sz` オーバーフロー検査、`%fptosi`/`%fptoui` の NaN・範囲外入力の `0x8000000000000000` 飽和。 |
| **CWE-704** | 不正 `jmp_buf`・未解決 `weak-fns` 呼出・Polyglot 状態汚染 | `longjmp` で `jmp_buf` マジック・`env_addr`・`saved_rsp` を検証。未解決 `weak-fns` 呼出を Fail-Closed トラップ。`backend-with-fn-c-tu` は `guard` 例外安全復元。 |
| **CWE-284 / CWE-78** | `%syscall` 経由の任意ホストシステムコール実行 | stdout/stderr `write`（fd 1/2）および `exit`/`exit_group` のみ許可し、その他のシステムコールは `scm-unimpl-slow!` で Fail-Closed 拒否。 |
| **CWE-400** | 過大なメモリ確保・`jmp_buf` 枯渇・フォーマット展開暴走 | リニアメモリ上限（デフォルト `4 MiB`）、`jmp_buf` プール上限（`1024` スロット）、`printf`/`snprintf` フォーマット展開長上限（`65536`）を強制。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1285-scheme-backend-s1-full-opcodes-and-c99-compat`

1. **GPR / FPR / 関数ローカル `vregs` 分離**: 共有 `regs`（16 GPR）・`fregs`（16 XMM/FPR、IEEE-754 生 `u64` ビット列）・関数ローカル `(let ((vregs (make-vector N 0))) ...)` へ分離し、関数呼出・`setjmp`/`longjmp` 越しのエイリアシングを解消。
2. **純 R7RS-small IEEE-754 ＆ 残余 38 LIR オペコード実装**:
   - `cond-expand (proteus ...)` で `scm-u64`/`u32`/`u16`/`u8` を `bitwise-and` 化し、`scm-clz-n`・`scm-bswap64`・`scm-store-u64!`・FP コーデックを `scm-shr`/`scm-shl`/`scm-band` 化（`proteus-boot --target=elf` の bignum `quotient`/`modulo` 既知不具合を回避）。
   - `scm-f64-nan?` / `scm-f64-inf?` / `scm-f64-zero?` の純ビット判定により、Proteus ソフトウェア浮動小数点とハードウェア binary64 の双方で IEEE-754 `NaN`/`Inf`/`-0.0` を厳密一致化。
   - FP/SSE2（23）・C11 Atomics（6）・GNU Bitops（1）・例外/継続/多値/Syscall（8）を全実装。
3. **`call/cc` `setjmp`/`longjmp`・libc/libm シム・軽量ツリーシェイク**: `*scm-jmp-pool*`（1024 スロット）＋CWE-704 検証、チェック付きヒープ/メモリ/文字列/変換/`qsort`/`bsearch`/`printf`/`snprintf`/`sprintf`/`vsnprintf`/`vsprintf`/`errno`/基本 `libm` シムを条件付き出力。
4. **データ整列・TLS・C99 メタ句・Polyglot 統一文字列レイアウト**:
   - `[8-byte LE len][raw bytes][0]` の統一文字列レイアウト（Scheme `%str-ref` → `(+ base 3)`、C99 `%str-ref` → `(+ base 11)`［直後の `%sub 3` で `+8`］、C99 `%global-addr`/`%code-ref`/再配置 → `(+ base 8)`）。
   - `.rodata`/`.data`/`.bss` および連続 `.tdata`/`.tbss` TLS 領域の明示アライメント反映、`aliases`/`weak-fns`/`weak-data` 対応、`top-asm` Fail-Closed。
5. **第 5 バックエンド `"scheme"` 登録＆S1 テストスイート構築**: `verify_backend_opcode_conformance.py`、`test_backend_opcode_conformance.scm`、`test_polyglot_dispatch.scm`、`test_scheme_backend_s1.{scm,sh}`、`mk/test_compiler.mk` を更新・追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_backend_opcode_conformance` が第 5 バックエンド `"scheme"`（`111/120`, deferred 9, `unexpected_missing=0`, `stale_allowlist=0`, 単体 9/9 + 負例 3/3）を含め全件 PASS すること
- [x] `make test_scheme_backend_s1` および `make test_scheme_backend_s0` が単体・E2E（構造体・FP・関数ポインタ・`setjmp`/`longjmp`・TLS/Atomics・GNU bitops・libc/stdarg・複数 TU・Polyglot 混在・セキュリティ負例トラップ）で `<lir-vm>` / ネイティブ出力と 100% 一致し全件 PASS すること
- [x] `make test_polyglot_dispatch`・`make test_backend_common_shared`・`make check_scheme_no_diff`（0 diff）が PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` が PASS し、新規・更新ファイルの `SAST-SELFHOST-*` 新規警告が 0 件であること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2 == stage3` ビット完全一致）および `make -j2 bin/proteus bin/proteus-cc bin/proteus-vm jit cng` が PASS すること

---

## 7. 検証結果（2026-12-27）
- **静的ゲート**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（689 ファイルバランス確認・27 ユニットテスト）
  - `make test_r7rs_traceability`: **100% PASS**（196 `.sld`・86 `.scm`）
- **LIR オペコード網羅契約ゲート**:
  - `make test_backend_opcode_conformance`: **PASS**（単体 **9/9** + 負例 **3/3**）
  - SSOT 120 マトリクス: `x86_64 115/120 (deferred 5)`, `c 111/120 (deferred 9)`, `wasm 103/120 (deferred 17)`, `aarch64 111/120 (deferred 9)`, **`scheme 111/120 (deferred 9)`**
- **Scheme Backend S0 / S1・共通基盤・Polyglot 回帰**:
  - `make test_scheme_backend_s0`: **PASS**（単体 **17/17**・E2E **36/36**）
  - `make test_scheme_backend_s1`: **PASS**（単体 **17/17**・E2E **38/38**）
    - `c99/struct_union_align` (`120`), `c99/fp_ieee_libm` (`7.0 3.5 7.5 0 1 0 -7 42 1`), `c99/fnptr_qsort_bsearch` (`37:3,7,12,19,42,88:3`), `c99/setjmp_longjmp` (`inner=1 stage=2 outer=77 stage=2`), `c99/tls_and_atomics` (`10 15 12 0 20 1 50 123`), `c99/gnu_bitops` (`15 5 2 23 3 2 3412 78563412 807060504030201`), `c99/libc_stdarg` (`hi-world:0042:FF:-19|20|0|0|world|0|55|13|8`), `c99/multi_tu` (`multi=39`, `rc=39`), `polyglot/mixed` (`poly-ok42`) — 全件 `bin/proteus-vm` ＆ `bin/proteus-boot --target=elf` 完全一致
    - セキュリティ負例トラップ: `invalid-jmp_buf`, `double-free`, `use-after-free`, `calloc-overflow`（4/4 `rc=1`）
  - `make test_polyglot_dispatch`: **39/39 PASS**（Group 6 Scheme バックエンド混在 TU 含む）
  - `make test_backend_common_shared`: **51/51 PASS**
  - `make check_scheme_no_diff`: **0 diff lines**（baseline `21ed7f4`）
- **3 段階セルフホスティング不動点**:
  - `JOBS=2 ./bootstrap.sh`: **PASS**（全 14 モジュール + `proteus_kernel_stdlib` `.s`/`.o` + 最終 ELF ビット完全一致）
  - `stage2-modular == stage3-modular` SHA-256: `2209f468b955cd0666fa60885293ecf04884e0addd913b06333feb553c94f7fb`
  - `bin/proteus-boot`: `11,737,840` B、`src/backends/scheme/*` の `SAST-SELFHOST-*` 新規警告 `0` 件
- **全ツール再ビルド**:
  - `make -j2 build/compiler_passes.scm bin/proteus bin/proteus-cc bin/proteus-vm jit cng`: **PASS**
