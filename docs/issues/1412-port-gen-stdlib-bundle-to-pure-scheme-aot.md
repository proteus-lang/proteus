---
ID: 1412
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] コアビルドの完全脱 Python 化: gen_stdlib_bundle.py の純粋 Scheme / AOT バイナリ化 (ID: 1412)

## 1. 概要 / Summary
`scripts/gen_stdlib_bundle.py`（582 行）は、現在コアビルド（`mk/build.mk` L8–30 における `build/stdlib_bundle.scm`、`build/stdlib_macros_only.scm`、`build/stdlib_macros_raw.scm`、`--embed-binary`）に唯一必須となっている Python スクリプトである。

既存の [scripts/gen_lib_registry_core.scm](../../scripts/gen_lib_registry_core.scm) + `build/gen_lib_registry` と同じ方式で純粋 Scheme 化＋AOT バイナリ化（`build/gen_stdlib_bundle`）を行い、通常ビルドから Python 依存を完全撤廃する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [scripts/gen_stdlib_bundle.py](../../scripts/gen_stdlib_bundle.py)
  - [scripts/gen_lib_registry_core.scm](../../scripts/gen_lib_registry_core.scm)（AOT ビルドヘルパ参照パターン）
  - [mk/build.mk](../../mk/build.mk)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [scripts/gen_stdlib_bundle.py](../../scripts/gen_stdlib_bundle.py) — 現行実装（置換対象・廃止または互換整理）
- [ ] [scripts/gen_lib_registry_core.scm](../../scripts/gen_lib_registry_core.scm) — 実装・AOT 化パターンの参照先
- [ ] [mk/build.mk](../../mk/build.mk) — `build/gen_stdlib_bundle` のビルド定義および L8–30 の呼び出し置換
- [ ] [Makefile](../../Makefile) — `GEN_STDLIB_BUNDLE_CMD` / `GEN_STDLIB_BUNDLE_DEP` 等の切替定義
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk) — `lint_sexpr` 対象登録およびパリティテストターゲット
- （新規作成予定: `scripts/gen_stdlib_bundle_core.scm`, `scripts/gen_stdlib_bundle.scm`, `tests/compiler/test_gen_stdlib_bundle.scm`）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1412-port-gen-stdlib-bundle-to-pure-scheme-aot`

1. （`/polish-issue` にて `scripts/gen_stdlib_bundle.py` の全フラグ・出力フォーマット・CWE-22/CWE-400 ガードを棚卸しし、詳細設計を確定する。）
2. `scripts/gen_stdlib_bundle_core.scm` / `scripts/gen_stdlib_bundle.scm` を実装し、AOT バイナリ `build/gen_stdlib_bundle` として `mk/build.mk` へ統合する。
3. 既存 Python 実装の出力（`stdlib_bundle.scm`, `--macros-only`, `--macros-raw`, `--embed-binary`）とのバイト完全一致検証を追加し、旧 `scripts/gen_stdlib_bundle.py` を廃止または互換ラッパとして整理する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `build/stdlib_bundle.scm`、`--macros-only`、`--macros-raw`、`--embed-binary` の各出力が既存 `scripts/gen_stdlib_bundle.py` とバイト完全一致（diff 0）すること
- [ ] CWE-22（パストラバーサル／NUL 拒否）および CWE-400（サイズ上限）ガードが継承・テストされていること
- [ ] `python3` 非使用で通常ビルドが完結すること
- [ ] `make lint_sexpr`、`make verify_zero_gauche`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）がすべて PASS すること
