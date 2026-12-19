---
ID: 1175
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-19
---

# [FEAT/ENH] SRFI 194 乱数データジェネレータ（Random Data Generators）の実装 (ID: 1175)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 194（Random data generators）** の公式全 **32 シンボル** を完全実装した。
すでに実装済みの SRFI 27（[`lib/core/random.scm`](../../../../lib/core/random.scm): 128-bit Xorshift128・棄却サンプリング多倍長整数・53-bit 実数・Linux `sys-getrandom`）および SRFI 158（[`lib/core/generator.scm`](../../../../lib/core/generator.scm) のジェネレータ規約）を基盤とし、[Issue #1178](../../1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)（SRFI 252 完全準拠化）の公式依存層として機能させた。

### 実装対象（全 32 エクスポート）
1. **乱数ソース管理（3）**: `current-random-source`, `with-random-source`, `make-random-source-generator`
2. **一様分布（17）**: `make-random-integer-generator`, `make-random-u1-generator`, `make-random-u8-generator`, `make-random-s8-generator`, `make-random-u16-generator`, `make-random-s16-generator`, `make-random-u32-generator`, `make-random-s32-generator`, `make-random-u64-generator`, `make-random-s64-generator`, `clamp-real-number`, `make-random-real-generator`, `make-random-rectangular-generator`, `make-random-polar-generator`, `make-random-boolean-generator`, `make-random-char-generator`, `make-random-string-generator`
3. **非一様分布（8）**: `make-bernoulli-generator`, `make-binomial-generator`, `make-categorical-generator`, `make-normal-generator`, `make-exponential-generator`, `make-geometric-generator`, `make-poisson-generator`, `make-zipf-generator`
4. **幾何・空間分布（3）**: `make-sphere-generator`, `make-ellipsoid-generator`, `make-ball-generator`
5. **ジェネレータ操作（1）**: `gsampling`

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 194）
  - [SRFI 194 公式仕様](https://srfi.schemers.org/srfi-194/srfi-194.html)
  - [Issue #1119: SRFI 19 (UTC 日時)・SRFI 27 (乱数基盤) 実装](1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)
  - [Issue #1178: SRFI 252 公式全 31 エクスポート完全準拠化・SRFI 194 連携](../../1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)（後続依存）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成ファイル
- [x] [`lib/core/random_gen.scm`](../../../../lib/core/random_gen.scm)（新規: SRFI 194 コア実装・全 32 手続き/パラメータ）
- [x] [`lib/srfi/194.sld`](../../../../lib/srfi/194.sld)（新規: R7RS `(srfi 194)` ライブラリ定義・全 32 エクスポート・`Traceability:` ヘッダ）
- [x] [`tests/srfi/test_srfi_194.scm`](../../../../tests/srfi/test_srfi_194.scm)（新規: SRFI 64 ベースの決定論的 SRFI 194 総合テストスイート・77 テスト）
- [x] [`tests/srfi/test_srfi_194_import.scm`](../../../../tests/srfi/test_srfi_194_import.scm)（新規: 5 インタプリタモード + AOT ELF の `(import (srfi 194))` 検証テスト）

### 既存更新ファイル
- [x] [`lib/core/random.scm`](../../../../lib/core/random.scm)（参照のみ・既存無変更）
- [x] [`lib/core/posix.scm`](../../../../lib/core/posix.scm)（`(features)` への `srfi-194` 追加・`aarch64`/`x86-64` 両分岐）
- [x] [`src/core/helpers.scm`](../../../../src/core/helpers.scm)（`proteus-supported-feature?` への `srfi-194` 追加）
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)（`(%eval-register-library! '(srfi 194) %build-srfi-194-bindings)` 追加、`current-random-source` は `parameterize` 互換のためパラメータオブジェクトを直接登録）
- [x] [`Makefile`](../../../../Makefile)（`.PHONY` への `test_srfi_194` 登録）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk)（`PROTEUS_LARGE_LIBS` への `lib/core/random_gen.scm` 追加）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` への `lib/core/random_gen.scm` 追加）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象への `lib/srfi/194.sld`, `tests/srfi/test_srfi_194.scm`, `tests/srfi/test_srfi_194_import.scm` 追加）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_srfi_194` ターゲット新設: `PROTEUS_STD_LIBS` 結合 AOT テスト + 5 インタプリタモード + AOT ELF）
- [x] [`mk/test_suites.mk`](../../../../mk/test_suites.mk)（`TEST_PARALLEL_TARGETS` への `test_srfi_194` 編入）
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md)（SRFI 194 ステータスを `×` → `◎` へ更新・公式仕様 URL 整備）

---

## 4. セキュリティ・堅牢性要件 / Security & Robustness Considerations

1. **入力領域の Fail-Closed 検証（CWE-20 / CWE-369）**:
   - `make-random-integer-generator` / `make-random-real-generator` / `make-random-rectangular-generator` / `make-random-polar-generator`: `lo < hi`（実数・複素数・角度）および型・有限性・正確性を厳格検証。
   - `make-bernoulli-generator` / `make-binomial-generator`: `0 <= p <= 1`、`n` は非負正確整数。
   - `make-geometric-generator`: `0 < p <= 1`。
   - `make-exponential-generator`: `mean > 0`。
   - `make-poisson-generator`: `L > 0`。
   - `make-zipf-generator`: `N` は `>= 1` の正確整数、`s >= 0`、`q > -1`。
   - `make-random-char-generator` / `make-random-string-generator`: 非空文字列、`k > 0` の正確整数。
   - `make-categorical-generator`: 非負重みベクタかつ合計が正。
   - `make-ellipsoid-generator` / `make-ball-generator`: 正の半軸長ベクタまたは正の正確整数次元。
   - `make-sphere-generator`: 非負正確整数 `n`（$n$-球面は $\mathbb{R}^{n+1}$ の長さ `n + 1` ベクタ）。
2. **無限ループ・NaN/Inf 防止（CWE-835）**:
   - 指数・正規・幾何分布の `log` 呼び出し前に `u = 0.0` をガード（開区間 `(0.0, 1.0)` でサンプリング）。
   - 球面・楕円体・球体生成時のゼロノルムベクトルを棄却・再サンプリングしてゼロ除算を防止。
   - `gsampling` に 0 個のジェネレータが渡された場合、または全ジェネレータが枯渇した場合は確実に `(eof-object)` を返す。
   - Proteus の micro-flonum 表現（分解能 `10^-6`）に合わせて Zipf 分布の `near-one?` 閾値を `1.0e-5` とし、`s = 1.0` 近傍でのゼロ除算 `NaN` を防止。
3. **決定論的再現性とタスクローカル分離（CWE-330）**:
   - `current-random-source` は R7RS `make-parameter`（[`lib/core/parameter.scm`](../../../../lib/core/parameter.scm) のタスクローカルパラメータ環境により SRFI 18 グリーンスレッド下で分離）で定義し、初期値を SRFI 27 の `default-random-source` とする。
   - 各ジェネレータ生成時に `(current-random-source)` をキャプチャし、生成後の外側パラメータ変更の影響を受けない SRFI 194 仕様契約を守る。

---

## 5. 実装内容 / Implementation Details

Branch: `feat/1175-implement-srfi-194-random-data-generators`

- **自己完結ヘルパ**: `abs` は [`lib/core/math.scm`](../../../../lib/core/math.scm) の方針により `src/core/helpers.scm` 側のみ定義のため、[`lib/core/random_gen.scm`](../../../../lib/core/random_gen.scm) 内に `%srfi194-abs` を定義（AOT/VM/JIT/ライブラリ分離全経路で動作）。テスト側も `srfi194-test-abs` を使用。
- **§1. Current Random Source（3）**: `current-random-source`（`random-source?` コンバータ付き `make-parameter`）、`with-random-source`、`make-random-source-generator`。
- **§2. Uniform Distributions（17）**: `make-random-integer-generator`, `make-random-u1/u8/s8/u16/s16/u32/s32/u64/s64-generator`（`u64`/`s64` bignum 境界対応）、`clamp-real-number`, `make-random-real-generator`（オーバーフロー安全な閉区間 `[lo, hi]` 補間）、`make-random-rectangular-generator`, `make-random-polar-generator`（2/3/4/5 引数 `case-lambda`、面積一様半径）、`make-random-boolean-generator`, `make-random-char-generator`, `make-random-string-generator`（長さ `[0, k)`）。
- **§3. Nonuniform Distributions（8）**:
  - `make-bernoulli-generator`: `1`（確率 $p$） / `0`（確率 $1 - p$）。
  - `make-binomial-generator`: `p > 0.5` 対称折り返し、`np < 10` は Devroye First Waiting Time、`np >= 10` は Hörmann (1993) BTRS 棄却法。
  - `make-categorical-generator`: 累積和ベクタ + 二分探索 $O(\log K)$。
  - `make-normal-generator`: Marsaglia polar 法（2 個目の値を可変ペアセルにキャッシュ、`deviation = 0` 対応）。
  - `make-exponential-generator`: `(- 0.0 (* mean (log u)))`（`u` in `(0.0, 1.0)`）。
  - `make-geometric-generator`: SRFI 194 確定仕様の支持集合 `{1, 2, ...}`（平均 $1/p$、`p = 1` は `1`）。
  - `make-poisson-generator`: `L < 10` は Knuth 積法、`L >= 10` は Hörmann (1993) PTRS 棄却法。
  - `make-zipf-generator`: Hörmann-Derflinger (1996) ZRI 棄却逆変換法（`N >= 1`, `s >= 0`, `q > -1`、`near-one?` 閾値 `1.0e-5`）。
- **§4. Geometric / Spatial Distributions（3）**: `make-sphere-generator`（Muller 法、`n = 0` 対応）、`make-ellipsoid-generator`（重み付き棄却法）、`make-ball-generator`（正の正確整数次元または半軸長ベクタ）。
- **§5. Generator Operations（1）**: `gsampling`（可変プールベクタ、枯渇時 swap-remove、空プールで `(eof-object)`）。
- **AOT 結合方式**: `mk/test_runtime.mk` の `test_srfi_194` は `(!allow-extern #t)` における `make-parameter`（`test-runner-current` / `current-random-source`）の直接 `proteus_fn_*` 参照回避のため、`test_srfi_180` / `test_srfi_252` と同一の `PROTEUS_STD_LIBS` 結合パターンを採用（5 インタプリタモード + AOT ELF `--target=elf` の全 6 経路は変更なし）。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] SRFI 194 公式全 32 シンボルが [`lib/core/random_gen.scm`](../../../../lib/core/random_gen.scm) および [`lib/srfi/194.sld`](../../../../lib/srfi/194.sld) に実装・エクスポートされていること
- [x] [`tests/srfi/test_srfi_194_import.scm`](../../../../tests/srfi/test_srfi_194_import.scm) が `./bin/proteus`, `./bin/proteus --no-jit`, `./bin/proteus --mode=eval`, `./bin/proteus-cng`, `./bin/proteus-vm`, および `./build/proteus-modular --target=elf` の全 6 経路で `PASS` すること
- [x] `make test_srfi_194`（SRFI 64 総合テスト: 決定論再現性・全 32 API 値域/型・統計妥当性・`gsampling` 枯渇・Fail-Closed 検証）が [`mk/test_suites.mk`](../../../../mk/test_suites.mk) の `TEST_PARALLEL_TARGETS` に編入され、100% PASS すること
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) の SRFI 194 ステータスが `◎` に更新され、`(features)` / `cond-expand` に `srfi-194` が公開されていること
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `bash .githooks/pre-commit`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `make test_verify_regression` がすべて 100% PASS すること

