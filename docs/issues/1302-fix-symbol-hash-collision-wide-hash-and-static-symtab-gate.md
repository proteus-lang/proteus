---
ID: 1302
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG/SEC] 24-bit DJB2 シンボルハッシュ衝突の抜本解消（広幅ハッシュ化）＆ビルド時 .proteus_symtab 静的衝突検出ゲート (ID: 1302)

## 1. 概要 / Summary
[string.scm](../../lib/core/string.scm) および [helpers.scm](../../src/core/helpers.scm) におけるシンボル ID 算出が 24-bit DJB2（`mod 16777213`）であるため、`"u8"` と `"sz"` が完全衝突（`5863826` / `1501139458`）した。`bin/proteus-cc` の `.proteus_symtab` 登録順により実行時 `string->symbol("u8")` がコンパイル時 `'u8` と別 ID にリプローブされ、`memq` / `eq?` が破綻する不具合が顕在化した。

`#1291` では [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm) に文字列正規化の局所回避（`%df-norm-type`）を入れたが、大規模バイナリ内の任意の別シンボルペアで再発するリスクが残存している。シンボルハッシュを広幅化し、ビルド時の `.proteus_symtab` 静的衝突検出ゲート（Fail-Closed）を導入する。

### 再現手順 / Steps to Reproduce
1. `bin/proteus-cc` など `"sz"` と `"u8"` が同一 `.proteus_symtab` に登録される大規模バイナリをビルドする。
2. `"sz"` が `"u8"` より前に `.proteus_symtab` に配置された状態で `(eq? (string->symbol "u8") 'u8)` を評価する。
3. リプローブ後のシンボル ID がコンパイル時 `'u8` の ID と一致せず、`#f`（または `memq` ミスマッチ）となる。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `bin/proteus-cc`（`.proteus_symtab` 大規模シンボルテーブル）
- File: `lib/core/string.scm`, `src/core/helpers.scm`, `src/frontends/scheme/011_polyglot_ffi.scm`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [string.scm](../../lib/core/string.scm)
- [ ] [helpers.scm](../../src/core/helpers.scm)
- [ ] [data_and_stubs.scm](../../src/backends/common/data_and_stubs.scm)
- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
- [ ] [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
> （`polish-issue` フェーズで詳細化予定）

- シンボル ID 算出が 24-bit DJB2（`mod 16777213`）に制限されており、誕生日パラドックスおよび短識別子（例: `'s'*33+'z' == 'u'*33+'8' == 3917`）の衝突が現実的に発生する。
- `.proteus_symtab` 生成・リンク時に全モジュール横断の衝突検査が存在しないため、衝突が発生しても静かに実行時リプローブ不整合へ移行する。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `#1291` で導入した [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm) の `%df-norm-type` による文字列正規化照合。
* **恒久対策 (Permanent Fix)**:
  1. シンボルハッシュ幅を 48〜54 bit（FNV-1a 等、タグ配置と整合する最大幅）へ拡張し、全バックエンドおよびランタイムで統一する。
  2. ビルド時・リンク時に全 `.proteus_symtab` エントリ間のハッシュ衝突を検出してエラー終了する静的衝突検出ゲート（Fail-Closed）を追加する。
  3. `%df-norm-type` の暫定回避を整理する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1302-wide-symbol-hash-and-static-collision-gate`

> （`polish-issue` フェーズで詳細化予定）

1. シンボルタグのビットレイアウトと整合する 48〜54 bit ハッシュ方式を確定し、`helpers.scm`・`string.scm`・各バックエンドのシンボル ID 生成を統一する。
2. `.proteus_symtab` 生成/リンク工程に全モジュール横断の静的衝突検出ゲート（Fail-Closed）を組み込む。
3. `"u8"` / `"sz"` を含む既知衝突ペアの単体回帰テストおよび静的検出ゲートの負例テストを `mk/test_compiler.mk` に追加する。
4. `011_polyglot_ffi.scm` の `%df-norm-type` 暫定回避を整理・削除できることを確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] シンボルハッシュが広幅ハッシュへ移行され、全バックエンド・ランタイム間で整合すること
- [ ] ビルド時 `.proteus_symtab` 静的衝突検出ゲートが動作し、負例テスト（故意衝突）で Fail-Closed すること
- [ ] `"u8"` / `"sz"` 等の既知衝突ペアに対する単体回帰テストが PASS すること
- [ ] `./bootstrap.sh`（3-stage 不動点 `stage2 == stage3`）および `make check_scheme_no_diff`（0 diff）が PASS すること
