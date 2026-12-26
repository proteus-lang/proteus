---
ID: 1085
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-17
---

# [FEAT/ENH] bin/proteus-vm 命令ディスパッチのネイティブ・ジャンプテーブル化（x86-64 バックエンド連携） (ID: 1085)

## 1. 概要 / Summary

`bin/proteus-vm` は起動速度で比較対象中もっとも高速である一方、純バイトコード実行スループットは Gauche VM 比でタイトループ約 2.7 倍・Suite 2 コンパイラ実行で約 1.93 倍の差がある。

### 実測ベースライン
- **起票時参考値 (`2026-12-11`)**:
  - `loop(100M)`: `proteus-vm` `11,188.91 ms` vs Gauche `2,045.92 ms`
  - Suite 2 (`compiler_driver_in.scm`): `proteus-vm` `16.57 s` vs Gauche `9.12 s`
- **#1085 着手前ベースライン（`2026-12-17`、[bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm) 64 命令 / `#1079` スーパー命令 / `#1084` 後、`bin/proteus-vm --fuel unlimited`）**:
  - `loop_100m` (3 回試行中央値): **`5,602.19 ms`**（`[5716.14, 5587.83, 5602.19]`）
  - `fib_36` (3 回試行中央値): **`5,722.97 ms`**（`[5722.97, 5684.57, 5759.19]`）
  - `sieve_1m_named_let` (3 回試行中央値): **`468.84 ms`**（`[517.62, 468.84, 457.35]`）
  - `list_sum_200k` (3 回試行中央値): **`452.29 ms`**（`[452.29, 463.66, 449.27]`）
  - Suite 2（[bench_suite2.py](../../../../benchmarks/bench_suite2.py) `--trials 5 --warmup 1`）: **`17.527 s`**（Peak RSS **`190.2 MiB`**, vs Gauche `9.085 s` **1.93x**, SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）

### アセンブリ上の真因と採用設計
[`bytecode_vm.scm`](../../../../src/vm/bytecode_vm.scm) の `%vm-execute-proto-core` メインループでは、0〜63 の命令コード `op` を 5〜6 段の二分木分岐 `(if (< op 32) (if (< op 16) ...))` で判定しており、毎命令 5〜7 回連続の fixnum タグ検査＋閾値比較（合計 30〜42 命令・10〜14 条件分岐）を実行していた。

