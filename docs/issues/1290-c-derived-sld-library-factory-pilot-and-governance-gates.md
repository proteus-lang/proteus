---
ID: 1290
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] C 由来外部 .sld ライブラリ量産パイプライン（Route 1）パイロット実証＆供給網・カーネル境界ガバナンスゲート (ID: 1290)

## 1. 概要 / Summary
`--target=scheme-lib`（[Issue #1289](./closed/1000-1499/1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)）を用いて純粋な C ライブラリ資産を外部 `.sld` ライブラリへ再現可能に変換する **Route 1 量産パイプライン（ライブラリファクトリ）** を構築し、OS 依存の薄い純粋 C ライブラリ 3 本でパイロット実証する。

- **パイロット対象（純粋 C 3 本）**: 暗号ハッシュ（`sha256` / CRC 系）、軽量圧縮（`miniz` / LZ4 系コーデック）、およびコンパクトな JSON パーサ等の OS 非依存 C ライブラリを選定し、コンパイラカーネル外の外部 `.sld`（例: `lib/contrib/` 配下または外部ライブラリ検索パス）として配置する。
- **供給網・再現性ガバナンス**: 既存の [third_party_cache.sh](../../scripts/third_party_cache.sh) を再利用し、上流 URL・バージョン・SHA-256・SPDX ライセンス・ビルドフラグを固定したマニフェストで管理する（CWE-494 ハッシュ検証、CWE-22 パス制限、`PROTEUS_OFFLINE=1` オフライン再ビルド完結）。
- **変換前安全性＆差動オラクル**: 生成前／生成時に `proteus-cc --sanitize-bounds`（Shadow Memory 境界・UAF 検査）で上流 C テストベクタを検証し、GCC ネイティブ実行・生成 `.sld` の Proteus（AOT/VM）実行・外部 R7RS 処理系実行の 3 者で出力完全一致を確認する。
- **カーネル境界・ブートストラップ不変性**: ライブラリ追加がコンパイラカーネルや 3 段階ブートストラップ不動点に影響しないことを `make verify_compiler_kernel_boundary` / `make verify_kernel_boundary` / `make check_scheme_no_diff` / `./bootstrap.sh` で継続検証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 実行可能形式意味論・参照 VM ＆ 翻訳検証設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提 Issue:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](./closed/1000-1499/1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](./closed/1000-1499/1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)
  - [Issue #1283 (共通サードパーティキャッシュ＆オフラインテスト完結化)](./closed/1000-1499/1283-c99-opt-level-differential-fuzzing-and-offline-test-reproducibility.md)
- 後続 Issue:
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約)](./1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [third_party_cache.sh](../../scripts/third_party_cache.sh)
- [ ] `scripts/gen_c_derived_sld.sh`（新規生成・検証スクリプト）
- [ ] `lib/contrib/`（パイロット外部 `.sld` ライブラリ配置先候補）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1290-c-derived-sld-library-factory-pilot`

> （`polish-issue` フェーズで詳細化予定）

1. 固定 SHA-256・SPDX ライセンス・ビルドフラグを記述するマニフェスト形式を定め、`scripts/third_party_cache.sh` 経由で `PROTEUS_OFFLINE=1` 再現ビルドに対応する。
2. `scripts/gen_c_derived_sld.sh` を整備し、対象 C ライブラリに対して `proteus-cc --sanitize-bounds` 事前検査 → `--target=scheme-lib` 変換 → `lint_sexpr` 検証 → 決定論的出力確認を一貫実行できるようにする。
3. ハッシュ・軽量圧縮・JSON パーサの 3 本をパイロット変換し、GCC ネイティブ結果と `.sld` 実行結果（Proteus AOT/VM・外部 R7RS）の差動テストを整備する。
4. カーネル境界・`.ubc` / `.ucng` キャッシュロード・`check_scheme_no_diff`・`./bootstrap.sh` 不動点の非干渉ゲートを接続する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 純粋 C パイロット 3 本が固定 SHA-256・SPDX マニフェスト管理下で外部 `.sld` へ再現可能に変換・配置されること（`PROTEUS_OFFLINE=1` 含む）
- [ ] 変換前 `proteus-cc --sanitize-bounds` で違反 0 件、かつ GCC vs 生成 `.sld`（Proteus AOT/VM・外部 R7RS）の差動テストが 100% PASS すること
- [ ] `make verify_compiler_kernel_boundary`、`make verify_kernel_boundary`、`make lint_sexpr`、`.ubc` / `.ucng` キャッシュテスト、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
