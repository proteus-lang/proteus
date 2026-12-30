---
ID: 1410
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Playground 共有 URL の deflate-raw 圧縮・バージョン付きフラグメント化 ＆ 長大ペイロード保護 (ID: 1410)

## 1. 概要 / Summary（現状監査結果）
実コード監査により、現在の Playground 共有 URL 実装（[playground.js](../../../../site/playground.js)）は以下の状態にあることが確認された：

1. **既存方式**: クエリパラメータではなく URL フラグメント（`#pg=<base64url>`）を採用し、`{ v: 1, p, s, i, f, d, t }` の構造化 JSON 状態を保持している（`L824–827`: `SHARE_MAX_HASH = 16384`, `SHARE_MAX_SOURCE = 8192`, `SHARE_MAX_INPUT = 1024`, `SHARE_MAX_FUEL = 100000`）。
2. **URL 肥大化**: `encodeShareState()`（`L3623–3637`）は `toBase64Url(JSON.stringify(payload))` で非圧縮 UTF-8 をそのまま Base64url 化しており、括弧・予約語の多い Scheme / C99 / Rule DSL でも元の約 1.33 倍に膨張する。さらに既定値フィールド（`i: ""`, `f: 10000`, `d: true`, `t: "x86-64"`）も毎回出力している。
3. **無言切り捨て**: `shareBtn` クリックハンドラ（`L5332–5344`）は `sourceArea.value.slice(0, SHARE_MAX_SOURCE)` 等で超過分を無言で切り捨てており、警告やソースダウンロード等の代替導線がない。
4. **非同期復元基盤**: `init()`（`L4941`）は既に `async` 関数のため、`await decodeShareHashAsync(window.location.hash, validIds)` を自然に組み込める。
5. **テスト環境**: ホスト環境は Node `v18.19.1` で `CompressionStream("deflate")` / `DecompressionStream("deflate")` をネイティブサポートする一方、`"deflate-raw"` は未対応（`TypeError: The argument 'format' is invalid. Received 'deflate-raw'`）であるため、本番コードは **`#v2:`（`deflate-raw` 主系）＋ `#v2z:`（`deflate` 自動フォールバック）＋ `#pg=`（非圧縮 v1 後方互換／短小入力・非対応環境フォールバック）** の 3 階層構成とし、[test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh) では `node:zlib`（`createDeflateRaw` / `createInflateRaw`）シム経由の `#v2:` 経路とネイティブ `CompressionStream("deflate")` 経由の `#v2z:` 経路の両方をゼロ依存で検証する。
6. **GitHub Pages 静的セキュリティ制約**: [verify_pages_site.py](../../../../scripts/verify_pages_site.py) により、厳格 CSP（`default-src 'self'`, `script-src 'self'`, `unsafe-inline` / `unsafe-eval` 禁止）・`innerHTML` / `outerHTML` / `insertAdjacentHTML` / `localStorage` / インライン `on*`・`style` 禁止が強制される。

