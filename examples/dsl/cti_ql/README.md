# `cti_ql`: セキュリティイベント検知・脅威スコアリング DSL (Issue #1366)

脅威イベントの数値スコア・ポート・外部接続フラグ・ログイン失敗回数からリスク判定を返す実用 DSL サンプルです。`&&` / `||` と `AND` / `OR` の双方に対応しています。

- 参照実装（フレーム記述子・文字列比較拡張）: [src/workbench/examples/cti_ql.scm](../../../src/workbench/examples/cti_ql.scm)
- 姉妹チュートリアル: [examples/dsl/mini_rules/README.md](../mini_rules/README.md)
- 詳細ガイド: [docs/guide_dsl_workbench.md](../../../docs/guide_dsl_workbench.md)

---

## ファイル構成

| ファイル | 役割 |
| :--- | :--- |
| [cti_ql.peg](cti_ql.peg) | 宣言的 PEG 文法定義（三項・`AND`/`OR`・`&&`/`||`・比較・四則演算） |
| [cti_ql_interp.scm](cti_ql_interp.scm) | `(proteus workbench)` ベースのステージ多相評価器＋CLI ハーネス |
| [sample.ctiql](sample.ctiql) | `(cve_score >= 80 && is_external == 1) ? 2 : (port == 22 && failed_logins >= 5) ? 1 : 0` |

## 入出力仕様

- **戻り値（終了コード）**: `0` = `BENIGN`, `1` = `SUSPICIOUS`, `2` = `CRITICAL`（引数エラー時は `64`）
- **入力**: ルール内出現順の整数引数（`sample.ctiql` は `cve_score is_external port failed_logins`）

## クイックスタート ＆ マルチバックエンド輸出

```bash
# 1. インタプリタ実行 (Now ステージ) -> 期待終了コード: 2 (CRITICAL)
./bin/proteus run examples/dsl/cti_ql/cti_ql_interp.scm \
  --grammar examples/dsl/cti_ql/cti_ql.peg \
  --input examples/dsl/cti_ql/sample.ctiql \
  -- 90 1 443 0; echo "exit=$?"

# 2. スタンドアロン cti_qlc 生成 (Direct Cogen)
./bin/proteus-cogen \
  --interpreter examples/dsl/cti_ql/cti_ql_interp.scm \
  --grammar examples/dsl/cti_ql/cti_ql.peg \
  -o build/cti_qlc

# 3. 各種ターゲットへ輸出 (ELF / .so / C99 / Wasm32 / R7RS .sld)
./build/cti_qlc examples/dsl/cti_ql/sample.ctiql --target=elf -o build/cti_ql_bin
./build/cti_qlc examples/dsl/cti_ql/sample.ctiql --target=shared --module-name cti_ql --dce-output -o build/libcti_ql.so
./build/cti_qlc examples/dsl/cti_ql/sample.ctiql --target=c-lib --module-name cti_ql --dce-output -o build/libcti_ql_static
./build/cti_qlc examples/dsl/cti_ql/sample.ctiql --target=wasm --module-name cti_ql --dce-output -o build/cti_ql.wasm
./build/cti_qlc examples/dsl/cti_ql/sample.ctiql --target=wasm-via-c --module-name cti_ql --dce-output -o build/cti_ql_c.wasm
./build/cti_qlc examples/dsl/cti_ql/sample.ctiql --target=scheme-lib --scheme-lib-name demo.cti_ql --dce-output -o build/demo/cti_ql.sld
```

- E2E 検証: [test_cogen_dslc_multi_target_export.sh](../../../tests/workbench/test_cogen_dslc_multi_target_export.sh)