そこで既存の LIR `%switch` インフラ（[lir_verifier.scm](../../../../src/lir/lir_verifier.scm)・`132`〜`133` SSA/RA・[140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)・[144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)・[150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)・[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)・[lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)）を最大限再利用し、純粋な R7RS `(case ...)` 構文＋LIR `%switch` 降格＋W^X `.rodata` 配置＋Direct-Threaded 末尾複製を実装した：
1. [027_desugar_conditionals.scm](../../../../src/frontends/scheme/027_desugar_conditionals.scm)（`desugar-case-test`）: exact small fixnum（`[-2^30, 2^30 - 1]`）に対して `(eq? k d)` を生成。
2. [126_lir_control.scm](../../../../src/lir/126_lir_control.scm): 密 exact-fixnum 分岐鎖（`n >= 8`, `span <= 4096`）およびゼロスピル `let` キーを検出し、単一 fixnum タグ検査＋`%sar %ret (repr-fixnum-shift)`＋LIR `(%switch %ret def-lbl case-entries)` へ降格。
3. [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)（`emit-x86-switch-jump-tables-list!`）: Scheme モードでテーブル単位の読み取り専用 `.section .rodata.<jt-lbl>,"a",@progbits` を出力（W^X 防御・CWE-123 緩和 ＆ `--gc-sections` 互換）。
4. [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm): `%vm-execute-proto-core` の 5〜6 段二分木分岐を全 64 命令（`0..63`）＋ `(else (error ...))` の `(case (vector-ref code pc) ...)` へ刷新。
5. [143b_x86_peephole_cf.scm](../../../../src/backends/x86_64/143b_x86_peephole_cf.scm): Stage B Direct-Threaded 末尾複製により、全 73 箇所のハンドラ末尾へ 11 命令の `.rodata..L_jt_0` 間接ジャンプを展開。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1079: `bin/proteus-vm` 命令ディスパッチ・スーパー命令・`.ubc` 最適化 (Closed)](./1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)
  - [Issue #1005: Lua 5.4.7 GCC -O2 全面撃破（x86-64 `%switch` ジャンプテーブル・ピープホール最適化） (Closed)](./1005-beat-gcc-o2-across-all-lua-547-workloads.md)
  - [Issue #1084: Tiered JIT キャプチャ済みクロージャ昇格 ＆ ループバックエッジ OSR (Closed)](./1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit.md)
  - [Issue #1086: `bin/proteus-vm` ループ不変状態レジスタ昇格・VAL0 ＆ スーパー命令拡充 (New)](../../1086-optimize-proteus-vm-loop-registers-accumulator-and-superinstructions.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)
  - [benchmarks/bench_suite2.py](../../../../benchmarks/bench_suite2.py)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/frontends/scheme/027_desugar_conditionals.scm](../../../../src/frontends/scheme/027_desugar_conditionals.scm) — `desugar-case-small-fixnum?` ＆ `desugar-case-test` による exact small fixnum 向け `(eq? k d)` 出力
- [x] [src/lir/126_lir_control.scm](../../../../src/lir/126_lir_control.scm) — `%lir-collect-int-switch` / `lir-compile-int-switch-ex` / `lir-compile-int-switch` 追加（ゼロスピル `let` キー・複数 datum 節・重複キー先勝ち・`repr-fixnum-mask`/`%sar`/`%switch` 降格）
- [x] [src/backends/x86_64/140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm) — `emit-x86-switch-jump-tables-list!` で Scheme モード向けに `.section .rodata.<jt-lbl>,"a",@progbits` を出力（`'c-tu` は `.data` 維持）
- [x] [src/backends/x86_64/143b_x86_peephole_cf.scm](../../../../src/backends/x86_64/143b_x86_peephole_cf.scm) — `x86-extract-switch-dispatch-block`（`ja`/`jne`/`jnz` 許容）＆ `x86-thread-switch-dispatch-insts` の Scheme ジャンプテーブル対応（Stage B Direct-Threaded 展開）
- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `%vm-execute-proto-core` の 5〜6 段二分木分岐を全 64 命令（`0..63`）＋ `(else ...)` の `(case (vector-ref code pc) ...)` へ刷新
- [x] [tests/passes/test_126_lir_control.scm](../../../../tests/passes/test_126_lir_control.scm) — 密整数 `eq?` 連鎖・ゼロスピル `let` キー・複数 datum 節・重複キー先勝ち・疎分岐フォールバックの単体テスト追加（15/15 PASS）
- [x] [tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) — Group 19（`19.1` `.rodata..L_jt_*`＋73 間接ジャンプ検査、`19.2` VM/Tiered/CNG/`.ucng`/`--target-elf`/`--emit-obj`/`-b c` パリティ、`19.3` `-1`/`64` 改ざん `.ubc` fail-closed）追加（82/82 PASS）
- [x] [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — Stage A / Stage B / Stage B+ A/B 比較および Suite 2 5 回中央値差分を記録
- **互換検証済み・不変コンポーネント**:
  - [src/vm/bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm)（`*vm-op-max* = 63`・`.ubc` 形式不変）
  - [src/backends/x86_64/140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)、[src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)、[src/backends/aarch64/150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)、[src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)、[src/vm/lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)

---

## 4. セキュリティ脅威分析 ＆ 制約 / Threat Analysis & Constraints

- **CWE-125 / CWE-129（配列・ジャンプテーブル境界外参照防止）**:
  - ジャンプテーブル参照前に **(1) fixnum タグ検査**（`(%bit-and %tmp0 (repr-fixnum-mask))` != 0 → `def-lbl`）＋ **(2) 符号なし範囲検査**（`cmp idx, (- span 1); ja def-lbl`）を強制し、負の fixnum・64 以上・bignum・flonum・非整数が確実に `def-lbl` へ落ちる設計とした。
- **CWE-123 / W^X（書き込み可能ジャンプテーブルによる任意書換防止）**:
  - Scheme モードのジャンプテーブルは読み取り専用の `.section .rodata.<jt-lbl>,"a",@progbits` に配置し、実行時書換を不能化しつつ `ld --gc-sections` 互換性を確保した。
- **R7RS `case` セマンティクス・後方互換・セルフホスト制約**:
  - exact small fixnum 判定により `0.0` や bignum は `eqv?` 側で正確に除外され、重複キー先勝ち・複数 datum 共有ブロックを厳守。`make check_scheme_no_diff`（0 差分）・3 段階ブートストラップ不動点・Zero Gauche・S 式リントをすべて維持した。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1085-add-native-jump-table-dispatch-for-proteus-vm`

- Step 1–4 で `027`・`126`・`140c`・`bytecode_vm.scm` の Stage A（共有 `.rodata..L_jt_0` ジャンプテーブル）を実装・検証。
- Step 5–6 で `143b` Stage B（全 73 箇所 Direct-Threaded 末尾展開）＋ Step 6b（ゼロスピル `let` キー ＆ `(case (vector-ref code pc) ...)` による dead `op` スピル削減）を実装し、`loop_100m` / `fib_36` / `sieve_1m_named_let` / `list_sum_200k` / Suite 2 を段階実測して Stage B+ を確定採用。
- Step 7–8 で `test_126_lir_control.scm`（15/15）・Group 19（82/82）・3 段階ブートストラップ・全回帰スイートを完了し、`BASELINE.md` 更新および本 Issue クローズを実施。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `build/proteus_vm.s` の `proteus_fn__pctvm_execute_proto_core` が `.section .rodata..L_jt_0`（`64` エントリ）＋ Direct-Threaded **73 箇所** の `jmp qword ptr [r11 + rax*8]` を用いた 11 命令ディスパッチとなり、5 段二分木分岐が完全消滅していること。
- [x] Suite 2（[bench_suite2.py](../../../../benchmarks/bench_suite2.py) `--trials 5 --warmup 1`）および実測改善の達成：
  - **Suite 2 `proteus-vm`**: **`17.527 s → 15.416 s`**（**-12.0%**, DoD **`<= 16.0 s` 達成**, Peak RSS `189.9 MiB`, `1.73x vs Gauche 8.903s`）
  - **Suite 2 `proteus --mode=tiered`**: **`14.618 s → 13.482 s`**（**-7.8%**, 退行なし・高速化）
  - **3 者一致**: `[PARITY] PASS: tiered == vm == gosh`（SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）
  - **マイクロベンチ（Stage B+ 5 回試行中央値）**: `fib_36` **`5,722.97 → 4,877.25 ms`**（**-14.8%**, DoD `<= 4,900 ms` 達成）、`loop_100m` **`5,602.19 → 5,069.04 ms`**（**-9.5%**）、`sieve_1m_named_let` **`468.84 → 404.38 ms`**（**-13.7%**）、`list_sum_200k` **`452.29 → 411.13 ms`**（**-9.1%**）。なお `ADD2` 等の本体側（~115 命令中 24 命令＋ライトバリアの 6 引数スタックスピル）が残余 ~88% を占めることが実測で判明したため、残るスループット目標はループ不変状態レジスタ昇格を扱う後続 [Issue #1086](../../1086-optimize-proteus-vm-loop-registers-accumulator-and-superinstructions.md) へ明示分離した。
- [x] R7RS 密整数 `case` が `bin/proteus-vm`・`bin/proteus --mode=tiered`・`bin/proteus-cng`（`.ucng` 含む）・`--target-elf`・`--emit-obj`・`-b c` の全系で完全一致し、負値・範囲外・`0.0`・bignum・非整数・複数 datum 節・重複 datum が正しく処理されること。
- [x] [test_126_lir_control.scm](../../../../tests/passes/test_126_lir_control.scm)（15/15）および [test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) Group 19（全 Group 1–19: **82/82**）が PASS し、[benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) へ結果が記録されていること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`（`0 diff`）, `./bootstrap.sh`（`stage2-modular == stage3-modular`）, `make test_bytecode_vm`, `make test_bootstrap_diagnostics`, `make test_tiered_tier1_srfi_promotion`, `make test_c`, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`＋`#1063` 4/4）, `bash .githooks/pre-commit` がすべて 100% PASS すること。

---

## 7. 検証結果サマリー / Verification Summary

- **品質ゲート**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（417 ファイル括弧均衡、23/23 単体テスト OK）
  - `make test_r7rs_traceability`: **PASS**（124 `.sld`, 56 `.scm`, フロントエンド診断タグ, `docs/ref_r7rs_compliance.md`）
  - `make check_scheme_no_diff`: **PASS**（`0 diff lines across 2 Scheme suites`）
  - `./bootstrap.sh`: **PASS**（14 モジュール・`proteus_stdlib`・`stage2-modular == stage3-modular` SHA-256 `2a420b6b66990e5b23c03d4ceecde45aa42975595e79d3d5b8769e3755ffcd4e` 完全一致）
  - `make test_bytecode_vm`: **PASS**（4/4、静的検証 10 チェック含む）
  - `make test_bootstrap_diagnostics`: **PASS**（Group 1–19 **82 / 82**）
  - `make test_tiered_tier1_srfi_promotion`: **PASS**（4 モード＋AOT ELF）
  - `make test_c` / `make test_fast`: **PASS**（`test_126_lir_control.scm` 15/15・全 passes・全 runtime 含む）
  - `make test_r7rs_jit_cng`: **PASS**（`bin/proteus` `923/923`, `bin/proteus-cng` `923/923`, `proteus --no-jit` `923/923`, `bin/proteus-vm` `923/923` + Issue `#1063` 4/4）