本 Issue ではゼロ外部依存のまま、**(1) `deflate-raw` + Base64url のバージョン付きフラグメント `#v2:<base64url>`（および `deflate-raw` 非対応環境向け `#v2z:<base64url>` 自動フォールバック、既定値省略付きコンパクト JSON）**、**(2) 既存 `#pg=<base64url>` との 100% 後方互換＆未対応ブラウザ自動フォールバック**、**(3) CWE-409（Zip Bomb）有界展開ストリーム防御**、および **(4) 長大ペイロード警告＆ソースダウンロード代替導線 UI** を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1407 (Playground Codegen Preview DCE UX・共有 URL 永続化)](./1407-playground-dce-ux-default-on-metrics-share-url-and-targets.md)
  - [playground.js](../../../../site/playground.js)
  - [playground.html](../../../../site/playground.html)
  - [styles.css](../../../../site/styles.css)
  - [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
  - [verify_pages_site.py](../../../../scripts/verify_pages_site.py)

---

## 3. 脅威モデル ＆ セキュリティ不変条件 / Threat Model & Security Invariants

| 脅威 / CWE | リスク | 対策 / 不変条件 |
| :--- | :--- | :--- |
| **CWE-409** (Zip Bomb / 圧縮爆弾 DoS) | 悪意ある短小 `#v2:` ハッシュが展開時に数 MB〜GB へ膨張し、ブラウザタブがメモリ枯渇・フリーズする | ・`new Response(ds.readable).arrayBuffer()` のような無制限展開は**全面禁止**<br>・`decompressDeflateRawBounded(bytes, SHARE_MAX_DECOMPRESSED_BYTES)`（`32768` B）で `ds.readable.getReader()` のチャンク累積バイト数を監視し、上限超過時は即 `reader.cancel()` して `null` を返却<br>・`writer.write()` / `writer.close()` の拒否も適切に捕捉し、未処理 Promise 拒否を発生させない |
| **CWE-20** (不正入力・スキーマ逸脱) | 不正プレフィックス、壊れた Base64url/UTF-8、未知バージョン・プリセット・ターゲット値により UI 状態が破損する | ・厳格なプレフィックス分岐（`#v2:` / 旧 `#pg=`）<br>・Base64url 文字集合検証（`/^[A-Za-z0-9_-]+$/`）および UTF-8 `{ fatal: true }` デコード<br>・共通 `validateSharePayload(data, expectedVersion, validPresetIds)` で `v`（`#pg=` は `1`、`#v2:` は `2`）・`p`（許可リスト）・`t`（許可リスト）・`d`（boolean）・`s`/`i` 長上限・`f` 有限整数クランプ（`1..SHARE_MAX_FUEL`）を検証 |
| **CWE-400** (長大ハッシュ・無言切り捨て) | 過大なフラグメントや SNS 切断、または無言スライスによるユーザーコード欠損 | ・展開前に `rawHash.length > SHARE_MAX_HASH`（`16384`）を即拒否<br>・圧縮後 URL 長が `SHARE_WARN_URL_CHARS`（`4096`）を超えた場合に警告表示<br>・`source > SHARE_MAX_SOURCE`、`input > SHARE_MAX_INPUT`、または `hash > SHARE_MAX_HASH` の場合は無言切り捨てを行わず、JA/EN 警告とワンクリック・ソースダウンロード代替導線を提示 |
| **CWE-79 / CSP** (DOM XSS・Pages 静的制約) | 共有通知・ファイル名等を通じた XSS や CSP 違反 | ・DOM 更新は `textContent` のみ（`innerHTML` 等ゼロ）<br>・インラインイベントハンドラ / `style` 属性ゼロ<br>・`Blob` ダウンロードはプリセット種別に基づく固定ファイル名（`proteus-snippet.<ext>`）のみ使用し、発行後 `URL.revokeObjectURL` で解放 |
| **後方互換 ＆ プライバシー** | 既存共有リンク破損・コードのサーバ送信 | ・URL フラグメント（`#v2:` / `#pg=`）のみ使用（HTTP リクエスト・アクセスログへ非送信）<br>・旧 `#pg=<base64url>`（`d`/`t` 省略含む）を 100% 後方互換復元<br>・`CompressionStream` 非対応環境、または `#v2:` がコンパクト `#pg=` 以上になる短小入力では自動的に `#pg=` へフォールバック |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [playground.js](../../../../site/playground.js) — `SHARE_WARN_URL_CHARS` / `SHARE_MAX_DECOMPRESSED_BYTES` 定数、`buildCompactSharePayload`、`validateSharePayload`、`bytesToBase64Url` / `base64UrlToBytes`、`compressStream` / `decompressStreamBounded`（`deflate-raw` 主系 `#v2:` ＋ `deflate` フォールバック `#v2z:`）、`encodeShareHashAsync`、`decodeShareHashAsync`、`downloadCurrentSource`、JA/EN i18n 文言、`shareBtn` / `init()` 接続
- [x] [playground.html](../../../../site/playground.html) — `#pg-share-notice` 内に `#pg-share-dl-source` ボタン（既定 `hidden`）を追加
- [x] [styles.css](../../../../site/styles.css) — `#pg-share-notice[data-level="warn"]` および `.pg-share-actions` の軽量スタイル追加
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh) — `#v2:`（`deflate-raw` シム）・`#v2z:`（ネイティブ `deflate`）・旧 `#pg=` 互換・未対応環境フォールバック・CWE-20 / CWE-400 / CWE-409（Zip Bomb）負例テスト追加
- [x] [verify_pages_site.py](../../../../scripts/verify_pages_site.py) — 静的 CSP・禁止 API・アセット整合ゲートが 0 エラーで通過することを確認（規約緩和なし）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1410-playground-compressed-share-url`

### Phase 1: 定数・コンパクトペイロード設計 ＆ 共通バリデータ (`site/playground.js`)
1. 定数を追加する：
   - `SHARE_WARN_URL_CHARS = 4096`
   - `SHARE_MAX_DECOMPRESSED_BYTES = 32768`
   - `SHARE_DEFAULT_FUEL = 10000`, `SHARE_DEFAULT_TARGET = "x86-64"`
2. `buildCompactSharePayload(state, version)` を追加し、`v: 2`（およびフォールバック `v: 1`）で既定値フィールド（`i: ""`, `f: 10000`, `d: true`, `t: "x86-64"`）を省略する。
3. 既存の検証ロジックを `validateSharePayload(data, expectedVersion, validPresetIds)` へ抽出し、`#pg=`（`v === 1`）と `#v2:`（`v === 2`）で共通化する（省略フィールドは既定値へ安全復元）。

