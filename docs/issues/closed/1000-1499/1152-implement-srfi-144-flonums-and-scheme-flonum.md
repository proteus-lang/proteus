---
ID: 1152
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] SRFI 144 / (scheme flonum) 浮動小数点数専用演算ライブラリの実装 (ID: 1152)

## 1. 概要 / Summary

R7RS-large Tangerine Edition 必須ライブラリである **SRFI 144 / `(scheme flonum)`** を実装し、公式仕様が定める **全 123 識別子**（数学定数 39 個＋実装定数 6 個＋手続き 78 個）を完全提供する。
*(注: SRFI 144 正典仕様における融合積和演算名は `fl+*` であり `flfma` ではない。また `flstep` は最終版 SRFI 144 のエクスポートには含まれない。)*

### 既存コードベースにおける重要設計制約と解決方針
1. **`<flonum>` 内部表現の不変維持**:
   - Proteus の `<flonum>` は `#(proteus-flonum-tag micros-or-sym)`（`micros-or-sym` は $10^6$ 倍スケーリング済みの Fixnum/Bignum（分解能 `0.000001`）、または `'pos-inf` / `'neg-inf` / `'nan` / `'neg-zero`）として [`lib/core/math.scm`](../../../../lib/core/math.scm) および [`lib/core/predicates.scm`](../../../../lib/core/predicates.scm) に実装済みである。
   - 既存の `test_numeric_tower` および `make check_scheme_no_diff` のゼロ差分不変性を壊さないため、`<flonum>` タグ構造・既存リーダー/プリンタは変更せず、SRFI 144 の全演算・特殊関数は純粋 Scheme の $10^{12}$ 倍内部高精度スケーリング演算（必要時は任意長 Bignum）を経て $10^6$ マイクロ単位へ丸める形で実装する。
2. **`make-flonum` シンボル衝突の解決（AOT / 動的環境両立）**:
   - [`lib/core/math.scm`](../../../../lib/core/math.scm)（544 行目）および [`lib/scheme/base.sld`](../../../../lib/scheme/base.sld)（119 行目）に既に Proteus 独自の `(make-flonum int-part micro-frac)` が定義されており、[`tests/runtime/test_numeric_tower.scm`](../../../../tests/runtime/test_numeric_tower.scm) 等から参照されている。一方 SRFI 144 は `(make-flonum x n)` = $x \cdot 2^n$ を規定する。
   - `proteus_jit_combined.scm` / `proteus_vm_combined.scm` 連結ビルドでのトップレベル重複定義と既存テスト破壊を防ぐため、[`lib/core/flonum.scm`](../../../../lib/core/flonum.scm) 内部では `srfi144-make-flonum` として定義し、[`lib/srfi/144.sld`](../../../../lib/srfi/144.sld) と [`lib/scheme/flonum.sld`](../../../../lib/scheme/flonum.sld) では `make-flonum`（`(srfi 144)` で `(rename srfi144-make-flonum make-flonum)`、`(scheme flonum)` で `(import (srfi 144))` 再エクスポート）、動的ライブラリ登録 [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) では `(cons 'make-flonum (lambda (x n) (srfi144-make-flonum x n)))` としてエクスポートする。
