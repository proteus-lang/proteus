---
ID: 1291
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] Polyglot Phase F1+F2: (define-foreign) / (import-c) 解放および薄い外部 .sld C バインディング基盤（静的 LTO 優先・オプトイン動的リンク分離） (ID: 1291)

## 1. 概要 / Summary
[DSN-33-14](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)（§3・§7.1 **Phase F1 + F2**）に基づき、完了済み Phase F0-a/b/c（[#1268](./1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md) / [#1269](./1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md) / [#1270](./1270-polyglot-f0c-split-c99-frontend-sources.md)）の上へ **Route 2（実務 FFI ルート）** を実装した。

1. **Phase F1（`(define-foreign ...)` / `%call-foreign` 透過・ABI 拡張・Wasm32 統一 LIR 直接呼出）**:
   - Scheme フロントエンド各パス（`010_library`, `011_polyglot_ffi`, `025_top_level`, `050_cp0`, `070_anf`, `080_annotator`）で `(define-foreign ...)` および `%call-foreign` を正規特殊形式として透過させる。
   - [124_lir_call_abi.scm](../../../../src/lir/124_lir_call_abi.scm) / [calling_convention.scm](../../../../src/core/calling_convention.scm) を拡張し、`bool` / `i8..u64`（`bignum` 含む範囲検査付き） / `f32` / `f64`（Proteus `#(proteus-flonum-tag <micros>)` 相互変換） / `cstr`（`tagged - 3`） / `(callback #f)` 限定 `bytevector` ゼロコピー `bv-slice`（`tagged + 1`） / 型付き `(ptr <tag>)` / SysV 構造体値渡し（16B 分割・`sret` / `stack-i64`）に対応する。
   - [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm) で `%c-call` / `%call-foreign` の対象がマージ済みモジュール内関数である場合に直接 Wasm `call` へ降格させ、既存 0/4-import ホワイトリストを維持する。
2. **Phase F2（`(import-c "foo.h" ...)` ヘッダ直接インポート・構造体アクセサ/`enum` 自動生成）**:
   - [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm)（ブラウザ Wasm バンドル肥大化防止のため `010_library.scm` / `025_top_level.scm` から物理分離し `WASM_COMPILER_FRONTEND_SRCS` から除外＋スタブ化）にボックス化フック `*polyglot-c99-parse-header-hook*` 等を設け、`C99_PARSE_SEMA_SOURCES` / `C99_LOWER_SOURCES` を既にリンク済みの `bin/proteus-cc`（[c_driver.scm](../../../../src/driver/c_driver.scm)）で `.scm` + `.c` ポリグロット統一 LIR LTO ビルドを実行する。
   - [sema.scm](../../../../src/frontends/c99/sema.scm) / [type_layout.scm](../../../../src/frontends/c99/type_layout.scm) の `c99-extract-polyglot-header-meta` を通し、手書き FFI 宣言ゼロで関数プロトタイプ・`enum` 定数・完全構造体レコード（`make-S`, `S?`, `S-f`, `S-f-set!`）および `(define-foreign ...)` ラッパを自動生成する。
3. **Zero-libc 単一バイナリ保全（静的 LTO 優先・オプトイン動的リンク分離）**:
   - 主系は `(sources "foo.c")` による統一 LIR LTO および静的 `.a` / `.o` リンクとする。
   - 動的共有ライブラリ連携（`(library "libfoo.so")` / `-l` 動的リンク）は既定無効の明示オプトイン `--dynamic` に厳密隔離し、未指定時は `POLYGLOT-DYN-001` で Fail-Closed 拒否する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出ファクトリ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)（§3, §5.1, §6, §7.1 Phase F1/F2）