### Phase 2: ゼロ依存 `deflate-raw` 圧縮／有界展開パイプライン (`site/playground.js`)
1. `bytesToBase64Url(bytes)`（チャンク変換で長大配列のスタック溢れ回避）および厳格 `base64UrlToBytes(b64u)`（`/^[A-Za-z0-9_-]*$/` 検証）を実装する。
2. `compressDeflateRaw(bytes)` および CWE-409 対策の `decompressDeflateRawBounded(bytes, maxBytes)`（`ds.readable.getReader()` で累積バイト数を監視し、超過時に `reader.cancel()` して `null` 返却）を実装する。
3. `encodeShareHashAsync(state)` を実装する：
   - `source.length > SHARE_MAX_SOURCE` または `input.length > SHARE_MAX_INPUT` の場合は無言切り捨てせず `{ oversized: true }` を返す。
   - `CompressionStream` 利用可能時は `deflate-raw` 圧縮の `#v2:<base64url>` を生成し、コンパクト `#pg=<base64url>` より短い場合のみ `#v2:` を採用する（短小入力での膨張を防止）。
   - 生成ハッシュ長が `SHARE_MAX_HASH` を超える場合は `{ oversized: true }`、URL 長が `SHARE_WARN_URL_CHARS` 超なら `warnLong: true` を返す。
4. 既存の同期 `decodeShareHash(rawHash, validPresetIds)` を旧 `#pg=` 用に残しつつ、`#v2:` / `#pg=` 両対応の `decodeShareHashAsync(rawHash, validPresetIds)` を追加する。

### Phase 3: 長大ペイロード警告 ＆ ソースダウンロード代替導線 UI (`site/playground.html`, `site/playground.js`, `site/styles.css`)
1. `site/playground.html` の `#pg-share-notice` 内に `#pg-share-dl-source` ボタン（既定 `hidden`）を追加する（CSP 準拠・外部 JS バインドのみ）。
2. `downloadCurrentSource()` を実装し、プリセット種別に応じた固定ファイル名（`proteus-snippet.scm` / `proteus-snippet.c` / `proteus-snippet.rules`）で `Blob` ダウンロードを実行後、`URL.revokeObjectURL` で解放する。
3. JA/EN i18n キー（`shareCopiedCompressed`, `shareLongUrlWarn`, `shareTooLongNotice`, `shareDownloadSourceBtn`, `shareInvalidNotice`）を追加し、`shareBtn` クリックハンドラを `async` 化、`init()` を `await decodeShareHashAsync(...)` へ切替える。

### Phase 4: E2E ＆ セキュリティ負例テスト (`tests/backend/test_playground_site_e2e.sh`)
1. Node.js テストブロック（`L564–605` 付近）を拡張し、以下を検証する：
   - `#v2:` ラウンドトリップ（日本語/Unicode、非既定 `d`/`t`/`f`/`i`、既定値省略復元）
   - 代表的 ~2–4 KiB Scheme スニペットで `#v2:` URL 長が非圧縮 `#pg=` の `60%` 未満になる圧縮率
   - 旧 `#pg=<base64url>` 後方互換（`d`/`t` 有無双方）
   - `CompressionStream` 非対応フォールバック時の `#pg=` 出力・復元
   - CWE-409 Zip Bomb（`"A".repeat(65536)` を `deflate-raw` 圧縮したペイロード）が上限超過で安全に `null` 返却されること
   - 破損 `deflate-raw`・不正 Base64url 文字・超過ハッシュ（`> 16384`）・不正 `v`/`p`/`t`/`d`・`fuel=0` クランプの各負例
   - 無言切り捨てを行わず `oversized: true` を返すこと
