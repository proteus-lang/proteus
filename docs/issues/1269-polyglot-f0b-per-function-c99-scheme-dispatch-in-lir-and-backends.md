---
ID: 1269
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Polyglot Interop Phase F0-b: LIR 最適化・バックエンドにおける c99?/c-tu 判定の関数単位ディスパッチ化 (ID: 1269)

## 1. 概要 / Summary
[DSN-33-50](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md) の前提基盤として、現在 TU 全体のグローバルフラグに依存している `lir-body-scheme-lir?`（`*lir-c99-mode*`）、x86-64 バックエンド群の `(eq? (car *backend-gc-mode*) 'c-tu)`、および `*c-backend-c-tu*` を、最適化ロジック本体を書き換えずに「関数反復ループ入口での `%func` メタデータに応じた動的切替」へ集約する。これにより単一 `%lir-program` 内に Scheme 関数と C99 関数が混在しても相互干渉せず正しくコンパイルできるようにする。

※ 依存 Issue: [Issue #1268](./1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（§5.4, §7.1）
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect・ABI ＆ 多重バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1268](./1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm)
- [ ] [133b_lir_liveness_forward.scm](../../src/lir/133b_lir_liveness_forward.scm)
- [ ] [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)
- [ ] [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [ ] [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm)
- [ ] [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [tests/passes/](../../tests/passes/)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1269-polyglot-f0b-per-function-c99-dispatch`

1. （`polish-issue` で詳細化）LIR 最適化パス群の関数反復ループ境界で `%func` の `(lang scheme|c99)` / `(abi ...)` を参照して `*lir-c99-mode*` を動的に保存・切替・復元するヘルパー導入。
2. （`polish-issue` で詳細化）x86-64 / C / Wasm32 バックエンドの `c-tu` / `*c-backend-c-tu*` 参照を関数単位ディスパッチヘルパーへ接続。
3. （`polish-issue` で詳細化）Scheme 関数＋C99 関数が同一 `%lir-program` に混在するテストで誤適用ゼロを検証。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] `make check_scheme_no_diff` が 0 差分かつ `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