- 前提 Issue（完了済み）:
  - [Issue #1268 (Polyglot F0-a: %lir-program アクセサ・%func 属性・マージャ拡張)](./1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)
  - [Issue #1269 (Polyglot F0-b: LIR・バックエンド関数単位ディスパッチ)](./1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)
  - [Issue #1270 (Polyglot F0-c: C99 フロントエンド 2 層分離)](./1270-polyglot-f0c-split-c99-frontend-sources.md)
- 後続 Issue:
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約)](../../1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [010_library.scm](../../../../src/frontends/scheme/010_library.scm)（`(define-foreign ...)` 名前抽出、ライブラリレベル／トップレベル `(import-c ...)` ディスパッチ）
- [x] [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm)（`010_library.scm`/`025_top_level.scm` から分離: `*polyglot-c99-parse-header-hook*`・収集ボックス群・`expand-import-c-form`・`expand-define-foreign`・`%df-norm-type`［DJB2 `"u8"`/`"sz"` 衝突耐性］・`polyglot-expand-define-foreign-forms`・`polyglot-expand-define-foreign-with-helpers`）
- [x] [025_top_level.scm](../../../../src/frontends/scheme/025_top_level.scm)（`rewrite-top-level` から `polyglot-expand-define-foreign-with-helpers` へ委譲）
- [x] [050_cp0.scm](../../../../src/frontends/scheme/050_cp0.scm) / [070_anf.scm](../../../../src/frontends/scheme/070_anf.scm) / [080_annotator.scm](../../../../src/frontends/scheme/080_annotator.scm)（`%call-foreign` 副作用認識・quote spec 保全・ANF 引数評価順序保全）
- [x] [primitives.scm](../../../../src/core/primitives.scm) / [calling_convention.scm](../../../../src/core/calling_convention.scm)（`%call-foreign` / `%bv-ref-f64/f32` / `%bv-set-f64!/f32!` 登録、`f32-micros`/`f64-micros`/`stack-i64` ABI 配置）
- [x] [124_lir_call_abi.scm](../../../../src/lir/124_lir_call_abi.scm) / [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)（`bool`/`i8..u64`［`bignum` 含む］/`f32`/`f64`［`micros` 相互変換］/`cstr`［`tagged - 3`］/`bv-slice`［`tagged + 1`］/`(ptr <tag>)`/`(struct <size> <class1> [<class2>])` 16B 分割 ＆ `sret` / `stack-i64`）
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)（マージ済みモジュール内 C 関数への `%c-call` / `%call-foreign` 直接 Wasm `call` 化、0/4-import ホワイトリスト維持）
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm) / [type_layout.scm](../../../../src/frontends/c99/type_layout.scm)（`enum` 定数一覧＋`c99-classify-sysv-aggregate` 結果を含む `c99-extract-polyglot-header-meta` 追加）
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) / [sbi.scm](../../../../src/core/sbi.scm)（フック・メタ抽出・`polyglot-expand-define-foreign-forms` エクスポート、統一 LIR マージ時の `(callback #f)` 静的コールグラフ検査 `POLYGLOT-CB-001`）
- [x] [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm)（`--dynamic` オプトイン隔離 `POLYGLOT-DYN-001`、`.scm` + `.c` 統一 LIR LTO ビルド［`--target=elf` / `--target=wasm` / `--target=wasm-js`］、`stdlib-link-reachable-forms` 前の `define-foreign` 展開、`PROTEUS_LIB_PATH` フック、`*polyglot-c99-parse-header-hook*` 配線）
- [x] [sources.mk](../../../../mk/sources.mk) / [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm) / [wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm)（`011_polyglot_ffi.scm` をブラウザ Wasm から除外し `< 7.50 MiB` / `< 10 MiB` を維持）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile) / [ci.yml](../../../../.github/workflows/ci.yml)（`test_polyglot_f1_f2` 追加）
- [x] 新規: `examples/polyglot/proteus/example/{vec_math.h,vec_math.c,vec_math.sld}`（カーネル外参照外部 `.sld` 薄い C バインディング実装）、`tests/backend/test_polyglot_f1_f2.scm`、`tests/backend/test_polyglot_f1_f2.sh`

---

## 4. セキュリティ脅威モデル ＆ 品質制約 / Security Threat Model & Constraints

