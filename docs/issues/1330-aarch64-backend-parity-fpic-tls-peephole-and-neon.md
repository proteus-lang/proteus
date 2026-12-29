---
ID: 1330
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] AArch64 バックエンド機能・最適化パリティ強化（-fPIC / .so / ELF TLS / 宣言的ピープホール・DAG スケジュール共通化 / NEON 接続） (ID: 1330)

## 1. 概要 / Summary
x86-64 バックエンドでは O1〜O3 最適化・ピープホール分割・C99 `-fPIC`・ELF 出力の高度化が進んでいる一方、AArch64 バックエンドは以下において大きな機能・性能格差が残っている。

- **ピープホール最適化規模の格差**: [153_backend_aarch64_peephole.scm](../../src/backends/aarch64/153_backend_aarch64_peephole.scm) は約 11 KB（x86-64 ピープホール群は約 450 KB）に留まり、`ldp`/`stp` ペア化・定数/アドレス融合・冗長ムーブ/ゼロ拡張除去が未整備。
- **共有ライブラリ / C11 ABI 機能の欠如**: `-fPIC`（ADRP+GOT / `:got_lo12:` リロケーション）、共有ライブラリ `.so` 生成、ELF TLS（`TPIDR_EL0` / `TLSDESC`・`TPREL`）、および Computed Goto（`%blockaddr`/`%indirect-br`）の AArch64 対応が未完。
- **O4 / O5 との接続**: [Issue #1300 (Phase O4)](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md) の 128-bit SLP ベクトル命令（AArch64 NEON `v0..v31`）および [Issue #1301 (Phase O5)](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md) の BB DAG スケジューラ・宣言的 `define-picopass` + `fuse-window-rules` を AArch64 へ横展開する受け皿が必要。

本 Issue では Apple Silicon / AWS Graviton / Arm64 サーバ・組込み環境での実戦投入に向け、AArch64 バックエンドの機能・最適化パリティを x86-64 水準へ引き上げる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 コンパイラ最適化・パス分割アーキテクチャ](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 連携 Issue:
  - [Issue #1260 (CPython Phase P4: 動的 .so・ELF TLS・Computed Goto)](./closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
  - [Issue #1300 (最適化基盤 Phase O4: ループ展開・SLP 自動ベクトル化)](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (最適化基盤 Phase O5: グラフ彩色・DAG スケジュール・宣言的ピープホール)](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm)
- [ ] [150a_aarch64_isel.scm](../../src/backends/aarch64/150a_aarch64_isel.scm)
- [ ] [153_backend_aarch64_peephole.scm](../../src/backends/aarch64/153_backend_aarch64_peephole.scm)
- [ ] [154_backend_aarch64_elf.scm](../../src/backends/aarch64/154_backend_aarch64_elf.scm)
- [ ] [154a_aarch64_assembler.scm](../../src/backends/aarch64/154a_aarch64_assembler.scm)
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] `tests/backend/test_aarch64_parity.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1330-aarch64-backend-parity`

> （`polish-issue` フェーズで詳細化予定）

1. [150a_aarch64_isel.scm](../../src/backends/aarch64/150a_aarch64_isel.scm) および [154a_aarch64_assembler.scm](../../src/backends/aarch64/154a_aarch64_assembler.scm) に `-fPIC`（GOT アクセスリロケーション `R_AARCH64_ADR_GOT_PAGE` / `R_AARCH64_LD64_GOT_LO12_NC`）、ELF TLS（`mrs xN, tpidr_el0` + `TPREL` / `TLSDESC`）、および Computed Goto 命令選択・エンコーディングを追加する。
2. [153_backend_aarch64_peephole.scm](../../src/backends/aarch64/153_backend_aarch64_peephole.scm) を `define-picopass` + `fuse-window-rules` ベースの宣言的ルール（`ldp`/`stp` ペア融合・`madd`/`msub`・`cbz`/`cbnz`・冗長拡張除去）へ拡充し、Phase O5 の BB DAG スケジューラ骨格を共有する。
3. Phase O4 の 128-bit ベクトル LIR 命令を AArch64 NEON 命令へ降下させ、`qemu-aarch64` 下で 5 系統バックエンド差分オラクルおよび C99 `-fPIC` `.so` テストを検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] AArch64 向け C99 `-fPIC` 共有ライブラリ（0 `TEXTREL`）・ELF TLS・Computed Goto が `qemu-aarch64` で実実行 PASS すること
- [ ] 宣言的 AArch64 ピープホールおよび NEON 降下が `make test_aarch64` / `make test_aarch64_b3` / `make test_aarch64_qemu` / `make test_backend_5way_diff` すべて PASS し、ベンチマーク命令数・実行時間が改善すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
