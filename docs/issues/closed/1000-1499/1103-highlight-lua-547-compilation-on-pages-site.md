# Issue #1103: GitHub Pages サイトへの Lua 5.4.7 C99 コンパイル実績およびベンチマーク追記

- **ID**: 1103
- **ステータス**: Closed
- **タイプ**: Documentation / Enhancement
- **担当**: UI/UX Designer / IT Strategist / Application Specialist / Project Manager
- **対象ファイル**:
  - `site/styles.css`
  - `site/index.html`
- **ブランチ**: `develop`

## 1. 背景と目的

Proteus の C99 コンパイラ (`bin/proteus-cc`) が単なる小規模 C テストにとどまらず、実戦規模の C99 コードベースである **Lua 5.4.7**（全 33 Translation Unit + `musl-1.2.5` 静的 `libc.a`）をセルフビルドでコンパイルでき、公式テストスイート `all.lua` (26 モジュール・171/171 checkpoint) や `big.lua` を通過して主要ワークロードで GCC 13.3 `-O2` を上回る性能を達成していることを Web サイト（`site/`）に明記する。

## 2. 実装概要

1. `site/styles.css`:
   - `.card-grid` を 2×2 レイアウト（`repeat(2, minmax(0, 1fr))`、モバイルは 1 列）へ調整。
   - `.bench-card-wide`・`.bench-lua-grid`・`w-lua-*` バー幅クラスを追加（外部 CDN・インラインスタイル不使用）。
2. `site/index.html`:
   - Hero リード文およびパイプラインパネルに Lua 5.4.7 + `musl-1.2.5` の C99 コンパイル実績を追記。
   - Core Architecture に 4 枚目のカード（`bin/proteus-cc` による Lua 5.4.7 全 33 TU + `musl-1.2.5` 完全静的 ELF `393,768 B` ビルド、`all.lua` / `big.lua` PASS、`string_pattern_pack` `0.948x`・`table_hash_array` `0.993x`）を追加。
   - Execution Modes を 5 モード化し、`bin/proteus-cc (C99 / Lua)` タブを追加。
   - Measured Benchmarks に `Lua 5.4.7 (bin/proteus-cc -O2 vs GCC 13.3 -O2)` の実測比較カード（出典: `benchmarks/BASELINE.md` §16）を追加。

## 3. 完了条件 (Definition of Done)

- [x] `make verify_pages verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` PASS
- [x] `bash .githooks/pre-commit` PASS
- [x] `docs/issues/README.md` および `docs/issues/closed/1000-1499/` へのクローズ・コミット完了
