# `mini_rules`: 30分で検証付き小言語を作る (Flagship DSL Tutorial)

HTTP/TCP イベント（符号付き整数フィールド）に対するパケット／ログフィルタ判定ルールを記述する小言語 `mini_rules` です。約 20 行の PEG 文法と約 40 行のステージ多相評価器から、**解釈実行 (`Now`) → 残余コード導出 (`proteus cogen`) → Zero-libc ネイティブ ELF ビルド (`proteus build`)** までを一気通貫で体験できます。

- 詳細ガイド: [docs/guide_dsl_workbench.md](../../../docs/guide_dsl_workbench.md)
- 発展例（文字列比較・固定フレーム記述子）: [src/workbench/examples/cti_ql.scm](../../../src/workbench/examples/cti_ql.scm)

---

## 60秒クイックデモ

```bash
# 1. インタプリタ実行 (Now ステージ) -> 期待終了コード: 2 (ALERT)
./bin/proteus run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -- 503 250 443 1; echo "exit=$?"

# 2. Direct Cogen による残余コード導出 (AST 解釈を消去 / Tower Collapse)
./bin/proteus cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -o build/mini_rules_compiled.scm

# 3. Zero-libc ネイティブ ELF64 ビルド
./bin/proteus build build/mini_rules_compiled.scm -o build/mini_rules_bin

# 4. 単体バイナリ実行 (インタプリタ不要)
./build/mini_rules_bin 503 250 443 1; echo "ALERT=$?"   # 2
./build/mini_rules_bin 200 50 22 1;   echo "DROP=$?"    # 1
./build/mini_rules_bin 200 50 443 1;  echo "ALLOW=$?"   # 0
```

---

## ファイル構成

| ファイル | 役割 |
| :--- | :--- |
| [rules.peg](rules.peg) | 宣言的 PEG 文法定義（約 20 行） |
| [rules_interp.scm](rules_interp.scm) | `(proteus workbench)` ベースのステージ多相評価器コア（約 40 行）＋ CLI ハーネス |
| [sample.rules](sample.rules) | サンプルルール `(status >= 500 && latency > 200) ? 2 : (port == 22 && is_external == 1) ? 1 : 0` |

## 演算子優先度と入出力仕様

- **戻り値（終了コード）**: `0` = `ALLOW`, `1` = `DROP`, `2` = `ALERT`（引数不足・非整数エラー時は `64`）
- **入力**: 位置引数（整数のみ、ルール内での出現順固定。`sample.rules` は `status latency port is_external`）
- **演算子（優先度: 高→低）**:
  1. 10進整数 (`[0-9]+`) / 識別子 / `( expr )`
  2. 単項否定 `!` / 単項 `-`
  3. 比較 `==`, `!=`, `<`, `<=`, `>`, `>=`（真=`1`, 偽=`0`）
  4. 論理 `&&`, `||`（短絡評価、0=偽・非0=真）
  5. 三項 `cond ? then_expr : else_expr`（右結合）

## 30分チュートリアル（4 ステップ）

1. **Step 1 (5分) — 文法を読む**: [rules.peg](rules.peg) で優先順位と終端記号を確認します。
2. **Step 2 (10分) — 評価器を実行する**: `proteus run` で `Now` 解釈実行し、また `--specialize` を付けて `Later` 残余 S 式を確認します。
   ```bash
   ./bin/proteus run examples/dsl/mini_rules/rules_interp.scm \
     --grammar examples/dsl/mini_rules/rules.peg \
     --input examples/dsl/mini_rules/sample.rules --specialize
   ```
3. **Step 3 (5分) — 専用コード導出**: `proteus cogen` で `build/mini_rules_compiled.scm` を生成し、AST ディスパッチや `assq` が消滅していることを確認します（Tower Collapse）。
4. **Step 4 (10分) — ネイティブ ELF 化＆検証**: `proteus build` で単体バイナリを生成し、`make test_mini_rules_e2e` で `Now` 解釈と ELF の終了コード一致を自動検証します。

---

## マルチバックエンド輸出工場 (`<dsl>c`, Issue #1366)

Direct Cogen で生成したスタンドアロン `mini_rulesc` 単体から、全輸出ターゲットへ持ち出せます。

```bash
# 1. スタンドアロン mini_rulesc を生成 (2nd Futamura)
./bin/proteus-cogen \
  --interpreter examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  -o build/mini_rulesc

# 2. 共有ライブラリ (.so/.dylib + .h, Python ctypes 等から呼出)
./build/mini_rulesc examples/dsl/mini_rules/sample.rules \
  --target=shared --module-name mini_rules --dce-output \
  -o build/libmini_rules.so

# 3. C99 静的ライブラリソース (.c + .h, main() なし)
./build/mini_rulesc examples/dsl/mini_rules/sample.rules \
  --target=c-lib --module-name mini_rules --dce-output \
  -o build/libmini_rules_static

# 4. Wasm32 モジュール (Native Wasm / C 経由 Wasm, 0 host imports)
./build/mini_rulesc examples/dsl/mini_rules/sample.rules \
  --target=wasm --module-name mini_rules --dce-output \
  -o build/mini_rules.wasm
./build/mini_rulesc examples/dsl/mini_rules/sample.rules \
  --target=wasm-via-c --module-name mini_rules --dce-output \
  -o build/mini_rules_c.wasm

# 5. ポータブル R7RS ライブラリ (.sld, proteus-vm / gosh -r7 / guile 等で読込)
./build/mini_rulesc examples/dsl/mini_rules/sample.rules \
  --target=scheme-lib --scheme-lib-name demo.mini_rules --dce-output \
  -o build/demo/mini_rules.sld
```

- 関連サンプル: [examples/dsl/cti_ql/README.md](../cti_ql/README.md)
- E2E 検証: [test_cogen_dslc_multi_target_export.sh](../../../tests/workbench/test_cogen_dslc_multi_target_export.sh)
