---
ID: 1475
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 分割コンパイル SBI 経由の全クロスモジュール `__direct` アリティ伝播 (ID: 1475)

## 1. 概要 / Summary
Issue #1470（Phase 2）にてモジュール内固定引数関数および標準ライブラリ 35 関数の `__direct` 化により全直接呼出の **83.7%（72,097 / 86,166 件）** から `mov eax, N` とランタイム arity 検査を除去した。残る **14,069 件（16.3%）** は `proteus_fn_emit` / `proteus_fn_ast_has_span_p` 等のコンパイラ内部モジュール間直接呼出であり、現在は通常エントリ経由のままである。

分割コンパイル用の SBI メタデータ（`build/meta/compiler_env.sbi` / `interp_*_env.sbi`）に固定引数トップレベル関数の `(func-label . expected-arity*4)` マップを自動記録・読込する仕組みを導入することで、手書きホワイトリストに依存せずクロスモジュール直接呼出のほぼ 100% を `__direct` 化し、バイナリサイズ（推定 `-70 KB`）とコンパイル速度をさらに改善する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 関連 Issue: [1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md](closed/1000-1499/1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sbi.scm](../../src/core/sbi.scm)（SBI スキーマへの固定引数 `fixed-arities` テーブル追加・後方互換読込）
- [ ] [gen_interp_sbi.scm](../../scripts/gen_interp_sbi.scm) / [mk/bootstrap.mk](../../mk/bootstrap.mk)（モジュール SBI 生成時の固定引数トップレベル関数アリティ収集）
- [ ] [140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm)（SBI 由来アリティマップの `*x86-fixed-arity-map*` 反映・手書きリストの縮退または統合）
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（CNG JIT slab モードおよびローカル再定義シャドウの安全性維持）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細化 -->
Target Branch: `feat/1475-sbi-cross-module-direct-entry-arity-propagation`

1. TBD

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで詳細化 -->
- [ ] TBD
