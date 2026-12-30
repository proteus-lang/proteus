# [DSN-39] Proteus 分散モジュール管理（`proteus mod`）＆ ケイパビリティ・サプライチェーン基盤設計書

- **文書番号**: `DSN-39`
- **文書ステータス**: `ACTIVE (Design Established; Tracked in Issues #1379–#1385)`
- **上位・関連文書**:
  - [[DSN-33] Proteus 全体アーキテクチャ設計書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
  - [[DSN-33-14] 外部 ABI 輸出工場 ＆ Polyglot 双方向連携設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [[DSN-33-42] LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証（TV）設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [[DSN-33-45] コンパイラ内蔵 Self-SAST / IR DAST・多層差分オラクル ＆ ハードニング C99 設計書](DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)
  - [[DSN-33-46] Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証（equiv / Superopt）設計書](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [[DSN-38] Zero-libc ネットワーク ＆ TCP / HTTP サーバ・クライアント基盤設計書](DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [[MNG-01] 文書管理・ドキュメント台帳](../processes/MNG-01-document_ledger.md)
- **対象サブシステム**: `src/core/mod_*.scm`, `src/driver/mod_*.scm`, `lib/proteus/net/{uri,http/client}.sld`, `lib/proteus/archive/{deflate,tar}.sld`, `src/driver/ucng_cache.scm`, `src/frontends/scheme/010_library.scm`

---

## 目次

- [1. 設計思想：なぜ Go Modules 型 × 純粋 S 式なのか](#1-設計思想なぜ-go-modules-型--純粋-s-式なのか)
- [2. `proteus.mod` / `proteus.sum` / `proteus.work` S 式スキーマ](#2-proteusmod--proteussum--proteuswork-s-式スキーマ)
- [3. MVS 依存解決・統一 `.sld` 探索規約・名前空間衝突防御](#3-mvs-依存解決統一-sld-探索規約名前空間衝突防御)
- [4. ゼロ外部依存フェッチ・安全展開・コンテンツアドレスキャッシュ](#4-ゼロ外部依存フェッチ安全展開コンテンツアドレスキャッシュ)
- [5. 宣言的ケイパビリティ権限 ＆ Self-SAST サプライチェーン防壁](#5-宣言的ケイパビリティ権限--self-sast-サプライチェーン防壁)
- [6. CLI サブコマンド（`proteus mod`）・オフライン再現・SBOM・Dual-Mode 連携](#6-cli-サブコマンドproteus-modオフライン再現sbomdual-mode-連携)
- [7. 段階的実装ロードマップ（Issue トレーサビリティ）](#7-段階的実装ロードマップissue-トレーサビリティ)

---

## 1. 設計思想：なぜ Go Modules 型 × 純粋 S 式なのか

Proteus の基本原則（Zero-libc・自己完結型メタコンパイラ・S 式コア・決定論的ビルド・形式検証）に照らし、中央集権レジストリ（npm / PyPI 型）を初期構築するのではなく、**「Go Modules の概念・CLI 体系（`proteus mod` / `proteus.mod` / `proteus.sum` / `proteus.work`）＋ 純粋 S 式マニフェスト ＋ SHA-256 ツリーハッシュ検証 ＋ 既存 `.sld`/`.ucng` キャッシュ直結 ＋ デフォルト純粋ケイパビリティ SAST 防壁」** を採用する。

1. **R7RS `library` との概念分離**: R7RS-small の 1 ファイルは `(define-library ...)`（`.sld`）であり、1 つのバージョン付き配布単位には複数 `.sld`（例：`(proteus net tcp)` + `(proteus net http)`）が含まれる。この配布単位を `pkg` ではなく **`module`** と呼ぶことで用語衝突を排除する。
2. **中央レジストリ非依存 ＆ ゼロ外部ツール**: リポジトリ／アーカイブ URL を直接モジュール識別子とし、外部 `git` / `curl` / `tar` / `gzip` へ依存せず自前 `(proteus net uri)` + `(proteus net http client)` + 純粋 Scheme `.tar.gz` 展開器で完結する。
3. **ゼロ `postinstall` ＆ デフォルト純粋（Zero-Capability）**: インストール時任意コード実行を構造的に排除し、外部依存の権限を宣言的に制限する。

```mermaid
flowchart TB
    MOD["proteus.mod / proteus.sum / proteus.work<br/>(純粋 S 式・ゼロ eval パース)"] --> MVS["MVS 依存解決 ＆<br/>名前空間衝突検知 (MOD-COLLISION-001)"]
    MVS -->|"PROTEUS_OFFLINE=1 / vendor"| CACHE["コンテンツアドレスキャッシュ<br/>$PROTEUS_CACHE/mod/sha256/<h1-digest>/"]
    MVS -->|"オンライン取得"| FETCH["(proteus net uri) + (proteus net http client)<br/>TLS / リダイレクト上限 / SSRF 防御"]
    FETCH --> EXTRACT["純粋 Scheme deflate + ustar 展開器<br/>(CWE-22/59/409 防御・CRC32/SHA-256)"]
    EXTRACT --> CACHE
    CACHE --> CAP["Self-SAST ケイパビリティ監査<br/>(allow pure|fs|net|ffi → MOD-CAP-001)"]
    CAP --> UCNG[".ucng / .ubc 自動プリコンパイル<br/>(source_sha256 × abi_fingerprint)"]
    UCNG --> RESOLVE["統一 .sld リゾルバ<br/>(AOT / VM / JIT / proteus-cc 共通)"]
    CAP --> BUNDLE["proteus mod bundle<br/>(SPDX/CycloneDX SBOM + Axiom 証跡)"]
```

---

## 2. `proteus.mod` / `proteus.sum` / `proteus.work` S 式スキーマ

TOML や JSON 等の別パーサを増やさず、すべてゼロ `eval` の厳格 S 式スキーマ（CWE-20 / CWE-94 防御）で統一する。

### 2.1 `proteus.mod`（モジュール宣言・依存・ケイパビリティ・ローカル置換）

```scheme
(module "github.com/proteus-lang/my-dsl"
  (proteus-abi "1.0")
  (license "MIT")
  (require
    ("github.com/proteus-lang/net-uri" "v0.2.0"
      (allow pure))
    ("github.com/proteus-lang/fast-codec" "v1.1.0"
      (allow ffi)
      (url "https://github.com/proteus-lang/fast-codec/archive/v1.1.0.tar.gz")))
  (replace
    ("github.com/proteus-lang/net-uri" "../local-net-uri")))
```

- **`(allow ...)` 既定値**: 省略時は `(allow pure)`（ファイル I/O・ネットワーク・プロセス・FFI・`%raw-syscall`・動的 `eval` 一切禁止）。
- **Dual-Mode C99 拡張（[#1385](../issues/1385-mod-dual-mode-c99-and-portable-polyglot-modules.md)）**: `(c-sources (file "csrc/codec.c" (sha256 "...")))` と `(dual-mode-portable "lib/.../portable.sld")` により、ネイティブ AOT では内蔵 `proteus-cc`（C99 SAST 必須通過）で自動ビルドし、Wasm32 / VM では自動的にポータブル `.sld` へフォールバックする。

### 2.2 `proteus.sum`（アーカイブ＋ディレクトリツリー SHA-256 台帳）

アーカイブ再圧縮（gzip タイムスタンプ差異等）による誤不一致と展開済みキャッシュの改ざん検知を両立するため、アーカイブ SHA-256 と**展開後ディレクトリツリー正規化ハッシュ（`h1:<sha256>`）** の双方を固定する。

```scheme
(sum-v1
  ("github.com/proteus-lang/net-uri" "v0.2.0"
    (archive-sha256 "e3b0c442...")
    (tree-h1 "h1:9f86d081...")
    (proteus-abi "1.0")))
```

### 2.3 `proteus.work`（マルチモジュール・モノレポ開発オーバーレイ）

```scheme
(workspace
  (use "./dsl-core" "./net-client" "./app"))
```

`PROTEUS_WORK=off` 指定時はワークスペースを無視し、出荷ビルドの厳格ロック検証へ即座に切り替えられる（[#1384](../issues/1384-proteus-mod-bundle-sbom-attestation-and-workspace.md)）。

---

## 3. MVS 依存解決・統一 `.sld` 探索規約・名前空間衝突防御

- **MVS（Minimal Version Selection）**: 推移的依存グラフ内で各モジュールが要求する最小互換バージョン群の最大値を決定論的に選択する（SAT ソルバ不要・再現性 100%）。
- **統一 `.sld` 探索優先順位（4 ドライバ一本化）**:
  従来 [posix.scm](../../lib/core/posix.scm)・[driver.scm](../../src/driver/driver.scm)・[jit.scm](../../src/driver/jit.scm)・[c_driver.scm](../../src/driver/c_driver.scm) に分散していた `PROTEUS_LIB_PATH` 解決を単一規約へ統合する（[#1379](../issues/1379-proteus-mod-manifest-sum-mvs-and-unified-sld-resolver.md)）：
  1. ワークスペース（`proteus.work`）およびローカル `replace` 配下の `lib/`
  2. カレントモジュール自身の `lib/`
  3. `vendor/`（存在または `PROTEUS_OFFLINE=1` 優先）
  4. `proteus.mod` / `proteus.sum` で解決されたコンテンツアドレスキャッシュ内の各 `<mod-root>/lib/`
  5. `PROTEUS_LIB_PATH`（後方互換）
  6. Proteus 標準 `lib/`
- **名前空間衝突ガード（`MOD-COLLISION-001`）**: 異なる外部モジュールが同一の R7RS ライブラリ名（例：`(foo bar)`）を提供した場合、暗黙の優先上書きを行わず Fail-Closed エラーとする。

---

## 4. ゼロ外部依存フェッチ・安全展開・コンテンツアドレスキャッシュ

1. **`(proteus net uri)` ＆ `(proteus net http client)`（[#1380](../issues/1380-proteus-net-uri-and-http-client-with-tls-and-ssrf-guard.md)）**:
   RFC 3986 URI パーサとストリーミング HTTP/HTTPS クライアントを [tcp.sld](../../lib/proteus/net/tcp.sld) 上に構築する。GitHub 等の 301/302 リダイレクト追従に際し、リダイレクト回数上限・`https://` → `http://` ダウングレード禁止（CWE-319）・ループバック／プライベート IP への SSRF 防御（CWE-918）・最大ダウンロードサイズ上限（CWE-400）を強制する。
2. **純粋 Scheme 有界 `.tar.gz` 展開器（[#1381](../issues/1381-mod-safe-pure-scheme-targz-extractor-and-content-addressed-cache.md)）**:
   RFC 1951 (`deflate`) / RFC 1952 (`gzip`) + `ustar`/`pax` リーダーを純粋 Scheme で実装し、Tar-Slip（`..`・絶対パス：CWE-22）・symlink/hardlink/デバイス（CWE-59）・解凍ボム（展開サイズ・ファイル数・圧縮比上限：CWE-409）を完全遮断して原子的リネームでキャッシュへ確定する。
3. **`.ucng` / `.ubc` キャッシュ直結**:
   展開先 `$PROTEUS_CACHE/mod/sha256/<tree-h1>/` 内の `.sld` を [ucng_cache.scm](../../src/driver/ucng_cache.scm) で自動プリコンパイルし、`source_sha256` とホスト `abi_fingerprint` の一致により高速ウォーム起動と改ざん検知を両立する。

---

## 5. 宣言的ケイパビリティ権限 ＆ Self-SAST サプライチェーン防壁

外部モジュールをロード・検証する際、[sast.scm](../../src/core/sast.scm) のルールエンジン（`#1316`〜`#1320`）を用いて全 `.sld` / `include` ファイルの必要ケイパビリティ集合を静的算出する（[#1383](../issues/1383-mod-capability-permissions-and-sast-supply-chain-gate.md)）。

| ケイパビリティ権限 | 許可対象（既定は `pure` のみ） |
| :--- | :--- |
| `pure`（既定） | 純粋計算・R7RS 基礎データ構造のみ（I/O・ネットワーク・プロセス・FFI・`%raw-syscall`・`eval` 一切禁止） |
| `fs-read` / `fs-write` | ファイルシステム読取／書込プリミティブ |
| `net-connect` / `net-listen` | ソケットクライアント接続／サーバ待受（`(proteus net ...)` / SRFI 106） |
| `process` | 外部プロセス起動（`process-exec`） |
| `ffi` | `define-foreign` / `c-sources`（C99 セキュリティ SAST `#1317` 必須通過） |
| `raw-syscall` / `dynamic-eval` | 直接システムコール／動的 `eval`（明示監査対象） |

- 推移的依存が親モジュールの許可上限を超えて権限昇格する試行も静的に遮断し、`MOD-CAP-001`（CWE-250 / CWE-829）で構造化 `(diagnostic ...)` を返却する。

---

## 6. CLI サブコマンド（`proteus mod`）・オフライン再現・SBOM・Dual-Mode 連携

統合ドライバ `proteus`（[driver.scm](../../src/driver/driver.scm), [cli_common.scm](../../src/driver/cli_common.scm)）のサブコマンドとして以下を提供する（[#1382](../issues/1382-proteus-mod-cli-init-get-tidy-verify-vendor-and-offline.md), [#1384](../issues/1384-proteus-mod-bundle-sbom-attestation-and-workspace.md)）。

| サブコマンド | 責務 |
| :--- | :--- |
| `proteus mod init <path>` | 最小 `proteus.mod` 生成（現行カーネル ABI 自動設定） |
| `proteus mod get <url-or-mod>@<ver>` | 取得・安全展開・SHA-256 / `h1:` 計算・ケイパビリティ監査・`proteus.mod`/`proteus.sum` 原子的更新 |
| `proteus mod tidy` | R7RS 構文解析（`cond-expand` 考慮）で全 `(import ...)` を走査し不足追加・未使用削除 |
| `proteus mod verify` | `proteus.sum`・キャッシュツリーハッシュ・ABI 互換性・ケイパビリティ権限を全件検証 |
| `proteus mod vendor` | 全推移的依存をローカル `vendor/` へ展開（`PROTEUS_OFFLINE=1` エアギャップ再現ビルド対応） |
| `proteus mod graph` / `why <lib>` | 依存グラフ・参照理由を人間向け／S 式で出力 |
| `proteus mod bundle` | 決定論的 SBOM（SPDX / CycloneDX）・全ハッシュ・ケイパビリティ・Axiom 証跡バンドル出力（`--verify` 対応） |

---

## 7. 段階的実装ロードマップ（Issue トレーサビリティ）

| Stage | 対象内容 | 状態 / Issue |
| :---: | :--- | :--- |
| **Stage M1（基盤・解決規約）** | `proteus.mod` / `proteus.sum` S 式スキーマ・MVS・`h1:` ツリーハッシュ・4 ドライバ統一 `.sld` リゾルバ | **Open** ([#1379](../issues/1379-proteus-mod-manifest-sum-mvs-and-unified-sld-resolver.md)) |
| **Stage M2（ゼロ依存取得・安全展開）** | `(proteus net uri)` & `(proteus net http client)`（TLS/SSRF 防御）、純粋 Scheme `.tar.gz` 展開器 & コンテンツアドレスキャッシュ（`.ucng`/`.ubc` 直結） | **Open** ([#1380](../issues/1380-proteus-net-uri-and-http-client-with-tls-and-ssrf-guard.md), [#1381](../issues/1381-mod-safe-pure-scheme-targz-extractor-and-content-addressed-cache.md)) |
| **Stage M3（CLI・サプライチェーン防壁）** | `proteus mod` CLI（`init`/`get`/`tidy`/`verify`/`vendor`/`graph`/`why` + `PROTEUS_OFFLINE=1`）、宣言的ケイパビリティ権限 & Self-SAST 監査ゲート | **Open** ([#1382](../issues/1382-proteus-mod-cli-init-get-tidy-verify-vendor-and-offline.md), [#1383](../issues/1383-mod-capability-permissions-and-sast-supply-chain-gate.md)) |
| **Stage M4（監査・ワークスペース・Polyglot）** | `proteus mod bundle`（SBOM/Axiom 証跡）・`proteus.work` ワークスペース、Dual-Mode（C99 ネイティブ＋Pure Scheme ポータブル）モジュール統合 | **Open** ([#1384](../issues/1384-proteus-mod-bundle-sbom-attestation-and-workspace.md), [#1385](../issues/1385-mod-dual-mode-c99-and-portable-polyglot-modules.md)) |
