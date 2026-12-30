---
ID: 1374
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] ネットワーク・バイト走査ホットパス高速化（SSE2/AVX2 バイト/CRLF 走査 ＆ `http-static-responder` 事前連結ダブルバッファキャッシュ） (ID: 1374)

## 1. 概要 / Summary（現状監査結果）
実コード監査により、HTTP サーバ（[http_impl.scm](../../../../lib/proteus/net/http_impl.scm)）およびバイト列走査経路に以下の現状・ボトルネックが確認された。

1. **1 バイト線形走査ループ**: [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)（L112–148）の `%http-bv-index-u8` / `%http-bv-index-crlf` / `%http-bv-index-crlf2` は毎リクエストで `bytevector-u8-ref` を 1 バイトずつ呼び出す純粋 Scheme ループとなっており、ヘッダ終端 `\r\n\r\n` 検出・空白／区切り探索の CPU 時間を消費している。
2. **既存の RFC 9110 `Date` キャッシュ**: [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)（L33–41）の `get-rfc9110-date-bv` は既に 29 バイトの RFC 9110 `Date` UTF-8 バイト列をエポック秒単位で `*http-date-cache*` にキャッシュ済み。
3. **レスポンスキャッシュの限定適用**: [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)（L834–942）の `%http-serialize-response` は **`status == 200` かつ `keep-alive? == #t` の場合のみ** 2 回目以降に遅延キャッシュ（`#f` → `'once` → cache）を構築している。`Connection: close`、非 200 の静的ルート、および初回リクエストでは依然として 10 個の断片を毎回アロケート＆コピーしている。
4. **Bytevector メモリレイアウト（重要制約）**: [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)（L328–358、L1003–1015）の監査結果:
   - タグ付きポインタは `hp + 15`（[value_repr.scm](../../../../src/core/value_repr.scm) L241–247: `:tag-mask 7`, `:bytevector-tag 7`）
   - タグ付き長（`len << 2`）は **`[ptr - 7]`**
   - ペイロード先頭は **`[ptr + 1]`**
   - 末尾パディングは **8 バイト境界のみ**（32 バイト境界パディングではないため、末尾の過読みは CWE-125 違反となる）。
5. **x86-64 アセンブラの SIMD 対応ギャップ**: [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)（L212–231、L1451–1455、L2114）は `cpuid`・`bsf`・`movdqu`・`pxor`・`pand`・`por` を既に備えるが、SSE2 の `pcmpeqb` / `pmovmskb` / `movd` / `punpcklbw` / `punpcklwd` / `pshufd`、および AVX2 VEX 命令（`vmovdqu` / `vpbroadcastb` / `vpcmpeqb` / `vpmovmskb` / `vzeroupper` / `xgetbv` / `ymm0..ymm15`）が未実装。
6. **マルチエンジン移植性**: [http_impl.scm](../../../../lib/proteus/net/http_impl.scm) は x86-64 AOT（`--target=asm` / `--target=elf`）だけでなく AArch64 AOT・C バックエンド・`proteus-vm`・`proteus-cng`・`proteus-jit`・Wasm でも動作するため、[bytevector.scm](../../../../lib/core/bytevector.scm) へのポータブルスカラーフォールバック提供が必須。

