---
ID: 1376
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] 並行サーバ（M2 w=4, c=1000）低フットプリント化（接続バッファ 1KiB 遅延拡張・task-context / atomic-box 遅延確保・Nursery 調整・CoW 汚染防止） (ID: 1376)

## 1. 概要 / Summary
並行 HTTP サーバベンチマーク（M2 `w=4, c=1000`）における Peak RSS が現在 **96〜128 MiB** に達しており、Rust / Go 水準（十数〜数十 MiB 台）との差が大きい。

実コード監査により、M:N スレッド化（[Issue #1377](../../1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)）の前段で即効性の高いメモリ浪費要因が正確に特定された：
1. **接続ごとの固定大バッファ＆ `fd-leftovers` 連結コスト**（[http_impl.scm](../../../../lib/proteus/net/http_impl.scm):7-12, 235-254, 1405-1455）：
   - `%http-make-conn-arena` は接続ごとに `*http-arena-read-cap* = 8448 B`（`*http-max-header-bytes* = 8192` + 256）の `read-bv` を即座に確保している。
   - epoll データプレーン（:1405-1455）は共有 `read-bv` を使うが、`'need-more` 時に `bytevector-copy` / `bytevector-append` で `fd-leftovers` を生成・拡大するため、1,000 接続の断片化受信で割付・コピーが膨らみやすい。
2. **`<task-context>` の実装場所と補助確保**（重要監査結果：`<task-context>` は `context.scm` ではなく **[channel.scm](../../../../src/runtime/concurrency/channel.scm):138** に定義、`acquire-task-context!` は **:514**）：
   - `meta-box` の中身は既に `ensure-task-meta!`（:169）で遅延確保されているが、`meta-box` 自体（`<atomic-box>`）は `make-task-context` 時に先行割付されており、`acquire-task-context!` プール・タスク生成・[context.scm](../../../../src/runtime/concurrency/context.scm):254 の `<coroutine-context>` スタック確保サイズと合わせて見直す余地がある。
3. **ワーカー GC プロファイルの初期サイズと prefork CoW 汚染**（[160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm):866 / [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm):78 / [gc.scm](../../../../lib/core/gc.scm):182-247）：
   - 現行の既定は `n_size = 4 MiB` / `m_size = 64 MiB`、`PROTEUS_GC_PROFILE=server` は **`n_size = 16 MiB` / `m_size = 256 MiB`** をワーカープロセスごとに設定している。`low-rss` プロファイルまたは `PROTEUS_NURSERY_KB` / `PROTEUS_MATURE_MB` による明示チューニングと、fork 前静的領域コンパクション・書込み抑止による CoW 分離防止が未整備。

本 Issue ではこれら 3 点を改善し、M2 `w=4, c=1000` の Peak RSS を大幅に圧縮する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)
  - [channel.scm](../../../../src/runtime/concurrency/channel.scm)
  - [context.scm](../../../../src/runtime/concurrency/context.scm)
  - [scheduler.scm](../../../../src/runtime/concurrency/scheduler.scm)
  - [gc.scm](../../../../lib/core/gc.scm)
  - [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
  - [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
  - [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)
- 連携 Issue:
  - [Issue #1374 (AVX2 バイト走査 ＆ http-static-responder キャッシュ)](../../1374-perf-avx2-byte-scan-and-http-static-responder-cache.md)
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ マルチスレッド STW GC)](../../1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)

---

## 3. 脅威モデルと設計制約 / Threat Model & Constraints
| 観点 / 脅威 | CWE / 制約 | 防御設計 |
| :--- | :--- | :--- |
| **ヘッダ・ボディサイズ超過 DoS** | CWE-400 | 遅延拡張でも `*http-max-header-bytes* = 8192`・`*http-max-header-lines* = 128`・`*http-max-body-bytes*` の厳格上限（431 / 413 応答）を維持し、`fd-leftovers` の無制限 `bytevector-append` を拒否する。 |
| **プール返却後のバッファ残存・情報漏洩** | CWE-200 / CWE-416 | Keep-Alive アイドル遷移やプール返却時にバッファ有効長をリセットし、前接続のヘッダ／ボディ断片が次接続へ露出しないよう境界チェックを厳守。 |
| **環境変数チューニング値の整数オーバーフロー** | CWE-190 / CWE-400 | `PROTEUS_NURSERY_KB` / `PROTEUS_MATURE_MB` 導入時は上下限クランプ（負値・過大値・非数字の拒否）を適用し、安全既定値へフォールバックする。 |
| **GC ストレス安全性・`0 diff`** | 必須ゲート | `PROTEUS_GC_STRESS=1` 下で `<task-context>` の `meta-box` 遅延生成（`atomic-cas!` 競合安全）や Nursery 縮小がメモリ破壊・リークを起こさないこと。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)（`%http-make-conn-arena` / `%http-read-head-arena!` 初期 1 KiB→2→4→8 KiB+256 段階拡張＋Keep-Alive アイドル時 1 KiB 縮小、epoll `fd-leftovers` 上限・単一コピー結合）
- [x] [channel.scm](../../../../src/runtime/concurrency/channel.scm)（`<task-context>` `meta-box` の遅延生成＋`*task-meta-init-lock*` 競合安全初期化、プール再利用時リセット）
- [x] [gc.scm](../../../../lib/core/gc.scm) / [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)（`low-rss` プロファイル追加、安全クランプ付き `PROTEUS_NURSERY_KB` / `PROTEUS_MATURE_MB`、`PROTEUS_GC_PROFILE=standard` / `server` 判別バグ修正）
- [x] [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)（既知不具合修正：8-bit `reg, imm8` ALU/cmp が 32-bit `83 /ext imm8` に誤エンコードされ `PROTEUS_GC_PROFILE=` が無視されていた問題を `80 /ext imm8` へ修正）
- [x] [test_http_low_rss_footprint.sh](../../../../tests/concurrency/test_http_low_rss_footprint.sh)（新規・22/22 + Group 5 5/5 PASS）
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk)（`test_http_low_rss_footprint` 登録）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1376-http-server-low-rss-footprint`

1. **Step 1 — HTTP 接続バッファ 1 KiB 遅延拡張 ＆ `fd-leftovers` 抑制 ([http_impl.scm](../../../../lib/proteus/net/http_impl.scm))**:
   - `%http-make-conn-arena` の初期 `read-bv` を `1024 B` へ縮小し、`%http-read-head-arena!` 内で収まらない場合のみ `1024 → 2048 → 4096 → *http-arena-read-cap* (8448)` へ段階拡張する。
   - Keep-Alive アイドル遷移時に拡張済みバッファを小型 1 KiB バッファへ戻し、アイドル接続常駐 RSS と前接続データ残存（CWE-200）を防止する。
   - epoll データプレーンの `'need-more` 連結に `*http-dp-max-leftover-bytes*` 上限付き単一コピー結合 `%http-dp-merge-bv` を適用し、431 / 413 応答を維持（CWE-400）。
