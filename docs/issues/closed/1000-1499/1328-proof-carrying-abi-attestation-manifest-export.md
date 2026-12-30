---
ID: 1328
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Proof-Carrying ABI マニフェスト（SAST / Axiom PCO 検証証明書同梱輸出 `.proteus-attestation.json`） (ID: 1328)

## 1. 概要 / Summary

Proteus の Self-SAST ルールエンジン（[sast.scm](../../../src/core/sast.scm)）および Axiom Proof-Carrying Optimization 封印基盤（[proof_verifier.scm](../../../src/axiom/proof_verifier.scm)）の検証結果を、共有ライブラリ・オブジェクト・Wasm モジュール納品時の機械可読な証跡として同梱出力するため、`proteus export --emit-attestation` による決定論的 **`<mod>.proteus-attestation.json`**（SLSA / in-toto 互換）とオフライン検証コマンド `proteus verify-attestation` を実装した。

あわせて、テスト `[5/6]` で検出した [sast.scm](../../../src/core/sast.scm) の不正な 1〜3 要素 `%proof-seal` フォームに対する無限再帰バグ（CWE-835 / CWE-400）を Scheme / C99 AST の両 walker で修正した。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1311 (PCO 自動発行↔消費 E2E パイプライン)](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [sast.scm](../../../src/core/sast.scm) / [proof_verifier.scm](../../../src/axiom/proof_verifier.scm)
- 関連 Issue:
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ `--target=obj` 輸出)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1336 (Wasm Component Model WIT 輸出)](../../1336-wasm-component-model-wit-export-target.md)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants

1. **Fail-Closed 証跡発行**: `--self-sast` 無効・SAST 違反（`sast-violation-count > 0`）・`proof-error-count > 0`・偽造封印（`PROOF-CWE-807` / `AXIOM-MEETS-003`）のいずれかが検出された場合は証跡 JSON の生成を拒否し非ゼロ終了する。
2. **決定論・再現ビルド互換**: RFC 8259 JSON の全オブジェクトキーを辞書順固定し、壁時計タイムスタンプ・ホスト絶対パス・乱数を一切含めない（2 回独立ビルドでバイト完全一致）。
3. **JSON エスケープ＆CWE-22**: 全文字列を RFC 8259 準拠エスケープし、成果物・証跡パスを `%driver-safe-export-path?` で検証。
4. **オフライン検証**: `proteus verify-attestation` は純粋 Scheme SHA-256（`sbi-sha256-bytevector`）・厳密 JSON パーサ・ELF64/Wasm32 バイナリインスペクタのみで完結し、外部ツール・ネットワーク不要。
5. **CWE-835 / CWE-400 防御修正**: [sast.scm](../../../src/core/sast.scm) の `%proof-seal` 検査で `(eq? (proof-seal-inner node) node)` となる不正 `<4` 要素フォームの無限再帰を防止。
6. **Wasm 予算保護（`+0 B`）**: 新規 [export_attestation.scm](../../../src/backends/common/export_attestation.scm) は `BACKEND_MULTI_TOOLS_PASSES` のみに登録し、`build/proteus-codegen-preview.wasm` は `7,469,544 B`（`7.12 MiB < 7.50 MiB`・`+0 B`）を維持。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [export_attestation.scm](../../../src/backends/common/export_attestation.scm)（新規：正規化 JSON シリアライザ・厳密 JSON パーサ・ELF64/Wasm32 インスペクタ・証跡生成器・オフライン検証器）
- [x] [sources.mk](../../../mk/sources.mk)（`BACKEND_MULTI_TOOLS_PASSES` 登録）
- [x] [compiler_entry.scm](../../../src/driver/entries/compiler_entry.scm)（`export_attestation.scm` include）
- [x] [module_header.scm](../../../src/core/module_header.scm)（`proof-forged-seal-count`, `sast-forged-seal-count`, `sast-audit-summary`, `export-attestation-*` export）
- [x] [proof_verifier.scm](../../../src/axiom/proof_verifier.scm)（`*proof-forged-seal-count*` 集計）
- [x] [sast.scm](../../../src/core/sast.scm)（`*sast-forged-seal-count*` / `sast-audit-summary` 追加 ＆ 不正 `%proof-seal` 無限再帰修正）
- [x] [jit.scm](../../../src/driver/jit.scm)（`verify-attestation` / `verify attestation` ディスパッチ）
- [x] [driver.scm](../../../src/driver/driver.scm)（`--emit-attestation`, `--attestation-out`, `--verify-attestation`、全 5 ターゲット配線）
- [x] [examples/export/README.md](../../../examples/export/README.md)（利用手順追記）
- [x] [test_compiler.mk](../../../mk/test_compiler.mk) / [Makefile](../../../Makefile) / [ci.yml](../../../.github/workflows/ci.yml)（`test_export_attestation` 登録・CI 接続）
- [x] [test_export_attestation.sh](../../../tests/backend/test_export_attestation.sh)（新規 6 グループ E2E）

---

## 5. 実装内容と検証結果 / Implementation & Verification

Target Branch: `feat/1328-proof-carrying-abi-attestation-manifest`

- **Full 3-stage `./bootstrap.sh`**: `stage2-modular == stage3-modular` ビット完全一致（`bin/proteus-boot` `14,696,312 B`、SHA-256 `d08067b6e9c6f151a60f79db1e6fc697ff38380ffef287875043d8138e2730d1`）
- **`make -j4 jit cng vm` & `python3 scripts/verify_public_claims.py --sync`**: PASS
- **`make wasm-codegen-preview`**: `7,469,544 B`（`7.12 MiB < 7.50 MiB`・**`+0 B`**）
- **`bash .githooks/pre-commit`**: PASS（Zero Gauche、758 S-expr ファイル、202 `.sld` / 86 `.scm` R7RS トレーサビリティ、Wasm スタブ一致、17/17 module headers、128 Markdown ファイル 0 エラー）
- **`SKIP_STATIC_GATES=1 make test_fast`**: PASS（`check_scheme_no_diff`: 0 diff）
- **`make test_export_attestation`**: 6/6 PASS（`c-lib`/`shared`/`obj`/`wasm-via-c`/`wasm` 全 5 経路生成＆オフライン検証、2 回ビルド完全一致、1 バイト改ざん＋5 種ポリシー改ざん拒否、SAST 無効/違反拒否、4 要素＆不正 3 要素偽造 `%proof-seal` 拒否 `PROOF-CWE-807`、CWE-22 拒否）
- **`make test_export_bindings_e2e`**: 6/6 PASS
- **`make test_shared_lib_packaging`**: 6/6 PASS
- **`make test_c_lib_ffi_e2e`**: 6/6 PASS
- **`make test_native_obj_export_mode2`**: PASS
- **`make test_proteus_codegen_preview_wasm_e2e`**: 7/7 PASS
- **`make test_verify_regression`**: 73/73 PASS

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `c-lib` / `shared` / `obj` / `wasm-via-c` / `wasm` の全 5 経路で決定論的な `.proteus-attestation.json` が生成され、同一入力 2 回ビルドでバイト完全一致すること
- [x] `proteus verify-attestation` が正常成果物を PASS し、改ざんバイナリ・SAST 違反・偽造封印（`PROOF-CWE-807`）・CWE-22 パスをすべて Fail-Closed で拒否すること
- [x] `proteus-codegen-preview.wasm` への影響が `+0 B`（`< 7.50 MiB`）であり、`bash .githooks/pre-commit`、`./bootstrap.sh`（`stage2 == stage3`）、`SKIP_STATIC_GATES=1 make test_fast` がすべて PASS すること
