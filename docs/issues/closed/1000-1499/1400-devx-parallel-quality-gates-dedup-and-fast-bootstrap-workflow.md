---
ID: 1400
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] 開発ループ・品質ゲートの並列化・重複排除 ＆ 段階的ブートストラップ運用標準化 (ID: 1400)

## 1. 概要 / Summary
AI エージェント（Gemini 等）および開発者のイテレーションにおいて、特に以下の 2 フェーズが直列実行および重複実行により大きなボトルネックとなっていた。

### 変更前ベースライン（2026-12-29 実測、Linux x86-64 / 4 cores）
| 計測項目 | 実測時間 | 終了コード | 備考 |
| :--- | :---: | :---: | :--- |
| `verify_zero_gauche` | `0.04s` | `0` | git grep ベース |
| `lint_sexpr`（コールド AOT 再ビルド） | **`17.44s`** | `0` | `bin/proteus-boot` 更新後の `build/lint_sexpr` 再ビルド含む |
| `test_lint_sexpr` | `0.17s` | `0` | ウォーム実行 |
| `verify_module_headers` | `1.84s` | `0` | `build/verify_module_headers` ビルド済み後 |
| `test_verify_module_headers` | `0.17s` | `0` | ウォーム実行 |
| `test_r7rs_traceability`（コールド AOT 再ビルド） | **`23.89s`** | `0` | `build/verify_r7rs_traceability` 再ビルド含む |
| `verify_wasm_stubs_parity` | `0.80s` | `0` | Python 検証 |
| コールド静的ゲート直列合計 | **`~44.4s`** | `0` | 3 つの AOT 検証バイナリを 1 コアで直列ビルド |
| `bash .githooks/pre-commit`（ウォーム） | `4.23s` | `0` | Section 1–3 全直列 |
| `check_scheme_no_diff` | `9.96s` | `0` | Scheme 出力差分検証 |
| `make test_fast`（変更前直列 Tier 1+2+3） | **`123.35s`** | `0` | 静的ゲート再実行＋Tier 2/3 直列 |
| `make test_verify_regression` | `0.68s` | `0` | 統計回帰単体テスト |
| `./bootstrap.sh --quick --skip-stage0 && make -j4 vm`（オブジェクト引継なし） | **`282s (4m42s)`** | `0` | `make -j4 vm` が 14 コンパイラモジュールを全再コンパイル |

### 判明した根本原因（3 点）
1. **毎イテレーションのフル 3-Stage 同期実行＆`--quick`後の重複再ビルド**: 試行錯誤のたびにフル `./bootstrap.sh`（Stage 0c `test_sast_dast_advanced`＋Stage 1〜3）と全 3 バイナリ（`make -j4 jit cng vm`）を同期待ちで回しており、`--quick` 側も `stage1_${mod}.{s,o}` を `build/` 本体へ引き継いでいなかったため後続 `make -j4 vm` で 14 モジュールが再ビルドされていた。
2. **同一静的ゲートの最大 3 重直列実行**: 静的・リント系ゲート群が、単体実行、`make test_fast` Tier 1（[mk/test_suites.mk](../../../../mk/test_suites.mk)）、および [.githooks/pre-commit](../../../../.githooks/pre-commit) の最大 3 箇所で `-j` なし直列実行されていた。
3. **`test_fast` Tier 1/2/3 の直列実行**: 共有成果物をプレビルドすれば全ターゲット間で一時ファイル競合がゼロであるにもかかわらず（実測競合 0 件）、直列実行のため `123.35s` を要していた（最重単一ターゲット `test_c99_pch_opt` が `52.22s`）。

