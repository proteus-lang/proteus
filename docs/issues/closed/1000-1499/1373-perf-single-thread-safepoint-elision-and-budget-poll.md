---
ID: 1373
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] 単一スレッド時 Safepoint ポーリング自動消去 ＆ 並行時コールドアウトライン化・予算カウンタ（`dec + jle`）最適化 (ID: 1373)

## 1. 概要 / Summary（現状監査結果）
実コード監査により、現在の Safepoint ポーリング経路には以下の現状・課題が確認された。

1. **無条件の Safepoint 注入**: [pass_inject_safepoints.scm](../../../lib/proteus/synapse/passes/pass_inject_safepoints.scm) が `pass-synapse-inject-safepoints` として自動登録され、`no-safepoint` 宣言または `--disable-pass pass-synapse-inject-safepoints` が無い限り、関数／ラムダ冒頭およびループバックエッジに `(%synapse-safepoint-poll!)` を注入している。LIR 降格は [129_lir_primitives.scm](../../../src/lir/129_lir_primitives.scm)（L43）で `(%safepoint-poll)` に変換される。
2. **単一スレッドビルドでの残存オーバーヘッド ＆ x86-64 インライン展開**: [140a_x86_isel.scm](../../../src/backends/x86_64/140a_x86_isel.scm)（L770–781）は `mfence` を廃して軽量化済みだが、各ポーリング地点に以下 5 命令をインライン展開している。
   - `cmp byte ptr [rip + proteus_safepoint_flag], 0`
   - `je .L_sp_done_N`
   - `sub rsp, <shift>`
   - `call proteus_safepoint_slow_trampoline`
   - `add rsp, <shift>`
   一方、同じファイルでは `*x86-cold-asm-insts*`（L348、配置は [140c_x86_layout.scm](../../../src/backends/x86_64/140c_x86_layout.scm) L1156 / L1221 / L1266 / L1300）によるアロケーション／ライトバリアのスローパス退避（L881 / L952）が既に整備されており、`%safepoint-poll` のみ未対応のまま残っている。
