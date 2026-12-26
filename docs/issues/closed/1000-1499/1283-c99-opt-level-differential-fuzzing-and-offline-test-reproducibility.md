---
ID: 1283
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] C99 最適化レベル間差動ファジング（-O0/-O/-O2 vs GCC）拡充・最小再現回帰フロー整備およびオフラインテスト完結化 (ID: 1283)

## 1. 概要 / Summary
CPython 3.12 Phase P3（`#1259`）で発見された 2 件の x86-64 Peephole 誤コンパイル（三項演算子のフォールスルー誤変換、13-case `switch` ジャンプテーブルでの引数スピル削除）および Issue `#1282` で発見された 12 B `{INTEGER, INTEGER}` 値渡し戻り値 `%rdx` 早期破壊は、既存の Csmith/EMI 差動テストや Gauche 51 スイートをすり抜けていた。また `test_c99_bounds_sanitizer` の E2E テストは外部ネットワーク（`musl.libc.org` / `lua.org`）からのダウンロードに依存しており、オフライン環境や SSL タイムアウト時に再現性が失われていた。

本 Issue では、実世界パターンを網羅する `-O0` / `-O` / `-O2` vs GCC 差動ファザー拡充・最小再現回帰フロー整備・共通オフラインキャッシュ基盤化を一括完了した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1259 (CPython 3.12 Phase P3)](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1279 (x86 Peephole 構造化・共通 CFG 生存解析)](./1279-x86-peephole-structured-asm-shared-cfg-allowlist-and-ssa-migration.md)
  - [Issue #1280 (仮想 FrameIndex・スタック検証器)](./1280-virtual-frame-index-single-pass-finalization-and-lir-stack-verifier.md)
  - [Issue #1282 (GCC 拡張属性・拡張インライン asm・ABI 監査)](./1282-gcc-attributes-inline-asm-and-mixed-link-struct-abi-audit.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- ジェネレータ・共通キャッシュ基盤:
  - [gen_ubfree_c99.scm](../../../../scripts/gen_ubfree_c99.scm)
  - [third_party_cache.sh](../../../../scripts/third_party_cache.sh)
- 差動ファザー・最小再現回帰スイート:
  - [test_csmith_emi_diff.sh](../../../../tests/c99/test_csmith_emi_diff.sh)
  - [tests/c99/regressions/README.md](../../../../tests/c99/regressions/README.md)
  - [1259_switch_13case_arg_spill.c](../../../../tests/c99/regressions/1259_switch_13case_arg_spill.c)
  - [1259_ternary_call_fallthrough.c](../../../../tests/c99/regressions/1259_ternary_call_fallthrough.c)
  - [1282_packed12_struct_return.c](../../../../tests/c99/regressions/1282_packed12_struct_return.c)
- オフライン再現性対応テスト:
  - [test_c99_bounds_sanitizer.sh](../../../../tests/c99/test_c99_bounds_sanitizer.sh)
  - [test_compile_musl.sh](../../../../tests/c99/test_compile_musl.sh)
  - [test_compile_lua.sh](../../../../tests/c99/test_compile_lua.sh)
  - [test_lua_selfhost_e2e.sh](../../../../tests/c99/test_lua_selfhost_e2e.sh)
- ビルド・テスト定義:
  - [mk/test_c99.mk](../../../../mk/test_c99.mk)
  - [Makefile](../../../../Makefile)

---

## 4. セキュリティ・脅威モデル分析 / Threat Model & Security Requirements

| 脅威 / CWE | 発生経路 | 適用緩和策 |
| :--- | :--- | :--- |
| **CWE-22**（パストラバーサル） | `--out-dir` 指定やアーカイブ展開先 | `gen_ubfree_c99.scm` の `safe-path?` を維持。`scripts/third_party_cache.sh` で展開前に `tar -tzf` / `tar -tJf` による絶対パス・`..` 拒否を必須化 |
| **CWE-354 / CWE-494**（完全性検証欠如・改ざんキャッシュ） | `PROTEUS_CACHE_DIR` 等の外部キャッシュ経由で破損／改ざん tarball 混入 | ダウンロード時・キャッシュヒット時双方で固定 SHA-256 ダイジェスト検証を強制し、不一致時は削除＋Fail-Closed 終了 |
| **CWE-377**（安全でない一時ファイル） | 差動ファザーやサニタイザーテストの共有 `/tmp` 使用 | `build/test_*_$$` の PID スコープ作業ディレクトリを使用し、`trap cleanup EXIT` で回収 |
| **CWE-400 / CWE-835**（無限ループ・リソース枯渇 DoS） | 生成プログラムの暴走、WSL2 での過並列ビルド | 実行バイナリ毎に `timeout 5`、`--count <= 10000`、Lua 並列シャード上限 `JOBS <= 4`、`env -u PROTEUS_GC_PROFILE` を強制 |

---

## 5. 実装結果サマリ / Implementation Summary

### WP1: `scripts/gen_ubfree_c99.scm` の実世界パターン拡充
- ゼロ Gauche 依存・`bin/proteus` 実行可能・固定 Schrage PRNG・`safe-path?` を維持したまま、大規模ジャンプテーブル `switch`（12〜16 case＋7/8 引数スピル）、三項演算子＋ネスト関数呼出、値渡し構造体 ABI（12 B `__attribute__((packed))`・16 B `{u64, u64}`・24 B `sret`）、静的 FAM 初期化子、`_Thread_local` 状態変数を追加。
- 故障注入自己テスト用ガード（`EMI_FAULT_INJECT_SWITCH` / `EMI_FAULT_INJECT_TERNARY`）を常時非活性マクロとして配置。
- `gcc -std=gnu11 -O2 -Wall -Wextra -Werror -fsanitize=undefined` で **警告 0・UB 0** を確認。

### WP2: `tests/c99/test_csmith_emi_diff.sh` 刷新 ＆ 最小再現回帰フロー
- `PROTEUS_CC_BIN` → `bin/proteus-cc`（`env -u PROTEUS_GC_PROFILE`）→ `USE_GOSH=1` の自動選択に対応。
- **Phase A**: `tests/c99/regressions/` の最小再現 3 件（`1259_switch_13case_arg_spill.c`, `1259_ternary_call_fallthrough.c`, `1282_packed12_struct_return.c`）を `-O0` / `-O` / `-O2` vs GCC で毎回検証し、3 ステップ登録手順書 `tests/c99/regressions/README.md` を整備。
- **Phase B**: 32 生成プログラム＋8 EMI ツインを全 3 最適化レベル（`-O0`/`-O`/`-O2`）で GCC と stdout/exit-code 完全一致検証し、不一致時は `${EMI_SAVE_DIR:-build/emi_failures}` へ `repro.c`・`diff.txt`・`repro.sh` を自動保存。
- **Phase C（`--self-test-fault-detection`）**: `EMI_FAULT_INJECT_SWITCH` および `EMI_FAULT_INJECT_TERNARY` の両擬似故障を確実に検出することを確認。

### WP3: 共通サードパーティキャッシュ基盤 ＆ オフライン完結化
- [scripts/third_party_cache.sh](../../../../scripts/third_party_cache.sh) を新設（`*_SRC_DIR` → `PROTEUS_THIRD_PARTY_DIR` → `PROTEUS_CACHE_DIR` → オンライン取得、固定 SHA-256＋CWE-22 検査、`PROTEUS_OFFLINE=1` で未キャッシュ時 `exit 2`、`prefetch` サブコマンド）し、`test_compile_musl.sh` / `test_compile_lua.sh` / `test_lua_selfhost_e2e.sh` へ統合。
- [test_c99_bounds_sanitizer.sh](../../../../tests/c99/test_c99_bounds_sanitizer.sh) の `musl` 必須依存を Group 2A 直前へ移動し、Group 1/2B/2C を完全オフライン完結化。`PROTEUS_REQUIRE_FULL_E2E=1` 厳格モードおよび Lua シャード上限 `JOBS <= 4` を導入。併せて `-emit-pch` とシャード間で `bin/proteus-cc` / Gauche が不整合になる既存バグ（`PCC_NATIVE_BIN` 未共有）も修正。
- `mk/test_c99.mk` および `Makefile` `.PHONY` に `prefetch_third_party` を登録。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `scripts/gen_ubfree_c99.scm` が大規模 `switch`（12〜16 case＋6+ 引数）・三項＋関数呼出・`packed`/値渡し構造体・静的 FAM・`_Thread_local` を含む UB-free プログラムを決定的に生成すること
- [x] `test_csmith_emi_diff.sh` が `-O0` / `-O` / `-O2` vs GCC および EMI ツイン・`tests/c99/regressions/` 最小再現ケースで全件一致 PASS すること
- [x] `test_csmith_emi_diff.sh --self-test-fault-detection` が既知パターン（大規模 `switch` 引数スピル・三項フォールスルー）の擬似故障を確実に検出すること
- [x] `PROTEUS_OFFLINE=1` かつ空キャッシュ下での `test_c99_bounds_sanitizer.sh` が Group 1/2B/2C を実行 PASS し Group 2A/3 を `[SKIP (offline)]` と明示すること（また `PROTEUS_REQUIRE_FULL_E2E=1` では FAIL 終了し、キャッシュ済み環境では全グループ PASS すること）
- [x] `scripts/third_party_cache.sh` による SHA-256 検証・CWE-22 チェックが `test_compile_musl.sh` / `test_compile_lua.sh` / `test_lua_selfhost_e2e.sh` で共通利用され、`prefetch_third_party` が `mk/test_c99.mk` / `Makefile` に登録されていること
- [x] 必須品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `verify_wasm_stubs_parity`, `check_scheme_no_diff == 0 diff`）がすべて PASS すること

---

## 7. 検証エビデンス / Verification Evidence
- **UBSan & `-Werror`**: `bin/proteus scripts/gen_ubfree_c99.scm --seed 1051 --count 4` 生成 8 本 → `gcc -std=gnu11 -O2 -Wall -Wextra -Werror -fsanitize=undefined` **警告 0・UB 0**。
- **差動ファザー ＆ 最小再現回帰**: `env -u PROTEUS_GC_PROFILE make test_emi_csmith_diff` → LIR-VM EMI **60/60 PASS**、Phase A 回帰 **9/9 PASS**、Phase B **`120/120` 一致**（`-O0`/`-O`/`-O2` vs GCC）・EMI ツイン **24/24 PASS**、Phase C **故障注入 2/2 検出**（`--self-test-fault-detection` 単体実行も PASS）。
- **オフラインキャッシュ検証**:
  - `PROTEUS_OFFLINE=1 make prefetch_third_party` → 3/3 アーカイブ SHA-256＆CWE-22 PASS。
  - `test_c99_bounds_sanitizer.sh` Mode 1（空キャッシュ＋`PROTEUS_OFFLINE=1`）→ **`9/9 PASS (SKIP=2)`**。
  - `test_c99_bounds_sanitizer.sh` Mode 2（空キャッシュ＋`PROTEUS_OFFLINE=1 PROTEUS_REQUIRE_FULL_E2E=1`）→ **期待通り Fail-Closed 終了**。
  - `test_c99_bounds_sanitizer.sh` Mode 3（フルキャッシュ＋`PROTEUS_OFFLINE=1 PROTEUS_REQUIRE_FULL_E2E=1`）→ **`20/20 PASS (SKIP=0)`**（33-TU Lua 5.4.7 `--sanitize-bounds`＋`all.lua` `'final OK !!!'`, 偽陽性 0）。
- **回帰・品質ゲート**: `test_c99_gcc_abi_audit` **14/14 PASS**、`check_scheme_no_diff` **0 diff**、`verify_zero_gauche` / `lint_sexpr` (686/686) / `test_lint_sexpr` (27/27) / `test_r7rs_traceability` / `verify_wasm_stubs_parity` **全 PASS**。
