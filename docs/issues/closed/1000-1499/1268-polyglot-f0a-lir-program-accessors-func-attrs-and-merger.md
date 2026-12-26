---
ID: 1268
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Polyglot Interop Phase F0-a: `%lir-program` 正規アクセサ SSOT 化・`%func` 言語/ABI 属性導入および `sbi-merge-lir-modules` 拡張 (ID: 1268)

## 1. 概要 / Summary
[DSN-33-50](../../../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（C99 ↔ Scheme シームレス双方向連携、§5.4・§7.1）の前提基盤として、統一 Typed Machine LIR 層における以下の 3 つの構造的課題を解消した。

1. **可変長 `%lir-program` への位置決め打ちアクセス**:
   - Scheme 側の `%lir-program` が 5 要素 `(strings stackmaps %lir-functions %lir-main)` であるのに対し、C99 側（[lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)）は条件付き `(data ...)` と末尾 `MetaClause`（`weak-fns`, `weak-data`, `aliases`, `top-asm`）を含む 6 要素以上の可変長構造を生成する。
   - [sbi.scm](../../../../src/core/sbi.scm) の `(list-ref prog 1..4)` および [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm) の位置決め打ち `caddr` / `cadddr` / `(list-ref fn-form 4)` を正規アクセサ / `assq` ベースへ置換した。
2. **`%lir-function` / `%lir-main` の言語・ABI 属性欠如と再構築時の欠落**:
   - 後続の F0-b（[#1269](../../1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)）の関数単位ディスパッチや Tier 2 混在 LIR 結合に向けて、各関数へオプション属性（`(lang scheme|c99)` / `(abi scheme-fast|sysv-abi)` / `(no-callback #t|#f)`）を導入した。
   - [nanopass_meta.scm](../../../../src/core/nanopass_meta.scm)・[131_lower_managed_dialect.scm](../../../../src/lir/131_lower_managed_dialect.scm)・[132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm)・[c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) の再構築時に末尾の属性句および `MetaClause` が欠落しないよう修正した。
3. **`sbi-merge-lir-modules` の C99 セクション・衝突解決未対応**:
   - `sbi-merge-lir-modules`（[sbi.scm](../../../../src/core/sbi.scm)）を拡張し、`(data ...)`・`weak-fns`・`weak-data`・`aliases`・`top-asm` を weak/strong 解決・衝突時 Fail-Closed 拒否付きでマージ可能にした。また `sbi-merge-assoc-by-key` を symbol/string 両対応に修正した。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../../../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（§5.4, §7.1）
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect・ABI ＆ 多重バックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 兄弟 Issue（Phase F0 事前再編成）:
  - [Issue #1269 (F0-b: LIR・バックエンドの `c99?`/`c-tu` 関数単位ディスパッチ化)](../../1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)
  - [Issue #1270 (F0-c: `mk/sources.mk` C99 フロントエンド 2 層分離)](../../1270-polyglot-f0c-split-c99-frontend-sources.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm) — `FuncAttr` スキーマ追加、`%lir-program` / `%lir-function` / `%lir-main` 正規アクセサ・コンストラクタ SSOT 定義（32 公開シンボル）
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) — `%lir-valid-func-attrs?` 検証追加、`validate-lir-general` のアクセサ化
- [x] [130_lir.scm](../../../../src/lir/130_lir.scm) — Scheme 生成 LIR の既定属性省略互換と `check_scheme_no_diff` 0 差分を確認（無改変）
- [x] [131_lower_managed_dialect.scm](../../../../src/lir/131_lower_managed_dialect.scm) — `lower-managed-function` / `lower-managed-main` / `lower-managed-dialect` での属性・`MetaClause` 保持
- [x] [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm) — `%mir-lower-fn-or-main` での属性保持
- [x] [sbi.scm](../../../../src/core/sbi.scm) — `sbi-merge-lir-modules` のアクセサ化・`(data ...)` / `MetaClause` マージ・weak/strong 解決・衝突検出
- [x] [nanopass_meta.scm](../../../../src/core/nanopass_meta.scm) — `nanopass-optimize-function-body` / `nanopass-optimize-main-body` の末尾属性保持（`lir_lang.scm` 非依存）
- [x] [module_header.scm](../../../../src/core/module_header.scm) — 新規 32 シンボルの外部識別子登録
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) — 同上（`proteus-cc` 側ビルド用）
- [x] [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) — `%c99-lower-function` で `(lang c99) (abi sysv-abi)` 付与
- [x] [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) — `c99-braun-ssa-transform-fn` での属性保持
- [x] [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) — `lir-make-program` / `lir-build-meta-clauses` への切替
- [x] [c_runtime_builtins.scm](../../../../lib/core/c_runtime_builtins.scm) — `make-c99-builtin-{setjmp,longjmp,san-trap}-lir` への `(lang c99) (abi sysv-abi)` 付与
- [x] [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm) — `lir-vm-load!` の位置決め打ち `caddr`/`cadddr`/`list-ref` を `assq` 化
- [x] [test_lir_verifier.scm](../../../../tests/lir/test_lir_verifier.scm) — Group 10（`10.1`〜`10.17`）追加
- [x] [test_ir_serialization.scm](../../../../tests/compiler/test_ir_serialization.scm) — Group 7（`7.1a`〜`7.1j`, `7.2a`〜`7.2c`）追加
- [x] [bin/proteus-boot](../../../../bin/proteus-boot) & public claim sync（`README.md`, `SECURITY.md`, `site/index.html`, `benchmarks/VERIFIED_MANIFEST.md`）

---

## 4. セキュリティ脅威分析と不変条件 / Security Threat Model & Invariants

| 脅威 / リスク | 想定シナリオ | 対策・不変条件 |
| :--- | :--- | :--- |
| **CWE-20**（不正 IR / 属性インジェクション） | 未知の関数属性タグ・重複属性・不正な `lang`/`abi`/`no-callback` 値を持つ `.sbi` や手組み LIR | `lir-valid-function?` / `lir-valid-main?` でホワイトリスト検証（`lang` ∈ `'(scheme c99)`、`abi` ∈ `'(scheme-fast sysv-abi)`、`no-callback` ∈ `boolean?`）。未知句・重複句は Fail-Closed 拒否 |
| **CWE-704**（型混同 / 静的データ・シンボル衝突） | 異なるモジュールの強い `(data ...)` ラベルや `aliases` エントリが暗黙に上書きされる | `sbi-merge-lir-modules` にて、強 vs 強の不一致な `(data ...)` / `aliases` 定義は `sbi-error!` で Fail-Closed 停止。強 vs 弱は ELF 標準どおり強を優先し `weak-fns` / `weak-data` から昇格シンボルを除去 |
| **モジュール依存順序・循環依存** | `src/core/nanopass_meta.scm`（`COMPILER_BASE_CORE`）から `src/lir/lir_lang.scm`（`LIR_CORE_PASSES`）を呼んで循環・未定義参照が起きる | `nanopass_meta.scm` はローカル `assq` / `map` で末尾属性を保持し `lir_lang.scm` に依存しない。`sbi.scm`（`COMPILER_BASE_RUNTIME`）が呼ぶ 32 シンボルは `module_header.scm` と `c_driver_module_header.scm` に登録済み |
| **非干渉性・後方互換性（Zero Regression）** | 属性追加で既存 Scheme テストの `equal?` や `make check_scheme_no_diff` が壊れる | `FuncAttr` は `(body inst ...)` の後ろ（末尾 `fa ...`）に配置し既存インデックス 0..4 を不変に保持。未指定時は `(lang scheme)` / `(abi scheme-fast)` / `(no-callback #f)` を既定とし、`130_lir.scm` は既定値省略を維持 |
| **自己ホスト規約** | `scripts/lint_sexpr.scm` 違反（3 引数以上 `+`/`*`、第一級 `car`/`cdr`） | 全変更コードが `make lint_sexpr`（672 ファイル）および `test_lint_sexpr`（27 テスト）を PASS |

---

## 5. 実装内容 / Summary of Changes
Target Branch: `refactor/1268-polyglot-f0a-lir-accessors-and-merger`

1. **`src/lir/lir_lang.scm`**: `FuncAttr`（`(lang x)`, `(abi x)`, `(no-callback bool_val)`）を `L_lir_core` の `FunctionDecl` / `MainDecl` 末尾へ追加し、`%lir-program` / `%lir-function` / `%lir-main` の SSOT アクセサ・コンストラクタ群（32 シンボル）を実装。
2. **`src/core/module_header.scm` / `src/core/c_driver_module_header.scm`**: 追加 32 シンボルを `%declare-extern-identifiers` へ登録。
3. **`src/lir/lir_verifier.scm`**: `%lir-valid-func-attrs?` で値ドメイン・重複・未知句を Fail-Closed 検査し、`validate-lir-general` を `lir-program-*` アクセサ化。
4. **`src/core/nanopass_meta.scm` / `src/lir/131_lower_managed_dialect.scm` / `src/lir/132_lir_braun_ssa.scm` / `src/vm/lir_interpreter.scm`**: 末尾 `FuncAttr` と `MetaClause` を全変換パスで保持し、`lir-vm-load!` の位置決め打ちを `assq` へ置換。
5. **`src/frontends/c99/{c99_lower_abi,c99_lower_mir,lower_to_lir}.scm` / `lib/core/c_runtime_builtins.scm`**: C99 関数およびビルトインへ `(lang c99) (abi sysv-abi)` を付与し、`lir-make-program` / `lir-func-with-body` へ移行。
6. **`src/core/sbi.scm`**: `sbi-coerce-lir-program` / `sbi-key->string` / `sbi-merge-data-entries` / `sbi-merge-func-entries` / `sbi-merge-aliases` / `sbi-merge-symbol-set` を実装し、`sbi-merge-lir-modules` をアクセサベース＆C99 セクション完全結合（weak/strong 解決・衝突時 `sbi-error!`）へ拡張。
7. **`tests/lir/test_lir_verifier.scm` / `tests/compiler/test_ir_serialization.scm`**: Group 10（`FuncAttr` 正常/異常・各パス保持）および Group 7（Scheme + C99 混在マージ・weak/strong 解決・衝突 Fail-Closed・LIR VM 実行）を追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm) に `%lir-program` / `%lir-function` / `%lir-main` 正規アクセサ・コンストラクタ SSOT 群が実装され、[module_header.scm](../../../../src/core/module_header.scm)・[c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) に登録されていること
- [x] [sbi.scm](../../../../src/core/sbi.scm) と [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm) から `%lir-program` / `%lir-function` への位置決め打ち `list-ref` / `caddr` / `cadddr` が排除されていること
- [x] `FuncAttr`（`(lang scheme|c99)`, `(abi scheme-fast|sysv-abi)`, `(no-callback #t|#f)`）が [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) で Fail-Closed 検証され、C99 降格・ビルトインから付与され、Scheme 既定値が省略互換のまま維持され、全対象 LIR パスで欠落なく保持されること
- [x] `sbi-merge-lir-modules` が `(data ...)`・`weak-fns`・`weak-data`・`aliases`・`top-asm` を weak/strong 解決および衝突時 Fail-Closed 拒否付きで結合できること
- [x] 全品質ゲートを検証済み（下表参照）

---

## 7. 検証結果 / Verification Results
| ゲート / 成果物 | 結果 |
| :--- | :--- |
| `./bootstrap.sh` | **PASS**（全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・ELF `stage2-modular == stage3-modular` ビット完全一致） |
| `bin/proteus-boot` | `11,059,392 B` / SHA-256 `da4dc29fe0a0d78e42fbfb689e5c20524ccfc3fda067d6e8a2b7b5466ececc06` |
| `make -j4 jit cng vm proteus-cc` | **PASS**（4 バイナリ全ビルド成功） |
| `make test_lir_verifier` | **PASS**（`79/79`、Group 10 `10.1`〜`10.17` 含む） |
| `make test_ir_serialization` | **PASS**（`83/83`、Group 7 `7.1a`〜`7.1j`・`7.2a`〜`7.2c` 含む） |
| `make test_nanopass` | **PASS**（`313 + 48 = 361` テスト） |
| `make test_lir_dialect_separation` | **PASS**（ALL TESTS PASSED） |
| `make test_c99_int_lowering` / `test_c99_setjmp_longjmp` / `test_c99_pch_opt` / `test_c99_lir_vm_checked` | **PASS**（`72/72` / `23/23` + shell E2E / `28/28 + 18/18` / `43/43`） |
| `make check_scheme_no_diff` | **PASS**（0 diff lines across 2 Scheme suites） |
| `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity` | **PASS**（`672` ファイル・`27` lint テスト・`196 .sld` + `86 .scm`） |
| `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check` | **PASS**（`da4dc29fe0a0...`, `11,059,392 B`） |
| `make test_passes`（`test_all_passes`） | Pass 000〜133 全 PASS（Pass 120 `26/26`, 123 `5/5`, 124 `21/21`, 125 `17/17`, 126 `15/15`, 127 `11/11`, 128 `16/16`, 129 `19/19`, 130 `55/55`, 131 `11/11`, 132 `15/15`, 133 `79/79`）。Pass 140 の `inline_asm_fn opts out and retains per-call sub rsp, 24` 1 件はコミット `953b891`（#1243 `x86-inline-asm-safe-for-hoist?` による `"nop"` ホイスト許可）由来の既存不整合（本 Issue スコープ外・無改変） |
