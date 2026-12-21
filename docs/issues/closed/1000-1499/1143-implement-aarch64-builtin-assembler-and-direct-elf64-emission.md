---
ID: 1143
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] AArch64 (ARM64) 内蔵アセンブラ ＆ Zero-toolchain 直接 ELF64 バイナリ出力の実装 (ID: 1143)

## 1. 概要 / Summary
現在 x86-64 バックエンドは [`144a_x86_assembler.scm`](../../../../src/backends/x86_64/144a_x86_assembler.scm) と [`elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm) により外部 `as` / `ld` 非依存の直接 ELF64 バイナリ出力を達成しているが、AArch64 バックエンドは以下の 3 点で外部ツールチェーン（`aarch64-linux-gnu-as` / `ld`）に依存している。

1. **AArch64 内蔵アセンブラ未実装**: [`150_backend_aarch64.scm`](../../../../src/backends/aarch64/150_backend_aarch64.scm) は 65 種の ARMv8.1-A 固定長 32-bit 命令ニーモニックおよび 13 種の GNU アセンブラディレクティブをテキスト `.s` として出力するのみ。
2. **ELF64 ビルダー／静的リンカの x86-64 固定**: [`elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm) の 3 つのヘッダライタ（`elf64-write-ehdr!`・`elf64-write-rel-ehdr!`・`elf64-write-ehdr-ex!`）が `e_machine = EM_X86_64 (62)` をハードコードしており、`link-elf64-relocatable-objects` も `R_X86_64_*` 再配置のみ対応している。
3. **CLI ターゲット指定の上書き**: [`driver.scm`](../../../../src/driver/driver.scm) は `--target=aarch64 --target-elf` を同時指定すると `--target-elf` が x86-64 向け `'elf` で上書きしてしまう。

