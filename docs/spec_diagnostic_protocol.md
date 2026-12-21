# Proteus 構造化診断プロトコル仕様書 (Diagnostic Protocol v1.0)

本仕様書は、Proteus コンパイラ・言語ワークベンチ・内蔵形式検証カーネル Axiom・Self-SAST が共通で出力する構造化 S 式診断フォーマット `(diagnostic ...)` の **Protocol v1.0** 正典仕様を定義する。

> **バージョニング方針**: Proteus 全体がまだリリースバージョンを付与してリリースされていないため、本仕様を初版正式バージョン **`v1.0`**（`schema-version "1.0"`）として策定する。

- 実装参照: [src/core/diagnostic.scm](../src/core/diagnostic.scm)（`%build-diagnostic-sexpr`）
- 運用ガイド: [AI_AGENT_GUIDE.md](AI_AGENT_GUIDE.md), [CLAUDE.md](../CLAUDE.md)
- 設計背景: [DSN-33-25 §3](designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#3-柱-2-axiom--ai-スーパーオプティマイザ閉ループの製品化dsn-33-46-拡張), [DSN-33-45](designs/DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md), [DSN-33-46](designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)
- 既存回帰テスト: [tests/axiom/test_ai_repair_protocol.scm](../tests/axiom/test_ai_repair_protocol.scm)

---

## 1. 出力モード (`--diag-format`)

| モード | 説明 | 主な消費者 |
| :--- | :--- | :--- |
| `human`（既定） | Clang/Rustc 形式のスニペット・キャレット・ANSI カラー付き診断 | 人間の開発者 |
| `sexpr` | 1 行 1 診断の正規化 S 式 `(diagnostic ...)` | AI エージェント / 自動修復パイプライン |
| `sexpr-pretty` | 整形・インデント付き S 式 `(diagnostic ...)` | デバッグ・人間と AI の併用閲覧 |
| `sarif` | OASIS SARIF 2.1.0 JSON 出力 | セキュリティゲート / GitHub Code Scanning |

AI コーディングエージェントは、人間向け stderr の正規表現パースを避け、必ず `--diag-format=sexpr` と終了コード `0..4` を併用して分岐する。

---

## 2. `(diagnostic ...)` S 式スキーマ (Protocol v1.0)

`src/core/diagnostic.scm` の `%build-diagnostic-sexpr` が生成する正規構造を以下に示す。

### 2.1 必須フィールド（先頭 7 項目・順序固定）

すべての診断 S 式は先頭に以下の 7 フィールドをこの順序で保持する。

| 順序 | フィールド | 型 | 説明 |
| :---: | :--- | :--- | :--- |
| 1 | `(code <sym>)` | シンボル | 安定識別コード（例: `AXIOM-EQUIV-CEX`, `AXIOM-ORACLE-MISMATCH`, `SECCOMP-DYNAMIC-SYSCALL`）。 |
| 2 | `(cwe "<str>")` | 文字列 | 該当する CWE ID（例: `"CWE-250"`）。該当なしの場合は空文字列 `""`。 |
| 3 | `(level <sym>)` | シンボル | 重大度: `error` / `warning` / `note` / `help`。 |
| 4 | `(location (file "<str>") (line <int>) (col <int>))` | 連想リスト | ソース位置。不明時は `file "<unknown>"`, `line 0`, `col 0`。 |
| 5 | `(message "<str>")` | 文字列 | 簡潔な 1 行要約メッセージ。 |
| 6 | `(notes ("<str>" ...))` | 文字列リスト | 補足説明・マクロ展開トレース等の注記。 |
| 7 | `(help ("<str>" ...))` | 文字列リスト | 人間向けの改善助言メッセージ群。 |

### 2.2 標準拡張フィールド（任意・後方互換）

存在する場合のみ必須フィールドの後に追記される。未知の拡張フィールドを受信したパーサは、それを無視（Forward-Compatible）すること。

| フィールド | 型 | 説明 |
| :--- | :--- | :--- |
| `(schema-version "1.0")` | 文字列 | Protocol v1.0 識別子。省略時は既存レガシー出力と同義で v1.0 として解釈する。 |
| `(phase <sym>)` | シンボル | 発生フェーズ（例: `axiom-bv-solver`, `cogen-oracle`, `self-sast`, `lint-sexpr`, `seccomp-audit`, `frontend`）。 |
| `(dual-span (guest-file ...) (guest-line ...) (guest-col ...) (interp-file ...) (interp-line ...) (interp-col ...))` | 連想リスト | 言語ワークベンチのゲスト言語位置と評価器位置の対応情報。 |
| `(ast-path <sexpr>)` | リスト | 問題が発生した AST / IR ノードへの構造パス。 |
| `(counterexample ...)` | 構造化リスト | 失敗を再現する最小反例（§4 参照）。 |
| `(fix-hint ...)` | 構造化リスト | AI 自動修正を誘導する型付きパッチ指示（§3 参照）。 |

> **後方互換性保証**: 既存の [tests/axiom/test_ai_repair_protocol.scm](../tests/axiom/test_ai_repair_protocol.scm) が検証する `(phase axiom-bv-solver)`・`(counterexample (inputs ((x 0))))`・`(fix-hint (patch reject-unsafe-opt))` 形式は v1.0 の正当なサブセットとして完全互換を維持する。

---

## 3. 型付き `fix-hint` パッチ語彙

AI エージェントが自由文の誤解釈を避け、機械的に検証・適用できるよう、`fix-hint` 内のパッチ指示は以下の 6 種類の型付き語彙に標準化する。

```scheme
;; 1. 指定スパンの置換
(fix-hint
  (patch (replace-span
           (file "path/to/file.scm")
           (line 12) (col 4) (end-col 16)
           (text "(+ (+ a b) c)"))
         (rationale "binary-+ required for self-hosting")))

;; 2. 指定位置直前への挿入
(fix-hint
  (patch (insert-before
           (file "path/to/file.scm")
           (line 1) (col 1)
           (text "(!allow-extern #t)\n"))
         (rationale "declare external symbol usage")))

;; 3. S 式呼出の書換え（構造ベース）
(fix-hint
  (patch (rewrite-call
           (from (+ a b c))
           (to (+ (+ a b) c)))
         (rationale "proteus self-hosting lint enforces 2-arg +")))

;; 4. 安全でない演算・分岐の除去
(fix-hint
  (patch (remove-op (op raw-syscall))
         (rationale "blocked under seccomp-bpf sandbox policy")))

;; 5. 最適化候補・パッチの却下（Axiom 等価性失敗時）
(fix-hint
  (patch (reject-candidate (reason equiv-cex))
         (rationale "candidate diverges on counterexample input")))

;; 6. 手動／追加調査対象の明示
(fix-hint
  (patch (inspect (target cogen-specialization))
         (rationale "inspect residual specialized branch")))
```

| 語彙タグ | 用途 | 主な発生元 |
| :--- | :--- | :--- |
| `replace-span` | ソース範囲の厳密なテキスト置換 | `lint_sexpr`, フロントエンド構文エラー |
| `insert-before` | ディレクティブ・ガード・宣言の挿入 | Self-SAST, フロントエンド |
| `rewrite-call` | S 式パターンの構造的書換え | `lint_sexpr`, 最適化ヒント |
| `remove-op` | 禁止演算・非安全命令の除去 | Self-SAST, `seccomp` 監査 |
| `reject-candidate` | 等価性違反候補パッチの却下 | Axiom BV ソルバ, スーパーオプティマイザ |
| `inspect` | 局所調査箇所の誘導 | Cogen 差動オラクル, 境界超過 |

*レガシー互換*: 既存の `(fix-hint (patch <sym>))`（例: `(fix-hint (patch reject-unsafe-opt))`）は単一シンボル短縮形として引き続き受理する。

---

## 4. 再現可能 `counterexample` 標準構造

Axiom BV ソルバ・Direct Cogen `--verify-oracle`・SRFI-252 プロパティベーステスト（PBT）で共通利用できる最小反例スキーマを定める。

```scheme
(counterexample
  (inputs ((status . 503) (latency . 250) (port . 443) (is_external . 1)))
  (expected 2)
  (actual 0)
  (repro-cmd "./bin/proteus run rules_interp.scm -- 503 250 443 1"))
```

| フィールド | 必須 | 説明 |
| :--- | :---: | :--- |
| `(inputs ((<sym> . <val>) ...))` | 必須 | 反例を再現する入力束縛リスト。互換表記 `((<sym> <val>) ...)` も受理する。 |
| `(expected <val>)` | 推奨 | 参照仕様／AST 評価器／証明モデルが期待する値（既存名 `reference-result` と同義）。 |
| `(actual <val>)` | 推奨 | 候補コード／生成 ELF64 が返した実測値（既存名 `candidate-result` と同義）。 |
| `(repro-cmd "<str>")` | 推奨 | そのまま再実行して反例を確認できる決定論的コマンド（任意。信頼しない入力をそのままシェル展開してはならない）。 |

---

## 5. 標準終了コード規約 (`0..4`)

| 終了コード | 意味 | AI エージェントの推奨アクション |
| :---: | :--- | :--- |
| **`0`** | 成功（全検査・証明パス） | 次工程へ進む |
| **`1`** | 構文・マクロ展開・型・CLI 引数・一般コンパイルエラー | `location`・`help`・`fix-hint` を読みソース修正 |
| **`2`** | Axiom 形式検証／差動オラクル失敗（`counterexample` あり） | `counterexample` を検証し `fix-hint` に従い論理修正 |
| **`3`** | Self-SAST / 定数時間性 / CWE / `seccomp` ポリシー違反 | `cwe` と `fix-hint` に従い安全でない操作を除去 |
| **`4`** | 検証モデル境界外・予算上限・ベンチゲート失敗 | CFG 簡素化・予算調整・候補最適化を実施 |

---

## 6. 段階的カバレッジ拡張ロードマップ

| Phase | 対象コンポーネント | 主な出力フィールド | 状態 |
| :---: | :--- | :--- | :--- |
| **Phase 1** | Axiom BV ソルバ / Cogen `--verify-oracle` / `verify superopt` | `phase`, `dual-span`, `ast-path`, `counterexample`, `fix-hint` | 実装済み（#1137） |
| **Phase 2** | `scripts/lint_sexpr_core.scm`（自己ホスティング制約） | `schema-version "1.0"`, `rewrite-call` / `replace-span`（例: `(+ a b c)` → `(+ (+ a b) c)`） | 計画中 |
| **Phase 3** | Self-SAST（`src/core/sast.scm`）＆ `seccomp` 監査（[DSN-33-48](designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md)） | `cwe`, `SECCOMP-DYNAMIC-SYSCALL`, `remove-op`, 終了コード `3` | 設計確定 |
| **Phase 4** | フロントエンド構文・未定義シンボルエラー | `location`, 類似シンボル `replace-span` | 計画中 |

> **v1.0 実装移行方針**: 既存の `tests/axiom/test_ai_repair_protocol.scm` の S 式アサーションとの互換性を維持するため、`%build-diagnostic-sexpr` への `(schema-version "1.0")` 出力追加はオプトインまたは全パーサ検証を伴う Phase 2 以降で適用する。現時点では仕様契約と `proteus guide --format=sexpr` の `schema-version "1.0"` を先に統一済みである。
