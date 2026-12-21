# Proteus AI エージェント開発ガイド (`AI_AGENT_GUIDE.md`)

本ガイドは、AI エージェントが **Proteus 言語ワークベンチ** と **内蔵形式検証カーネル Axiom** を用いて、DSL 構築・最適化パッチ検証・自律修復閉ループを安全に実行するための公式プロトコル仕様書です。

- 設計仕様: [DSN-33-25 §3](designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#3-柱-2-axiom--ai-スーパーオプティマイザ閉ループの製品化dsn-33-46-拡張)
- 診断プロトコル正式仕様 (v1.0): [spec_diagnostic_protocol.md](spec_diagnostic_protocol.md)
- Zero-libc サンドボックス設計: [DSN-33-48](designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md)
- クイックリファレンス: [CLAUDE.md](../CLAUDE.md)
- DSL チュートリアル: [guide_dsl_workbench.md](guide_dsl_workbench.md)

### 自己記述ガイド CLI (`proteus guide`)

最小トークンで方言・自己ホスティング制約・168 `.sld` ライブラリ・標準コマンド・診断規約（Protocol v1.0）を取得できます。

```bash
./bin/proteus guide                              # Markdown (既定, all)
./bin/proteus guide --format=sexpr               # 単一 S 式出力
./bin/proteus guide --topic=diagnostics          # トピック絞り込み
```

---

## 1. 統一 S 式診断プロトコル (`--diag-format=sexpr` / `sexpr-pretty`)

すべての診断は単一の S 式形式 `(diagnostic ...)` で出力されます。

```scheme
(diagnostic
  (code AXIOM-ORACLE-MISMATCH)
  (cwe "...")
  (level error)
  (location (file "sample.rules") (line 1) (col 1))
  (message "Differential oracle mismatch on case #12")
  (notes ())
  (help ())
  (phase cogen-oracle)
  (dual-span (interp-file "rules_interp.scm") (interp-line 34) (interp-col 8))
  (ast-path (...))
  (counterexample
    (inputs ((status . 503) (latency . 250) (port . 443) (is_external . 1)))
    (reference-result 2)
    (candidate-result 0))
  (fix-hint (patch inspect-cogen-specialization)))
```

---

## 2. 機械可読終了コード規約 (`0..4`)

| 終了コード | 意味 | 主な発生コマンド |
| :---: | :--- | :--- |
| **`0`** | 成功（全検証パス） | 全コマンド |
| **`1`** | 構文・マクロ展開・型・一般コンパイルエラー | `build`, `cogen`, `verify` |
| **`2`** | Axiom 形式検証／差動オラクル失敗（反例 `counterexample` あり） | `verify --verify-equiv`, `verify superopt`, `cogen --verify-oracle` |
| **`3`** | Self-SAST / 定数時間性 / CWE セキュリティポリシー違反 | `verify --audit-only`, `verify superopt` |
| **`4`** | 検証モデル境界外・予算上限・ベンチゲート失敗 | `verify superopt --benchmark-gate`, `PROOF-EQUIV-BUDGET` |

---

## 3. Direct Cogen 自動差動オラクル (`--verify-oracle`)

```bash
# 境界値 + 決定論的疑似乱数ケース 100 件で参照 AST 評価と生成 ELF64 をクロスチェック
./bin/proteus cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  --verify-oracle --fuzz-cases 100 \
  --diag-format=sexpr \
  -o build/mini_rules_bin
```

- `--fuzz-cases <N>` は CWE-400 防止のため `1..1000` にクランプされます（既定 `100`）。
- 不一致が 1 件でもあれば `AXIOM-ORACLE-MISMATCH`（`phase=cogen-oracle`, `counterexample` 付き）を出力して終了コード `2` で停止します。

---

## 4. `proteus verify superopt` 統合ワークフロー

```bash
# AuditAxioms + Fresh 再検証 -> 任意ベンチゲート -> 任意パッチ適用 (Fail-Closed)
./bin/proteus verify superopt path/to/bundle.sexpr \
  --diag-format=sexpr
```

---

## 5. 自律修復閉ループ レシピ

1. `proteus cogen ... --verify-oracle --diag-format=sexpr` または `proteus verify superopt ... --diag-format=sexpr` を実行する。
2. 終了コードが `0` なら完了。
3. 終了コードが `2` なら `(counterexample ...)` と `(fix-hint ...)` を読み取り、候補ルール・評価器・LIR パッチを修正する。
4. 終了コードが `3` なら `(cwe ...)` に従い安全でない操作または秘密依存分岐を除去する。
5. 終了コードが `4` なら CFG 簡素化・ベンチマーク改善・境界確認を行い、ステップ 1 から再検証する。
