---
ID: 1278
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] proteus-cc コンパイラの関数単位アリーナ解放/世代別 GC・O(1) 文字列長および大型 TU メモリ・時間回帰ゲート (ID: 1278)

## 1. 概要 / Summary
`bin/proteus-cc` は高速化のため `(!gc none)`（32 GB `MAP_NORESERVE` バンプヒープ）で動作しており、コンパイル中の一時アロケーションが回収されない。CPython 3.12.12 の超大型 TU（`Python/pystate.c`, `Parser/parser.c`, `Objects/unicodeobject.c`, `Python/ceval.c` 等）を `-O` でビルドした際、LIR/x86 パスの O(N²) 走査や `substring` 大量生成と相まって数 GB〜10 GB 超の RAM/Swap を消費し、WSL2（12 GB RAM / 8 GB Swap）の枯渇・IDE 切断を引き起こした。さらに PEG 診断生成（`calc-line-col`）では O(N) の `string-length` 呼び出しにより不正初期化子で 20 秒超の停滞（CWE-400）が発生した。

本 Issue では、関数単位のスクラッチアリーナ巻き戻し（または世代別 GC の有効化）、ホットパスの `assq`/`substring` 排除と O(1) 文字列バイト長化、および大型 TU に対する RSS・時間上限の回帰ゲートを整備し、並列ビルド（`make -j4`）でもメモリ膨張しないスケーラブルなコンパイラ基盤を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1259 (CPython 3.12 Phase P3)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [DSN-33-49 Proteus CPython 3.12 (C11) コンパイル設計書](../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [ ] [141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm)
- [ ] [runtime.scm](../../src/peg/runtime.scm)
- [ ] [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm)
- [ ] [133b_lir_liveness_forward.scm](../../src/lir/133b_lir_liveness_forward.scm)
- [ ] [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [tests/c99/](../../tests/c99/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1278-proteus-cc-arena-gc-and-large-tu-budget`

> （`polish-issue` フェーズで詳細化予定）

1. `proteus-cc` において、1 関数コンパイル完了ごとにスクラッチ領域を巻き戻すアリーナ管理（またはチューニング済み世代別 GC）を設計・評価する。
2. LIR / x86 Peephole ホットパスに残存する `assq`・`substring` を整数 ID `vector` / ハッシュテーブル / ゼロ割当走査へ置換し、文字列表現のバイト長キャッシュによる `string-length` O(1) 化を検討・実装する。
3. 大型 C TU（`pystate.c`, `parser.c`, `unicodeobject.c`, `ceval.c` 相当）に対するコンパイル時間・RSS 上限の自動回帰ゲートを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 大型 TU（合成または CPython コア代表 TU）の並列ビルドで RSS 上限・時間上限が安定して守られること
- [ ] 文字列長・診断経路の CWE-400 回帰テストが PASS すること
- [ ] 既存 C99 回帰および必須品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
