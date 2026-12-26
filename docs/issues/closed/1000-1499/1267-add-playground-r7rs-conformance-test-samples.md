---
ID: 1267
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Playground Scheme / Wasm コンパイラで tests/r7rs/r7rs_tests.scm を実行できるサンプルの追加 (ID: 1267)

## 1. 概要 / Summary
Playground の Scheme モード（`cat: "lang"`）から、公式 Chibi 由来 R7RS 準拠テストスイート（[tests/r7rs/r7rs_tests.scm](../../../../tests/r7rs/r7rs_tests.scm)、2,564 行 / 75,675 B、20 セクション、3-Clause BSD ライセンス）をワンクリックで実行できるよう、**SSOT 同期生成＆遅延 `fetch` 方式の 2 サンプル**を追加した（`site/playground.js` の初期バンドル肥大化を防止）。

### 1.1 追加サンプルと実測結果
| サンプル ID | 表示名（JA / EN） | アセット（bytes / SHA-256 先頭） | 実測結果 | 既定 Fuel |
| :--- | :--- | :--- | :--- | :---: |
| **`r7rs-aot`** | `R7RS 準拠テスト (VM + Wasm 生成)` / `R7RS Conformance (VM + Wasm AOT)` | [r7rs_aot_sample.scm](../../../../site/playground-assets/r7rs_aot_sample.scm)（`15,070 B` / `9c188662b52a...`、7 セクション） | VM: **`234 passed, 0 failed`**（`341.9 ms`, `rc=0`）<br>AOT: **`234 passed, 0 failed`**（`compile=5.67s`, `wasm=1,610,270 B`, `run=5.0 ms`, `rc=0`） | `200000` |
| **`r7rs-full`** | `R7RS 公式フルテスト (r7rs_tests.scm / VM)` / `R7RS Full Suite (r7rs_tests.scm / VM)` | [r7rs_full_sample.scm](../../../../site/playground-assets/r7rs_full_sample.scm)（`68,699 B` / `1ac382ebee45...`、19 セクション） | VM: **`991 passed, 19 known diffs, 0 traps`**（`634.3 ms`, `rc=0`）<br>UI: `#1261` により `Wasm 生成` 自動無効＋ツールチップ<br>AOT 直接実行: CWE-400 `32 KiB` 上限でクリーン拒否（`rc=-1`） | `2000000` |

> `6.2 Numbers` は大規模 bignum の fuel 制限検証専用のため一括サンプルからは除外し、ヘッダ注記とともに [test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh) での継続検証を維持。

---

## 2. トレーサビリティ / Traceability
- 参照元 SSOT・既存ハーネス:
  - [tests/r7rs/r7rs_tests.scm](../../../../tests/r7rs/r7rs_tests.scm)（SSOT・3-Clause BSD、無改変）
  - [tests/backend/test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh)
