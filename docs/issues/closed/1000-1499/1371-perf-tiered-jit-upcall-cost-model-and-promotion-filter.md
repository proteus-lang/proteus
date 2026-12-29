---
ID: 1371
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] Tiered JIT「Upcall 税」抑制コストモデル ＆ 動的降格・境界インライン化（Suite 2 VM 逆転解消） (ID: 1371)

## 1. 概要 / Summary
大規模ワークロード（Suite 2）のベンチマーク計測において、`tiered` モード（10.72 s）が純粋 `vm` モード（8.01 s）より遅くなる逆転現象が確認されている。主因は、Tier-1 ネイティブへ昇格された関数内部から約 **818 万回の Tier-1 → VM Upcall（`%vm-tier1-upcall-{0,1,2,3,n}`）** が発生し、ネイティブ実行の利得を境界往復コスト（「Upcall 税」）が上回っているためである。

実コード監査により、現行実装は以下の状態であることが確認された：
- [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm):59-88：`*vm-tier1-reject-count* = 19`（インデックス `0..18`: `'meta-missing`〜`'invalidated`）のみ定義されており、Upcall 密度超過・動的降格を表す拒否理由カウンタが未実装。
- [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm):245-315：昇格判定・ディスパッチ（`%vm-tier1-call-vec`、`vm-proto-tier1-dispatches`）は実行回数（`base-th = *vm-tier1-threshold*`, ループ保有時は上限 `256`）のみを参照しており、Upcall 発生比率を監視していない。
- [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm):2848-3073：`%vm-tier1-upcall-slow-{0,1,2,3}` / `%vm-tier1-upcall-{0,1,2,3,n}` はグローバル `*vm-tier1-upcalls*` を加算するのみで、呼出し元プロトタイプ別の Upcall 数追跡や自動降格（de-promotion）を持たない。
- [compile_and_go.scm](../../../../src/driver/compile_and_go.scm):1492-1496, 1975-2002：`upcall-cell-map` / `res-upcall?` / `any-upcall?` を既に算出しており、`%cng-tier1-rewrite-r7rs-prims` および `%cng-tier1-rewrite-upcalls` で変換を行っているが、ループ非保有かつ Upcall 密度が高い関数を昇格前に弾く静的フィルタがない。
- [jit.scm](../../../../src/driver/jit.scm):1723-1745：`--jit-stats` は `promotions` / `dispatches` / `tier2-dispatches` / `upcalls` / `osr-dispatches` と `vm-tier1-reject-names` を出力するため、新規拒否・降格カウンタを直結可能。

