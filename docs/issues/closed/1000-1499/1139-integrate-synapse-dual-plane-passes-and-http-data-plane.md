---
ID: 1139
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] Synapse 二層分離パス群（split_planes / check_affine / fbip / inject_safepoints）のメインコンパイラ統合 ＆ (proteus net http)・組み込み DSL Data Plane 実証 (ID: 1139)

## 1. 概要 / Summary
現在 [`lib/proteus/synapse/passes/`](../../../../lib/proteus/synapse/passes/) 配下の二層分離コンパイラパス群（`pass_split_planes.scm`, `pass_check_affine.scm`, `pass_fbip.scm`, `pass_inject_safepoints.scm`, `pass_inline_hotpath.scm`）は [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk#L227-L250) の単体テスト経路にのみ閉じている（`pass_inject_safepoints.scm` のみ [`mk/sources.mk`](../../../../mk/sources.mk#L96) 収録済み）。本 Issue ではこれらを `build/compiler.scm` および [`src/driver/driver.scm`](../../../../src/driver/driver.scm) のメインパイプラインに統合（`(define-data-plane ...)` / `--enable-synapse-planes`）し、コンパイル時アフィン所有権診断を構造化エラーとして接続した上で、`(proteus net http)` のホットパス Data Plane 化による `c = 1,000+` STW-GC 0 ms 実証および Zero-libc 組み込み DSL 実行実証を行う。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §4 (Synapse 二層分離ランタイムの本流コンパイラ統合)](../../../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#4-柱-3-synapse-二層分離ランタイムの本流コンパイラ統合dsn-37--dsn-38-連携)
  - [DSN-37 (Synapse 二面並行処理ランタイム設計書)](../../../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [DSN-38 (TCP / HTTP サーバ ＆ ネットワーク基盤)](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [REQ-01 (REQ-FR-06)](../../../requirements/REQ-01-system_requirements.md)
  - 前提完了 Issue:
    - [Issue #1134 (Zero-Gauche Direct Cogen ＆ `(proteus workbench)`)](1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
    - [Issue #1135 (`examples/dsl/mini_rules/` ＆ 統一 `proteus` サブコマンド)](1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)
    - [Issue #1136 (`README.md`・`site/index.html` 刷新 ＆ `VERIFIED_MANIFEST.md`)](1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md)
    - [Issue #1137 (Axiom × AI 自律修復プロトコル統一 ＆ `--verify-oracle`)](1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
    - [Issue #1138 (C ABI ライブラリ輸出工場 ＆ Python/Go/Rust FFI テンプレート)](1138-implement-c-abi-shared-library-export-and-ffi-templates.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [pass_helpers.scm](../../../../lib/proteus/synapse/passes/pass_helpers.scm), [pass_split_planes.scm](../../../../lib/proteus/synapse/passes/pass_split_planes.scm), [pass_check_affine.scm](../../../../lib/proteus/synapse/passes/pass_check_affine.scm), [pass_fbip.scm](../../../../lib/proteus/synapse/passes/pass_fbip.scm), [pass_inject_safepoints.scm](../../../../lib/proteus/synapse/passes/pass_inject_safepoints.scm)
- [x] [sources.mk](../../../../mk/sources.mk), [test_runtime.mk](../../../../mk/test_runtime.mk), [test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)
- [x] [driver.scm](../../../../src/driver/driver.scm), [diagnostic.scm](../../../../src/core/diagnostic.scm), [interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm), [proteus_large_keep_template.scm](../../../../src/driver/proteus_large_keep_template.scm)
- [x] [posix.scm](../../../../lib/core/posix.scm), [socket.scm](../../../../lib/core/socket.scm), [106.sld](../../../../lib/srfi/106.sld), [tcp.sld](../../../../lib/proteus/net/tcp.sld), [tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm), [http.sld](../../../../lib/proteus/net/http.sld), [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)
- [x] [embedded_data_plane_dsl.scm](../../../../examples/synapse/embedded_data_plane_dsl.scm), [examples/README.md](../../../../examples/README.md)
- [x] [test_synapse_dual_plane_e2e.sh](../../../../tests/concurrency/test_synapse_dual_plane_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1139-integrate-synapse-dual-plane-passes-and-http-data-plane`

### 4.1 Synapse Nanopass 群のセルフホスト整備 ＆ `build/compiler.scm` 統合
対象: [pass_helpers.scm](../../../../lib/proteus/synapse/passes/pass_helpers.scm), [pass_split_planes.scm](../../../../lib/proteus/synapse/passes/pass_split_planes.scm), [pass_check_affine.scm](../../../../lib/proteus/synapse/passes/pass_check_affine.scm), [pass_fbip.scm](../../../../lib/proteus/synapse/passes/pass_fbip.scm), [sources.mk](../../../../mk/sources.mk), [test_runtime.mk](../../../../mk/test_runtime.mk)

1. **重複定義の共通化**: `pass_split_planes.scm` と `pass_check_affine.scm` の双方で定義されている `linear-type?` および `linear-constructor-op?` を `pass_helpers.scm` へ集約し、単一ソース化（`build/compiler.scm` 連結時の衝突回避）を行う。
2. **セルフホスト状態管理の統一**: `pass_check_affine.scm` のトップレベル `*affine-sig-registry*` に対する `set!` を `cons` ボックス（`set-car!`）へ置換し、`lint_sexpr`・セルフホスト制約へ適合させる。
3. **opt-in 組み込み（`check_scheme_no_diff` 0 差分維持）**:
   - `mk/sources.mk` の `FRONTEND_DESUGAR_PASSES` において `pass_inject_safepoints.scm` の直前へ `pass_helpers.scm`, `pass_split_planes.scm`, `pass_check_affine.scm`, `pass_fbip.scm` をこの順で追加する。
   - デフォルトパイプラインへの自動注入は行わず、明示的な有効化時（`--enable-synapse-planes` または `define-data-plane` 検出時）のみ注入・実行する。
4. **単体テストの重複回避**: `mk/test_runtime.mk` の `test_pass_split_planes`, `test_pass_check_affine`, `test_pass_fbip`, `test_pass_inline_hotpath`, `test_pass_inject_safepoints` を更新し、`build/compiler_passes.scm` 側に収録済みのファイルを重複連結しないように整理する。

### 4.2 `(define-data-plane ...)` フロントエンド構文 ＆ `--enable-synapse-planes` パイプライン統合
対象: [driver.scm](../../../../src/driver/driver.scm), [pass_split_planes.scm](../../../../lib/proteus/synapse/passes/pass_split_planes.scm)

1. `driver.scm` に `--enable-synapse-planes` CLI フラグと `*synapse-planes-enabled*` ボックスを追加し、`reset-compiler-session-state!` でリセットする（`--batch` 常駐モードでのリーク防止）。
2. `pass_split_planes.scm` / `driver.scm` で `(define-data-plane (name arg ...) body ...)` 形式をサポートする:
   - `--enable-synapse-planes` 指定時またはソース内に `define-data-plane` が存在する場合、一時的に以下の順序でパスを注入・実行する:
     `pass-synapse-split-planes` → `pass-synapse-check-affine` → `pass-synapse-fbip` → `pass-synapse-inject-safepoints`
   - 検証済みの ASC カーネルを既存の Scheme → LIR → バックエンドがそのまま最適化・コード生成できる通常の `(define (name arg ...) ...)` 形式へ降格する。
   - コンパイル終了時（異常終了パス含む）に注入したパスを解除し、セッション状態を完全に復元する。

### 4.3 コンパイル時アフィン所有権診断の構造化統合
対象: [diagnostic.scm](../../../../src/core/diagnostic.scm), [pass_check_affine.scm](../../../../lib/proteus/synapse/passes/pass_check_affine.scm)

`pass_check_affine.scm` 内の生 `(error "[AFFINE-...]")` 呼び出しを、`diagnostic.scm` の構造化エラー出力（`emit-diagnostic-error`・S 式 `fix-hint` 付き）＋非ゼロ終了へ置き換える:

| 診断コード | 検出内容 | 緩和・案内 (`fix-hint`) |
| :--- | :--- | :--- |
| `SYNAPSE-AFFINE-001` | Data Plane 内の破壊的ミューテーション（`set!`, `set-car!`, `vector-set!`, `string-set!`, `bytevector-u8-set!`）または非局所継続（`call/cc`, `dynamic-wind`） | 純粋計算 / 不変データ更新または Control Plane 側への移動を提示 |
| `SYNAPSE-AFFINE-002` | Use-After-Move（CWE-416） | 所有権移動後の再参照箇所と借用/複製パターンを提示 |
| `SYNAPSE-AFFINE-003` | 不正エスケープ・線形型契約違反 | Control Plane への生ヒープ参照流出を境界値/値コピーへ置換する案を提示 |

### 4.4 実証ターゲット 1: `(proteus net http)` ホットパス Data Plane ＆ ゼロアロケーション化
対象: [http_impl.scm](../../../../lib/proteus/net/http_impl.scm), [tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm)

1. 接続単位で再利用する Data Plane スクラッチアリーナ（`%http-make-conn-arena`: 再利用可能読込バッファ、可変 11 スロットリクエストレコード、再利用可能応答シリアライズ用バイトベクタ）を導入する。
2. オフセット・長さ指定の送信ヘルパ（`tcp-send-range` 相当）を追加し、Keep-Alive リクエスト処理ごとにバッファの O(1) リセットを行うことで、定常 Keep-Alive 処理での Cheney GC ヒープ新規割り当てをゼロ化する。
3. `nm` ゼロ埋め込み・ホットリロード不変条件（`test_proteus_net_e2e`）を厳密に維持する。
4. `PROTEUS_GC_STATS=1` 下で `c = 1,000` Keep-Alive 負荷を計測し、`errors = 0` および STW-GC 停止時間 `0 ms` を実証する。

### 4.5 実証ターゲット 2: Zero-libc ELF × Synapse Data Plane 組み込み DSL
対象: [embedded_data_plane_dsl.scm](../../../../examples/synapse/embedded_data_plane_dsl.scm), [examples/README.md](../../../../examples/README.md)

- `(define-data-plane ...)` を用いた独立 Zero-libc AOT ELF サンプルを作成し、`--enable-synapse-planes --target=elf` でビルドする。
- 動的 GC 回数 0、固定メモリ上限、Fuel セーフポイントによる有界停止を自動検証可能にする。

### 4.6 セキュリティ脅威分析 ＆ 緩和策 (Threat Model)
| 脅威 / CWE | 発生箇所 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-416** (Use-After-Move) | Data Plane 内の線形リソース操作 | `pass_check_affine.scm` が `SYNAPSE-AFFINE-002` でコンパイル時拒否。 |
| **CWE-362 / CWE-662** (共有可変状態・データ競合) | Data Plane 内の破壊的代入・非局所継続 | `SYNAPSE-AFFINE-001` により禁止構文をコンパイル時拒否。 |
| **CWE-400** (無制限ループ・メモリ枯渇) | HTTP サーバ / 組み込み DSL | 接続スクラッチバッファの上限キャップ＋Fuel セーフポイント（`pass_inject_safepoints.scm`）。 |
| **CWE-125 / CWE-787** (境界外読取・書込) | HTTP 再利用バッファのスライス送信・走査 | `tcp-send-range` 等でのオフセット・長さ境界チェック必須化。 |

### 4.7 E2E テスト ＆ Makefile 統合
対象: [test_synapse_dual_plane_e2e.sh](../../../../tests/concurrency/test_synapse_dual_plane_e2e.sh), [mk/test_runtime.mk](../../../../mk/test_runtime.mk), [Makefile](../../../../Makefile)

`test_synapse_dual_plane_e2e` ターゲットを新設し、以下を一括検証する:
1. 既存 Synapse パス単体テスト群（`test_pass_split_planes`, `test_pass_check_affine`, `test_pass_fbip`, `test_pass_inline_hotpath`, `test_pass_inject_safepoints`）
2. `--enable-synapse-planes` 有効時の正常 `(define-data-plane ...)` AOT ビルド・実行
3. 違反プログラムに対する `SYNAPSE-AFFINE-001` / `SYNAPSE-AFFINE-002` 構造化診断エラーと非ゼロ終了
4. `examples/synapse/embedded_data_plane_dsl.scm` の Zero-libc 実行（GC 回数 0・Fuel 停止）
5. `(proteus net http)` の `c = 1,000` Keep-Alive 負荷テスト（`PROTEUS_GC_STATS=1` で STW-GC `0 ms` ＆ `errors = 0`）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `--enable-synapse-planes` 有効時（および `define-data-plane` 宣言時）に `split_planes` / `check_affine` / `fbip` / `inject_safepoints` が本流パイプラインで動作し、既存通常ビルド（`make check_scheme_no_diff`）が 0 差分であること。
- [x] `pass_check_affine.scm` が破壊的ミューテーション／非局所継続（`SYNAPSE-AFFINE-001`）、Use-After-Move（`SYNAPSE-AFFINE-002`）、不正エスケープ（`SYNAPSE-AFFINE-003`）をコンパイル時に `diagnostic.scm` 構造化エラー（S 式 `fix-hint` 付き）で拒否すること。
- [x] `(proteus net http)` の Data Plane 経路で `c = 1,000` 並行 Keep-Alive 負荷時の STW-GC 停止時間 `0 ms` ＆ `errors = 0`、および Zero-libc 組み込み DSL（`examples/synapse/embedded_data_plane_dsl.scm`）の固定メモリ＋Fuel 停止動作が実証されること。
- [x] 必須品質ゲートを全件 PASS すること:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: PASS（530 files, 27 lint tests, 168 `.sld`, 67 `.scm`）
  - `make check_scheme_no_diff`: PASS（0 diff lines, baseline=`285fe78`）
  - `./bootstrap.sh`: PASS（`stage2-modular == stage3-modular`, SHA-256: `aaa9c16650e2ed534ceb315f068dbefc596276ba9607370c39385a8ae896845c`）
  - `make -j4 jit cng vm`: PASS
  - `python3 scripts/verify_public_claims.py --sync && make verify_public_claims && python3 scripts/verify_pages_site.py`: PASS
  - `make test_synapse_dual_plane_e2e`: PASS（5/5 groups: 274/274 unit tests, valid `define-data-plane`, `SYNAPSE-AFFINE-001`/`002`, Zero-libc DSL GC=0, `c=1,000` HTTP Keep-Alive）
  - `make test_proteus_net_libs test_m2_concurrent_http test_m2_multiworker_http`: PASS（5 modes + AOT + zero-embed + hot-reload + multiworker + signals）
  - `make test_c_lib_ffi_e2e test_fast && bash .githooks/pre-commit`: PASS

## 6. 実測結果（`c = 1,000` Keep-Alive HTTP / `PROTEUS_GC_STATS=1`）
| 指標 | 改修前（ファイバ `call/cc` / req） | 改修後（Synapse Data Plane epoll リアクタ） | 改善 |
| :--- | ---: | ---: | :--- |
| スループット (`req/s`) | 105,312 | **139,364〜143,702** | **+32%〜+36%** |
| エラー数 | 0 | **0** | 維持 |
| 総アロケーション量 | 291,126,704 B (291 MB) | **1,193,344 B (1.19 MB)** | **244 倍削減** |
| GC コピー量 | 113,066,576 B (113 MB) | **0 B** | **完全ゼロ** |
| GC 回数 (Minor / Major) | 77 (69 / 8) | **0 (0 / 0)** | **完全ゼロ** |
| STW-GC 停止時間 | 127 ms (7%) | **0 ms (0%)** | **完全ゼロ** |

- 設計上の整理: `http-serve-concurrent` はプロセス内グリーンスレッド協調用（`test_proteus_net_libs`）に既存ファイバ経路を維持し、スタンドアロン HTTP サーバの `run-http-concurrent-cli`（`workers <= 1`）をゼロアロケーション `%http-serve-epoll-data-plane` へ接続。
- `lib/proteus/synapse/passes/pass_check_affine.scm` の既存 `=> cdr` 形式に対する `SAST-SELFHOST-004` 監査出力（3 件）は audit-only で通過済み。
