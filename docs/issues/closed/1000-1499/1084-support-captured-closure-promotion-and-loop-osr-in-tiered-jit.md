---
ID: 1084
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-17
---

# [FEAT/ENH] Tiered JIT の自由変数キャプチャ済みクロージャ昇格 ＆ ループバックエッジ OSR 実装 (ID: 1084)

## 1. 概要 / Summary

先行の [Issue #1092](./1092-review-tier1-promotion-minimum-size-condition.md) および [Issue #1083](./1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md) により、トップレベル非キャプチャクロージャの推移昇格および高階引数・非インライン callee 向けの Tier-1 → VM アップコールトランポリンが整備された（`closure(1M)` `232.05 → 35.85 ms` [6.47×]、Suite 2 `promotions=228`, `upcalls=7,830,427`）。

しかし依然として、以下の 2 パターンが Tier-1 昇格対象外（Tier-0 VM 実行）に取り残されている：
1. **自由変数をキャプチャしたレキシカルクロージャ**（例: `make-adder`, `compose`, 関数内ローカル `define` ヘルパ）：`%vm-compile-lambda` の `%vm-tier1-no-lex-capture?` により `tier1-meta` が `#f`（`meta-missing`）となり、また BFS 内での参照も `callee-captured` となる。
2. **単発呼び出し関数内のホット `named-let` ループ**（例: `sieve(1M)`, 単発 1,000 万回ループ）：関数の入口 `CALL` 回数が 1 回のみであるため、プロシージャ単位の `call-count` 閾値（既定 `32`）に永遠に到達しない。

### 実測ベースライン（`2026-12-17`、#1083 完了後、3 回試行中央値、`bin/proteus --mode=tiered --fuel unlimited`）

| Workload | `proteus --mode=tiered` (ms) | Gauche `gosh` (ms) | vs Gauche | `--stats` / `--rejects` 現状 |
| :--- | ---: | ---: | ---: | :--- |
| **`sieve_1m_named_let`** (局所 `named-let` 篩) | **305.97** | 68.80 | 4.45x | `promotions=0 dispatches=0`, `Rejects total=0` |
| **`sieve_1m_internal_def`** (局所 `define` `mark`/`lp`) | **459.22** | 65.68 | 6.99x | `promotions=0 dispatches=0`, `Rejects total=2 meta-missing=2` |
| **`make_adder_1m`** (`(make-adder 3)` 1M 回 upcall) | **145.56** | 35.29 | 4.12x | `promotions=1 upcalls=999969`, `Rejects: meta-missing=1` |
| **`compose_1m`** (`(compose inc1 inc2)` 1M 回 upcall) | **357.24** | 52.37 | 6.82x | `promotions=1 upcalls=999969`, `Rejects: meta-missing=1 too-small=2` |
| **`single_call_loop_10m`** (単発 `run 10000000`) | **835.36** | 143.27 | 5.83x | `promotions=0 dispatches=0`, `Rejects total=0` |

- **退行監視マイクロベンチ（`#1083` 完了時点）**: `closure(1M)` `35.85 ms`、`fib(36)` `117.48 ms`、`loop_count(100M)` `175.80 ms`、Suite 2 `13.424 s`（`promotions=228`, `upcalls=7,830,427`, Peak RSS `291.7 MiB`, SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）。

### アーキテクチャ方針（バックエンド・LIR・`.ubc` ワイヤ形式無変更の Pure Scheme Tiered JIT 拡張）
本 Issue でも [`src/backends/`](../../../../src/backends/)・[`src/lir/`](../../../../src/lir/)・`$(PASSES)`（`make check_scheme_no_diff` = 0 差分）、および `*vm-op-max* = 63`（`.ubc` 命令体系・静的検証器）を一切変更せず、以下の 2 本柱を実装する：

1. **Part A: インスタンス多相なキャプチャ済みクロージャ昇格（Trailing `arg-buf` スロット渡し）**
   - 自由変数の値をコンパイル時に `%cng-env-ref` へ焼くと、同一 `vm-proto` を共有する複数インスタンス（例: `(make-adder 1)` と `(make-adder 100)`）が誤って同一値を共有（エイリアス）してしまう。
   - そこで、**キャプチャされた自由変数は毎回 `arg-buf` の末尾スロット（`arity .. arity + n-caps - 1`、合計 `<= 8` 引数）経由で呼び出し時に動的ロードして渡す**（レキシカルクロージャの `(sym depth slot)` を実行時 VM クロージャ環境 `vm-closure-env` から解決）。
   - `compose` の `f`/`g` や `sieve_1m_internal_def` の `lp` → `mark` のようなキャプチャ変数・関数呼び出しは `#1083` の `%vm-tier1-upcall-*` で書換・呼び出し可能とする（さらに自己末尾再帰 `lp` / `mark` は `self-name` としてネイティブ `letrec` 内自己呼び出しへ昇格されるため、内ループに upcall は一切残らない）。
   - Group 15.5 契約（[`test_bootstrap_diagnostics.sh`](../../../../tests/compiler/test_bootstrap_diagnostics.sh#L740-L756)）保護のため、トップレベル `define` がキャプチャクロージャ `cap-fn` を直接インライン参照しようとした場合の BFS `callee-captured` 診断契約は維持する（`cap-fn` 単体および高階引数経由では昇格可能）。
2. **Part B: ループバックエッジ OSR（Tail-only `named-let` 向け `*vm-op-jmp*` バックエッジ昇格）**
   - [`bytecode_compiler.scm`](../../../../src/vm/bytecode_compiler.scm#L1408-L1420) で末尾再帰専用 `named-let`（直接 `*vm-op-jmp*` バックエッジにコンパイルされる純粋ループ）を生成する際、バックエッジ先 `loop-pc`・ループ直後 `exit-pc`・ループ変数群 `(vars . slots)`・外側から参照する非変更ローカル変数 `(sym . (depth . slot))`（`cap-locs`）・Tier-1 メタ（`body-expr`, `callees`, `allocs?`, `gvars`, `has-upcall?`）を `vm-proto` 第 15 スロット（`osr-table`）へ格納する。
   - [`bytecode_vm.scm`](../../../../src/vm/bytecode_vm.scm) の `*vm-op-jmp*` で後方ジャンプ（`<= tgt pc`）が `*vm-osr-threshold*`（既定 `256`）に達したとき、現在の VM フレーム上の生存ループ変数スロット＋捕捉ローカル変数スロットを `arg-buf` に詰めて OSR ネイティブスラブを一発起動し、**ループ残余全体をネイティブ実行した戻り値 `res` をオペランドスタック頂点へ積んで `exit-pc` へジャンプ**する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1031: 階層型 JIT 実装 (Closed)](./1031-implement-tiered-jit-from-bytecode-vm-to-cng-native.md)
  - [Issue #1078: Tiered JIT 昇格カバレッジ拡大 (Closed)](./1078-expand-tiered-jit-promotion-coverage-for-bootstrap-compiler.md)
  - [Issue #1083: Tier-1 → VM アップコールトランポリン導入 (Closed)](./1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md)
  - [Issue #1088: Fast-Compile Tier / 3-Tier 昇格 (Closed)](./1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit.md)
  - [Issue #1091: Suite 2 ベースライン固定と Tier-1 昇格拒否診断 (Closed)](./1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md)
  - [Issue #1092: Tier-1 昇格における極小関数除外条件の精査・推移昇格修正 (Closed)](./1092-review-tier1-promotion-minimum-size-condition.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)
  - [benchmarks/bench_suite2.py](../../../../benchmarks/bench_suite2.py)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/vm/bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm) — `vm-make-proto` / `vm-proto?` を `15 → 16` スロットへ拡張（スロット 15 = `osr-table`、`vm-proto-osr-table` / `vm-proto-set-osr-table!` 追加、既定 `#f`、`*vm-op-max* = 63`・`.ubc` ワイヤ形式不変）
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) — `%vm-compile-lambda` で外側レキシカル変数（`depth >= 1`, `slot >= 0`, 非変更条件付き `cap-specs`）抽出を許可、`%vm-compile-expr` の `named-let` 分岐で OSR ループ記述子（`loop-pc`, `exit-pc`, `vars`, `slots`, `cap-locs`, `tier1-submeta`）を収集し `vm-proto-osr-table` へ登録
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `(vector-length proto)` の `15 → 16` 更新、`%cng-promote-vm-proto-with-tier!` で `cap-specs` を引数リスト末尾へ追加・`(list entry heap arg-buf hlim r12 cap-locs)` 6 要素ベクタ返却、`%cng-promote-vm-osr-loop!` 新設（既存の `%cng-collect-tier1-closure` / `%cng-tier1-rewrite-upcalls` を再利用し重複ロジックを排除）、BFS 側 `callee-captured` 契約維持
- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `CALL`/`TAILCALL`/`%vm-tier1-host-cb-call`/`%vm-tier1-upcall-{0,1,2,3}`（および直接ヘルパ `%vm-tier1-store-caps!`）で 6 要素 `t1-entry` の捕捉スロット読み込みに対応、`*vm-op-jmp*` バックエッジに OSR カウンタ表・`*vm-osr-threshold*`（`256`）・`*vm-osr-promoter*`・`*vm-osr-promotions*`・`*vm-osr-dispatches*`・`exit-pc` ジャンプを実装
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `*vm-osr-promoter*` の設定／クリーンアップ、`--stats` `[Tiered JIT Stats]` 末尾への `osr-promotions=<N> osr-dispatches=<N>` 出力追記
- [x] [tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) — Group 18（18.1–18.7: キャプチャクロージャ多相昇格、`compose`、`sieve_1m_internal_def`、OSR `named-let`、`set!` 変更保護・外側 `named-let` 非昇格ガード、4MB Nursery GC、`--fuel`/`with-fuel-limit`/例外アンワインド）追加
- [x] [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — `sieve_1m_named_let`, `sieve_1m_internal_def`, `make_adder_1m`, `compose_1m`, `single_call_loop_10m`, `closure(1M)`, `fib(36)`, `loop_count(100M)`, Suite 2（5 回中央値＋`--stats` / `[Tiered JIT Rejects]` 差分）を追記
- **不変領域**: [`src/backends/`](../../../../src/backends/)・[`src/lir/`](../../../../src/lir/)・`$(PASSES)` は一切変更せず、`make check_scheme_no_diff`（0 差分）および 3 段階ブートストラップ不動点を維持する。

---

## 4. セキュリティ脅威分析 ＆ 制約 / Threat Analysis & Constraints

- **CWE-787（境界外 `arg-buf` 書込防止）**:
  - 呼び出し仮引数 `arity` と自由変数捕捉数 `n-caps` の合計が **`(+ arity n-caps) <= 8`** を満たすことをコンパイル時（`bytecode_compiler.scm`）および昇格時（`compile_and_go.scm`）・実行時（`bytecode_vm.scm`）の多層で厳格検証し、4KB `arg-buf` への固定スロット書込境界を超えないことを保証する（OSR ループも `(+ (length vars) (length cap-locs)) <= 8`）。
- **CWE-400（燃料制限 `--fuel` / `with-fuel-limit` ＆ キャッシュ／コンパイル上限）**:
  - `--fuel` が有限値かつ高速 OSR が燃料をバイパスするリスクを防ぐため、`(car *proteus-fuel-limit*)` が有効（`with-fuel-limit` 実行中）または無限燃料でない小燃料設定（例: `unlimited-fuel?` でないかつ `< 1000000`）時は OSR 突入をスキップして VM インタプリタ側 `JMP` 燃料消費を維持する（またキャプチャ＋upcall 時は `#1083` のインライン燃料検査が稼働）。
  - 1 つの `vm-proto` あたりの OSR 対象ループ数に上限（`<= 16`）を設け、OSR スラブも `cng-max-native-cache-entries` / `cng-max-code-bytes` の共有セッション上限に従う（超過時は `cache-full` 扱い・再試行しない状態へ固定）。
- **レキシカル捕捉の健全性（`set!` 変更保護 ＆ インスタンス非エイリアシング）**:
  - 自由変数は値コピーで渡されるため、**外側スコープで `set!` により後から代入変更される変数（例: 自己ループ外でミューテートされるローカル束縛）を捕捉したクロージャ／OSR ループは捕捉対象に含めない（または `%vm-expr-set-bang-vars` で非昇格）** ことで、ネイティブスラブと VM 環境間の値不整合を防ぐ。
  - 外側で `set!` される「グローバル変数」は既存のライブセル（`(%cng-env-ref idx)`）＋ `%vm-tier1-invalidate-transitive!` により引き続き即時無効化される。
- **OSR オペランドスタック・ネストループの健全性**:
  - OSR 対象を「`(loop-pc)` 直前バックエッジ `*vm-op-jmp*` が末尾位置かつオペランドスタック差分ゼロで到達する tail-only `named-let`」に厳格限定する。
  - さらにループ本体が**外側の `*vm-active-loops*` の名前を末尾呼び出しで参照している場合（例: 内側ループから外側ループへ抜ける脱出分岐）は、内側ループが外側へ `*vm-op-jmp*` した後に別の戻り先へ移るため、OSR 対象から明確に除外**する。
- **GC ＆ 例外アンワインド安全性**:
  - OSR スラブおよび `%vm-tier1-upcall-*` を含む全キャプチャ昇格スラブは `any-allocs? = #t`（`tier1-host-gc? = #t`）を維持し、4MB Nursery Minor GC 発生時にも `r12` と保守的スタックルートが一貫保護される。
  - 例外発生時はホスト `guard`／`proteus_handler_chain` により直接アンワインドし、OSR 戻り後の `exit-pc` ジャンプは実行されない。
- **後方互換性 ＆ 自己ホスティング制約**:
  - Group 15.5（`callee-captured` 診断契約）、`[Tiered JIT Stats]` 既存フィールド順（末尾に `osr-promotions=<N> osr-dispatches=<N>` のみ追加、`--stats` 無指定時は無出力）、`.ubc` シリアライズ互換性（`osr-table` は `.ubc` にシリアライズ不要で再生成または `#f` 既定）を厳守する。
  - 2 引数 `+` / `*`、第一級 `car`/`cdr` 禁止（`make lint_sexpr` PASS）、Zero Gauche 依存（`make verify_zero_gauche` PASS）を厳守する。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit`

### Step 1: `vm-proto` 16 スロット拡張（[src/vm/bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm)）
1. `vm-make-proto` のベクタ長を `15 → 16` に拡張し、スロット `15`（既定 `#f`）用の `vm-proto-osr-table` / `vm-proto-set-osr-table!` を追加する。
2. `vm-proto?` の `(= (vector-length x) 16)` を更新し、`src/driver/compile_and_go.scm` の同検査および `tests/` 内のベクタ長前提箇所を一括同期する（`verify-bytecode-proto` および `*vm-op-max* = 63` は変更しない）。

### Step 2: レキシカル捕捉解析 ＆ `named-let` OSR メタ収集（[src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)）
1. **変更変数（`set!` 対象）スキャン補助 `%vm-collect-set-vars`**:
   - 式木内の `(set! sym rhs)` を走査し、`set!` される変数シンボル集合を収集する。
2. **キャプチャクロージャ向け `tier1-meta` 拡張（`%vm-compile-lambda`）**:
   - 外側レキシカルスコープ `lex`（`depth >= 1`）を参照するシンボル `gvars` / `callees` について、従来の「すべて拒否（`%vm-tier1-no-lex-capture?`）」を改め、以下を満たす場合は `(list sym depth slot)` のリスト `cap-specs` を抽出してメタ末尾（第 9 要素）へ格納する（なおトップレベル・レキシカル外は `cap-specs = '()` で従来と完全同型）:
     - `(+ arity (length cap-specs)) <= 8`
     - `sym` が `%vm-lex-lookup` で `depth >= 1` かつ有効スロット `>= 0` に解決されること
     - 捕捉対象の `sym` が**定義ラムダ内または外側の `set!` 対象集合に含まれない**こと（または捕捉変数が不変であること）
   - キャプチャ位置から来た呼び出し対象（`callees` のうち `cap-specs` に含まれる変数名）は、Cogen 展開側で `bound-vars` 扱いにし `%cng-tier1-rewrite-upcalls`（`#1083`）で `%vm-tier1-upcall-*` へ変換する（自己関数名 `meta-name` の末尾・再帰呼び出しは内部ループとして直接 `letrec` に留める）。
   - `callees` に残ったグローバル非ローカル関数は従来通り BFS（#1092 / #1083）で処理する。
3. **Tail-Only `named-let` OSR メタ収集（`%vm-compile-expr` L1408–1420）**:
   - `loop-pc` 発行から本体コンパイル直後 `exit-pc`（`(%vm-cstate-pc cs)`）までの間に、以下の条件をすべて満たす場合のみ OSR エントリ `(vector loop-pc exit-pc lname vars slots cap-locs osr-submeta 0 #f)` をプロト単位テーブル（上限 16 個）へ追加する:
     - `norm-body` が `%vm-tier1-collect-callees-ctx` を `self-name = lname` で通過すること
     - `norm-body` が外側の `*vm-active-loops*` 名を一切参照しないこと（外側ループ脱出排除）
     - ループ外で定義された使用中レキシカル変数 `gvars`（`(not (memq g vars))`）を `lex` 上で `(depth . slot)` の `cap-locs` に解決でき、`(+ (length vars) (length cap-locs)) <= 8` かつ外側 `set!` 非対象であること
     - 本体が小規模すぎる定数ループ（例: `(length vars) == 0` 等）や `node-limit` 超過時は無害にスキップ。

### Step 3: キャプチャ渡し ＆ OSR 昇格コンパイラ（[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)）
1. **共通共有ロジックの活用**: `%cng-promote-vm-proto-with-tier!` と `%cng-promote-vm-osr-loop!` で、パラメータ結合・`%cng-collect-tier1-closure`・`%cng-tier1-rewrite-upcalls`・`%cng-compile-native-slab-with-fenv` の共通処理を共有ヘルパ（例: `%cng-compile-tier1-plan!`）へ抽出し、コード重複をゼロにする。
2. **キャプチャ変数引数の追加**:
   - `tier1-meta` の `cap-specs = ((sym depth slot) ...)` がある場合、エントリー仮引数へ `(append params cap-syms)` を設定し、`%raw-load arg-buf (* i 8)` を `(+ arity n-caps)` 本生成する。
   - **重要**: `cap-specs` が非空のとき、`cap-callees`（捕捉変数のうち関数として呼ばれる変数群）は BFS `callees` へ流さず `rewrite-upcalls` の `bound-vars` へ渡して `%vm-tier1-upcall-*` 経由でディスパッチする（例: `compose` の `f`/`g`、`sieve_1m_internal_def` の `lp` → `mark`）。
   - 返却ベクタは、非キャプチャ時は従来の 5 要素 `#(entry heap arg-buf hlim r12)`、キャプチャあり時は 6 要素 `#(entry heap arg-buf hlim r12 cap-locs)` とする（`cap-locs` は `((depth . slot) ...)` の軽量ベクタまたはリスト）。
3. **OSR ループ昇格 `%cng-promote-vm-osr-loop!`**:
   - エントリーシグネチャは `(lambda (<vars...> <cap-syms...>) (letrec ((<lname> (lambda <vars> <rewritten-body>))) (<lname> <vars...>)))` とし、同じ `%cng-collect-tier1-closure` ＆ `tier1-host-gc?` でネイティブスラブを生成する（`osr-dispatches` 時にループ残余全反復を一発完了）。

### Step 4: VM ランタイム拡張（[src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm)）
1. **捕捉スロット読込ヘルパ（CWE-787 境界チェック付き）**:
   - VM フレーム `stack`/`loc-base`/`vstate` からの呼出用と、クロージャ単体 `vm-closure-env` からの呼出用（`%vm-tier1-upcall-{0,1,2,3}` / `%vm-tier1-host-cb-call`）の 2 つのヘルパを用意し、`(= (vector-length t1-entry) 6)` の場合は `cap-locs` を辿って `arg-buf` の `arity .. arity + n-caps - 1` へ格納する。
   - **重要**: `%vm-tier1-upcall-{0,1,2,3}` の高速経路でも `(< (+ argc n-caps) 9)` を検証しつつ `(vector-ref callee 1)` (`vm-closure-env`) から `cap-locs` をロードするため、`make-adder` 100 万回呼び出しも VM ディスパッチなしに直接 `%jit-call-raw1` で実行できる！
2. **`JMP` バックエッジ OSR フック（`bytecode_vm.scm` L759–772）**:
   - `<= tgt pc` かつ `(and has-tier1? (not (car *proteus-fuel-limit*)) unlimited-fuel?)` で、現 `proto` が `osr-table` を持ち `tgt` に一致する OSR エントリがある場合：
     - バックエッジカウンタを `+1` し、`*vm-osr-threshold*`（`256`）未満ならそのまま VM バックエッジ継続。
     - 閾値到達時にコンパイル済みスラブ `t1-vec`（未コンパイルなら `*vm-osr-promoter*` 呼び出し、失敗時は `'osr-disabled` を記録して再試行ゼロ）が存在すれば、`vars` 用 `slots` と `cap-locs` を `arg-buf` へ格納し、ネイティブスラブを呼び出す（例: `allocs?` なら `hcur`/最終 `r12` 同期付き）。
     - ネイティブスラブが完了して戻り値 `res`（`*vm-tier1-fallback-sentinel*` でない）を得たら、`**(vector-set! stack sp res)**` でループ式全体の値をスタックへ積み、`osr-dispatches` を `+1` して `(loop (+ sp 1) fp stack code loc-base exit-pc)` へ直接飛ぶ！
3. **`jit.scm` の配線・`--stats` 出力**:
   - `*vm-osr-promoter*` の登録・リセットと、[`[Tiered JIT Stats]`](../../../../src/driver/jit.scm#L1940-L1970) 末尾への ` osr-promotions=<N> osr-dispatches=<N>` 出力（`--stats` 未指定時は一切出力しない）を追加する。

### Step 5: Group 18 回帰テスト追加（[tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh)）
- **18.1**: `(make-adder 3)` / `(make-adder 100)` 多相キャプチャクロージャが同一 `vm-proto` で独立して Tier-1 昇格・高階 upcall 実行されること（非エイリアシング検証、`Rejects total=0`）。
- **18.2**: `(compose f g)` キャプチャ済み高階クロージャが `promotions>=1`, `upcalls>=1` で正しく結果 `3000` を返すこと。
- **18.3**: ローカル `define` を含む `sieve`（`internal_def` 小版 `n=10000` -> `1229`）が `promotions>=1` で昇格・通過すること。
- **18.4**: 局所 `named-let` `sieve`（`n=10000` -> `1229`）および単発 `single_call_loop`（`100000` 反復）が `osr-promotions>=1`・`osr-dispatches>=1` で OSR 昇格すること。
- **18.5**: 外側 `named-let` への脱出分岐を含む入れ子 `named-let` および非末尾 `named-let` が OSR 誤適用で誤動作しないこと。
- **18.6**: 外側レキシカル変数を `set!` で書き換える場合・`PROTEUS_GC_PROFILE=standard`（4MB Nursery）下での OSR ＋ upcall 大量確保が破損・OOM しないこと（および従来の Group 15.5 `callee-captured` 拒否診断が壊れていないこと）。
- **18.7**: `--fuel` 制限・`with-fuel-limit`・ループ内 `guard`/`raise` 例外送出で OSR が安全にバイパスまたはアンワインドすること。

### Step 6: 実測ベンチマーク ＆ 全品質ゲート検証
1. 全 5 本の対象ワークロード（`sieve_1m_named_let`, `sieve_1m_internal_def`, `make_adder_1m`, `compose_1m`, `single_call_loop_10m`）および退行監視ベンチ（`closure(1M)`, `fib(36)`, `loop_count(100M)`, Suite 2 `python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`）を実測し、[benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) へ反映する。
2. `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）, `make check_scheme_no_diff`（0 差分）, `make test_bootstrap_diagnostics`, `make test_tiered_tier1_srfi_promotion`, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` を全 PASS させる。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] キャプチャ済みクロージャ昇格とループバックエッジ OSR が稼働し、5 回試行中央値（`bin/proteus --mode=tiered --fuel unlimited`）が以下を達成すること：
  - `sieve_1m_named_let`: **`305.97 ms → 52.21 ms`**（目標 `<= 60 ms`・Gauche `68.80 ms` 撃破、`osr-promotions=2` / `osr-dispatches=56`、`Rejects total=0`）
  - `sieve_1m_internal_def`: **`459.22 ms → 63.29 ms`**（目標 `<= 65 ms`・Gauche `65.68 ms` 撃破、`promotions=2` / `upcalls=78487`、`Rejects total=0`）
  - `make_adder_1m`: **`145.56 ms → 45.62 ms`**（目標 `<= 50 ms`、`promotions=2`, `upcalls=999969`、`Rejects total=0`）
  - `compose_1m`: **`357.24 ms → 112.24 ms`**（目標 `<= 130 ms`、`promotions=4`, `upcalls=2999907`、`Rejects total=0`）
  - `single_call_loop_10m`: **`835.36 ms → 40.10 ms`**（目標 `<= 60 ms`・Gauche `143.27 ms` 撃破、`osr-promotions=1` / `osr-dispatches=1`、`Rejects total=0`）
- [x] `closure(1M)` (`35.85 → 36.24 ms`, `+1.1%`)・`fib(36)` (`117.48 → 123.67 ms`, `+5.3%`, vs `#1092` `-1.5%`)・`loop_100m_osr` (`175.80 → 180.54 ms`, `+2.7%`, vs `#1092` `-1.1%`) が `#1083` ベースラインから 10% 超退行しないこと。
- [x] Suite 2（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`）で `tiered == vm == gosh` SHA-256 ビット完全一致（`9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）を維持し、`--stats` / `[Tiered JIT Rejects]` 差分および上記マイクロベンチ結果が [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録されていること。
- [x] [test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh) Group 18（18.1–18.7）および Group 1–17（全 `78/78`）が全 PASS し、`make test_tiered_tier1_srfi_promotion`（および Group 15.5 `callee-captured` 契約）が PASS すること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）, `make check_scheme_no_diff`（0 差分）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて 100% PASS すること。

---

## 7. 検証結果サマリー / Verification Summary

- **品質ゲート**:
  - `make verify_zero_gauche`: PASS（Gauche 依存ゼロ）
  - `make lint_sexpr test_lint_sexpr`: PASS（417 ファイル括弧均衡、23/23 単体テスト OK）
  - `make test_r7rs_traceability`: PASS（124 `.sld`, 56 `.scm`, フロントエンド診断タグ, `docs/ref_r7rs_compliance.md`）
  - `make check_scheme_no_diff`: PASS（0 diff lines across 2 Scheme suites）
  - `make test_bootstrap_diagnostics`: PASS（**78/78**, Group 1–18 全 PASS）
  - `make test_tiered_tier1_srfi_promotion`: PASS（4 インタプリタモード＋`--stats` 検証＋AOT ELF）
  - `./bootstrap.sh`: PASS（14 モジュール・`proteus_stdlib`・`stage2-modular == stage3-modular` SHA-256 `650e7326e6371290ef124ce0a07924174d75fb4d51bd557b3999f195997463c4` 完全一致）
  - `make test_fast`: PASS
  - `make test_r7rs_jit_cng`: PASS（`bin/proteus` `923/923`, `bin/proteus-cng` `923/923`, `proteus --no-jit` `923/923`, `bin/proteus-vm` `923/923` + Issue #1063 4/4 PASS）
- **Suite 2 5-Trial 実測（`--trials 5 --warmup 1`）**:
  - `tiered (th=8192)`: 中央値 **`14.618s`**、Peak RSS **`303.7 MiB`**、`1.61x vs Gauche`（`gosh`: `9.085s` / `vm`: `17.527s`）、3 者 `[PARITY] PASS`（SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`）。
  - `--stats`: `promotions=232 dispatches=13996974 tier2-promotions=166 tier2-dispatches=12768211 code-bytes=2599094 upcalls=8187889 osr-promotions=161 osr-dispatches=309826` / `Rejects: total=235 meta-missing=126`（`meta-missing` `-40.0%`、総拒否 `-22.2%`）。
