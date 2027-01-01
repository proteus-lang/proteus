# Axiom 信頼境界・段階的導入ガイド（Trust Boundary & Staged Adoption Guide）

本ドキュメントは、Proteus の形式検証サブシステム **Axiom** における **信頼計算基盤（TCB: Trusted Computing Base）**、**保証範囲**、**明示的な非保証範囲**、**段階的検証レベル CLI（`--axiom-level=0..3`）**、および **統一 AI 自己修復 S 式診断プロトコル（`--diagnostic-format=sexpr`）** の正式仕様を定める。

---

## 1. 信頼計算基盤（TCB）構成

Axiom は「コンパイラ全体を丸ごと形式証明する」のではなく、極小の TCB カーネルに証明検査責務を閉じ込める設計を採用している。

| コア TCB ファイル | 役割 | 行数上限目安 |
| :--- | :--- | :--- |
| [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm) | 非信頼ソルバが生成した LRAT 証明の最小独立チェッカ | 367 行 |
| [obs_spec.scm](../../src/axiom/equiv/obs_spec.scm) | ABI 観測可能状態（`sysv-amd64-obs` / `aapcs64-obs` 等）の定義・検査 | 361 行 |
| [kernel.scm](../../src/axiom/equiv/kernel.scm) | `%proof-seal` 発行・検証・`PartialEquiv` / `TotalEquiv` カーネル | 315 行 |
| [security_check.scm](../../src/axiom/equiv/security_check.scm) | `L_lir_core` スタック境界・opcode・定数時間（`AXIOM-SEC-001..003`）検証 | 430 行 |

- **合計**: **1,473 行**（2027-01-01 時点）。
- **不変条件**: CLI レベル管理・診断フォーマット・統計報告はすべて非 TCB 層（[proof_verifier.scm](../../src/axiom/proof_verifier.scm)・[diagnostic.scm](../../src/core/diagnostic.scm)・[driver.scm](../../src/driver/driver.scm)・[c_driver.scm](../../src/driver/c_driver.scm)）に配置し、TCB 4 ファイルは肥大化させない。
- **機械的境界チェック**: `make verify_kernel_boundary` により、コア TCB カーネルから非 TCB モジュールへの上向き参照ゼロを常時保証する。

---

## 2. 保証範囲と明示的な非保証範囲

`axiom-model-boundary-report`（[audit.scm](../../src/axiom/equiv/audit.scm)）と整合する公式の線引きを以下に示す。

### 保証範囲（Verified Scope）
- `L_lir_core` の意味論保存（`PartialEquiv` / `TotalEquiv` / シミュレーション等価性）
- 領域分割による合成的検証（compositional region splitting）
- LRAT 証明付き 64-bit ビットベクタ含意検証（非信頼ソルバの出力を TCB チェッカで再検証）
- 前提条件の非空虚性（non-vacuity SAT）検査
- ABI スタック安全性・禁止 opcode・定数時間セキュリティ不変条件（`AXIOM-SEC-001..003`）
- `verify-text` による ELF `.text` 機械語バイト列一致検証
- `define/total` による停止性証明と Fuel 省略、`define/verified` による篩型ハイブリッド BCE

### 明示的な非保証範囲（Out-of-Scope / Trusted Boundary）
1. **`define/total` 外の一般プログラムの停止性**: 明示的な停止性証人・ループ `decreases` ランクを持たない再帰／ループの無限ループ有無は保証しない。
2. **外部ホスト環境・物理ハードウェア・外部ツールチェイン**: ホスト OS カーネル・システムコール、物理 CPU マイクロアーキテクチャ／投機実行、外部アセンブラ・リンカ（使用時）は信頼前提に含まれる。
3. **フロントエンド構文解析と仕様意図**: C99 / Scheme パーサそのもの、および人間や AI が記述した仕様・契約が「本来の業務意図と合致しているか」は保証しない。
4. **明示的未定義動作（UB）入力**: 契約外・UB 入力に対する振る舞いは保証しない。

