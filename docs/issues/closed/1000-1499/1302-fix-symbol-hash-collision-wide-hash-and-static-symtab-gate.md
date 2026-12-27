---
ID: 1302
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-27
---

# [BUG/SEC] 24-bit DJB2 シンボルハッシュ衝突の抜本解消（47-bit 素数多項式ハッシュ化）＆ 4 層 Fail-Closed .proteus_symtab 衝突検出ゲート (ID: 1302)

## 1. 概要 / Summary
実バイナリ監査の結果、`proteus_symtab_sec` 内に以下の実衝突が発生していることが判明した。

- 修正前:
  - `bin/proteus`: `entries=12569`, `unique_ids=6090`, `unique_names=6113`, **衝突 `23` 件**
  - `bin/proteus-cc`: `entries=11599`, `unique_ids=5302`, `unique_names=5330`, **衝突 `28` 件**（`sz`/`u8`, `dst`/`f32`, `cl`/`e*`, `bs`/`d1`, `bt`/`d2`, `bv`/`d4`, `bx`/`d6`, `bsr`/`d30`, `bss`/`d31`, `vr`/`x0`, `vs`/`x1`, `%dx`/`%f6`, `movsxd-half`/`sixth`, `str`/`u40` 等）
  - `bin/proteus-vm`: `entries=2686`, `unique_ids=2309`, `unique_names=2310`, **衝突 `1` 件**（`bs`/`d1`）
- 修正後（47-bit 素数多項式ハッシュ移行＋Stage 3 クリーンシード昇格＋全ビルド再生成）:
  - `build/stage3_*.o` (`15` objs): `entries=9707`, `unique_ids=4445`, `unique_names=4445`, **衝突 `0` 件**（旧 24-bit シードが衝突で畳み込んでいた **22 シンボル**を完全回復：`4423` → `4445`）
  - `bin/proteus`: `entries=12569`, `unique_ids=6113`, `unique_names=6113`, **衝突 `0` 件**
  - `bin/proteus-cc`: `entries=11599`, `unique_ids=5330`, `unique_names=5330`, **衝突 `0` 件**
  - `bin/proteus-vm`: `entries=2686`, `unique_ids=2310`, `unique_names=2310`, **衝突 `0` 件**
  - `bin/proteus-cng`: `entries=12569`, `unique_ids=6113`, `unique_names=6113`, **衝突 `0` 件**
  - `build/proteus_stdlib_gc.o`: `entries=1156`, `unique_ids=1156`, `unique_names=1156`, **衝突 `0` 件**

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [helpers.scm](../../../../src/core/helpers.scm) — 47-bit `symbol-hash-str`, Layer 1 `check-symbol-id-collision!`, `intern-symbol`, `reset-label-caches!`
- [x] [string.scm](../../../../lib/core/string.scm) — 47-bit `%symbol-hash-str`, `string->symbol` リプローブ, Stage-1 ブートストラップ移行シード (`%seed-static-symtab-once!`)
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) — Layer 2 `elf64-read-cstr-bounded` / `elf64-verify-symtab-collisions!`（リンク時クロス TU 検証）
- [x] [wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm) — Layer 3 `proteus.symtab` マージ時衝突検出
- [x] [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm) — `%df-norm-type` 暫定回避を撤去
- [x] [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) — `%x86-reg8-str` コメント更新
- [x] [sources.mk](../../../../mk/sources.mk) / [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm) — `153_backend_aarch64_peephole.scm` スタブ分離および未参照 `sbi.scm` / `nan_boxing.scm` / `value_tagging.scm` 除外（47-bit 定数化に伴う Wasm コードサイズ増を吸収）
- [x] [verify_symtab_collisions.py](../../../../scripts/verify_symtab_collisions.py) — Layer 4 独立静的監査スクリプト（`ET_EXEC`/`ET_DYN` + 複数 `ET_REL` + `--self-test`）
- [x] [test_symbol_hash_collision.scm](../../../../tests/compiler/test_symbol_hash_collision.scm) / [test_symbol_hash_collision.sh](../../../../tests/compiler/test_symbol_hash_collision.sh)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile) / [ci.yml](../../../../.github/workflows/ci.yml)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **DJB2 乗数欠陥（`* 33 + c`）による代数的衝突（主要因: `bin/proteus-cc` 27/28 件）**:
   乗数 `33` が印字可能 ASCII 幅（`95`）およびバイト幅（`256`）より小さいため、任意の 2 バイト組 `(a, b)` は法（modulus）のビット幅に関わらず `(a + 2, b - 66)` と代数的に完全衝突する（例: `'s'*33+'z' == 'u'*33+'8' == 3917`）。
2. **24-bit 法（`16777213`）の誕生日パラドックス（副因: `movsxd-half`/`sixth`）**:
   ユニークシンボル数 `N ≈ 6,113` において衝突確率が `P_coll ≈ 67%` に達していた。
3. **ビルド時・リンク時の静的衝突検出ゲートの欠如**:
   コンパイル時・ELF64 リンク時・Wasm32 リンク時・成果物監査時のいずれにも `proteus_symtab_sec` / `proteus.symtab` の衝突検証が存在せず、静かに実行時不整合へ移行していた。
   実際、初回 `bootstrap.sh` 移行時に旧 24-bit シードが `stage2_compiler_base_core.s` で `'u8` を `'sz`、`'f32` を `'dst` へ畳み込んでいた実害（22 シンボル消失）が Stage 3 で回復・証明された。
4. **脅威分析（CWE-20 / CWE-704）**:
   ELF 文字列読み出しには境界長上限（`max-len = 65536`）を設け CWE-400/CWE-125 を防御した。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `#1291` の `%df-norm-type`（本 Issue で撤去済み）。
