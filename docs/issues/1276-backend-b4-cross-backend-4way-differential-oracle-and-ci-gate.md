---
ID: 1276
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Backend Phase B4: 4 系統クロスバックエンド差動オラクル（LIR VM / x86-64 / C / AArch64）＆ CI 常設化 (ID: 1276)

## 1. 概要 / Summary
現在 `.github/workflows/ci.yml` で未実行の AArch64 および小規模スモーク止まりの Portable C を継続的に検証するため、同一の Scheme・C99・混在 Polyglot LIR コーパスを **LIR 参照 VM（`<lir-vm>`）/ x86-64 ELF64 / Portable C（GCC・Clang + UBSan）/ AArch64（`qemu-aarch64`）** の 4 系統で一括実行し、出力・終了コード一致を自動突合する差動オラクルハーネスを構築し CI ゲートへ統合する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5, §6.4, §7）
  - [DSN-33-42 LIR 実行可能形式意味論・参照 VM ＆ 翻訳検証アーキテクチャ設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [tests/backend/](../../tests/backend/)（4 系統差動オラクルハーネス新設）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [test_suites.mk](../../mk/test_suites.mk)
- [ ] [Makefile](../../Makefile)
- [ ] [ci.yml](../../.github/workflows/ci.yml)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1276-backend-b4-4way-differential-oracle-and-ci`

1. （`polish-issue` で詳細化）Scheme / C99 / 混在 Polyglot LIR コーパスを 4 系統（`<lir-vm>`, x86-64 ELF64, Portable C + UBSan, `qemu-aarch64`）で実行・突合する統一差動テストハーネスを実装する。
2. （`polish-issue` で詳細化）`.github/workflows/ci.yml` に AArch64 単体・ELF E2E および 4 系統差動検証ジョブを常設化する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] 4 系統差動オラクルが 100% 一致し、CI ワークフロー YAML 検証および該当ジョブが PASS すること
