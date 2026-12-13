[Proteus トップ](../README.md) > [ドキュメント一覧](README.md) > **3-Stage Bootstrap & 不動点自動検証プロトコル仕様書**

---

# Proteus 3-Stage Bootstrap & Fixed-Point Verification Protocol

## 1. 概要 (Overview)

Proteus は、コンパイラ自身が Scheme (Proteus) 自身によって記述された自己記述型・自己ホスト型（Self-Hosting）AOT コンパイラである。
プログラミング言語のコンパイラが真に自己完結し、意味論的閉包性（Semantic Closure）を保持していることを数学的・機械的に証明するためには、**「固定点到達（Fixed-Point Convergence / 不動点到達）」** の検証が不可欠である。

本ドキュメントは、Proteus における **3-Stage Bootstrap プロトコル** の数学的背景、ビルドステージ設計、固定点自動判定メカニズム（`make bootstrap_verify`）、および運用の手順を定義する。

- 関連仕様書:
  - [DSN-33 (Proteus 包括設計仕様書)](designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
  - [パイプライン・Nanopass 詳細仕様書](spec_pipeline.md)
  - [テストおよび検証ガイド](guide_testing.md)

---

## 2. 数学的背景と不動点理論 (Mathematical Foundations)

### 2.1 コンパイラの自己適用と不動点

形式言語理論および META II (Val Schorre, 1964) / CompCert の系譜において、コンパイラ $C$ をソースコード $S$ からターゲット言語コード $T$ への変換写像と捉える：

$$T = C(S)$$

コンパイラ $C$ のソースコード自身を $S_C$ とすると、コンパイラが自分自身をコンパイルする操作（自己適用）は次のように表現される：

$$C_1 = C_0(S_C)$$

ここで：
- $C_0$: 初期ホスト環境（Stage 0: ホスト言語上のインタプリタまたは既存のシードコンパイラ）
- $S_C$: Proteus コンパイラのソースコード (`compiler.scm` + 標準ライブラリ群)
- $C_1$: 第1世代コンパイラ (Stage 1 Executable)

さらに、$C_1$ を用いて自分自身のソースコード $S_C$ を再コンパイルする：

$$C_2 = C_1(S_C)$$

$C_0$ の言語処理系特性（浮動小数点丸め、辞書順序、ガベージコレクション動作、データレイアウトなど）による影響が完全に払拭され、Proteus の意味論のみによってコンパイラが自律生成された場合、$C_2$ が出力するコードは $C_2$ 自身の生成物と完全に一致する：

$$C_3 = C_2(S_C)$$
$$C_2 \equiv C_3 \quad (\text{Fixed Point reached: } \operatorname{diff}(C_2, C_3) = \emptyset)$$

このとき、コンパイラ変換関数 $F(X) = X(S_C)$ における不動点（Fixed Point）に到達したと判定される。

```mermaid
graph TD
    S0["Stage 0: シード / ホスト環境 (bin/proteus-boot または gosh)"] -->|"compiler.scm を入力"| S1["Stage 1: 初代コンパイラバイナリ (scheme-stage1)"]
    S1 -->|"compiler.scm を再コンパイル"| S2["Stage 2: 第2世代コンパイラ (scheme-stage2)"]
    S2 -->|"compiler.scm を再々コンパイル"| S3["Stage 3: 第3世代コンパイラ (scheme-stage3)"]
    S2 -.->|"アセンブリ出力 (stage2.s)"| DIFF{"cmp -s stage2.s stage3.s<br/>(固定点検証)"}
    S3 -.->|"アセンブリ出力 (stage3.s)"| DIFF
    DIFF -->|"完全一致 (0 bytes diff)"| SUCCESS["固定点到達！<br/>(bin/proteus-boot へ反映)"]
    DIFF -->|"不一致検出"| FAILURE["エラー中断・差分調査"]
```

---

## 3. 3-Stage パイプライン構成 (Pipeline Stages)

| ステージ | 入力ソース | 実行エンジン | 出力物 | 目的・検証項目 |
| :---: | :---: | :---: | :---: | :---: |
| **Stage 0** | `build/compiler.scm` + `lib/core/*.scm` | `bin/proteus-boot` または `gosh` (`--with-gosh`) | `build/stage1.s` → `build/scheme-stage1` | ブートストラップシードによる初期ネイティブコード生成 |
| **Stage 1** | `build/proteus_core.scm` | `build/scheme-stage1` | `build/stage2.s` → `build/scheme-stage2` | 初代自己ホストバイナリによる自己コンパイル |
| **Stage 2** | `build/proteus_core.scm` | `build/scheme-stage2` | `build/stage3.s` → `build/scheme-stage3` | 外部依存を完全に排除した純粋ネイティブコード生成 |
| **Stage 3** | `build/proteus_core.scm` | `build/scheme-stage3` | スモークテストバイナリ | 固定点成立確認、スモークテスト（Exit Code 42 検証） |

---

## 4. 検証コマンドと Makefile ターゲット (Verification Commands)

### 4.1 ワンコマンド固定点自動検証 (`bootstrap_verify` / `bootstrap_verify_modular`)

```bash
# モジュラー並列ブートストラップ & 純粋 ELF 不動点検証 (推奨 / Issue #995)
make -j4 bootstrap_verify_modular

# 純粋 ELF モード（中間 .s/.o 非依存・内蔵アセンブラ/リンカ使用）
make bootstrap_pure_elf

# モノリシック版 3-Stage 不動点検証
make bootstrap_verify
```

実行フロー：
1. `build/proteus_core.scm` の統合（標準ライブラリ + コンパイラパス群）
2. `build/scheme-stage1`（Stage 1）のビルド
3. `build/scheme-stage2`（Stage 2）のビルド
4. `build/scheme-stage3`（Stage 3）のビルド
5. `cmp -s build/stage2.s build/stage3.s` によるバイト単位一致検査
6. 一致時：`build/scheme-stage3` を `bin/proteus-boot` に更新し、正常終了 (Exit Code 0)
7. 不一致時：`diff -u` を表示して直ちに異常終了 (Exit Code 1)

### 4.2 独立ステージビルド

```bash
# Stage 1 単体ビルド
make stage1

# Stage 2 単体ビルド
make stage2

# Stage 3 単体ビルド
make stage3
```

### 4.3 スクリプト直接実行

```bash
# 全段ブートストラップ検証
./bootstrap.sh

# Gauche (gosh) のみを用いたフルスクラッチ・ブートストラップ（bin/proteus-boot 非依存）
rm -f bin/proteus-boot
./bootstrap.sh --with-gosh
```

### 4.4 シードバイナリ (`bin/proteus-boot`) の透明性と CI 生成方針

- **シード検証**: `bin/proteus-boot` を信頼せずソースコードのみから再構築する場合は、`./bootstrap.sh --with-gosh` を実行して Stage 2 == Stage 3 のビット完全一致を確認できます。
- **CI アーティファクト移行計画**: [ci.yml](../.github/workflows/ci.yml) で毎回 `proteus-boot` と `proteus-boot.sha256` をソースからビルド・公開しており、将来的にはリポジトリへのバイナリ同梱を廃止し CI / リリース成果物からの取得へ移行する方針です（詳細は [SECURITY.md](../SECURITY.md) を参照）。

---

## 5. トラブルシューティング (Troubleshooting)

### 5.1 不一致（Discrepancy）が発生した場合の診断手順

Stage 2 と Stage 3 で生成コードに差分が生じる場合、主に以下の要因が考えられる：

1. **非決定論的なハッシュマップ/テーブル順序**:
   - シンボルテーブルや自由変数リストの走査順序が、ポインタアドレスや実行時ハッシュシードに依存していないか調査する（`src/core/helpers.scm` の辞書走査ロジック確認）。
2. **中間表現（IR）のステートリーク**:
   - Pass 間のグローバル状態・カウンタ（ラベル ID や一時レジスタ ID）が、コンパイル単位ごとに正しく初期化されているか確認する。
3. **未定義変数の参照や末尾呼出しスタック破壊**:
   - `grep -q "^\*\*\* ERROR:" build/stage*.s` で Scheme 例外が出力途中に混入していないか確認する。

### 5.2 差分調査用ワンライナー

```bash
diff -u build/stage2.s build/stage3.s | colordiff | head -n 100
```