本 Issue では、(1) CPUID+XGETBV 実行時ディスパッチ付き SSE2/AVX2 バイト走査プリミティブ（`bytevector-index-u8` / `bytevector-find-crlf2`）と、(2) Keep-Alive / Close 両対応・ダブルバッファ 1 秒 `Date` インプレース更新付きの `make-http-static-responder` を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
- 関連ソース / テスト:
  - [http.sld](../../../../lib/proteus/net/http.sld)
  - [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)
  - [bytevector.scm](../../../../lib/core/bytevector.scm)
  - [base.sld](../../../../lib/scheme/base.sld)
  - [eval.scm](../../../../lib/core/eval.scm)
  - [string.scm](../../../../lib/core/string.scm)
  - [helpers.scm](../../../../src/core/helpers.scm)
  - [driver.scm](../../../../src/driver/driver.scm)
  - [jit.scm](../../../../src/driver/jit.scm)
  - [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)
  - [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)
  - [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
  - [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
  - [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
  - [test_http_alloc_and_date_cache.scm](../../../../tests/srfi/test_http_alloc_and_date_cache.scm)
  - [test_simd_byte_scan_and_http_static_cache.sh](../../../../tests/runtime/test_simd_byte_scan_and_http_static_cache.sh)
- 連携 Issue:
  - [Issue #1300 (最適化基盤 Phase O4: SLP 自動ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1376 (並行サーバ低フットプリント化)](./1376-mem-http-server-lazy-conn-buffer-task-ctx-and-nursery-tuning.md)
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ 実カーネル io_uring 統合)](./1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)

---

## 3. 脅威モデル ＆ セキュリティ不変条件 / Threat Model & Security Invariants

| 脅威 / CWE | リスク | 対策 / 不変条件 |
| :--- | :--- | :--- |
| **CWE-125** (境界外読取 / 過読み) | Bytevector 末尾は 8B 境界のみで 32B パディングが無いため、ページ境界隣接バッファで無条件 16B/32B ロードすると SEGV / 情報漏洩が起きる | ・`proteus_bv_index_u8_simd` / `proteus_bv_find_crlf2_simd` は冒頭で `start >= 0`, `end >= start`, `end <= bv_len` を厳密検証（範囲外・空区間は `#f` / `47` を返却）<br>・AVX2 32B ロードは `rem >= 32`、SSE2 16B ロードは `rem >= 16` の場合のみ実行し、残り `0..15` バイトは必ずスカラー 1B ループで処理する（`base + start` より前および `base + end` 以降を **1 バイトも読まない**）<br>・`bytevector-find-crlf2` は `end - start < 4` で即 `#f` とし、`\r`（`0x0D`）の SIMD 探索上限を `end - 3` に制限することで、候補位置 `pos <= end - 4` における `dword ptr [base + pos] == 0x0A0D0A0D` 判定が必ず `[start, end)` 内に収まるよう保証する |
| **CPU 機能互換 / ABI 衛生** (`SIGILL`・AVX-SSE 遷移ペナルティ) | OS が YMM 状態を無効化した環境で AVX2 命令を実行すると `SIGILL`、また `vzeroupper` 漏れは後続 SSE2 処理を大幅に遅延させる | ・AVX2 有効化前に 3 条件すべてを検証: (1) `cpuid(EAX=1)` ECX bit 27 (`OSXSAVE`) ＆ bit 28 (`AVX`)、(2) `xgetbv(ECX=0)` `(EAX & 0x6) == 0x6`（XMM+YMM 有効）、(3) `cpuid(EAX=7, ECX=0)` EBX bit 5 (`AVX2`)<br>・判定結果は `.bss` の `proteus_cpu_simd_level`（`0=未判定`, `1=SSE2`, `2=AVX2`）にキャッシュする<br>・SSE2 経路は SSSE3（`pshufb`）や BMI1（`tzcnt`/`blsr`）を使わず、純粋ベースライン SSE2（`movd`, `punpcklbw`, `punpcklwd`, `pshufd`, `movdqu`, `pcmpeqb`, `pmovmskb`, `bsf`）のみ使用する<br>・AVX2 経路の全出口で `ret` 前に必ず `vzeroupper` を実行する |
| **CWE-113** (HTTP レスポンス分割 / CRLF インジェクション) | `make-http-static-responder` の `status` / `content-type` に `\r`/`\n`/`\0` が混入する | 構築時に `%http-validate-header-bv!` で `status`・`content-type` を必須検証し、`\r`/`\n`/`\0` を含めば即エラー拒否する |
| **CWE-400** (リソース枯渇) | 過大な静的ボディを恒久キャッシュしてメモリを圧迫する | 構築時に `body` 長の上限を `*http-max-static-file-bytes*`（16 MiB）で制限し、超過時はエラー拒否する |
| **CWE-362** (マルチスレッド時の `Date` スロット競合) | `#1377` M:N ワーカーが同一キャッシュバッファを送信中に別ワーカーが `Date` 29B を上書きすると応答が破損する | Keep-Alive 用（`ka-buf-0`, `ka-buf-1`）・Close 用（`close-buf-0`, `close-buf-1`）の **2 スロット・ダブルバッファ** を事前確保する。`(socket-realtime-sec)` 更新時は非アクティブ側スロットの固定 `date-offset` に 29B を書いてからインデックスを `0 <-> 1` に切替える（リクエスト当たり 0 割付・秒更新時も 0 割付・送信中バッファの破壊ゼロ） |
| **既存 Scheme 回帰ゼロ保証** | `check_scheme_no_diff` の差分発生 | `proteus_bv_index_u8_simd` / `proteus_bv_find_crlf2_simd` スタブは参照時のみ出力（オンデマンド出力ガード）し、`make check_scheme_no_diff` **0 diff lines** を維持する |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) — SSE2 命令（`pcmpeqb`/`pmovmskb`/`movd`/`punpcklbw`/`punpcklwd`/`pshufd`）および AVX2 VEX エンコーディング（`vmovdqu`/`vpbroadcastb`/`vpcmpeqb`/`vpmovmskb`/`vzeroupper`/`xgetbv`、`ymm0..ymm15`）の追加
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) — `proteus_cpu_simd_level`、`proteus_detect_simd_level`、`proteus_bv_index_u8_simd`、`proteus_bv_find_crlf2_simd` のオンデマンド出力（検証用 `PROTEUS_SIMD_FORCE=sse2|scalar` 環境変数オーバーライド対応）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) — `bytevector-index-u8`（4 引数）および `bytevector-find-crlf2`（3 引数）の `%direct-call` / `%jump` 双方での x86-64 ランタイムスタブ直接降格（`*x86-bv-simd-scan-used*` オンデマンド有効化）
- [x] [bytevector.scm](../../../../lib/core/bytevector.scm)、[base.sld](../../../../lib/scheme/base.sld)、[eval.scm](../../../../lib/core/eval.scm)、[string.scm](../../../../lib/core/string.scm)、[helpers.scm](../../../../src/core/helpers.scm)、[driver.scm](../../../../src/driver/driver.scm)、[jit.scm](../../../../src/driver/jit.scm)、[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — VM / CNG / JIT / AArch64 / C / Wasm 向けポータブルスカラー実装・`(scheme base)` エクスポート・標準ライブラリシンボル登録・セッション状態リセット・VM `%vm-export-arg-deep` / `%vm-export-arg-for-proc` の厳密 `pair?` 判定修正
- [x] [http.sld](../../../../lib/proteus/net/http.sld) & [http_impl.scm](../../../../lib/proteus/net/http_impl.scm) — `%http-bv-index-u8` / `%http-bv-index-crlf` / `%http-bv-index-crlf2` の新プリミティブ配線、`http-static-response` / `make-http-static-responder`（`%http-static-resp` ダブルバッファキャッシュ）のエクスポートと `%http-valid-resp?` / `%http-serialize-response` / `%http-dp-process-buf` ゼロ割付高速経路への統合
- [x] [test_simd_byte_scan_and_http_static_cache.sh](../../../../tests/runtime/test_simd_byte_scan_and_http_static_cache.sh)（新規） — 0..4096 全境界差分・`PROT_NONE` ガードページ OOB 検証・SSE2/AVX2/スカラー一致・`http-static-responder` ゼロ割付 KA/Close ＆ 1 秒 `Date` 更新・CWE-113/400・マルチエンジンパリティ・SIMD/HTTP ベンチマーク
- [x] [test_runtime.mk](../../../../mk/test_runtime.mk) — `test_simd_byte_scan_and_http_static_cache` ターゲット登録

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1374-avx2-byte-scan-and-http-static-responder`

### Phase 1: ポータブルプリミティブ (`lib/core/bytevector.scm`, `lib/scheme/base.sld`, `lib/core/eval.scm`, `src/vm/bytecode_vm.scm`)
1. `bytevector-index-u8` `(bv byte start end)` と `bytevector-find-crlf2` `(bv start end)` の境界安全スカラー実装を [bytevector.scm](../../../../lib/core/bytevector.scm) に追加し、[base.sld](../../../../lib/scheme/base.sld) / [eval.scm](../../../../lib/core/eval.scm) / [helpers.scm](../../../../src/core/helpers.scm) 等に登録する（VM / CNG / JIT / AArch64 / C / Wasm でもそのまま動作）。
2. 不正範囲（`start < 0`、`start > end`、`end > (bytevector-length bv)`、または `crlf2` での `(- end start) < 4`）は `#f` を返す契約を統一する。

### Phase 2: x86-64 アセンブラ SSE2 / AVX2 VEX エンコーディング (`144a_x86_assembler.scm`)
1. `ymm0..ymm15` レジスタ定義と 2/3 バイト VEX プレフィックスエンコーダを追加する。
2. SSE2（`movd`, `punpcklbw`, `punpcklwd`, `pshufd`, `pcmpeqb`, `pmovmskb`）および AVX2（`vmovdqu`, `vpbroadcastb`, `vpcmpeqb`, `vpmovmskb`, `vzeroupper`, `xgetbv`）を実装する。
3. `--target=elf` と `--target=asm`（GNU `as`）の生成マシンコードが `objdump -d` で一致することを単体確認する。

### Phase 3: x86-64 SIMD ランタイムスタブ ＆ LIR 降格 (`140e_x86_runtime_stubs.scm`, `140a_x86_isel.scm`)
1. `proteus_detect_simd_level`: `cpuid(1)` (`OSXSAVE`+`AVX`) → `xgetbv(0)` (`XCR0[2:1]==11b`) → `cpuid(7,0)` (`AVX2`) を検証し、`.bss` の `proteus_cpu_simd_level` へキャッシュする。テスト再現性のため、`PROTEUS_SIMD_FORCE=sse2|scalar` が設定された場合のみ強制ダウングレードを許容する。
2. `proteus_bv_index_u8_simd` & `proteus_bv_find_crlf2_simd`:
   - 冒頭で境界検証、`rem >= 32` なら AVX2 32B ループ（全出口で `vzeroupper`）、`rem >= 16` なら SSE2 16B ループ、残り `0..15`B はスカラー 1B ループで走査する。
   - `find_crlf2` は `\r` の探索上限を `end - 3` とし、ヒット位置で `dword ptr [base + pos] == 0x0A0D0A0D` を検査、偽陽性なら次バイトから再開する。
3. [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) で `bytevector-index-u8` / `bytevector-find-crlf2` を直接スタブ呼び出しへ降格する。スタブは参照時のみ出力し、`check_scheme_no_diff` **0 diff lines** を保証する。

### Phase 4: HTTP スキャナ配線 ＆ `make-http-static-responder` (`lib/proteus/net/http.sld`, `lib/proteus/net/http_impl.scm`)
1. `%http-bv-index-u8` → `bytevector-index-u8`、`%http-bv-index-crlf2` → `bytevector-find-crlf2`、`%http-bv-index-crlf` → `bytevector-index-u8`（`13` 探索＋次バイト `10` 検証）へ接続する。
2. `http-static-response` と `make-http-static-responder` `(status content-type body)` を追加・エクスポートする。
   - 構築時に `%http-validate-header-bv!`（CWE-113）および `*http-max-static-file-bytes*` 上限（CWE-400）を検証する。
   - `%http-static-resp` レコード: `#(%http-static-resp ka-slot close-slot date-offset status-bv #f #f)`（各スロットは `#(buf0 buf1 active-idx cached-sec)`）。
   - 事前連結された 4 枚の連続バイト列（KA ×2、Close ×2）を保持し、秒更新時のみ非アクティブ側の `date-offset` に 29B `Date` を上書きしてインデックスを切り替える。
3. `%http-valid-resp?`、`%http-serialize-response`、および `%http-dp-process-buf`（`socket-try-send-all` ゼロ割付高速経路）へ `%http-static-resp` 分岐を統合する。

### Phase 5: E2E テスト ＆ ベンチマーク
1. [test_simd_byte_scan_and_http_static_cache.sh](../../../../tests/runtime/test_simd_byte_scan_and_http_static_cache.sh) を作成し、[test_runtime.mk](../../../../mk/test_runtime.mk) へ登録する:
   - 長さ `0..4096` の全境界（マッチ位置 `0..len-1`・非マッチ・分断 `\r\n\r`・範囲外引数）で AVX2 / SSE2 / スカラー 3 経路が 100% 一致。
   - `mmap` + `PROT_NONE` ガードページ直前終端配置テストで OOB 読取 `0` 件を実証。
   - `make-http-static-responder` の CWE-113（CRLF/NUL 拒否）・CWE-400（サイズ上限）・KA/Close 双方のゼロ割付応答・1 秒経過時の RFC 9110 `Date` インプレース更新を検証。
   - `proteus` / `proteus-cng` / `proteus-vm` / AOT のマルチエンジンパリティおよび HTTP スループット／GC 回数ベンチマークを実施。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `bytevector-index-u8` / `bytevector-find-crlf2` が長さ `0..4096` の全境界パターン（マッチ位置 `0..末尾`・非マッチ・改行分断 `\r\n\r`・不正範囲）で AVX2 / SSE2 / スカラー全 3 経路（`--target=asm` および `--target=elf`）にて 100% 一致すること
- [x] `PROT_NONE` ガードページ直前バッファテストで OOB 読取（CWE-125）が 0 件であること
- [x] `make-http-static-responder` が CWE-113/CWE-400 検証を満たし、HTTP/1.1 Keep-Alive / Close 双方で定常リクエスト当たりゼロヒープ割付応答を返し、1 秒周期の RFC 9110 `Date` 更新がダブルバッファで安全に反映されること
- [x] `proteus`・`proteus-cng`・`proteus-vm`・AOT で [test_http_alloc_and_date_cache.scm](../../../../tests/srfi/test_http_alloc_and_date_cache.scm) および新規静的レスポンダーテストが PASS すること
- [x] HTTP ベンチマークでスループット（req/sec）向上および GC アロケーション／回数削減が実測記録されること
- [x] `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff lines**）、`make test_http_alloc_and_date_cache`、`make test_http_low_rss_footprint`、`make test_simd_byte_scan_and_http_static_cache`、`make lint_sexpr`、および 3 段階 `./bootstrap.sh`（`stage2 == stage3`）+ `make -j4 jit cng vm` がすべて PASS すること

---

## 7. 実装結果・検証エビデンス

### 7.1 マイクロベンチマーク実測結果（`test_simd_byte_scan_and_http_static_cache` Group 6）
- **SIMD Bytevector 走査**（512 B × 200,000 + 4,096 B × 50,000, best of 3）:
  | 経路 | 所要時間 | スループット | スカラー比 |
  | :--- | ---: | ---: | ---: |
  | `scalar` | `126.7 ms` | `2,313 MB/s` | `1.0x` |
  | `sse2` | `14.7 ms` | `19,986 MB/s` | `8.6x` |
  | `avx2` | **`8.9 ms`** | **`32,813 MB/s`** | **`14.2x`** |
- **HTTP 静的レスポンダー割付削減**（50,000 回 `201 Created`, `Connection: close`）:
  - 動的 `http-response-close`: `dyn_bytes = 2,400,000 B`
  - 事前連結ダブルバッファ `http-static-response`: **`sta_bytes = 0 B`（100% 割付削減）**

### 7.2 セキュリティ・エンコーディング・回帰検証結果
- **内部 ELF アセンブラ vs GNU `as` エンコーディング一致**: `14/14 PASS`（`proteus_detect_simd_level`: 59 命令、`proteus_bv_index_u8_simd`: 77 命令、`proteus_bv_find_crlf2_simd`: 87 命令の完全デコード一致）。
- **CWE-125 `PROT_NONE` ガードページ検証**: `avx2` / `sse2` / `scalar` 全 3 経路 × 20 長さで `SIGSEGV = 0`（境界外読取ゼロを実証）。
- **CWE-113 / CWE-400 / CWE-362**: ヘッダ CRLF/NUL 拒否、ボディサイズ上限検証、10,000 回 KA+Close ゼロ割付、1 秒経過時ダブルバッファ `Date` 更新、ループバック HTTP E2E をすべて PASS。
- **`proteus-vm` / `proteus --mode=tiered` 潜在不具合修正**: [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) の `%vm-export-arg-deep` / `%vm-export-arg-for-proc` で分岐位置 `(pair? val)` がホスト `call/cc` 継続（`tag=1`, `hdr=32`）をペアと誤判定していた問題を値位置 `(eq? (pair? val) #t)`（厳密 `hdr=4` 検査）へ是正し、`*vm-identity-export-syms*` に `bytevector-index-u8` / `bytevector-find-crlf2` を登録。
- **品質ゲート**:
  - 3 段階 `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256: `8bda89384d8138dd5849f24e3b1bb28e56d4ba0e36434cf33183e88f3b32ea7f`, `bin/proteus-boot`: `15,067,696 B`）
  - `make -j4 jit cng vm`: **PASS**
  - `make test_simd_byte_scan_and_http_static_cache`: **PASS**（`PASS=26 FAIL=0`）
  - `make test_proteus_net_libs`: **PASS**（全 5 モード + AOT ELF + 3 サーバ × 5 モード + zero-embed + hot-reload）
  - `make test_http_alloc_and_date_cache`: **PASS**（全 5 モード + AOT + ゼロ割付 E2E）
  - `make test_http_low_rss_footprint`: **PASS**（`22/22` + `5/5`）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff lines**）
  - `make test_verify_regression`: **PASS**（`73 passed, 0 failed`）
  - `bash .githooks/pre-commit` / `python3 scripts/verify_markdown_links.py --check`: **PASS**
