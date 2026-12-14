---
ID: 1120
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 Step 2-2: SRFI 18 互換 M:1 グリーンスレッド（VM ファイバ / AOT マイクロスタック GC ルート連携）＆ 動的状態タスクローカル化 (ID: 1120)

## 1. 概要 / Summary
[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 2（Step 2-2）として、現行のシングルスレッド STW コピー GC（[lib/core/gc.scm](../../lib/core/gc.scm)）と衝突せずに「1 接続＝1 スレッド」の同期的な TCP / HTTP ハンドラ記述を可能にする **M:1 グリーンスレッド（SRFI 18 互換 API）** を実装する。あわせて `current-*-port`, `make-parameter`, `dynamic-wind`, 例外ハンドラチェーンのタスクローカル化と `-EAGAIN` 時 `epoll` 自動パークを実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.6 / §5.2 / §7.3](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-37 Synapse 二面並行処理ランタイム設計書](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [ファーストクラス継続 & dynamic-wind 技術仕様書](../spec_continuations_and_unwind.md)
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/port.scm](../../lib/core/port.scm)
- [ ] [lib/core/parameter.scm](../../lib/core/parameter.scm)
- [ ] [lib/core/continuation.scm](../../lib/core/continuation.scm)
- [ ] [lib/core/exception.scm](../../lib/core/exception.scm)
- [ ] [lib/core/gc.scm](../../lib/core/gc.scm)
- [ ] [src/runtime/concurrency/context.scm](../../src/runtime/concurrency/context.scm)
- [ ] [src/vm/bytecode_vm.scm](../../src/vm/bytecode_vm.scm)
- [ ] [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md)
- [ ] `lib/srfi/18.sld`（新規予定）
- [ ] `tests/srfi/test_srfi_18.scm`（新規予定）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] AOT 実行系で休止中の Synapse マイクロスタック群が [lib/core/gc.scm](../../lib/core/gc.scm) のルートスキャン対象に登録され、GC 後にポインタ破損が起きないこと
- [ ] [src/vm/bytecode_vm.scm](../../src/vm/bytecode_vm.scm) に VM ネイティブファイバ（`call/cc` の `eval` フォールバック非依存の軽量退避・再開）が実装されること
- [ ] `current-*-port`, `make-parameter`, `dynamic-wind`（`*proteus-wind-cell*`）, 例外ハンドラチェーンがグリーンスレッドごとに独立分離されること
- [ ] SRFI 18 互換 API（`make-thread`, `thread-start!`, `thread-yield!`, `thread-sleep!`, `thread-join!`, `make-mutex`, `mutex-lock!`, `mutex-unlock!`）および `-EAGAIN` 時 `epoll` 自動パークが動作し、1,000+ 並列ファイバ＋GC ストレス試験を通過すること
