---
ID: 1478
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 内蔵 ELF64 リンカの `proteus_symtab_sec` ソート出力 ＆ 二分探索による起動時シードレス化 (ID: 1478)

## 1. 概要 / Summary
Issue #1470（Phase 2）にて `proteus_symtab_sec` を全 19 モジュール横断で重複排除（`14,089 → 6,283` ユニーク）したが、ランタイム起動時の初回シンボル検索（`symbol->string` / `string->symbol`）では依然として `%seed-static-symtab-once!` が全 6,283 エントリを線形スキャンし、ヒープ上に `*static-sym-buckets*`（16,384 バケット＋6,283 コンスセル）を構築している。

内蔵 ELF64 リンカ（`elf64_builder.scm`）の重複排除直後に `proteus_symtab_sec` の 16B レコードを `sym_id` 昇順でソートして出力し、`lib/core/string.scm` および `proteus_find_symbol_str` 側を $O(\log N)$ 二分探索へ切り替えることで、起動時シード時間と初期ヒープ消費を削減し、短命 CLI 実行およびコンパイラ起動を高速化する（ソート済みフラグまたはフォールバック付きで GNU `ld` 互換性を維持）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 関連 Issue: [1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md](closed/1000-1499/1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（`proteus_symtab_sec` の全オブジェクト一括重複排除・`sym_id` 昇順ソート出力・リロケーション追従）
- [ ] [lib/core/string.scm](../../lib/core/string.scm)（`%seed-static-symtab-once!` の遅延／不要化、ソート済み `proteus_symtab_sec` に対する $O(\log N)$ 二分探索ルックアップ、未ソート時 GNU `ld` フォールバック）
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（`proteus_find_symbol_str` の高速化検討）
- [ ] [test_symbol_hash_collision.sh](../../tests/compiler/test_symbol_hash_collision.sh)（衝突監査・ソート不変条件・起動時間ベンチ検証）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細化 -->
Target Branch: `feat/1478-sorted-static-symtab-binary-search-and-zero-seed-startup`

1. TBD

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで詳細化 -->
- [ ] TBD
