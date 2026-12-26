---
ID: 1082
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] bin/proteus のデフォルト実行モードを trace から tiered へ切替・統合 (ID: 1082)

## 1. 概要 / Summary
現行の `bin/proteus` は引数なしで起動した場合にデフォルトで `--mode=trace`（Core ANF ツリーウォーク＋メタトレース）が選択されるが、標準的なトップレベル `define` 関数やループでトレースが発火せず大幅に低速となっている。

実測ベースライン（2026-12-11）:
- `proteus`（既定 `--mode=trace`）: `fib(30)` **`6,915.43 ms`**、`loop(10M)` / `closure(1M)` / `list(100k)` / `sieve(100k)` が **>25,000 ms（タイムアウト）**。
- `proteus --mode=tiered`: 同一バイナリ内で `fib(30)` **`14.63 ms`**（**473 倍高速**）、`loop(10M)` **`25.29 ms`**、`tak(18,12,6)` **`9.80 ms`**。

本 Issue では `bin/proteus` のデフォルト実行モードを `tiered`（Tier-0 VM + Tier-1 CNG）へ切り替え、`--mode=trace` は明示的オプトイン（実験・検証用オプション）へ分離することで、既定のユーザー体験と開発資源の集中を図る。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1031: 階層型 JIT 実装](1031-implement-tiered-jit-from-bytecode-vm-to-cng-native.md)
  - [Issue #1073: 共通 CLI パーサ統合](1073-unify-proteus-interpreter-cli-parser-and-core-options.md)
  - [Issue #1078: Tiered JIT 昇格カバレッジ拡大](1078-expand-tiered-jit-promotion-coverage-for-bootstrap-compiler.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [cli_common.scm](../../../proteus/driver/cli_common.scm)
- [x] [jit.scm](../../../proteus/driver/jit.scm)
- [x] [test_bootstrap_diagnostics.sh](../../../proteus/tests/test_bootstrap_diagnostics.sh)
- [x] [Makefile](../../../proteus/Makefile)（L3165-3194 付近の CLI フラグ/モード検証ターゲット）
- [x] [ref_benchmarks.md](../../../docs/ref_benchmarks.md)（既定モード記述の更新）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1082-switch-proteus-default-mode-from-trace-to-tiered`

1. `cli_common.scm` の `cli-default-unified-mode`（L29-34）: `proteus-cng` 以外のフォールバックを `'trace` → `'tiered` に変更（呼び出し元は `jit.scm` L1579 のみ）。
2. `cli_common.scm` L608 のヘルプ文言を `default for proteus: tiered, proteus-cng: cng` に更新。L611 の `--mode=` 説明に `trace` が実験用オプトインである旨を追記。
3. `--jit` / `--jit=on` / 引数なしが `tiered` に解決されること、`--no-jit`・`--mode=eval|trace|cng` の明示指定が従来通り優先されることを確認（`--no-jit` と `--mode` の排他検証は既存ロジックを維持）。
4. `proteus/Makefile` の既存モード検証（L3165-3194）で、暗黙の既定が trace である前提のアサーションがあれば `--mode=trace` 明示へ修正し、既定=tiered の検証（`--stats` で promotions/dispatches を確認）を追加。
5. `test_bootstrap_diagnostics.sh` に、フラグ無し `bin/proteus -p` で `fib(30)` 等が tiered 同等に完走し、`--mode=trace` 明示でも動作する回帰テストを追加。
6. `docs/ref_benchmarks.md` 等ドキュメントの「既定モード」記述を更新（`build/*_combined.scm` は生成物のため直接編集せず再ビルドで反映）。
7. セキュリティ考慮: 新規入力経路なし。ただし既定変更により Tier-1 CNG のネイティブコード生成が全利用者の既定経路となるため、`--fuel`/`--max-stack` ガードと GC プロファイル（`PROTEUS_GC_PROFILE`）下での動作が維持されることを既存テストで確認する。
8. 互換性リスク: trace 前提のスクリプトは `--mode=trace` 指定で救済可能。R7RS スイート結果（848/923）が退行しないことを確認。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 引数なしの `bin/proteus` が `tiered` で動作し、`fib(30)` が 100 ms 未満（目標 ≒15 ms）で完走する。
- [x] `--mode=trace` / `--mode=eval` / `--no-jit` / `proteus-cng`（既定 cng）の挙動が不変。
- [x] `--help` 出力が新既定を正しく記載。
- [x] R7RS 準拠スイートが退行なし（`848/923 PASS` 以上）。
- [x] `make format`・`make static_analysis`・`make test`（proteus 側の該当テスト含む）が全 PASS、`verify-quality-gates` PASS。
- [x] 手動確認: `echo '(display (+ 1 2))' | bin/proteus --stats` 等で mode 表示/動作を確認。
