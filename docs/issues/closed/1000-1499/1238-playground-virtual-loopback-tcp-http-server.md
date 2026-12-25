---
ID: 1238
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-25
---

# [FEAT/ENH] Playground: 仮想ループバックによる TCP / HTTP サーバ（(proteus net tcp) / (proteus net http)）体験機能の追加 (ID: 1238)

## 1. 概要 / Summary
ブラウザ内仮想ループバック（`env.proteus_host_io` 経由のインメモリ仮想ソケット OSAL）と Playground 内蔵 HTTP/TCP クライアント UI を実装し、`examples/http/minimal_http_server.scm` と同一の `(proteus net tcp)` / `(proteus net http)` コードを静的サイト完結のままブラウザ上で体験できるようにした（案 A）。

- 外部ポート開放・中継サーバ・`SharedArrayBuffer`（COOP/COEP）は不要。
- 既存の Wasm ホストインポート契約（4 インポート: `proteus_host_write` / `proteus_host_read` / `proteus_host_clock_ns` / `proteus_host_io`）を維持。
- 既存 `proteus-vm.wasm` を肥大化させないよう、遅延ロード専用モジュール `proteus-net-vm.wasm`（`4,249,153 B`, 4 imports）として分離。
- Service Worker / `<iframe>` によるライブプレビュー（案 B）は後続 Issue [1239](../../1239-playground-service-worker-live-http-preview.md) に分離。

---

## 2. トレーサビリティ / Traceability
- 前提・関連 Issue:
  - [1234](../../1234-playground-cleanup-legacy-eval-and-add-pure-vm-libs.md)（純粋計算系ライブラリ `bytestring` / `json` / `random` 等の `proteus-vm.wasm` 組み込み）
  - [1239](../../1239-playground-service-worker-live-http-preview.md)（案 B: Service Worker / `<iframe>` ライブプレビュー連携）