> これらの境界外リスクに対しては、DSN-33-45 の 4 層差動オラクルおよび LIR VM / EMI / Csmith 差動テストで継続的監視を行う。

---

## 3. 段階的検証レベル CLI（`--axiom-level=0..3`）

`proteus` および `proteus-cc` の双方が `--axiom-level=<0|1|2|3>`（または `--axiom-level <0|1|2|3>`）を受け付ける。

| レベル | 名称 | 有効化されるゲート | 想定ユースケース |
| :--- | :--- | :--- | :--- |
| `0` | Off（デフォルト） | 検証ゲート無効 | 高速プロトタイピング・探索開発 |
| `1` | Totality | `define/total` 停止性証明・Fuel 省略 | 停止性保証・Fuel 削減が必要なコア関数 |
| `2` | Refinement + SAST | Level 1 ＋ `define/verified` 篩型 BCE ＋ Self-SAST | 境界安全・静的セキュリティ監査が必要なモジュール |
| `3` | Full Audit | Level 2 ＋ `equiv-proof` / `Meets` / `security_check` / `verify_text` ＋ `--verify-ir=full` ＋ `--proof-stats` | リリース監査・高信頼ビルド・CI ゲート |

### Fail-Closed バリデーション（CWE-20）
- `0` / `1` / `2` / `3` 以外の値、または引数欠損はサイレントフォールバックせず **`DRV-AXIOM-001`** エラーと非ゼロ終了コードで即座に拒否される。

### 使用例

```bash
# Scheme コンパイル（Level 2 + 証明統計）
./bin/proteus build --axiom-level=2 --proof-stats -o build/app app.scm

# C99 コンパイル（Level 3 フル監査 + 機械可読 S 式診断）
./bin/proteus-cc --axiom-level=3 --diagnostic-format=sexpr -o build/app app.c

# 信頼境界レポート出力
./bin/proteus verify --model-boundary
```

---

## 4. 統一 AI 自己修復 S 式診断プロトコル

`--diagnostic-format=<mode>`（または `--diag-format=<mode>`）で出力形式を選択する。

- 有効値: `human`（デフォルト） / `sexpr` / `sexpr-pretty` / `sarif`
- 不正値・欠損値は CWE-20 Fail-Closed（**`DRV-DIAG-001`**）で拒否される。

### S 式スキーマ

すべての `PROOF-*` / `AXIOM-*` 診断は、パース可能かつ決定論的な以下の S 式で出力される。

```scheme
(diagnostic
  (code PROOF-CUTPOINT-FAIL)
  (cwe "CWE-345")
  (level error)
  (location (file "sample.scm") (line 12) (col 4))
  (message "Loop certificate base-case invariant failed at cut-point entry")
  (notes ())
  (help ("Ensure loop initialization produces identical cut-point state."))
  (phase axiom-kernel)
  (ast-path (loop-cert base-case))
  (cut-point L_loop)
  (counterexample ((%r0 . %r0)))
  (fix-hint (patch fix-loop-entry-invariant)))
```

### 標準終了コード

| コード | 意味 |
| :--- | :--- |
| `0` | 検証・コンパイル成功 |
| `1` | 一般エラー／CLI 引数バリデーション失敗（`DRV-AXIOM-001`, `DRV-DIAG-001` 等） |
| `2` | 証明反例・等価性失敗・カットポイント不一致・偽造シール |
| `3` | セキュリティ／定数時間違反（`AXIOM-SEC-001..003`） |
| `4` | ソルバ／記号実行予算超過（Fail-Closed） |

---

## 5. 関連資料
- [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- [DSN-33-46 Proteus Axiom 形式検証 ＆ 等価性検証アーキテクチャ](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
- [Issue #1137 (Axiom AI Repair Protocol)](../issues/closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
- [Issue #1348 (Trust Boundary, --axiom-level=0..3 & Unified Diagnostics)](../issues/closed/1000-1499/1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)