本 Issue では、**静的昇格前 Upcall 密度フィルタ**、**実行時 Upcall 比率監視＆クールダウン付き自動降格**、および**頻出 Upcall 要因プリミティブのネイティブ直接化**を導入し、全ワークロードで `tiered <= vm` を達成する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-23 内生メタトレーシング JIT アーキテクチャ](../../../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [Issue #1088 (Fast Baseline Codegen Tier)](./1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit.md)
  - [bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm)
  - [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)
  - [compile_and_go.scm](../../../../src/driver/compile_and_go.scm)
  - [jit.scm](../../../../src/driver/jit.scm)

---

## 3. 脅威モデルと設計制約 / Threat Model & Constraints
| 観点 / 脅威 | CWE / 制約 | 防御設計 |
| :--- | :--- | :--- |
| **再昇格スラッシング（CPU 枯渇）** | CWE-400 | 動的降格したプロトタイプは即時再昇格を禁止し、`*vm-tier1-demote-cooldown*`（または恒久 `'tier1-disabled`）でコンパイル連発を抑止。 |
| **Fuel・再帰深度バイパス** | CWE-674 / CWE-400 | 既存の `*vm-tier1-upcall-fuel-box*` / `*vm-tier1-upcall-depth*` 検査および `dynamic-wind` / `guard` 復元（[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm):2852-2921）を絶対に弱体化させない。 |
| **統計・監視構造の肥大化** | CWE-400 | 呼出し元追跡はグローバル単一スロット `*vm-tier1-active-proto*` とプロトタイプ上の固定整数カウンタ（`upcall-count` / `demote-cooldown`）のみを使用し、毎 Upcall でのハッシュ割付・ヒープ割付を禁止。 |
| **Upcall 境界の型混同・例外漏れ** | CWE-843 / CWE-755 | ネイティブ直接化したプリミティブは `exact?` / `fixnum` / `pair?` / `vector?` の型ガード失敗時に既存の安全経路（VM / ランタイム）へ Fail-Closed フォールバックする。 |
| **Scheme セルフホスト制約** | Stage 2 == Stage 3 | `set!` ローカル変数禁止（cons ボックス・ベクタ使用）、2 引数 `+`/`*`、`make lint_sexpr` / `verify_zero_gauche` / `check_scheme_no_diff`（`0 diff`）準拠。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm)（`<vm-proto>` 16 → 19 スロット拡張：`upcall-count` / `slow-upcall-count` / `alloc-dispatches`）
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)（拒否理由インデックス `19: 'upcall-heavy` / `20: 'upcall-demoted` 拡張、`*vm-tier1-active-proto*`、プロトタイプ別 Upcall 計数＆動的降格、`'host-gc` Tier-1 ネイティブ間高速 Upcall、統計リセット）
- [x] [compile_and_go.scm](../../../../src/driver/compile_and_go.scm)（`%cng-compile-tier1-plan!` 内の静的 Upcall 密度フィルタ `%cng-tier1-upcall-heavy?`、`vm-proto?` 整合）
- [x] [jit.scm](../../../../src/driver/jit.scm)（`--stats` 出力への `demotions=` / `upcall-heavy` / `upcall-demoted` 反映、正常／例外終了時の `*vm-tier1-active-proto*` リセット）
- [x] [test_tiered_jit_upcall_cost_model.sh](../../../../tests/jit/test_tiered_jit_upcall_cost_model.sh)（新規・18/18 PASS）
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk)（`test_tiered_jit_upcall_cost_model` 登録）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1371-tiered-jit-upcall-cost-model`

1. **Step 1 — 拒否・降格カウンタ ＆ 呼出し元追跡基盤 ([bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm))**:
   - `*vm-tier1-reject-count*` を `19` → `21` へ拡張し、`*vm-tier1-reject-names*` に `19: 'upcall-heavy`・`20: 'upcall-demoted` を追加（`vm-tier1-reset-stats!` の初期化含む）。
   - アクティブプロトタイプ追跡 `*vm-tier1-active-proto*`（`cons #f '()`）を導入し、`%vm-tier1-call-vec`（および Tier-1 実行ラップ）入口・出口で `guard` 復元しつつセット／リストアする。
   - `%vm-tier1-upcall-{0,1,2,3,n}` および `%vm-tier1-upcall-slow-{0,1,2,3}` で `*vm-tier1-active-proto*` が非 `#f` のときにプロトタイプ側の軽量 Upcall カウンタをインクリメントする。
2. **Step 2 — 静的昇格前 Upcall 密度フィルタ ([compile_and_go.scm](../../../../src/driver/compile_and_go.scm))**:
   - `%cng-compile-tier1-plan!` にて `%cng-tier1-rewrite-upcalls` 後の `closure-bindings` に対して、Upcall 呼出地点数（`%vm-tier1-upcall-*`）と総式ノード数を 1 パス走査するヘルパ `%cng-tier1-count-upcalls-and-nodes` / `%cng-tier1-upcall-heavy?` を追加。
   - `has-loop?` が `#f` かつ `upcalls > 0` かつ `upcalls * 8 >= nodes` の場合、`is-tier2?` / `is-osr?` でなければ `(vm-tier1-record-reject! 19)` を記録し `'tier1-disabled` を返して昇格をスキップする。
3. **Step 3 — 実行時 Upcall 比率監視 ＆ 自動降格 ([bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) / [jit.scm](../../../../src/driver/jit.scm))**:
   - 割付／Upcall 可能プロトタイプのディスパッチ経路（`%vm-tier1-call-alloc-vec` / `%vm-tier1-call-alloc-vec-direct`）にて、最小サンプル数（`alloc-dispatches >= 64`）到達時に `slow-upcall-count >= alloc-dispatches * 1` を判定（非割付リーフ関数へのオーバーヘッドゼロ）。
   - 閾値超過時は `tier1-entry` を `'tier1-disabled` へ降格（`tier-level = 0`）、`(vm-tier1-record-reject! 20)` を記録し、以後は VM 実行へ直接落として境界往復を遮断する（再昇格スラッシング防止）。
   - `jit.scm` の `--stats` 出力へ `demotions=` および `upcall-heavy` / `upcall-demoted` 件数を反映する。