2. `make test_playground_site_e2e`、`python3 scripts/verify_pages_site.py`、`bash .githooks/pre-commit` を実行し全合格を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] ゼロ外部依存の `deflate-raw` + Base64url `#v2:<base64url>` 形式（および `deflate-raw` 非対応環境向け `#v2z:<base64url>` 自動フォールバック）と既定値省略 JSON により、代表的な 2–4 KiB Scheme スニペットの共有 URL 長が非圧縮 `#pg=` 比で **40% 以上短縮**（実測 **`-93%`**）されること
- [x] 既存の非圧縮 `#pg=<base64url>` 共有 URL（`d` / `t` 省略含む）が 100% 後方互換で復元でき、`CompressionStream` 非対応環境および圧縮で短縮されない短小入力では自動的に `#pg=` へフォールバックすること
- [x] CWE-409（Zip Bomb: `65,536 B` 展開相当の `deflate-raw` / `deflate` 入力）、破損圧縮データ、不正 Base64url、長大ハッシュ（`> 16384`）、およびスキーマ逸脱（CWE-20）が安全に `null` 拒否されること
- [x] 長大 URL（`> 4096` 文字）で警告通知が表示され、上限超過時は無言切り捨てせず警告＋ワンクリック・ソースダウンロード代替導線（`proteus-snippet.<ext>`）が提示されること
- [x] `make test_playground_site_e2e`、`python3 scripts/verify_pages_site.py`、`python3 scripts/verify_markdown_links.py --check`、および `bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 実装結果・検証エビデンス
- **3 階層フォーマット設計**:
  1. `#v2:<base64url>`（主系）: `CompressionStream("deflate-raw")`（18 B gzip / 6 B zlib ヘッダなし最小オーバーヘッド）＋ 既定値省略 JSON（`v: 2`）。
  2. `#v2z:<base64url>`（フォールバック）: `"deflate-raw"` 非対応環境（Node `v18.19.1`・Chrome 80–102 等）で自動的に `CompressionStream("deflate")` へ切替（`v: 2`）。
  3. `#pg=<base64url>`（後方互換・非膨張フォールバック）: 既存 v1 共有リンクの 100% 互換復元、および `CompressionStream` 非対応環境・短小入力向け。
- **圧縮率実測**（約 2.5 KiB Scheme スニペット、旧 `#pg=` 基準 `3,846` 文字）:
  - `#v2:` (`deflate-raw`): `3,846 → 273` 文字（**`-93%`**）
  - `#v2z:` (`deflate` フォールバック): `3,846 → 282` 文字（**`-93%`**）
- **セキュリティ防御**:
  - **CWE-409 (Zip Bomb)**: `decompressStreamBounded` で `ds.readable.getReader()` チャンク累積バイト数を監視し、`SHARE_MAX_DECOMPRESSED_BYTES = 32768` 超過時に `reader.cancel()` + `writer.abort()` で即座に `null` 拒否（`#v2:` / `#v2z:` 双方の `65,536 B` ペイロードで検証済）。
  - **CWE-20**: 厳格プレフィックス分岐、Base64url 文字検証、`TextDecoder("utf-8", { fatal: true })`、および `validateSharePayload`（`v`, `p`, `t`, `d`, `s`, `i`, `f`）検証。
  - **CWE-400 / CWE-79**: `source`/`input`/`hash` 超過時に無言切り捨てせず `shareTooLongNotice` / `shareLongUrlWarn` 警告＋固定名 `proteus-snippet.<ext>` のソースダウンロード代替導線（`#pg-share-dl-source`）を表示（`textContent` のみ使用、CSP 準拠）。
- **品質ゲート検証結果**（コンパイラ／ランタイム変更なしのため `./bootstrap.sh` スキップ）:
  - `make test_playground_site_e2e`: **PASS**（all 4 groups verified, DOM ID 210/210, HTTP 200 on all 25 assets）
  - `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML files, 5 JS files, 11 required assets, manifest verified）
  - `bash .githooks/pre-commit`: **PASS**（Zero Gauche, `lint_sexpr` 765 files, R7RS traceability 202 `.sld` + 86 `.scm`, module headers 0 errors, stub sigs 31/54/7, public claims, markdown links 122 files 0 errors, residual ulisp check）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff lines** across 2 Scheme suites, baseline=`f669521`）
  - `make test_verify_regression`: **PASS**（73/73 assertions）
