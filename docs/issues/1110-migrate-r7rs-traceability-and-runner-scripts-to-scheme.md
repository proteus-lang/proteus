---
ID: 1110
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Phase 3: R7RS トレーサビリティ検証およびマルチエンジン R7RS テストランナーの Proteus Scheme 移行 (ID: 1110)

## 1. 概要 / Summary
Issue #1108 の POSIX 拡張を前提として、`scripts/verify_r7rs_traceability.py`（ディレクトリ再帰走査＋正規表現検証）および `tests/r7rs/run_r7rs_jit_cng.py`（S 式分割＋並列サブプロセス＋タイムアウト監視）を Proteus Scheme へ移行する。

---

## 2. トレーサビリティ / Traceability
- 関連資料: [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md)
- 前提 Issue: [1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [scripts/verify_r7rs_traceability.py](../../scripts/verify_r7rs_traceability.py)
- [ ] [tests/r7rs/run_r7rs_jit_cng.py](../../tests/r7rs/run_r7rs_jit_cng.py)
- [ ] [scripts/run_scheme_shard.scm](../../scripts/run_scheme_shard.scm)（並列実行パターンの参照先）
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk)
- [ ] [.githooks/pre-commit](../../.githooks/pre-commit)
- [ ] [.github/workflows/ci.yml](../../.github/workflows/ci.yml)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1110-migrate-r7rs-traceability-and-runner-scripts-to-scheme`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] R7RS トレーサビリティ検証およびマルチエンジン R7RS テストランナーが Proteus Scheme で実装されること
- [ ] `make test_r7rs_traceability`・`make test_r7rs_jit_cng`・`make test_r7rs_aot` がすべて PASS すること