| CWE / 制約 | 脅威・リスク | 対策方針 |
| :--- | :--- | :--- |
| **CWE-20** | 不正 ABI 指定・不正 `callback` 値・未対応型指定・未知オプション | `(abi sysv-abi)`・`(callback #t\|#f)`・対応型リストを厳格ホワイトリスト検証し、違反時は Fail-Closed エラーとする。 |
| **CWE-22** | `(import-c "../../etc/passwd")`、`include-dirs`、`sources` によるパス脱出 | 正規化前の NUL・バックスラッシュ・`..` セグメントおよび許可ディレクトリ境界外参照を拒否する（`diagnostic-safe-output-path?` 同等契約）。 |
| **CWE-94 / CWE-116** | C シンボル名・接頭辞・`library` 名経由のアセンブラ／識別子注入 | C シンボル名を `^[a-zA-Z_][a-zA-Z0-9_]*$` に制限し、接頭辞・生成識別子をサニタイズする。 |
| **CWE-125 / CWE-787** | `bytevector` スライス `(ptr, len)` 長不整合、`sret` 構造体バッファ不足 | スライス長 `0 <= len <= (bytevector-length bv)` を境界検査し、`sret` / 値渡し領域は `c99-compute-struct-layout!` の厳密サイズで確保する。 |
| **CWE-190 / CWE-681** | 整数切捨て・負値→符号なし変換・`bignum` 範囲外 | `i8..i64` / `u8..u64` ごとに事前範囲検査を行い、範囲外時は **`FFI-RANGE-001`** で R7RS 例外を送出する。 |
| **CWE-416** | Moving GC 移動後の生ポインタ参照（`(callback #t)` または `(callback #f)` 契約違反） | `(callback #t)` 下での生 `bytevector` / 文字列ポインタ渡しはコンパイル時に **`FFI-CALLBACK-001`** で Fail-Closed 拒否。統一 LIR マージ時は `(callback #f)` 対象から `(lang scheme)` 関数への逆呼出経路を静的コールグラフ検査し、到達時は **`POLYGLOT-CB-001`** でビルドエラーとする。 |
| **CWE-704** | 型付き foreign pointer の型混同 | foreign pointer を `#(%foreign-ptr <tag> <addr>)` でラップし、境界通過時に `<tag>` 一致検査（不一致時は **`FFI-TAG-001`**）。`#f` ⇄ `NULL` を正規化する。 |
| **Zero-libc 境界** | 既定の `-static` 単一バイナリへの動的リンク混入 | `(library "libfoo.so")` や動的 `-l` リンクは明示 `--dynamic` 指定時のみ許可し、未指定時は **`POLYGLOT-DYN-001`** で Fail-Closed 拒否する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1291-polyglot-f1-f2-import-c-external-sld`

### Step 5.1: C99 ヘッダメタ抽出拡張（`sema.scm` / `type_layout.scm`）
- `sema.scm`: `enum` 定数名→整数値 alist を `*c99-sema-enum-consts*` で収集し `ext-meta`（`enum-consts` / `fn-protos`）へ出力。
- `type_layout.scm`: `(c99-extract-polyglot-header-meta typed-unit)` を新設。

### Step 5.2: Scheme フロントエンド透過 ＆ `011_polyglot_ffi.scm` 分離
- `011_polyglot_ffi.scm` に `*polyglot-c99-parse-header-hook*`・`expand-import-c-form`・`expand-define-foreign`・`%df-norm-type`（DJB2 `"u8"`/`"sz"` 衝突回避）・`polyglot-expand-define-foreign-forms`・`polyglot-expand-define-foreign-with-helpers` を集約。
- `WASM_COMPILER_FRONTEND_SRCS` から除外し、`wasm_codegen_preview_stubs.scm` / `wasm_compiler_stubs.scm` に最小スタブを配置。

### Step 5.3: LIR Call ABI ＆ Flonum/Struct マーシャリング拡張
- `calling_convention.scm` / `124_lir_call_abi.scm` / `129_lir_primitives.scm`:
  - `bool` (`#f=47`/`#t=111`)、`i8..u32`、`i64/u64` (`raw-u64-bv`/`out-u64-bv`)、`f32/f64` (`f32-micros`/`f64-micros` による Proteus `#(proteus-flonum-tag <micros>)` ⇄ IEEE-754 相互変換)、`cstr` (`tagged - 3`)、`bv-slice` (`tagged + 1`)、`tagged-ptr`、16B 分割 SSE/GPR 構造体、`MEMORY` クラス (`stack-i64`) + `sret`。

### Step 5.4: Wasm32 統一 LIR 直接呼出 ＆ 静的コールグラフ検証
- `170b_wasm_isel.scm`: `%wasm-ctx-fn-idx` 一致時に直接 Wasm `call` へ降格（0/4-import 維持）。
- `sbi.scm`: `sbi-verify-polyglot-no-callback!`（`POLYGLOT-CB-001`）。

### Step 5.5: ドライバ統合 ＆ `--dynamic` オプトイン隔離
- `driver.scm` / `c_driver.scm`: `--dynamic`、`--target=elf` / `wasm` / `wasm-js`、`PROTEUS_LIB_PATH`、`%c-drv-parse-header-meta`、`%c-drv-compile-polyglot-unified`。
- 非 Wasm ターゲットでは `stdlib-link-reachable-forms` の直前に `polyglot-expand-define-foreign-forms` を呼び出し、`u64`/`i64` ガードの `bignum` 対応述語を確実にリンク（スタンドアロン 0-import `--target=wasm` は非適用）。

