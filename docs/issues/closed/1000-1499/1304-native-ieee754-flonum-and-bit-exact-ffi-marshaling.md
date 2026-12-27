---
ID: 1304
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] Scheme ランタイムのネイティブ IEEE-754 ボックス化 f64 表現統一 ＆ FFI ビット完全往復マーシャリング (ID: 1304)

## 1. 概要 / Summary
Proteus の Scheme ランタイムは非正確数を `#(proteus-flonum-tag <micros>)`（`1e6` 倍の固定小数点）で表現していたため、`#1291` の FFI（`f32` / `f64`）および数値計算では小数 6 桁超・極小値（`1e-12` / subnormal）・極大値（`> 1e12` / `DBL_MAX`）・`NaN` ペイロード・`±Inf`・`-0.0` をビット完全には往復できなかった。

本 Issue では、既存 GC の 3-bit タグ体系と完全互換な **正規 2 スロット IEEE-754 Binary64 ボックス表現 `#(proteus-flonum-tag <bv8>)`**（`<bv8>` はリトルエンディアン 8 バイト `bytevector`）へランタイム表現を統一し、FFI 境界の `1e6` micros 損失的変換を完全に除去して、全バックエンド・全エンジンでビット完全往復を実現した。

### 脅威分析とセキュリティ要件
| 脅威 / CWE | 内容 | 対策 |
|---|---|---|
| **CWE-374**（可変オブジェクト共有） | 外部から渡された `bv8` が後続で書き換えられると flonum の不変性が破壊される | `make-flonum-f64-bv` / `f64-bv->flonum` で必ず 8 バイト防御コピーを作成する |
| **CWE-190 / CWE-20**（整数範囲・境界） | `f64-bits->flonum` や `f64-bv-ref-flonum` / `f32-bv-ref-flonum` への不正値・境界外オフセット | `[0, 2^64 - 1]` の正確整数検証および非負・境界内オフセット検証を必須化する |
| **CWE-400**（巨大指数による DoS） | `1e99999999` / `1e-99999999` のようなリテラルで巨大 bignum が確保される | `reader.scm` / `%decimal->f64-bv` で指数を `[-360, +320]` に制限し O(1) で `±Inf` / `±0.0` に飽和させる |
| **CWE-704**（不正な型キャスト） | 外国関数 `f32`/`f64`/`float`/`double` 引数へ文字列・複素数等が無検査で渡される | `011_polyglot_ffi.scm` で `(real? arg)` 検査（`FFI-TAG-001`）を挿入する |
| **Layer 0 境界違反** | `PROTEUS_KERNEL_LIBS` から Layer 1 `lib/core/ieee754.scm` を逆参照する | 必要な binary64 コアを Layer 0（`predicates.scm` / `math.scm` / `string.scm`）内で完結させる |

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI と Wasm Export Factory 設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1291 (Polyglot Phase F1+F2: define-foreign / import-c / 外部 .sld FFI)](./1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [predicates.scm](../../../../lib/core/predicates.scm) — `<bv8>` IEEE-754 分類述語・`%rational?`/`%integer?`/`nan?`/`infinite?`/`finite?`
- [x] [math.scm](../../../../lib/core/math.scm) — IEEE-754 pack/unpack/round-to-even/arithmetic/cmp、bit-exact 変換 API、`sqrt`/超越関数精度改善、`num-quotient`/`num-modulo` flonum ディスパッチ、`atan` `case-lambda` 括弧整合修正
- [x] [bignum.scm](../../../../lib/core/bignum.scm) — `fixnum->bignum` の非 fixnum 高速エラーガード追加
- [x] [string.scm](../../../../lib/core/string.scm) — Burger-Dybvig Dragon4 最短往復フォーマッタ `%f64-bv->string`
- [x] [reader.scm](../../../../lib/core/reader.scm) — 指数範囲 `[-350, +310]` 拡張（CWE-400 保護付き）、正規 `<bv8>` 生成
- [x] [equality.scm](../../../../lib/core/equality.scm) — `%eqv?` の 8 バイトビット完全比較
- [x] [stdlib_macros.scm](../../../../lib/core/stdlib_macros.scm) — `+inf.0`/`-inf.0`/`+nan.0`/`-nan.0` の正規 `<bv8>` 定義
- [x] [hashtable.scm](../../../../lib/core/hashtable.scm) / [show.scm](../../../../lib/core/show.scm) / [flonum.scm](../../../../lib/core/flonum.scm) / [homovector.scm](../../../../lib/core/homovector.scm) — `<bv8>` 互換化（`homovector.scm` は bit-exact `f32`/`f64` codec へ統合）
- [x] [eval.scm](../../../../lib/core/eval.scm) / [base.sld](../../../../lib/scheme/base.sld) — bit-exact 変換プリミティブの束縛・公開
- [x] [130_lir.scm](../../../../src/lir/130_lir.scm) — 正規 IEEE-754 flonum リテラルの直接クォート出力・`%lir-exact-fixnum?` の `exact?` 化
- [x] [025_top_level.scm](../../../../src/frontends/scheme/025_top_level.scm) / [027_desugar_conditionals.scm](../../../../src/frontends/scheme/027_desugar_conditionals.scm) / [080_annotator.scm](../../../../src/frontends/scheme/080_annotator.scm) / [090_rtyper.scm](../../../../src/frontends/scheme/090_rtyper.scm) / [126_lir_control.scm](../../../../src/lir/126_lir_control.scm) / [nanopass_meta.scm](../../../../src/core/nanopass_meta.scm) — LVN で畳み込まれていた `(eqv? (- x x) 0)` を `(exact? x)` へ置換
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `*vm-mv-host-syms*` へ `flinteger-fraction`/`flnormalized-fraction-exponent`/`flremquo`/`flloggamma` 追加
- [x] [calling_convention.scm](../../../../src/core/calling_convention.scm) — `*abi-float-types*` へ `raw-f32-bv` / `raw-f64-bv` 追加
- [x] [124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm) — `raw-f32-bv`/`raw-f64-bv`/`out-f32-bv`/`out-f64-bv` の 1 命令ハードウェアマーシャリング
- [x] [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm) — `1e6` micros 変換撤去・`FFI-TAG-001` `(real? arg)` 検査
- [x] [test_numeric_tower.scm](../../../../tests/runtime/test_numeric_tower.scm) / [run_r7rs_jit_cng.scm](../../../../tests/r7rs/run_r7rs_jit_cng.scm) / [test_r7rs_conformance_regressions.scm](../../../../tests/r7rs/test_r7rs_conformance_regressions.scm) / [test_srfi_160.scm](../../../../tests/srfi/test_srfi_160.scm) / [test_polyglot_f1_f2.sh](../../../../tests/backend/test_polyglot_f1_f2.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1304-native-ieee754-flonum-and-ffi`

1. **WP1 — 正規表現定義と Layer 0 分類述語 (`lib/core/predicates.scm`, `lib/core/stdlib_macros.scm`)**
   - `#(proteus-flonum-tag <bv8>)` 用の `%f64-bv?`, `%f64-bv-sign`, `%f64-bv-exp`, `%f64-bv-frac-zero?`, `%f64-bv-nan?`, `%f64-bv-inf?`, `%f64-bv-pos-inf?`, `%f64-bv-neg-inf?`, `%f64-bv-finite?`, `%f64-bv-zero?`, `%f64-bv-neg-zero?`, `%f64-bv-integer?` を追加する。
   - `%rational?`, `%integer?`, `nan?`, `infinite?`, `finite?` で `<bv8>` を最優先に判定しつつ、ブートストラップ過渡期互換として旧 2/3 スロット micros 表現も受理する。
2. **WP2 — IEEE-754 Binary64 演算・丸め・変換コア (`lib/core/math.scm`)**
   - `%f64-bv-pack`, `%f64-bv-round-to-ieee`, `%ratio->f64-bv`, `%decimal->f64-bv`, `%f64-bv->exact-rat` を実装し、すべてのコンストラクタ（`make-flonum-micros`, `make-flonum`, `make-flonum-hp`, `make-flonum-ratio`, `make-flonum-decimal`, `inexact`, `±inf.0`, `±nan.0`）が正規 `<bv8>` を返すように統一する。
   - 正確 IEEE-754 四則演算（`%f64-bv-add`/`sub`/`mul`/`div`/`neg`/`abs`）と O(1) 符号絶対値比較 `%f64-bv-cmp-ord` を実装し、exact/inexact 混合比較は `%f64-bv->exact-rat` により推移律（`(= 9007199254740992.0 9007199254740993) => #f` 等）を満たす。
   - `flonum->f64-bv`, `f64-bv->flonum`（防御コピー）, `flonum->f64-bits`, `f64-bits->flonum`（CWE-190 検証）, `f64-bv-ref-flonum`, `f64-bv-set-flonum!`, `f32-bv-ref-flonum`, `f32-bv-set-flonum!` を提供する。
   - `sqrt` は正の有限 flonum で `exact-integer-sqrt` を用いた厳密 binary64 平方根に、`exp`/`log`/`sin`/`cos`/`tan`/`asin`/`acos`/`atan` は `make-flonum-ratio` により 12 桁精度へ引き上げる。
3. **WP3 — 最短往復フォーマッタ・リーダ・等価性・周辺ライブラリ (`string.scm`, `reader.scm`, `equality.scm`, `hashtable.scm`, `show.scm`, `flonum.scm`, `homovector.scm`, `eval.scm`, `base.sld`, `130_lir.scm`)**
   - `string.scm` に Burger-Dybvig Dragon4 最短往復フォーマッタ `%f64-bv->string` を追加する。
   - `reader.scm` の指数範囲を `[-350, +310]` へ拡張し、`%make-inexact-hp-or-rat` を `make-flonum-decimal` へ切り替える（CWE-400 飽和維持）。
   - `equality.scm` の `%eqv?` を 8 バイトビット完全比較に、`hashtable.scm`/`show.scm`/`flonum.scm`/`homovector.scm` を `<bv8>` 対応に更新する。
   - `130_lir.scm` で正規 IEEE-754 flonum リテラルを直接 `quote` 出力する。
4. **WP4 — ビット完全 FFI マーシャリング (`calling_convention.scm`, `124b_lir_foreign_call.scm`, `011_polyglot_ffi.scm`)**
   - `raw-f32-bv`/`raw-f64-bv` および `out-f32-bv`/`out-f64-bv` を導入し、SysV ABI レジスタ/スタック・戻り値ともに `%load-typed f64` / `%store-typed f64` / `%fptrunc f32` / `%fpext f64` でビット完全転送する。
   - `011_polyglot_ffi.scm` から `1e6` micros スケーリングを撤去し、`(real? arg)` 検査（`FFI-TAG-001`）を追加する。
5. **WP5 — テスト更新・ビット完全往復検証スイート追加**
   - `tests/runtime/test_numeric_tower.scm` の `assert-approx` を `%to-flonum-val` 経由へ更新し、IEEE-754 ビット完全テストを追加する。
   - `tests/r7rs/run_r7rs_jit_cng.scm` の `"6.2 Numbers"` セクション限定で近似比較を適用する（Chibi の 14 桁打ち切り期待値対応、`rewrite-test-item` は無変更）。
   - `tests/backend/test_polyglot_f1_f2.sh` に Group 4（`f64`/`f32` スカラー・構造体フィールドの 15–17 桁・subnormal・`DBL_MAX`・`-0.0`・`±Inf`・quiet NaN ペイロードの union type-punning ビット完全往復＋CWE-190/374/400/704 負テスト）を追加する。
6. **WP6 — 品質ゲート・3-stage ブートストラップ・サイズ予算確認**
   - `JOBS=2 ./bootstrap.sh`、`test_numeric_tower`、`test_ieee754`、`test_srfi_144`、`test_srfi_160`、`test_string_to_number`、`test_eqv`、`test_printer`、`test_numeric_tower_pbt`、`test_r7rs_aot`、`test_r7rs_jit_cng`、`test_polyglot_f1_f2`、`test_dual_mode_sld`、`test_backend_5way_diff`、`check_scheme_no_diff`、`verify_symtab_collisions`、`verify_kernel_boundary`、`wasm-codegen-preview`（`<= 7.10 MiB` 維持）を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `f64` / `f32` の FFI 往復（スカラー引数・戻り値・構造体フィールド）で 15–17 桁精度・極小値/subnormal・極大値・`NaN` ペイロード・`±Inf`・`-0.0` がビット完全一致すること
- [x] CWE-190（`f64-bits->flonum` 範囲外拒否）・CWE-374（防御コピー）・CWE-400（極大/極小指数飽和）・CWE-704（`FFI-TAG-001`）の負テストが PASS すること
- [x] `test_numeric_tower`、`test_ieee754`、`test_srfi_144`、`test_string_to_number`、`test_eqv`、`test_printer`、`test_numeric_tower_pbt` が PASS すること
- [x] `test_run_r7rs_jit_cng`、`test_r7rs_aot`、`test_r7rs_jit_cng`、`test_polyglot_f1_f2`、`test_dual_mode_sld`、`test_backend_5way_diff` が PASS すること
- [x] `JOBS=2 ./bootstrap.sh`（3-stage 不動点 `stage2-modular == stage3-modular`、新規 `SAST-SELFHOST-*` 警告 `0`）、`make check_scheme_no_diff`（0 diff）、`verify_kernel_boundary`、`bash .githooks/pre-commit` が PASS すること
- [x] `build/proteus-codegen-preview.wasm <= 7.10 MiB` を維持し、必要に応じ `site/playground-assets/` および公開ハッシュが再同期済みであること

---

## 6. 検証結果 / Verification Summary
- **3-stage self-hosting bootstrap (`JOBS=2 ./bootstrap.sh`)**:
  - `stage2-modular == stage3-modular` bit-exact fixed point: `SHA-256: 218528ebf68e56cbb9cdbc9ebddb2637a083acaa3da1d0dc5455e5e53bf51f2a`
  - `proteus_kernel_stdlib.s`: `24f551f91ff3404fca63d7b888c533edead0656a36542bb16593acdf1e79c19a`
  - `proteus_kernel_stdlib.o`: `76d5a0fab6f6ad9da6e74c5de74eea2610e3a9a262d0f38c65e3954dfaf7a010`
  - 新規 `SAST-SELFHOST-*` 警告: `0`
- **数値・R7RS・SRFI スイート**:
  - `test_numeric_tower`: `248/248 PASS`
  - `test_ieee754`: `44/44 PASS`
  - `test_srfi_144`: `225/225 AOT + 5/5 interpreter modes + AOT ELF PASS`
  - `test_srfi_160`: `165/165 AOT PASS`（`f32`/`f64`/`c64`/`c128` は `proteus-vm` 上も PASS；`test_srfi_160_import.scm` L75 の `u8vector-unfold` 複数値コールバックは既知の別課題）
  - `test_string_to_number`: `81/81 PASS`
  - `test_eqv`: `57/57 PASS`
  - `test_printer`: `63/63 PASS`
  - `test_numeric_tower_pbt`: `15/15 PASS` + `ieee754 binary64 bit-level PBT PASS`
  - `test_run_r7rs_jit_cng`: `7/7 PASS`
  - `test_r7rs_aot` (`cng --pure-aot`): `923/923 PASS` (`6.2 Numbers: 208/208`)
  - `test_r7rs_jit_cng` (`bin/proteus`, `bin/proteus-cng`, `proteus --no-jit`, `bin/proteus-vm`): 全 4 エンジン `923/923 PASS` (`6.2 Numbers: 208/208`)
  - Issue #1063 回帰 (`test_r7rs_conformance_regressions.scm`): 全 5 エンジン (`proteus`, `proteus --no-jit`, `proteus --mode=eval`, `proteus-cng`, `proteus-cng --pure-aot`) `PASS`
- **FFI・マルチバックエンド・静的ゲート**:
  - `test_polyglot_f1_f2`: `16/16 unit + 9/9 E2E PASS`（Group 4 `IEEE754_FFI_OK`）
  - `test_dual_mode_sld`: `18/18 unit + 17/17 E2E PASS`
  - `test_backend_5way_diff`: `24/24 + 5/5 negative self-tests PASS`
  - `check_scheme_no_diff`: `0 diff lines`（`runtime_smoke` + `arith_control`, baseline `e1406b9`）
  - `verify_zero_gauche` / `lint_sexpr` (`698` files) / `test_lint_sexpr` (`27` tests) / `verify_wasm_stubs_parity` / `verify_symtab_collisions` (`0` collisions) / `test_r7rs_traceability` (`200 .sld`, `86 .scm`) / `verify_kernel_boundary`: 全て `PASS`
  - 注記: `test_lvn` L169 `(fixnum? (+ a b)) -> #t` は初期コミット `7c97d3f` 由来の既知乖離（`060_lvn.scm` が `+` を `number` 型付け）で本 Issue 対象外。
- **Wasm・Playground・公開クレーム**:
  - `build/proteus-codegen-preview.wasm`: `7,259,061 B` (`6.92 MiB <= 7.10 MiB` 予算内、`test_proteus_codegen_preview_wasm_e2e` 5/5 PASS)
  - `scripts/build_playground_assets.sh` 再同期完了（`scheme=7,376,166 B`, `mini_rules=7,006 B`, `discount=5,578 B`, `net=4,297,319 B`, `c99=6,336,139 B`）
  - `test_playground_site_e2e`: `4/4 PASS`（`#1247` フルマトリクス 35/35 runs, 23/23 compiles, 15/15 C99 previews, 25/25 HTTP 200）
  - `verify_public_claims.py --sync` / `verify_public_claims.py` / `verify_pages_site.py`: `PASS`
