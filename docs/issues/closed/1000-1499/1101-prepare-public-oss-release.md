---
ID: 1101
種別: Release / Documentation
優先度: High
ステータス: Closed
完了日: 2026-12-13
---

# [RELEASE] OSS 一般公開準備（MIT LICENSE・CI 刷新・`proteus-boot` 透明性確保・全リンク＆既知テスト修正・履歴整理） (ID: 1101)

## 1. 概要 / Summary
`develop` ブランチの OSS 一般公開に向けて、MIT `LICENSE`・`CONTRIBUTING.md`・`SECURITY.md` の新設、GitHub Actions CI（`ci.yml` / `os_matrix.yml`）の拡充、`bin/proteus-boot` の透明性確保と CI アーティファクト生成化、全アクティブ文書リンク切れ 0 件化、`make -C proteus` 統一、既知テスト失敗 2 件の修正、3段階固定点再構築、空ディレクトリ 5 件の削除、および `develop` 履歴の単一コミット統合を完了した。

---

## 2. 実施内容 / Implemented Changes
1. **ライセンス ＆ コミュニティ文書追加**:
   - `LICENSE`（MIT License, Copyright (c) 2026 IKE Tohru）を追加。
   - `CONTRIBUTING.md` および `SECURITY.md`（脆弱性報告、`bin/proteus-boot` SHA-256 `8544465a3b45f1f275fdf8220baf8867a7c2fc458820bf159ed16e5a7a4d3b40`、`./bootstrap.sh --with-gosh` 再構築、CI シード配布・将来同梱廃止方針）を新設。
   - `README.md`・`docs/guide_bootstrap.md`・`docs/processes/MNG-01-document_ledger.md` を更新。
2. **GitHub Actions CI 更新 (`.github/workflows/`)**:
   - `ci.yml`・`os_matrix.yml` のトリガを `[ main, develop ]` へ拡張。
   - `ci.yml` に `verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `test_verify_regression`, `.githooks/pre-commit`, `test_passes`, `test_r7rs_bytevector_ports`, `check_scheme_no_diff` および `proteus-boot-linux-x86_64` シードバイナリ＋`.sha256` アーティファクト生成・アップロードを追加。
3. **ドキュメントリンク ＆ コマンド統一**:
   - `docs/designs/`, `docs/`, `docs/benchmarks/`, `docs/issues/` 配下のアクティブ Markdown リンク切れ 1,126 箇所以上を Phase 3 実パス／バケットへ修正しリンク切れ 0 件を達成。
   - `make -C proteus` 残存表記（75 箇所）を `make` へ統一し、`README.md` の `src/workbench/` 等を修正。
4. **既知の既存テスト失敗 2 件修正 ＆ ブートストラップ**:
   - `tests/r7rs/test_r7rs_bytevector_ports.scm` 106 行目の余剰 `)` を削除。
   - `src/backends/c/160_backend_c.scm`（`c-sanitize-label`）のプレフィックスを `proteus_` へ統一（`test_130_lir` Group 10 解消）。
   - `./bootstrap.sh` で全 14 モジュール・`proteus_stdlib`・`stage2-modular == stage3-modular` ビット完全一致を確認し、`bin/proteus-boot` を更新・`make -j4 jit cng vm` を再ビルド。
5. **空ディレクトリ削除 ＆ 単一コミット統合**:
   - `frontend_c/`, `jit/`, `peg/`, `runtime/`, `workbench/` を削除し、`develop` ブランチを 1 コミットへ統合。

---

## 3. 検証結果 / Verification Results
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability test_verify_regression`: PASS
- `make test_r7rs_bytevector_ports`: PASS
- `make test_passes`: 1,035/1,035（1:1 Nanopass）+ 159/159 PASS（Pass 130 Group 10 含む）
- `make test_c` ＆ `make check_scheme_no_diff`: PASS（0 diff）
- `./bootstrap.sh`: Stage 2 == Stage 3 完全一致（`bin/proteus-boot` SHA-256: `8544465a3b45f1f275fdf8220baf8867a7c2fc458820bf159ed16e5a7a4d3b40`）
- `bash .githooks/pre-commit`: PASS
- CLI バイナリ検証 (`proteus`, `proteus-cng`, `proteus-vm` が `42` 出力): PASS
- 全アクティブ `.md` リンク切れ 0 件・`make -C proteus` 残存 0 件・空ディレクトリ削除確認
