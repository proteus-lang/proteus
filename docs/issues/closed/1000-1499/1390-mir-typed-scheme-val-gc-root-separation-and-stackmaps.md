---
ID: 1390
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] `L_mir_ssa` における `scheme-val` と生機械型（`i64`/`ptr`/`raw-bits`）の静的 GC ルート分離 ＆ 型駆動スタックマップ検証 (ID: 1390)

## 1. 概要 / Summary
現行コードベースの精査により、GC スタックマップのルート判定が以下の通りフロントエンド変数名依存およびヒューリスティック除外に留まっていることを確認した：

1. [131_lir_safepoint.scm](../../../../src/lir/131_lir_safepoint.scm)（`compute-stackmap-bitmap`, 29–68行目）は、[130_lir.scm](../../../../src/lir/130_lir.scm) が `unboxed-fn?` 等から環境 `env` に積み上げた `(%raw-vars . rvars)` 連想リストと `(raw-expr? arg rvars)`（[124_lir_call_abi.scm](../../../../src/lir/124_lir_call_abi.scm)・[124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm)・[126_lir_control.scm](../../../../src/lir/126_lir_control.scm)・[127_lir_runtime.scm](../../../../src/lir/127_lir_runtime.scm)・[129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) から計 10 箇所で呼出）に依存しており、中間表現レベルでのスロット型情報を持たない。
2. [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) の `ppc-raw-slot-store?`（3870行目付近）および `ppc-verify-fn-stackmaps`（4054行目付近）は、`%store-typed` の一部型（`(i8 i16 i32 u8 u16 u32 f32 f64 raw-bits)`）を**ブラックリスト的に非ルート扱い**して除外しているのみであり、無型 `%store`・`i64`/`u64`/`ptr` との境界、`scheme-val` の積極的な型追跡ができていない。
3. この状態では、Polyglot（Scheme ↔ C99）混在関数やマルチスレッド STW GC において「生整数が誤って GC ルートに載る（偽陽性 → ヒープ走査 SEGV, CWE-843）」または「管理対象 `scheme-val` スロットが非ルート誤判定されて回収される（偽陰性 → UAF, CWE-416）」リスクを IR 型システムで構造的に遮断できない。

本 Issue では、[Issue #1388](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)（`scheme-val` 型 SSOT）および [Issue #1389](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)（`verify-mir-ssa` 厳格検査基盤）を前提に、Scheme 降格パス（Pass 130/131）から GC 管理値を明示 `scheme-val` として発行・追跡し、スタックマップ生成および `verify-safepoint-stackmaps` を **`scheme-val` 静的型駆動判定** へ刷新するとともに、**`MIR-TYPE-005`（`scheme-val` と生機械型の無検査混同禁止）** を導入する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue:
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
  - [Issue #1389 (`verify-mir-ssa` 厳格型検査 ＆ ミューテーション DAST 連動)](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)
- 関連資料 ＆ 下流活用 Issue:
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出工場設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1329 (Polyglot Phase F4: Scheme↔C99 言語境界越え LIR 最適化)](../../1329-polyglot-phase-f4-cross-language-lir-opt-and-shadow-memory.md)
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ マルチスレッド STW GC)](../../1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)

---

