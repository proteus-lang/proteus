---
ID: 1330
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] AArch64 バックエンド機能・最適化パリティ強化（`-fPIC` / `.so` / ELF TLS / 宣言的ピープホール・DAG スケジュール共通化 / NEON 接続） (ID: 1330)

## 1. 概要 / Summary

x86-64 バックエンドでは O1〜O3 最適化・ピープホール分割・C99 `-fPIC`・ELF 出力の高度化が進んでいる一方、AArch64 バックエンドには以下の機能・性能格差が残っていた。

- **リロケーション・共有ライブラリ / C11 ABI 機能**: [154a_aarch64_assembler.scm](../../../../src/backends/aarch64/154a_aarch64_assembler.scm)（L611–L678）が対応する `R_AARCH64_*` リロケーションは従来 `257/275/277/278/280/282/283/284/285/286` のみであり、`-fPIC`（`R_AARCH64_ADR_GOT_PAGE = 311` / `R_AARCH64_LD64_GOT_LO12_NC = 312`）、ELF TLS（`tpidr_el0` / `TLSLE` / `TLSIE` / `TLSDESC`）、および Computed Goto（`%blockaddr` / `%indirect-br`）が未完。また [c_driver.scm](../../../../src/driver/c_driver.scm) の PIC フラグも `*x86-fpic*` に固有化されていた。
- **ピープホール最適化規模**: [153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm)（367 行・4 ルールのみ）に `madd`/`msub`・冗長拡張除去・`adrp`+`add` / `movz`+`movk` 畳み込み・広域 `ldp`/`stp` ペア化・BB DAG スケジューラ（[143e_x86_sched.scm](../../../../src/backends/x86_64/143e_x86_sched.scm) 骨格共有）が未整備。
- **O4 NEON SIMD 接続**: [Issue #1300 (Phase O4)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md) の 128-bit `%v128-*` ベクトル LIR 命令の AArch64 NEON（`v0..v31`）降下・エンコードが未接続。

本 Issue では Apple Silicon / AWS Graviton / Arm64 サーバ・組込み環境での実戦投入に向け、AArch64 バックエンドの機能・最適化パリティを x86-64 水準へ引き上げた。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-12 コンパイラ最適化・パス分割アーキテクチャ](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 連携 Issue:
  - [Issue #1260 (CPython Phase P4: 動的 `.so`・ELF TLS・Computed Goto)](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
  - [Issue #1300 (最適化基盤 Phase O4: ループ展開・SLP 自動ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (最適化基盤 Phase O5: グラフ彩色・DAG スケジュール・宣言的ピープホール)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants

1. **CWE-125 / CWE-190/681（リロケーション範囲・アライメント検証）**: 新規 `R_AARCH64_*` パッチ（`299/311/312/541/542/549/550/551/562/563/564/569`）はすべて範囲・アライメント検査を強制し、違反時は Fail-Closed エラーとする。
2. **W^X / `0 TEXTREL`**: `-fPIC` 共有ライブラリ `.so` は `readelf -d` で `TEXTREL` が 0 件であることを必須とする。
3. **Wasm 予算保護**: [153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm) は引き続き `WASM_CODEGEN_PREVIEW_SRCS` から除外し、`build/proteus-codegen-preview.wasm` は `7,511,748 B`（`7.16 MiB < 7.50 MiB`）を維持。
4. **Scheme 差分不変条件**: `make check_scheme_no_diff`（`0 diff` vs `1fe8d07`）を維持。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [backend_driver.scm](../../../../src/backends/common/backend_driver.scm) / [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（`*x86-fpic*` → `*backend-fpic*` 共通化・エクスポート）
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)（`*backend-fpic*` 化、`--target=aarch64`/`arm64` 対応、`emit-aarch64` / `build-aarch64-elf-obj` 接続）
- [x] [backend_lang.scm](../../../../src/backends/common/backend_lang.scm)（`q0..q31`/`v0..v31`・GOT/TLS 修飾子・`madd`・NEON オペコード追加）
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)（GOT ロード・ELF TLS `TLSLE`/`TLSDESC`・Computed Goto・NEON `%v128-*` 命令選択、`%c-tls-addr` のレッドゾーン保護と `x17` 退避、`%capture-cc` 既存ネストリスト修正）
- [x] [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm)（GOT/TLS・`madd`・NEON GAS 出力、`.L*` ローカルラベルの `.globl`/`.weak` 抑止）
- [x] [153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm)（`madd`/`msub`・冗長拡張/マスク除去・`adrp`+`add-lo12`・`movz`+`movk`・広域 `ldp`/`stp` ペア化・共通 BB DAG スケジューラ接続、`(%mem base idx)`/`%mem-lsl`/`%pre`/`%post`/FP・SIMD の Fail-Closed ガード追加）
- [x] [154a_aarch64_assembler.scm](../../../../src/backends/aarch64/154a_aarch64_assembler.scm)（GOT/TLS リロケーション・`.tdata`/`.tbss`・`STT_TLS`・`madd`・NEON Q/V エンコード・`types-map` からの非エクスポート除外・CWE-125/190/681 検査）
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)（`R_AARCH64_*` 定数追加および CWE-125 パッチャ追加）
- [x] [test_aarch64_parity.sh](../../../../tests/backend/test_aarch64_parity.sh)（新規・`mk/test_compiler.mk`, `Makefile`, `.github/workflows/ci.yml` 登録）

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1330-aarch64-backend-parity`

### Phase 1: `-fPIC` / `.so` / ELF TLS / Computed Goto
1. `*x86-fpic*` を `*backend-fpic*` へ一般化し、AArch64 でも `-fPIC` / `-shared` を有効化。
2. GOT（`311`/`312`）・ELF TLS（`tpidr_el0`、`TLSLE` `549`/`550`/`551`、`TLSIE` `541`/`542`、`TLSDESC` `562`/`563`/`564`/`569`）・Computed Goto（`%blockaddr` / `%indirect-br`、`0 TEXTREL`）を実装。
3. `%c-tls-addr`（`-fPIC` TLSDESC）はアクティブフレーム長以上に `sp` を下げてから `stp x30, x0, [sp]` し、戻りアドレス計算に `x17` を使用して `arm-add-sp-insts` の `x16` 破壊とレッドゾーン破壊を防止。
4. `150b_aarch64_emit.scm` で `.L*` ローカルラベルへの `.globl`/`.weak` 出力を抑止し、`.L_c99_static_jt_*` を含む Computed Goto `-fPIC` `.so` が `0 TEXTREL` でリンクできるよう修正。

### Phase 2: 宣言的ピープホール拡充 ＆ BB DAG スケジューラ共有
1. `153_backend_aarch64_peephole.scm` に `madd`/`msub` 融合・冗長 `sxt*`/`uxt*`/`and` 除去・`adrp`+`add-lo12` 畳み込み・`movz`+`movk` 畳み込み・広域 `ldp`/`stp` ペア化（window 4）を追加し、`backend-dag-schedule-insts-with-desc` を `aarch64-dag-schedule-insts` に接続。
2. `%arm-sched-opnd-regs` で `(%mem base idx)` のインデックスレジスタと `%mem-lsl` を追跡し、`%pre`/`%post` および FP/SIMD ロード・ストアを `unknown-cf` バリアとして Fail-Closed 保護（`proteus_fn__pctutf8_bytes_rev__gtstring` の `strb`/`asr` 誤スケジューリングを解消）。

### Phase 3: NEON 128-bit SIMD 接続
1. `150a_aarch64_isel.scm` で `%v128-*` LIR 命令を `v0..v31` / `q0..q31` へ降下し、`154a_aarch64_assembler.scm` に `ldr q`/`str q`, `fadd`/`fsub`/`fmul`/`fdiv v*.2d`, `add`/`sub`/`mul v*.4s`, `add`/`sub v*.2d`, `eor`/`and`/`orr v*.16b`, `ins`, `mov dD, vN.d[i]`, `dup` エンコードを追加。

### Phase 4: `qemu-aarch64` ＆ 差分オラクル検証
1. [test_aarch64_parity.sh](../../../../tests/backend/test_aarch64_parity.sh) で 5 グループ 20 項目（`-fPIC` `.so`・ELF TLS・Computed Goto・NEON SIMD・ピープホール命令数削減 `11 vs 18`＆DAG スケジューラ＆CWE-125/190/681 負例）を検証。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] AArch64 向け C99 `-fPIC` `.so`（`0 TEXTREL`、`qemu-aarch64` = `80`）・ELF TLS（TLSLE `130`、TLSDESC `.so` `98` / `0 TEXTREL`）・Computed Goto（`.so`/`exe` = `50` / `0 TEXTREL`）・NEON 128-bit SIMD（`42`）が `qemu-aarch64` で実実行 PASS
- [x] `make test_aarch64`（80/80）/ `make test_aarch64_b3`（38/38）/ `make test_aarch64_elf_e2e`（PASS）/ `make test_aarch64_qemu`（206/206: Suite 1 + Suite 2 71/71 + Suite 3 `test_values` 17 & `test_char` 109）/ `make test_aarch64_parity`（20/20、ピープホール `11 vs 18` insts）/ `make test_backend_5way_diff`（27/27 + 5/5 self-tests）がすべて PASS
- [x] `proteus-codegen-preview.wasm` = `7,511,748 B`（`7.16 MiB < 7.50 MiB`）、`bash .githooks/pre-commit`（PASS、Markdown リンク 126 ファイル 0 エラー）、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: `0 diff` vs `1fe8d07`）、`make test_proteus_codegen_preview_wasm_e2e`（全 7 グループ PASS）、`make test_verify_regression`（73/73 PASS）、`./bootstrap.sh`（`stage2 == stage3` ビット完全一致、`bin/proteus-boot` `14,858,048 B` SHA-256 `970e24e46179bfb34b5757c49eebb4c1d16f98d81c34953517b5d615acd075be`）がすべて PASS