2. **Step 2 — `<task-context>` / `atomic-box` 遅延確保 ([channel.scm](../../../../src/runtime/concurrency/channel.scm))**:
   - `<task-context>` の `meta-box`（`<atomic-box>`）を初回 `ensure-task-meta!` 呼び出し時まで `#f` のまま遅延割付（`*task-meta-init-lock*` 二重チェック CAS 保護）。
   - `%reset-task-context!` のプール再利用時は `meta-box` が確保済みなら `atomic-set! #f` で安全リセット。
3. **Step 3 — `low-rss` プロファイル ＆ 安全クランプ付き環境変数チューニング ([gc.scm](../../../../lib/core/gc.scm) / [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) / [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm))**:
   - `PROTEUS_GC_PROFILE=low-rss`（`512 KiB` Nursery / `8 MiB` Mature / `512 MiB` Max）および安全クランプ付き `PROTEUS_NURSERY_KB` (`[256..262144]`)・`PROTEUS_MATURE_MB` (`[4..4096]`) を実装。
   - 監査中に発見した `144a_x86_assembler.scm` の 8-bit `reg, imm8` エンコードバグ（`cmp al, 61` が `cmp eax, 61` となり `PROTEUS_GC_PROFILE=` が完全無視されていた問題）および `standard` が `server` に誤判定されるプレフィックスバグを根本修正。
4. **Step 4 — ベンチマーク ＆ 機能・ストレス検証**:
   - [test_http_low_rss_footprint.sh](../../../../tests/concurrency/test_http_low_rss_footprint.sh)（Groups 1–5、22/22 + 5/5 PASS）を作成・登録し、M2 `w=4, c=1000` の Peak RSS before/after を実測。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 1,000 同時 Keep-Alive 接続時の `w=4, c=1000` Peak RSS が大幅に削減されること（実測 before/after を記録）
- [x] 1 KiB 超ヘッダ・断片化受信・431 / 413 境界超過リクエスト・情報残存防止がすべて PASS すること
- [x] `PROTEUS_GC_PROFILE`（`standard` / `server` / `low-rss` / `compiler`）と安全クランプ付き環境変数チューニングが正確に機能すること
- [x] 新規 `tests/concurrency/test_http_low_rss_footprint.sh` および以下全ゲート PASS：
  - `bash .githooks/pre-commit`
  - `make test_http_alloc_and_date_cache test_m2_concurrent_http test_m2_multiworker_http`
  - `make test_concurrency`
  - `ALLOW_SCHEME_CODEGEN_DIFF=1 SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`
  - `./bootstrap.sh`（`stage2 == stage3` SHA-256 `735d8f06e7055730853e89c4c125d409009698bb2d134ff540a0b5e125f9352a`）＆ `make -j4 jit cng vm`

---

## 7. 実測結果 / Measured Results (M2 `w=4, c=1000`, `concurrent_http_server_aot`)
| ワークロード | `server` (`16 MiB` Nursery) | `default` (`4 MiB` Nursery) | `low-rss` (`512 KiB` Nursery) | 削減率 (`low-rss` vs `server`) |
| :--- | ---: | ---: | ---: | ---: |
| `GET /health` (15,000 reqs, 0 errs) | `33.63 MiB` | `33.63 MiB` | **`28.21 MiB`** | **−5.42 MiB (−16.1%)** |
| `GET /json` 割付負荷 (30,000 reqs, 0 errs) | `78.49 MiB` | — | **`23.78 MiB`** | **−54.71 MiB (−69.7% / 3.30×)** |

（ベースライン `GET /health` 3,000 reqs 時: `36.27 MiB`）

### 検証結果
- `test_http_low_rss_footprint`: `22/22` assertions + Group 5 `5/5` PASS
- `test_http_alloc_and_date_cache`: PASS（5 実行モード + AOT ELF + 3 Zero-Alloc E2E）
- `test_m2_concurrent_http`: PASS（AOT ELF, `proteus-vm`, `proteus-cng`, `proteus --mode=tiered`）
- `test_m2_multiworker_http`: PASS（全 5 実行エンジン）
- `test_concurrency`: PASS（`let_it_crash` 113/113, `supervisor` 203/203, `scheduler` 397/397, `links_monitors` 100/100, `task_mailbox` 83/83, `preemption` 102/102, `osal` 92/92）
- `test_verify_regression`: `73/73` assertions PASS
