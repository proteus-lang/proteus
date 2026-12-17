---
ID: 1091
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-17
---

# [FEAT/ENH] Suite 2 ベースライン固定と Tier-1 昇格拒否理由の診断出力 (ID: 1091)

## 1. 概要 / Summary
先行・後続の [Issue #1083](../../1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md)（Tier-1 → VM 呼び戻しスタブ導入）および [Issue #1092](../../1092-review-tier1-promotion-minimum-size-condition.md)（極小関数 `sz < 6` 除外条件の精査）の効果と妥当性を定量的に判断するため、以下の 2 点を実装する：

1. **Suite 2 再現ベンチマーク基盤 ＆ 5 回中央値ベースライン固定**:
   - `bootstrap.sh` の `STAGE1_COMPILE_CMD` ＋ `prepare_proteus_expanded_compiler` 経路と同一条件（`build/compiler.scm` → `build/compiler_r7rs_expanded.scm`、および `build/meta/compiler_env.sbi` ＋ `build/compiler_driver_in.scm` → x86-64 アセンブリ生成）を単一コマンドで再現する計測スクリプト `benchmarks/bench_suite2.py` を新設する。
   - `--mode=tiered`、`--vm` (`proteus-vm`)、`proteus-cng`、および比較対象 `gosh`（任意）の 5 回試行中央値・Peak RSS・出力アセンブリ一致性・`--stats` 統計を [BASELINE.md](../../../../benchmarks/BASELINE.md) に固定する。
2. **Tier-1 昇格拒否理由（`'tier1-disabled`）の `--stats` 診断出力**:
   - `--stats` 有効時のみ、`%vm-try-tier1-call`・`%cng-promote-vm-proto-with-tier!`・`%cng-collect-tier1-closure`・`%cng-build-gvar-binds` が `'tier1-disabled`（または `#f`）で昇格を見送った厳密な理由コード別件数を記録し、`--stats` 終了時に stderr へ `[Tiered JIT Rejects] total=<N> ...` として出力する。
   - **厳格な挙動不変性**: 診断コードはすべての戻り値・制御フローを一切変更せず、`--stats` 未使用時は `(car *vm-tier1-track-stats*)` ガードによりカウンタ更新コストゼロを維持し、既存 `[Tiered JIT Stats]` 行の書式も不変とする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1083 (Tier-1 → VM コールバック・トランポリン導入: Blocked by #1091)](../../1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md)
  - [Issue #1092 (Tier-1 昇格における極小関数の除外条件の精査)](../../1092-review-tier1-promotion-minimum-size-condition.md)
  - [Issue #1088 (Fast-Compile Tier / 3-Tier 昇格: Closed)](1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit.md)
  - [Issue #1130 (Tiered JIT ホストコールバック昇格 & GC 最適化: Closed)](1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)
- **前提調査（`#1083` メモの解明）**:
  - Suite 2 の単体実行時に `define-language` 未束縛で失敗していた原因は、(a) [bootstrap.sh](../../../../bootstrap.sh) (`prepare_proteus_expanded_compiler`) が `build/compiler.scm` を [tools/r7rs_define_macro_loader.scm](../../../../tools/r7rs_define_macro_loader.scm)（`PROTEUS_LOADER_COMPAT=1 PROTEUS_LOADER_DUMP=1 PROTEUS_LOADER_SILENT=1`）で事前展開した `build/compiler_r7rs_expanded.scm` を生成・最新化する手順と、(b) [mk/build.mk](../../../../mk/build.mk) が生成する `build/meta/compiler_env.sbi` ＋ `build/compiler_driver_in.scm` の鮮度・環境変数（`PROTEUS_GC_PROFILE=compiler PROTEUS_COMPILER_ARENA_MB=128 PROTEUS_CNG_PROFILE=bootstrap PROTEUS_VM_MAX_STACK=524288 PROTEUS_VM_FUEL=unlimited`）の揃い方にあった。
  - なお Issue `#1093` によるリポジトリ再編に伴い、ルート `Makefile` の `$(STAGE1_COMPILE_CMD) < in > out` および診断ターゲットは [mk/build.mk](../../../../mk/build.mk)・[mk/bootstrap.mk](../../../../mk/bootstrap.mk) に分割配置されている。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — 固定長ベクタ `*vm-tier1-reject-names*` / `*vm-tier1-reject-counts*`、`vm-tier1-record-reject!`、`vm-tier1-reset-stats!` リセット、`meta-missing`・`no-promoter`・`invalidated` 記録（挙動不変）
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `%cng-promote-vm-proto-with-tier!`（`is-tier2?` 分離）・`%cng-collect-tier1-closure`・`%cng-build-gvar-binds` の全拒否分岐で精密理由コード記録
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `--stats` 時 stderr へ `[Tiered JIT Rejects] total=<N> [key=val ...]` 行を追加出力 ＆ `(exit ...)` 終了時も統計フラッシュ（既存 `[Tiered JIT Stats]` 行形式および非 `--stats` 時挙動は完全維持）
- [x] [benchmarks/bench_suite2.py](../../../../benchmarks/bench_suite2.py)（新設）— Suite 2 入力生成（`build/compiler_r7rs_expanded.scm` 自動同期＋`build/compiler_driver_in.scm`）・ウォームアップ＋5 回中央値計測（`tiered` / `vm` / `gosh` / `cng`）・出力アセンブリ一致性検証・`--stats` 診断採取・`build/bench_suite2/` 隔離出力
- [x] [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — Suite 2（`--mode=tiered` / `--vm` / `gosh`、および既存 `#1134` 起因 `cng --cng-whole-module` ブロック注記）5 回中央値ベースラインおよび `--stats` `[Tiered JIT Rejects]` 内訳を追記
- [x] [tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) — Group 15 (15.1〜15.7) として Tier-1 昇格拒否診断（`--stats` 非指定時の無出力、`too-small`, `meta-missing` [9 引数手続きはバイトコード生成段階で `tier1-meta` 除外となるため。ランタイム `arity` インデックス 4 も計装済み], `callee-unsafe-extern`, `callee-captured`, `invalidated`, `(exit 0)` 時 `--stats` 出力）の回帰テストを追加
- 参考（読み取り専用参照）: [bootstrap.sh](../../../../bootstrap.sh) (L387–399, L669–732), [mk/build.mk](../../../../mk/build.mk) (L64–80, L325–336), [mk/bootstrap.mk](../../../../mk/bootstrap.mk) (L330), [mk/test_runtime.mk](../../../../mk/test_runtime.mk) (L1019–1028, L1266–1280)

---

## 4. セキュリティ脅威分析 ＆ 制約 / Threat Analysis & Constraints
- **CWE-400（診断蓄積によるメモリ膨張防止）**: 理由集計には動的連想リストではなく **固定長ベクタ**（`*vm-tier1-reject-counts*`、19 整数スロット）を使用し、拒否発生時のヒープ確保をゼロに抑える。`--stats` 無効時は即座にリターンする。
- **CWE-78 / CWE-22（ベンチマークスクリプトの安全性）**: `benchmarks/bench_suite2.py` はすべて `shell=False` の明示引数リストでサブプロセス起動し、`--trials`（`1..30`）・`--warmup`（`0..10`）を境界検証する。出力および中間アセンブリは `.agents/AGENTS.md` §5 に従い `build/bench_suite2/` 配下のみへ配置する。
- **CWE-200 / 後方互換性契約**: `[Tiered JIT Rejects]` は `--stats` 指定時のみ stderr へ出力し、stdout（アセンブリ出力等）や `--stats` 未指定時の出力には一切混入させない。既存テスト（[mk/test_runtime.mk](../../../../mk/test_runtime.mk)・[tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh)）の `[Tiered JIT Stats]` 解析を破壊しない。
- **Zero Gauche 依存不変条件**: `gosh` 比較は `benchmarks/bench_suite2.py` 内のオプショナル外部ベースライン計測のみとし、コンパイラ／ドライバ本体コードには一切混入させない（`make verify_zero_gauche` 100% PASS 維持）。
- **Proteus 自己ホスティング Scheme サブセット準拠**: `bytecode_vm.scm`, `compile_and_go.scm`, `jit.scm` の変更は 2 引数 `+` / `*` のみ使用し、第一級 `car`/`cdr` を避け、`make lint_sexpr` 100% 準拠を保つ。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1091-establish-suite2-baseline-and-tier1-promotion-diagnostics`

### Step 1: Tier-1 拒否理由カウンタ基盤（[src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)）
1. 固定長理由テーブル `*vm-tier1-reject-names*` / `*vm-tier1-reject-counts*`（19 スロット、固定インデックス）を定義する：

   | Index | 理由コード | 主な発生条件 |
   | :---: | :--- | :--- |
   | `0` | `meta-missing` | `vm-proto-tier1-meta` が `#f` または形式不正 |
   | `1` | `invalid-session` | `cng-session?` 不成立 |
   | `2` | `cache-full` | ネイティブキャッシュ上限・コードバイト上限超過 |
   | `3` | `arg-buf-oom` | `%cng-ensure-tier1-arg-buf!` 失敗 |
   | `4` | `arity` | 仮引数数 `< 0` または `> 8` |
   | `5` | `too-small` | リーフかつループ無し ＆ `(not (car *vm-tier1-allow-small*))` で `sz < 6` |
   | `6` | `node-limit` | AST ノード数 `> max-nodes`（単体 360 / ループあり 480 超） |
   | `7` | `fn-limit` | BFS 閉包内の関数数 `>= max-fns`（6 / 8） |
   | `8` | `gvar-limit` | 参照グローバル変数数 `> 12`（`%cng-build-gvar-binds` / BFS） |
   | `9` | `gvar-unbound` | グローバル束縛セル未検出（`%r7rs-env-find-cell` 非ペア） |
   | `10` | `callee-meta-missing` | `vm-closure?` かつ自由変数空だが callee の `tier1-meta` 不在/不一致 |
   | `11` | `callee-unbound` | `callees` 要素のグローバルセル未定義 |
   | `12` | `callee-captured` | callee が非空環境クロージャ（キャプチャ済み自由変数保持） |
   | `13` | `callee-unsafe-extern` | ホスト外挿手続だが `*cng-tier1-unsafe-host-externs*` に該当 |
   | `14` | `callee-non-proc` | callee 値が手続きでない非定数 |
   | `15` | `compile-error` | `%cng-compile-native-slab-with-fenv` が `%cng-native-compiled` を返さず失敗 |
   | `16` | `slab-abi-missing` | アロケーションあり・非ホストフック時に `final-r12-off` / `heap-limit-off` 欠落 |
   | `17` | `no-promoter` | `(car *vm-tier1-promoter*)` が手続きでない |
   | `18` | `invalidated` | `set!` 再定義等により `%vm-tier1-invalidate-transitive!` で `'tier1-disabled` 化 |

2. `(vm-tier1-record-reject! reason-idx)` を追加：`(car *vm-tier1-track-stats*)` が真のときのみ対応インデックスを `+ 1`（ゼロ確保）。
3. `vm-tier1-reset-stats!` 内で全 19 スロットを `0` にリセット。
4. `%vm-try-tier1-call` の `meta-missing`・`no-promoter`、および `%vm-tier1-invalidate-transitive!` の `invalidated` を記録（挙動・戻り値は一切不変）。

### Step 2: `%cng-promote-vm-proto-with-tier!` ＆ BFS 拒否理由計装（[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)）
1. `%cng-promote-vm-proto-with-tier!` に `is-tier2?` 引数を追加（`%cng-promote-vm-proto!` は `#f`、`%cng-promote-vm-proto-tier2!` は `#t`）。Tier-2 再昇格時の拒否を Tier-1 拒否カウンタへ誤計上しないようにする（一方で `--cng-tier=opt` による初回 Tier-1 昇格時は `#f` のまま記録対象とする）。
2. `%cng-build-gvar-binds`・`%cng-collect-tier1-closure` に `record?`（`(and (not is-tier2?) (car *vm-tier1-track-stats*))`）を渡し、`too-small`・`node-limit`・`fn-limit`・`gvar-limit`・`gvar-unbound`・`callee-meta-missing`・`callee-unbound`・`callee-captured`・`callee-unsafe-extern`・`callee-non-proc` の厳密分岐を記録する。
3. `invalid-session`・`cache-full`・`arg-buf-oom`・`arity`・`compile-error`・`slab-abi-missing` の各 `'tier1-disabled` 分岐にも記録を追加する。
4. 重要: `%cng-collect-tier1-closure` 内の `callees` ループで、相手シンボル `c` のセル状態から `callee-unbound` / `callee-captured` / `callee-unsafe-extern` / `callee-non-proc` / `callee-meta-missing` を正確に判定し、かつ従来の `#f` 返却と完全一致させる。

### Step 3: `--stats` 拒否サマリー出力（[src/driver/jit.scm](../../../../src/driver/jit.scm)）
1. `run-tiered-jit-execute-ubc` 内の `(if show-stats? ...)` にて、既存の `[Tiered JIT Stats]` 行を 1 文字も変えずに出力した直後、固定順（`0..18`）で非ゼロ項目を走査して `[Tiered JIT Rejects] total=<N> [reason=count ...]` を stderr へ 1 行出力する。

### Step 4: 診断回帰テストの追加（[tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh)）
1. `Group 15: Tier-1 Promotion Rejection Diagnostics (#1091)` を末尾に追加し、以下を検証する：
   - `--stats` なしで `[Tiered JIT Rejects]` が出力されないこと、および `[Tiered JIT Stats]` 行が維持されること。
   - `too-small`（極小関数 `(define (inc x) (+ x 1))` 反復）の検出。
   - `arity`（9 引数関数反復）の検出。
   - `callee-unsafe-extern`（`*cng-tier1-unsafe-host-externs*` 対象手続を含むホット関数）の検出。
   - `callee-captured`（自由変数キャプチャ付きクロージャを呼ぶホット関数）の検出。
   - `invalidated`（昇格後に `set!` でグローバル参照を再定義）の検出。
   - 正常昇格ホット関数（`fib(15)`）で `promotions>=1` かつ `total=0` となること。

### Step 5: Suite 2 単体再現ベンチマークスクリプト整備（`benchmarks/bench_suite2.py`）
1. オプション仕様: `--trials`（既定 `5`、`1..30`）、`--warmup`（既定 `1`、`0..10`）、`--tier1-threshold`（既定 `8192`）、`--engines`（既定 `tiered,cng,gosh`）、`--skip-gosh`、`--no-stats-pass`、`--cng-warm`（任意）。
2. 前提入力生成: `make compiler build/meta/compiler_env.sbi build/compiler_driver_in.scm` を実行し、`build/compiler_r7rs_expanded.scm` が未生成または `build/compiler.scm` / `tools/r7rs_define_macro_loader.scm` より古い場合は `bootstrap.sh` と同一の `PROTEUS_LOADER_COMPAT=1 PROTEUS_LOADER_DUMP=1 PROTEUS_LOADER_SILENT=1` で `./bin/proteus-vm --max-stack 524288 --fuel unlimited tools/r7rs_define_macro_loader.scm` により再展開する。
3. 計測・検証契約:
   - 全アセンブリ出力・統計ログは `build/bench_suite2/` に格納。
   - `--mode=tiered`: `PROTEUS_GC_PROFILE=compiler PROTEUS_COMPILER_ARENA_MB=128 PROTEUS_CNG_PROFILE=bootstrap PROTEUS_VM_MAX_STACK=524288 PROTEUS_VM_FUEL=unlimited ./bin/proteus --mode=tiered --tier1-threshold=<th > --max-stack 524288 --fuel unlimited build/compiler_r7rs_expanded.scm < build/compiler_driver_in.scm`
   - `cng`（コールド）: 同環境変数（`PROTEUS_CNG_WORKER_ARENA_MB=1536`）で `./bin/proteus-cng --cng-whole-module --no-ucng-cache --max-stack 524288 --fuel unlimited build/compiler_r7rs_expanded.scm < build/compiler_driver_in.scm`
   - `gosh`（任意・検出時のみ）: `gosh build/compiler.scm < build/compiler_driver_in.scm`
   - 各試行の wall-clock 秒数および Peak RSS（`resource.getrusage(RUSAGE_CHILDREN)` / `/proc/<pid>/status` `VmHWM`）を収集し、各エンジンの出力 `.s` が空でなくかつエンジン間で SHA-256（`tiered` vs `cng` 等）を検証して一致・有効性を報告する。
   - 別パスで `--mode=tiered --stats` を 1 回実行し、`[Tiered JIT Stats]` と `[Tiered JIT Rejects]` を採取して `build/bench_suite2/results.json` に保存する。

### Step 6: 実機計測 ＆ [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) 更新
1. `python3 benchmarks/bench_suite2.py`（5 回中央値）を実行し、結果を [BASELINE.md](../../../../benchmarks/BASELINE.md) の新セクション `### Issue #1091 完了後再計測（Suite 2 ベースライン ＆ Tier-1 昇格拒否診断 — \`2026-12-17\`）` に記録する（`#1083`/`#1092` 判断材料を定量固定）。

### Step 7: ビルド ＆ 必須品質ゲート検証
1. `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`
2. `./bootstrap.sh`（3 段階自己ホスティング不動点 `stage2 == stage3` 検証）
3. `make -j4 jit cng vm build/proteus_stdlib.o build/proteus_stdlib_gc.o`
4. `make test_bootstrap_diagnostics test_tiered_tier1_srfi_promotion test_r7rs_jit_cng`
5. `make check_scheme_no_diff test_fast`
6. `bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `python3 benchmarks/bench_suite2.py --trials 5 --warmup 1` が 1 コマンドで完走（出力 `.s` 有効・`tiered == vm == gosh` ビット完全一致、`cng --cng-whole-module` は `#1134` 起因 `proteus_fn_process_exec` 未解決シンボルによる既存ブロックを記録）し、5 回中央値ベースラインと `[Tiered JIT Rejects]` 内訳が [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録されていること。
- [x] `--stats` 指定時に stderr へ `[Tiered JIT Rejects] total=<N> [reason=count ...]` が出力され、`--stats` 未指定時は既存挙動・出力および `[Tiered JIT Stats]` 形式が完全に不変であること（ゲスト `(exit 0)` 時を含む）。
- [x] `make test_bootstrap_diagnostics`（Group 15 15.1–15.7 含む 59/59）および `make test_tiered_tier1_srfi_promotion` が全 PASS すること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）, `make check_scheme_no_diff`（0 差分）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて 100% PASS すること。

---

## 7. 検証結果サマリー / Verification Summary
- **静的ゲート・自己ホスティング・回帰テスト**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: PASS（S 式括弧バランス 417 ファイル、Lint 単体 23/23、`.sld` 124 件・`.scm` 56 件トレーサビリティ 100%）
  - `./bootstrap.sh`: PASS（3 段階ブートストラップ不動点 `stage2-modular == stage3-modular` SHA-256 `650e7326e6371290ef124ce0a07924174d75fb4d51bd557b3999f195997463c4`、Stage 0b 5/5、Stage 0c 49/49、Stage 3 スモーク `42`）
  - `make test_bootstrap_diagnostics`: **59 / 59 PASS**（Group 15.1–15.7 を含む全グループ PASS）
  - `make test_tiered_tier1_srfi_promotion`: PASS（4 実行モード + `--stats` ネイティブ昇格 + 再定義無効化 + AOT ELF）
  - `make check_scheme_no_diff`: PASS（0 diff lines across 2 Scheme suites、baseline `53b2e90`）
  - `make test_fast`: PASS（39 Nanopass スイート、`pure-scheme-runtime` 27/27、In-Memory Pipeline 6/6＋CLI/CWE セキュリティ検証）
  - `make test_r7rs_jit_cng`: **923 / 923 × 4 エンジン**（`bin/proteus`, `bin/proteus-cng`, `proteus --no-jit`, `bin/proteus-vm`）＋ Issue #1063 4/4 PASS
- **Suite 2 5 回中央値ベンチマーク (`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`, `build/compiler_driver_in.scm` 93,493 B → `.s` 697,962 B)**:
  - `Proteus --mode=tiered (th=8192)`: 中央値 **13.704s**（平均 `13.744s`, 範囲 `13.341..14.536s`, Peak RSS `218.1 MiB`, vs Gauche `1.48x`）
  - `Proteus --vm (proteus-vm)`: 中央値 **17.903s**（平均 `17.863s`, 範囲 `17.751..17.973s`, Peak RSS `187.8 MiB`, vs Gauche `1.94x`）
  - `Gauche (gosh)`: 中央値 **9.233s**（平均 `9.242s`, 範囲 `9.188..9.341s`, Peak RSS `206.8 MiB`, vs Gauche `1.00x`）
  - アセンブリ一致性: `[PARITY] PASS: tiered == vm == gosh`（SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）
  - 別パス `--mode=tiered --stats`（`13.471s`, Peak RSS `217.8 MiB`）:
    - `[Tiered JIT Stats] tier=fast promotions=119 dispatches=13211225 tier2-promotions=92 tier2-dispatches=13160257 code-bytes=689268`
    - `[Tiered JIT Rejects] total=432 meta-missing=221 too-small=26 node-limit=19 gvar-unbound=2 callee-captured=154 callee-unsafe-extern=10`
- **新規診断で特定された既存課題（挙動不変原則のため `#1091` では未修正・後続送付）**:
  1. **既存 `callee-captured` 誤拒否バグ（[Issue #1083](../../1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md) / [Issue #1092](../../1092-review-tier1-promotion-minimum-size-condition.md) 向け重要発見）**: [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm#L1601-L1604) (`%vm-run-core`) がトップレベル実行時に `init-env = (cons init-fvec '())`（空ベクタ `'#()` を含む 1 要素リスト）を与えるため、トップレベル定義クロージャの `vm-closure-env` が `(#())` となり、[compile_and_go.scm](../../../../src/driver/compile_and_go.scm#L1451-L1453) の `(null? (vm-closure-env val))` 判定が常に失敗して `callee-captured=154`（全拒否 `432` 件中 35.6%）を誘発している。
  2. **既存 `proteus-cng --cng-whole-module` ブロック（`#1134` / `c4d3775` 起因）**: `build/compiler_r7rs_expanded.scm` 中の `run-cogen-cli`（[cogen.scm](../../../../src/workbench/cogen.scm)）が参照する `process-exec` が `eval.scm` / `proteus_host_export_table` 未登録のため `CWE-829: Unresolved external symbol in JIT slab -> "proteus_fn_process_exec"` で停止する。ABI・セキュリティ精査の上で専用後続 Issue にて解消する。