本 Issue では Pure Scheme 製の AArch64 2パス内蔵アセンブラ（[`154a_aarch64_assembler.scm`](../../../../src/backends/aarch64/154a_aarch64_assembler.scm)）と直接 ELF64 エミッタ（[`154_backend_aarch64_elf.scm`](../../../../src/backends/aarch64/154_backend_aarch64_elf.scm)）を実装し、[`elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm)（`e_machine = EM_AARCH64 (183)` / `R_AARCH64_*` 再配置・異アーキテクチャ混在リンク拒否）および [`driver.scm`](../../../../src/driver/driver.scm)（`--target=aarch64 --target-elf` / `--target=aarch64-elf` / `--target=aarch64-obj`）と接続して、Zero-toolchain の AArch64 静的 ELF64 / ET_REL `.o` 生成を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 (型付き機械語 LIR・2層 Dialect 分離・ABI ＆ 多重ターゲットバックエンド)](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-31 (Zero-libc / Freestanding Pure Scheme ベアメタルランタイム)](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [REQ-01 (REQ-FR-03, REQ-NFR-01)](../../../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm) — 既存 `.s` 出力を維持しつつ、`with-emit-line-sink` 経由の行キャプチャ互換性と決定論的ローカルラベル出力を保証。あわせて `make test_aarch64_qemu` で顕在化した既存の AArch64 標準ライブラリ生成不具合 4 件（`arm-emit-store` 整数即値、符号なし `jump-cond`、`mangle-gvar-label`、`__proteus_slow_*` 呼び出し判定、`.L_arm_unhandled_exn` の `JUMP26` 化）を修正。
- [x] [154a_aarch64_assembler.scm](../../../../src/backends/aarch64/154a_aarch64_assembler.scm) (新規) — 全 65 ニーモニック・13 ディレクティブ・`ldr Rd, =imm64` 展開・`:lo12:` 修飾子・`R_AARCH64_*` 再配置記録・2 引数 `arm64-asm-error` フェイルクローズ検査に対応する Pure Scheme 2 パス ARMv8.1-A アセンブラ（`assemble-aarch64-lines` / `assemble-aarch64-relocatable`）。
- [x] [154_backend_aarch64_elf.scm](../../../../src/backends/aarch64/154_backend_aarch64_elf.scm) (新規) — `144_backend_x86_elf.scm` に対応する Pass 154 エントリポイント（`emit-aarch64-elf`・`emit-aarch64-elf-obj`・`build-aarch64-elf-obj`・`assemble-and-build-aarch64-elf`）。
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) — `e_machine` 引数化（既定 `EM_X86_64=62` / AArch64 `EM_AARCH64=183`）による `ET_EXEC` / `ET_REL` ビルダー拡張、`elf64-parse-relocatable-object` での `EM_AARCH64` 受入、`link-elf64-relocatable-objects` での `R_AARCH64_*` 再配置適用と異種アーキテクチャ混在エラー検出（x86-64 出力は 100% 0-diff）。
- [x] [driver.scm](../../../../src/driver/driver.scm), [jit.scm](../../../../src/driver/jit.scm) — `--target=aarch64 --target-elf`（順不同）・`--target=aarch64-elf`・`--target=aarch64 -c` / `--target=aarch64-obj` の結線および `set-current-target-arch!` での `'aarch64` 正規化（`--target=aarch64` 単体は従来の `.s` 出力互換を維持）。
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm), [sources.mk](../../../../mk/sources.mk), [build.mk](../../../../mk/build.mk) — `154a_aarch64_assembler.scm` と `154_backend_aarch64_elf.scm` を `BACKEND_MULTI_TOOLS_PASSES` およびエントリへ登録。
- [x] [test_backend_aarch64.scm](../../../../tests/backend/test_backend_aarch64.scm), [test_aarch64_elf_e2e.sh](../../../../tests/backend/test_aarch64_elf_e2e.sh) (新規), [test_aarch64_qemu_regression.sh](../../../../scripts/test_aarch64_qemu_regression.sh), [test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile) — エンコーダ差分単体テスト（対 `aarch64-linux-gnu-as` / `objdump`）および `qemu-aarch64` 直接 ELF E2E テスト（`make test_aarch64_elf_e2e`）。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1143-implement-aarch64-builtin-assembler-and-direct-elf64-emission`

### 4.1 AArch64 固定長 32-bit 命令エンコード表 (`154a_aarch64_assembler.scm`)
[`150_backend_aarch64.scm`](../../../../src/backends/aarch64/150_backend_aarch64.scm) が出力する全 65 ニーモニックを以下の 6 ファミリに分けて ARMv8.1-A リトルエンディアン 32-bit ワードへエンコードする。

1. **データ処理（即値・レジスタ）**: `add`, `adds`, `sub`, `subs`, `cmp`, `neg`, `mov`（`movz`/`movn`/`movk`/`orr`/`add sp`）, `and`, `orr`, `eor`, `lsl`, `lsr`, `asr`, `mul`, `msub`, `smulh`, `sdiv`, `udiv`, `sxtb`, `sxth`, `sxtw`, `uxtb`, `uxth`, `cset`、および擬似命令 `ldr Rd, =imm64`（1〜4 命令の `movz`/`movn`+`movk` 列へ展開）。
2. **PC 相対アドレス・分岐**: `adrp`（`:lo12:` 修飾子付き `add`/`ldr`/`str` と組で解決）, `adr`, `b`, `bl`, `br`, `blr`, `ret`, `cbz`, `cbnz`, `b.<cond>`（`eq`, `ne`, `lt`, `le`, `gt`, `ge`, `lo`/`cc`, `ls`, `hi`, `hs`/`cs`, `mi`, `pl`, `vs`, `vc`）。
3. **ロード・ストア・ペア**: `ldr`, `ldrb`, `ldrh`, `ldrsb`, `ldrsh`, `ldrsw`, `str`, `strb`, `strh`, `ldp`, `stp`（符号付き unscaled `[-256, 255]`、スケール付き unsigned offset、pre-index `[Xn, #imm]!`、post-index `[Xn], #imm`、レジスタオフセット `[Xn, Xm{, lsl #s}]`、`:lo12:sym`）。
4. **システム・バリア・ARMv8.1-A アトミック**: `svc`, `mrs`/`msr`（`tpidr_el0`）, `dmb`（`ish`/`ishst`/`ishld`/`sy`）, `ldarb`, `casal`（LSE）。
5. **スカラー浮動小数点（`d0..d31` / `s0..s31`）**: `fmov`, `fadd`, `fsub`, `fmul`, `fdiv`, `fneg`, `fcmp`, `fcvt`, `fcvtzs`, `fcvtzu`, `scvtf`, `ucvtf`。
6. **ディレクティブ ＆ 数値ローカルラベル**: `.text`, `.rodata`, `.data`, `.bss`, `.section`, `.globl`, `.weak`, `.type`, `.align`, `.p2align`, `.asciz`/`.ascii`/`.string`, `.quad`/`.xword`, `.word`/`.long`, `.short`/`.hword`, `.byte`, `.zero`/`.space`、および数値ローカルラベル（`1:` / `1b` / `1f`）。

### 4.2 ELF64 `EM_AARCH64` (183) ＆ `R_AARCH64_*` リロケーション設計
1. **直接静的 `ET_EXEC` 出力**（`--target=aarch64 --target-elf` / `--target=aarch64-elf`）:
   - 2 パス解決により、バイナリ内部の `adrp`（4KB ページ差分 `(target_page - pc_page) >> 12` の signed 21-bit を `immlo[30:29]` と `immhi[23:5]` へ分割）、`:lo12:`（`target & 0xfff`）、`b`/`bl`（`(target - pc) >> 2` signed 26-bit）、`b.cond`/`cbz`/`cbnz`（`(target - pc) >> 2` signed 19-bit）、`.quad`/`.xword`（`target + addend`）を確定し、W^X 分離の `PT_LOAD` RX (`0x400000`) + RW (`0x600000`)、`e_machine = EM_AARCH64 (183)` の静的 ELF64 を直接生成する。
2. **再配置可能 `ET_REL`（`--target=aarch64 -c` / `--target=aarch64-obj`）＆ 静的リンカ対応**:
   - `elf64_builder.scm` に `EM_AARCH64 (183)` 向け以下の再配置タイプを追加する:
     - `R_AARCH64_ABS64 (257)`
     - `R_AARCH64_ADR_PREL_PG_HI21 (275)`
     - `R_AARCH64_ADD_ABS_LO12_NC (277)`
     - `R_AARCH64_LDST8_ABS_LO12_NC (278)`
     - `R_AARCH64_CONDBR19 (280)`
     - `R_AARCH64_JUMP26 (282)`
     - `R_AARCH64_CALL26 (283)`
     - `R_AARCH64_LDST16_ABS_LO12_NC (284)`
     - `R_AARCH64_LDST32_ABS_LO12_NC (285)`
     - `R_AARCH64_LDST64_ABS_LO12_NC (286)`
   - `link-elf64-relocatable-objects` は入力オブジェクト間の `e_machine` 一致を検査し、x86-64 と AArch64 の混在リンクをエラー拒否する。

### 4.3 CLI 結線 ＆ 後方互換性 (`driver.scm` / `sources.mk` / `compiler_entry.scm`)
- `--target=aarch64 --target-elf`（順不同）・`--target=aarch64-elf` → `'aarch64-elf`（直接静的 ELF64 出力、`-o <file>` 時は `chmod 0755`）。
- `--target=aarch64 -c` / `--target=aarch64 --emit-obj` / `--target=aarch64-obj` → `'aarch64-obj`（`EM_AARCH64` ET_REL `.o` 出力）。
- `--target=aarch64` 単体は従来通りテキスト `.s` 出力を維持。

### 4.4 セキュリティ脅威モデル (Threat Model)

| 脅威 / CWE | 攻撃面・発生箇所 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-190 / CWE-681** (Encoding Overflow / Truncation) | `imm26`・`imm19`・`adrp` 21-bit ページ差分・`imm12`・スケールオフセットのビット切り詰めによる誤分岐・不正コード生成 | 各フィールドの符号付き／符号なし範囲（`±128MB` / `±1MB` / `±4GB` / `0..4095`）およびアライメントを厳密検査し、範囲外は黙って切り詰めずフェイルクローズでエラー停止する。 |
| **CWE-125 / CWE-787** (Out-of-Bounds / Misaligned Patch) | 32-bit 命令パッチ時の境界外書込み・非 4-byte 整列、異種アーキテクチャ `.o` 混在リンク | `.text` 命令の 4-byte 整列を強制し、`patch_off % 4 == 0` かつ `patch_off + 4 <= text_len` を検証する。静的リンカは `e_machine` 不一致を即座に拒否する。 |
| **CWE-22 / CWE-78** (Path Traversal / Command Injection) | 出力パス指定および外部ツール呼び出し | 出力パスは `diagnostic-safe-output-path?` で検証し、直接 ELF パスでは外部シェル・`as`・`ld` を一切起動しない。 |
| **CWE-400** (Resource Exhaustion) | 不正な `.align`/`.p2align`/`.zero`/`.space` による巨大メモリ確保 | `.p2align` 指数上限（例: `<= 16`）、`.zero`/`.space` 確保上限、およびセクション総サイズ上限（`64MB`）を設ける。 |

### 4.5 セルフホスティング制約・非退行チェック
- [`scripts/lint_sexpr.scm`](../../../../scripts/lint_sexpr.scm) 準拠（2 引数 `+` / `*` / `append`、first-class `car` / `cdr` 回避、1 引数 `make-string`、Zero Gauche 依存、末尾位置スタック割り当てサンク回避）。
- 32-bit 符号なし AArch64 命令ワード（`0 .. 4294967295`）は Proteus 62-bit 符号付き fixnum 範囲内に収まるため、`modulo` / `quotient` ベースのポータブル整数演算でホスト・セルフホスト間のビット一致を保証する。
- x86-64 コード生成経路を変更しないため `make check_scheme_no_diff` は **0 diff** を維持する。

### 4.6 検証手順 (Verification Plan)
1. **エンコーダ単体テスト (`make test_aarch64`)**: 全 6 ファミリ命令のエンコード結果・範囲外オーバーフロー拒否・`aarch64-linux-gnu-as` / `objdump` との差分バイト比較。
2. **直接 ELF E2E テスト (`make test_aarch64_elf_e2e`)**:
   - [`test_aarch64_qemu_regression.sh`](../../../../scripts/test_aarch64_qemu_regression.sh) のコア言語スモーク 9 ケース（算術・`fib`・`write-string`・クロージャ・100k TCO ループ・`write-char`・`TPIDR_EL0` 例外・`call/cc`・ネスト `guard`）を **外部 `as`/`ld` を一切使わず** `bin/proteus --target=aarch64 --target-elf` で直接ビルド。
   - `aarch64-linux-gnu-readelf -h -l` で `EM_AARCH64` / `ET_EXEC` / W^X `PT_LOAD` を確認。
   - `qemu-aarch64` で実行し、終了コード・標準出力が外部 `as`/`ld` ビルドと 100% 一致することを検証。
   - `--target=aarch64 -c` で出力した `EM_AARCH64` ET_REL `.o` を `bin/proteus --ld` でリンクし、実行・一致および x86-64 `.o` との混在リンク拒否を検証。
3. **既存回帰 (`make test_aarch64_qemu`)**: 100% PASS。
4. **必須品質ゲート**: `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make test_fast`, `bash .githooks/pre-commit`。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `bin/proteus --target=aarch64 --target-elf`（および `--target=aarch64-elf`）が外部 `as`/`ld` なしで有効な AArch64 Linux 静的 ELF64 バイナリ（`EM_AARCH64`, `ET_EXEC`, W^X `PT_LOAD`）を出力できること。
- [x] `--target=aarch64 -c` / `--target=aarch64-obj` が有効な `EM_AARCH64` ET_REL `.o` を出力し、`bin/proteus --ld` で `R_AARCH64_*` 再配置リンクおよび x86-64 混在リンク拒否が動作すること。
- [x] 出力 ELF64 バイナリが `qemu-aarch64` 上でコア言語スモーク全 9 ケースについて既存 `--target=aarch64`＋外部リンカ版と同一結果（終了コード・stdout）で動作すること。
- [x] セキュリティ脅威モデル（CWE-190/681 範囲外エラー、CWE-125/787 整列・境界・`e_machine` 検査、CWE-22/78 パス検証＆外部プロセス非起動、CWE-400 サイズ上限）が実装・テストされていること。
- [x] `make test_aarch64`, `make test_aarch64_elf_e2e`, `make test_aarch64_qemu` がすべて PASS すること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make test_fast`, `bash .githooks/pre-commit` がすべて PASS すること。

---

## 6. 実装・検証結果サマリー

### 主な実装・修正点
1. **内蔵 Pure-Scheme AArch64 アセンブラ ＆ 直接 ELF64 エミッタ**:
   - [`154a_aarch64_assembler.scm`](../../../../src/backends/aarch64/154a_aarch64_assembler.scm)（新規）: ARMv8.1-A 2 パスアセンブラ、62-bit fixnum 安全演算、汎用論理ビットマスク即値エンコーダ、`ldr Rd, =imm64` / `=sym` リテラルプール、数値ローカルラベル（`1:` / `1b` / `1f`）、FP 命令（`fmov`/`fcvt`/`fcvtzs`/`fcvtzu` 含む）および CWE-190/681/125/400 フェイルクローズ検査（2 引数 `arm64-asm-error` / `with-arm64-asm-error-handler`）を実装。
   - [`154_backend_aarch64_elf.scm`](../../../../src/backends/aarch64/154_backend_aarch64_elf.scm)（新規）: `emit-aarch64-elf`, `build-aarch64-elf-to-file`, `build-aarch64-elf-obj`, `emit-aarch64-elf-obj` を実装。
   - [`elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm): `EM_AARCH64 (183)` 対応の `ET_EXEC` / `ET_REL` ビルダー・自己完結 `elf64-arm64-patch-reloc-word`・`R_AARCH64_*` 再配置リンカおよび異種アーキテクチャ混在リンク拒否を実装。
   - [`driver.scm`](../../../../src/driver/driver.scm) / [`jit.scm`](../../../../src/driver/jit.scm): `--target=aarch64 --target-elf`（順不同）・`--target=aarch64-elf`・`--target=aarch64 -c` / `--target=aarch64-obj` を配線し、`set-current-target-arch!` で `'aarch64-elf` / `'aarch64-obj` / `'arm64` を `'aarch64` へ正規化（レジスタ割当の x86-64 誤適用を解消）。
