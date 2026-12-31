---
ID: 1435
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Optimize Pre-Commit AOT Verifiers (`verify_wasm_stubs_parity` & `verify_sha256_core`) (ID: 1435)

## 1. 概要 / Summary
ウォーム状態の `pre-commit` ゲートで、`verify_wasm_stubs_parity` と `verify_public_claims` の 2 つの AOT 検証ツールが顕著なボトルネックとなっている。

### 実測ベースライン（`pre-commit` 各ゲート所要時間）

| ゲート | ゲート計測 | 直接実行 | 確認済み根本原因 |
| :--- | ---: | ---: | :--- |
| `verify_wasm_stubs_parity` | **6.71s** | **4.69s** | [verify_wasm_stubs_parity_core.scm](../../scripts/verify_wasm_stubs_parity_core.scm#L82) の `%vwsp-find-substr` がループ内の毎回 `(string->utf8 hay)` をソース全体へ適用しており O(N²) の変換・割付が発生 |
| `verify_public_claims` | **5.21s** | **4.95s** | [verify_sha256_core.scm](../../scripts/verify_sha256_core.scm) の純粋 Scheme SHA-256 が 15.4 MB の `bin/proteus-boot` を約 3.1 MB/s でハッシュ（ボックス化演算・汎用ベクタアクセス vs `sha256sum` 約 0.03s） |
| `lint_sexpr` | 2.07s | — | 副次的ボトルネック（765 ファイル走査） |
| `verify_pages_site` | 1.50s | — | 副次的ボトルネック |
| `verify_module_headers` | 1.46s | — | 副次的ボトルネック |
| `test_lint_dockerfile` | 0.70s | — | — |
| `verify_markdown_links` | 0.27s | — | — |
| `lint_dockerfile` | 0.23s | — | — |
| `test_lint_sexpr` | 0.19s | — | — |
| `test_verify_module_headers` | 0.17s | — | — |
| `test_r7rs_traceability` | 0.11s | — | — |
| `verify_zero_gauche` | 0.06s | — | — |

### 目標値
- `verify_wasm_stubs_parity`: **4.69s–6.71s → <0.2s**
- `verify_public_claims`: **4.95s–5.21s → <0.5s**
- ウォーム状態 `pre-commit` 全体: **<3s**

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [scripts/verify_wasm_stubs_parity_core.scm](../../scripts/verify_wasm_stubs_parity_core.scm)
  - [scripts/verify_sha256_core.scm](../../scripts/verify_sha256_core.scm)
  - [scripts/verify_public_claims_core.scm](../../scripts/verify_public_claims_core.scm)
  - [scripts/lint_sexpr_core.scm](../../scripts/lint_sexpr_core.scm)
  - [scripts/verify_pages_site_core.scm](../../scripts/verify_pages_site_core.scm)
  - [scripts/verify_module_headers_core.scm](../../scripts/verify_module_headers_core.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [scripts/verify_wasm_stubs_parity_core.scm](../../scripts/verify_wasm_stubs_parity_core.scm)
- [ ] [scripts/verify_sha256_core.scm](../../scripts/verify_sha256_core.scm)
- [ ] [scripts/verify_public_claims_core.scm](../../scripts/verify_public_claims_core.scm)
- [ ] [scripts/lint_sexpr_core.scm](../../scripts/lint_sexpr_core.scm)
- [ ] [scripts/verify_pages_site_core.scm](../../scripts/verify_pages_site_core.scm)
- [ ] [scripts/verify_module_headers_core.scm](../../scripts/verify_module_headers_core.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1435-perf-optimize-precommit-aot-verifiers`

1. `polish-issue` フェーズにて、`%vwsp-find-substr` 呼び出し側でバイトベクタ化（`string->utf8`）を 1 度だけ事前計算する O(N) 化を設計する。
2. `verify_sha256_core.scm` の非ボックス化/高速ビット演算・バイト配列チャンク処理、またはゼロ外部依存を維持したままの高速ハッシュ化方針（必要に応じて `verify_public_claims_core.scm` 側でのキャッシュ比較含む）および副次的 3 ツールのプロファイルを策定する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `verify_wasm_stubs_parity` が `<0.2s`、`verify_public_claims` が `<0.5s`、ウォーム `pre-commit` が `<3s` を達成する。
- [ ] 既存の検証結果・エラー検出件数（Fail-Closed 条件含む）が変更前と完全一致し、`pre-commit` が 100% PASS する。
