---
ID: 1442
種別: Bug
優先度: High
ステータス: Closed
完了日: 2027-01-01
---

# [BUG/SEC] bin/proteus 既定 Tiered JIT モードで axiom-vm-prefilter が num-vectors >= 16 でセグフォールトする (ID: 1442)

## 1. 概要 / Summary
Issue #1356（`(proteus axiom equiv)` R7RS スタンドアロンライブラリ化）の 5 モード E2E 検証中に発見した、`bin/proteus` 既定 Tiered JIT モードで `axiom-vm-prefilter` が `num-vectors >= 16` で `Segmentation fault`（または `"rational operation: expected rational number" bignum`）となる不具合を修正した。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)（`*vm-tier1-safe-prims*` / `*vm-tier1-alloc-prims*` / `%vm-tier1-collect-callees-ctx` の根本修正）
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)（`%vm-tier1-finish-r12!` の `host-gc` 前方進行・境界ガード追加）
- [x] [compile_and_go.scm](../../../../src/driver/compile_and_go.scm)（`%cng-exec-native-slab!` の `host-gc` 前方進行・境界ガード追加）
- [x] [test_tiered_jit_prefilter_regression.sh](../../../../tests/jit/test_tiered_jit_prefilter_regression.sh)（新規回帰テスト：10 チェック）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_tiered_jit_prefilter_regression` 登録）
- 関連 Issue: [Issue #1356 ((proteus axiom equiv) R7RS 汎用ライブラリ化)](./1356-proteus-axiom-equiv-standalone-r7rs-library-api.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **閾値・再現境界**: `axiom-vm-prefilter`（`num-vectors = 16`）は各ベクタで `orig`/`opt` の 2 回スナップショットを実行し、`16 × 2 = 32 == *vm-tier1-threshold*` に到達する。さらに `axiom-vm-generate-vectors` 単体（50 ベクタ）で再現したところ、`th=32` で `5476547455532440038`（最終値）がインデックス 40/44 に重複・45 が `#(3 bignum 1 ...)` となり SIGSEGV、`th=38` で 46..49 がすべて最終値で上書きされた。
2. **真因**: [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) の `*vm-tier1-safe-prims*` に `/` / `quotient` / `modulo` / `remainder` が含まれており `'%tier1-allocs` が付与されず、かつ `%vm-tier1-collect-callees-ctx` が 61-bit fixnum 範囲外の整数リテラル（`18446744073709551616`, `6364136223846793005`）で `'%tier1-allocs` を付与していなかった。結果として `%pf-u64` / `%pf-prng-next` が `any-allocs? = #f`（固定スクラッチ `heap-cur`）で Tier-1 コンパイルされ、毎呼び出し同一 `%r12` 上に bignum を割り当てて生存中の bignum をインプレース上書き破壊していた（CWE-787）。
3. **副次防御**: `%vm-tier1-finish-r12!`（[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)）および `%cng-exec-native-slab!`（[compile_and_go.scm](../../../../src/driver/compile_and_go.scm)）の `host-gc` 分岐で、現在の `heap-ptr` より後方へ巻き戻す可能性・上限外復帰を防ぐ前方進行ガードを欠いていた。

---

## 4. 修正内容 / Fix Summary
Branch: `fix/1442-tiered-jit-segfault-axiom-prefilter`

1. **[bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)**: `/`, `quotient`, `modulo`, `remainder` を `*vm-tier1-safe-prims*` から `*vm-tier1-alloc-prims*` へ移動し、61-bit fixnum 範囲外（`< -1152921504606846976` または `> 1152921504606846975`）の整数リテラルでも `'%tier1-allocs` を付与。これにより該当関数が確実に `tier1-host-gc? = #t`（実 GC ヒープ上）で実行される。
2. **[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) ＆ [compile_and_go.scm](../../../../src/driver/compile_and_go.scm)**: `host-gc` 終了時の `r12` 書き戻しを `(and (> new-addr cur-now-addr) (<= aligned-addr lim-now-addr))` の場合のみに限定（多重防御・GC 後 stale ポインタ復帰防止）。
3. **[test_tiered_jit_prefilter_regression.sh](../../../../tests/jit/test_tiered_jit_prefilter_regression.sh) / [test_compiler.mk](../../../../mk/test_compiler.mk)**: 既定 Tiered JIT `n=16,32`、`--tier1-threshold=1,5,20,32,37`（`n=16`）、および `axiom-vm-generate-vectors` 50 ベクタの `--no-jit` 完全一致検証（`th=1,32,38`）を常設。

---

## 5. 検証結果 / Verification Results (DoD)
- [x] `make test_tiered_jit_prefilter_regression`: **10/10 PASS**（既定 Tiered JIT `n=16,32`、`th=1,5,20,32,37`、`generate-vectors` 50 ベクタ `th=1,32,38 == --no-jit`）
- [x] `make test_proteus_axiom_equiv_lib`: **8/8 チェック PASS**（全 5 モード各 **10/10 PASS** ＋ ケイパビリティ隔離 PASS）
- [x] `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`: **PASS**（Stage 0a 0 violations, Stage 0b PASS, Stage 0c **83/83 PASS**, 全 18 モジュール + `stage2-modular == stage3-modular` SHA-256 `37df4bd0420ad3c1b9711693c28edacce6a80c4675ba5409359d705c9024e94c`, `15,881,048 B`）
- [x] `make verify_tcb_ratchet`: **PASS**（`total=1473/1600 lines, 0 forbidden symbols`）
- [x] `make verify_kernel_boundary verify_zero_gauche`: **PASS**（0 upward refs, zero Gauche）
- [x] `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff lines across 2 Scheme suites, baseline=`5f409f4`, engine=`native`）
- [x] `make test_verify_regression`: **73/73 PASS**
- [x] `bash .githooks/pre-commit`: コミット前に確認