4. **Step 4 — `'host-gc` Tier-1 ネイティブ間高速 Upcall 経路 ([bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm))**:
   - `%vm-tier1-upcall-{0,1,2,3}` で `flag == 'host-gc` の Tier-1 カレーを `%vm-tier1-call-alloc-vec-direct` 経由で直接ネイティブ呼出しし、不要な `%vm-tier1-upcall-slow-*` VM 再突入を排除。
5. **Step 5 — テスト ＆ 性能計測**:
   - `tests/jit/test_tiered_jit_upcall_cost_model.sh`（18/18 PASS）を作成・登録し、`benchmarks/bench_suite2.py` で改善前後を実測。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Suite 2 相当の Upcall 多発ワークロードで `tiered` の Upcall 回数が激減し、`tiered` 実行時間が `vm` を上回る（`tiered <= vm`）こと（実測値を記録）
- [x] 純粋数値・再帰ホットループ（`fib` / `tak` 等）の Tier-1 / Tier-2 / OSR 性能に退行がないこと（`upcalls=0`, `demotions=0`）
- [x] `--stats` で新規拒否理由 `'upcall-heavy`（idx 19）および動的降格 `'upcall-demoted`（idx 20）が観測でき、再昇格スラッシングが発生しないこと
- [x] 新規 `tests/jit/test_tiered_jit_upcall_cost_model.sh` および以下全ゲート PASS：
  - `bash .githooks/pre-commit`（`verify_zero_gauche` / `lint_sexpr` / `verify_module_headers` / `test_r7rs_traceability` / `verify_public_claims` / `verify_markdown_links` / `verify_pages_site` / 残留 `ulisp` 0 件）
  - `make test_r7rs_jit_cng`（4 エンジン各 `923/923` PASS、完全一致）
  - `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: `0 diff`）＆ `make test_verify_regression`（`73/73` PASS）
  - `./bootstrap.sh`（`stage2 == stage3` SHA-256 `c617e4052e10e8e4e3ea9f1cb5703eeee554e01b861ce4a482c44935f13586cf`）＆ `make -j4 jit cng vm`

---

## 7. 実測結果 / Measured Results (Suite 2: `build/compiler_driver_in.scm`, 182,240 B)
| 指標 | Before (baseline, trials=1) | After (trials=3, warmup=1) | 変化 |
| :--- | ---: | ---: | ---: |
| `proteus-vm` (median) | `20.183s` (`313.2 MiB`) | `19.163s` (`18.981..19.180`, `313.7 MiB`) | −5.1% |
| `proteus --mode=tiered (th=8192)` (median) | `20.400s` (`334.7 MiB`) | **`16.142s`** (`16.057..16.214`, `327.9 MiB`) | **−20.9% (`−3.021s` / 15.8% faster than VM)** |
| `upcalls` | `4,335,202` | **`3,121,712`** | **−28.0%** |
| `demotions` / `upcall-demoted` | `0` | **`16`** | スラッシングゼロ |
| `tier2-promotions` | `139` | `129` | −10 |
| `code-bytes` | `1,533,407` | **`1,490,724`** | **−42,683 B (−2.8%)** |
| ASM SHA-256 Parity (`vm == tiered`) | `0a036c31f2fc` | `0a036c31f2fc` | PASS |

### 追加検証結果
- `tests/jit/test_tiered_jit_upcall_cost_model.sh`: `18/18` assertions PASS
- `make test_r7rs_jit_cng`: `bin/proteus` `923/923` (`6.20s`), `bin/proteus-cng` `923/923` (`10.79s`), `proteus --no-jit` `923/923` (`6.41s`), `bin/proteus-vm` `923/923` (`3.50s`)
- `check_scheme_no_diff`: `0 diff lines across 2 Scheme suites (baseline=a50b3f6)`
- `make test_verify_regression`: `73/73` assertions PASS
- `verify_public_claims`: PASS (`bin/proteus-boot` SHA-256 `c617e4052e10...`, `14,077,288 B`, `fib_30=1.81 ms`, `loop_10m=0.31 ms`, `ELF=11,400 B`)
