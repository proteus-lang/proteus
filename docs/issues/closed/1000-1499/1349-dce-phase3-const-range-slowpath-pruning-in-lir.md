---
ID: 1349
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] DCE Phase 3a: LIR 定数・範囲伝播による到達不能スローパス除去（bin_imm_slow 等のオーバーフロー・型チェック分岐畳み込み） (ID: 1349)

## 1. 概要 / Summary
現行の `--dce-output`（[Issue #1308](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md) / [Issue #1309](./1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)）により、トップレベル関数およびランタイムヘルパーの到達可能性 DCE は極めて高い水準に到達した。

しかし、以下の理由により**到達不能なスローパスがそのまま出力に残り、そこからメモリ操作一式が連鎖生存**している。
1. **スリムパイプラインでの前段最適化スキップ**: [wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm) の `%wcp-slim-compile-to-lir` および [170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm) の `wasm-pipeline-slim-compile-to-lir` は [050_cp0.scm](../../../../src/frontends/scheme/050_cp0.scm) / [090_rtyper.scm](../../../../src/frontends/scheme/090_rtyper.scm) を経由しないため、`(+ 1 1)` でさえ [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)（`lir-compile-binop`）へ到達し、`(%add-overflow %arg3 %arg2 %arg3 4)` / `(%cmp %arg2 0)` / `(%jump-cond "jne" bin_imm_slow_*)` とスローパス（`(%store %sp si %ret)` → `(%direct-call __proteus_slow_proteus_fn_num_plus_a16 ...)`）を出力する。
2. **CLI フルビルドでのタグ／オーバーフロー検査残存**: `bin/proteus-boot` によるフルビルドでも、`fib(10)` や小範囲 fixnum 演算に対して [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)（`lir-compile-unary` の `-`/`zero?`、`lir-compile-binop` の `bin_imm_slow`/`add_slow`/`sub_slow`/`mul_slow`/`bit_imm_slow`/`ash_imm_slow`）がタグ検査（`%mov %arg2 %ret; %bit-and %arg2 3; %cmp %arg2 0; %jump-cond "jne" ...`）およびオーバーフロー検査（`%add-overflow`/`%sub-overflow`/`%mul-overflow`）を出力する。
3. **Pass 135 Phase A1 の構造的到達性限定**: [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm) の Phase A1（`%lir-dce-prune-body`）は構造的な CFG BFS のみを行い、**定数・既知範囲に基づく分岐確定（定数畳み込み）**を行わないため、`bb__x2e_bin_imm_slow_*` 等が到達可能とみなされる。

本 Issue では、`--dce-output` 経路内の [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm) に定数・fixnum タグ・安全区間（オーバーフローしない 64-bit 符号付き区間）の伝播による LIR 条件分岐畳み込みを実装し、スローパス経由の偽メモリ依存・偽ランタイム呼出し（`__proteus_slow_proteus_fn_num_*` 等）を根元から断つ。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1308 (バックエンド出力 DCE Phase 1)](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1309 (バックエンド出力 DCE Phase 2)](./1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)
- 連携・後続 Issue:
  - [Issue #1350 (LIR CFG 簡約：空ブロック除去・ジャンプスレッディング・単一先行統合)](../../1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md)
  - [Issue #1351 (メモリ非使用時の線形メモリ・ヒープ初期化丸ごと省略)](../../1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1354 (Pass 135 不動点反復 DCE ＆ 死命令・死ストア除去)](../../1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md)
  - [Issue #1355 (全 5 バックエンド出力 DCE 効果ラチェット検証)](../../1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-190（オーバーフロー見落としによるサイレント誤計算・bignum 昇格バイパス）**:
  - 64-bit 符号付き整数境界 `[-9223372036854775808, 9223372036854775807]` に対してホスト fixnum 安全区間（加減算 `[-2^59, 2^59-1]`、乗算 `[-2^29, 2^29-1]`）を純粋 R7RS 演算のみで厳密に保守判定し、境界付近または超過の可能性がある場合はオーバーフローフラグを必ず `top` とし、スローパスを厳密に保持する（Fail-Closed）。
- **CWE-400（コンパイル時間・メモリ爆発）**:
  - 各基本ブロックの抽象解釈は線形 `O(N)` 走査とし、前方伝播・畳み込み⇄除去ラウンド数に上限（`<= 4` 回）を設ける。指数的な経路分割（path-sensitive cloning）は行わない。
- **非 DCE 経路の不変性（`check_scheme_no_diff` = `0 diff`）**:
  - 既定の [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) / [050_cp0.scm](../../../../src/frontends/scheme/050_cp0.scm) / [090_rtyper.scm](../../../../src/frontends/scheme/090_rtyper.scm) のコード生成は変更せず、すべての変換を [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（`--dce-output` 経路専用）に閉じ込める。
- **Proteus 自己ホスティング制約**:
  - 固定アリティ定義、2 引数 `+`/`*`、レキシカル `set!` 不使用、ファーストクラス `car`/`cdr` 不使用、0 引数ループで可変ボックスを使わない LVN 安全な関数型ループ、ゼロ Gauche 依存（`make lint_sexpr` / `make verify_zero_gauche`）。
- **既存 Fail-Closed ガード継承**:
  - `top-asm` / `%inline-asm` 混在時は全保持。関数間定数引数伝播は `(not preserve-all?)` かつアドレス取得（`%code-ref` / `reloc` / `weak-fns` / `aliases`）されていない関数に限定する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（主要実装：抽象ドメイン、基本ブロック定数・範囲畳み込み、CFG 分岐確定、有界 `fold -> prune` 反復、関数間 acyclic 要約伝播）
- [x] [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)（参照のみ：出力されるスローパス定型パターンの確認。非 DCE 経路のコード生成変更なし）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_backend_dce_phase3_slowpath` ターゲット登録）
- [x] [test_backend_dce_phase3_slowpath.sh](../../../../tests/backend/test_backend_dce_phase3_slowpath.sh)（新規：定数・小範囲除去＋fixnum 境界オーバーフロー保持＋5 バックエンド差分検証）
- [x] 既存の Wasm プレビュー／Phase 2 テスト互換修正:
  - [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)（欠落していた `proof-make-seal`、`lir-canonical-machine-type?`、`lir-mty-gc-traced?`、`safe-string-downcase` スタブ補完）
  - [wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm)（欠落していた `proof-make-seal`、`lir-canonical-machine-type?`、`lir-mty-gc-traced?` スタブ補完）
  - [test_backend_dce_phase2.sh](../../../../tests/backend/test_backend_dce_phase2.sh)（Issue #1378 の `proteus_alloc_slow_trampoline_chk24:` 導入に伴うラベル検証正規表現更新）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1349-dce-phase3-const-range-slowpath-pruning`

1. **抽象ドメインの定義（[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)）**:
   - 各レジスタ（サブ幅無効化付き GPR エイリアス正規化）および非エスケープ `%stack` スロット（定数負オフセット）に対し、`top` / `(tag mask val)` / `(range lo hi tag-mask tag-val)` / `(const val)` の 4 値不変格子とフラグ状態 `(lhs . rhs)` を定義。
   - ホスト fixnum 範囲内・ゼロ `(scheme bitwise)` 依存の安全区間（`*lir-dce-safe-min*` = `-2^59`, `*lir-dce-safe-max*` = `2^59 - 1`, `*lir-dce-mul-min*` = `-2^29`, `*lir-dce-mul-max*` = `2^29 - 1`）を採用し、境界接触時は 100% Fail-Closed に `top` へ倒す。
2. **基本ブロック内転送・畳み込み関数 `%lir-dce-fold-block-insts` の実装**:
   - `%mov`, `%box-fixnum`, `%unbox-fixnum`, `%shl`, `%sar`, `%shr`, `%bit-and`, `%bit-or`, `%add`, `%raw-add`, `%sub`, `%raw-sub`, `%imul`, `%raw-mul`, `%add-overflow`, `%sub-overflow`, `%mul-overflow`, `%cmp`, `%raw-cmp`, `%set-boolean`, `%jump-cond`, `%jump-if-zero`, `%jump-if-false` を処理。
   - 符号付き/符号なし 64-bit `%lir-dce-eval-cc` で条件分岐を確定し、常偽分岐削除・常真分岐 `%jump` 置換＋後続死命令切詰を実施。
3. **保守的前方伝播 `%lir-dce-fold-body-const-range` と有界 `fold -> prune` 反復 `%lir-dce-fold-prune-candidate`**:
   - ブロック先頭ラベル厳密一致・自己ループ先行数カウント・非ローカルジャンプ除外を行い、複数連続スローパス（例: `range_neg_bit`）も `<= 4` ラウンドで完全収束。
   - `(not preserve-all?)` かつ非アドレス取得関数に限り、関数間 acyclic 候補要約（`%lir-dce-fold-all-fns`）を適用。
4. **`lir-dce-program` への組み込み**:
   - Phase A1 `%lir-dce-prune-body` の直前で `%lir-dce-fold-all-fns` を実行し、到達不能化したスローパスブロックとスローパス由来 `%store %sp`・`__proteus_slow_proteus_fn_num_*` を Phase A1 + A2 で一括除去。
5. **テストと Makefile 登録**:
   - [test_backend_dce_phase3_slowpath.sh](../../../../tests/backend/test_backend_dce_phase3_slowpath.sh) を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk) に `test_backend_dce_phase3_slowpath` を追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `(+ 1 1)` および定数・既知小範囲 fixnum 演算の `--dce-output` 出力（CLI およびスリムパイプライン／Playground `#!dce=1`）から `bin_imm_slow`、`__proteus_slow_proteus_fn_num_*`、スローパス由来 `%store` が完全に消滅すること（`(* 6 7)` の演算前オペランド退避ストア 1 件は Issue #1354 Phase 3f DSE 対象として分離記録）
- [x] fixnum 上下限境界でオーバーフローするプログラム（bignum 昇格 5 パターン: `ovf_add`, `ovf_sub`, `ovf_mul`, `ovf_neg`, `ovf_near_max`）でスローパスが正確に保持され、全バックエンドで正しい計算結果を返すこと
- [x] `make test_backend_dce_phase3_slowpath`、`make test_backend_dce_phase1`、`make test_backend_dce_phase2`、`make test_backend_5way_diff`、`make check_scheme_no_diff`、`make lint_sexpr`、`make verify_zero_gauche`、`./bootstrap.sh` がすべて PASS すること
- [x] 手動確認: `printf '(+ 1 1)\n' | ./bin/proteus-boot --target=scheme --dce-output -` に `bin_imm_slow` および `__proteus_slow_` が現れないこと

---

## 7. 完了報告 / 実測結果
- **3-Stage セルフホスト不動点 (`./bootstrap.sh`)**: `stage2-modular == stage3-modular` ビット完全一致
  - SHA-256: `bf6814cd0da4225707340323ae7582511085fe3a90e23de27ddedc3c0c9aa70d`（全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・ELF 一致）
  - Stage 0a Self-SAST (`0 violation(s)`) / Stage 0b Proof Contracts / Stage 0c Self-DAST PASS
  - `bin/proteus-boot`: `14,096,560 B`
- **テスト・品質ゲート結果**:
  - `make test_backend_dce_phase3_slowpath`: **`PASS=172 FAIL=0`**（`slim add/sub/mul` × 4 ターゲット、`range_add`/`range_arith`/`range_neg_bit` × 5 バックエンド、`ovf_add`/`ovf_sub`/`ovf_mul`/`ovf_neg`/`ovf_near_max` CWE-190 bignum 昇格完全一致、Fail-Closed 検証）
  - `make test_backend_dce_phase1`: **`PASS=62 FAIL=0`**
  - `make test_backend_dce_phase2`: **`59 passed, 0 failed`**
  - `make test_backend_5way_diff`: **`27/27`** + 負例自己テスト **`5/5`** PASS
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: **`0 diff lines across 2 Scheme suites (baseline=3f8fd40)`**）
  - `make test_verify_regression`: **`73 passed, 0 failed`**
  - `bash .githooks/pre-commit`: PASS（`lint_sexpr` 750 ファイル、`verify_zero_gauche`、`verify_wasm_stubs_parity` 29/39/7/11、`verify_module_headers` 17/17、`verify_r7rs_traceability` 202 `.sld` + 86 `.scm`、`verify_public_claims`、`verify_md_links` 136 ファイル 0 エラー、`verify_pages_site`）
- **実測サイズ・スローパス削減効果**:
  - **CLI `--target=scheme` (`(+ 1 1)`)**: `13,013 B / 284 L` → **`2,836 B / 81 L`**（`bin_imm_slow` / `__proteus_slow_` 0 件）
  - **Playground スリムパイプライン (`build/proteus-codegen-preview.wasm`, `#!dce=0` → `#!dce=1`)**:
    - `(+ 1 1)`: `scheme` `13,870 → 3,310 B` (`slow=3→0`), `scheme-high` `5,734 → 2,538 B` (`slow=3→0`), `c` `45,299 → 15,778 B` (`slow=65→0`), `x86-64` `126,912 → 29,256 B` (`slow=220→0`), `aarch64` `17,553 → 1,971 B` (`slow=127→0`)
    - `(- 10 3)`: `scheme` `13,181 → 3,065 B`, `c` `44,755 → 15,645 B`, `x86-64` `126,572 → 29,174 B`, `aarch64` `17,106 → 1,865 B`（全 `slow=0`）
    - `(* 6 7)`: `scheme` `13,959 → 5,812 B`, `c` `45,385 → 16,308 B`, `x86-64` `126,922 → 29,309 B`, `aarch64` `17,625 → 2,027 B`（全 `slow=0`、`scheme` の演算前 `%stack -8` 退避ストア 1 件は Issue #1354 Phase 3f DSE で回収予定）
    - `(+ 2305843009213693951 1)` (`scheme`, `#!dce=1`): `7,563 B`, **`slow=1`（Fail-Closed 保持確認）**
- **既知の別件課題（本 Issue 範囲外）**:
  - `build/proteus-codegen-preview.wasm` は `WebAssembly.validate: true` で正常生成・動作確認済みだが、`8,138,653 B` (`7.76 MiB`) であり、`tests/backend/test_proteus_codegen_preview_wasm_e2e.sh` の `7.5 MiB` (`7,864,320 B`) 予算を `274,333 B` 超過している。これは `81fcf66` (Issue #1311) 以降にプレビュー Wasm 入力へ蓄積された +4,942 行のコード増加が主因であり、`site/playground-assets/proteus-codegen-preview.wasm` (`7,531,813 B`) および `7.5 MiB` ラチェットは本 Issue では変更せず維持した。