3. **AArch64 インライン展開**: [150a_aarch64_isel.scm](../../../src/backends/aarch64/150a_aarch64_isel.scm)（L880–905）も各ポーリング地点で `adrp` / `add-lo12` / `ldarb` / `cbz` に加え、`stp`/`ldp` 退避と `bl proteus_fn__pctsynapse_safepoint_poll_excl` をインライン展開している。
4. **トランポリン ＆ `#1377` STW GC 連携**: [140e_x86_runtime_stubs.scm](../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（L432–441）の `proteus_safepoint_slow_trampoline` は全 14 GPR を保存し、`proteus_stw_state` を検査して `proteus_stw_park_worker` を呼び出した後、`fs:[48]`（`native-export-mode?` 時は `[proteus_gc_state + 272]`）から `r12` をリロードし、弱参照 `proteus_fn__pctsynapse_safepoint_poll_excl`（未リンク時は `#f`/`47` を返す no-op スタブ）を呼び出す。
5. **TLS スロット監査**: [thread.s](../../../src/runtime/concurrency/thread.s)（L291–299、`shl rax, 6` による 64B ストライド × 64 ワーカー）と [141_backend_x86_gc.scm](../../../src/backends/x86_64/141_backend_x86_gc.scm) の使用済みオフセットは以下。
   - `fs:[0]` = `worker_id`
   - `fs:[8]` = `tlab_base`
   - `fs:[16]` = `tlab_limit`
   - `fs:[24]` = `saved_rsp`
   - `fs:[32]` = `stack_base`
   - `fs:[40]` = `thread_state`
   - `fs:[48]` = `saved_r12`
   - **`fs:[56]` は同一 64B キャッシュライン内の未使用スロット**であり、TLS テーブル拡張や `#1377` との衝突なしでスレッドローカル予算カウンタとして利用可能。

本 Issue では、`--safepoint-mode=auto|flag|budget|off`（および `(!safepoint-mode <mode>)`）を導入し、単一スレッド確定ビルドでの 0 バイト消去、並行モードでの `*x86-cold-asm-insts*` コールドアウトライン化（ホットパス 2 命令）、および `fs:[56]` 予算カウンタモード（`dec qword ptr fs:[56]; jle cold_stub`）を実装した。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- 関連ソース:
  - [helpers.scm](../../../src/core/helpers.scm)
  - [module_header.scm](../../../src/core/module_header.scm)
  - [pass_inject_safepoints.scm](../../../lib/proteus/synapse/passes/pass_inject_safepoints.scm)
  - [129_lir_primitives.scm](../../../src/lir/129_lir_primitives.scm)
  - [131_lir_safepoint.scm](../../../src/lir/131_lir_safepoint.scm)
  - [140a_x86_isel.scm](../../../src/backends/x86_64/140a_x86_isel.scm)
  - [140c_x86_layout.scm](../../../src/backends/x86_64/140c_x86_layout.scm)
  - [140e_x86_runtime_stubs.scm](../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
  - [141_backend_x86_gc.scm](../../../src/backends/x86_64/141_backend_x86_gc.scm)
  - [150a_aarch64_isel.scm](../../../src/backends/aarch64/150a_aarch64_isel.scm)
  - [thread.s](../../../src/runtime/concurrency/thread.s)
  - [driver.scm](../../../src/driver/driver.scm)
- 連携 Issue:
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ マルチスレッド STW GC)](./1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)
  - [Issue #1378 (スローパス共有トランポリン集約・コードサイズ圧縮)](./1378-size-slowpath-trampoline-outlining-p2align-and-short-imm-encoding.md)

---

## 3. 脅威モデル ＆ セキュリティ不変条件 / Threat Model & Security Invariants

| 脅威 / CWE | リスク | 対策 / 不変条件 |
| :--- | :--- | :--- |
| **CWE-20** (CLI / ディレクティブ検証不備) | `--safepoint-mode=` や `(!safepoint-mode ...)` に未知の値や空文字列が渡され、意図せず `off` 扱いでセーフポイントが消える | 許可リスト `auto \| flag \| budget \| off` に厳密一致検証し、不正値は即座に stderr 診断を出して非ゼロ終了する |
| **CWE-400** (プリエンプション／STW GC 飢餓) | 並行実行・分割コンパイル時に誤って Safepoint を消去し、無限ループや MT-STW ランデブー停止（ハング）を引き起こす | `--safepoint-mode=auto` は **Fail-Closed** とし、`--module-mode`・`native-export-mode?`・`--target=obj/shared/c-lib`・`--enable-synapse-planes`・並行関連シンボル（`%get-safepoint-flag-ptr` 等含む）参照時は必ず `flag` モードへフォールバックする |
| **CWE-787 / ABI 整合** (スタック 16B アライメント・GPR 破壊・TLS 衝突) | アウトライン先での `rsp` アライメント崩れ、予算カウンタアンダーフロー見逃し、または `native-export-mode?` での `fs:[56]` 不正参照 | ・`*x86-cold-asm-insts*` のスタブは呼出元フレームの `shift` を厳密に保持し、全 14 GPR 保存・16B 整列を保証<br>・`budget` モードは `jle` を用いてアンダーフロー／非同期ゼロクリアを確実に捕捉<br>・`native-export-mode?` では `fs:[56]` を絶対に参照せず `flag` モードへフォールバック<br>・`proteus_gc_collect`（MT-STW 開始時）でアクティブワーカーの `tls[56]` を `0` へクリアし、STW 停止遅延を防止 |
| **既存 Scheme 回帰ゼロ保証** | `check_scheme_no_diff` の差分発生 | `budget` 用初期化・トランポリン・STW ゼロクリアはすべて `(x86-budget-safepoint-used?)` 有効時のみ出力し、`check_scheme_no_diff` **0 diff lines** を維持 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [helpers.scm](../../../src/core/helpers.scm) — `*safepoint-mode*` / `*resolved-safepoint-mode*` / `*safepoint-auto-resolve-active*` / `*safepoint-fail-closed-forced*` / `*x86-budget-safepoint-used*` / `valid-safepoint-mode-symbol?` 追加
- [x] [module_header.scm](../../../src/core/module_header.scm) — `*arm-cold-asm-insts*` クロスモジュール公開宣言追加
- [x] [driver.scm](../../../src/driver/driver.scm) — `--safepoint-mode=<m>` / `--safepoint-mode <m>` CLI・ディレクティブ解析・CWE-20 検証・Fail-Closed 配線・`reset-compiler-session-state!` リセット（`*arm-cold-asm-insts*` 含む）
- [x] [pass_inject_safepoints.scm](../../../lib/proteus/synapse/passes/pass_inject_safepoints.scm) — 全体プログラム並行シンボル判定 `safepoint-ir-uses-concurrency?`（`%get-safepoint-flag-ptr` 含む）・`safepoint-strip-decls-only`・`resolve-safepoint-mode-for-ir`
- [x] [140a_x86_isel.scm](../../../src/backends/x86_64/140a_x86_isel.scm) — `%safepoint-poll` の 0 バイト消去および `*x86-cold-asm-insts*` による `flag` / `budget` 2 命令ホットパス＋コールドアウトライン化
- [x] [140e_x86_runtime_stubs.scm](../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) — 条件付き `fs:[56] = 1024` 初期化 ＆ `proteus_safepoint_budget_slow_trampoline` 出力（`%synapse-safepoint-poll!` リンク時は無条件委譲で協調プリエンプションも捕捉）
- [x] [141_backend_x86_gc.scm](../../../src/backends/x86_64/141_backend_x86_gc.scm) — MT-STW 開始時に全ワーカーの `[tls + 56]` を条件付き `0` クリア
- [x] [thread.s](../../../src/runtime/concurrency/thread.s) — `.L_spawn_setup_tls` で子ワーカーの `[r8 + 56]` を `1024` に初期化
- [x] [150a_aarch64_isel.scm](../../../src/backends/aarch64/150a_aarch64_isel.scm) — `*arm-cold-asm-insts*` による `flag` コールドアウトライン化（`cbnz`）および `'off` 時 0 バイト消去
- [x] [test_safepoint_elision_and_budget.sh](../../../tests/concurrency/test_safepoint_elision_and_budget.sh)（新規） — 6 グループ 29 項目の E2E 検証・50M ループベンチマーク
- [x] [test_runtime.mk](../../../mk/test_runtime.mk) — `test_safepoint_elision_and_budget` ターゲット登録

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1373-safepoint-elision-and-budget-poll`

1. `helpers.scm` に共通 Safepoint 状態セルと CWE-20 許可リスト検証関数を追加。
2. `pass_inject_safepoints.scm` に Fail-Closed 並行シンボル検出・`declare no-safepoint` 除去専用パス・モード解決ロジックを追加（`safepoint-auto-resolve-active?` ゲートにより単体テスト `test_pass_inject_safepoints` の互換性を維持）。
3. `driver.scm` に `--safepoint-mode` CLI／ディレクティブ解析・Fail-Closed 強制フラグ・セッションリセットを実装。
4. x86-64（`140a`, `140e`, `141`, `thread.s`）に 0 バイト消去、`*x86-cold-asm-insts*` 2 命令ホットパス、`fs:[56]` 予算カウンタ（`jle` トラップ + 再充填 + MT-STW ゼロクリア）を実装。
5. AArch64（`150a`）に 0 バイト消去と `*arm-cold-asm-insts*` による `cbnz` コールドアウトライン化を実装。
6. `test_safepoint_elision_and_budget.sh` で全要件・セキュリティ・ベンチマークを検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `--safepoint-mode=auto` の単一スレッド確定バイナリで `proteus_safepoint_flag` / `proteus_safepoint_slow_trampoline` のホットパス命令が `0` バイト（`objdump -d` 確認）へ消去されること
- [x] `--safepoint-mode=auto` の Fail-Closed 判定が `--module-mode`・`--target=obj`・`--enable-synapse-planes`・並行シンボル参照コードのすべてでポーリングを維持すること
- [x] `--safepoint-mode=flag` および `--safepoint-mode=budget` で各ポーリング地点のホットパスが 2 命令に圧縮され、スローパスがコールド領域へ退避されること
- [x] `budget` モード（`fs:[56]`、`jle` 判定、MT-STW 時ゼロクリア連携）および `native-export-mode?` フォールバックが GPR 破壊・ハング・不正 TLS アクセスゼロで動作すること
- [x] 不正な `--safepoint-mode` 値が CWE-20 として非ゼロ終了すること
- [x] ホットループベンチマークでコードサイズ削減・ループ速度向上が実測記録されること
- [x] `make test_safepoint_elision_and_budget`、`make test_preemption`、`make test_pass_inject_safepoints`、`make test_mn_threads_mt_gc_io_uring`、`make test_aarch64_parity` がすべて PASS すること
- [x] `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff lines**）、および 3 段階 `./bootstrap.sh`（`stage2 == stage3`）+ `make -j4 jit cng vm` がすべて PASS すること

---

## 7. 実装結果 ＆ 検証サマリー / Results & Verification

### 7.1 コードサイズ・ホットループ性能実測
- スタンドアロン `tight_loop`（`--target=x86_64` → `as`、`.text.proteus_fn_tight_loop` セクションサイズ）:
  - `flag`（アウトライン済み）: **`308 B`**
  - `budget`（`fs:[56]` + アウトライン済み）: **`310 B`**
  - `auto`（単一スレッド自動消去）: **`258 B`**（`flag` 比 **`-50 B` / `-16.2%`**）
  - `off`: **`258 B`**（`auto` と完全一致）
- 50,000,000 回反復ホットループ（`test_safepoint_elision_and_budget.sh` Group 6, `best3_wall`）:
  - 初回計測（`stage1-modular`）: `flag = 93.1 ms`, `budget = 93.0 ms`, `auto = 81.7 ms`（**`-12.2%`**）
  - 最終計測（`bin/proteus-boot`）: `flag = 136.7 ms`, `budget = 151.0 ms`, `auto = 120.5 ms`（**`-11.9%`**）

### 7.2 検証・品質ゲート結果
- `./bootstrap.sh`（3 段階モジュラー並列ブートストラップ）: **全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF 完全一致（`stage2-modular == stage3-modular`）**
- `make -j4 jit cng vm`: **PASS**
- `make test_safepoint_elision_and_budget`（`bin/proteus-boot`）: **`PASS=29 FAIL=0`**
  - `auto`/`off`/既定モードでの 0 命令消去（`elf --keep-symtab` ＆ `asm`）
  - Fail-Closed 判定（`(!module #t)`, `--target=obj`, `--enable-synapse-planes`, `set-safepoint-flag!`, `thread-spawn`, `make-budgeted-task`）
  - コールドアウトライン検証（`flag` ＆ `budget` ともにホット命令が `ret` 前、スローコールが `ret` 後）・`native-export-mode?` での `fs:[0x38]` 非出力確認
  - CWE-20 不正値 4 パターン拒否確認
  - 14 GPR 保存（200,000 回 / ~200 再充填 → `18200091` 完全一致）
  - プリエンプション: `flag` モード **`iter=10` 即時停止**、`budget` モード **`iter=1021` 境界内停止**
  - 4-OS スレッド MT-STW GC ストレス（256 KiB nursery）: `flag` / `budget` 双方 **`MT_STW_OK`**
- `make test_preemption`: **102/102 PASS**
- `make test_pass_inject_safepoints`: **55/55 PASS**
- `make test_mn_threads_mt_gc_io_uring`: **PASS**（`All Issue #1377 MT STW GC & Real io_uring Functional Checks Passed`）
- `make test_aarch64_parity`: **20/20 PASS**
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff lines** across 2 Scheme suites, baseline `ec93ece`）
- `make test_verify_regression`: **PASS**
- `make verify_module_headers`: **PASS (0 errors)**（`module_header.scm` に `*arm-cold-asm-insts*` 追加後）
