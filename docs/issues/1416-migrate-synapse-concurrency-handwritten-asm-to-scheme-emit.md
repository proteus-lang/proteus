---
ID: 1416
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Synapse 並行ランタイム手書きアセンブリ（src/runtime/concurrency/*.s 5 本）の Scheme アセンブリ生成／LIR 統合移行 (ID: 1416)

## 1. 概要 / Summary
現在、`src/` 配下で唯一残っている非 Scheme 実行コードは Synapse 並行ランタイムの手書きアセンブリ `.s` 5 ファイル（合計 4,235 行）である：
- `src/runtime/concurrency/context.s`（973L）
- `src/runtime/concurrency/context_aarch64.s`（1,126L）
- `src/runtime/concurrency/futex.s`（396L）
- `src/runtime/concurrency/io_uring.s`（1,032L）
- `src/runtime/concurrency/thread.s`（708L）

これらを既存の Scheme バックエンド／アセンブラ（Pass 144a / 154a）または LIR インラインアセンブリ生成へ段階的に移行し、`src/` の 100% Pure Scheme 化を達成する。コンテキストスイッチ・syscall ABI は極めてシビアなため、比較的小規模なモジュールから慎重に検証しながら移行する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [src/runtime/concurrency/context.s](../../src/runtime/concurrency/context.s)
  - [src/runtime/concurrency/context_aarch64.s](../../src/runtime/concurrency/context_aarch64.s)
  - [src/runtime/concurrency/futex.s](../../src/runtime/concurrency/futex.s)
  - [src/runtime/concurrency/io_uring.s](../../src/runtime/concurrency/io_uring.s)
  - [src/runtime/concurrency/thread.s](../../src/runtime/concurrency/thread.s)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/runtime/concurrency/context.s](../../src/runtime/concurrency/context.s)（973L）
- [ ] [src/runtime/concurrency/context_aarch64.s](../../src/runtime/concurrency/context_aarch64.s)（1,126L）
- [ ] [src/runtime/concurrency/futex.s](../../src/runtime/concurrency/futex.s)（396L）
- [ ] [src/runtime/concurrency/io_uring.s](../../src/runtime/concurrency/io_uring.s)（1,032L）
- [ ] [src/runtime/concurrency/thread.s](../../src/runtime/concurrency/thread.s)（708L）
- [ ] [src/runtime/concurrency/context.scm](../../src/runtime/concurrency/context.scm)
- [ ] [src/runtime/concurrency/futex.scm](../../src/runtime/concurrency/futex.scm)
- [ ] [src/runtime/concurrency/io_uring.scm](../../src/runtime/concurrency/io_uring.scm)
- [ ] [src/runtime/concurrency/osal.scm](../../src/runtime/concurrency/osal.scm)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/sources.mk](../../mk/sources.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1416-migrate-synapse-concurrency-handwritten-asm-to-scheme-emit`

1. （`/polish-issue` にて各 `.s` ファイルのエクスポートシンボル・callee-saved レジスタ規約・16B スタックアラインメント・`clone`/`futex`/`io_uring` syscall ABI・AArch64 パリティ要件を棚卸しし、サブフェーズ分割と生成方式（Pass 144a/154a 直接 emit vs LIR インライン asm）を確定する。）
2. 移行順序案: `futex.s`（396L） → `thread.s`（708L） → `io_uring.s`（1,032L） → `context.s`（973L） / `context_aarch64.s`（1,126L）。
3. 各段階で既存 `.s` 出力・実行結果・MT-GC 安定性・マイクロベンチマークとの差分を検証し、完了後に手書き `.s` ファイルを撤去する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 移行対象 5 ファイルが Scheme 生成コードへ置換され、callee-saved レジスタ保存・16B スタックアラインメント・syscall ABI（x86-64 / AArch64）が完全に維持されていること
- [ ] 全並行・MT-GC・`io_uring`・AArch64 QEMU テストおよびベンチマーク回帰 0（`test_verify_regression`）を満たすこと
- [ ] `./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）がすべて PASS すること
