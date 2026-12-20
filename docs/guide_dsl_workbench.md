# Proteus 言語ワークベンチ・DSL 構築ガイド（「30分で検証付き小言語を作る」）

本ガイドは、Proteus 言語ワークベンチ（`(proteus workbench)` および Direct Cogen）を用いて、約 20 行の PEG 文法と約 40 行のステージ多相評価器から **Zero-libc ネイティブ ELF64 実行ファイル** を導出する最短オンボーディング手順と、統一 `proteus <subcommand>` CLI のリファレンスをまとめた手順書です。

- 設計仕様: [DSN-33-25 §5.2](designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#52-30分で検証付き小言語を作る最短オンボーディング導線--統一-cli) / [DSN-33-22](designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 看板チュートリアル実物: [examples/dsl/mini_rules/](../examples/dsl/mini_rules/)
- 発展例（文字列比較・固定フレーム記述子 `gfd`）: [src/workbench/examples/cti_ql.scm](../src/workbench/examples/cti_ql.scm)

---

## 1. 統一 `proteus <subcommand>` CLI リファレンス

Proteus は単一エントリポイント `proteus` 配下に統一サブコマンド体系を提供します。**既存の個別バイナリ名および既存フラグは 100% 後方互換で維持されます。**

| サブコマンド | 役割 | 転送先 / 既定動作 | 既存互換コマンド |
| :--- | :--- | :--- | :--- |
| `proteus run [opts] <file> [args...]` | Scheme / 評価器を実行 | インプロセス実行（既定 `tiered` JIT/VM/CNG） | `proteus [opts] <file> [args...]` |
| `proteus build [opts] <file> -o <out>` | ネイティブ ELF64 等へ AOT ビルド | `proteus-modular` / `proteus-boot`（既定 `--target=elf`） | `build/proteus-modular --target=elf` |
| `proteus cogen [opts]` | Direct Cogen（第1・第2二村射影） | コンパイラ `--cogen`（`--input` 指定で第1二村、省略で第2二村） | `bin/proteus-cogen` |
| `proteus verify [opts]` | Self-SAST / Axiom 証明・境界検証 | コンパイラ（フラグ未指定時は `--audit-only`） | `build/proteus-modular --audit-only` |
| `proteus cc [opts]` | C99 コンパイル | `bin/proteus-cc` | `bin/proteus-cc` |
| `proteus export [opts]` | 外部向けコード輸出 | コンパイラ（既定 `--target=c`） | `build/proteus-modular --target=c` |

### 後方互換保証ルール
1. **`proteus-cng` シンボリックリンク経由**の起動時は、サブコマンド横取りを行わず常に従来の `--mode=cng` 解釈を行います。
2. 第 1 引数と同じ名前の**実在ファイル**が存在する場合は、サブコマンドではなくスクリプトファイルとして実行します。
3. 個別バイナリ（`bin/proteus-vm`, `bin/proteus-cng`, `bin/proteus-cc`, `bin/proteus-cogen`, `build/proteus-modular`）はそのまま継続利用できます。

---

## 2. 看板チュートリアル: `examples/dsl/mini_rules/`

### 2.1 なぜ `mini_rules` を選ぶか
- **最小・明快**: 符号付き整数のみ（文字列・正規表現なし）、PEG 約 20 行＋ステージ多相評価器コア約 40 行。
- **Zero-libc ELF 適合**: 位置引数（整数）→ 終了コード（`0=ALLOW`, `1=DROP`, `2=ALERT`）のため、`printf` や文字列パーサを持たない最小バイナリを出力できます。
- **発展学習への橋渡し**: 文字列比較・固定フレーム記述子 (`gfd`)・カスタム `cogen` ルールを学びたい場合は [src/workbench/examples/cti_ql.scm](../src/workbench/examples/cti_ql.scm) を参照してください。

### 2.2 60秒クイックデモ

```bash
# 1. インタプリタ実行 (Now ステージ)
./bin/proteus run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -- 503 250 443 1; echo "Now exit=$?"   # 2 (ALERT)

# 2. 残余コード導出 (1st Futamura / Tower Collapse)
./bin/proteus cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -o build/mini_rules_compiled.scm

# 3. Zero-libc ネイティブ ELF64 ビルド
./bin/proteus build build/mini_rules_compiled.scm -o build/mini_rules_bin

# 4. 単体バイナリ実行
./build/mini_rules_bin 503 250 443 1; echo "ALERT=$?"   # 2
./build/mini_rules_bin 200 50 22 1;   echo "DROP=$?"    # 1
./build/mini_rules_bin 200 50 443 1;  echo "ALLOW=$?"   # 0
```

### 2.3 `Now` / `Later` ステージ分離と Tower Collapse

| ステージ | 消化・生成される処理 | 例 |
| :--- | :--- | :--- |
| **`Now`**（コンパイル / 部分評価時） | PEG パース、AST 構造走査、演算子ディスパッチ、定数畳み込み、静的短絡評価 | `(status >= 500 && 1)` → `(>= status 500)` |
| **`Later`**（実行時） | 入力フィールド値の参照、整数比較、条件分岐 | `(if (and (>= status 500) (> latency 200)) 2 ...)` |

`build/mini_rules_compiled.scm` を開くと、`eval-mini-rules` や `assq`・`make-stage-now` といったインタプリタのオーバーヘッドが完全に消滅（Tower Collapse）し、厳格な整数引数検証と直接の `if`/`and`/`>=` 式のみが残っていることを確認できます。

---

## 3. セキュリティ設計（CWE 防御）

| 脅威 | 防御策 |
| :--- | :--- |
| **CWE-78** (OS コマンド注入) | `proteus <subcommand>` はシェルを起動せず `process-exec`（`sys-fork` + `sys-execve` argv 配列直接渡し）のみを使用。 |
| **CWE-22** (パストラバーサル) | `--grammar` / `--input` / `-o` に対し `cogen-validate-path` / `cogen-validate-output-path` を適用。 |
| **CWE-20** (不適切な入力検証) | 位置引数に `string->number` + `integer?` + `exact?` 検証を必須化。不足・非整数時は終了コード `64` で拒否。 |
| **CWE-400** (無制御リソース消費) | パーサ／評価器の再帰深度上限を `500` に制限。 |

---

## 4. 自動検証

```bash
# E2E パリティ・Tower Collapse・統一 CLI 後方互換テスト
make test_mini_rules_e2e

# ワークベンチ関連スイート
make test_proteus_workbench_libs test_workbench_cogen
```
