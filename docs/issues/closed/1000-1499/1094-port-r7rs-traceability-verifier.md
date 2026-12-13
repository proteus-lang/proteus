---
ID: 1094
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-13
---

# [FEAT/ENH] `verify_r7rs_traceability.py` 移植 ＆ `test_r7rs_traceability` ゲート有効化 (ID: 1094)

## 1. 概要 / Summary
`/workspace/arxiv-security-papers/scripts/verify_r7rs_traceability.py` を本リポジトリの Phase 3 構成（`lib/core/*.scm`, `lib/**/*.sld`, `src/frontends/scheme/`, `docs/ref_r7rs_compliance.md`）に合わせて [scripts/verify_r7rs_traceability.py](../../../scripts/verify_r7rs_traceability.py) へ移植し、`make test_r7rs_traceability` を正常稼働させた。あわせて [tests/r7rs/run_r7rs_jit_cng.py](../../../tests/r7rs/run_r7rs_jit_cng.py) 内の旧パス表記も更新した。

---

## 2. 検証結果 / Verification Results
- `make test_r7rs_traceability`: 4/4 PASS（112 `.sld`、49 `lib/core/*.scm`、フロントエンド `[R7RS §...]` タグ、`docs/ref_r7rs_compliance.md`）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: PASS
- `make test_r7rs_cond_expand test_r7rs_include_ci test_r7rs_time test_r7rs_define_macro_loader`: PASS
