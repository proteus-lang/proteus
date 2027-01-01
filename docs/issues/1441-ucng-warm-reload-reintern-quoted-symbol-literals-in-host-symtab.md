---
ID: 1441
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG] `.ucng` ウォームキャッシュリロード時にホストシンボルテーブル未登録のクォート済みシンボルが `?` と表示される (ID: 1441)

## 1. 概要 / Summary
Issue #1439 の E2E 検証（[tests/compiler/test_expand_dsl_cng.sh](../../tests/compiler/test_expand_dsl_cng.sh)）中に、`.ucng` キャッシュ（`--mode=cng --cng-whole-module --ucng-cache`）のウォームリロード時における既存不具合を発見した。

### 再現手順（最小構成）
```bash
rm -rf /tmp/ucng_sym_repro && mkdir -p /tmp/ucng_sym_repro
printf '(display (quote mem-check:demo-bounds))\n(newline)\n' > /tmp/sym_repro.scm
./bin/proteus --mode=cng --cng-whole-module --ucng-cache /tmp/ucng_sym_repro /tmp/sym_repro.scm # cold
./bin/proteus --mode=cng --cng-whole-module --ucng-cache /tmp/ucng_sym_repro /tmp/sym_repro.scm # warm
```

### 観測結果
- **Cold 実行（初回コンパイル）**: `mem-check:demo-bounds`
- **Warm 実行（`.ucng` キャッシュヒット）**: `?`
- 一方、`(eq? (quote mem-check:demo-bounds) (quote mem-check:demo-bounds))` は Cold/Warm ともに `#t` を返す（シンボル ID ハッシュ自体は一致している）。

### 原因の見立て
`.ucng` スラブをコンパイルしてキャッシュ保存する際、スラブ内でのみ参照されるクォート済みシンボルリテラルの文字列テーブル（symbol ID ↔ 文字列名）が `.ucng` メタデータに永続化／ウォームロード時にホスト側シンボルテーブルへ再インターンされていないため、`display` / `write` / `symbol->string` での逆引きに失敗し `?` にフォールバックする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 発見元 Issue: [closed/1000-1499/1439-pass015-pre-expanded-pure-r7rs-compiler-and-pass-tests-on-cng.md](closed/1000-1499/1439-pass015-pre-expanded-pure-r7rs-compiler-and-pass-tests-on-cng.md)
  - 関連 Issue: [closed/1000-1499/1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](closed/1000-1499/1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - [src/driver/ucng_cache.scm](../../src/driver/ucng_cache.scm)
  - [src/driver/compile_and_go.scm](../../src/driver/compile_and_go.scm)
  - [tests/compiler/test_expand_dsl_cng.sh](../../tests/compiler/test_expand_dsl_cng.sh)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/driver/ucng_cache.scm](../../src/driver/ucng_cache.scm)
- [ ] [src/driver/compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] [tests/compiler/test_expand_dsl_cng.sh](../../tests/compiler/test_expand_dsl_cng.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `fix/1441-ucng-warm-reload-reintern-symbol-literals`

1. `polish-issue` にて CNG スラブ生成時（`compile_and_go.scm`）のクォート済みシンボルリテラル収集経路と `.ucng` フォーマット（`ucng_cache.scm`）の後方互換・サイズ／数上限（CWE-400）を確認する。
2. `.ucng` 保存時にシンボル文字列テーブル（上限・長さチェック付き）を永続化し、ウォームリロード時にホストシンボルテーブルへ再インターンする。
3. 回帰テストを追加し、`display` / `write` / `symbol->string` / `eq?` が Cold と Warm で完全一致することを検証する（ハッシュ衝突／悪意ある長さへの Fail-Closed 拒否含む）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 最小再現コマンドで Cold/Warm ともに `mem-check:demo-bounds` が完全一致出力される。
- [ ] `display` / `write` / `symbol->string` / `eq?` が `.ucng` Cold/Warm 間で完全一致する回帰テストが PASS する。
- [ ] 破損したシンボル長・上限超過に対する CWE-400 Fail-Closed 検証が PASS し、品質ゲート（3 段階 `./bootstrap.sh`, `pre-commit`, `test_fast`, `test_verify_regression`）が PASS する。