本 Issue では、`.githooks/pre-commit` と `make test_fast`（および `make test` の Phase 1）を LPT（最長処理時間順）2 フェーズ構成で並列化し、`SKIP_STATIC_GATES=1` により `pre-commit` との重複を排除し、`bootstrap.sh --quick` の Stage 1 オブジェクト引継＋`mk/build.mk` 鮮度連動を整備するとともに、段階的ブートストラップ・非同期オーバーラップ・重複ゼロ並列品質ゲート運用を [.agents/AGENTS.md](../../../../.agents/AGENTS.md) および [verify-quality-gates/SKILL.md](../../../../.agents/skills/verify-quality-gates/SKILL.md) に標準化した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [bootstrap.sh](../../../../bootstrap.sh)
  - [Makefile](../../../../Makefile)
  - [mk/build.mk](../../../../mk/build.mk)
  - [mk/test_suites.mk](../../../../mk/test_suites.mk)
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
  - [mk/test_c99.mk](../../../../mk/test_c99.mk)
  - [.githooks/pre-commit](../../../../.githooks/pre-commit)
  - [.agents/AGENTS.md](../../../../.agents/AGENTS.md)
  - [verify-quality-gates/SKILL.md](../../../../.agents/skills/verify-quality-gates/SKILL.md)
  - [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [.githooks/pre-commit](../../../../.githooks/pre-commit)（`PRECOMMIT_JOBS` 検証＆クランプ付き `-j` 並列化：Section 1 静的ゲート Make 並列実行、Section 2 Python 検証 3 本の並列実行＋Fail-Closed 終了コード集約、`--print-jobs` テスト補助）
- [x] [mk/test_suites.mk](../../../../mk/test_suites.mk)（`SKIP_STATIC_GATES ?= 0` 導入、LPT 順 `TEST_FAST_CORE_TARGETS`、2 フェーズ並列 `test_fast`、`test:` Phase 1 `TEST_PREBUILD_TARGETS` の `$(TEST_JFLAG)` 並列化）
- [x] [Makefile](../../../../Makefile)（`PROTEUS_BOOT ?= bin/proteus-boot` のオーバーライド許可、`.PHONY` への `test_quality_gates_parallel` 登録）
- [x] [mk/build.mk](../../../../mk/build.mk)（`INTERP_COMPILER_DEP` 導入による `build/proteus-modular` 鮮度連動）
- [x] [bootstrap.sh](../../../../bootstrap.sh)（`--quick` 時に `stage1_proteus_kernel_stdlib.{s,o}` ＆ 全 14 モジュール `stage1_${mod}.{s,o}` を `build/` へ引き継ぎ、完了メッセージに単体ビルド・フル 3-Stage 案内を明示）
- [x] [.agents/AGENTS.md](../../../../.agents/AGENTS.md)（§3 に段階的ブートストラップ原則・バックグラウンド非同期オーバーラップ・重複なし並列品質ゲート手順を明文化）
- [x] [verify-quality-gates/SKILL.md](../../../../.agents/skills/verify-quality-gates/SKILL.md)（重複ゼロ統合品質ゲート手順［`pre-commit` → `SKIP_STATIC_GATES=1 make test_fast` ＋ `make test_verify_regression`］および `--quick --skip-stage0` ガイドラインへ更新）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) ＆ [test_quality_gates_parallel.sh](../../../../tests/compiler/test_quality_gates_parallel.sh)（新規：`test_quality_gates_parallel` 回帰テスト、54 チェック PASS）

---

## 4. セキュリティ ＆ 正当性不変条件 / Security & Correctness Invariants

| 脅威 / リスク | CWE / 仕様 | 実装対策（Fail-Closed） |
| :--- | :--- | :--- |
| **共有前提ファイル競合** | CWE-362（Race Condition） | Phase 1 で共有成果物（`build/compiler_passes.scm`, `build/c_driver_runner.scm`, `build/proteus_stdlib.o`, `build/stdlib_bundle.scm`, `build/meta/module_manifest.scm`, `build/c99_grammar_embedded.scm`, `compiler`）を事前構築してから Phase 2 を並列実行する。全並列ターゲットの一時パス分離を確認済み。 |
| **ジョブ数暴走・コマンド注入** | CWE-400 / CWE-78 | `.githooks/pre-commit` の `resolve_precommit_jobs()` は正の 10 進数のみ受理（非数値・負値・`;id` 等はデフォルトへフォールバック）し、先頭 0 除去＋桁数ガード＋`[1, 16]` クランプを適用。 |
| **品質ゲートのサイレント省略** | Anti-Bypass / Fail-Closed | 既定の `make test_fast`（`SKIP_STATIC_GATES=0`）は `lint_sexpr` 含む全静的ゲート＋`check_scheme_no_diff`＋Tier 2/3 を 100% 維持。`SKIP_STATIC_GATES=1` は `pre-commit` と重複する静的ゲートのみを省略し、`check_scheme_no_diff` と Tier 2/3 は必須実行。`.githooks/pre-commit` Section 2 は全 3 PID を個別 `wait` して 1 本でも失敗すれば必ず非 0 終了。 |
| **3-Stage 不動点保証の弱体化** | Self-Hosting Integrity | `--quick --skip-stage0` は `bin/proteus-boot` を一切上書きせず `build/proteus-modular` とステージ 1 オブジェクトのみを更新。コミット前のフル `./bootstrap.sh` 要件を維持。 |
| **CI パイプライン互換性** | CI Compatibility | [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml) の `bash .githooks/pre-commit` / `./bootstrap.sh` と 100% 互換。 |

---

## 5. 実装概要 / Implementation Summary
Target Branch: `feat/1400-parallel-quality-gates-and-fast-bootstrap`

