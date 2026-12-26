---
ID: 1269
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Polyglot Interop Phase F0-b: LIR 最適化・バックエンドにおける `c99?`/`c-tu` 判定の関数単位ディスパッチ化 (ID: 1269)

## 1. 概要 / Summary
[DSN-33-50](../../../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（§5.4・§7.1）および完了済み前提基盤 [Issue #1268](1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（`%lir-program`/`%func` SSOT アクセサ・`FuncAttr` 導入）に続き、単一 `%lir-program` 内に Scheme 関数と C99 関数が混在しても相互干渉せず正しく最適化・コード生成できるよう、`c99?`/`c-tu` 判定を **関数反復ループ境界での動的切替** へ集約した。

解決した課題:
1. **LIR 最適化層（`*lir-c99-mode*` / `lir-body-scheme-lir?`）の TU 全体依存**:
   - [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) に `lir-with-fn-c99-mode`（`guard` 例外安全復元付き）を導入し、`%lir-transform-fn-body` で関数単位切替を接続。
   - [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) の 3 箇所（`lir-pass-133e-dse`、`lir-pass-133g-reg-coalesce`、`lir-post-window-optimize-program`）のループ外側 `c99?` キャプチャを関数内側へ移動。
   - [132b_c99_mem2reg.scm](../../../../src/lir/132b_c99_mem2reg.scm)（`WASM_CC_SRCS` 非依存のローカル `guard` ラッパ `%c99-m2r-run-with-mode`）・[128_lir_branch_fusion.scm](../../../../src/lir/128_lir_branch_fusion.scm)（`WASM_COMPILER_SRCS` 互換の `%bf-c99-decl-enabled?` / `%bf-c99-transform-clause-mode`）・[133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) で明示 `(lang scheme)` 関数をスキップし C99 関数へ限定。
2. **x86-64 / C / AArch64 バックエンドの TU 全体フラグ依存と `%asm-function` 属性欠落**:
   - `WASM_CC_SRCS` に `lir_lang.scm` が含まれないため、純粋 SSOT アクセサ群・`FuncAttr` ヘルパーおよび新規ディスパッチ補助関数（`lir-decl-explicit-lang`, `lir-decl-c99-mode`, `lir-program-has-c99-funcs?`, `asm-program-has-c99-funcs?`）を [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) へ集約し、[lir_lang.scm](../../../../src/lir/lir_lang.scm) 側の重複を除去。
   - [backend_lang.scm](../../../../src/backends/common/backend_lang.scm) の `L_asm_x86` / `L_asm_aarch64` に `FuncAttr (fa)` と末尾 `fa ...` を追加し、[nanopass_meta.scm](../../../../src/core/nanopass_meta.scm) で `lir_lang.scm` 非依存のまま保持。
   - x86-64（`140c`, `143a`, `143`, `140d`, `140e`）に `x86-with-fn-gc-mode` を導入し、混在 TU での `FuncAttr` 伝播、C99 `[rax + 7]` への `proteus_pair_type_error` 誤挿入抑止、`emit-x86-polyglot-data-and-meta!` による `(data ...)` / メタ句出力に対応。
   - Portable C（[export_abi.scm](../../../../src/backends/common/export_abi.scm)・[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)）に `*c-backend-c99-fn-syms*` と `c-with-fn-c-tu` を導入し、Scheme 呼び出し元・C99 定義側双方のシンボル名を `proteus_c99_fn_<name>` に統一。
   - AArch64（[150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)）に `arm-with-fn-c-tu` を導入し、Wasm32（[170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)）の混在 `%lir-program` コンパイルを検証。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../../../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（§5.4, §7.1）
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect・ABI ＆ 多重バックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提完了 Issue:
  - [Issue #1268 (F0-a: `%lir-program` 正規アクセサ・`FuncAttr`・`sbi-merge-lir-modules` 拡張)](1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（Closed）
- 兄弟 Issue:
  - [Issue #1270 (F0-c: `mk/sources.mk` C99 フロントエンド 2 層分離)](../../1270-polyglot-f0c-split-c99-frontend-sources.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) — [lir_lang.scm](../../../../src/lir/lir_lang.scm) の SSOT アクセサ群を移設（`WASM_CC_SRCS` 独立維持）し、`lir-decl-explicit-lang`・`lir-decl-c99-mode`・`lir-program-has-c99-funcs?`・`asm-program-has-c99-funcs?` を追加
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm) — 重複 Section 0b を撤去し `lir_semantics.scm` 参照コメントへ整理
- [x] [module_header.scm](../../../../src/core/module_header.scm) — 7 シンボル（`lir-decl-explicit-lang`, `lir-decl-c99-mode`, `lir-program-has-c99-funcs?`, `asm-program-has-c99-funcs?`, `lir-with-fn-c99-mode`, `x86-with-fn-gc-mode`, `*c-backend-c99-fn-syms*`）を登録
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) — 同上（`proteus-cc` 側ビルド用）
- [x] [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) — `lir-with-fn-c99-mode` 導入と `%lir-transform-fn-body` への接続（`*lir-c99-mode*`・`*lir-current-fn-sym*` を `guard` 復元）
- [x] [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) — `lir-pass-133e-dse`・`lir-pass-133g-reg-coalesce`・`lir-post-window-optimize-program` の外側 `c99?` キャプチャを関数内側へ移動
- [x] [132b_c99_mem2reg.scm](../../../../src/lir/132b_c99_mem2reg.scm) — `%c99-m2r-run-with-mode`（ローカル `guard` 復元）および `%c99-m2r-transform-clause` での関数単位切替＆明示 Scheme 関数スキップ
- [x] [128_lir_branch_fusion.scm](../../../../src/lir/128_lir_branch_fusion.scm) — `%bf-c99-decl-enabled?`・`%bf-c99-transform-clause-mode` による関数単位切替（`WASM_COMPILER_SRCS` 互換・`*lir-c99-mode*` 非参照）
- [x] [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) — `lir-inline-static-c99-round`・`lir-fold-local-stack-addr-derefs-fn` の C99 関数限定化
- [x] [backend_lang.scm](../../../../src/backends/common/backend_lang.scm) — `L_asm_x86` / `L_asm_aarch64` への `FuncAttr (fa)` および末尾 `fa ...` 追加
- [x] [nanopass_meta.scm](../../../../src/core/nanopass_meta.scm) — `nanopass-optimize-asm-function-body`・`nanopass-optimize-asm-main-body` での末尾 `fa ...` 保持（`lir_lang.scm` 非依存）
- [x] [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm) — `x86-with-fn-gc-mode` 導入、`select-instructions-function`・`select-instructions-main` での切替＋`fa ...` 伝播、`select-instructions-x86` での `*c-tu-globals*` 収集条件拡張
- [x] [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm) — `x86-transform-inst-lists` での関数単位 `x86-with-fn-gc-mode` 切替
- [x] [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm) — `optimize-x86-peephole` の post-cleanup 条件拡張（`asm-program-has-c99-funcs?`）
- [x] [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm) — `emit-x86-asm-function` での `x86-with-fn-gc-mode` 切替（C99 `[rax + 7]` への `proteus_pair_type_error` 誤挿入防止）＋`emit-x86-polyglot-data-and-meta!` 追加
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) — `emit-x86-asm-program` での混在 TU `(data ...)` / メタ句出力対応
- [x] [export_abi.scm](../../../../src/backends/common/export_abi.scm) — `*c-backend-c99-fn-syms*` 導入と `c-backend-fn-label` のクロス言語シンボル名統一
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) — `emit-c` での `*c-backend-c99-fn-syms*` 収集・`guard` 復元および `emit-c-function` での `c-with-fn-c-tu` 動的切替
- [x] [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm) — `emit-arm-function` での `arm-with-fn-c-tu`（例外安全復元）
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm) — グローバル C99 フラグ不在の監査・混在 TU コンパイル検証
- [x] [test_polyglot_dispatch.scm](../../../../tests/compiler/test_polyglot_dispatch.scm)・[test_compiler.mk](../../../../mk/test_compiler.mk)・[Makefile](../../../../Makefile) — 5 グループ 35 項目の混在 LIR 関数単位ディスパッチ＆例外安全復元テスト追加

