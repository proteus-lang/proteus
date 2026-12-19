---
ID: 1175
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] SRFI 194 乱数データジェネレータ（Random Data Generators）の実装 (ID: 1175)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 194（Random data generators）** の公式全 **32 シンボル** を完全実装する。
すでに実装済みの SRFI 27（[`lib/core/random.scm`](../../lib/core/random.scm): 128-bit Xorshift128・棄却サンプリング多倍長整数・53-bit 実数・Linux `sys-getrandom`）および SRFI 158（[`lib/core/generator.scm`](../../lib/core/generator.scm) のジェネレータ規約）を基盤とし、[Issue #1178](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)（SRFI 252 完全準拠化）の公式依存層として機能させる。

### 実装対象（全 32 エクスポート）
1. **乱数ソース管理（3）**: `current-random-source`, `with-random-source`, `make-random-source-generator`
2. **一様分布（17）**: `make-random-integer-generator`, `make-random-u1-generator`, `make-random-u8-generator`, `make-random-s8-generator`, `make-random-u16-generator`, `make-random-s16-generator`, `make-random-u32-generator`, `make-random-s32-generator`, `make-random-u64-generator`, `make-random-s64-generator`, `clamp-real-number`, `make-random-real-generator`, `make-random-rectangular-generator`, `make-random-polar-generator`, `make-random-boolean-generator`, `make-random-char-generator`, `make-random-string-generator`
3. **非一様分布（8）**: `make-bernoulli-generator`, `make-binomial-generator`, `make-categorical-generator`, `make-normal-generator`, `make-exponential-generator`, `make-geometric-generator`, `make-poisson-generator`, `make-zipf-generator`
4. **幾何・空間分布（3）**: `make-sphere-generator`, `make-ellipsoid-generator`, `make-ball-generator`
5. **ジェネレータ操作（1）**: `gsampling`

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 194）
  - [SRFI 194 公式仕様](https://srfi.schemers.org/srfi-194/srfi-194.html)
  - [Issue #1119: SRFI 19 (UTC 日時)・SRFI 27 (乱数基盤) 実装](closed/1000-1499/1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)
  - [Issue #1178: SRFI 252 公式全 31 エクスポート完全準拠化・SRFI 194 連携](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)（後続依存）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成ファイル
- [ ] `lib/core/random_gen.scm`（新規: SRFI 194 コア実装・全 32 手続き/パラメータ）
- [ ] `lib/srfi/194.sld`（新規: R7RS `(srfi 194)` ライブラリ定義・全 32 エクスポート・`Traceability:` ヘッダ）
- [ ] `tests/srfi/test_srfi_194.scm`（新規: SRFI 64 ベースの決定論的 SRFI 194 総合テストスイート）
- [ ] `tests/srfi/test_srfi_194_import.scm`（新規: 5 インタプリタモード + AOT ELF の `(import (srfi 194))` 検証テスト）

### 既存更新ファイル
- [ ] [`lib/core/random.scm`](../../lib/core/random.scm)（参照・必要時のみ補助整合）
- [ ] [`lib/core/posix.scm`](../../lib/core/posix.scm)（`(features)` への `srfi-194` 追加）
- [ ] [`src/core/helpers.scm`](../../src/core/helpers.scm)（`proteus-supported-feature?` への `srfi-194` 追加）
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)（`(%eval-register-library! '(srfi 194) %build-srfi-194-bindings)` 追加）
- [ ] [`Makefile`](../../Makefile)（テストターゲット登録）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)（`PROTEUS_LARGE_LIBS` への `lib/core/random_gen.scm` 追加）
- [ ] [`mk/build.mk`](../../mk/build.mk)（`build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` への `lib/core/random_gen.scm` 追加）
- [ ] [`mk/test_compiler.mk`](../../mk/test_compiler.mk)（`lint_sexpr` 対象への `lib/srfi/194.sld`, `tests/srfi/test_srfi_194.scm`, `tests/srfi/test_srfi_194_import.scm` 追加）
- [ ] [`mk/test_runtime.mk`](../../mk/test_runtime.mk)（`test_srfi_194` ターゲット新設: AOT stdlib + 5 インタプリタモード + AOT ELF）
- [ ] [`mk/test_suites.mk`](../../mk/test_suites.mk)（`TEST_PARALLEL_TARGETS` への `test_srfi_194` 編入）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（SRFI 194 ステータスを `×` → `◎` へ更新・原典リンク整備）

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
   - 指数・正規・幾何分布の `log` 呼び出し前に `u = 0.0` をガード（`(0, 1]` でサンプリング）。
   - 球面・楕円体・球体生成時のゼロノルムベクトルを棄却・再サンプリングしてゼロ除算を防止。
   - `gsampling` に 0 個のジェネレータが渡された場合、または全ジェネレータが枯渇した場合は確実に `(eof-object)` を返す。
3. **決定論的再現性とタスクローカル分離（CWE-330）**:
   - `current-random-source` は R7RS `make-parameter`（[`lib/core/parameter.scm`](../../lib/core/parameter.scm) のタスクローカルパラメータ環境により SRFI 18 グリーンスレッド下で分離）で定義し、初期値を SRFI 27 の `default-random-source` とする。
   - 各ジェネレータ生成時に `(current-random-source)` をキャプチャし、生成後の外側パラメータ変更の影響を受けない SRFI 194 仕様契約を守る。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1175-implement-srfi-194-random-data-generators`

### Step 1: `lib/core/random_gen.scm` の実装
- `test_r7rs_traceability` 準拠のセクション見出し（`;; §1..§5`）を付与し、`make lint_sexpr` 規約（2 引数 `+`/`*`、`car`/`cdr` の第一級使用回避、`case-lambda` 制約）を厳守する。
- **§1. Current Random Source（3）**:
  - `current-random-source`: `(make-parameter default-random-source ...)`（`random-source?` 検証コンバータ付き）。
  - `(with-random-source random-source thunk)`: `parameterize` で一時束縛して `thunk` を実行。
  - `(make-random-source-generator i)`: `j = 0, 1, 2, ...` で `random-source-pseudo-randomize!` した新規 `make-random-source` を返すジェネレータ。
- **§2. Uniform Distributions（17）**:
  - `random-source-make-integers`（多倍長整数対応: `u64`/`s64` 含む）と `random-source-make-reals` を内部利用。
  - `make-random-integer-generator`, `make-random-u1/u8/s8/u16/s16/u32/s32/u64/s64-generator`。
  - `clamp-real-number`: `[lower-bound, upper-bound]` 閉区間へのクランプ。
  - `make-random-real-generator`: オーバーフロー安全な補間による閉区間 `[lo, hi]` 一様実数。
  - `make-random-rectangular-generator`: 実部・虚部を独立に一様サンプリング。
  - `make-random-polar-generator`: 2/3/4/5 引数 `case-lambda`、面積一様半径 $r = \sqrt{u (r_{\max}^2 - r_{\min}^2) + r_{\min}^2}$ と角度・原点オフセット合成。
  - `make-random-boolean-generator`, `make-random-char-generator`, `make-random-string-generator`（長さ `[0, k)`）。
- **§3. Nonuniform Distributions（8）**:
  - `make-bernoulli-generator`: `1`（確率 $p$） / `0`（確率 $1 - p$）。
  - `make-binomial-generator`: `p > 0.5` 対称折り返し＋小 `n` は直接 Bernoulli 和、大 `n` は棄却/逆変換サンプリング。
  - `make-categorical-generator`: 累積和ベクタ + 二分探索 $O(\log K)$。
  - `make-normal-generator`: Marsaglia polar 法（2 個目の値を可変ペアセルにキャッシュ）。
  - `make-exponential-generator`: `(- (* mean (log u)))`（`u` in `(0, 1]`）。
  - `make-geometric-generator`: `p = 1` は `0`、`0 < p < 1` は `(exact (floor (/ (log u) (log (- 1.0 p)))))`。
  - `make-poisson-generator`: `L < 30` は Knuth 積法、`L >= 30` は Atkinson PTRS 棄却法。
  - `make-zipf-generator`: Hörmann-Derflinger ZRI 棄却逆変換法（`N >= 1`, `s >= 0`［`s = 1` 含む］, `q > -1` 対応）。
- **§4. Geometric / Spatial Distributions（3）**:
  - `make-sphere-generator`: Muller 法（$\mathbb{R}^{n+1}$ 標準正規ベクトルの単位正規化）。
  - `make-ellipsoid-generator`: 単位球面上の点に対する重み付き棄却法で楕円体表面を一様抽出。
  - `make-ball-generator`: 正の正確整数次元または半軸長ベクタを受け付け、単位球面点を $U^{1/d}$ および半軸長でスケール。
- **§5. Generator Operations（1）**:
  - `gsampling`: アクティブプールベクタを保持し、等確率で選択。`eof-object?` を返した子ジェネレータは swap-remove で除去し、プールが空になったら `(eof-object)` を返す。

### Step 2: `lib/srfi/194.sld` の新設
- `Traceability: docs/ref_r7rs_compliance.md` ヘッダ付きで `(define-library (srfi 194) ...)` を定義。
- 全 32 シンボルを `export` し、`(scheme base)`, `(scheme case-lambda)`, `(scheme complex)`, `(scheme inexact)`, `(srfi 27)` を `import` して `"../core/random_gen.scm"` を `include` する。

### Step 3: ビルド・全実行モード・feature 登録
- [`mk/sources.mk`](../../mk/sources.mk) の `PROTEUS_LARGE_LIBS`、[`mk/build.mk`](../../mk/build.mk) の `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` に `lib/core/random_gen.scm` を追加。
- [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm) に `(%build-srfi-194-bindings)` を追加し、`(%eval-register-library! '(srfi 194) %build-srfi-194-bindings)` を登録（`current-random-source` は `parameterize` 互換性のためパラメータオブジェクトをそのまま渡す）。
- [`lib/core/posix.scm`](../../lib/core/posix.scm) および [`src/core/helpers.scm`](../../src/core/helpers.scm) に `srfi-194` を追加。

### Step 4: テストスイート作成・CI 編入・ドキュメント更新
- `tests/srfi/test_srfi_194.scm`: SRFI 64 ベース、決定論的 `random-source-pseudo-randomize!` シード固定下で以下を検証:
  - 再現性（同一シードで同一列）、`with-random-source` / `parameterize` 隔離、`make-random-source-generator` 独立性。
  - 全 32 API の型・値域不変条件（`u64`/`s64` の bignum 境界含む）。
  - 非一様・幾何分布（normal, exponential, geometric, poisson, binomial, bernoulli, categorical, zipf, sphere, ellipsoid, ball）の平均・分散・ノルム妥当性。
  - 有限ジェネレータ混在時の `gsampling` 枯渇動作（全要素消費後に `eof-object?`）。
  - 不正引数に対する Fail-Closed 例外検証。
- `tests/srfi/test_srfi_194_import.scm`: `(import (scheme base) (scheme write) (srfi 27) (srfi 194) (prefix (srfi 194) r194:))` による 5 インタプリタモード + AOT ELF（`--target=elf`）ポータブル検証テスト。
- [`Makefile`](../../Makefile), [`mk/test_runtime.mk`](../../mk/test_runtime.mk), [`mk/test_compiler.mk`](../../mk/test_compiler.mk), [`mk/test_suites.mk`](../../mk/test_suites.mk) を更新（`test_srfi_144` / `159` / `160` / `252` と同一パターン）。
- [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 194 を `×` → `◎` へ更新。

---

## 6. 完了条件 / Success Criteria (DoD)

- [ ] SRFI 194 公式全 32 シンボルが `lib/core/random_gen.scm` および `lib/srfi/194.sld` に実装・エクスポートされていること
- [ ] `tests/srfi/test_srfi_194_import.scm` が `./bin/proteus`, `./bin/proteus --no-jit`, `./bin/proteus --mode=eval`, `./bin/proteus-cng`, `./bin/proteus-vm`, および `./build/proteus-modular --target=elf` の全 6 経路で `PASS` すること
- [ ] `make test_srfi_194`（SRFI 64 総合テスト: 決定論再現性・全 32 API 値域/型・統計妥当性・`gsampling` 枯渇・Fail-Closed 検証）が [`mk/test_suites.mk`](../../mk/test_suites.mk) の `TEST_PARALLEL_TARGETS` に編入され、100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 194 ステータスが `◎` に更新され、`(features)` / `cond-expand` に `srfi-194` が公開されていること
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `bash .githooks/pre-commit`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `make test_verify_regression` がすべて 100% PASS すること