1. **[.githooks/pre-commit](../../../../.githooks/pre-commit)**: POSIX `sh` 準拠のまま `resolve_precommit_jobs()`（CWE-78/400 防御）＋ Section 1 `make -j"$PRECOMMIT_JOBS"` ＋ Section 2 Python 3 本（`verify_public_claims.py`, `verify_markdown_links.py`, `verify_pages_site.py`）並列実行・個別 `wait` Fail-Closed 集約・`--print-jobs` を実装。
2. **[mk/test_suites.mk](../../../../mk/test_suites.mk)**: `SKIP_STATIC_GATES ?= 0` と LPT 順 `TEST_FAST_CORE_TARGETS`（`test_c99_pch_opt` `52.22s` 先頭起動）による 2 フェーズ並列 `test_fast`、および `test:` Phase 1 の `$(TEST_JFLAG)` 並列化を実装。
3. **[Makefile](../../../../Makefile) / [mk/build.mk](../../../../mk/build.mk) / [bootstrap.sh](../../../../bootstrap.sh)**: `PROTEUS_BOOT ?= bin/proteus-boot`、`INTERP_COMPILER_DEP` による `build/proteus-modular` 鮮度連動、`bootstrap.sh --quick` 時の Stage 1 `.s`/`.o` 引き継ぎ（後続 `make -j4 vm` で 14 モジュール再コンパイル 0 件化）を実装。
4. **[.agents/AGENTS.md](../../../../.agents/AGENTS.md) / [verify-quality-gates/SKILL.md](../../../../.agents/skills/verify-quality-gates/SKILL.md)**: 段階的ブートストラップ・非同期オーバーラップ・重複ゼロ並列品質ゲート運用を標準化。
5. **[test_quality_gates_parallel.sh](../../../../tests/compiler/test_quality_gates_parallel.sh) / [mk/test_compiler.mk](../../../../mk/test_compiler.mk)**: 構文・ドライラン・CWE-78/400 クランプ・Fail-Closed 並列待ち・LPT 順・`--quick` オブジェクト引継の 54 項目回帰テストを追加。

---

## 6. 実測検証結果 / Measured Verification Results

| 検証項目 | 変更前（直列） | 変更後（並列 / LPT） | 改善率・判定 |
| :--- | :---: | :---: | :--- |
| `SKIP_STATIC_GATES=1 make test_fast` | `123.35s` | **`63.85s`** | **-48.2%（1.93× 高速化、PASS / `<= 65s` 達成）** |
| `make test_fast`（既定・`lint_sexpr` 含む） | `123.35s` | **`63.67s`–`66.02s`** | **-46.5%〜-48.4%（PASS、`test_c99_pch_opt` `52.22s` が単一クリティカルパス）** |
| `bash .githooks/pre-commit`（ウォーム） | `4.23s` | **`1.71s`–`2.47s`** | **-41.6%〜-59.6%（PASS）** |
| `./bootstrap.sh --quick --skip-stage0` + `make -j4 vm` | `282s (4m42s)` | **`58.81s`** (`29.11s` + `29.70s`) | **-79.1%（4.80× 高速化、`14` モジュール再ビルド 0 件、`bin/proteus-boot` 不変）** |
| `make test_quality_gates_parallel` | — | **54 / 54 checks** | **PASS (`rc=0`)** |
| `make test_verify_regression` | `0.68s` | `0.77s` | **PASS (`rc=0`)** |
| `make check_scheme_no_diff` | `9.96s` | `9.83s` | **PASS (`0 diff`)** |
| `make verify_md_links` | `0.218s` | `0.32s` | **PASS（0 errors）** |

> [!NOTE]
> `make test_fast` の既定モード（`63.67s`–`66.02s`）と重複排除モード（`63.85s`）のいずれも、単一テスト `test_c99_pch_opt`（単独 `52.22s`）に依存するクリティカルパス上界近くまで短縮されており、一時ファイル競合は 0 件であった。

---

## 7. 完了条件 / Success Criteria (DoD)
- [x] `.githooks/pre-commit` が Section 1（`-j` 並列 Make）および Section 2（Python 3 本並列＋Fail-Closed 終了コード集約）で動作し、全 3 セクションのカバレッジを維持したまま PASS し、`PRECOMMIT_JOBS` の CWE-78/400 クランプ検証に合格すること（`54/54` 内検証・実測 `1.71s`–`2.47s`）
- [x] `mk/test_suites.mk` の `make test_fast` が 2 フェーズ LPT 並列化され、既定（`SKIP_STATIC_GATES=0`: `63.67s`–`66.02s`）および `SKIP_STATIC_GATES=1`（`63.85s` `<= 65s`）の双方で一時ファイル競合ゼロ・100% PASS し、ベースライン `123.35s` から約 2× 高速化されること
- [x] `Makefile`（`PROTEUS_BOOT ?=`）・`mk/build.mk`（`INTERP_COMPILER_DEP`）・`bootstrap.sh`（`stage1_${mod}.{s,o}` 引継＆案内）が整合し、`./bootstrap.sh --quick --skip-stage0 && make -j4 vm` が `bin/proteus-boot` を上書きせず 14 モジュール再コンパイル 0 件・`58.81s` で完結すること
- [x] [.agents/AGENTS.md](../../../../.agents/AGENTS.md) および [verify-quality-gates/SKILL.md](../../../../.agents/skills/verify-quality-gates/SKILL.md) が段階的ブートストラップ・非同期オーバーラップ・重複ゼロ並列品質ゲート運用へ更新され、`make verify_md_links`（0 errors）が PASS すること
- [x] 新規 `make test_quality_gates_parallel`（54/54）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`・`make test_fast`・`make test_verify_regression`・`make check_scheme_no_diff`（0 diff）がすべて PASS し、実測結果が記録されること