2. **`make test_aarch64_qemu` 回帰で検出した既存 AArch64 バックエンド不具合修正**:
   - [`150_backend_aarch64.scm`](../../../../src/backends/aarch64/150_backend_aarch64.scm): `arm-emit-store` の整数即値展開（`0` → `xzr`、非 0 → `x17`）、符号なし条件分岐（`jb`/`jbe`/`ja`/`jae` 等 → `lo`/`ls`/`hi`/`hs`）、`%global-ref`/`%global-set!` での `mangle-gvar-label` 統一、`arm-call-or-jump-inst?` からの `__proteus_slow_*` 除外および Rule 2 の `x7` 即値範囲ガード、`.L_arm_unhandled_exn` への長距離分岐の `JUMP26` 化（`cbnz x3, 2f; b .L_arm_unhandled_exn; 2:`）。
   - [`build.mk`](../../../../mk/build.mk): `build/proteus_stdlib_aarch64.s` 生成時に `build/proteus-modular` を優先使用するよう高速化。
   - [`test_aarch64_qemu_regression.sh`](../../../../scripts/test_aarch64_qemu_regression.sh): `run_proteus_compiler` が `build/proteus-modular` を優先使用し、`gosh` フォールバック時にも必要なモジュール読み込みフラグを付与するよう修正。

