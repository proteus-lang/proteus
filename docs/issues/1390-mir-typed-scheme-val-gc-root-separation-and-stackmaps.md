---
ID: 1390
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] `L_mir_ssa` における `scheme-val` と生機械型（`i64`/`ptr`/`raw-bits`）の静的 GC ルート分離 ＆ 型駆動スタックマップ検証 (ID: 1390)

## 1. 概要 / Summary
現行コードベースの精査により、GC スタックマップのルート判定が以下の通りフロントエンド変数名依存およびヒューリスティック除外に留まっていることを確認した：

1. [131_lir_safepoint.scm](../../src/lir/131_lir_safepoint.scm)（`compute-stackmap-bitmap`, 29–68行目）は、[130_lir.scm](../../src/lir/130_lir.scm) が `unboxed-fn?` 等から環境 `env` に積み上げた `(%raw-vars . rvars)` 連想リストと `(raw-expr? arg rvars)`（[124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)・[124b_lir_foreign_call.scm](../../src/lir/124b_lir_foreign_call.scm)・[126_lir_control.scm](../../src/lir/126_lir_control.scm)・[127_lir_runtime.scm](../../src/lir/127_lir_runtime.scm)・[129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm) から計 10 箇所で呼出）に依存しており、中間表現レベルでのスロット型情報を持たない。
2. [lir_verifier.scm](../../src/lir/lir_verifier.scm) の `ppc-raw-slot-store?`（3870行目付近）および `ppc-verify-fn-stackmaps`（4054行目付近）は、`%store-typed` の一部型（`(i8 i16 i32 u8 u16 u32 f32 f64 raw-bits)`）を**ブラックリスト的に非ルート扱い**して除外しているのみであり、無型 `%store`・`i64`/`u64`/`ptr` との境界、`scheme-val` の積極的な型追跡ができていない。
3. この状態では、Polyglot（Scheme ↔ C99）混在関数やマルチスレッド STW GC において「生整数が誤って GC ルートに載る（偽陽性 → ヒープ走査 SEGV, CWE-843）」または「管理対象 `scheme-val` スロットが非ルート誤判定されて回収される（偽陰性 → UAF, CWE-416）」リスクを IR 型システムで構造的に遮断できない。

本 Issue では、[Issue #1388](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)（`scheme-val` 型 SSOT）および [Issue #1389](./closed/1000-1499/1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)（`verify-mir-ssa` 厳格検査基盤）を前提に、Scheme 降格パス（Pass 130/131）から GC 管理値を明示 `scheme-val` として発行・追跡し、スタックマップ生成および `verify-safepoint-stackmaps` を **`scheme-val` 静的型駆動判定** へ刷新するとともに、**`MIR-TYPE-005`（`scheme-val` と生機械型の無検査混同禁止）** を導入する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue:
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
  - [Issue #1389 (`verify-mir-ssa` 厳格型検査 ＆ ミューテーション DAST 連動)](./closed/1000-1499/1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)
- 関連資料 ＆ 下流活用 Issue:
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出工場設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1329 (Polyglot Phase F4: Scheme↔C99 言語境界越え LIR 最適化)](./1329-polyglot-phase-f4-cross-language-lir-opt-and-shadow-memory.md)
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ マルチスレッド STW GC)](./1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)

---