---

## 4. セキュリティ脅威分析と不変条件 / Security Threat Model & Invariants

| 脅威 / リスク | 想定シナリオ | 対策・不変条件 |
| :--- | :--- | :--- |
| **CWE-662 / 状態汚染**（例外時フラグリーク） | C99 関数最適化・コード生成中に例外が送出され、`*lir-c99-mode*` / `*backend-gc-mode*` / `*c-backend-c-tu*` / `*arm-c-tu-mode*` が C99 モードのまま残留する | 全ラッパ（`lir-with-fn-c99-mode`, `%c99-m2r-run-with-mode`, `x86-with-fn-gc-mode`, `c-with-fn-c-tu`, `arm-with-fn-c-tu`）が `guard` で直前値を必ず復元してから例外を再送出する |
| **CWE-704 / CWE-787**（誤最適化・メモリ安全破壊） | C99 専用最適化が Scheme 関数へ誤適用される、または Scheme 専用の `proteus_pair_type_error` チェックが C99 `[rax + 7]` へ誤挿入される | `%lir-transform-fn-body`・`%c99-m2r-transform-clause`・`%bf-c99-transform-clause-mode`・`133d`・`140c`・`143a`・`140d` の各境界で `FuncAttr` `(lang c99|scheme)` に従って厳格に切替える |
| **CWE-704**（クロス言語シンボル不整合） | Portable C バックエンドで Scheme 呼び出し側が `foo`、C99 定義側が `proteus_c99_fn_foo` を出力し未解決／誤ジャンプを起こす | `export_abi.scm` に `*c-backend-c99-fn-syms*` を導入し、`emit-c` 入口で全 C99 関数シンボルを収集することで、`c-backend-fn-label` が双方で常に `proteus_c99_fn_<name>` を返す |
| **非干渉性・後方互換性（Zero Regression）** | `(lang ...)` 未付与の既存 C99 単体テストや純粋 Scheme コンパイルが変化する | `lir-decl-c99-mode` は `(lang ...)` 明示がない場合のみ `default-c99?` へフォールバック。`make check_scheme_no_diff` **0 差分** および `./bootstrap.sh` `stage2 == stage3` を達成 |
| **モジュール依存順序・自己ホスト規約** | `nanopass_meta.scm` や `WASM_CC_SRCS` から `lir_lang.scm` への逆依存、または `lint_sexpr` 違反 | 純粋 SSOT ヘルパーを `lir_semantics.scm` へ集約し、`nanopass_meta.scm` はローカル `assq` / `map` で保持。`lint_sexpr` 672 ファイル全 PASS |

