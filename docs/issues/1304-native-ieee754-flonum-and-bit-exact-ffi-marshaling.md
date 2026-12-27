---
ID: 1304
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Scheme ランタイムのネイティブ IEEE-754 ボックス化 f64 表現統一 ＆ FFI ビット完全往復マーシャリング (ID: 1304)

## 1. 概要 / Summary
Proteus の Scheme ランタイムは非正確数を `#(proteus-flonum-tag <micros>)`（`1e6` 倍の固定小数点）で表現しているため、`#1291` の FFI（`f32` / `f64`）および数値計算では小数 6 桁超・極小値（`1e-12`）・極大値（`> 1e12`）・`NaN`・`±Inf`・`-0.0` をビット完全には往復できない。

既存 x86-64 バックエンドにある `%bitcast-f64-to-i64` / `%bitcast-i64-to-f64` 等を活かし、ネイティブ IEEE-754 ボックス化 `double` 表現への統一（および段階的な bit-exact FFI マーシャリング整備）を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI と Wasm Export Factory 設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1291 (Polyglot Phase F1+F2: define-foreign / import-c / 外部 .sld FFI)](./closed/1000-1499/1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [math.scm](../../lib/core/math.scm)
- [ ] [printer.scm](../../lib/core/printer.scm)
- [ ] [string.scm](../../lib/core/string.scm)
- [ ] [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm)
- [ ] [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1304-native-ieee754-flonum-and-ffi`

> （`polish-issue` フェーズで詳細化予定）

1. IEEE-754 ビット完全ボックス化 flonum の内部表現・GC スキャン互換・`display`/`write`/`number->string`・`lib/core/math.scm` の整合設計を確定する。
2. 必要に応じ当面 FFI / 数値計算向けの bit-exact `f64` bytevector 変換プリミティブを先行導入し、`011_polyglot_ffi.scm` / `124_lir_call_abi.scm` から `1e6` micros スケーリングの損失的変換を除去する。
3. 小数 15 桁精度・極小値（subnormal / `1e-12`）・極大値（`> 1e12`）・`NaN`・`±Inf`・`-0.0` の往復テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `f64` / `f32` の FFI 往復で 15 桁精度・極小/極大値・`NaN`・`±Inf`・`-0.0` がビット完全一致すること
- [ ] `test_r7rs_aot`、`test_r7rs_jit_cng`、`test_polyglot_f1_f2`、`test_backend_5way_diff` が PASS すること
- [ ] `./bootstrap.sh`（3-stage 不動点 `stage2 == stage3`）および `make check_scheme_no_diff`（0 diff）が PASS すること
