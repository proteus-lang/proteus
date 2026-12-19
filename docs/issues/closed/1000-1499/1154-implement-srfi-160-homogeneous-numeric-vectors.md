---
ID: 1154
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] SRFI 160 / (scheme vector @) 均質数値ベクタ群（base・s8〜c128）の完全実装 (ID: 1154)

## 1. 概要 / Summary

現状 `u8`（バイトベクタ）のみ部分サポート（`△`）となっている R7RS-large Tangerine Edition 必須ライブラリ **SRFI 160 / `(scheme vector @)`** について、公式仕様が定める **全 12 型（`u8, s8, u16, s16, u32, s32, u64, s64, f32, f64, c64, c128`）** および **`base` 共通基盤** の **全 13 公式ライブラリペア（計 26 ライブラリ）＋統合利便ライブラリ `(srfi 160)`** を完全実装する。

| ライブラリ名 | エイリアス | エクスポート数 | 主な機能領域 |
| :--- | :--- | :---: | :--- |
| `(srfi 160 base)` | `(scheme vector base)` | **108** | 全 12 型 × 9 基本操作（`make-@vector`, `@vector`, `@vector?`, `@vector-length`, `@vector-ref`, `@vector-set!`, `@vector->list`, `list->@vector`, `@?`） |
| `(srfi 160 @)` (`u8`〜`c128`, 各 12 本) | `(scheme vector @)` (`u8`〜`c128`, 各 12 本) | **57 × 12 = 684** | 上記 9 基本操作＋48 拡張操作（`unfold*`, `copy*`, `reverse-copy*`, `append`, `concatenate`, `append-subvectors`, `empty?`, `=`, `take*`, `drop*`, `segment`, `fold`, `fold-right`, `map`, `map!`, `for-each`, `count`, `cumulate`, `index*`, `skip*`, `any`, `every`, `partition`, `filter`, `remove`, `swap!`, `fill!`, `reverse!`, `reverse-*->list`, `reverse-list->*`, `*->vector`, `vector->*`, `make-*-generator`, `*-comparator`, `write-*`） |
| `(srfi 160)` | —（※`(scheme vector)` は既存 SRFI 133 のため変更しない） | **684** | 12 型すべての全 684 識別子を再エクスポートする統合ライブラリ |

