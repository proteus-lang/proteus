---
ID: 1365
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen 生成 <dsl>c の .rodata 辞書凍結（0ms 起動）＆ ウォームキャッシュ高速化（bitwise-arithmetic-shift インライン化・ネイティブ SHA-256 フック） (ID: 1365)

## 1. 概要 / Summary
Workbench ライブラリの外部 `.sld` 分離と `.ucng` / `.ubc` キャッシュ化（[Issue #1150](./closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)）により全体構成のモジュール性は高まった一方、以下の起動・キャッシュ性能ボトルネックが残っている。

1. **生成 `<dsl>c` の辞書・文法オートマトン初期化コスト**: コンパイラ本体には `.rodata` 凍結シリアライズ基盤（[Issue #883](./closed/0500-0999/883-implement-freeze-graph-serialization-and-rodata-guard.md) / [Issue #890](./closed/0500-0999/890-integrate-freeze-serialized-rodata-into-elf-emitter.md)）が存在するにもかかわらず、Direct Cogen が生成するスタンドアロン `<dsl>c` の組み込み辞書や PEG 文法テーブルが起動時にヒープ構築されており、0ms 起動の `.rodata` 埋め込みが徹底されていない。
2. **ウォームキャッシュ SHA-256 検証の `idiv` 負荷**: Pure-Scheme 経路での SHA-256 ハッシュ計算において `bitwise-arithmetic-shift` が汎用手続き呼出し・`idiv` 相当に落ちており、インクリメンタル開発時の `.ucng` / `.ubc` 鮮度検証オーバーヘッドになっている。

本 Issue では、生成 `<dsl>c` への `.rodata` 辞書凍結徹底と、`bitwise-arithmetic-shift` の直接シフト命令インライン化（`shl`/`shr`/`sar`）＋ネイティブ SHA-256 フック（[sha256.sld](../../lib/proteus/contrib/sha256.sld) 連携）により、起動・キャッシュ検証を劇的に高速化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #883 (Freeze Graph Serialization & .rodata Guard)](./closed/0500-0999/883-implement-freeze-graph-serialization-and-rodata-guard.md)
  - [Issue #890 (Integrate Freeze-Serialized .rodata into ELF Emitter)](./closed/0500-0999/890-integrate-freeze-serialized-rodata-into-elf-emitter.md)
  - [Issue #1150 (Per-Library .ubc/.ucng Cache & AOT Split Object Linking)](./closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [ucng_cache.scm](../../src/driver/ucng_cache.scm)
  - [sha256.sld](../../lib/proteus/contrib/sha256.sld)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [value_tagging.scm](../../src/workbench/value_tagging.scm)
- [ ] [ucng_cache.scm](../../src/driver/ucng_cache.scm)
- [ ] [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)
- [ ] [sha256.sld](../../lib/proteus/contrib/sha256.sld)
- [ ] `tests/workbench/test_cogen_rodata_and_cache_perf.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1365-cogen-rodata-freeze-and-fast-sha256-cache`

> （`polish-issue` フェーズで詳細化予定）

1. Direct Cogen のスタンドアロン `<dsl>c` 合成器（`synthesize-compiler-cli-source`）で、不変の PEG 文法テーブル・演算子辞書・静的ルックアップ表を `freeze-serialize-to-rodata` 経由で `.rodata` へ配置し、起動時ヒープ割付・GC ルート走査を排除する。
2. [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm) で定数シフト量および安全範囲 `bitwise-arithmetic-shift` を直接 `%shl` / `%sar` へインライン展開し、`idiv` 経由のフォールバックを撲滅する（Scheme 既定セルフホスト出力への影響は `check_scheme_no_diff` または明示ゲートで検証）。
3. [ucng_cache.scm](../../src/driver/ucng_cache.scm) のキャッシュ鮮度検証で Dual-Mode ネイティブ SHA-256 フック（[sha256.sld](../../lib/proteus/contrib/sha256.sld)）を利用可能にし、Pure Scheme 結果とのビット完全一致＋ウォーム起動レイテンシ改善を実測する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 生成 `<dsl>c` の不変文法テーブル・辞書が ELF `.rodata` セクションへ配置され、書き込み保護違反がハードウェアトラップされること
- [ ] `bitwise-arithmetic-shift` インライン化およびネイティブ SHA-256 フックにより、Pure Scheme 版とハッシュ値が 100% 一致しつつウォームキャッシュ検証時間が有意に短縮されること
- [ ] `make test_workbench_cogen`、`make test_dual_mode_sld`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