### 検証結果
- `make lint_sexpr`: **PASS** (536 files balanced)
- `make test_lint_sexpr`: **PASS** (27 tests)
- `make verify_zero_gauche`: **PASS**
- `make test_r7rs_traceability`: **100% PASS** (168 `.sld`, 67 `.scm`)
- `make check_scheme_no_diff`: **PASS** (0 diff lines across 2 Scheme suites, baseline `1910ed3`)
- `make test_aarch64`: **65/65 PASS** (FP 命令エンコード 5 件・CWE-190/681/400 範囲外拒否 3 件含む)
- `make test_aarch64_elf_e2e`: **PASS**
  - Part A: **66/66** ARMv8.1-A 命令が `aarch64-linux-gnu-as` とビット完全一致
  - Part B: **9/9** Zero-toolchain 直接 ELF64 QEMU Smoke Suite PASS（外部 `as`/`ld` ゼロ）
  - Part C: `EM_AARCH64` `ET_REL` + 内蔵 `--ld` → QEMU exit `55`、異種アーキテクチャ（x86-64 / AArch64）混在リンク拒否（exit `1`）
- `make test_aarch64_qemu`: **206/206 PASS** (0 Failures)
  - Suite 1/3 AArch64 AOT Native Smoke Suite: **9/9 PASS**
  - Suite 2/3 Synapse Concurrency Runtime Suite: **71/71 PASS**
  - Suite 3/3 R7RS Standard & Features Suite (`values` 17 + `char` 109): **126/126 PASS**
- `./bootstrap.sh`: **SUCCESS** (全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・最終 ELF ビット完全一致)
  - `stage2-modular == stage3-modular` SHA-256: `b173971725f249036df9f54bdb2e5ef9087e8c0a63dc67346619708ea993aa2c`
- `make -j4 jit cng vm`: **PASS** (`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm`)
- `make test_fast`: **PASS**
- `bash .githooks/pre-commit`: **PASS**
