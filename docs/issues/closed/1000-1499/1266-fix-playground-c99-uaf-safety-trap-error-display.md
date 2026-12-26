---
ID: 1266
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [BUG/SEC] Playground C99「UAF 安全トラップ (Shadow Memory)」サンプルがエラー表示になる不具合の修正 (ID: 1266)

## 1. 概要 / Summary
Playground の C99 コンパイラモードでサンプル「`C99 / UAF 安全トラップ (Shadow Memory)`」（`c99-bounds-trap`）を実行すると、赤色の「エラー」ステータスおよび `[LIR VM Trap: use-after-free]`（`stdout` 空）が表示され、サンプル自体が壊れているように見えていた不具合を修正した。

`proteus-cc.wasm` の LIR VM 自体は `rc=0` で意図通りの決定論的 Use-After-Free 検知（`TRAP\nuse-after-free\x1fHeap use-after-free read\x1f...`）を返していた。本修正では Worker 応答へ構造化 `trap` メタデータを追加し、UI 側で明示許可リスト一致のメモリ安全トラップを専用アンバー配色 `data-state="trap"`（「安全トラップ検知」／`"Safety Trap Caught"`＋詳細説明）で表示するようにした。併せて `c99-bounds-trap` サンプルへ `free(p)` 前の経過 `printf` 出力を追加した。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)（`runC99Preset`: `TRAP\n` 応答へ構造化 `trap: { type, message, pc, steps }` 追加、後方互換 `ok: false`/`error` 維持）
- [x] [site/playground.js](../../../../site/playground.js)（`C99_SAFETY_TRAP_TYPES` / `isC99SafetyTrap`、日英 `I18N` `safetyTrapStatus`/`safetyTrapResult`、`renderResponse` `data-state="trap"` 分岐、`c99-bounds-trap` 経過出力追加）
- [x] [site/styles.css](../../../../site/styles.css)（ダーク／ライト両対応の `[data-state="trap"]` アンバー配色、zero-CLS、CSS 波括弧 `398==398`）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（`c99-bounds-trap` `stdout`＋`use-after-free`＋3 ターゲット codegen、`#1266` 構造化 `trap`/許可リスト/JA-EN/CSS 検証）
- *(参照元 SSOT・無改変)*: [src/vm/lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)

---

## 3. セキュリティ対策 / Security Mitigations
- **CWE-79（XSS）**: `trap.type` / `trap.message` / `trap.pc` / `trap.steps` を `textContent` のみで描画（`innerHTML` ゼロ）、CSP `'self'` 維持。
- **CWE-20（未検証入力の誤分類）**: 許可リスト `C99_SAFETY_TRAP_TYPES`（`use-after-free`, `heap-out-of-bounds`, `out-of-bounds`, `double-free`, `invalid-jmp-buf`）のみ `data-state="trap"` へ分類。未知トラップ・`out-of-fuel`・コンパイル／構文エラーは Fail-Closed で `data-state="error"` 維持。
- **Zero-CLS / WCAG AA**: 枠線色・文字色のみ変更し寸法不変、ダーク／ライト両テーマでアンバー配色を適用。

---

## 4. 検証結果 / Verification
Target Branch: `fix/1266-fix-playground-c99-uaf-trap-ux`

- `PROTEUS_CC_WASM=site/playground-assets/proteus-cc.wasm bash tests/backend/test_proteus_cc_wasm_e2e.sh`: **PASS**（6/6 グループ、`5,786,729 B`、4 imports）
- `bash tests/backend/test_playground_site_e2e.sh`: **PASS**（全 4 グループ、CSS `398==398`、`#1247` `34/34` runs / `22/22` compiles / `15/15` C99 codegen、`#1266` 構造化 `trap`・許可リスト・JA/EN・テーマ CSS、HTTP 200×25）
- `python3 scripts/verify_pages_site.py`: **PASS**
- `python3 scripts/verify_public_claims.py --check`: **PASS**
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（`lint_sexpr` `671/671`、`test_lint_sexpr` `27/27`、R7RS トレーサビリティ `100% PASS`）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `proteus-cc.wasm` の `TRAP\n` 応答で Worker が構造化 `trap`（`type`, `message`, `pc`, `steps`）を返し、既存 `error` / `stdout` / `lir` 後方互換性を維持していること
- [x] Playground で「`C99 / UAF 安全トラップ (Shadow Memory)`」を実行した際、`data-state="trap"`（アンバー配色・zero-CLS）で「安全トラップ検知」／日英説明テキストおよび `free(p)` 前の経過出力（`stdout`）が表示されること
- [x] 未知トラップ・`out-of-fuel`・実際の C99 コンパイル／構文エラーは Fail-Closed で `data-state="error"` および既存復帰導線を維持すること
- [x] `test_proteus_cc_wasm_e2e`、`test_playground_site_e2e`、`verify_pages_site.py`、`verify_public_claims.py --check`、`verify_zero_gauche`、`lint_sexpr`、`test_lint_sexpr` が全件 PASS すること