### Step 5.6: 参照外部 `.sld` ラッパー・テスト・CI ゲート統合
- `examples/polyglot/proteus/example/{vec_math.h,vec_math.c,vec_math.sld}`（`..` パスゼロ配置）
- `tests/backend/test_polyglot_f1_f2.scm` / `tests/backend/test_polyglot_f1_f2.sh`
- `mk/test_compiler.mk` / `Makefile` / `.github/workflows/ci.yml`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_polyglot_f1_f2` が単体・E2E（`(define-foreign ...)`・`(import-c ...)`・`bool`/`i8..u64`/`bignum`/`f32`/`f64`/`cstr`/`bv-slice`/構造体 16B & `sret`/`enum` の Native ELF64 + Wasm32 単一モジュール実行、参照外部 `.sld` ロード）で全件 PASS すること
- [x] CWE-22 / CWE-190（`FFI-RANGE-001`） / CWE-704（`FFI-TAG-001`） / CWE-416（`FFI-CALLBACK-001` + `POLYGLOT-CB-001`） / `POLYGLOT-DYN-001` の全負例テストが Fail-Closed で PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity check_scheme_no_diff`（0 diff）が全件 PASS すること
- [x] `make verify_compiler_kernel_boundary verify_kernel_boundary test_polyglot_dispatch test_c99_parse_sema_standalone test_backend_opcode_conformance` が全件 PASS すること
- [x] `make test_proteus_codegen_preview_wasm_e2e`（`< 7.50 MiB`）および `make test_proteus_compiler_wasm_e2e`（`< 10 MiB`, `4 imports`）が PASS すること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2 == stage3` ビット完全一致・対象変更ファイルの `SAST-SELFHOST-*` 新規警告 0 件）および `make -j2 jit cng vm proteus-cc` が PASS すること
- [x] [ci.yml](../../../../.github/workflows/ci.yml) に `test_polyglot_f1_f2` が組み込まれ YAML 構文検証が PASS すること

---

## 7. 検証結果（2026-12-27）

- **3-Stage セルフホスティング不動点 (`JOBS=2 ./bootstrap.sh && make -j2 jit cng vm proteus-cc`)**:
  - `stage2-modular == stage3-modular`（全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` ビット完全一致）
  - SHA-256: `6070d116721f23fd41df1ac2ee26d2610a1ba77adabf3ac4d1333ebe9ce80a18`
  - バイナリサイズ: `bin/proteus-boot` `11,838,680 B` / `bin/proteus` `25,710,128 B` / `bin/proteus-cc` `19,656,656 B` / `bin/proteus-vm` `9,906,472 B`
  - 変更対象ファイルの `SAST-SELFHOST-*` 新規警告: `0` 件
- **Polyglot Phase F1+F2 (`make test_polyglot_f1_f2`)**:
  - Unit: **`16 passed, 0 failed`**
  - E2E: **`PASS=8 FAIL=0`**（`g1 define-foreign ELF64`: `#t #f 42 10000000000000000042 10.0 7 -1 100`、`g2 import-c external .sld ELF64`: `1 42 10000000000000000007 11.0 4.0,6.0 100 15 5`、`g2 unified LIR Wasm32 (0 imports)`: `82`、`FFI-RANGE-001`/`FFI-TAG-001`/`CWE-22`/`FFI-CALLBACK-001`/`POLYGLOT-DYN-001` 全件 Fail-Closed 拒否）
- **Wasm E2E ＆ サイズバジェット（`011_polyglot_ffi.scm` 分離後）**:
  - `test_proteus_codegen_preview_wasm_e2e`: **`5/5` PASS**（`7,831,079 B` / **`7.47 MiB < 7.50 MiB`**, `imports=4`）
  - `test_proteus_compiler_wasm_e2e`: **`12/12` PASS**（`9,851,869 B` / **`9.40 MiB < 10.00 MiB`**, `imports=4`）
  - `build/proteus-cc.wasm`: `6,602,269 B`（`6.30 MiB`）
- **静的・境界・回帰品質ゲート**:
  - `verify_zero_gauche`: PASS / `lint_sexpr`: **`695`** file(s) balanced / `test_lint_sexpr`: **`27`** PASS
  - `test_r7rs_traceability`: **`199`** `.sld` / **`86`** `.scm` 100% PASS
  - `verify_wasm_stubs_parity`: `19` / `27` / `3` stubs + `11` slim passes PASS
  - `check_scheme_no_diff`: **`0 diff`**（baseline=`04cfd55`）
  - `verify_compiler_kernel_boundary` / `verify_kernel_boundary`: **`nm zero-embed: 0`** PASS
  - `test_polyglot_dispatch`: **`39/39`** PASS / `test_c99_parse_sema_standalone`: **`16/16`** PASS / `test_backend_opcode_conformance`: **`9/9 + 3/3`**（`x86_64 115/120`, `c 111/120`, `wasm 103/120`, `aarch64 111/120`, `scheme 111/120`）
  - `test_scheme_backend_s15`: **`21/21 + 39/39`** PASS / `test_c_derived_sld_factory`: **`36/36`** PASS
  - `python3 scripts/verify_public_claims.py --sync` & `.github/workflows/ci.yml` YAML 構文検証: PASS
