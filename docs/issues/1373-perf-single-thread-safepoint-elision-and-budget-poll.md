---
ID: 1373
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 単一スレッド時 Safepoint ポーリング自動消去 ＆ 並行時コールドアウトライン化・予算カウンタ（dec + jz）最適化 (ID: 1373)

## 1. 概要 / Summary
実コード監査の結果、[140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（L703〜715）の `%safepoint-poll` はすでに `mfence` を廃して `cmp byte ptr [rip + proteus_safepoint_flag], 0; je done` へ軽量化されているものの、なお以下の非効率が残っている。

1. **単一スレッド非並行ビルドでの不要注入**: Synapse 並行ランタイム／マルチスレッド GC を一切使わないスタンドアロンバイナリや単一スレッド実行ファイルでも、ループ・関数境界に 5 命令（`cmp` / `je` / `sub rsp` / `call` / `add rsp`）のポーリング列が残存し、分岐予測器スロットとコード密度を消費している。
2. **並行時のスローパスインライン展開**: 並行モード時でも `sub rsp` / `call proteus_safepoint_slow_trampoline` / `add rsp` がホットループ直下に展開され、L1 I-Cache 密度を下げている（また、共有フラグ読取の代わりにスレッドローカル予算カウンタ `dec + jz` を使う選択肢が未整備）。

本 Issue では、単一スレッド確定ビルドでの Safepoint ポーリング完全消去と、並行時のスローパス・コールドアウトライン化／予算カウンタモードを実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
  - [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- 連携 Issue:
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ マルチスレッド STW GC)](./closed/1000-1499/1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)
  - [Issue #1378 (スローパス共有トランポリン集約・コードサイズ圧縮)](./closed/1000-1499/1378-size-slowpath-trampoline-outlining-p2align-and-short-imm-encoding.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [150a_aarch64_isel.scm](../../src/backends/aarch64/150a_aarch64_isel.scm)
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/concurrency/test_safepoint_elision_and_budget.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1373-safepoint-elision-and-budget-poll`

> （`polish-issue` フェーズで詳細化予定）

1. 並行プリミティブ（Synapse スレッド／プリエンプション／マルチスレッド GC）を一切参照しない単一スレッドプログラムでは、`--safepoint-mode=auto` 時に `%safepoint-poll` を 0 命令へ安全に消去する（並行コードや `--safepoint-mode=flag|budget` 明示時は確実に維持）。
2. 並行モードでは、ホットパス側を `cmp byte ptr [rip + proteus_safepoint_flag], 0; jne cold_stub`（2 命令）または予算カウンタ `dec reg/mem; jz cold_stub` のみとし、スタック調整＋コール部分を `.text.cold` 側へアウトライン化する。
3. プリエンプション割り込み・タイムスライス停止テストおよびホットループベンチマークで安全性と速度向上を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 単一スレッド確定プログラムで `%safepoint-poll` 命令が 0 バイトへ消去され、ループ性能・コードサイズが改善すること
- [ ] 並行モード（`flag` および `budget`）でスローパスがコールド領域へ隔離され、Synapse プリエンプション／GC セーフポイントテストが 100% PASS すること
- [ ] `make test_concurrency`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
