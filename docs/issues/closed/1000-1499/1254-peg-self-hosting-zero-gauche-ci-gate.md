---
ID: 1254
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] test_peg_self_hosting_aot.sh の Gauche フォールバック撤廃と CI ゲート統合 (ID: 1254)

## 1. 概要 / Summary
[test_peg_self_hosting_aot.sh](../../../../tests/peg/test_peg_self_hosting_aot.sh) に残存していた旧 `RUN_SCHEME`（`gosh`）フォールバックを撤廃し、ゼロ Gauche 方針（`build/lint_sexpr` / `bin/proteus` 専用・fail-closed）へ統一した。
あわせて `generate_peg_meta_parser` / `test_peg_meta_parser_freshness` を `$(RUN_PROTEUS_SCRIPT)` 実行へ切り替え、`make verify_zero_gauche` の監査対象を `src/peg/` および `tests/peg/test_peg_self_hosting_aot.sh` まで拡張し、[.github/workflows/ci.yml](../../../../.github/workflows/ci.yml) へ PEG 自己ホスト・鮮度・AOT 検証ゲートを統合した。

---

## 2. トレーサビリティ / Traceability
- 関連資料: Issue #948, [1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md](1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md), [1251-peg-meta-grammar-parity-and-differential-oracle.md](1251-peg-meta-grammar-parity-and-differential-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_peg_self_hosting_aot.sh](../../../../tests/peg/test_peg_self_hosting_aot.sh)（`RUN_SCHEME`/`PYTHON` 撤去、fail-closed 化、3 者 SHA-256 完全一致チェック追加）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`generate_peg_meta_parser` / `test_peg_meta_parser_freshness` を `$(RUN_PROTEUS_SCRIPT)` 化、`test_peg_self_hosting_aot` 整理・`| $(LINT_SEXPR_DEP)` 追加、`verify_zero_gauche` 対象拡張）
- [x] [ci.yml](../../../../.github/workflows/ci.yml)（`PEG Self-Hosting, Freshness & Native AOT Gate` ステップ追加: 13 ステップ構成）

---

## 4. セキュリティ・運用制約 / Operational & Security Notes
- **Fail-Closed 原則**: `build/lint_sexpr` と `bin/proteus` の双方が不在の場合は外部 Scheme へフォールバックせず即座に `exit 1` で終了（隔離環境で実証済み）。
- **ゼロ Gauche 監査拡張**: `verify_zero_gauche` が `src/peg/` の `(gauche` および `src/peg/`・`tests/peg/test_peg_self_hosting_aot.sh` の `gosh` 参照を継続監査。
- **CI 統合順序**: `.github/workflows/ci.yml` で `make -j4 jit cng vm` 完了後に `make test_peg_meta_parser_freshness test_peg_self_hosting test_peg_self_hosting_aot` を実行。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `src/peg/` および `tests/peg/test_peg_self_hosting_aot.sh` に `gosh` / `gauche` 参照が 0 件。
- [x] `make verify_zero_gauche` が `src/peg/` と `tests/peg/test_peg_self_hosting_aot.sh` を監査して PASS。
- [x] `make test_peg_self_hosting test_peg_self_hosting_aot` が `bin/proteus` / `bin/proteus-boot` / `build/lint_sexpr` のみで PASS（Stage 1 == Stage 2 == `generated_meta_parser.scm` SHA-256 `393c8a1f042b...` 完全一致 + ネイティブ ELF 自己パース成功）。
- [x] [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml) が有効な YAML であり、PR/push ごとに PEG 自己ホスト AOT ゲートを実行する構成になっている。

---

## 6. 検証結果 / Verification Results (2026-12-26)
- **ゼロ Gauche 静的監査 & YAML 検証**:
  - `git grep -niE "gosh|gauche" -- src/peg/ tests/peg/test_peg_self_hosting_aot.sh`: 0 件 PASS
  - `python3 -c 'import yaml; yaml.safe_load(open(".github/workflows/ci.yml"))'`: `YAML OK: ['bootstrap-and-quality-gates'] 13 steps`
- **厳密ゼロ Gauche 実行検証（`gosh` 非存在の隔離 `PATH`）**:
  - `gosh absent from PATH` 確認下で `make verify_zero_gauche`・`make test_peg_meta_parser_freshness`（0 diff）・`bash tests/peg/test_peg_self_hosting_aot.sh`（3 者 SHA-256 `393c8a1f042bc23eaadff6d1fa70008749ca7cc5593c24a178017c7a47742a71`・`CALC_AOT_OK 11 13 2`・`META_AOT_OK 7 38 2500`）が全件 PASS
  - `build/lint_sexpr`・`bin/proteus` 不在の隔離ディレクトリで `test_peg_self_hosting_aot.sh` が非ゼロ終了（fail-closed）することを確認
- **CI ゲート & 品質ゲート**:
  - `make test_peg_meta_parser_freshness test_peg_self_hosting test_peg_self_hosting_aot`: PASS
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: PASS（`lint_sexpr` 671 ファイル、`test_lint_sexpr` 27 件、`check_scheme_no_diff` 0 diff lines vs `ecb2627`）
  - `./bootstrap.sh`: PASS（全 14 モジュール・`stage2-modular == stage3-modular` SHA-256 `7c725398dcaeec255bcd9f792e794891c5aaa0fbf2c5e0658746096fa00712e2` 完全一致）
  - `bash .githooks/pre-commit`: PASS（3/3 ゲート）
