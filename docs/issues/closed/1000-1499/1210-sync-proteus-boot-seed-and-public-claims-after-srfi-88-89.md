---
ID: 1210
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [BUG/SEC] SRFI 88/89 導入後の bin/proteus-boot 未コミット差分と公開ハッシュ台帳（verify_public_claims）不整合の解消 (ID: 1210)

## 1. 概要 / Summary
SRFI 88 / SRFI 89 導入（#1173 / #1174）でカーネル標準ライブラリおよびフロントエンドを変更した後に再ビルドされた `bin/proteus-boot` が作業ツリーに未コミットのまま残っており、公開ハッシュ台帳（`README.md` / `SECURITY.md` / `site/index.html` / `benchmarks/VERIFIED_MANIFEST.md`）と乖離していた問題を解消した。

| 対象 | サイズ | SHA-256 |
| :--- | :---: | :--- |
| 変更前 `bin/proteus-boot`（#1201 `b1670c8`） | `10,751,832 B` | `c894670b856f260ce5688e3b5d9c6e55a007315f71dcf4c9b7e4cccd095498c0` |
| 変更後 `bin/proteus-boot`（`./bootstrap.sh` 検証済み） | `10,789,304 B` (+37,472 B) | `1665214ca78de6570742ffbeae0250790c2ce674dfcd29ae89be029a84ad328e` |

> **Issue #1209 との関係**: `bash .githooks/pre-commit` の通過は [1209-fix-r7rs-traceability-headers-and-section-comments-for-new-srfis.md](1209-fix-r7rs-traceability-headers-and-section-comments-for-new-srfis.md) の反映が前提となる。なお #1209 は `PASSES` / `PROTEUS_KERNEL_LIBS` 外のコメント追記のみであるため、`bin/proteus-boot` バイナリ自体は #1209 の前後でビット同一である。

### 再現手順 / Steps to Reproduce
1. `git status --short` を確認し、`M bin/proteus-boot` が未コミットで残っていることを確認する。
2. `python3 scripts/verify_public_claims.py --check` を実行する。
3. `README.md`・`SECURITY.md`・`site/index.html`・`benchmarks/VERIFIED_MANIFEST.md` のハッシュおよびバイトサイズ不一致（計 8 エラー）で終了コード 1 となることを確認する。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `fix/1209-fix-r7rs-traceability-headers-and-section-comments` (`4a3793a`) / `develop` (`b49a8ff`)
- File: `bin/proteus-boot`, `README.md`, `SECURITY.md`, `site/index.html`, `benchmarks/VERIFIED_MANIFEST.md`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files

### 変更対象
- [x] [proteus-boot](../../../../bin/proteus-boot)（検証済み 3 段階不動点シード）
- [x] [README.md](../../../../README.md)（L94: `bin/proteus-boot` SHA-256）
- [x] [SECURITY.md](../../../../SECURITY.md)（L18: `bin/proteus-boot` SHA-256）
- [x] [index.html](../../../../site/index.html)（L350: フッター SHA-256）
- [x] [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)（L9–L13: Commit / Generated UTC / Size / SHA-256）

### 参照のみ（変更不要）
- [verify_public_claims.py](../../../../scripts/verify_public_claims.py)
- [verify_pages_site.py](../../../../scripts/verify_pages_site.py)
- [bootstrap.sh](../../../../bootstrap.sh)
- [ci.yml](../../../../.github/workflows/ci.yml)
- [pages.yml](../../../../.github/workflows/pages.yml)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