## 3. 脅威モデルと設計不変条件 / Threat Model & Type Rule
| 不変条件 / ルール | 防御対象 CWE | 静的強制内容 |
| :--- | :--- | :--- |
| **`MIR-TYPE-005` (GC ルート型分離)** | CWE-843 (Type Confusion), CWE-416 (UAF), CWE-119 | `scheme-val` と生機械型（`i8..u64`, `ptr`, `raw-bits`, `f32`, `f64`, `f80`, `v128`）間の暗黙 `%mov` / 直接算術演算 / ブロック引数渡しを禁止。変換は明示命令（`%box-fixnum`, `%unbox-fixnum`, `%box-flonum`, `%unbox-flonum`, `%managed-box`, `%managed-unbox`, `%alloc`, FFI 境界変換）のみ許可。 |
| **型駆動スタックマップ正確性 (GC Soundness)** | CWE-416 (Missing Root), CWE-843 (Non-Pointer Trace) | 任意 Safepoint で生存中の全 `scheme-val` スロット／スピル位置がスタックマップビットマップで **1 (GC traced)** となり、逆に生機械型（`i64`/`u64`/`ptr`/`raw-bits` 等）の専用スロットが **0 (Non-GC)** であることを静的検証。 |
| **ゼロ Scheme 回帰 (`check_scheme_no_diff`)** | 既存実行互換 | 非 Polyglot / 既存純 Scheme コンパイル経路の生成物差分（asm/コードサイズ）を `0 diff` に保つか、意図した厳格メタデータ層のみで解決し実行挙動・性能を悪化させない。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) / [module_header.scm](../../../../src/core/module_header.scm)（`lir-managed-op-scheme-val-producer?` / `lir-managed-op-scheme-val-consumer?` SSOT 述語追加、スロット型ヘルパエクスポート）
- [x] [130_lir.scm](../../../../src/lir/130_lir.scm) / [126_lir_control.scm](../../../../src/lir/126_lir_control.scm) / [125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm)（`%slot-types` / `%var-types` スロット機械型メタデータ発行・伝播、Scheme ASM `0 diff` 維持）
- [x] [131_lir_safepoint.scm](../../../../src/lir/131_lir_safepoint.scm)（`lir-safepoint-expr-mty` / `lir-safepoint-slot-mty`・`lir-mty-gc-traced?` 駆動 `compute-stackmap-bitmap`）
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)（`MIR-TYPE-005` `mir-type-gc-root-confusion`、`ppc-raw-slot-store?` 全非 GC 型化、`ppc-inst-slot-mty-hint` ＆ `ppc-verify-fn-stackmaps` における `stackmap-missing-live-root`・`stackmap-false-positive-raw-root`・`stackmap-slot-type-conflict` 検証）
- [x] [143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm)（Polyglot `test_polyglot_f1_f2` で顕在化した `%mem`/`%disp` 内 `%sib` インデックスレジスタ読取マスク欠落の修正）
- [x] [test_post_pass_checkers.scm](../../../../tests/compiler/test_post_pass_checkers.scm) / [test_131_lir_safepoint.scm](../../../../tests/passes/test_131_lir_safepoint.scm) / [test_value_representation.scm](../../../../tests/compiler/test_value_representation.scm) / [test_opt_o5_coloring_sched_peephole.scm](../../../../tests/lir/test_opt_o5_coloring_sched_peephole.scm)（Group 6 `MIR-TYPE-005`＋型駆動スタックマップ検証、`%slot-types` 単体、6.4 SRFI-88 定数件数同期、`%sib` WAR ハザード回帰）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1390-mir-typed-scheme-val-gc-root-separation`

1. **Step 1 — Scheme / Managed Dialect の `scheme-val` 境界定義**:
   - [131_lower_managed_dialect.scm](../../../../src/lir/131_lower_managed_dialect.scm) および [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) において、`%alloc`/`%managed-alloc`/`%alloc-stack`/`%box-fixnum`/`%box-flonum`/`%managed-box` が `scheme-val` を生成し、`%unbox-fixnum`/`%unbox-flonum`/`%managed-unbox` が `scheme-val` を消費して生型（`i64`/`f64`/`ptr`）を返す型契約を確定。
   - [125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm)・[126_lir_control.scm](../../../../src/lir/126_lir_control.scm)・[130_lir.scm](../../../../src/lir/130_lir.scm) で扱う Scheme ヒープ参照・環境スロットに対し、`%slot-types` / `%var-types` メタデータ経由で明示的に `scheme-val` vs 生機械型を識別可能にした（Scheme ASM `0 diff` 維持）。
2. **Step 2 — `MIR-TYPE-005` 実装 ([lir_verifier.scm](../../../../src/lir/lir_verifier.scm))**:
   - `verify-mir-ssa-strict-types` に `MIR-TYPE-005` を追加し、`scheme-val` 型レジスタを `%add`/`%sub`/`%imul`/`%idiv`/`%bit-*`/シフト/キャスト等へ直接渡す操作や、`i64`/`u64`/`ptr`/`raw-bits` レジスタ・非タグ付き即値から無検査で `scheme-val` 仮引数・ライトバリア・`%mov` へ渡す遷移を `mir-type-gc-root-confusion` として Fail-Closed 拒否。
   - 例外はタグ付き定数（`%mir-ty-tagged-scheme-imm?`: fixnum / boolean / nil / eof / char）および明示的 `%box-*`/`%unbox-*`/`%managed-*`/`%alloc*` 命令のみ許可。
3. **Step 3 — `compute-stackmap-bitmap` ＆ `verify-safepoint-stackmaps` 型駆動化**:
   - [131_lir_safepoint.scm](../../../../src/lir/131_lir_safepoint.scm): 変数名ベースの `env` `%raw-vars` 判定から、`%slot-types` / `%var-types` と `lir-mty-gc-traced?` を用いた型駆動ビットマップ算出へ刷新（未型レガシーパスは安全フォールバック維持）。
   - [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) (`ppc-verify-fn-stackmaps`): 後方生存解析で生きている各スタックスロットについて、① `scheme-val` / 管理スロット生存なら該当ビットが必ず `1` であること（`stackmap-missing-live-root`, CWE-416 防止）、② 非 `scheme-val`（`i64`/`ptr`/`raw-bits` 等）専用スロットに偽陽性ビットが立っていないこと（`stackmap-false-positive-raw-root`, CWE-843 防止）、③ 同一スロット混在衝突（`stackmap-slot-type-conflict`）を検出。
4. **Step 4 — Polyglot ＆ GC ストレス回帰テスト追加**:
   - [test_post_pass_checkers.scm](../../../../tests/compiler/test_post_pass_checkers.scm) Group 6・[test_131_lir_safepoint.scm](../../../../tests/passes/test_131_lir_safepoint.scm) に `MIR-TYPE-005` および型駆動スタックマップ検証を追加。
   - 同時に `test_polyglot_f1_f2` で発覚した [143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm) の `%mem`/`%disp` 内 `%sib` インデックス読取マスク欠落を修正し、`test_opt_o5` (`4.5a..4.5c`) へ回帰テストを追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `scheme-val` と生機械型（`i64`/`u64`/`ptr`/`raw-bits`/`f64`）が `L_mir_ssa` で静的分離され、無検査混同が `verify-mir-ssa`（`MIR-TYPE-005`）で 100% 拒否されること
- [x] `verify-safepoint-stackmaps` が `mty == 'scheme-val` 駆動で欠落ルート（UAF）と非ポインタ誤トレース（SEGV）およびスロット衝突の双方を静的検出できること
- [x] 以下全ゲート PASS（`check_scheme_no_diff` `0 diff`・3 段階ブートストラップ含む）：
  - `bash .githooks/pre-commit`（`verify_zero_gauche`・`lint_sexpr` 750 ファイル・`verify_module_headers` 0 エラー・`verify_markdown_links` 142 ファイル 0 エラー・`verify_public_claims --sync` 完了）
  - `make test_post_pass_checkers test_pass_split_planes test_pass_inject_safepoints test_value_representation`
  - `make test_gc_stress test_gc_hybrid test_gc_ephemeron test_gc_growth test_polyglot_dispatch test_polyglot_f1_f2 test_opt_o5`
  - `SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression && ./bootstrap.sh && make -j4 jit cng vm bin/proteus-cc`

