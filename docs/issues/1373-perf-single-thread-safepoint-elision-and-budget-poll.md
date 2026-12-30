---
ID: 1373
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 単一スレッド時 Safepoint ポーリング自動消去 ＆ 並行時コールドアウトライン化・予算カウンタ（`dec + jle`）最適化 (ID: 1373)

## 1. 概要 / Summary（現状監査結果）
実コード監査により、現在の Safepoint ポーリング経路には以下の現状・課題が確認された。

1. **無条件の Safepoint 注入**: [pass_inject_safepoints.scm](../../lib/proteus/synapse/passes/pass_inject_safepoints.scm) が `pass-synapse-inject-safepoints` として自動登録され、`no-safepoint` 宣言または `--disable-pass pass-synapse-inject-safepoints` が無い限り、関数／ラムダ冒頭およびループバックエッジに `(%synapse-safepoint-poll!)` を注入している。LIR 降格は [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)（L43）で `(%safepoint-poll)` に変換される。
2. **単一スレッドビルドでの残存オーバーヘッド ＆ x86-64 インライン展開**: [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（L770–781）は `mfence` を廃して軽量化済みだが、各ポーリング地点に以下 5 命令をインライン展開している。
   - `cmp byte ptr [rip + proteus_safepoint_flag], 0`
   - `je .L_sp_done_N`
   - `sub rsp, <shift>`
   - `call proteus_safepoint_slow_trampoline`
   - `add rsp, <shift>`
   一方、同じファイルでは `*x86-cold-asm-insts*`（L348、配置は [140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm) L1156 / L1221 / L1266 / L1300）によるアロケーション／ライトバリアのスローパス退避（L881 / L952）が既に整備されており、`%safepoint-poll` のみ未対応のまま残っている。
3. **AArch64 インライン展開**: [150a_aarch64_isel.scm](../../src/backends/aarch64/150a_aarch64_isel.scm)（L880–905）も各ポーリング地点で `adrp` / `add-lo12` / `ldarb` / `cbz` に加え、`stp`/`ldp` 退避と `bl proteus_fn__pctsynapse_safepoint_poll_excl` をインライン展開している。
4. **トランポリン ＆ `#1377` STW GC 連携**: [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（L432–441）の `proteus_safepoint_slow_trampoline` は全 14 GPR を保存し、`proteus_stw_state` を検査して `proteus_stw_park_worker` を呼び出した後、`fs:[48]`（`native-export-mode?` 時は `[proteus_gc_state + 272]`）から `r12` をリロードし、弱参照 `proteus_fn__pctsynapse_safepoint_poll_excl`（未リンク時は `#f`/`47` を返す no-op スタブ）を呼び出す。
5. **TLS スロット監査**: [thread.s](../../src/runtime/concurrency/thread.s)（L291–299、`shl rax, 6` による 64B ストライド × 64 ワーカー）と [141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm) の使用済みオフセットは以下。
   - `fs:[0]` = `worker_id`
   - `fs:[8]` = `tlab_base`
   - `fs:[16]` = `tlab_limit`
   - `fs:[24]` = `saved_rsp`
   - `fs:[32]` = `stack_base`
   - `fs:[40]` = `thread_state`
   - `fs:[48]` = `saved_r12`
   - **`fs:[56]` は同一 64B キャッシュライン内の未使用スロット**であり、TLS テーブル拡張や `#1377` との衝突なしでスレッドローカル予算カウンタとして利用可能。

本 Issue では、`--safepoint-mode=auto|flag|budget|off`（および `(!safepoint-mode <mode>)`）を導入し、単一スレッド確定ビルドでの 0 バイト消去、並行モードでの `*x86-cold-asm-insts*` コールドアウトライン化（ホットパス 2 命令）、および `fs:[56]` 予算カウンタモード（`dec qword ptr fs:[56]; jle cold_stub`）を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- 関連ソース:
  - [pass_inject_safepoints.scm](../../lib/proteus/synapse/passes/pass_inject_safepoints.scm)
  - [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)
  - [131_lir_safepoint.scm](../../src/lir/131_lir_safepoint.scm)
  - [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
  - [140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm)
  - [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
  - [141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm)
  - [150a_aarch64_isel.scm](../../src/backends/aarch64/150a_aarch64_isel.scm)
  - [thread.s](../../src/runtime/concurrency/thread.s)
  - [driver.scm](../../src/driver/driver.scm)
- 連携 Issue:
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ マルチスレッド STW GC)](./closed/1000-1499/1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)
  - [Issue #1378 (スローパス共有トランポリン集約・コードサイズ圧縮)](./closed/1000-1499/1378-size-slowpath-trampoline-outlining-p2align-and-short-imm-encoding.md)

---

## 3. 脅威モデル ＆ セキュリティ不変条件 / Threat Model & Security Invariants

| 脅威 / CWE | リスク | 対策 / 不変条件 |
| :--- | :--- | :--- |
| **CWE-20** (CLI / ディレクティブ検証不備) | `--safepoint-mode=` や `(!safepoint-mode ...)` に未知の値や空文字列が渡され、意図せず `off` 扱いでセーフポイントが消える | 許可リスト `auto \| flag \| budget \| off` に厳密一致検証し、不正値は即座に stderr 診断を出して非ゼロ終了する |
| **CWE-400** (プリエンプション／STW GC 飢餓) | 並行実行・分割コンパイル時に誤って Safepoint を消去し、無限ループや MT-STW ランデブー停止（ハング）を引き起こす | `--safepoint-mode=auto` は **Fail-Closed** とし、以下いずれかに該当する場合は必ず `flag` モードへフォールバック（消去禁止）する:<br>1. `--module-mode`（`*module-mode*` 有効: 分割コンパイル単位は後から並行バイナリへリンクされ得る）<br>2. `native-export-mode?`（`--target=o` / `--export-c`: 外部ホストからの並行呼出可能性）<br>3. `--enable-synapse-planes` 有効<br>4. プログラム全体の AST・トップレベル定義・自由参照・extern 宣言に以下の並行／プリエンプション／セーフポイント関連シンボルが 1 つでも出現する場合:<br>`%synapse-safepoint-poll!`, `synapse-safepoint-poll!`, `%safepoint-poll!`, `%sys-set-safepoint-flag!`, `set-safepoint-flag!`, `proteus_safepoint_flag`, `proteus_set_safepoint_flag`, `%sys-thread-spawn`, `thread-spawn`, `proteus_thread_spawn`, `make-thread`, `thread-start!`, `synapse-spawn`, `synapse-run`, `synapse-scheduler-run`, `scheduler-start`, `%sys-init-worker-tls`, `%init-worker-tls`, `proteus_init_worker_tls`, `proteus_context_switch`, `make-budgeted-task`, `http-serve-concurrent`, `tcp-serve-concurrent`, `run-http-concurrent-cli`, `pthread_create`<br>※ 単一スレッド GC（`--gc-mode=gen\|dual\|copy`）は `proteus_mt_active == 0` のままアロケーション地点（`proteus_alloc_slow_trampoline`）で同期回収されるため、並行シンボル非参照時の `auto` 消去は GC 安全性を損なわない |
| **CWE-787 / ABI 整合** (スタック 16B アライメント・GPR 破壊・TLS 衝突) | アウトライン先での `rsp` アライメント崩れ、予算カウンタアンダーフロー見逃し、または `native-export-mode?`（glibc 所有 `fs:`）での `fs:[56]` 不正参照 | ・`*x86-cold-asm-insts*` のスタブは呼出元フレームの `shift` を厳密に保持し、`sub rsp, <shift>` → `call` → `add rsp, <shift>` → `jmp <done>` で全 14 GPR 保存・16B 整列を保証する<br>・`budget` モードは `jz` ではなく **`jle`** を用い、初期値 `0` や非同期ゼロクリアからのアンダーフローでも確実にトラップする<br>・`native-export-mode?` では `fs:[56]` を絶対に参照せず、`flag` モード（RIP 相対）へ自動フォールバックする<br>・`proteus_gc_collect`（MT-STW 開始時 `proteus_stw_state = 1`）でアクティブワーカーの `tls[56]` を `0` へクリアし（または再充填上限 `1024` 保証）、STW 停止遅延を防止する |
| **既存 Scheme 回帰ゼロ保証** | `check_scheme_no_diff` のベースライン差分発生 | [check_scheme_no_diff.sh](../../tests/runners/check_scheme_no_diff.sh) は両サンプルで `(!disable-pass pass-synapse-inject-safepoints)` を指定する。`budget` 用トランポリンや新規コード片は `budget` モード有効時（または `%safepoint-poll` 存在時）のみ出力し、`check_scheme_no_diff` **0 diff lines** を維持する |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [driver.scm](../../src/driver/driver.scm) — `--safepoint-mode=auto|flag|budget|off` CLI オプションおよび `(!safepoint-mode <mode>)` ディレクティブ解析・CWE-20 検証・`*safepoint-mode*` 状態管理／`reset-compiler-state!` リセット
- [ ] [pass_inject_safepoints.scm](../../lib/proteus/synapse/passes/pass_inject_safepoints.scm) — 全体プログラム並行シンボル判定 `program-uses-concurrency?` ＆ `auto`/`off` 時のパス単位消去ゲート（`inject-safepoints-expr` 単体テスト互換を維持）
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm) — `%safepoint-poll` の 0 バイト消去（`off` / 単一スレッド確定 `auto`）および `*x86-cold-asm-insts*` による `flag` / `budget` 2 命令ホットパス＋コールドアウトライン化
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm) — 起動時 `fs:[56] = 1024` 初期化（`native-export-mode?` 以外）、および `budget` モード有効時の `proteus_safepoint_budget_slow_trampoline` 出力（`fs:[56]` を `1024` へ再充填後、`proteus_stw_state` / `proteus_safepoint_flag` / `%synapse-safepoint-poll!` を処理する `proteus_safepoint_slow_trampoline` へ委譲）
- [ ] [141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm) — MT-STW 開始時にアクティブワーカー（`proteus_worker_tls_table + w*64 + 56`）を `0` クリアし、`budget` ワーカーが次ポーリングで即時停止するよう連携
- [ ] [thread.s](../../src/runtime/concurrency/thread.s) — `.L_spawn_setup_tls` で子ワーカーの `[r8 + 56]` を `1024` に初期化
- [ ] [150a_aarch64_isel.scm](../../src/backends/aarch64/150a_aarch64_isel.scm) — `off` / 単一スレッド確定 `auto` 時の 0 バイト消去、`flag` 時のコールドアウトライン化（ホットパス `adrp`/`add-lo12`/`ldarb`/`cbnz`）、`budget` 時の安全フォールバック
- [ ] `tests/concurrency/test_safepoint_elision_and_budget.sh`（新規） — 消去・Fail-Closed・コールドアウトライン・`budget` プリエンプション／STW・CWE-20 検証・ループベンチマーク
- [ ] [test_runtime.mk](../../mk/test_runtime.mk) — `test_safepoint_elision_and_budget` ターゲット登録

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1373-safepoint-elision-and-budget-poll`

### Phase 1: CLI ＆ コンパイラ状態 (`driver.scm`)
1. `*safepoint-mode*`（初期値 `'auto`）および `*resolved-safepoint-mode*` を追加し、`reset-compiler-state!` でリセットする。
2. CLI 引数 `--safepoint-mode=<mode>` およびソースディレクティブ `(!safepoint-mode <mode>)` を受理し、`auto | flag | budget | off` 以外は stderr 出力＋非ゼロ終了とする（CWE-20）。
3. `--help` 出力に `--safepoint-mode=<auto|flag|budget|off>` を追記する。

### Phase 2: Fail-Closed 並行解析 ＆ パス単位消去 (`pass_inject_safepoints.scm`)
1. プログラム全体（トップレベル定義・本体・extern 宣言）を走査する `program-uses-concurrency?` を追加し、セクション 3 の並行シンボル一覧と照合する。
2. 解決関数 `resolve-safepoint-mode` を実装:
   - 明示 `off` → `'off`
   - 明示 `flag` / `budget` → そのまま（ただし `native-export-mode?` 時の `budget` は x86-64 バックエンド側で `flag` へ安全降格）
   - `auto` → `*module-mode*`・`native-export-mode?`・`--enable-synapse-planes`・`(program-uses-concurrency? prog)` のいずれかが真なら `'flag`（Fail-Closed）、全て偽なら `'off`。
3. パス入口で `*resolved-safepoint-mode*` が `'off` の場合は注入をスキップして AST を無変更返却する。なお `inject-safepoints-expr` 自体の単体 API 挙動は維持し、[test_pass_inject_safepoints.scm](../../tests/concurrency/test_pass_inject_safepoints.scm) の 100% PASS を保証する。

### Phase 3: x86-64 コールドアウトライン化 ＆ 予算カウンタ (`140a_x86_isel.scm`, `140e_x86_runtime_stubs.scm`, `141_backend_x86_gc.scm`, `thread.s`)
1. [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm) の `%safepoint-poll`:
   - `'off` 時: `'()`（0 バイト）。
   - `'flag` 時: ホットパスは `cmp byte ptr [rip + proteus_safepoint_flag], 0` + `jne .L_sp_slow_N` + `%label .L_sp_done_N`（2 命令）。`*x86-cold-asm-insts*` 有効時は `.L_sp_slow_N:` + `sub rsp, <shift>` + `call proteus_safepoint_slow_trampoline` + `add rsp, <shift>` + `jmp .L_sp_done_N` をコールド側へ退避する（`*x86-cold-asm-insts*` が `#f` の関数のみ従来インラインへフォールバック）。
   - `'budget` 時（`native-export-mode?` が偽）: ホットパスは `dec qword ptr fs:[56]` + `jle .L_sp_slow_N` + `%label .L_sp_done_N`（2 命令）。コールド側は `call proteus_safepoint_budget_slow_trampoline` を呼ぶ。`native-export-mode?` 真時は `'flag` へフォールバック。
2. [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm):
   - 非 `native-export-mode?` 起動シーケンス（`fs:[8..40]` 初期化直後）で `mov qword ptr fs:[56], 1024` を設定する。
   - `budget` モード使用時のみ `proteus_safepoint_budget_slow_trampoline` を出力する: `mov qword ptr fs:[56], 1024` で再充填し、`proteus_stw_state != 0` または `proteus_safepoint_flag != 0`（または実体リンク済み `%synapse-safepoint-poll!`）の場合に `proteus_safepoint_slow_trampoline` へ `jmp` する（`check_scheme_no_diff` 0 diff 維持）。
3. [141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm) & [thread.s](../../src/runtime/concurrency/thread.s):
   - `thread.s` の `.L_spawn_setup_tls` で `mov qword ptr [r8 + 56], 1024` を追加する。
   - `141_backend_x86_gc.scm` の MT-STW 開始ループで `thread_state != 0` のワーカーの `[tls + 56]` を `0` にセットし、次のバックエッジ／プロローグで即座に `jle` トラップさせる。

### Phase 4: AArch64 パリティ (`150a_aarch64_isel.scm`)
1. `'off` 時は `'()`（0 バイト）。
2. `'flag` 時は `adrp` / `add-lo12` / `ldarb` / `cbnz .L_sp_slow_N` のみホットパスに残し、退避・`bl proteus_fn__pctsynapse_safepoint_poll_excl`・復帰・`b .L_sp_done_N` をコールド末尾ブロックへ退避する（既存のコールド収集リストがある場合はそれに合わせ、無ければ関数末尾アウトライン）。
3. `'budget` 時は安全に `'flag`（または将来の `x18`/TLS スロット対応）へフォールバックし、AArch64 パリティテストを破壊しないことを担保する。

### Phase 5: E2E 検証 ＆ マイクロベンチマーク
1. `tests/concurrency/test_safepoint_elision_and_budget.sh` を作成し、`mk/test_runtime.mk` へ `test_safepoint_elision_and_budget` を登録する。
   - 単一スレッドループバイナリを `--safepoint-mode=auto` / `flag` / `budget` / `off` でビルドし、`objdump -d` で `auto`/`off` の `proteus_safepoint_flag` / `proteus_safepoint_slow_trampoline` 出現数 `0`、`flag`/`budget` のホットパス 2 命令＋アウトライン配置を機械検証する。
   - Fail-Closed 検証: `--module-mode`、`--target=o`、`--enable-synapse-planes`、および `thread-spawn` / `set-safepoint-flag!` 参照コードで `auto` がポーリングを維持することを確認する。
   - CWE-20 検証: `--safepoint-mode=invalid` が非ゼロ終了することを確認する。
   - 動作検証: `budget` モードおよび `flag` モード双方でプリエンプション／STW GC 停止と全 14 GPR 保存（生存値比較）が 100% PASS することを確認する。
   - ホットループベンチマークで `flag`（アウトライン） / `budget` / `auto` の実行時間・コードサイズを比較記録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `--safepoint-mode=auto` の単一スレッド確定バイナリで `proteus_safepoint_flag` / `proteus_safepoint_slow_trampoline` のホットパス命令が `0` バイト（`objdump -d` 確認）へ消去されること
- [ ] `--safepoint-mode=auto` の Fail-Closed 判定が `--module-mode`・`--target=o`・`--enable-synapse-planes`・並行シンボル参照コードのすべてでポーリングを維持すること
- [ ] `--safepoint-mode=flag` および `--safepoint-mode=budget` で各ポーリング地点のホットパスが 2 命令に圧縮され、スローパスがコールド領域へ退避されること
- [ ] `budget` モード（`fs:[56]`、`jle` 判定、MT-STW 時ゼロクリア連携）および `native-export-mode?` フォールバックが GPR 破壊・ハング・不正 TLS アクセスゼロで動作すること
- [ ] 不正な `--safepoint-mode` 値が CWE-20 として非ゼロ終了すること
- [ ] ホットループベンチマークでコードサイズ削減・ループ速度向上が実測記録されること
- [ ] `make test_safepoint_elision_and_budget`、`make test_preemption`、`make test_pass_inject_safepoints`、`make test_concurrency`、`make test_aarch64_parity` がすべて PASS すること
- [ ] `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff lines**）、および 3 段階 `./bootstrap.sh`（`stage2 == stage3`）+ `make -j4 jit cng vm` がすべて PASS すること