- 関連実装:
  - [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
  - [examples/export/wasm/proteus-wasm-host.js](../../../../examples/export/wasm/proteus-wasm-host.js)
  - [site/proteus-wasm-host.js](../../../../site/proteus-wasm-host.js)
  - [src/driver/net_wasm_main.scm](../../../../src/driver/net_wasm_main.scm)
  - [tests/backend/test_proteus_net_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_net_vm_wasm_e2e.sh)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
- [x] [examples/export/wasm/proteus-wasm-host.js](../../../../examples/export/wasm/proteus-wasm-host.js) ＆ [site/proteus-wasm-host.js](../../../../site/proteus-wasm-host.js)
- [x] [examples/export/wasm/test_wasm_js.mjs](../../../../examples/export/wasm/test_wasm_js.mjs)
- [x] [src/driver/net_wasm_main.scm](../../../../src/driver/net_wasm_main.scm)
- [x] [mk/sources.mk](../../../../mk/sources.mk) ＆ [mk/build.mk](../../../../mk/build.mk) ＆ [mk/test_compiler.mk](../../../../mk/test_compiler.mk) ＆ [Makefile](../../../../Makefile)
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [site/playground.html](../../../../site/playground.html) / [site/playground.js](../../../../site/playground.js) / [site/playground-worker.js](../../../../site/playground-worker.js)
- [x] [tests/backend/test_proteus_net_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_net_vm_wasm_e2e.sh)
- [x] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 実装対策 |
| :--- | :--- | :--- |
| **CWE-125 / CWE-787**（境界外読み書き） | 仮想ソケット syscall に渡されるバッファ・`sockaddr` ポインタ／長さが Wasm リニアメモリ範囲外 | `%wasm-build-syscall-body` の `emit-range-fail!` および `proteus-wasm-host.js` の `validRange(ptr, len)` で二重検証し、不正範囲を `-14`（`-EFAULT`）で拒否 |
| **CWE-400**（リソース枯渇・無限 accept ループ） | 大量 FD 生成、巨大送受信バッファ、リクエスト枯渇後の無限 `accept` スピン | `maxFds=64`、`maxBufBytes=65536`、`maxRequests=16`、Fuel 上限＋Worker タイムアウトを適用。キュー枯渇時は `-125`（`-ECANCELED`）でクリーン終了 |
| **CWE-22**（パストラバーサル） | `http_impl.scm` 静的ファイル配信経路からの任意ファイル参照 | `file-info` スタブが `#f` を返し、既存 ROFS/CWE-22 ガードと合わせて外部ファイルアクセスを完全に遮断（404/403） |
| **CWE-444**（HTTP リクエストスマグリング / 不正ヘッダ） | 不正 `Content-Length` / `Transfer-Encoding` や過大ヘッダによる解釈不整合 | `http_impl.scm` 既存の厳格パーサ（400 / 413 / 431）をそのまま実行し、Playground からも `BROKEN_REQUEST` 境界テストを実施可能 |
| **CWE-79 / CSP**（XSS 防止） | HTTP 応答や生ワイヤダンプ内の HTML/スクリプト実行 | すべて `textContent` で描画（`innerHTML` 不使用）、`verify_pages_site.py` の厳格 CSP を維持 |

---

## 5. 実装内容と検証結果 / Implementation & Verification
Branch: `feat/1238-playground-virtual-loopback-tcp-http-server`

- **Wasm32 仮想ソケット OSAL**: `170_backend_wasm.scm` の `%wasm-build-syscall-body` に `host-io-fidx` を渡し、Linux ソケット syscall (`41`/`42`/`43`/`44`/`45`/`48`/`49`/`50`/`51`、仮想 FD `>= 1000` の `0`/`1`/`3`、no-op `54`/`55`/`72`) および `318` (`getrandom`) を `env.proteus_host_io` へ転送。`288` (`accept4`) / `epoll` は `-ENOSYS` を維持し、既存逐次フォールバックを利用。
- **ホストシム**: `proteus-wasm-host.js` にオプトイン `virtualNet` を実装し、`site/proteus-wasm-host.js` へ `cmp -s` 同期。
- **遅延ロード Wasm VM**: `src/driver/net_wasm_main.scm` と `make wasm-net-vm` を追加し、`build/proteus-net-vm.wasm`（**`4,249,153 B`**, 4 imports）を生成。
- **Playground 統合**: `manifest.json`（4 プリセット）、`playground-worker.js`（`runNetPreset`）、`playground.{html,js}`（モードメニュー `TCP / HTTP サーバ`・HTTP/1.1 & Raw TCP リクエストビルダー・送受信ワイヤトレース表示・4 スニペット・JA/EN I18N）。
- **実測・検証結果**:
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: PASS（660 ファイル）
  - `make test_lint_sexpr`: PASS（27/27）
  - `make test_wasm_js_e2e`: PASS（4/4、仮想ループバック境界テスト含む）
  - `make test_proteus_net_vm_wasm_e2e`: PASS（5/5、無改変 `minimal_http_server.scm` `/health`, `/`, `/json`, `404`, `400`、Keep-Alive、TCP Echo、CWE-22、キュー枯渇・Fuel 制限）
  - `make test_proteus_vm_wasm_e2e`: PASS（9/9、`3,235,704 B`, 4 imports）
  - `make test_proteus_compiler_wasm_e2e`: PASS（9/9、`9,128,265 B`, 4 imports）
  - `make test_wasm_via_c_runtime_e2e`: PASS（6/6）
  - `make test_wasm_linker_gc_sections_e2e`: PASS（7/7）
  - `make test_wasm_pipeline_parity_e2e`: PASS（4/4）
  - `make test_playground_site_e2e`: PASS（4/4、DOM ID `182/182`、HTTP 200×19、負例 8 件、I18N `22` キー）
  - `python3 scripts/verify_pages_site.py`: PASS
  - `make check_scheme_no_diff`: PASS（0 diff）
  - `./bootstrap.sh`: PASS（`stage2-modular == stage3-modular`, SHA-256: `eebe02c98c31c7a81acf32cb88ed312f45c73e178f2141e23ae575a6d6ab3c3e`）
  - `make test_fast`: PASS

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `examples/http/minimal_http_server.scm` 相当（無改変）のコードが仮想ループバック上で動作し、内蔵クライアント UI から `GET /health` / `GET /json` / `404` / `400 Bad Request` / Keep-Alive 応答と生ワイヤダンプが確認できること。
- [x] `tcp-serve-seq` による TCP Echo Server サンプルが Raw TCP ペイロード送受信で動作すること。
- [x] Wasm モジュールの外部インポートが既存 4 インポート（`proteus_host_write` / `proteus_host_read` / `proteus_host_clock_ns` / `proteus_host_io`）のままであり、`proteus-vm.wasm` の初回サイズ予算を維持していること（遅延ロード `proteus-net-vm.wasm` 分離）。
- [x] `examples/export/wasm/proteus-wasm-host.js` と `site/proteus-wasm-host.js` が `cmp -s` で一致していること。
- [x] セキュリティ負例テスト（境界外ポインタ `-EFAULT`、FD/バッファ/リクエスト上限超過 CWE-400、静的ファイル配信拒否 CWE-22、HTTP 400/413/431 CWE-444、XSS テキスト描画）が PASS すること。
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make test_wasm_e2e`、`make test_playground_site_e2e`、`python3 scripts/verify_pages_site.py`、`./bootstrap.sh`（`stage2 == stage3` 不動点一致）を含む関連品質ゲートが PASS すること。