---

## 5. 検証結果サマリー / Verification Summary
- **3 段階ブートストラップ不動点**: `./bootstrap.sh` **PASS**（全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・ELF `stage2-modular == stage3-modular` ビット完全一致、`bin/proteus-boot` SHA-256: `4e485da5eb939dfa711f0ff5d953017c00b8058746dda63ad1268f01f687148a`, `11,113,512 B`）
- **ネイティブ & Wasm ビルド**: `make -j4 jit cng vm proteus-cc` **PASS**、`make wasm-cc wasm-codegen-preview` **PASS**
- **新規・IR・Nanopass スイート**:
  - `make test_polyglot_dispatch`: **`35/35` PASS**（Group 1: SSOT 10/10, Group 2: LIR & 例外安全 10/10, Group 3: x86-64 6/6, Group 4: Portable C 5/5, Group 5: AArch64 & Wasm32 4/4）
  - `make test_lir_verifier`: **`79/79` PASS**
  - `make test_ir_serialization`: **`83/83` PASS**
  - `make test_nanopass`: **`313 + 48` PASS**
  - `make test_lir_dialect_separation`: **ALL TESTS PASSED**
- **C99 回帰スイート**:
  - `make test_c99_int_lowering`: **`72/72` PASS**
  - `make test_c99_setjmp_longjmp`: **`23/23` PASS**
  - `make test_c99_pch_opt`: **`28/28 + 18/18` PASS**
  - `make test_c99_lir_vm_checked`: **`43/43` PASS**
  - `make test_c99_fpic_shared`: **`32/32 + 8/8` PASS**
- **Wasm E2E・Scheme 不変性・静的ゲート**:
  - `bash tests/backend/test_proteus_compiler_wasm_e2e.sh`: **all 12 groups verified**（`9,575,177 B`, 4 imports）
  - `make check_scheme_no_diff`: **`0 diff lines`**（baseline=`ec45e7b`）
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`: **PASS**（672 files, 27 unit tests, 196 `.sld`, 86 `.scm`, 17/23/3 stubs + 11 passes）
  - `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check`: **PASS**
  - Stage 0c `test_sast_dast_advanced`: **`49/49` PASS**
- **既知の無関係な既存失敗（本 Issue 範囲外）**:
  - `make test_c`: Steps 1–10（`string->list` まで）PASS 後、`(list->string '(#\w #\o #\r #\l #\d))` で `Unbound variable in LIR: remainder`（`lib/core/string.scm:1402` `%utf8-push-cp`）。コミット `0fcbe05`（Issue `#1271`）由来で本 Issue では無改変。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)（`lir_lang.scm` から `WASM_CC_SRCS` 独立性のため移設）に `lir-decl-explicit-lang`・`lir-decl-c99-mode`・`lir-program-has-c99-funcs?`・`asm-program-has-c99-funcs?` が実装され、[module_header.scm](../../../../src/core/module_header.scm)・[c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) に登録されていること
- [x] `133a` / `133`（3 箇所の外側 `c99?` キャプチャ解消）/ `132b` / `128` / `133d` で関数単位 `*lir-c99-mode*` 動的切替（`guard` 復元付き）が機能し、Scheme 関数への C99 誤適用がゼロであること
- [x] `backend_lang.scm`・`nanopass_meta.scm`・`140c`・`143a`・`143`・`140d`・`140e` で `FuncAttr` が `%asm-function`/`%asm-main` へ伝播し、混在 TU で x86-64 生成・`proteus_pair_type_error` 境界・`(data ...)` 出力が正しいこと
- [x] `export_abi.scm`・`160_backend_c.scm`（`*c-backend-c99-fn-syms*` + `emit-c-function` 切替）および `150_backend_aarch64.scm`（`emit-arm-function` 切替）が例外安全な動的復元を備え、クロス言語シンボル名が完全一致すること
- [x] 新設 `test_polyglot_dispatch`（`35/35`）および本 Issue 対象の全品質ゲートが PASS すること（`make test_c` の `#1271`/`0fcbe05` 既存 `remainder` 失敗を除く）
