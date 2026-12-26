---
ID: 1086
ステータス: Closed
種別: Feature
作成日: 2026-12-16
更新日: 2026-12-18
完了日: 2026-12-18
優先度: P1 (High — VM 本体のループ状態昇格・VAL0 アキュムレータ・スーパー命令拡充によるベースライン高速化)
依存関係:
  - "#1085（bin/proteus-vm ネイティブジャンプテーブルディスパッチ導入、commit ba75354）"
  - "#1079（命令セット拡張・.ubc キャッシュ）"
  - "#1084（キャプチャ付きクロージャ昇格・ループ OSR）"
対象ブランチ: feat/1086-optimize-proteus-vm-loop-registers-accumulator-and-superinstructions
---

# [FEAT/ENH] bin/proteus-vm のループ不変状態レジスタ昇格・アキュムレータ（VAL0）導入 ＆ スーパー命令拡充 (ID: 1086)

## 1. 概要・背景（`#1085` 完了後の実測ベースラインと `build/proteus_vm.s` 逆アセンブリ診断）

### 1.1 `#1085` 完了後の実測ベースライン（2026-12-17, commit `ba75354`）

`#1085` によるネイティブジャンプテーブルディスパッチ導入後の `bin/proteus-vm` 実測ベースラインは以下の通りであった（参照: [BASELINE.md](../../../../benchmarks/BASELINE.md)）。

- **マイクロベンチマーク（`bin/proteus-vm`）**:
  - `loop_100m`: **`5,069.04 ms`**（試行: `[4905.42, 5053.73, 5330.84, 5083.26, 5069.04]`, Gauche 約 `2,046 ms` — 約 `2.48x` 差）
  - `fib_36`: **`4,877.25 ms`**（試行: `[4922.89, 4827.75, 4801.74, 4877.25, 4892.91]`）
  - `sieve_1m_named_let`: **`404.38 ms`**（試行: `[415.12, 404.38, 393.02, 397.77, 407.09]`）
  - `list_sum_200k`: **`411.13 ms`**（試行: `[398.62, 416.64, 389.84, 411.13, 413.43]`）