* **恒久対策 (Permanent Fix)**:
  1. **47-bit 素数多項式ハッシュへの統一（ゼロ Bignum・自己ホスティング適合）**:
     - Seed: `2166136261` / Prime base: `10007`（`> 256`） / 47-bit Prime modulus: `140737488355213`（`2^47 - 115`） / 末尾長ミックス: `(modulo (+ (* h 10007) (+ len 1)) 140737488355213)`
     - 最大タグ付き ID `36,028,797,018,934,274 < 2^55 < 2^61 - 1`（符号ビット `0`、`%sar 6` 往復完全一致）。
  2. **Stage-1 ブートストラップ移行互換**:
     `lib/core/string.scm` の `%seed-static-symtab-once!` に旧 24-bit シード自動判定＋再シード分岐を追加し、クリーン 47-bit Stage 3 を `bin/proteus-boot` に昇格後、フル 3-stage `stage2-modular == stage3-modular` 完全一致に到達。
  3. **4 層 Fail-Closed 静的衝突検出ゲート（`SYMTAB-COLLISION-001`）**:
     - Layer 1: `helpers.scm`（`check-symbol-id-collision!`）
     - Layer 2: `elf64_builder.scm`（`elf64-verify-symtab-collisions!`）
     - Layer 3: `wasm_linker.scm`（`proteus.symtab` マージ検証）
     - Layer 4: `scripts/verify_symtab_collisions.py`（実バイナリ監査で旧 24-bit `build/proteus_kernel_stdlib_gc.o` 混入を即座に検知し、再ビルドを強制）

---

## 5. 検証結果 / Verification Results
- 3-Stage ブートストラップ: `stage2-modular == stage3-modular`, **SHA-256 `39cb1e95401cf33e31da602dbf0b4d49ba33310eee08b1bdd4faee6be6ce693a`**（新規 `SAST-SELFHOST-*` 警告 `0`）
- バイナリサイズ: `bin/proteus-boot` `12,052,520 B` / `bin/proteus` `25,965,936 B` / `bin/proteus-cc` `19,990,992 B` / `bin/proteus-vm` `9,955,176 B`
- Wasm サイズ: `build/proteus-codegen-preview.wasm` **`7,844,504 B`（`7.48 MiB < 7.50 MiB`, `imports=4`）** / `build/proteus-compiler.wasm` **`9,915,218 B`（`9.46 MiB < 10.00 MiB`, `imports=4`）**
- テスト結果:
  - `make verify_symtab_collisions`: self-test `4/4`, 全 4 バイナリ衝突 `0`
  - `make test_symbol_hash_collision`: ユニット **`34/34`**, E2E **`13/13`**（`proteus-vm` / `proteus-cng` / `proteus-boot` AOT / `proteus-cc --target=elf` / Portable C + GCC）
  - `test_polyglot_f1_f2`: **`16/16 + 8/8`**（`%df-norm-type` 撤去後）
  - `test_dual_mode_sld`: **`18/18 + 17/17`**
  - `test_c_derived_sld_factory`: **`40/40`**
  - `test_scheme_backend_s15`: **`21/21 + 39/39`**
  - `test_r7rs_aot`: **`923/923`** / `test_r7rs_jit_cng`: 全 4 エンジン **`923/923`**
  - `test_backend_5way_diff`: PASS
  - `test_elf_static_linker`: **`31/31` + E2E PASS** / `test_elf_sections_and_reloc`: **`80/80`** / `test_gc_sections_tree_shaking`: PASS
  - `test_proteus_codegen_preview_wasm_e2e`: **`5/5`** / `test_proteus_compiler_wasm_e2e`: **`12/12`** / `test_wasm_native_e2e`: **`4/4`** / `verify_wasm_stubs_parity`: `19/28/3 + 11` PASS
  - `verify_zero_gauche` / `lint_sexpr` (`695`) / `test_lint_sexpr` (`27`) / `test_r7rs_traceability` (`200` `.sld` / `86` `.scm`) / `test_verify_regression` (`73/73`) / `ci.yml` YAML: PASS

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `symbol-hash-str` / `%symbol-hash-str` が 47-bit 素数多項式ハッシュへ統一され、`%df-norm-type` 暫定回避が整理されていること
- [x] 4 層 Fail-Closed ゲート（Layer 1〜4）が実装され、全負例テストで `SYMTAB-COLLISION-001` 検出が PASS すること
- [x] `bin/proteus`, `bin/proteus-cc`, `bin/proteus-vm`, `bin/proteus-cng`, `build/stage3_*.o` に対する `verify_symtab_collisions` が衝突 `0` 件・正規 47-bit ハッシュ一致で PASS すること
- [x] 旧衝突 29 ペア＋2 文字 ASCII 全通り＋Unicode を含む `make test_symbol_hash_collision` が PASS すること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2 == stage3` ビット完全一致・新規 `SAST-SELFHOST-*` 警告 `0`）が PASS すること
- [x] `test_polyglot_f1_f2` / `test_dual_mode_sld` / `test_c_derived_sld_factory` / `test_scheme_backend_s15` / `test_r7rs_aot` / `test_r7rs_jit_cng` / `test_backend_5way_diff` / `test_elf_static_linker` / `test_elf_sections_and_reloc` / `test_gc_sections_tree_shaking` が PASS すること
- [x] Wasm ターゲット（`proteus-codegen-preview.wasm < 7.50 MiB`, `proteus-compiler.wasm < 10 MiB`, `test_wasm_native_e2e`, `verify_wasm_stubs_parity`）が PASS すること
- [x] `verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` / `test_verify_regression` / `check_scheme_no_diff` / `ci.yml` YAML / `pre-commit` が PASS すること
