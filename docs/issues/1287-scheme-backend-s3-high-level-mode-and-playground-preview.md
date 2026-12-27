---
ID: 1287
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] Scheme Backend Phase S3: 高水準可読 Scheme 出力モード（--target=scheme-high）＆ Browser Playground コード生成プレビュー統合 (ID: 1287)

## 1. 概要 / Summary
[DSN-33-51](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) の Phase S3 として、Tier 1（完全意味保存 `--target=scheme`）の上に以下の開発体験・エコシステム拡張を追加する。

- **`--target=scheme-high`**: `(lang scheme)` 関数・非エスケープ純粋関数を `bytevector` リニアメモリを介さない人間可読な高水準 R7RS Scheme として出力するオプトインモード（変換不能な関数は Tier 1 フォールバックまたは Fail-Closed 診断）。
- **Browser Playground プレビュー連携**: `ASM / C` コード生成プレビュータブで `Scheme` 出力を閲覧可能にする。

> ※ `--target=scheme-lib`（R7RS `define-library` 出力）は Phase S1.5（[Issue #1289](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)）へ前倒し・分離された。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-51 Proteus R7RS Scheme バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](./closed/1000-1499/1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/backends/scheme/`
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm)
- [ ] [playground.html](../../site/playground.html)
- [ ] [playground.js](../../site/playground.js)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1287-scheme-backend-s3-high-level-and-playground`

> （`polish-issue` フェーズで詳細化予定）

1. 非エスケープ純粋関数／`(lang scheme)` 関数を対象とした高水準 R7RS プリティプリント出力 `--target=scheme-high` を実装し、Tier 1 との出力等価性テストを追加する。
2. Wasm コード生成プレビュー（サイズ上限影響を確認した上で）および Browser Playground UI に `Scheme` プレビューターゲットを統合する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--target=scheme-high` 出力が対象純粋関数で Tier 1 と完全一致し、非対応構文は安全にフォールバックまたは Fail-Closed すること
- [ ] Playground プレビュー E2E・`verify_pages_site.py`・必須品質ゲートが PASS すること
