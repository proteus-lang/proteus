---
ID: 1381
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] CWE-22/59/409 防御付き純粋 Scheme .tar.gz（deflate/ustar）展開器 ＆ コンテンツアドレス・モジュールキャッシュ（.ucng / .ubc 自動連携） (ID: 1381)

## 1. 概要 / Summary
分散パッケージ取得において、外部 `tar` / `gzip` コマンドへシェル委譲する設計は Proteus のゼロ依存思想に反するだけでなく、パッケージマネージャ最大級の脆弱性領域である **Tar-Slip / Zip-Slip（CWE-22）・シンボリックリンク脱出（CWE-59）・Gzip 解凍ボム（CWE-409）** の温床になる。

本 Issue では以下を構築し、外部コマンドゼロ依存で安全かつ高速なモジュール展開・キャッシュ基盤を実現する。
1. **純粋 Scheme 有界 `gzip` (RFC 1952) / `deflate` (RFC 1951) ＋ `ustar`/`pax` 展開器**:
   - 絶対パス・`..`・制御文字・シンボリックリンク／ハードリンク／デバイスノード・重複エントリをすべて Fail-Closed 拒否。
   - 展開バイト数上限・展開ファイル数上限・圧縮比上限（CWE-409）を厳格強制し、CRC32 および全体 SHA-256（[sha256.sld](../../lib/proteus/contrib/sha256.sld)）を検証してから一時ディレクトリ→原子的リネームで確定する。
2. **コンテンツアドレス・モジュールキャッシュ（`$PROTEUS_CACHE/mod/sha256/<digest>/`）＆ `.ucng` / `.ubc` 直結**:
   - モジュール展開先をツリーハッシュに基づく読み取り専用コンテンツアドレス配置とし、展開直後または初回 `import` 時に [ucng_cache.scm](../../src/driver/ucng_cache.scm) で `.ucng` / `.ubc` を生成して `(source_sha256, abi_fingerprint)` で即時 stale 検知する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1150 (Per-Library .ubc/.ucng Cache & AOT Split Object Linking)](./closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [ucng_cache.scm](../../src/driver/ucng_cache.scm)
  - [sha256.sld](../../lib/proteus/contrib/sha256.sld)
- 前提・連携 Issue:
  - [Issue #1379 (proteus.mod / proteus.sum スキーマ ＆ ツリーハッシュ)](./1379-proteus-mod-manifest-sum-mvs-and-unified-sld-resolver.md)
  - [Issue #1382 (統合ドライバ proteus mod CLI サブコマンド群)](./1382-proteus-mod-cli-init-get-tidy-verify-vendor-and-offline.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `lib/proteus/archive/deflate.sld`（新規：RFC 1951/1952 純粋 Scheme 有界展開器）
- [ ] `lib/proteus/archive/tar.sld`（新規：CWE-22/59/409 堅牢化 `ustar`/`pax` 展開器）
- [ ] `src/core/mod_cache.scm`（新規：コンテンツアドレスキャッシュ＆原子的展開＆`.ucng`/`.ubc` 連携）
- [ ] [ucng_cache.scm](../../src/driver/ucng_cache.scm)
- [ ] `tests/runtime/test_archive_targz_security_and_mod_cache.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1381-mod-safe-targz-and-content-cache`

> （`polish-issue` フェーズで詳細化予定）

1. RFC 1951（非圧縮・固定ハフマン・動的ハフマン）＋ RFC 1952（gzip ヘッダ・CRC32・ISIZE 検証）を純粋 Scheme（ゼロ外部依存・有界メモリ上限付き）で実装する。
2. `ustar`（および `pax` 長パス拡張）リーダーを実装し、GitHub アーカイブのトップディレクトリ剥離（`strip-components=1` 相当）を安全に行ったうえで、パストラバーサル・symlink・解凍ボム・不正チェックサムをすべて Fail-Closed 拒否する。
3. コンテンツアドレスキャッシュへの原子的コミットと、展開済み `.sld` の `.ucng` / `.ubc` 自動プリコンパイル・`abi_fingerprint` 連動を統合する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 実標準ツール（`tar czf`）で作成した `.tar.gz` アーカイブが純粋 Scheme 展開器のみで CRC32 / SHA-256 検証付きで正確に展開され、既存キャッシュと統合されること
- [ ] Tar-Slip（`../evil`・`/etc/passwd`）・symlink 脱出・Gzip 解凍ボム・破損 CRC32・SHA-256 不一致の全攻撃ベクタが Fail-Closed で拒否され、キャッシュへゴミを残さないこと
- [ ] キャッシュ内 `.sld` の `.ucng` / `.ubc` プリコンパイルと `source_sha256` / `abi_fingerprint` による改ざん・ABI 不一致検知が PASS すること
- [ ] `make test_r7rs_traceability`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