- 関連 Issue:
  - [Issue #1245 (Playground Wasm 継続・R7RS 準拠修正)](./1245-fix-playground-wasm-continuations-and-r7rs-conformance.md)
  - [Issue #1261 (Playground Wasm 生成 Fail-Closed ホワイトリスト修正)](./1261-fix-playground-wasm-compile-failures-by-mode-and-sample.md)
  - [Issue #1265 (Wasm32 AOT 再入可能 `call/cc` 修正)](../../1265-fix-playground-scheme-wasm-aot-reentrant-call-cc-error.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [scripts/gen_playground_r7rs_samples.py](../../../../scripts/gen_playground_r7rs_samples.py)（新規: SSOT 決定論的生成＆`--check` 鮮度検証）
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（生成呼出＆`manifest.json` `r7rsSamples` 出力）
- [x] [site/playground-assets/r7rs_aot_sample.scm](../../../../site/playground-assets/r7rs_aot_sample.scm)・[r7rs_full_sample.scm](../../../../site/playground-assets/r7rs_full_sample.scm)（新規生成 SSOT アセット）
- [x] [site/playground-assets/manifest.json](../../../../site/playground-assets/manifest.json)（`r7rsSamples` メタデータ追加）
- [x] [site/playground.js](../../../../site/playground.js)（日英スニペット追加、`snippetLoadSeq` 世代ガード＆キャッシュ付き `loadBundledSampleSource`、`applySnippet` 連携）
- [x] [scripts/verify_pages_site.py](../../../../scripts/verify_pages_site.py)（CWE-22 相対パス・bytes・SHA-256・3-Clause BSD・SSOT 鮮度検証）
- [x] [tests/backend/test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh)（`[3/3]` 実 Wasm 検証追加）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（負例 2 件、35 スニペット／34 実行／22 ライブコンパイル、HTTP 200×25 検証追加）

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-22**（パストラバーサル / 外部 URL 読込） | 任意パス・外部オリジンからの読込 | `resolveBundledSamplePath` で `^playground-assets/[A-Za-z0-9_.-]+\.scm$` のみ許可・`..` 拒否。`verify_pages_site.py` 負例検証 PASS |
| **CWE-79**（XSS） | 取得した `.scm` の DOM 挿入 | `sourceArea.value` / `textContent` のみ使用（`innerHTML` ゼロ）、CSP `'self'` 維持 |
| **CWE-362**（非同期レース状態） | `fetch` 中のスニペット切替による古い応答の上書き | `snippetLoadSeq` 単調増加トークンで世代管理し、同期スニペット切替時も無効化 |
| **CWE-400**（UI フリーズ / 実行暴走） | 大容量ソースのハイライト遅延や過剰実行 | `r7rs_full_sample.scm`（68.7 KB > `HIGHLIGHT_MAX_CHARS=32768`）は自動プレーン表示、`fuel` 上限（`200000`/`2000000`）、`proteus-compiler.wasm` 32 KiB 拒否確認 |
| **ライセンス遵守** | 著作権表示欠落 | Chibi-Scheme 3-Clause BSD ライセンスヘッダを両ファイルに原文保持し `verify_pages_site.py` で静的強制 |

---

## 5. 実装・検証結果 / Implementation & Verification
Target Branch: `feat/1267-add-playground-r7rs-test-samples`

- `python3 scripts/gen_playground_r7rs_samples.py --check`: **PASS**（`15070 B / 7 sections AOT`, `68699 B / 19 sections full`）
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML, 5 JS, 11 required assets, `r7rsSamples` bytes/SHA-256/BSD/SSOT verified）
- `make test_playground_r7rs_wasm`: **PASS**（VM 20 sections `991 pass` / `0 traps` + Compiler 13 probes + `[3/3]` `r7rs_aot_sample.scm` VM/AOT **`234/0`** + `r7rs_full_sample.scm` VM **`991 pass / 0 traps`**）
- `bash tests/backend/test_playground_site_e2e.sh`: **PASS**（全 4 グループ、CWE-22/SHA-256 負例含む、`34/34` runs、`22/22` live compiles、`15/15` C99 codegen、DOM `207/207`、HTTP 200×25）
- `python3 scripts/verify_public_claims.py --check`: **PASS**
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（`lint_sexpr` `671/671`、`test_lint_sexpr` `27/27`、R7RS トレーサビリティ `100% PASS`）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `r7rs-aot`（`site/playground-assets/r7rs_aot_sample.scm`）が `proteus-vm.wasm`（「実行」）および `proteus-compiler.wasm`（「Wasm 生成」→ Wasm32 AOT）の双方で **`0 failed`**・正常終了すること
- [x] `r7rs-full`（`site/playground-assets/r7rs_full_sample.scm`）が `proteus-vm.wasm`（「実行」）で **`>= 990 passed` / `0` traps** で完了し、`Wasm 生成` が `#1261` の Fail-Closed ルールにより VM 専用無効＋ツールチップ表示されること
- [x] 遅延 `fetch` に `snippetLoadSeq` レース保護・エラー時非破壊ハンドリング・`manifest.json` 相対パス制限が実装されていること
- [x] 両アセットが `tests/r7rs/r7rs_tests.scm` から決定論的に生成され、3-Clause BSD ライセンスヘッダと SSOT 鮮度が `scripts/verify_pages_site.py` で静的強制されていること
- [x] `test_playground_r7rs_wasm`、`test_playground_site_e2e`、`verify_pages_site.py`、`verify_public_claims.py --check`、`verify_zero_gauche`、`lint_sexpr`、`test_lint_sexpr` が全件 PASS すること