3. **準拠台帳の最新化**:
   - [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) Section 2.2 Tangerine Edition の旧記載（`SRFI 144 | × | 浮動小数点型非対応のため未実装`）を **`◎`** へ更新する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition / SRFI 144）
  - [SRFI 144 公式仕様](https://srfi.schemers.org/srfi-144/srfi-144.html)
- 関連 Issue:
  - [Issue #712 (R7RS §6.2 不正確実数 `<flonum>` と IEEE 述語)](../0500-0999/712-implement-r7rs-inexact-flonums-exactness-conversions-and-ieee-predicates.md)
  - [Issue #713 (`(scheme inexact)` 超越関数数学ライブラリ)](../0500-0999/713-implement-r7rs-scheme-inexact-transcendental-math-library.md)
  - [Issue #832 (純粋 Scheme 多倍長整数・IEEE 754 変換基盤)](../0500-0999/832-implement-pure-scheme-bignum-and-ieee-754-conversion-libraries.md)
  - [Issue #858 (SRFI 143 / `(scheme fixnum)` Fixnum 専用演算)](../0500-0999/858-implement-srfi-143-fixnums-and-scheme-fixnum.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成
- [x] [`lib/core/flonum.scm`](../../../../lib/core/flonum.scm)（SRFI 144 全 123 識別子の純粋 Scheme 実装。`verify_r7rs_traceability` 監査用の `;; §6.2.6` セクションコメント必須）
- [x] [`lib/srfi/144.sld`](../../../../lib/srfi/144.sld)（`;;; Traceability: docs/ref_r7rs_compliance.md` ヘッダ、`(rename srfi144-make-flonum make-flonum)`・`(rename srfi144-flonum? flonum?)` を含む 123 エクスポート）
- [x] [`lib/scheme/flonum.sld`](../../../../lib/scheme/flonum.sld)（`;;; Traceability: docs/ref_r7rs_compliance.md` ヘッダ、`(import (srfi 144))` による同一 123 エクスポート）
- [x] [`tests/srfi/test_srfi_144.scm`](../../../../tests/srfi/test_srfi_144.scm)（SRFI 64 ベース網羅テスト：定数・全手続き・境界値・`-0.0` / `±inf.0` / `+nan.0`・CWE-20/369/400・Gauche 参考値検証）
- [x] [`tests/srfi/test_srfi_144_import.scm`](../../../../tests/srfi/test_srfi_144_import.scm)（AOT・`bin/proteus`・`--no-jit`・`--mode=eval`・`bin/proteus-vm`・`bin/proteus-cng` 全モードにおける `(import (srfi 144))` / `(import (scheme flonum))` および `make-flonum` 名前解決検証）

### 更新対象
- [x] [`mk/sources.mk`](../../../../mk/sources.mk)（`PROTEUS_LARGE_LIBS` へ `lib/core/flonum.scm` を追加）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` の依存へ `lib/core/flonum.scm` を追加）
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)（`%build-scheme-flonum-bindings` を追加し、`'(scheme flonum)` および `'(srfi 144)` を全 123 バインディングで登録）
- [x] [`src/frontends/scheme/090_rtyper.scm`](../../../../src/frontends/scheme/090_rtyper.scm) / [`src/core/module_header.scm`](../../../../src/core/module_header.scm) / [`tests/passes/test_rtyper.scm`](../../../../tests/passes/test_rtyper.scm)（IEEE-754 タグ11 向け `fl+`/`fl-`/`fl*`/`fl/` 無条件 unbox 変換を `*rtyper-unboxed-flonum-enabled*` フラグ（既定 `#f`）でゲート化し、Proteus `#(proteus-flonum-tag ...)` 表現との干渉を防止）
- [x] [`Makefile`](../../../../Makefile)（`.PHONY` へ `test_srfi_144` を追加）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_srfi_144` ターゲットを新設し、AOT stdlib + 5 インタプリタモード + AOT ELF 実行を構成）
- [x] [`mk/test_suites.mk`](../../../../mk/test_suites.mk)（`TEST_PARALLEL_TARGETS` へ `test_srfi_144` を追加）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象リストへ `lib/core/flonum.scm`・`lib/srfi/144.sld`・`lib/scheme/flonum.sld`・`tests/srfi/test_srfi_144.scm`・`tests/srfi/test_srfi_144_import.scm` を追加）
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition の SRFI 144 行を `◎` へ更新）

### 参照・再利用基盤（破壊的変更なし）
- [`lib/core/ieee754.scm`](../../../../lib/core/ieee754.scm), [`lib/core/math.scm`](../../../../lib/core/math.scm), [`lib/core/predicates.scm`](../../../../lib/core/predicates.scm), [`lib/core/bignum.scm`](../../../../lib/core/bignum.scm), [`lib/core/eval.scm`](../../../../lib/core/eval.scm)（実装中に明確な不足が判明しない限り既存表現・演算へ手を加えない）

---

## 4. セキュリティ・堅牢性要件 / Security & Robustness Requirements

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-20**（不適切な入力検証） | `fl+` 等への非 flonum（Fixnum・文字列・複素数等）混入、または `flexpt`/`fllog`/`flgamma` への不正型引き渡しによるサイレント破損 | `%fl-check` により `<flonum>` 型を厳格検査し、`fl*` 系専用演算は非 `<flonum>` で明示エラーを送出する（`(flonum x)` コンストラクタのみ R7RS `real?` 変換＋非実数で `+nan.0` 返却を許容）。 |
| **CWE-369**（ゼロ除算・特異点） | `fl/`・`flquotient`・`flremainder`・`flremquo` での `±0.0` 除算、および `fllog(0)`・`flatanh(±1)`・`flgamma(0, -n)` 極でのクラッシュ | IEEE 754 / SRFI 144 規則に従い、`+pos / +0.0 -> +inf.0`、`+pos / -0.0 -> -inf.0`、`0.0 / 0.0 -> +nan.0`、`fllog(±0.0) -> -inf.0`、Gamma の非正整数極・負偶数の Bessel $Y_n(x)$ で `+nan.0` / `±inf.0` を安全返却する。 |
| **CWE-400**（Bignum メモリ枯渇・無限ループ） | `srfi144-make-flonum` / `flexp` / `flexpt` / 巨大指数演算での数百万ビット Bignum 確保や Bessel/erf 級数の非収束ループ | `*fl-greatest-micros*` $= (2^{1024} - 2^{971}) \times 10^6$ を上限とし `%fl-clamp-micros` で超過時は `±inf.0` へ飽和させる。`srfi144-make-flonum` の指数 $n$ は $[-1200, 1200]$ にクランプする。級数展開・連分数・Hankel 漸近展開には固定反復上限（例: 最大 64 回＋絶対収束判定）を設定する。 |
| **CWE-674**（無制限再帰・スタック溢れ） | 大きな引数に対する `flfirst-bessel` / `flsecond-bessel` 次数再帰、多引数比較・`fl+`/`fl*`/`flmax`/`flmin` リスト走査によるスタック溢れ | 全ループ・多引数畳み込み・次数漸化式・Lanczos/級数計算をすべて $O(1)$ 空間の末尾再帰で記述する。 |
| **Self-Hosting Lint / 追跡性準拠** | `lib/core/flonum.scm` 等が Proteus サブセット（二項 `+`/`*`、一級 `car`/`cdr` 禁止）や R7RS 追跡性規約に違反する | 新規 5 `.scm`/`.sld` ファイルをすべて `make lint_sexpr` 対象へ追加し、`.scm` 先頭に `;; §6.2.6`、`.sld` 先頭に `;;; Traceability: docs/ref_r7rs_compliance.md` を記載して `make test_r7rs_traceability` を 100% PASS させる。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1152-implement-srfi-144-flonums-and-scheme-flonum`

### Phase 1: `lib/core/flonum.scm` 基盤定数 ＆ 内部高精度ヘルパ実装
1. **R7RS 追跡性ヘッダ・表現定数**:
   - ファイル先頭に `;; §6.2.6 SRFI 144 / (scheme flonum)` セクションコメントを明記する。
   - `*fl-greatest-micros*` $= (2^{1024} - 2^{971}) \times 10^6$ を定義し、全 `+`/`-`/`*` は `lint_sexpr` 準拠の二項演算とする。
2. **数学定数（39 個：IEEE 754 倍精度値を最寄りの $10^{-6}$ マイクロ整数へ丸め定義）**:
   - `fl-e` (`2718282`), `fl-1/e` (`367879`), `fl-e-2` (`7389056`), `fl-e-pi/4` (`2193280`)
   - `fl-log2-e` (`1442695`), `fl-log10-e` (`434294`), `fl-log-2` (`693147`), `fl-1/log-2` (`1442695`)
   - `fl-log-3` (`1098612`), `fl-log-pi` (`1144730`), `fl-log-10` (`2302585`), `fl-1/log-10` (`434294`)
   - `fl-pi` (`3141593`), `fl-1/pi` (`318310`), `fl-2pi` (`6283185`), `fl-pi/2` (`1570796`), `fl-pi/4` (`785398`)
   - `fl-pi-squared` (`9869604`), `fl-degree` (`17453` = $\pi/180$), `fl-2/pi` (`636620`), `fl-2/sqrt-pi` (`1128379`)
   - `fl-sqrt-2` (`1414214`), `fl-sqrt-3` (`1732051`), `fl-sqrt-5` (`2236068`), `fl-sqrt-10` (`3162278`)
   - `fl-1/sqrt-2` (`707107`), `fl-cbrt-2` (`1259921`), `fl-cbrt-3` (`1442250`), `fl-4thrt-2` (`1189207`)
   - `fl-phi` (`1618034`), `fl-log-phi` (`481212`), `fl-1/log-phi` (`2078087`)
   - `fl-euler` (`577216`), `fl-e-euler` (`1781072`)
   - `fl-sin-1` (`841471`), `fl-cos-1` (`540302`)
   - `fl-gamma-1/2` (`1772454`), `fl-gamma-1/3` (`2678939`), `fl-gamma-2/3` (`1354118`)
3. **実装定数（6 個）**:
   - `fl-greatest` (`*fl-greatest-micros*` で構築)
   - `fl-least` (`0.000001` = 1 micro、マイクロ表現における最小正有限値)
   - `fl-epsilon` (`0.000001` = 1 micro)
   - `fl-fast-fl+*` (`#f`)
   - `fl-integer-exponent-zero` (`-2147483648`)
   - `fl-integer-exponent-nan` (`-2147483648`)
4. **内部ヘルパ**:
   - `%fl-check`, `%fl-neg-zero?`, `%fl-kind`, `%fl-micros-val`, `%fl-make-signed-zero`, `%fl-clamp-micros`
   - $10^{12}$・$10^{18}$ 高精度整数スケール補助（`%fl-s12-mul`, `%fl-s12-div`, `%fl-s12-sqrt`, `%fl-from-s12`, `%fl-to-s12`）

### Phase 2: SRFI 144 全 78 手続きの実装
1. **コンストラクタ (4)**:
   - `flonum`（任意値を受理し、`real?` は `inexact` で `<flonum>` 化、複素数/非数値は `+nan.0`）
   - `fladjacent`（$x, y$ が同じ/NaN 処理、Finite 時は $x < y$ で `+1` micro、$x > y$ で `-1` micro、`±0.0` 境界と `±inf.0` 隣接遷移対応）
   - `flcopysign`（`|x|` に `y` の符号ビットを付与、`±0.0` / `±inf.0` / `NaN` 符号維持）
   - `srfi144-make-flonum`（$x \cdot 2^n$: 指数クランプ `[-1200, 1200]` 上で $n \ge 0$ は Bignum 左シフト、$n < 0$ は Bignum 右除算丸め＋符号付きゼロ保持。`.sld` と `interpreter_large_libs.scm` で `make-flonum` にリネーム公開）
2. **アクセサ (5)**:
   - `flinteger-fraction`（2 値 `(values int-fl frac-fl)`、`truncate` による符号一致＋`±0.0` / `±inf.0` 準拠）
   - `flexponent`（$|x| = f \cdot 2^e$ の $e$ を flonum で返却。`0.0 -> -inf.0`, `±inf.0 -> +inf.0`, `NaN -> +nan.0`）
   - `flinteger-exponent`（同様の $e$ を正確整数で返却。`0.0 -> fl-integer-exponent-zero`, `±inf.0 -> +inf.0` ではなく最大有限指数 `1024` / または SRFI 144 仕様準拠の正確整数、ここでは `flexponent` と整合する Bignum/Fixnum 指数＋`fl-integer-exponent-zero` / `fl-integer-exponent-nan`）
   - `flnormalized-fraction-exponent`（2 値 `(values frac-fl exp-int)` ここで $|frac| \in [0.5, 1.0)$ かつ $x = frac \cdot 2^{exp}$、`±0.0` は `(values x 0)`、`±inf.0` は `(values x 0)`、`NaN` は `(values +nan.0 fl-integer-exponent-nan)`）
   - `flsign-bit`（負符号・`-0.0`・`-inf.0` に対し `1`、それ以外は `0`）
3. **述語 (18)**:
   - `flonum?`, `fl=?`, `fl<?`, `fl>?`, `fl<=?`, `fl>=?`（`2` 引数以上任意可変長、`NaN` 含む比較は常に `#f`）
   - `flunordered?`（いずれかが `flnan?` なら `#t`）
   - `flinteger?`（有限かつ `micros mod 1000000 == 0`）, `flzero?`, `flpositive?`, `flnegative?`（`-0.0` は `#f`）, `flodd?`, `fleven?`（`flinteger?` かつ奇偶）, `flfinite?`, `flinfinite?`, `flnan?`, `flnormalized?`（`flfinite?` かつ非ゼロで $|x| \ge \text{fl-least}$ 等正規判定）, `fldenormalized?`（`micros` が非正規域 `#f` / `±0.0` や `±inf.0` は `#f`）
4. **基本算術・丸め (17)**:
   - `flmax`, `flmin`（0 引数時は各 `-inf.0` / `+inf.0`、任意個引数のいずれかが `NaN` の場合は必ず `+nan.0`、`-0.0` と `+0.0` の符号規則遵守）
   - `fl+`, `fl*`（0 引数時は各 `0.0` / `1.0`、多引数可変長）
   - `fl+*`（$(x \cdot y) + z$ を単一丸め Bignum `(x*y + z*10^6) / 10^6` で厳密計算、$\infty \cdot 0$ や $\infty - \infty \to \text{NaN}$ 対応）
   - `fl-`（1 引数単項負符号 `-0.0 <-> 0.0`、多引数左畳み込み）
   - `fl/`（1 引数逆数、多引数左畳み込み、IEEE 754 `±0.0` 除算符号）
   - `flabs`, `flabsdiff` (`flabs (fl- x y)`), `flposdiff` (`(max (- x y) 0)`、IEEE 比較), `flsgn` (`+1.0` / `-1.0` / `flcopysign 1.0 x` 境界含む), `flnumerator`, `fldenominator`, `flfloor`, `flceiling`, `flround`, `fltruncate`（符号付きゼロおよび `(-0.5, 0.0)` の切り上げ/丸め `-0.0` 保持）
5. **指数・対数・冪乗 (13)**:
   - `flexp`, `flexp2`, `flexp-1`（微小域 $|x| < 10^{-3}$ では Taylor 級数で桁落ち回避）, `flsquare`, `flsqrt`（負数は **`+nan.0`**、`-0.0 -> -0.0`）, `flcbrt`（負の実数に対し負の実立方根を返す）
   - `flhypot`（いずれか `±inf.0` の場合、他方が `NaN` でも `+inf.0`、通常時はスケーリング Bignum 平方和平方根でオーバーフロー回避）
   - `flexpt`, `fllog`（`±0.0 -> -inf.0`、負数 `-> +nan.0`）, `fllog1+`（微小 $|x|$ Taylor 展開＋大域 `%fl-log` 計算）, `fllog2`, `fllog10`, `make-fllog-base`（`base <= 1` や負定数境界を網羅した対数クロージャ生成）
6. **三角・双曲線関数 (12)**:
   - `flsin`, `flcos`, `fltan`, `flasin`, `flacos`, `flatan`（1 引数 ＆ 2 引数 `atan2`、全象限・`±0.0`/`±inf.0` 境界対応）
   - `flsinh`, `flcosh`, `fltanh`（微小 $|x|$ Taylor＋$\tanh$ 飽和 `±1.0`）
   - `flasinh`, `flacosh`（$x < 1 \to \text{+nan.0}$）, `flatanh`（$|x| = 1 \to \pm\infty$, $|x| > 1 \to \text{+nan.0}$）
7. **整数除算・剰余 (3)**:
   - `flquotient`（切り捨て商 `truncate(x / y)` を flonum で返却）
   - `flremainder`（IEEE 754 `remainder` 互換の最近接偶数丸め剰余 `round/`）
   - `flremquo`（C99 `remquo` 互換で最近接偶数丸め商 $q$ を用いた `(values (- x (* q y)) exact-q)` を返却）
8. **特殊関数 (6)**:
   - `flgamma`: Lanczos 近似（$g=7$、9 係数、`s12` 演算）＋負非整数向けオイラー鏡像公式 $\Gamma(x) = \pi / (\sin(\pi x)\Gamma(1-x))$、非正整数極・負無限大 $\to$ `+nan.0`、`+inf.0 -> +inf.0`、`+0.0 -> +inf.0`、` -0.0 -> -inf.0`
   - `flloggamma`: `(values log-abs-gamma sign)`（`x > 0` は Lanczos $\ln \Gamma(x)$ と sign `+1.0`、負域は鏡像対数＋$\sin(\pi x)$ 符号で `±1.0`、非正整数 $\to$ `(values +inf.0 +nan.0)` 等 Gauche/SRFI 144 準拠）
   - `flerf` / `flerfc`: $|x| \le 2.5$ は符号付き奇数冪 Taylor 級数（最大 50 項・収束打ち切り）、$|x| > 2.5$ は `erfc` 連分数 / 漸近展開（$\text{erf}(x) = 1 - \text{erfc}(x)$、飽和 $|x| \ge 6 \to \pm 1.0$ / `0.0`、`2.0`）
   - `flfirst-bessel` ($J_n(x)$): 負数次数 $J_{-n}(x) = (-1)^n J_n(x)$、小 $|x| \le 12$ は $J_k(x)$ べき級数、大 $|x| > 12$ は Hankel 漸近展開（$P, Q$ 多項式）。Gauche 参照値 `J0(1.0) ≈ 0.765198`, `J1(1.0) ≈ 0.440051` をマイクロ精度（`<= 2` micro 誤差）で再現
   - `flsecond-bessel` ($Y_n(x)$): $x < 0 \to +nan.0$, $x = 0 \to -inf.0$、`0 < x <= 8` は $Y_0, Y_1$ 対数級数＋前方漸化式 $Y_{k+1}(x) = (2k/x)Y_k(x) - Y_{k-1}(x)$、$x > 8$ は Hankel 漸近展開。Gauche 参照値 `Y0(1.0) ≈ 0.088257`, `Y1(1.0) ≈ -0.781213` を精密再現

### Phase 3: `.sld` 定義およびビルド／動的ランタイム統合
1. `lib/srfi/144.sld` および `lib/scheme/flonum.sld` を作成し、123 識別子すべて（`(rename srfi144-make-flonum make-flonum)` 含む）をエクスポートする。
2. `mk/sources.mk`（`PROTEUS_LARGE_LIBS`）と `mk/build.mk`（`build/proteus_jit_combined.scm`, `build/proteus_vm_combined.scm`）へ `lib/core/flonum.scm` を追加する。
3. `src/driver/interpreter_large_libs.scm` に `%build-scheme-flonum-bindings` を定義し、`'(scheme flonum)` および `'(srfi 144)` を登録する。

### Phase 4: SRFI 64 テストスイート整備 ＆ ビルド統合
1. `tests/srfi/test_srfi_144.scm` を作成し、全 123 識別子の値・可変長引数・多値・IEEE 特殊値・Gauche 参照値比較（特殊関数）・CWE-20/369/400 境界テストを記述する。
2. `tests/srfi/test_srfi_144_import.scm` を作成し、`(import (srfi 144))` / `(import (scheme flonum))` および `make-flonum` (SRFI 144 意味論) が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` 全 5 モードで同一結果を返すことを検証する。
3. `Makefile`, `mk/test_runtime.mk`, `mk/test_suites.mk`, `mk/test_compiler.mk` を更新し、`make test_srfi_144` および `make lint_sexpr` へ統合する。

### Phase 5: コンプライアンス文書更新 ＆ 全品質ゲート検証
1. `docs/ref_r7rs_compliance.md` の SRFI 144 行を `**◎**` へ更新する。
2. `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`, `make -j4 jit cng vm`, `make test_srfi_144`, `make test_numeric_tower`, `make test_fast`, `bash .githooks/pre-commit` をすべて実行し PASS を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] SRFI 144 公式仕様の **全 123 識別子**（数学定数 39 個・実装定数 6 個・手続き 78 個）が `(srfi 144)` および `(scheme flonum)` からエクスポートされ、AOT・`bin/proteus`・`bin/proteus --no-jit`・`bin/proteus-vm`・`bin/proteus-cng` の全実行モードで利用・検証可能であること
- [x] [`lib/core/math.scm`](../../../../lib/core/math.scm) の既存 `(make-flonum int micro)` との互換性が維持され、`make test_numeric_tower` が回帰なく PASS すること
- [x] [`tests/srfi/test_srfi_144.scm`](../../../../tests/srfi/test_srfi_144.scm)（SRFI 64 準拠）および [`tests/srfi/test_srfi_144_import.scm`](../../../../tests/srfi/test_srfi_144_import.scm) が `make test_srfi_144` として 100% PASS し、`flgamma` / `flloggamma` / `flfirst-bessel` / `flsecond-bessel` / `flerf` / `flerfc` が Gauche `(srfi 144)` 基準値と高精度一致し、CWE-20/369/400 防御が検証されること
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) の SRFI 144 ステータスが `◎` へ更新されていること
- [x] 以下の必須品質ゲートがすべて PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr` ＆ `make test_lint_sexpr`
  - `make test_r7rs_traceability`
  - `make check_scheme_no_diff`
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm` ＆ `make test_srfi_144` ＆ `make test_numeric_tower` ＆ `make test_fast`
  - `bash .githooks/pre-commit`

---

## 7. 完了報告 / Resolution Summary

- [`lib/core/flonum.scm`](../../../../lib/core/flonum.scm) に SRFI 144 全 123 識別子を純粋 Scheme で実装し、[`lib/srfi/144.sld`](../../../../lib/srfi/144.sld)・[`lib/scheme/flonum.sld`](../../../../lib/scheme/flonum.sld) および [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) へ統合した。
- [`src/frontends/scheme/090_rtyper.scm`](../../../../src/frontends/scheme/090_rtyper.scm) の無条件 `fl+`/`fl-`/`fl*`/`fl/` unbox 変換を `*rtyper-unboxed-flonum-enabled*`（既定 `#f`）でゲート化し、Proteus 標準 `<flonum>` 表現との整合を確立した。
- 検証結果：`make test_srfi_144`（AOT stdlib 225/225 PASS、5 インタプリタモード PASS、`build/test_srfi_144_import_aot` `--target=elf` PASS）、`make test_numeric_tower`（229/229 PASS）、`make test_rtyper`（35/35 PASS）、`./bootstrap.sh`（全 14 モジュール・`proteus_stdlib`・`stage2 == stage3` ビット完全一致）、`make verify_zero_gauche` / `make lint_sexpr` / `make test_lint_sexpr` / `make test_r7rs_traceability` / `make test_verify_r7rs_traceability` / `make check_scheme_no_diff` / `make test_fast` / `bash .githooks/pre-commit` すべて PASS。