---

## 7. 検証結果 / Verification Results

| 検証項目 | コマンド | 結果 |
| :--- | :--- | :--- |
| Zero-Gauche 検証 | `make verify_zero_gauche` | PASS |
| S 式括弧整合リント | `make lint_sexpr` | PASS（506 ファイル） |
| リンタ単体テスト | `make test_lint_sexpr` | PASS（27/27） |
| R7RS トレーサビリティ | `make test_r7rs_traceability` | PASS（166 `.sld` + 64 `lib/core/*.scm`） |
| 3 段階ブートストラップ不動点 | `./bootstrap.sh` | PASS（Stage 0a/0b/0c 49/49、14 モジュール + stdlib + ELF 完全一致、`stage2-modular == stage3-modular` SHA-256: `933a673c11cedbc13f692ec639e524a27ee3ba8d2dc5efd36ef922da6b400912`、`proteus_stdlib.s`: `ad4f4869e26622b7129bea667773418fcfb863420dec5671cbb38b289f1b1c2b`、`proteus_stdlib.o`: `b11806bb59ca7459849147da8d50d139da71112ac0517ea16bb3925ea7f638e3`、Smoke `42`） |
| バイナリ再ビルド | `make -j4 jit cng vm` | PASS（`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm`） |
| SRFI 194 総合・6 経路検証 | `make test_srfi_194` | PASS（AOT stdlib **77/77** + 5 インタプリタモード + AOT ELF `--target=elf`） |
| SRFI 19/27 & M1 回帰 | `make test_srfi_19_27_m1` | PASS（4 モード + AOT ELF + M1 HTTP/1.1 Keep-Alive E2E） |
| SRFI 252 回帰 | `make test_srfi_252` | PASS（AOT stdlib + 5 インタプリタモード + AOT ELF） |
| Scheme コード生成不変性 | `make check_scheme_no_diff` | PASS（0 diff lines across 2 suites, baseline=`609d0f5`） |
| 高速回帰テスト群 | `make test_fast` | PASS |
| 統計回帰検証スイート | `make test_verify_regression` | PASS（73/73 assertions, 0 failed） |
| Pre-commit フック | `bash .githooks/pre-commit` | PASS（コミット直前に最終確認） |
