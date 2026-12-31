---
ID: 1434
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Migrate Slow `test_fast` Suites from `gosh` to Native AOT and Parallelize (ID: 1434)

## 1. 概要 / Summary
`SKIP_STATIC_GATES=1 make test_fast` のクリティカルパスが、5 MB 超のコンパイラ/ドライバを `gosh`（Gauche インタプリタ）で毎回直列再パース・実行するシェルスクリプト群に支配されている。

### 実測ベースライン（`test_fast` 各ターゲット所要時間）

| ターゲット | 実測時間 | 主な遅延要因 |
| :--- | ---: | :--- |
| `test_c99_pch_opt` | **58.08s** | `tests/c99/test_c99_pch_and_opt.sh` が `gosh build/c_driver_runner.scm` を直列反復起動 |
| `test_c99_e2e` | **27.13s** | `tests/c99/test_c99_e2e_hello.sh` が `gosh build/c_driver_runner.scm` を直列反復起動 |
| `check_scheme_no_diff` | **23.59s** | `tests/runners/check_scheme_no_diff.sh` が `gosh build/compiler.scm` を直列 4 回起動 |
| `test_passes` | 11.35s | — |
| `test_c99_int_lowering` | 7.49s | — |
| `test_in_memory_pipeline` | 7.04s | — |
| `test_verify_regression` | 0.86s | — |
| `test_runtime` | 0.16s | — |

- `test_c99_pch_opt`（**58.08s**）単体が `test_fast` 全体のクリティカルパスとなっている。

### 目標値
- `SKIP_STATIC_GATES=1 make test_fast`: **~60s → <15s**（テストケース・アサーション削減ゼロ）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [tests/c99/test_c99_pch_and_opt.sh](../../tests/c99/test_c99_pch_and_opt.sh)
  - [tests/c99/test_c99_e2e_hello.sh](../../tests/c99/test_c99_e2e_hello.sh)
  - [tests/runners/check_scheme_no_diff.sh](../../tests/runners/check_scheme_no_diff.sh)
  - [mk/test_c99.mk](../../mk/test_c99.mk)
  - [mk/test_suites.mk](../../mk/test_suites.mk)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [tests/c99/test_c99_pch_and_opt.sh](../../tests/c99/test_c99_pch_and_opt.sh)
- [ ] [tests/c99/test_c99_e2e_hello.sh](../../tests/c99/test_c99_e2e_hello.sh)
- [ ] [tests/runners/check_scheme_no_diff.sh](../../tests/runners/check_scheme_no_diff.sh)
- [ ] [mk/test_c99.mk](../../mk/test_c99.mk)
- [ ] [mk/test_suites.mk](../../mk/test_suites.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1434-perf-migrate-test-fast-to-native-aot`

1. `polish-issue` フェーズにて、`test_c99_pch_and_opt.sh` と `test_c99_e2e_hello.sh` をネイティブ AOT バイナリ（`bin/proteus-cc`）優先実行へ移行し、`gosh` 呼び出しの排除とテストケース並列化可否を精査する。
2. `check_scheme_no_diff.sh` の 4 回直列 `gosh build/compiler.scm` 起動をネイティブ AOT（`build/proteus-modular` / `bin/proteus-boot`）およびベースライン/候補の並列実行へ切り替える手順を確定する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `SKIP_STATIC_GATES=1 make test_fast` がテスト削除ゼロで `<15s`（実測記録付き）に短縮される。
- [ ] `check_scheme_no_diff`（0 diff）、`test_c99_pch_opt`、`test_c99_e2e`、および `pre-commit` が 100% PASS する。
