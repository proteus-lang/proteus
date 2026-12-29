---
ID: 1370
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] bitwise-arithmetic-shift の LIR 直接シフト命令（shl/shr/sar）インライン化による proteus-vm .ubc ウォーム起動 2〜3ms 化 (ID: 1370)

## 1. 概要 / Summary
`proteus-vm` の `.ubc` キャッシュウォーム起動がコールド起動より遅くなる逆転現象の最大要因は、キャッシュ整合性検証（Pure-Scheme SHA-256）内で呼ばれる `bitwise-arithmetic-shift` が汎用手続き呼出し＋`quotient`（`idiv` 命令約 200 万回）へ落ちている点にある。

本 Issue では、[129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)（および VM バイトコードコンパイラ）にて `bitwise-arithmetic-shift`（特に定数シフト量および安全範囲 `[-60, 60]` の fixnum 入力）をネイティブ 1 命令（x86-64 `shl` / `sar` / `shr`、AArch64 `lsl` / `asr` / `lsr`）へ直接インライン展開する。これにより SHA-256 検証および全ビット演算ワークロードを一桁以上高速化し、`.ubc` ウォーム起動を 2〜3 ms 台へ短縮する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1150 (Per-Library .ubc/.ucng Cache & AOT Split Object Linking)](./closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)
  - [ucng_cache.scm](../../src/driver/ucng_cache.scm)
- 連携 Issue:
  - [Issue #1365 (Direct Cogen 生成 <dsl>c の .rodata 辞書凍結 ＆ キャッシュ高速化)](./1365-cogen-rodata-frozen-tables-and-fast-sha256-cache-startup.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [150a_aarch64_isel.scm](../../src/backends/aarch64/150a_aarch64_isel.scm)
- [ ] [ucng_cache.scm](../../src/driver/ucng_cache.scm)
- [ ] `tests/compiler/test_bitwise_shift_inline_perf.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1370-inline-bitwise-arithmetic-shift`

> （`polish-issue` フェーズで詳細化予定）

1. [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm) で `(bitwise-arithmetic-shift x k)` に対する高速パスを追加する。
   - 右シフト（`k < 0`・定数）：fixnum タグ検査後、直接算術右シフト＋タグ再整形（`idiv` 完全ゼロ、負数切捨て方向が R7RS/SRFI-151 仕様と完全一致することを検証）。
   - 左シフト（`k >= 0`・定数）：オーバーフローしない安全範囲は直接 `%shl`、bignum 昇格境界のみ既存スローパスへフォールバック。
2. 負数・0・境界値（`fixnum-min`/`fixnum-max`）・大シフト量（bignum 昇格・全ビット消失）の全ケースについて 5 系統バックエンド差分オラクルで意味論一致を検証する。
3. `proteus-vm` の `.ubc` ウォーム起動レイテンシおよび SHA-256 マイクロベンチマークの改善幅を計測・記録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 定数シフトの `bitwise-arithmetic-shift` が x86-64 / AArch64 で `idiv` を使わず直接シフト命令へ展開されること
- [ ] 負数・境界値・bignum 昇格を含む全テストケースが 5 系統バックエンド＋インタプリタで 100% 結果一致すること
- [ ] `proteus-vm` の `.ubc` ウォーム起動がコールド起動より確実に高速化（目標 2〜3 ms 台）すること
- [ ] `make test_r7rs_aot`、`make test_r7rs_vm_cng`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
