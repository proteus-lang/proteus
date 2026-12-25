---
ID: 1241
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Gauche 0.9.15 Phase G2: コア 91 TU 全コンパイル（Atomics・alloca・`_Complex` ABI・巨大 TU 高速化）および `src/gosh` 起動 (ID: 1241)

## 1. 概要 / Summary
[DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G2 として、Phase G1（[Issue 1022](closed/1000-1499/1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md)）で解消した `configure` 互換・虚数リテラル・`sigsetjmp`・GNU C 互換・内蔵ヘッダ基盤を土台に、Gauche `src/` 全 91 TU の完全コンパイルと最小 `src/gosh` 起動を達成する。

主な対象ギャップ（Phase G0 実測）:
- `__atomic_*` / `<stdatomic.h>` の `lock cmpxchg` / `lock xadd` / `xchg` / `mfence` への Lowering
- `__builtin_alloca` の動的スタック割当（16B アラインメント維持、`rbp` フレームポインタ併用）
- `_Complex` 型の SysV AMD64 ABI Lowering（`crealf` / 比較 / 16B ペア受け渡し）
- `SCM_FOR_EACH`（`liblist.c` `C99-CPP-005`）複数行マクロ引数パース修正および `string.c` 定数式配列サイズ評価修正（`C99-SEMA-005`）
- 巨大 TU（`char.c`, `libdict.c` 等 12 TU）のタイムアウト（>15s）解消

## 2. トレーサビリティ / Traceability
- 関連設計書: [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
- 前提 Issue: [1022](closed/1000-1499/1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md)

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/c99/preprocessor.scm`
- [ ] `src/frontends/c99/sema.scm`
- [ ] `src/frontends/c99/c99_lower_mir.scm`
- [ ] `src/frontends/c99/c99_lower_abi.scm`
- [ ] `src/backends/x86_64/140a_x86_isel.scm`
- [ ] `src/frontends/c99/include/stdatomic.h` / `src/frontends/c99/include/alloca.h`

## 4. 完了条件 / Success Criteria (DoD)
- *(To be finalized in `polish-issue`)*
- [ ] Gauche `src/` 全 91 TU が `bin/proteus-cc -c` で PASS（FAIL 0 / TIMEOUT 0）すること
- [ ] 外部 `libgc` リンクにより `./src/gosh -ftest -E '(print (+ 1 2))'` が `3` を出力すること