1. **バイナリ変化の原因**: Issue #1173（SRFI 88）・#1174（SRFI 89）において、`lib/core/keyword.scm` と `lib/core/opt_params.scm` が `PROTEUS_KERNEL_LIBS` に追加され、さらに `lib/core/reader.scm`・`lib/core/printer.scm`・`src/frontends/scheme/010_library.scm`・`src/frontends/scheme/020_macro_expander.scm` が更新された。これらはいずれもセルフホストシード `bin/proteus-boot` に組み込まれる対象である。
2. **乖離の発生経緯**: #1173 / #1174 の検証時に `./bootstrap.sh` が実行され、`verify_and_promote` により新しい `bin/proteus-boot`（`10,789,304 B`, SHA-256 `1665214c...`）が作業ツリーへ昇格されたが、`bin/proteus-boot` のステージングおよび `make sync_public_claims`（4 公開ファイルのハッシュ同期）が未実施のままコミットされた。
3. **セキュリティ・サプライチェーン透明性評価**:
   - `bin/proteus-boot` は Git 追跡される事前ビルド ELF シードであり（[SECURITY.md](../../../../SECURITY.md) §2）、未検証の作業ツリーバイナリをそのままコミットすると出所証明（Provenance）が毀損される。
   - **緩和策**: コミット前に対象ブランチ上で `./bootstrap.sh` を再実行してソースから `Stage 2 == Stage 3` ビット完全一致不動点を再証明し、そのシードに対して `make sync_public_claims`（[verify_public_claims.py](../../../../scripts/verify_public_claims.py) は CWE-22 リポジトリ境界検査および各ファイル 1 スロット厳密置換を強制）を適用し、`--check` と `verify_pages_site.py` の双方で検証した。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 不要（シード再検証および `make sync_public_claims` で即時解消可能）。
* **恒久対策 (Permanent Fix)**: `./bootstrap.sh` で `Stage 2 == Stage 3` 不動点を再検証した `bin/proteus-boot` をコミットし、`make sync_public_claims` で `README.md`・`SECURITY.md`・`site/index.html`・`benchmarks/VERIFIED_MANIFEST.md` を同期した。今後の `PROTEUS_KERNEL_LIBS` / コンパイラパス変更時は、`./bootstrap.sh` 後に `make sync_public_claims && make verify_public_claims` を標準チェック手順とする。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1210-sync-proteus-boot-seed-and-public-claims`

1. `fix/1210-sync-proteus-boot-seed-and-public-claims` を `#1209` 反映済み HEAD（`4a3793a`）から作成した。
2. `./bootstrap.sh` をクリーン実行し、全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF の `stage2-modular == stage3-modular` ビット完全一致を再検証し、`bin/proteus-boot`（`10,789,304 B`, SHA-256 `1665214ca78de6570742ffbeae0250790c2ce674dfcd29ae89be029a84ad328e`）へ昇格した。
3. `make sync_public_claims` を実行し、`README.md`（L94）・`SECURITY.md`（L18）・`site/index.html`（L350）・`benchmarks/VERIFIED_MANIFEST.md`（L9–L13）を同期した。
4. `git diff` を監査し、ハッシュ・サイズ・マニフェストメタデータ以外の変更が 0 件であることを確認した。
5. **検証結果（2026-12-23）**:
   - `./bootstrap.sh`: `SUCCESS: All 14 modules, proteus_kernel_stdlib (.s/.o), and final ELF binaries are bit-for-bit IDENTICAL!`（`stage2-modular == stage3-modular`, SHA-256 `1665214ca78de6570742ffbeae0250790c2ce674dfcd29ae89be029a84ad328e`, `10,789,304 B`, スモークテスト出力 `42`）
   - `make verify_public_claims`: `Public claims verification PASSED (bin/proteus-boot SHA-256=1665214ca78d..., 10,789,304 B, fib_30=1.81 ms, loop_10m=0.31 ms, ELF=11,400 B).`
   - `python3 scripts/verify_pages_site.py`: `Pages static verification PASSED (3 HTML files, 4 JS files, 10 required assets, playground manifest verified).`
   - `make verify_zero_gauche lint_sexpr test_lint_sexpr`: PASS（552 ファイル balanced、27/27 テスト PASS）
   - `bash .githooks/pre-commit`: `[PASS] Pre-commit gates passed.`（`test_r7rs_traceability` 195 `.sld` + 84 `.scm` 100% PASS）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `./bootstrap.sh` が `Stage 2 == Stage 3` ビット完全一致で成功し、昇格した `bin/proteus-boot` の SHA-256 とバイトサイズが記録・コミットされていること
- [x] `make sync_public_claims` による `README.md` / `SECURITY.md` / `site/index.html` / `benchmarks/VERIFIED_MANIFEST.md` の差分がシード SHA-256・サイズ・マニフェストメタデータのみであること
- [x] `python3 scripts/verify_public_claims.py --check`（`make verify_public_claims`）が PASS すること
- [x] `python3 scripts/verify_pages_site.py` が PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr`（および `#1209` 反映下での `bash .githooks/pre-commit`）が PASS すること
- [x] コミット後、`bin/proteus-boot` に未コミット差分が残っていないこと
