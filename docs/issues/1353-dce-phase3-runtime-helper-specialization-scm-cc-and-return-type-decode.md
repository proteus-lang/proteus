---
ID: 1353
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DCE Phase 3e: ランタイムヘルパーの分岐特化・インライン化（scm-cc? 使用条件コード限定展開・pf 除去 ＆ 戻り値型マスクによる scm-decode-value / scm-print-value / scm-u8 削減） (ID: 1353)

## 1. 概要 / Summary
現行の `--dce-output` は「ランタイム関数単位」の Tree-Shaking を実現しているが、生き残ったランタイムヘルパー内部に大量の**未使用分岐と連鎖依存ヘルパー**が残存している。

1. **`scm-cc?` の肥大分岐と `pf`（NaN パリティ）分岐**: プログラム中で `'jne` しか使われていなくても、`je`/`jl`/`jle`/`jg`/`jge`/`jb`/`jbe`/`ja`/`jae`/`jp`/`jnp` および FP 専用の `pf != 0` 分岐（[180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)）が丸ごと残る。
2. **`scm-decode-value` / `scm-print-value` の未使用型タグ分岐**: [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)（L432）は `full` と `scalar-only?` の 2 択しか持たないため、エントリ関数が静的に整数（fixnum）しか返さない場合でも `#f` / `#t` / `'()` / 文字（`modulo u 256 = 14`）の分岐が残り、文字分岐のためだけに **`scm-u8`** が生存し続ける。

本 Issue では、ランタイムヘルパー内部の**使用分岐特化・定数条件コードのインライン展開・エントリ戻り値型タグマスク伝播**を導入し、生成コードの最小化と可読性を一段引き上げる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)
  - [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm)
  - [180c_scheme_high.scm](../../src/backends/scheme/180c_scheme_high.scm)
  - [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)
  - [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)
- 連携 Issue:
  - [Issue #1352 (未使用 fregs / flags 除去)](./1352-dce-phase3-unused-fregs-flags-and-live-register-compaction.md)
  - [Issue #1355 (全 5 バックエンド出力 DCE 効果ラチェット検証)](./1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)
- [ ] [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm)
- [ ] [180c_scheme_high.scm](../../src/backends/scheme/180c_scheme_high.scm)
- [ ] [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)
- [ ] [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)
- [ ] `tests/backend/test_backend_dce_helper_spec.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1353-dce-phase3-runtime-helper-specialization`

> （`polish-issue` フェーズで詳細化予定）

1. **`scm-cc?` 特化 / インライン化**: `--dce-output` 時、`uses-fp? = #f` であれば `pf`（NaN パリティ）チェックを完全に除去し、定数条件コード（例：`'je`, `'jne`, `'jl`, `'jle`, `'jg`, `'jge`, `'jb`, `'ja`）は呼出しサイトへ直接インライン式として展開するか、実際に使用された条件コードのみの極小 `scm-cc?` を生成する。
2. **エントリ戻り値型マスク伝播**: LIR / [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm) からエントリ戻り値の可能タグビットマスク（`fixnum` / `bool` / `null` / `char` / `heap` / `unknown`）を安全に保守推定し、`scm-decode-value` と `scm-print-value` には到達可能なタグ分岐のみを生成する（例：fixnum 確定時は `(scm-s64 (scm-sar (scm-u64 v) 2))` のみとし、`scm-u8` を完全消去）。
3. `unknown` タグや動的型返却（例：`if` で整数と文字・文字列を返し分ける場合）では保守的に該当分岐をすべて残す Fail-Closed テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 整数のみ使用・単一条件コードのみのプログラムで `scm-cc?` の未使用分岐および `pf` チェックが消滅すること
- [ ] 整数返却確定プログラムで `scm-decode-value` / `scm-print-value` から `#f`/`#t`/`'()`/文字分岐および `scm-u8` が完全に消滅すること
- [ ] 複数型（整数・真偽値・文字・文字列・ペア・ベクタ・浮動小数点 NaN 比較）を返すプログラムで一切の誤特化が発生しないこと
- [ ] `make test_backend_dce_phase1`、`make test_playground_site_e2e`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
