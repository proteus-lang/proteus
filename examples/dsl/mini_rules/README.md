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
