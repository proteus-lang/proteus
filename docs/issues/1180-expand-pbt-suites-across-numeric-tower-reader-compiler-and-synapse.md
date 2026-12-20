---
ID: 1180
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断プロパティベーステストスイートの本格展開 (ID: 1180)

## 1. 概要 / Summary

Phase P2b として、`(srfi 252)`（[Issue #1178](closed/1000-1499/1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)、完了済）および `(proteus property)`（[Issue #1179](closed/1000-1499/1179-implement-proteus-property-extensions-and-shrinker-integration.md)（完了済））を活用し、ROI の高い Proteus コアサブシステム横断でプロパティベーステスト（PBT）スイートを本格展開する。

1. **数値タワー PBT**: **59-bit reader 昇格境界（`±2^58`）** および **62-bit native fixnum 境界（`±2^61`）**、Bignum 30-bit limb（`radix = 2^30`, `*bignum-max-limbs* = 4096`）繰上り/借用/正規化、Proteus `<flonum>` 特殊値（`-0.0`, `+inf.0`, `-inf.0`, `+nan.0`, `1.0e-6`, `DBL_MAX`）、`lib/core/ieee754.scm` binary64 ビットレベル変換（非正規化数含む）、正確有理数/有理複素数の代数的法則・`exact`/`inexact` 伝播・`floor/` 恒等式・`number->string`↔`string->number` ラウンドトリップ。
2. **Reader / Printer / Unicode PBT**: `#\null`・制御文字・エスケープ・UTF-8 マルチバイト・空シンボル `||`・数値様シンボル・長大文字列/バイトベクタ（`> 32B` / `> 4KB`）・ドット対・循環/共有構造（`write-shared`）を含む `read`↔`write` ラウンドトリップ。
3. **Nanopass / LIR 意味保存差分 PBT**: スコープ整合 AST 生成＋構造対応自動 Shrinking（`test-property/shrink`）による `eval-core-anf` vs LIR VM vs AOT の 3 系統差分検証。
4. **Synapse 並行ランタイム状態遷移 PBT**: タスクローカル `current-random-source` 隔離下でのキュー/チャネル/スケジューラ操作列生成・決定論的リプレイ・`shrink-ddmin-list` 最小化。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [テストおよび検証ガイド](../guide_testing.md)
  - [Issue #1175: SRFI 194 乱数データジェネレータの実装](closed/1000-1499/1175-implement-srfi-194-random-data-generators.md)（完了済）
  - [Issue #1178: SRFI 252 公式全 31 エクスポート完全準拠化](closed/1000-1499/1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)（完了済）
  - [Issue #1179: (proteus property) 実戦 PBT 拡張・Shrinker 統合](closed/1000-1499/1179-implement-proteus-property-extensions-and-shrinker-integration.md)（完了済・前提依存）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成ファイル
- [ ] `tests/runtime/test_numeric_tower_pbt.scm`（新規: 数値タワー PBT）
- [ ] `tests/r7rs/test_reader_printer_pbt.scm`（新規: Reader / Printer / Unicode / `write-shared` PBT）
- [ ] `tests/compiler/test_nanopass_pbt.scm`（新規: Nanopass / LIR 3 系統意味保存差分 PBT）
- [ ] `tests/concurrency/test_synapse_state_pbt.scm`（新規: Synapse 状態遷移 PBT）

### 既存更新ファイル
- [ ] [`Makefile`](../../Makefile)（`.PHONY`・`test_pbt_smoke`, `fuzz_pbt_deep` 公開ターゲット登録）
- [ ] [`mk/test_runtime.mk`](../../mk/test_runtime.mk)（`test_numeric_tower_pbt`, `test_reader_printer_pbt`, `test_synapse_state_pbt`）
- [ ] [`mk/test_compiler.mk`](../../mk/test_compiler.mk)（`test_nanopass_pbt`, `lint_sexpr` 対象への全 4 新規ファイル追加）
- [ ] [`mk/test_suites.mk`](../../mk/test_suites.mk)（`test_pbt_smoke`, `fuzz_pbt_deep`, `TEST_PARALLEL_TARGETS` 編入）
- [ ] [`docs/guide_testing.md`](../guide_testing.md)（2 段階実行モデル・再現コマンド追記）

---

## 4. 実行時間・決定論性・運用設計 / CI Budget, Determinism & Triage Policy

1. **2 段階実行モデル**:
   - **Tier 1（PR スモーク — `make test_pbt_smoke`、`TEST_PARALLEL_TARGETS` 編入）**:
     - 固定決定論シード、`runs=50..100`（SRFI 252 先頭エッジケース列により少数試行でも境界を確実に網羅）。
     - ポータブルな `(import (proteus property))` スイート（数値タワー・Reader/Printer・Synapse）は高速起動の `./bin/proteus-vm` で実行し（AOT 再コンパイル遅延および `RUN_AOT_STDLIB_TEST` の `!allow-extern` + `make-parameter` リンク制約を回避）、コンパイラパス差分（`test_nanopass_pbt`）は `$(RUN_SCHEME)` または `./bin/proteus-vm` の有界試行で実行することで、追加 CI 時間を **`< 3s`** に抑制する。
   - **Tier 2（Deep 探索 — `PROTEUS_PBT_DEEP=1 make fuzz_pbt_deep`）**:
     - `runs=1000..5000`、`sys-getrandom` で生成した探索シードを実行開始時にバナー表示し、`PROTEUS_PBT_SEED=<seed>` で 1 発再現可能とする。
     - マルチエンジン差分比較（`eval` vs `vm` vs `tiered` vs `AOT`）＋ `test-property/shrink` による自動最小化を実行する。
2. **バグトリアージ規約**:
   - PBT 展開中に発見されたコンパイラ・ランタイムの既存バグは、最小化反例と再現シードを添えて個別 Bug Issue として起票し、本 Issue と相互リンクする（本 Issue に無関係な修正を混在させない）。
3. **Proteus ランタイム固有制約（#1175 / #1178 教訓）**:
   - `<flonum>` は `10^-6` micro 単位固定精度（[`lib/core/flonum.scm`](../../lib/core/flonum.scm)）であり、`< 10^-6` の IEEE 754 非正規化数は `0.0` に丸められる。テスト内の許容誤差・リテラルは `>= 1.0e-5` を用い、binary64 非正規化数は `lib/core/ieee754.scm` のビット変換層で独立検証する。
   - `abs` は stdlib / VM に未定義のため、`(scheme base)` import 下またはローカルヘルパ経由で呼び出す。
   - AOT コンパイル対象となるテストではクォート済み `#u8()` リテラルを使用せず、`make-bytevector` で動的に生成する。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse`

### Step 1: `tests/runtime/test_numeric_tower_pbt.scm`（数値タワー PBT）
- Fixnum **59-bit reader 昇格境界**（`*proteus-fixnum-max* = 288230376151711743 = 2^58 - 1`, `-2^58`）および **62-bit native 境界**（`±2^61`）の昇格/降格、Bignum 30-bit limb（`radix = 2^30`）繰上り/借用/正規化を検証。
- Proteus `<flonum>` の `-0.0`, `+inf.0`, `-inf.0`, `+nan.0`, `1.0e-6`, `DBL_MAX` の演算・比較不変条件を検証（非正規化数は `<flonum>` では表現不可のため、別途 `lib/core/ieee754.scm` の binary64 ビットエンコード/デコード層で検証）。
- 正確有理数/有理複素数の代数的法則（`+`, `-`, `*`, `/`, `gcd`, `lcm`, `floor/`, `truncate/`, exactness 伝播）および `number->string` ↔ `string->number` ラウンドトリップを検証。

### Step 2: `tests/r7rs/test_reader_printer_pbt.scm`（Reader / Printer / Unicode PBT）
- `#\null`, 制御文字, エスケープ文字, UTF-8 マルチバイト文字列, 空シンボル `||`, 数値様シンボル, 長大文字列/バイトベクタ（`> 32B` および `> 4KB`、`make-bytevector` 生成）, ドット対, ベクタ/バイトベクタ, および `write-shared` による循環・共有 DAG を対象に `read(write(x)) == x`（`equal?`）ラウンドトリップを検証。

### Step 3: `tests/compiler/test_nanopass_pbt.scm`（Nanopass / LIR 意味保存差分 PBT）
- `build/compiler_passes.scm`, `src/vm/lir_interpreter.scm`, `lib/core/random.scm`, `lib/core/random_gen.scm`, `lib/core/property.scm`, `lib/core/shrink.scm`, `lib/core/property_ext.scm` を結合して実行する。
- スコープ整合ランダム Scheme AST 生成器（算術, `if`, ネスト `let`/`let*`, シャドウイング, `case`, 有界名前付き `let`, `letrec`, クロージャ）を構築し、`eval-core-anf` vs LIR VM vs AOT の 3 系統差分検証を `test-property/shrink` 付きで実装。

### Step 4: `tests/concurrency/test_synapse_state_pbt.scm`（Synapse 並行ランタイム状態遷移 PBT）
- `src/runtime/concurrency/{queue,channel,scheduler}.scm`（および必要時 [`tests/concurrency/concurrency_harness.scm`](../../tests/concurrency/concurrency_harness.scm)）を対象に、タスクローカル `current-random-source` 隔離下で操作列（`enqueue`/`dequeue`, `chan-send`/`chan-recv`, spawn/yield）をランダム生成して参照モデルと突き合わせ、FIFO・線形化可能性・デッドロック不在を検証。失敗時は `shrink-ddmin-list` で操作列を最小化。

### Step 5: Makefile / CI 編入 & ガイド更新
- `test_numeric_tower_pbt`, `test_reader_printer_pbt`, `test_nanopass_pbt`, `test_synapse_state_pbt`, `test_pbt_smoke`, `fuzz_pbt_deep` ターゲットを追加し、`test_pbt_smoke` を [`mk/test_suites.mk`](../../mk/test_suites.mk) の `TEST_PARALLEL_TARGETS` へ編入、全 4 ファイルを `mk/test_compiler.mk` の `lint_sexpr` 対象および [`Makefile`](../../Makefile) の `.PHONY` へ追加する。
- [`docs/guide_testing.md`](../guide_testing.md) に 2 段階実行モデルと再現コマンドを追記する。

---

## 6. 完了条件 / Success Criteria (DoD)

- [ ] 数値タワー・Reader/Printer・Nanopass/LIR・Synapse の 4 領域 PBT スイートが固定シードで決定論的に 100% PASS すること
- [ ] 通常 PR モード（`make test_pbt_smoke`）が `TEST_PARALLEL_TARGETS` に編入され、追加実行時間が `< 3s` に収まること
- [ ] `PROTEUS_PBT_DEEP=1 make fuzz_pbt_deep` が高試行数・探索シードバナー付きで正常実行でき、出力シード（`PROTEUS_PBT_SEED=<seed>`）で再現できること
- [ ] 検出された既存バグがある場合は最小化反例・シード付きの個別 Bug Issue として起票・トレーサビリティ連携されていること
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `bash .githooks/pre-commit`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `make test_verify_regression` がすべて PASS すること