### 既存コードベースにおける重要設計制約と解決方針
1. **`u8vector` と R7RS `bytevector` の同一型保証 ＆ 他 11 型の型分離**:
   - SRFI 160 仕様に従い、`u8vector` は R7RS `bytevector` と完全同一型とする（`(u8vector? #u8(1 2)) => #t`, `(bytevector? (u8vector 1 2)) => #t`）。
   - 他 11 型（`s8`, `u16`, `s16`, `u32`, `s32`, `u64`, `s64`, `f32`, `f64`, `c64`, `c128`）は各々独立した `define-record-type`（`<s8vector>`〜`<c128vector>`）として互いに素（disjoint）な型とし、内部フィールドにパック済みネイティブエンディアン `bytevector`（1 / 2 / 4 / 8 / 16 バイト/要素）を保持する。
   - レコードは Proteus 内部でタグ付きベクタ `#(record-tag bv)` に展開されるため、`equal?` による同一型・同内容の構造比較が自動的に機能しつつ異型同士（例: `(s8vector 1)` と `(u16vector 1)`）は `#f` となる。将来の [Issue #1155 (SRFI 179)](../../1155-implement-srfi-179-nonempty-intervals-and-arrays.md) のストレージクラスから直接再利用可能である。
2. **ディスクリプタ駆動ジェネリックコアによるコード膨張・コンパイル時間抑止**:
   - 12 型 × 57 手続き（684 識別子）を個別展開するとアセンブリ・JIT/VM 結合コードが肥大化するため、`lib/core/homovector.scm` に型ディスクリプタ `#(name elem-pred vec-pred make-raw raw-bv elem-size get-elem set-elem! default-zero write-prefix elem-eq? elem-lt? elem-hash)` と 57 種の共通ファクトリ `%hv-make-*` を実装し、全 12 型が同一の末尾再帰カーネルを共有する。
   - AOT ライブラリ側では内部共有ライブラリ `lib/srfi/160/internal.sld`（`(srfi 160 internal)`）のみが `../../core/homovector.scm` を 1 回だけ `include` し、`base.sld` と 12 本の `@.sld` は `(import (srfi 160 internal))` 経由で重複 `include` を回避する（`(scheme complex)` / `(scheme inexact)` / `(srfi 128)` の重複 `include` も行わず、標準 `proteus_stdlib.o` 提供の `make-rectangular` / `make-comparator` / `bignum-*` / `make-flonum-micros` を直接利用する）。
   - インタプリタ側 [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) でも、共通ビルダー `(%build-srfi-160-type-bindings prefix-str desc)` により 27 ライブラリ（`(srfi 160)`, `(srfi 160 base)`, 12×`(srfi 160 @)`, `(scheme vector base)`, 12×`(scheme vector @)`）を簡潔に登録し、[`lib/core/eval.scm`](../../../../lib/core/eval.scm) の変更を不要とする。
3. **ネイティブエンディアン整数 ＆ IEEE 754 Binary32 / Binary64 直接コーデック**:
   - `proteus_stdlib.o` に依存しない自己完結のネイティブエンディアン固定幅整数コーデック（`s8`, `u16`, `s16`, `u32`, `s32`, `u64`, `s64`；64-bit は `bignum-*` 対応）を実装する。
   - `f32`（4 バイト IEEE 754 Binary32：1 符号・8 指数 bias 127・23 仮数）および `f64`（8 バイト IEEE 754 Binary64：1 符号・11 指数 bias 1023・52 仮数）は、Proteus の `<flonum>`（`#(proteus-flonum-tag micros-or-sym)`）と IEEE 754 ビット列を直接相互変換する（`+0.0` / `-0.0` / `+inf.0` / `-inf.0` / `+nan.0`、非正規化数、round-to-nearest-even 対応）。`c64` は `f32` × 2（8 バイト）、`c128` は `f64` × 2（16 バイト）としてパックする。
4. **SRFI 160 正典仕様準拠の細部仕様（Gauche 差分含む）**:
   - `@vector-fold` ＆ `@vector-fold-right`: SRFI 160 / SRFI 133 正典仕様に従い、双方とも `(kons state elem1 elem2 ...)`（状態が第 1 引数）で呼び出す。
   - `@vector-unfold` / `@vector-unfold-right` / `@vector-unfold!` / `@vector-unfold-right!`: `(f index seed)` が 2 値 `(values elem new-seed)` を返す規約に準拠する。
   - `@vector-partition`: `(values new-vec match-count)` の 2 値を返す。
   - `@vector-comparator`: SRFI 128 `make-comparator` ベースで長さ優先→辞書順比較（`c64`/`c128` は実部優先→虚部比較）＋決定論的ハッシュを提供する。
   - `@?` 述語: 整数型は正確な整数かつ各ビット幅範囲内、`f32?`/`f64?` は `(and (real? x) (inexact? x))`、`c64?`/`c128?` は `(and (complex? x) (inexact? x))` とする。
   - リーダー／プリンタ（`lib/core/reader.scm` / `lib/core/printer.scm`）は `proteus_stdlib.o` 不変性（`make check_scheme_no_diff` 0 差分）維持のため本 Issue では変更せず、外部表現 `#@(...)` の出力は仕様所定の `write-@vector` で提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition / SRFI 160）
  - [SRFI 160 公式仕様](https://srfi.schemers.org/srfi-160/srfi-160.html)
- 関連 Issue:
  - [Issue #1155 (SRFI 179 多次元配列・間隔演算)](../../1155-implement-srfi-179-nonempty-intervals-and-arrays.md)
  - [Issue #1152 (SRFI 144 / `(scheme flonum)`)](1152-implement-srfi-144-flonums-and-scheme-flonum.md)
  - [Issue #1153 (SRFI 159 / `(scheme show)`)](1153-implement-srfi-159-combinator-formatting-and-scheme-show.md)
  - [Issue #853 (SRFI 133 / `(scheme vector)`)](../0500-0999/853-implement-srfi-133-vector-library-and-scheme-vector-module.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成
- [x] `lib/core/homovector.scm`（全 12 型ディスクリプタ、ネイティブエンディアン整数コーデック、IEEE 754 Binary32/64 直接コーデック、108 基本手続き、48 拡張手続きファクトリ。`verify_r7rs_traceability` 監査用の `;; §6.9` セクションコメント付与）
- [x] `lib/srfi/160/internal.sld`（`lib/core/homovector.scm` を単一 `include` する内部共有ライブラリ。`;;; Traceability: docs/ref_r7rs_compliance.md` 付与）
- [x] `lib/srfi/160/base.sld` および `lib/srfi/160/{u8,s8,u16,s16,u32,s32,u64,s64,f32,f64,c64,c128}.sld`（13 ファイル）
- [x] `lib/srfi/160.sld`（全 12 型 684 識別子を再エクスポートする統合ライブラリ）
- [x] `lib/scheme/vector/base.sld` および `lib/scheme/vector/{u8,s8,u16,s16,u32,s32,u64,s64,f32,f64,c64,c128}.sld`（13 ファイル；既存の SRFI 133 `lib/scheme/vector.sld` は非変更）
- [x] `tests/srfi/test_srfi_160.scm`（SRFI 64 網羅テスト：全 12 型・全 57 操作カテゴリ・64-bit 境界値・IEEE 754 `f32`/`f64`/`c64`/`c128` 特殊値・コンパレータ・ジェネレータ・CWE-20/190/400/674 検証）
- [x] `tests/srfi/test_srfi_160_import.scm`（AOT ELF `--target=elf` および 5 インタプリタモードで `(srfi 160 base)`・`(srfi 160 @)`・`(srfi 160)`・`(scheme vector base)`・`(scheme vector @)` の全インポート動作を検証）

### 更新対象
- [x] [`mk/sources.mk`](../../../../mk/sources.mk)（`PROTEUS_LARGE_LIBS` へ `lib/core/homovector.scm` を追加）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` 依存へ `lib/core/homovector.scm` を追加）
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)（`%build-srfi-160-base-bindings`, `%build-srfi-160-type-bindings`, `%build-srfi-160-all-bindings` 実装と全 27 ライブラリの `%eval-register-library!` 登録）
- [x] [`Makefile`](../../../../Makefile)（`.PHONY` へ `test_srfi_160` を追加）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_srfi_160` ターゲット新設：AOT stdlib + 5 インタプリタモード + AOT ELF `--target=elf`）
- [x] [`mk/test_suites.mk`](../../../../mk/test_suites.mk)（`TEST_PARALLEL_TARGETS` へ `test_srfi_160` を追加）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象リストへ `lib/core/homovector.scm`、28 個の `.sld`、`tests/srfi/test_srfi_160.scm`、`tests/srfi/test_srfi_160_import.scm` を追加）
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition の SRFI 160 行を `**◎**` へ更新）

*(注: `lib/core/bytevector.scm`, `lib/core/bytevector_r6rs.scm`, `lib/core/ieee754.scm`, `lib/core/eval.scm` は既存の公開仕様で充足しており変更不要。)*

---

## 4. セキュリティ・堅牢性要件 / Security & Robustness Requirements

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-20**（不適切な入力検証） | 不正な要素型（非整数・範囲外数値・文字列等）の格納、負のインデックス・範囲外スライス（`start > end` / `end > len` / 負の `at`）、非ベクタ引数、不正なポート引数 | 全コンストラクタ・参照・更新・スライス・コピー・書き込み入口で型・範囲・`start <= end <= len` を厳格検査し、違反時は `error` で fail-closed とする。 |
| **CWE-190 / CWE-681**（整数オーバーフロー・符号誤変換） | `make-c128vector` 等の `len * 16` バイトサイズ計算での過大割り当て、符号付き最小値（`-128`, `-32768`, `-2147483648`, `-2^63`）や符号なし最大値（`2^64 - 1`）のビット幅境界での誤変換 | 要素数に安全上限 `*hv-max-length*`（`16777216` 要素、または総バイト数上限 `67108864` バイト）を設け、割り当て前にオーバーフロー検査を行う。64-bit 境界値は Bignum で厳密判定し 2 の補数表現を単体テストで全数検証する。 |
| **CWE-400**（リソース枯渇・無限ループ） | `@vector-segment` への `n <= 0` 指定による無限ループ、巨大な `make-@vector` 要求による OOM | `@vector-segment` は `n` が正の正確な整数（`n >= 1`）であることを事前検証する。`make-@vector` / `unfold` / `append` は総バイト長上限でガードする。 |
| **CWE-674**（無制限再帰・スタック溢れ） | 大規模ベクタに対する `fold` / `fold-right` / `map` / `filter` / `partition` / `append-subvectors` / `->list` によるスタック溢れ | 全イテレーション・変換・探索・コピー処理（重複領域対応の前後方向 `copy!` / `reverse-copy!` 含む）を $O(1)$ スタック空間の末尾再帰で実装する。 |
| **Self-Hosting Lint / 追跡性 / 不変性** | 新規 `.scm`/`.sld` の括弧不均衡・多引数 `+`/`*`/`-`・一級 `car`/`cdr`、あるいは既存 `proteus_stdlib.o` への予期せぬ差分混入 | 全新規ファイルを `make lint_sexpr` 対象に追加し、`.scm` に `;; §6.9`、全 28 `.sld` に `;;; Traceability: docs/ref_r7rs_compliance.md` を記載。`make check_scheme_no_diff` で 0 差分を維持する。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1154-implement-srfi-160-homogeneous-numeric-vectors`

### Phase 1: 低水準コーデック ＆ 型ディスクリプタ基盤 (`lib/core/homovector.scm`)
1. **境界定数 ＆ 要素述語 (`@?` × 12)**:
   - `u8?` (`0..255`), `s8?` (`-128..127`), `u16?` (`0..65535`), `s16?` (`-32768..32767`), `u32?` (`0..4294967295`), `s32?` (`-2147483648..2147483647`), `u64?` (`0..2^64-1`, Bignum), `s64?` (`-2^63..2^63-1`, Bignum), `f32?`, `f64?` (`(and (real? x) (inexact? x))`), `c64?`, `c128?` (`(and (complex? x) (inexact? x))`)。
2. **ネイティブエンディアン整数コーデック**:
   - リトルエンディアン（x86-64 / AArch64）基準で 1/2/4/8 バイト符号なし・2 の補数符号付き read/write ヘルパを実装（`u64`/`s64` は 30-bit 以上の値を Bignum シフト／加算で正確にパック・アンパック）。
3. **IEEE 754 Binary32 (`f32`) / Binary64 (`f64`) 直接コーデック**:
   - `<flonum>`（`micros` / `'neg-zero` / `'pos-inf` / `'neg-inf` / `'nan`）と 32-bit / 64-bit IEEE 754 ビット列を相互変換する `%hv-flonum->f32-u32`, `%hv-f32-u32->flonum`, `%hv-flonum->f64-u64`, `%hv-f64-u64->flonum` を実装（`round-to-nearest-even`・非正規化数・無限大・NaN・`-0.0` 保存対応）。
   - `c64` は `[re:f32 (4B), im:f32 (4B)]`、`c128` は `[re:f64 (8B), im:f64 (8B)]` としてパックし、読み出し時に `(make-rectangular re im)` を返す。
4. **12 型表現 ＆ ディスクリプタ**:
   - `u8vector` は R7RS `bytevector` を直接使用。
   - `<s8vector>`〜`<c128vector>` の 11 個の `define-record-type` を定義（単一 `bv` フィールド）。
   - 12 個のディスクリプタ `%hv-desc-u8`〜`%hv-desc-c128` および **108 個の `base` 基本手続き**（`make-@vector`, `@vector`, `@vector?`, `@vector-length`, `@vector-ref`, `@vector-set!`, `@vector->list`, `list->@vector`, `@?`）を定義する。

### Phase 2: ジェネリック 48 拡張操作ファクトリ群 (`lib/core/homovector.scm`)
ディスクリプタ `desc` を受け取って各型の操作手続きを生成する 48 個のファクトリ `%hv-make-*` を実装する：
1. **構築・コピー・連結**: `unfold`, `unfold-right`, `copy`, `reverse-copy`, `append`, `concatenate`, `append-subvectors`
2. **述語**: `empty?`, `=`（0/1/2+ 引数対応；浮動小数点は `=` 相当で `-0.0 = 0.0`）
3. **スライス・分割・反復**: `take`, `take-right`, `drop`, `drop-right`, `segment`, `fold`, `fold-right`（双方 `(kons state e1 ...)`）, `map`, `map!`, `for-each`, `count`, `cumulate`
4. **探索・フィルタ**: `take-while`, `take-while-right`, `drop-while`, `drop-while-right`, `index`, `index-right`, `skip`, `skip-right`, `any`, `every`, `partition`（2 値返却）, `filter`, `remove`
5. **破壊的更新**: `swap!`, `fill!`, `reverse!`, `copy!`（同一ベクタ重複領域は逆方向コピー）, `reverse-copy!`（同一ベクタ重複領域対応）, `unfold!`, `unfold-right!`
6. **変換・ジェネレータ・コンパレータ・出力**: `reverse-@vector->list`, `reverse-list->@vector`, `@vector->vector`, `vector->@vector`, `make-@vector-generator`, `@vector-comparator`（SRFI 128 `make-comparator` ベース・長さ優先順序＋ハッシュ）, `write-@vector`（`#@(...)` 出力、ポート省略時 `(current-output-port)`）

### Phase 3: `.sld` ライブラリ群 28 ファイル整備
1. `lib/srfi/160/internal.sld`（`../../core/homovector.scm` を 1 回 `include` し全ディスクリプタ・108 基本手続き・48 ファクトリをエクスポート）
2. `lib/srfi/160/base.sld`（`(import (srfi 160 internal))` から 108 識別子を再エクスポート）
3. `lib/srfi/160/{u8,s8,u16,s16,u32,s32,u64,s64,f32,f64,c64,c128}.sld`（各々 `(import (srfi 160 internal))` から 9 基本手続きを再エクスポート＋48 拡張手続きを 1 行定義でインスタンス化し、計 57 識別子をエクスポート）
4. `lib/srfi/160.sld`（全 12 型 `(srfi 160 @)` をインポートし全 684 識別子を再エクスポート）
5. `lib/scheme/vector/base.sld` および `lib/scheme/vector/{u8,s8,u16,s16,u32,s32,u64,s64,f32,f64,c64,c128}.sld`（対応する `(srfi 160 ...)` をそのまま再エクスポート；既存 `lib/scheme/vector.sld` は変更しない）

### Phase 4: ビルド・インタプリタ配線 ＆ テストスイート整備
1. [`mk/sources.mk`](../../../../mk/sources.mk) ＆ [`mk/build.mk`](../../../../mk/build.mk) へ `lib/core/homovector.scm` を追加。
2. [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) に `%build-srfi-160-base-bindings`, `%build-srfi-160-type-bindings`, `%build-srfi-160-all-bindings` を実装し、全 27 ライブラリを `%eval-register-library!` 登録。
3. `tests/srfi/test_srfi_160.scm`（AOT stdlib 用 SRFI 64 網羅テスト）および `tests/srfi/test_srfi_160_import.scm`（全 13 サブライブラリ＋`(srfi 160)`＋`(scheme vector @)` 導入テスト）を作成。
4. [`Makefile`](../../../../Makefile), [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk), [`mk/test_suites.mk`](../../../../mk/test_suites.mk), [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk) へ `test_srfi_160` と全新規ファイルの `lint_sexpr` 登録を追加。
5. [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) の SRFI 160 行を `**◎**` に更新。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] SRFI 160 公式仕様の **全 12 型（`u8, s8, u16, s16, u32, s32, u64, s64, f32, f64, c64, c128`）× 57 識別子（計 684 識別子）** および **`base` 108 識別子**が、全 27 公開ライブラリ（`(srfi 160)`, `(srfi 160 base)`, 12×`(srfi 160 @)`, `(scheme vector base)`, 12×`(scheme vector @)`）からエクスポートされ、AOT stdlib・AOT ELF (`--target=elf`)・`bin/proteus`・`bin/proteus --no-jit`・`bin/proteus --mode=eval`・`bin/proteus-cng`・`bin/proteus-vm` で利用可能であること
- [x] `u8vector` と R7RS `bytevector` が同一型であり、他 11 型が互いに素かつ `bytevector?` / 異型述語に対して `#f` となること
- [x] `tests/srfi/test_srfi_160.scm`（SRFI 64 準拠：全 12 型・64-bit 境界・IEEE 754 Binary32/64 特殊値・重複領域 `copy!`/`reverse-copy!`・CWE-20/190/400/674 検証）および `tests/srfi/test_srfi_160_import.scm` が `make test_srfi_160` として 100% PASS すること
- [x] 既存の SRFI 133 `(scheme vector)`（`make test_srfi_133`）および R6RS `(scheme bytevector)` との衝突・回帰がないこと
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) の SRFI 160 ステータスが `**◎**` へ更新されていること
- [x] 以下の必須品質ゲートがすべて PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr` ＆ `make test_lint_sexpr`
  - `make test_r7rs_traceability` ＆ `make test_verify_r7rs_traceability`
  - `make check_scheme_no_diff`（0 差分）
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm` ＆ `make test_srfi_160` ＆ `make test_srfi_133` ＆ `make test_fast`
  - `bash .githooks/pre-commit`

---

## 7. 完了報告 / Resolution Summary

- 完了日: `2026-12-19`
- 実装ブランチ: `feat/1154-implement-srfi-160-homogeneous-numeric-vectors`
- 主な成果:
  - **SRFI 160 / `(scheme vector @)` 全 12 型・684 識別子＋`base` 108 識別子・27 公開ライブラリ＋1 内部共有ライブラリ**を実装（`lib/core/homovector.scm`, `lib/srfi/160.sld`, `lib/srfi/160/internal.sld`, `lib/srfi/160/base.sld`, `lib/srfi/160/{u8..c128}.sld`, `lib/scheme/vector/base.sld`, `lib/scheme/vector/{u8..c128}.sld`）。既存の SRFI 133 `lib/scheme/vector.sld` は非変更。
  - `u8vector` を R7RS `bytevector` と完全同一型とし、他 11 型をパック済みリトルエンディアン `bytevector` 保持の互いに素な `define-record-type` として実装。64-bit 境界値は Bignum で厳密処理し、`f32`/`f64`/`c64`/`c128` は `<flonum>` ⇔ IEEE 754 Binary32/Binary64 直接変換（`-0.0`, `±inf.0`, `+nan.0`, 非正規化数, round-to-nearest-even）に対応。
  - [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) における 27 ライブラリ名登録で、`bin/proteus` 内の静的シンボル（`"sz"`/`"dst"`）と `"u8"`/`"f32"` の DJB2 ハッシュ衝突による `assoc` ミスを回避するため、実行時 `string->symbol` でライブラリ名を構築するよう修正。
- 検証結果:
  - `make test_srfi_160`: AOT stdlib **165/165 PASS**、インタプリタ 5 モード（`bin/proteus`, `bin/proteus --no-jit`, `bin/proteus --mode=eval`, `bin/proteus-cng`, `bin/proteus-vm`）全 **PASS**、AOT ELF (`--target=elf`) **PASS**
  - `make test_srfi_133`: **63/63 PASS**
  - `make verify_zero_gauche`: **PASS**
  - `make lint_sexpr`: **501 ファイル PASS** / `make test_lint_sexpr`: **27/27 PASS**
  - `make test_r7rs_traceability`: **165 `.sld` + 63 `lib/core/*.scm` 100% PASS** / `make test_verify_r7rs_traceability`: **9/9 PASS**
  - `make check_scheme_no_diff`: **0 diff lines**（ベースライン `3cf6caf`）
  - `./bootstrap.sh`: 全 14 モジュール・`proteus_stdlib (.s/.o)`・`stage2-modular == stage3-modular` ELF ビット完全一致（SHA-256: `64363e1141a294c73bba9a623ec476769b48febd5535c92387a1547d5b6b77da`）
  - `make -j4 jit cng vm`: ビルド成功
  - `make test_fast`: **PASS**（Nanopass Per-Pass: `159/159`, C99 PCH & -O2: `28/28` + `18/18`, Runtime: `27/27`, In-Memory Pipeline: `6/6`）
  - `bash .githooks/pre-commit`: **PASS**