- **Suite 2（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`, 生成アセンブリ SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）**:
  - `bin/proteus-vm`: **`15.416 s`**（mean `15.471 s`, `15.323..15.676 s`, Peak RSS `189.9 MiB`, Gauche 比 `1.73x`）
  - `bin/proteus --mode=tiered (th=8192)`: **`13.482 s`**（Peak RSS `306.9 MiB`, Gauche 比 `1.51x`）
  - `gosh`: **`8.903 s`**（Peak RSS `206.7 MiB`）

### 1.2 `build/proteus_vm.s`（`proteus_fn__pctvm_execute_proto_core`, 17,391 行）のボトルネック診断

実際の生成アセンブリから確認された主要ボトルネックは以下の 4 点であった。

1. **全命令末尾の 24 命令スタック自己コピーシャッフル**（[125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm#L759-L782)）
   `%vm-execute-proto-core` の 6 引数 `let loop`（`sp`, `fp`, `stack`, `code`, `loc-base`, `pc`）は外部呼び出しを含む非リーフループのため Path 3（スタックフォールバック）に落ち、各命令腕（`CONST`, `ADD2`, `JMPF` 等）の末尾で値が変わらない `fp`, `stack`, `code`, `loc-base` まで一時スロットへコピーして書き戻すシャッフルが毎回実行されていた。
2. **174 箇所の無条件 `call proteus_gc_write_barrier`**（[140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm#L776-L800)）
   `vector-set! stack ...` が Fixnum（下位 2 bit = `00`）・Char（`0x0E`）・Symbol（`0x02`）などの即時値であっても `call proteus_gc_write_barrier` を実行し、関数先頭の `test al, 1; jz .L_wb_done; ret`（[141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm#L30-L31)）で即リターンしていた。
3. **オペランドスタック経由の過剰なメモリ読み書きと `vstate` 二重間接参照**（[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm#L796-L1625)）
   単項・二項・分岐命令のたびに `stack` ベクタへの読み書きと重複する `(- sp 1)` / `(- sp 2)` 検査が走り、`CONST` / `GREF` も毎回 `vstate` 経由の二重間接参照を実行していた。
4. **頻出パターンに対する融合スーパー命令・リクエスト Fuel チェック最適化の不足**（[bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm), [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm), [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)）
   `(if (eq? op 'tag) ...)`、`(if (null? xs) ...)`、`(if (pair? xs) ...)`、`(car x)`、`(cdr x)`、`(+ i 1)`、`(+ s i)`、`(= i N)`、`(< i N)` が複数命令＋スタック往復に展開され、`JMP`/`JMPF`/`CALL`/`TAILCALL` でもリクエスト Fuel 無効時に毎回 `%vm-consume-request-fuel!` への外部関数呼び出しが発生していた。

### 1.3 トレーサビリティ / Traceability

- 設計仕様: [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
- 前提 Issue:
  - `#1085`: [1085-add-native-jump-table-dispatch-for-proteus-vm.md](1085-add-native-jump-table-dispatch-for-proteus-vm.md)
  - `#1084`: [1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit.md](1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit.md)
  - `#1079`: [1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md](1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)
  - `#1030`: [1030-zero-alloc-call-frames-for-proteus-vm-bytecode-interpreter.md](1030-zero-alloc-call-frames-for-proteus-vm-bytecode-interpreter.md)

---

## 2. 実装内容・設計 (Implemented Architecture)

Target Branch: `feat/1086-optimize-proteus-vm-loop-registers-accumulator-and-superinstructions`

1. **LIR Path-3 `%cont-call` 自己コピー除去**（[125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm)）
   - `cont-unchanged-self-arg?` + `cont-xfer-temps!` を導入し、`lir-compile-cont-call` の汎用経路で変更のない自己渡しパラメータの退避・書き戻しをスキップし、単一変更スロット時は一時スロット経由を省略して直接書き込み化（`make check_scheme_no_diff = 0 diff`）。
2. **`proteus_gc_write_barrier` のインライン即時値タグスキップ ＆ コールドアウトライン**（[140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)）
   - GC 有効時（`(!gc none)` 以外）の `%store` で格納値下位バイトに `test <reg8>, 1; jnz .L_wb_slow_*` を挿入し、ライトバリア本体を `*x86-cold-asm-insts*` へアウトライン分離（[value_repr.scm](../../../../src/core/value_repr.scm) のヒープポインタ bit 0 = `1` 不変条件に準拠）。
3. **ループ不変状態昇格（`consts`/`gcache`）、`val0`（TOS アキュムレータ）＆ `req-fuel-box` ガード**（[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)）
   - `%vm-execute-proto-core` の `let loop` に `consts`, `gcache`, `val0` を追加（`CALL`/`TAILCALL`/`RET` の `cproto != cur-proto` 時のみ更新）。
   - 命令境界不変条件（`val0` = TOS、`stack[sp - 1]` = 2nd 要素、`CALL`/`TAILCALL` 入口で `stack[sp] <- val0` フラッシュ、`RET` は `val0` を直接返却）により全単項・二項・分岐命令の不要スタック書き込みを撤廃。
   - `req-fuel-box = *proteus-fuel-limit*` をローカル束縛し、`(if (car req-fuel-box) (%vm-consume-request-fuel!))` で無制限実行時の 100M 回超の外部呼び出しを除去しつつ `with-fuel-limit` を完全維持。
4. **融合スーパー命令群（`64..81`, `*vm-op-max* = 81`）と直接ループ更新スケジュール**（[bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm), [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm), [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)）
   - `64..79`: `LREF0-CAR`, `LREF0-CDR`, `LT2-JMPF`, `LE2-JMPF`, `NUM-EQ2-JMPF`, `EQP-JMPF`, `NULLP-JMPF`, `PAIRP-JMPF`, `NOT-JMPF`, `LREF0-NULLP-JMPF`, `LREF0-PAIRP-JMPF`, `LREF0-EQ-CONST-JMPF`, `LREF0-NUM-EQ-CONST-JMPF`, `LREF0-LT-CONST-JMPF`, `LREF0-ADD-IMM`, `LREF0-LREF0-ADD`（コンパイラは非シャドー検証後に放出、`*-JMPF` 後方分岐では `%vm-backjump-fuel!` を厳守）。
   - `80..81`（第 2 パス最適化）: `LREF0-ADD-IMM-SET! [src imm dst]`, `LREF0-LREF0-ADD-SET! [s1 s2 dst]` とトポロジカル直接更新スケジューラ `%vm-try-emit-direct-loop-step!` により `named-let` 末尾ループ（`loop_100m`, `sieve_1m` 等）でスタック往復ゼロの直接レジスタ/ローカル更新を実現。
   - `verify-bytecode-proto` の 3 パス検証に全命令 `64..81` の命令長・境界・スロット・定数・即値範囲検査を追加し、[test_bytecode_vm_verifier.scm](../../../../tests/compiler/test_bytecode_vm_verifier.scm) と [test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) Group 19.3 を更新。

---

## 3. セキュリティ脅威分析・設計制約 (Threat Analysis & Constraints)

- **CWE-125 / CWE-787（境界外読み書き・不正ジャンプ先）**: `64..81` の全オペランド（`slot`, `src`, `dst`, `s1`, `s2`, `ci`, `tgt`, `imm`）を `verify-bytecode-proto` の 3 パス検証で静的検査済み。`CALL`/`TAILCALL` 時の 1 スロットフラッシュも `%vm-ensure-stack!` 64 スロット余裕内に収まる。
- **CWE-502 / CWE-829（改ざん `.ubc`・非互換 ISA バージョン）**: `*vm-op-max* = 81` への更新により旧 `.ubc` は fail-closed 拒否され、`-1` および `82`（`(+ *vm-op-max* 1)`）境界テストが Group 19.3 とユニットテストで PASS。
- **CWE-416 / メモリ安全性**: `140a_x86_isel.scm` の `test <byte>, 1` は全ヒープポインタ（bit 0 = `1`）を漏れなくライトバリアに通し、`val0` 初期化と `TAILCALL` の `[ret-base .. sp-mat)` クリアで不要参照滞留を防止。
- **CWE-400（Fuel・OSR・Call Depth 制限）**: `66..77` の後方分岐で `%vm-backjump-fuel!` を実行し、`with-fuel-limit` / `--fuel` 検査を厳守。
- **セルフホスティング Scheme 制約**: [lint_sexpr.py](../../../../scripts/lint_sexpr.py)（417/417）、`make verify_zero_gauche`、`make check_scheme_no_diff`（0 diff）、3 段階ブートストラップ不動点一致（`stage2-modular == stage3-modular` SHA-256 `3e286a0c588a001900769668e057a9effb506c153a892cfa5ae00517141e701d`）をすべて満たした。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm)（Path-3 `%cont-call` 自己コピー除去 ＆ 単一変更スロット直接書き込み）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（`proteus_gc_write_barrier` インライン即時値タグスキップ ＆ コールド領域アウトライン）
- [x] [bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm)（`*vm-op-max* = 81`・命令 `64..81` サイズ・3 パス静的ベリファイア拡張）
- [x] [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)（R7RS 非シャドー条件付きスーパー命令 `64..79` 融合 ＆ `named-let` 直接更新スケジューラ `80..81`）
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)（`consts`/`gcache` 昇格、`val0` アキュムレータ、`req-fuel-box` ガード、命令 `64..81` 実装）
- [x] [test_bytecode_vm_verifier.scm](../../../../tests/compiler/test_bytecode_vm_verifier.scm)（境界オペコード `82` 検査 ＆ スーパー命令 `64..81` 検証テスト追加）
- [x] [test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh)（Group 19.3 の動的 `*vm-op-max* + 1` 不正オペコード境界テスト更新）
- [x] [BASELINE.md](../../../../benchmarks/BASELINE.md)（`#1086` 計測結果・アセンブリ検証追記）

---

## 5. 完了条件 / Success Criteria (DoD) — 実測結果

- [x] `src/lir/125_lir_continuation.scm` の Path-3 `%cont-call` 自己コピー除去を実装し、`build/proteus_vm.s` の各命令腕で不変パラメータの冗長なスタック往復コピーが除去されていること（`make test_lir` 25/25 ＆ `make check_scheme_no_diff` 0 diff PASS）。
- [x] `src/backends/x86_64/140a_x86_isel.scm` に `proteus_gc_write_barrier` のインライン即時値タグスキップ（`test <byte>, 1; jnz .L_wb_slow_*`）を実装し、`build/proteus_vm.s` で `wb_calls=140, wb_jnz=140`、`make test_gc_hybrid test_gc_stress`（17/17×2, 23/23×4）および `make check_scheme_no_diff`（0 diff）が PASS すること。
- [x] `src/vm/bytecode_vm.scm` に `consts` / `gcache` ループ昇格、`val0`（TOS アキュムレータ）、および `req-fuel-box` インラインガードを導入し、単項・二項・分岐命令の不要な `stack` 読み書きと無制限実行時の過剰な外部呼び出しを排除していること。
- [x] `src/vm/bytecode_isa.scm` / `src/vm/bytecode_compiler.scm` / `src/vm/bytecode_vm.scm` に融合スーパー命令（`64..81`, `*vm-op-max* = 81`）と 3 パス静的検証を追加し、後方分岐 `*-JMPF` でも Fuel 制限・タイムアウトが厳守されること（`make test_bytecode_vm` 4/4, `case_lbls=82, jt_quads=82`）。
- [x] `tests/compiler/test_bytecode_vm_verifier.scm`（11/11）および `tests/compiler/test_bootstrap_diagnostics.sh`（Group 1–19 **82/82**）が 100% PASS すること。
- [x] 静的・セルフホスティング品質ゲート全 PASS: `make verify_zero_gauche`, `make lint_sexpr`（417/417）, `make test_lint_sexpr`（23/23）, `make test_r7rs_traceability`, `make check_scheme_no_diff`（0 diff）, `./bootstrap.sh`（コンパイラ側全 14 モジュール・`stage2-modular == stage3-modular` SHA-256 `3e286a0c588a001900769668e057a9effb506c153a892cfa5ae00517141e701d` 一致）。
- [x] 最終編集後のリビルドおよび回帰テスト群全 PASS: `make -j4 jit cng vm`, `make test_bytecode_vm`, `make test_tiered_tier1_srfi_promotion`, `make test_gc_hybrid`, `make test_gc_stress`, `make test_exceptions`, `make test_call_cc`, `make test_c`（143/143）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923 × 4` + `#1063` 4/4）。
- [x] 性能・出力一致検証（[BASELINE.md](../../../../benchmarks/BASELINE.md) に記録済み）:
  - **Suite 2（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`）**: `bin/proteus-vm` **`15.416 s → 8.010 s`**（**-48.0% / 1.92×**, DoD `<= 12.5 s` 達成、Peak RSS `185.3 MiB`, Gauche `7.285 s` 比 **`1.10x`**）、`bin/proteus --mode=tiered (th=8192)` **`13.482 s → 10.718 s`**（**-20.5%**, 退行なし）、3 者アセンブリ SHA-256 `3f48b74399e5b71f...` 完全一致（Step 2 GC インラインバリア適用反映）。
  - **`bin/proteus-vm --fuel unlimited` マイクロベンチ（5 回試行中央値）**: `loop_100m` **`5,069.04 → 1,747.70 ms`**（**-65.5% / 2.90×**, DoD `< 2,500 ms` 達成）、`fib_36` **`4,877.25 → 3,129.82 ms`**（**-35.8%**）、`sieve_1m_named_let` **`404.38 → 260.02 ms`**（**-35.7%**, min `225.81 ms`）、`list_sum_200k` **`411.13 → 31.95 ms`**（**-92.2% / 12.87×**, Gauche `-r7` `49.92 ms` を撃破）。
