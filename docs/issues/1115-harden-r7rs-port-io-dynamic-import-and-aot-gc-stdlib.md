---
ID: 1115
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 Step 1-1: R7RS-small ポート I/O ストリーム堅牢化・インタプリタ動的 import ＆ 既存 R7RS-large 統合・AOT GC 有効 stdlib 整備 (ID: 1115)

## 1. 概要 / Summary
[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-1）として、TCP / HTTP 通信およびライブラリ分割実行の前提となる以下 4 点を整備する：
1. R7RS-small §6.13 ポート I/O（[lib/core/port.scm](../../lib/core/port.scm)）の short-write 再送ループ、`EINTR` リトライ、EOF と `-EAGAIN`/負の `errno` の厳密分離、非ブロック部分読み出し `port-read-some-bytevector!` の実装。
2. インタプリタ群（特に `proteus-vm` で no-op となっている `(import ...)`）での R7RS §5.2/§5.6 動的インポート解決（`only`/`except`/`prefix`/`rename` ＆ `-I`/`-A` ロードパス連動）。
3. 既に `lib/core/` に実装済みだがインタプリタへ未結合の R7RS-large / SRFI ライブラリ（`hashtable`, `json`, `regex`, `text`, `flexvector` 等）の `bin/proteus`・`bin/proteus-vm` 結合と `%lookup-library-exports` 登録。
4. AOT コンパイラ（`--target=elf`）向けに GC 有効標準ライブラリオブジェクト `build/proteus_stdlib_gc.o` とシンボル境界規約（コア層 vs `.sld` 展開層）を整備。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.1 / §4.7 / §7.2](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/port.scm](../../lib/core/port.scm)
- [ ] [lib/core/eval.scm](../../lib/core/eval.scm)
- [ ] [src/vm/bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [src/driver/jit.scm](../../src/driver/jit.scm)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [src/driver/entries/stdlib_entry.scm](../../src/driver/entries/stdlib_entry.scm)
- [ ] `src/driver/entries/stdlib_gc_entry.scm`（新規予定）
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] `tests/r7rs/`（ポート I/O・動的 `import`・GC 有効 AOT 回帰テスト新規追加予定）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] [lib/core/port.scm](../../lib/core/port.scm) で short-write 再送、`EINTR` 再試行、`EOF` (`0`) と `-EAGAIN`/`errno` の判別が動作し単体テストを通過すること
- [ ] 全 4 インタプリタモードおよび AOT (`--target=elf`) 双方で `(import (scheme hash-table) (scheme json) (scheme regex))` 等が動作すること
- [ ] `build/proteus_stdlib_gc.o` がビルドされ、`driver.scm` が `gc-mode` に応じて自動リンク選択すること（`make check_scheme_no_diff` に影響を与えないこと）
- [ ] 既存 923 R7RS テスト（4 モード＋AOT）、`./bootstrap.sh`（`stage2 == stage3`）、および Pre-Commit 品質ゲートをすべて通過すること