---

## 7. 実測検証サマリー / Verification Summary (2026-12-30)
- **3-Stage セルフホスティング不動点 (`./bootstrap.sh`) + ビルド**: Stage 0a 0 違反、Stage 0b 6/4 証明消去、Stage 0c 83/83 PASS、全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF (`stage2-modular == stage3-modular`) ビット完全一致（SHA-256: `65313509f02af2d5a7b4e7a621ea75e94bb3c5da938ecb6ba799090f60b4db8e`）。`bin/proteus`・`bin/proteus-cng`・`bin/proteus-vm`・`bin/proteus-cc` 再ビルド＆公開ハッシュ同期完了。
- **Pre-Commit ＆ コア回帰**: `bash .githooks/pre-commit` 全 PASS、`SKIP_STATIC_GATES=1 make test_fast` 全 PASS（39/39 1:1 Nanopass **1101/1101** incl. Pass 131 **15/15**, Nanopass Per-Pass **159/159**, `check_scheme_no_diff`: **`0 diff`**）、`make test_verify_regression` **73/73 PASS**。
- **GC・Polyglot・型検査スイート**: `test_post_pass_checkers` **51/51**・`test_value_representation` **ALL PASS**・`test_pass_split_planes` **48/48**・`test_pass_inject_safepoints` **55/55**・`test_gc_stress` **4×23/23**・`test_gc_hybrid` **2×17/17**・`test_gc_ephemeron` **52/52**・`test_gc_growth` **21/21**・`test_polyglot_dispatch` **39/39**・`test_polyglot_f1_f2` Unit **16/16** + E2E **10/10**・`test_opt_o5` **68/68** + E2E（スピル削減 `95 -> 87`）**全 PASS**。