## 3. 脅威モデルと設計不変条件 / Threat Model & Type Rule
| 不変条件 / ルール | 防御対象 CWE | 静的強制内容 |
| :--- | :--- | :--- |
| **`MIR-TYPE-005` (GC ルート型分離)** | CWE-843 (Type Confusion), CWE-416 (UAF), CWE-119 | `scheme-val` と生機械型（`i8..u64`, `ptr`, `raw-bits`, `f32`, `f64`, `f80`, `v128`）間の暗黙 `%mov` / 直接算術演算 / ブロック引数渡しを禁止。変換は明示命令（`%box-fixnum`, `%unbox-fixnum`, `%box-flonum`, `%unbox-flonum`, `%managed-box`, `%managed-unbox`, `%alloc`, FFI 境界変換）のみ許可。 |
| **型駆動スタックマップ正確性 (GC Soundness)** | CWE-416 (Missing Root), CWE-843 (Non-Pointer Trace) | 任意 Safepoint で生存中の全 `scheme-val` スロット／スピル位置がスタックマップビットマップで **1 (GC traced)** となり、逆に生機械型（`i64`/`u64`/`ptr`/`raw-bits` 等）の専用スロットが **0 (Non-GC)** であることを静的検証。 |
| **ゼロ Scheme 回帰 (`check_scheme_no_diff`)** | 既存実行互換 | 非 Polyglot / 既存純 Scheme コンパイル経路の生成物差分（asm/コードサイズ）を `0 diff` に保つか、意図した厳格メタデータ層のみで解決し実行挙動・性能を悪化させない。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [130_lir.scm](../../src/lir/130_lir.scm) / [131_lower_managed_dialect.scm](../../src/lir/131_lower_managed_dialect.scm)（GC 管理スロット・値への `scheme-val` 型明示、および `%alloc`/`%box-*`/`%unbox-*`/`%managed-*` の型入出力契約整備）
- [ ] [131_lir_safepoint.scm](../../src/lir/131_lir_safepoint.scm)（`compute-stackmap-bitmap` への型駆動スロット分類・既存 `%raw-vars` 経路との安全な段階統一）
- [ ] [lir_verifier.scm](../../src/lir/lir_verifier.scm)（`MIR-TYPE-005` 実装、`ppc-raw-slot-store?` 依存を脱却した `verify-safepoint-stackmaps` 完全型駆動検証、`ppc-verify-fn-stackmaps` での `scheme-val` 生存検査強化）
- [ ] [123_lir_closures.scm](../../src/lir/123_lir_closures.scm) / [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm) / [127_lir_runtime.scm](../../src/lir/127_lir_runtime.scm) / [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)（クロージャ捕捉変数・ライトバリア・FFI 呼び出し境界の `scheme-val` vs 生型タグ整合）
- [ ] [test_gc_stress.scm](../../tests/runtime/test_gc_stress.scm) / [test_polyglot_dispatch.scm](../../tests/compiler/test_polyglot_dispatch.scm) / [test_post_pass_checkers.scm](../../tests/compiler/test_post_pass_checkers.scm)（`MIR-TYPE-005` 違反検出 ＆ Polyglot・GC ストレス下の型駆動スタックマップ単体・結合テスト）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1390-mir-typed-scheme-val-gc-root-separation`

1. **Step 1 — Scheme / Managed Dialect の `scheme-val` 境界定義**:
   - [131_lower_managed_dialect.scm](../../src/lir/131_lower_managed_dialect.scm) および [lir_semantics.scm](../../src/lir/lir_semantics.scm) において、`%alloc`/`%managed-alloc`/`%alloc-stack`/`%box-fixnum`/`%box-flonum`/`%managed-box` が `scheme-val` を生成し、`%unbox-fixnum`/`%unbox-flonum`/`%managed-unbox` が `scheme-val` を消費して生型（`i64`/`f64`/`ptr`）を返す型契約を確定。
   - [123_lir_closures.scm](../../src/lir/123_lir_closures.scm)・[127_lir_runtime.scm](../../src/lir/127_lir_runtime.scm)・[130_lir.scm](../../src/lir/130_lir.scm) で扱う Scheme ヒープ参照・環境スロットに対し、`(%store-typed scheme-val ...)` / `(%load-typed scheme-val ...)` または関数スロット型メタデータ経由で明示的に `scheme-val` を識別可能にする（Scheme ASM `0 diff` 要件を考慮し、まず `L_mir_ssa` 表現および検証・メタデータ層から展開する）。
2. **Step 2 — `MIR-TYPE-005` 実装 ([lir_verifier.scm](../../src/lir/lir_verifier.scm))**:
   - `verify-mir-ssa-strict-types` に `MIR-TYPE-005` を追加し、`scheme-val` 型レジスタを `%add`/`%sub`/`%imul`/`%idiv`/`%bit-*` 等へ直接渡す操作や、`i64`/`u64`/`ptr`/`raw-bits` レジスタから無検査で `scheme-val` 仮引数・ライトバリアへ渡す遷移を `mir-type-gc-root-confusion` として Fail-Closed 拒否。
   - 例外はタグ付き定数（即時 fixnum/boolean/nil/char タグ構築命令）および明示的 `%box-*`/`%unbox-*`/`%managed-*` 命令のみ許可。
3. **Step 3 — `compute-stackmap-bitmap` ＆ `verify-safepoint-stackmaps` 型駆動化**:
   - [131_lir_safepoint.scm](../../src/lir/131_lir_safepoint.scm): 変数名ベースの `env` `%raw-vars` 判定から脱却し、スロットごとの確定 `mty`（`lir-mty-gc-traced?` が `#t` すなわち `'scheme-val` のスロットのみビットセット、`'i64`/`'u64`/`'ptr`/`'raw-bits`/`'f64` 等は強制クリア）に基づくビットマップ算出を構築（未型レガシーパスには安全フォールバックを維持しつつ、型矛盾はエラー報告）。
   - [lir_verifier.scm](../../src/lir/lir_verifier.scm) (`ppc-verify-fn-stackmaps`): 後方生存解析で生きている各スタックスロットについて、① `scheme-val` 生存なら該当ビットが必ず `1` であること（CWE-416 防止）、② 非 `scheme-val`（特に `i64`/`ptr`/`raw-bits`）専用スロットや混在衝突スロットに偽陽性ビットが立っていないこと（CWE-843 防止）を検証。
4. **Step 4 — Polyglot ＆ GC ストレス回帰テスト追加**:
   - [test_post_pass_checkers.scm](../../tests/compiler/test_post_pass_checkers.scm)・[test_value_representation.scm](../../tests/compiler/test_value_representation.scm) 等に `MIR-TYPE-005` 負例（`i64` → `%managed-write-barrier` や `%box-fixnum` 抜きでの `scheme-val` 合流、Safepoint での `scheme-val` ビット落ち・`raw-bits` 誤ビットセット）を追加。
   - Polyglot（Scheme から C99 ポインタ・64bit 整数を受け取り GC を誘発するシナリオ）で `make test_gc_stress` / `make test_polyglot_f1_f2` が 100% 通過することを確認。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `scheme-val` と生機械型（`i64`/`u64`/`ptr`/`raw-bits`/`f64`）が `L_mir_ssa` で静的分離され、無検査混同が `verify-mir-ssa`（`MIR-TYPE-005`）で 100% 拒否されること
- [ ] `verify-safepoint-stackmaps` が `mty == 'scheme-val` 駆動で欠落ルート（UAF）と非ポインタ誤トレース（SEGV）の双方を静的検出できること
- [ ] 以下全ゲート PASS（`check_scheme_no_diff` `0 diff`・3 段階ブートストラップ含む）：
  - `make lint_sexpr verify_zero_gauche check_scheme_no_diff`
  - `make test_post_pass_checkers test_pass_split_planes test_pass_inject_safepoints test_value_representation`
  - `make test_gc_stress test_gc_hybrid test_gc_ephemeron test_gc_growth test_polyglot_dispatch test_polyglot_f1_f2`
  - `SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression && ./bootstrap.sh && make -j4 jit cng vm`
