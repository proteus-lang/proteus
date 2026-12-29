---
ID: 1379
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] proteus.mod / proteus.sum S 式スキーマ・MVS 依存解決・ツリーハッシュ検証 ＆ 全実行系統一 .sld 解決規約 (ID: 1379)

## 1. 概要 / Summary
Proteus の分散・決定論的モジュール管理（Go Modules 思想 × 純粋 S 式フォーマット）の基盤として、以下の中核仕様と全実行系共通のリゾルバを確立する。

1. **純粋 S 式マニフェスト＆チェックサム台帳**:
   - `proteus.mod`: `(module "<path>" (proteus-abi "1.0") (license "<spdx>") (require ...) (replace ...))` の厳格スキーマ（CWE-20 検証・ゼロ `eval` パース）とローカル開発／オフライン向け `replace` ディレクティブ。
   - `proteus.sum`: 推移的依存を含むアーカイブ SHA-256 に加え、展開後ディレクトリツリーの正規化ハッシュ（`h1:<sha256>` 相当）を記録し、tarball 再圧縮差異への耐性とキャッシュディレクトリ改ざん検知を両立する。
2. **MVS（Minimal Version Selection）決定論的依存解決 ＆ 名前空間衝突ガード**:
   - Go Modules 同様の MVS により SAT ソルバ不要・100% 決定論的にバージョンを決定する。
   - 異なる 2 つの外部モジュールが同一の R7RS ライブラリ名（例：`(foo bar)`）を提供した場合に暗黙シャドーイングさせず、`MOD-COLLISION-001` で Fail-Closed 拒否する。
3. **4 箇所分散している `PROTEUS_LIB_PATH` / `.sld` 探索経路の一本化**:
   - 実コード監査により現在 `PROTEUS_LIB_PATH` 解決が [posix.scm](../../lib/core/posix.scm)・[driver.scm](../../src/driver/driver.scm)・[jit.scm](../../src/driver/jit.scm)・[c_driver.scm](../../src/driver/c_driver.scm) の 4 箇所に分散している。これを統一モジュール解決規約（優先順位：`ローカル replace / モジュールルート lib/` → `vendor/` → `コンテンツアドレスキャッシュ` → `PROTEUS_LIB_PATH` → `標準 lib/`）へ集約し、インタプリタ・VM・JIT・AOT・`proteus-cc` 全系で完全同一の `.sld` 解決を保証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1150 (Per-Library .ubc/.ucng Cache & AOT Split Object Linking)](./closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [Issue #1151 (Kernel ABI Versioning & Full Library Decoupling)](./closed/1000-1499/1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
  - [010_library.scm](../../src/frontends/scheme/010_library.scm)
  - [posix.scm](../../lib/core/posix.scm)
- 後続 Issue:
  - [Issue #1380 ((proteus net uri) ＆ (proteus net http client))](./1380-proteus-net-uri-and-http-client-with-tls-and-ssrf-guard.md)
  - [Issue #1381 (純粋 Scheme .tar.gz 展開器 ＆ コンテンツアドレス・モジュールキャッシュ)](./1381-mod-safe-pure-scheme-targz-extractor-and-content-addressed-cache.md)
  - [Issue #1382 (統合ドライバ proteus mod CLI サブコマンド群)](./1382-proteus-mod-cli-init-get-tidy-verify-vendor-and-offline.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/core/mod_manifest.scm`（新規：`proteus.mod` / `proteus.sum` ゼロ `eval` パーサ・MVS・ツリーハッシュ検証・衝突検知）
- [ ] [010_library.scm](../../src/frontends/scheme/010_library.scm)
- [ ] [posix.scm](../../lib/core/posix.scm)
- [ ] [eval.scm](../../lib/core/eval.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] `tests/compiler/test_mod_manifest_mvs_and_resolver.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1379-proteus-mod-schema-mvs-and-resolver`

> （`polish-issue` フェーズで詳細化予定）

1. `proteus.mod` / `proteus.sum` の S 式スキーマ検証器（CWE-20 / CWE-22 / CWE-94 ゼロ `eval`）および SemVer + MVS 依存解決器を実装する。
2. 展開済みモジュールの全ファイル相対パスを辞書順ソートして `SHA-256(path + "\0" + content)` を連結ハッシュ化する決定論的ディレクトリツリーハッシュ（`h1:...`）を [sha256.sld](../../lib/proteus/contrib/sha256.sld) ベースで実装する。
3. `proteus.mod` がカレントまたは親ディレクトリに存在する場合、全実行系（`proteus` / `proteus-vm` / `proteus-cng` / `proteus-cc`）が共通のモジュール解決規約（`<mod-root>/lib/` マッピング＋カーネル ABI 互換チェック＋ライブラリ名衝突拒否）を使うよう一本化する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus.mod` / `proteus.sum` の正常系・不正構文・パストラバーサル（CWE-22）・ABI 非互換・ライブラリ名衝突（`MOD-COLLISION-001`）のすべてが正しく判定されること
- [ ] MVS によるダイヤモンド依存解決が決定論的に収束し、ツリーハッシュ（`h1:`）が 1 バイト改ざんを確実に検出すること
- [ ] ローカル `replace` 指定モジュール内の `.sld` がインタプリタ・VM・JIT・AOT 全実行系で同一パスへ解決・インポートできること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
