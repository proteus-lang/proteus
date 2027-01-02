---
ID: 1469
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] `bin/proteus-boot` 最適化 Phase 1: `cons`/連続 `list`・ペア型検査 LIR 昇格除去・`gvar` 直接 RIP 相対化 (ID: 1469)

## 1. 概要 / Summary
`bin/proteus-boot`（ベースライン `17,056,824 B`）のバイナリサイズ削減および実行・コンパイル速度改善の **Phase 1（既存 ABI・CLI 100% 互換のコード生成最適化）** を実装・検証した。

### 実装した 5 施策
1. **`%global-ref` / `%global-set!` 直接 RIP 相対化（[`140a_x86_isel.scm`](../../../../src/backends/x86_64/140a_x86_isel.scm)）**:
   - `lea r11, [rip + proteus_gvar_*]; mov ...`（10B, 2 命令）を `mov <reg>, [rip + proteus_gvar_*]` / `mov [rip + proteus_gvar_*], <reg>`（7B, 1 命令）へ置換（全 18,184 箇所の `lea r11` を 0 化）。
2. **`cons` フィールド直接ストア化（[`129_lir_primitives.scm`](../../../../src/lir/129_lir_primitives.scm)）**:
   - `lir-emit-cons-field!` の冗長 `%arg2` 迂回を撤廃し、レジスタ・即値直接ストアおよびペアヘッダ `(%store %ret -9 4196356)`（`mov qword ptr [rax - 9], 4196356`）へ短縮。
3. **連続 `cons` バッチ確保 ＆ デッドスタック退避フォワーディング（[`131_lower_managed_dialect.scm`](../../../../src/lir/131_lower_managed_dialect.scm)）**:
   - `lir-fuse-batch-cons-allocs` を導入し、同一基本ブロック内で連続する最大 16 個の `(%alloc %ret 24 9 si)` を 1 回の `(%alloc %ret (* 24 N) 9 min-si)`＋`(%add %ret 24)` に統合。さらに `(%store %sp S %ret)` 直後の `(%load r %sp S)` を `(%mov r %ret) (%add r -24)`（`lea rdx, [rax - 24]` へ畳み込み＋`pass-133e-lir-dse` でデッドストア除去、15,074 箇所適用）に置換。
4. **`%init-all-lir-op-specs!` の静的 `.rodata` テーブル化（[`lir_semantics.scm`](../../../../src/lir/lir_semantics.scm)）**:
   - 172 命令の動的 `define-lir-op` リスト構築（単独で 205 KB の `.text`）を静的クォートテーブル `*lir-op-static-specs*`＋`for-each`＋27 件の `:pure-eval` 接続へ変換（`compiler_base_core.o` `.text` `-209,482 B` / ネット `-151,258 B`）。
5. **LIR 生成時レキシカル `known-pairs` 伝播 ＆ `%closure-ref` 最適化（[`126_lir_control.scm`](../../../../src/lir/126_lir_control.scm)・[`129_lir_primitives.scm`](../../../../src/lir/129_lir_primitives.scm)・[`130_lir.scm`](../../../../src/lir/130_lir.scm)）**:
   - `(if (pair? x) ...)`・`(if (not (pair? x)) ...)`・ANF 経由 `(let ((t (pair? x))) (if t ...))`・`(let ((x (cons ...))) ...)`・`(let ((a (car/cdr x))) ...)` でレキシカルスコープ全体（ネスト `if`/`let`/`call`/ループ跨ぎ）に `known-pairs` を伝播し、非 `%ret` ベースロードで冗長な `proteus_pair_type_error` 検査をゼロオーバーヘッド除去。
   - `%closure-ref`（`idx=1`, offset `+7`）のベースロードを `%arg2` / 直接レジスタ経由化し、クロージャ環境参照への誤ペア検査（3,090 箇所）を完全撤廃。

### 実測結果（ベースライン比較）
- **`bin/proteus-boot` サイズ**: `17,056,824 B` → **`16,188,656 B`**（**-868,168 B / -5.09%**）
- **`bin/proteus` サイズ**: `22 MB` → **`21 MB`**
- **生成総命令数（19 モジュール）**: `3,682,172` → **`3,382,680`**（**-299,492 命令 / -8.13%**）
- **`proteus_pair_type_error` 検査数**: `86,210` → **`50,477`**（**-35,733 箇所 / -41.4% 削減**）
- **コンパイル速度（同条件連続計測）**:
  - `frontend_desugar_passes_in.scm`: `5.45s (user 4.82s)` → **`5.31s (user 4.67s)`**（**-2.6%**）
  - `backend_x86_peephole_in.scm`: `9.16s (user 7.83s, RSS 751.5 MB)` → **`9.17s (user 7.77s, RSS 736.0 MB)`**（**user -0.8%, RSS -15.5 MB**）

---

## 2. 検証結果 / Verification Summary
- [x] `make test_proteus_boot_phase1_opt`（[`test_proteus_boot_phase1_opt.sh`](../../../../tests/compiler/test_proteus_boot_phase1_opt.sh): **10/10 PASS** — 直接 RIP 相対 `gvar`、5 連バッチ `cons`、`pair?`/連続 `car`/`cdr` 検査除去、`%closure-ref` 0 検査、Fail-Closed `(car 42)` トラップ `exit=1`、`(!gc stress)` 200 反復一致）
- [x] `make test_polyglot_dispatch`（**39/39 PASS** — 3.3/3.4 契約維持）
- [x] `make test_lir_semantics`（**166/166 PASS** — 172 オペコード完全一致）
- [x] フル 3 段階 `./bootstrap.sh`（Stage 0b/0c PASS、`stage2 == stage3` 全 18 モジュール + `proteus_kernel_stdlib` + 最終 ELF ビット完全一致、SHA-256 `6308b343b24084f0bfcb5aec83ed3c0c35d8e90a5b33b1ad3960e46a4b7cb6ca`）
- [x] `make -j4 jit cng vm`（ビルド成功、`bin/proteus` 22M → 21M）
- [x] `ALLOW_SCHEME_CODEGEN_DIFF=1 SKIP_STATIC_GATES=1 make test_fast`（全シャード PASS）
- [x] `make test_verify_regression`（**73/73 PASS**）
- [x] `make sync_public_claims` / `bash .githooks/pre-commit`（全ゲート 0 エラー PASS）
