---
ID: 1386
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] C99/C11 x86-64 SysV ABI 80-bit x87 `long double` (`f80`, `sizeof=16`, `st(0)`) 対応による `libffi` / CPython `test_ctypes` 完全一致化 (ID: 1386)

## 1. 概要 / Summary
CPython 3.12 公式 `regrtest` Tier 2 全 492 スイート差動検証（[Issue #1322](./closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)）において、`test_ctypes` 全 524 ケース中 **521 ケースが PASS** したが、x86-64 SysV ABI の 80-bit x87 拡張倍精度 `long double` をホスト `libffi`（`ffi_type_longdouble`, `sizeof=16`, 戻り値 `st(0)` / スタック渡し）経由で呼び出す 3 ケース（`test_longdouble`, `test_longdouble_plus`, `test_longdoubleresult`）のみ失敗した。

現状の `proteus-cc` は `long double` を 64-bit IEEE-754 `f64`（`sizeof=8`, `%xmm0` 渡し／返し）へ降下しているため、ホスト GCC ビルドの `libffi.so.8` と `long double` の ABI が不一致となる。本 Issue では、x86-64 SysV ABI 準拠の `f80`（16B アラインメント・`MEMORY` 引数渡し・`X87` `st(0)` 戻り値・`fldt`/`fstpt` 変換）をフロントエンド・LIR・x86-64 バックエンド／アセンブラへ導入し、`test_ctypes` 524/524 完全一致を達成する。

### 最小再現手順
```c
/* GCC ビルドの libffi / 呼び出し側と Proteus ビルドの被呼出し側をクロスリンク */
long double tf_D(long double c) { return c / 3.0L; }
/* 現状: sizeof(long double)==8 / xmm0 返却のため libffi ffi_type_longdouble (st(0), 16B) で -2.0 を返す */
```
CPython 再現コマンド:
```bash
build/cpython312_proteus_tier2/python -B -m test -u none -v test_ctypes -m test_longdouble
```

---

## 2. トレーサビリティ / Traceability
- 発見元 Issue: [Issue #1322 (CPython 3.12 公式 regrtest Tier 2 全 492 スイート差動検証)](./closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/c99/type_layout.scm`（`f80` 型サイズ `16` / アライン `16` / SysV ABI クラス `X87`・`MEMORY` 分類）
- [ ] `src/frontends/c99/sema.scm` / `c99_lower_mir.scm` / `c99_lower_abi.scm`（`long double` 型の `f80` 保持・型変換・演算・SysV 呼び出し／返却）
- [ ] `src/lir/lir_lang.scm` / `lir_semantics.scm` / `lir_verifier.scm`（`f80` ロード／ストア／変換／算術命令仕様）
- [ ] `src/backends/x86_64/140a_x86_isel.scm` / `144a_x86_assembler.scm`（x87 `fldt`/`fstpt`/`fldl`/`fstpl`/`faddp`/`fsubp`/`fmulp`/`fdivp`/`fcomip` エンコード）
- [ ] `src/backends/c/160b_c_isel.scm` / `src/backends/aarch64/` / `src/backends/wasm/` / `src/backends/scheme/` / `src/vm/lir_interpreter.scm`（全バックエンド＆参照 VM 同期）
- [ ] `tests/c99/test_c99_floating_point.sh`（GCC ↔ Proteus `long double` 双方向クロスリンクおよび `libffi` 互換回帰テスト）

---

## 4. 実装方針 / Implementation Plan
*(To be refined in `/polish-issue`)*

---

## 5. 完了条件 / Success Criteria (DoD)
*(To be refined in `/polish-issue`)*
