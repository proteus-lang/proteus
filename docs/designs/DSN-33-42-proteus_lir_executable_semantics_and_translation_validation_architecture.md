# [DSN-33-42] Proteus LIR 形式意味論・参照 VM（`<lir-vm>`）・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書

- **文書番号**: `DSN-33-42` *(旧 `DSN-33-45` 内蔵 SAST/DAST・旧 `DSN-33-46` Axiom 証明検証器統合)*
- **上位文書**: [[DSN-33] PROTEUS 包括設計仕様書: S式メタコンパイラ基盤 ＆ 多重バックエンドトランスレーションアーキテクチャ](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**:
  - [[DSN-33-11] Proteus 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE 設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-12] Proteus 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-21] Proteus ステージ多相メタコンパイラ ＆ 二村射影フラクタル実行基盤設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-43] Proteus 3方式統合・二村射影 Scheme インタプリタ自動生成・双対導出 ＆ メタ循環統合アーキテクチャ設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)
  - [[DSN-33-45] Proteus コンパイラ内蔵 SAST / DAST・多層差分オラクル ＆ ハードニング C99 パイプラインアーキテクチャ設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [[DSN-33-46] Proteus コンパイラ内蔵証明検証器（Lean 型契約・機能等価性検証 ＆ Verified AI Superoptimization）アーキテクチャ設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [[DSN-33-41] ILisp・Proteus AOT・Proteus JIT 3種実行系 継続的性能評価基盤 設計仕様書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
- **対象サブシステム**: `proteus/vm/lir_interpreter.scm`, `proteus/lir/lir_semantics.scm`, `proteus/lir/lir_verifier.scm`
- **関連正典仕様**: [Proteus Canonical 低レベル IR (LIR) 正典仕様書](../../docs/spec_lir.md) / [テスト実行ガイド](../../docs/guide_testing.md)
- **文書ステータス**: `APPROVED`

---

## 1. 概要と背景課題 (Overview & Motivation)

Proteus は [fuzz_lir_differential.scm](../../tests/lir/fuzz_lir_differential.scm)、[test_stage_oracle.scm](../../tests/workbench/test_stage_oracle.scm)、[test_single_source_oracle.scm](../../tests/workbench/test_single_source_oracle.scm)、[lib/property.scm](../../lib/core/property.scm)（SRFI 252）、[test_pure_bootstrap.sh](../../tests/compiler/test_pure_bootstrap.sh)、および [lir_verifier.scm](../../src/lir/lir_verifier.scm) によって重厚なテスト網と構文不変条件検査を備えている。一方で、**「LIR の意味論を単一の正本として保持し、各最適化・変換パスがそれを保存していることを機械的に検証する層」** が構造的に欠落していた。

| 欠落していた要素 | 現行コードベースでの顕在事例と影響 |
| :--- | :--- |
| **実行可能な LIR 意味論の正本不在** | LIR 各命令の厳密な挙動が [spec_lir.md](../../docs/spec_lir.md) の散文表・[lir_interpreter.scm](../../src/vm/lir_interpreter.scm)・[133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)・[nanopass_meta.scm](../../src/core/nanopass_meta.scm)・[140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm) に分散実装されていた。結果として [Issue #989](../issues/closed/0500-0999/989-fix-scheme-lir-store-wb-clobber-metadata-and-c99-opt-gating.md) では、`%store` ライトバリアの `%rdx`/`%rax` 破壊契約が `nanopass_meta.scm` から漏れ、`test_call_cc` Test 5 の実行時 `type-error` を招いた。 |
| **パス単位の翻訳検証不在** | 誤コンパイル発生時に、Pass `132a` (SCCP)〜`133g` (Reg Coalesce) のどのサブパスが意味を変えたか自動特定できなかった（[Issue #988](../issues/closed/0500-0999/988-harden-c99-call-arg-register-liveness-with-explicit-abi-masks.md) の `%rdi` 上書きも Lua 実行時 SIGSEGV で顕在化）。 |
| **書換え規則の網羅検証不在** | Pass `133` や [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm) の局所書換えが全入力・全フラグ（`ZF`/`SF`/`OF`/`CF`）について等価であるかの網羅的裏付けがない。 |
| **未定義動作 (UB) モデルの未定義** | C99 の符号付きオーバーフローやシフト範囲外、Scheme の 2 の補数ラップアラウンドに対する `%poison` / 即時 `%ub` の境界が未明文化で、LICM（[#976](../issues/closed/0500-0999/976-implement-ssa-loop-analysis-and-licm-pass.md)）や GVN（[#973](../issues/closed/0500-0999/973-implement-ssa-sccp-gvn-adce-and-decompose-lir-peephole.md)）の健全性基準が曖昧。 |

本設計書では、外部ツールチェイン非依存（Zero-Dependency セルフホスト原則）を維持しつつ段階的に形式検証へ近づける 4 段構成のアーキテクチャを定義する。なお、本仕様が担う「LIR 実行可能形式意味論・参照 VM・パス単位翻訳検証」を土台とし、フロントエンド表層 CST 監査・共通 MIR テイント追跡・PEG ファジング・Pass 160 ハードニング C99 出力を統合したコンパイラ内蔵 SAST/DAST 全体仕様は **[DSN-33-45](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** に、また Lean 言語の概念をベースとした契約検証・記号実行による静的機能等価性検証および Verified AI Superoptimization の全体仕様は **[DSN-33-46](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** にそれぞれ分離・正本化する。

---

## 2. 実行可能な LIR 形式意味論の正本化 (`define-lir-op` & 5 系統単一射影)

### 2.1 単一正本マクロ `define-lir-op` (`proteus/lir/lir_semantics.scm`)

[#964](../issues/closed/0500-0999/964-unify-vm-and-sanitizer-checks-via-define-mem-check.md) の `define-mem-check` および [#944](../issues/closed/0500-0999/944-unify-host-and-guest-value-representation-via-define-value-repr.md) の `define-value-repr` で実証された**「実行可能 S 式 DSL 単一正本方式」**を、LIR 全命令へ拡張する。新規モジュール `proteus/lir/lir_semantics.scm`（コンパイラ準拠のためローカル `set!` 禁止・固定長引数手続き）に全命令を記述する。

```scheme
;; Pure arithmetic: wraps mod 2^64 unless :nsw is attached; shift count >= width yields %poison
(define-lir-op %udiv
  :operands    ((dst reg-or-vreg i64) (a operand i64) (b operand i64))
  :flags-effect none
  :reads       (a b)
  :writes      (dst)
  :clobbers    ()
  :mem-effect  none
  :semantics   (if (= b 0)
                   (ub 'div-by-zero)
                   (u64-quotient a b)))

;; Managed GC write-barrier store: explicitly tracks conditional clobbers matching 140a_x86_isel
(define-lir-op %store
  :operands    ((base reg i64) (off offset i64) (src imm-or-reg i64))
  :flags-effect (if (wb-trigger? base off src) clobber-all none)
  :reads       (base off src)
  :writes      ()
  :clobbers    (cond
                 ((wb-sib-or-rcx? base off src) '(%rdx %rax %r10 %r11))
                 ((wb-pair-or-box? base off src) '(%rdx %r10 %r11))
                 (else '()))
  :mem-effect  (if (wb-trigger? base off src) barrier write)
  :semantics   (mem-write64! (+ base off) src))
```

### 2.2 5 系統への単一射影アーキテクチャ

`define-lir-op` レジストリを唯一の真理（Single Source of Truth）とし、以下の 5 コンポーネントへ機械的に射影または自動整合検査を行う。

```mermaid
flowchart TD
    SRC["proteus/lir/lir_semantics.scm\n(define-lir-op 正本レジストリ)\noperands / flags / clobbers / mem-effect / semantics"]
    VM["1. LIR Reference VM\n(proteus/vm/lir_interpreter.scm)\nL_mir_ssa + L_lir_core + Shadow Mem"]
    FOLD["2. CTFE & 定数畳み込み\n(Pass 132a SCCP / 133a Const-Fold)\n純粋意味論式の静的評価"]
    META["3. 解析・副作用メタデータ\n(proteus/compiler/nanopass_meta.scm)\nlir-inst-defines-reg? / memory-barrier?"]
    VER["4. LIR Verifier\n(proteus/lir/lir_verifier.scm)\nオペランド数・型・フラグ整合検査"]
    DOC["5. 正典仕様書自動生成\n(docs/spec_lir.md)\nオペコード辞書表の自動出力"]

    SRC -->|"直接ディスパッチ生成"| VM
    SRC -->|"副作用なし部分評価"| FOLD
    SRC -->|"reads/writes/clobbers 抽出"| META
    SRC -->|"operands 制約抽出"| VER
    SRC -->|"spec_lir 生成スクリプト"| DOC
```

### 2.3 純粋 Scheme 製 LIR 参照仮想マシン (`<lir-vm>`, Issue #834) *(DSN-33-13 より統合)*

`DSN-33-13`（AOT バックエンド）との責務分離に基づき、LIR 命令セットを機械語や C へ落とさずに直接解釈実行する参照仮想マシン（[lir_interpreter.scm](../../src/vm/lir_interpreter.scm)）の仕様を本設計書に統合する。

- **機械状態モデル (`<lir-vm>`)**: 64ビット汎用レジスタ群、SSE2 XMM 浮動小数点レジスタ群、仮想レジスタテーブル（`vregs`）、フラグレジスタ（`ZF`/`SF`/`CF`/`OF`）、16MB 線形メモリ空間（`0..4095` NULL ページ保護、`64KB..8MB` ヒープ、`8MB..16MB` スタック）、および `10,000,000` 命令の決定論的 Fuel カウンタ（`*lir-vm-default-fuel*`）を備えた 100% Pure Scheme 製参照 VM。
- **フロントエンド／バックエンド分離検証**: x86-64 コード生成の不具合とフロントエンドの Lowering 不具合を完全に切り分け、C99 フロントエンド出力 LIR や `L_mir_ssa` / `L_lir_core` のビット幅・符号拡張・オーバーフロー挙動の参照オラクルとして機能する。

---

## 3. 2 層未定義動作モデル（`%poison` vs 即時 `%ub`）と精錬関係 (`src ⊑ tgt`)

Proteus は **Scheme**（タグ付き固定幅演算およびラップアラウンド前提）と **C99** が共通の `L_mir_ssa` / `L_lir_core` を通過し、既に `pass-132a4-mir-licm`（[#976](../issues/closed/0500-0999/976-implement-ssa-loop-analysis-and-licm-pass.md)）や `pass-132a2-mir-gvn`（[#973](../issues/closed/0500-0999/973-implement-ssa-sccp-gvn-adce-and-decompose-lir-peephole.md)）が稼働している。純粋演算を即座に UB にすると、LICM がループ条件より前に純粋算術を投機的巻き上げした際にすべて不健全扱いになるため、Alive2（PLDI 2021）に倣った **2 層 UB モデル** を採用する。

| 区分 | トリガ条件 | 挙動と伝播規則 | 許容される最適化 |
| :--- | :--- | :--- | :--- |
| **確定値（Wrap）** | 無印の `%add`, `%sub`, `%imul`, `%band`, `%bor`, `%bxor` | $2^{64}$ を法とする決定論的ラップアラウンド（Scheme 互換） | 任意の位置への投機移動・CSE・定数畳み込み |
| **値レベル `%poison`** | 範囲外シフト（`cnt < 0` または `cnt >= 64`）、`:nsw` / `:nuw` 属性付き加算・減算・乗算のオーバーフロー | `(%poison reason)` 値を返し、純粋 ALU/比較命令を通過すると `%poison` を伝播。`%jump-if*` 分岐条件・メモリアドレス・除数に到達した時点で **即時 `%ub`** へ昇格 | 分岐前の投機移動（`select` や DCE で消費されなければ健全） |
| **効果レベル即時 `%ub`** | ゼロ除算・剰余（`%udiv`/`%sdiv`/`%urem`/`%srem`）、`INT64_MIN / -1`、境界外/NULL/UAF/二重解放メモリアクセス（`#962`/`#964`）、未初期化物理レジスタ参照 | 実行を即座に中断し `(%ub tag loc)` を返す。推測的巻き上げ不可 | 制御依存が確定している場合のみ安全（CSE は同支配節内限定） |

### パス正当性（精錬関係 Refinement `src ⊑ tgt`）

入力状態 $\sigma$ に対するプログラム $P$ の意味論的結果を $\llbracket P \rrbracket(\sigma) \in \{\text{Val}(v), \text{Poison}(r), \text{UB}(t)\} \times \text{MemTrace}$ と定義する。変換後プログラム $P'$ が $P$ を精錬する（$P \sqsubseteq P'$）とは、すべての初期状態 $\sigma$ に対して次が成り立つことである：
1. $\llbracket P \rrbracket(\sigma)$ が `UB` でないならば、$\llbracket P' \rrbracket(\sigma)$ も `UB` ではない（**新奇 UB 導入禁止**）。
2. 観測可能メモリ更新列・外部システムコールトレースが $\llbracket P \rrbracket(\sigma)$ と完全に一致する。
3. 戻り値について、元が $\text{Poison}$ のときのみ変換後は任意の具象値 $\text{Val}(v)$ へ確定（refinement）してよい。元が $\text{Val}(v)$ なら厳密に $v = v'$ でなければならない。

---

## 4. パス単位の翻訳検証 (Per-Pass Translation Validation)

### 4.1 第 1 段（軽量版）：`pass_manager.scm` パス前後 VM 差分検証モード

[pass_manager.scm](../../src/core/pass_manager.scm#L1752-L1840) のミドルエンドはすでに `pass-132` → `pass-132a (SCCP)` → `132a2 (GVN)` → `132a4 (LICM)` → `132a3 (ADCE)` → `132b`、さらに Pass `133` も `133a`〜`133g` の 7 サブパスへ細分化されている。この構造を直接活用するため、以下を実装する：

1. **`L_mir_ssa` 仮想レジスタ実行アダプタ (`lir_interpreter.scm`)**:
   [lir_interpreter.scm](../../src/vm/lir_interpreter.scm) は現在物理レジスタ層の `L_lir_core` / `L_lir_mach` のみ実行可能である。ここに `(vreg N)` 仮想レジスタバンクと SSA ブロック引数渡し（`%jump lbl (a1 ...)` → `(%block lbl (p1 ...) ...)`）の実行ステップを追加し、`L_mir_ssa` と `L_lir_core` の双方を同一の `define-lir-op` 正本で実行可能にする。
2. **`pass_manager.scm` フック `--verify-each-pass-vm[=N]`**:
   `pass-131` 以降の任意パス $T_i$ 実行直前・直後の IR ペア $(IR_{i-1}, IR_i)$ に対し、代表テスト入力および決定論的 PRNG 入力（既定 $N = 8$ パターン、シャドウメモリ・Fuel 上限付き）で双方を実行し、$IR_{i-1} \sqsubseteq IR_i$ を自動照合する。乖離時は **最初に壊したパス ID・関数名・入力ベクトル** を即座に報告して停止する。

### 4.2 第 2 段（強化版 / 任意）：CI 上の有界記号実行・SMT オラクル

セルフホスト方針（バイナリ・ランタイムでの外部依存ゼロ）を損なわないよう、ホストツール `cc -E` と同じ位置付けの **CI 専用開発オラクル**（`scripts/verify_tv_smt.py`）として、小関数（ループ回数有限展開・単体 CFG）の `L_mir_ssa` / `L_lir_core` ペアを SMT-LIB2（64-bit ビットベクトル理論 `QF_ABV`）へ変換し、Z3 で全入力に対する $IR_{i-1} \sqsubseteq IR_i$ を検証できる拡張口を設ける。

---

## 5. ピープホール規則・命令選択の小ビット幅網羅検証

Pass `133`（`133b` ウィンドウ / `133c` 拡張畳み込み）および Pass `143`（[143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm)、Issue `#968` により構造化タプル表現へ移行済み）の書換え規則を、`(define-rewrite-rule name lhs rhs :guard pred :bw-safe #t)` 形式で宣言的に記述する。

1. **純粋 Scheme 4-bit / 8-bit 網羅チェッカー（外部依存ゼロ、`make test` 常時組込）**:
   ビット幅パラメータ $W \in \{4, 8\}$ の下で `define-lir-op` の意味論を評価し、条件ガードを満たす **すべての入力組合せ**（$W=4$ なら 2 オペランド $2^8 = 256$ 通り、3 オペランドまたはフラグ組合せでも数万通り・数ミリ秒）で `lhs` と `rhs` の出力値・`ZF/SF/OF/CF` フラグ・`%poison/%ub` を全数照合する。たとえば `movsxd` 除去（`#984`）や `cmp r, 0 → test r, r`（`OF`/`CF` 変化のガード漏れ等）の境界バグを外部 SMT なしで網羅検出できる。
2. **CI 64-bit 完全検証（任意）**:
   ビット幅依存の規則（定数境界・即時シフトマスク等）については、`define-rewrite-rule` 定義から SMT-LIB2 を出力して CI 上で $W=64$ 検証を行う。

---

## 6. ランダムプログラム生成（EMI / Csmith）・SysV ABI 相互運用・`mix` 等式検証

| 検証手法 | 対象層 | 具体的な Proteus 統合方式 |
| :--- | :--- | :--- |
| **EMI (Equivalence Modulo Inputs)** | C99 / LIR / Backend | LIR VM に基本ブロック実行カウント記録を付け、ある入力 $I$ で **1 回も実行されなかったブロック** の命令削除・条件反転・ダミー計算注入を行い、同入力 $I$ でのネイティブ ELF 出力が元プログラムと一致することを検査（**他コンパイラ不要で Proteus 単体完結**）。 |
| **Csmith / YARPGen 差分テスト** | [parser.scm](../../src/frontends/c99/parser.scm) 〜 `bin/proteus-cc` | UB-free なランダム C99 プログラムを生成し、`gcc -O2` と `proteus-cc -O2`（および `-O0`）の出力チェックサムを比較。 |
| **SysV AMD64 ABI 相互運用ジェネレータ** | [type_layout.scm](../../src/frontends/c99/type_layout.scm), [c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm), [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm) | ネスト構造体・共用体・ビットフィールド・浮動小数点混在・7 引数以上スタック渡し・`sret`・可変長引数をランダム生成し、**呼び出し側 `gcc`/`clang` ↔ 呼ばれ側 `proteus-cc`** およびその逆方向のクロスリンクを実行テストする（GCC `struct-layout-1` 相当）。 |
| **二村射影 `mix` 等式テスト** | [eval_in_language.scm](../../src/core/eval_in_language.scm), [lib/property.scm](../../lib/core/property.scm) | SRFI 252 プロパティテストにより、静的入力 $s$・動的入力 $d$・小規模インタプリタ/ターゲット式 $p$（`letrec`, `case`, 名前付き `let` 後方ジャンプループ `#965` 含む）をランダム生成し、$\llbracket\text{mix}\rrbracket(p, s)(d) = \llbracket p \rrbracket(s, d)$ を 100+ 試行×決定論シードで自動検証する。 |

---

## 7. 複雑アルゴリズムの事後チェッカー（Result Checkers）と非目標

132（Braun SSA）・133f（複雑 CFG レジスタ割付）・131（GC スタックマップ）のような高度な最適化アルゴリズムは、変換器本体を形式証明する代わりに、アルゴリズムより桁違いに簡潔な **O(V+E) 事後チェッカー（Result Checker）** で出力正当性を毎回保証する（[#990](../issues/closed/0500-0999/990-reduce-c99-rsp-accesses-by-80-percent-via-global-ssa-and-xmm-regalloc.md) 実装時の安全網となる）：

1. **記号的レジスタ割付チェッカー (`verify-regalloc-equivalence`, Rideau & Leroy CC 2010 方式)**:
   Pass `133f` / `133g` の前後 CFG について、制御フロー合流点ごとに仮想変数/スタックスロット $v$ から物理格納先（物理レジスタまたは `[rsp + off]`）への写像環境を前方データフローで計算し、各使用地点で読み出される物理格納先が元の仮想変数/スロットの最新定義と一致すること、および呼び出し境界（`abi_info`）・GC ライトバリア（`%store`）による破壊と干渉しないことを検査する。
2. **Braun SSA 整合チェッカー (`verify-ssa-dominance-and-phis`)**:
   [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm) 出力および SCCP/GVN/LICM 後 CFG に対し、全 SSA 仮想レジスタの単一定義性・支配木における定義支配（Strict Dominance）およびブロック引数の型/本数一致を検査する。
3. **GC スタックマップ生存ポインタチェッカー (`verify-safepoint-stackmaps`)**:
   全 `%safepoint` 命令で生存解析上ライブな管理ポインタ集合と生成された `stackmaps` ビットマップとの包含一致を検証する。

> **非目標 (Non-Goals)**: CompCert のような Coq / Lean によるコンパイラ本体の完全機械化証明（定理証明器上への全コンパイラ再実装）は、保守コストおよびセルフホスト制約・外部依存ゼロ原則と相容れないため採用しない。外部証明支援系を用いるとしても、LIR コア意味論（§2）の小サブセットを照合する補助仕様に留める（なお、純粋 Scheme で完結する内蔵 Lean 型契約・静的機能等価性証明検証器の詳細は [DSN-33-46](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) を参照）。

---

## 8. 段階的導入ロードマップ ＆ Issue 連携マトリクス

| 段階 | 実装対象 | 状態 | 対応 Issue / 関連ファイル | 主な検証効果 |
| :---: | :--- | :---: | :--- | :--- |
| **第 1 段** | **LIR 実行可能意味論の正本化 (`define-lir-op` + `poison`/`ub`) ＆ パス単位 VM 翻訳検証 (`--verify-each-pass-vm`)** | **完了** | **[Issue #997](../issues/closed/0500-0999/997-implement-executable-lir-semantics-and-per-pass-vm-translation-validation.md)** (`proteus/lir/lir_semantics.scm`, [lir_interpreter.scm](../../src/vm/lir_interpreter.scm), [pass_manager.scm](../../src/core/pass_manager.scm)) | 意味論・畳み込み・メタデータの乖離を構造的に根絶し、既存全テストで「どの最適化パスが壊したか」を即特定。 |
| **第 2 段 (T1)** | **ピープホール（Pass 133 / 143）＆ 命令選択規則の 4/8-bit 網羅等価性検証チェッカー** | **New** | **[Issue #1048](../issues/closed/1000-1499/1048-implement-small-bitwidth-exhaustive-peephole-rule-verifier.md)** ([133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm), [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm)) | 書き換え規則のフラグ・`%poison`/`%ub` 境界バグを外部依存ゼロで網羅検出。 |
| **第 2 段 (T2)** | **部分評価器 `mix` 等式 ($\llbracket\text{mix}\rrbracket(p, s)(d) = \llbracket p \rrbracket(s, d)$) SRFI 252 プロパティテスト** | **New** | **[Issue #1049](../issues/closed/1000-1499/1049-implement-srfi-252-property-tests-for-futamura-mix-equation.md)** ([eval_in_language.scm](../../src/core/eval_in_language.scm), [property.scm](../../lib/core/property.scm)) | 二村射影の部分評価ループ・`case`・`letrec` 等価性を 100+ 試行で自動検査。 |
| **第 3 段 (T3)** | **SysV AMD64 ABI 相互運用ランダム生成クロスリンクテスト（GCC/Clang ↔ `proteus-cc`）** | **New** | **[Issue #1050](../issues/closed/1000-1499/1050-implement-sysv-amd64-abi-random-cross-link-test-generator.md)** ([type_layout.scm](../../src/frontends/c99/type_layout.scm), [c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm), [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)) | ランダム構造体・共用体・ビットフィールド・可変長引数の C ABI 互換性を保証。 |
| **第 3 段 (T4)** | **LIR VM 駆動 EMI ＆ Csmith / YARPGen 差分テストハーネス** | **New** | **[Issue #1051](../issues/closed/1000-1499/1051-implement-lir-vm-driven-emi-and-csmith-differential-harness.md)** ([lir_interpreter.scm](../../src/vm/lir_interpreter.scm), [parser.scm](../../src/frontends/c99/parser.scm))・[Issue #996](../issues/closed/0500-0999/996-implement-self-dast-peg-fuzzing-triple-oracle-and-shrinking.md) | C99 FE 〜バックエンドの潜在バグを未到達コード変異＋ランダム生成 C で掘り出す。 |
| **第 4 段 (T5)** | **複雑アルゴリズム O(V+E) 事後チェッカー 3 点セット（Regalloc / Braun SSA / Stackmap）** | **New** | **[Issue #1052](../issues/closed/1000-1499/1052-implement-post-pass-result-checkers-for-regalloc-ssa-stackmaps.md)** ([132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm), [131_lir_safepoint.scm](../../src/lir/131_lir_safepoint.scm), [lir_verifier.scm](../../src/lir/lir_verifier.scm))・[Issue #990](../issues/closed/0500-0999/990-reduce-c99-rsp-accesses-by-80-percent-via-global-ssa-and-xmm-regalloc.md) | 複雑 CFG レジスタ割付や高度 SSA 最適化・GC マップの実装リスクを O(V+E) チェッカーで封じ込め。 |
| **IR-V1** | **既存 Self-SAST / Self-DAST / Axiom CI 統合・`test_self_dast` ゼロ Gauche 化・`--verify-ir=fast\|full` CLI** | **完了** | **[Issue #1293](../issues/closed/1000-1499/1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)** ([driver.scm](../../src/driver/driver.scm), [c_driver.scm](../../src/driver/c_driver.scm), [test_self_dast.scm](../../tests/compiler/test_self_dast.scm)) | SAST/DAST/TV/Peephole/Axiom/軽量 EMI の CI 必須化、`test_self_dast` ゼロ Gauche 化、`--verify-ir=fast\|full` CLI と RSS 予算ゲート PASS。 |
| **IR-V2** | **MIR/LIR O(V+E) 事後チェッカー（SSA/`mem2reg`/Regalloc/Stackmap）＆ 実パス→Axiom 自動検証ブリッジ** | **完了** | **[Issue #1294](../issues/closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)** ([lir_verifier.scm](../../src/lir/lir_verifier.scm), [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm), [pass_manager.scm](../../src/core/pass_manager.scm)) | 正常系/故障注入負例 PASS、`133*`/`133d`/`143*` 書換え断片の不健全反例 0 件、`--verify-each-pass-vm` 拡充 PASS。 |
| **IR-V3** | **HIR 盲点解消（Scheme `040`〜`120` 不変条件＆前後評価オラクル・C99 `sema` 型付き AST / Self-SAST 監査）** | **完了** | **[Issue #1295](../issues/closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)** ([verifier.scm](../../src/core/verifier.scm), [sast.scm](../../src/core/sast.scm), [sema.scm](../../src/frontends/c99/sema.scm)) | 5 段 Scheme HIR O(N) 不変条件＆SRFI 252 等価性 PBT PASS、C99 `verify-c99-typed-unit`＋`sast-audit-c99-ast`（SARIF 2.1.0）PASS。 |
| **IR-V4** | **Axiom Proof-Carrying 最適化（`%proof-seal` / `define-lir-contract` 消費）＆ 構造認識 IR 直接ミューテーション DAST** | **完了** | **[Issue #1296](../issues/closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)** ([proof_verifier.scm](../../src/axiom/proof_verifier.scm), [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm), [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm), [test_ir_mutation_dast.scm](../../tests/lir/test_ir_mutation_dast.scm)) | `:bounds-checked`/`non-overlapping?`/`:terminating`/`:meets-verified` 消費＆`PROOF-CWE-807`/`AXIOM-MEETS-003` Fail-Closed 拒否、型保存 IR ミューテータ＋`<= 12` 命令デルタシュリンカ PASS。 |

> **個別関数等価性証明・バイナリ突合との連携**: 個別ホット関数の `equiv-proof` v2・純粋 Scheme BV/CDCL ソルバ・`L_lir_core` ケイパビリティ契約・`verify-text` / `analyze diff` については [DSN-33-46](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（`Issue #1038`–`#1047`）と相互補完する。

---

## 9. 参考文献 (Verified Citations)

- Amir Pnueli, Michael Siegel, Eli Singerman, *"Translation Validation"*, **TACAS 1998** (LNCS 1384).
- George C. Necula, *"Translation Validation for an Optimizing Compiler"*, **PLDI 2000**.
- Silvain Rideau, Xavier Leroy, *"Validating Register Allocation and Spilling"*, **CC 2010** (LNCS 6011).
- Xuejun Yang, Yang Chen, Eric Eide, John Regehr, *"Finding and Understanding Bugs in C Compilers"* (Csmith), **PLDI 2011**.
- Vu Le, Mehrdad Afshari, Zhendong Su, *"Compiler Validation via Equivalence Modulo Inputs"* (EMI), **PLDI 2014**.
- Nuno P. Lopes, David Menendez, Santosh Nagarakatte, John Regehr, *"Provably Correct Peephole Optimizations with Alive"*, **PLDI 2015**.
- Vsevolod Livinskii, Dmitry Babokin, John Regehr, *"Random Testing for C and C++ Compilers with YARPGen"*, **OOPSLA 2020** (*PACMPL*).
- Nuno P. Lopes, Juneyoung Lee, Chung-Kil Hur, Zhengyang Liu, John Regehr, *"Alive2: Bounded Translation Validation for LLVM"*, **PLDI 2021**.
- Alexa VanHattum, Monica Pardeshi, Chris Fallin, Adrian Sampson, Fraser Brown, *"Lightweight, Modular Verification for WebAssembly-to-Native Instruction Selection"* (Crocus / Cranelift ISLE), **ASPLOS 2024**.

---

## 10. コンパイラ内蔵 SAST / DAST・多層差分オラクル ＆ ハードニング C99（旧 `DSN-33-45` 統合）

> [!NOTE]
> 本節は旧 `DSN-33-45`（Issue #1288 により本正本 `DSN-33-42` へ SSOT 統合）の仕様を保持する。

### 1. 概要とアーキテクチャ上の位置づけ

Proteus は外部の巨大なセキュリティ製品や外部ツールチェインに依存せず、自身が既に保有する **Nanopass / Picopass / Attopass パイプライン**（[DSN-33-12](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)）、**多層 IR（CST / HIR / MIR / LIR）**（[DSN-33-11](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md), [DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)）、**ステージ多相評価器（Now/Later）**（[DSN-33-21](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)）、**LIR Reference VM（`<lir-vm>`）**（[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）、**PEG 基盤**（[DSN-33-22](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)）、および **構造化診断 S 式** をそのまま転用・自己適用することで、**純粋 Scheme 完結型の SAST / DAST 閉ループ** を実現する。

なお、[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) が「LIR 命令の実行可能形式意味論・`<lir-vm>` 参照意味論・最適化パス単体の翻訳検証（Translation Validation）」を正本として担うのに対し、本設計書 `DSN-33-45` は **フロントエンド表層 CST から共通 IR・LIR・C99/ELF バックエンドまでを貫通する脆弱性検査（SAST）、ファジング・差分オラクル（DAST）、および Pass 160 を用いた C99 ハードニング／外部ファザー連携の統合仕様** を規定する。

```mermaid
flowchart TB
    subgraph FE ["フロントエンド層 (CST / 言語固有検証)"]
        direction LR
        SCM["R7RS Scheme / ALisp"]
        C99["C99 フロントエンド<br/>(frontend_c/)"]
        DSL["PEG ベース DSL /<br/>Python サブセット"]
        FuzzPEG["PEG 文法反転ファザー<br/>(peg/fuzzer.scm)"] -.->|"valid/boundary/chaos/<br/>metamorphic"| FE
    end

    subgraph SAST_LAYER ["SAST 3層検査 & 選択的計装"]
        CST_Audit["1. 表層 CST 監査<br/>(frontend-attopass)"]
        IR_Audit["2. 共通 HIR/MIR 監査<br/>(sast.scm / dataflow.scm)<br/>CWE-119/843/400 + テイント + Proof"]
        LIR_Audit["3. 低レベル LIR 検証<br/>(lir_verifier.scm)<br/>Core/Managed 境界 & タグ残留0"]
        CST_Audit --> IR_Audit --> LIR_Audit
    end

    subgraph DAST_ORACLE ["DAST 多重差分オラクル & 出力生成"]
        direction LR
        Now["Now 辞書直接評価"]
        LirVM["LIR Shadow VM<br/>(lir_interpreter.scm)<br/>Bounds/UB/Fuel トラップ"]
        ELF["x86-64 Native ELF<br/>(Pass 140/144)"]
        C99Out["Pass 160 C99 バックエンド<br/>(--emit-hardened-c99 /<br/>--emit-libfuzzer-harness)"]
    end

    FE --> CST_Audit
    LIR_Audit --> DAST_ORACLE
    DAST_ORACLE -->|"不一致 / トラップ検知"| Shrink["Shrinker (shrinker.scm)<br/>& 構造化診断 (diagnostic.scm)"]
    Shrink -->|"最小修復 (patch ...)"| FE
```

#### 1.1 既存コンパイラとの決定的な違い

既存産業用コンパイラでも個別の構成要素は存在するが、Proteus はこれらを単一の純粋 Scheme メタコンパイラ基盤へ統合する点で独自の立ち位置をとる。

| 比較観点 | 既存コンパイラ（GCC `-fanalyzer` / Clang + ASan / rustc + Miri / Alive2） | Proteus メタコンパイラ基盤（`DSN-33-45`） |
| :--- | :--- | :--- |
| **SAST と DAST の関係** | 静的解析（GIMPLE/MIR）、サニタイザ（ASan）、参照 VM（Miri）、ファザー（Csmith/AFL++）、翻訳検証（Alive2）が別ツール・別実装として分断 | 同一の Nanopass/Attopass・ステージ多相評価器（Now/Later）・`<lir-vm>` から SAST と DAST の両方を単一ソースで導出 |
| **多言語対応のコスト** | 言語ごとにフロントエンドと専用の静的解析器・ファザーを個別構築する必要あり | PEG 文法＋薄い評価器で共通 HIR/MIR/LIR に合流するため、新言語・DSL にも IR レベルの SAST/DAST が自動継承 |
| **自己適用の閉包性** | C++ / Rust で実装され外部ビルド環境や外部ファザーに依存 | 純粋 Scheme で完結し、`Self-SAST → Self-Compile → Self-DAST` をブートストラップの閉ループ内に統合可能 |

#### 1.2 共通 IR への自己適用が全フロントエンド言語に効く理由と限界

Proteus の全フロントエンド（R7RS Scheme、ALisp、C99、Python サブセット、PEG ベース独自 DSL）は最終的に共通の中間表現（HIR → MIR SSA → Core LIR）へ正規化されるため、IR レベルの SAST・DAST は以下の **4 つの直接的効果** をもたらす。

1. **言語横断セキュリティ検査の自動適用**: 共通 IR 上に実装したテイント追跡、Capability（OCaps）境界遮断、Fuel 制御、境界チェック検証が、Scheme のみならず C99 や新規追加 DSL にも追加実装ゼロで適用される。「Python サブセット／DSL 側で受け取った外部入力が FFI 境界を跨いで C99 側の生バッファへ流入する」クロス言語脆弱性も一括検知できる。
2. **フロントエンド変換バグの即座な炙り出し**: 構文解析を通過した後の脱糖・型推論・Lowering の破綻（例：C99 構造体レイアウトや暗黙変換ミス）を、`attopass` / [lir_verifier.scm](../../src/lir/lir_verifier.scm) と多層差分オラクルが即座に捕捉する。
3. **新言語・DSL 追加時の検証基盤自動継承**: 短い PEG 文法とステージ多相評価器を追加した瞬間から、共通 IR の SAST・DAST・`<lir-vm>` 検証が自動で効く。
4. **Source Span / `ast-path` による元言語位置への逆引き修復**: HIR/MIR/LIR で検出した違反であっても、構文来歴を辿って利用者が記述した元の C99 / Scheme / DSL のファイル・行・列を指す構造化 `(diagnostic ...)` を出力できる。

一方で、**IR 自己適用だけではカバーできない領域（フロントエンド固有の穴）** が 3 点存在するため、本設計では二段構えの防御を採用する。

- **表層構文・API 固有の危険パターン**: Python の `__subclasses__` / `eval` や C99 プリプロセッサの危険なマクロ展開、フォーマット文字列（CWE-134）は共通 IR への抽象化前に意味が失われるため、各フロントエンド入口の **表層 CST 監査（`frontend-attopass`）** で遮断する。
- **パーサ・字句解析器自身の耐性**: 深層ネスト括弧や不正 UTF-8 列、インデント境界でのクラッシュ・無限ループは IR 到達前に発生するため、**PEG 文法反転ファザー（[fuzzer.scm](../../src/peg/fuzzer.scm)）** で入口を直接叩く。
- **コードカバレッジの偏り（Subset Blindness）**: コンパイラ自身のソースコードは安全なセルフホストサブセットで書かれているため、Self-SAST/Self-DAST だけでは C99 の複雑なポインタ演算やユーザー言語特有の構文を踏み抜けない。ゆえに C99 / ユーザー DSL 向けファズコーパスと組み合わせる。

---

### 2. コンパイラ内蔵 SAST（静的アプリケーションセキュリティテスト）

#### 2.1 現行実装済み基盤（Issue #993 / #994）

[sast.scm](../../src/core/sast.scm) および [diagnostic.scm](../../src/core/diagnostic.scm) により、以下の SAST コア機能はすでに実装・テスト済み（[test_self_sast.scm](../../tests/compiler/test_self_sast.scm)）である。

- **`define-attopass-suite` 融合単一走査エンジン**: 複数ルールを先頭タグ（`head-tags`）別 256 バケット＋ワイルドカード表へ事前コンパイルし、ノードあたり `O(1)` ディスパッチの単一 `O(N)` 非破壊走査を実行する（通常コンパイル負荷への影響を最小化）。
- **登録済み共通 IR・セルフホスト監査ルール**:
  - `SAST-CWE-119`: 静的スタック/ヒープ境界外アクセスおよび NULL ポインタ参照検査。
  - `SAST-CWE-843`: GPR/XMM レジスタドメイン、LIR 命令アリティ（`lir_semantics.scm` 照合）、Call ABI ビットマスク、ライトバリア破壊契約検査。
  - `SAST-CWE-400`: 過大スタックフレーム（`*sast-max-frame-bytes*`）および無セーフポイントループ検査。
  - `SAST-SELFHOST-001`〜`006`: セルフホスト許容サブセット検査（可変長ドット引数、6 引数超 `case-lambda`、組み込み演算アリティ、第一級プリミティブ参照、ローカル `set!`、共有タグ `0x1` 環境における `pair?` より前の `procedure?` 検査）。
  - `SAST-CSP-001`: ステージ多相評価（Cross-Stage Persistence）におけるクロージャ／ボックス／継続の越境リフト禁止。
- **二重マシン可読出力**: `--self-sast` 起動時、`--diag-format=human|sexpr|sarif` および `--sarif-out <path>` により、構造化 S 式および OASIS SARIF 2.1.0 JSON を生成する（パス走査防止と JSON エスケープ適用済み）。
- **低レベル LIR 検証（[lir_verifier.scm](../../src/lir/lir_verifier.scm)）**: Managed Dialect 命令（`%alloc`, `%managed-write-barrier`, `%capture-cc` 等）の Core LIR への残留ゼロ検証および生メモリ演算・レジスタ契約検証を実施。
- **契約・証明検証器連携（[proof_verifier.scm](../../src/axiom/proof_verifier.scm) / [DSN-33-46](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）**: 偽造不能トークン `*proof-seal-cap*`（`eq?` 検証、`PROOF-CWE-807`）を契約境界として `define/total` 停止性証明、`define-theorem` 検証、配列境界チェック省略封緘（`:bounds-checked`）、および CTFE `:terminating` 証明を疎結合連携済み。

#### 2.2 拡張アーキテクチャ：表層 CST × 共通 MIR テイント × Proof-Guided 計装

次期拡張（[Issue #1015](../issues/closed/1000-1499/1015-advance-embedded-sast-dast-taint-and-hardened-c99-pipeline.md)）では、現行の構造検査を以下の 3 層へ引き上げる。

##### Layer 1: 表層 CST 監査（`frontend-attopass`）
共通 IR へ降格する前の各フロントエンド構文木で、言語固有の危険構文を遮断する。
- **R7RS Scheme / ALisp**: 未認可のグローバル副作用プリミティブ（`eval`, `system`, 無制限ファイルポート生成）の Capability なし呼び出し禁止。
- **C99 フロントエンド（[frontend_c/](../../src/frontends/c99/)）**:
  - フォーマット文字列脆弱性（非定数フォーマット引数の `printf` 系：`CWE-134`）。
  - 暗黙の符号付き／符号なし整数変換や幅縮小による符号拡張・境界バイパス（`CWE-190` / `CWE-195`）。
  - プリプロセッサ段階（[preprocessor.scm](../../src/frontends/c99/preprocessor.scm)）での危険な再帰マクロ展開や未定義トークン連結の検知。
- **Python サブセット / 独自 DSL**: `__subclasses__`, `__globals__` 等の危険なリフレクション属性参照の静的遮断。

##### Layer 2: 共通 MIR SSA 上のクロス言語テイント追跡（[dataflow.scm](../../src/core/dataflow.scm) 拡張）
既存の単調格子（Monotone Framework）データフロー基盤（[dataflow.scm](../../src/core/dataflow.scm)）を拡張し、`L_mir_ssa` 上で疎なテイント格子 `⊥ (Untainted) < Tainted(source-kind) < ⊤ (Unknown/Mixed)` を計算する。
- **Source**: 外部入力ポート、`argv` / 環境変数、FFI 境界からの入力、`LLVMFuzzerTestOneInput` バッファ。
- **Sanitizer / Declassifier**: 境界検証を通過したパス（`proof_verifier.scm` による範囲証明または明示的 `sanitize` 境界）。
- **Sink**: `unsafe` 外の生ポインタ演算（`%peek-u8` / `%poke-u8`）、C99 配列添字・`memcpy` サイズ引数、ファイルシステム／OS Capability 呼び出し。
- **クロス言語追跡**: Scheme/DSL 側で汚染された変数が C99 関数（または逆方向）へ FFI 経由で渡された場合も、同一の `L_mir_ssa` 値フローグラフ上で到達可能性を 1 度だけ解析して検知する。

##### Layer 3: SAST 駆動の選択的計装（Proof-Guided Instrumentation）
SAST と証明検証器（[proof_verifier.scm](../../src/axiom/proof_verifier.scm)、詳細は [DSN-33-46](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）を `*proof-seal-cap*` 契約経由で疎結合に連携させ、セキュリティと実行性能を両立する。
- **証明済み安全箇所**: `define/total`・`define/verified`・区間解析により境界内／非オーバーフロー／停止性が静的に証明された箇所には `:bounds-checked` / `:terminating` 封緘を付与し、**実行時チェックをゼロオーバーヘッドで省略**する。
- **未証明・テイント到達箇所**: 証明に失敗した箇所、または外部テイントが到達しうる Sink にのみ、選択的に境界検査・整数オーバーフロー検知・Fuel 減算命令を自動注入する。

#### 2.3 構造化診断 S 式と AI エージェント向け最小修復プロトコル

[diagnostic.scm](../../src/core/diagnostic.scm) が生成する構造化診断 S 式に、機械適用可能な修復ヒントフィールド（`ast-path` および `fix-hint`）を標準化する。

```scheme
(diagnostic
  (id SAST-TAINT-001)
  (cwe "CWE-120")
  (severity error)
  (location (file "parser.c") (line 142) (col 18) (ast-path (fn parse_hdr body 3 arg 1)))
  (message "Untrusted input from 'recv_buf' reaches unchecked memory write")
  (trace ((source "ffi:recv_packet" "net.scm" 28 5)
          (sink   "%poke-u8"        "parser.c" 142 18)))
  (fix-hint (patch (target-ast-path (fn parse_hdr body 3))
                   (action wrap-bounds-check)
                   (limit-expr "buf_len"))))
```

これにより、AI コーディングエージェントはソースファイル全体を再生成することなく、`ast-path` と `fix-hint` を手掛かりに最小限の `(patch ...)` で脆弱性を修正し、`proteus --self-sast` で即時再検証する最短自己修復ループを回せる。

---

### 3. コンパイラ内蔵 DAST（動的アプリケーションセキュリティテスト）＆ 多層差分オラクル

#### 3.1 現行実装済み基盤（Issue #996）

[fuzzer.scm](../../src/peg/fuzzer.scm)、[lir_interpreter.scm](../../src/vm/lir_interpreter.scm)、[eval_in_language.scm](../../src/core/eval_in_language.scm)、および `proteus/tests/shrinker.scm` / [test_self_dast.scm](../../tests/compiler/test_self_dast.scm) により、以下の中核機構が実装済みである。

- **最小導出高さ（`min-height`）付き PEG 文法反転ファザー（[fuzzer.scm](../../src/peg/fuzzer.scm)）**: 決定論的シード PRNG（31-bit Xorshift）を用い、全 15 本の `.peg` 文法 AST から `valid` / `boundary` / `chaos` / `metamorphic` の 4 戦略で入力を自動合成する。
- **LIR Shadow VM DAST オラクル（`eval-lir-dast-oracle`）**: [lir_interpreter.scm](../../src/vm/lir_interpreter.scm) 上でシャドウメモリ（ヒープ境界外・UAF・二重解放検知）、`define-mem-check`、2 層 `%poison`/`%ub` 厳格検査、ゼロ除算トラップ、および計算ステップ予算（Fuel 上限）を有効化して安全に実行する。
- **真の 3 重差分オラクル（`run-true-triple-differential-oracle`）**: ① Now 評価器 × ② LIR Shadow VM × ③ Native x86-64 ELF 実行の結果を照合し、不一致やクラッシュ時に構造認識型 Shrinker（部分木置換・`ddmin`・スカラー二分探索）で最小再現ケースを自動抽出する。

#### 3.2 2 層計装実行ハーネスと PEG 文法駆動ファジング＋自動 Shrinking

本仕様では DAST 実行ハーネスを明確に 2 層として運用する。

1. **Layer 1（LIR Reference VM による高精度 DAST）**: ネイティブコード生成の前段で `<lir-vm>` を実行し、NULL ページ保護、リニアメモリ境界トラップ、UB 毒化伝播、および Fuel 枯渇トラップ（無限ループ DoS 検知）を OS プロセスクラッシュなしに捕捉する。
2. **Layer 2（ネイティブ ELF / ハードニング C99 バイナリによるブラックボックス DAST）**: 生成されたスタンドアロン ELF バイナリまたは Pass 160 出力バイナリを隔離一時ディレクトリ上で実行し、実プロセスレベルの境界入力・ABI 境界・コマンドライン引数を検証する。

#### 3.3 メタモルフィック変異 × 四重差分オラクル

現行の 3 重差分オラクルを拡張し、**Pass 160（C99 バックエンド）→ GCC/Clang** および **メタトレーシング JIT（[DSN-33-23](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md), [DSN-33-43](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)）** と統合した多層差分オラクルを構成する。

- **メタモルフィック変異（意味保存摂動）**:
  - **束縛時間摂動（Binding-Time Perturbation）**: `Now`（静的）と `Later`（動的）のステージ境界を意図的に反転させ、部分評価前後で結果が変化しないか検証する。
  - **死分岐・等価コード挿入（EMI / Dead Code）**: 実行時に到達しない分岐（および最適化パス ON/OFF、例：SROA / BCE / LICM の切り替え）を注入し、最適化による境界チェックの誤消去（サイレントバグ）を炙り出す。
- **四重差分オラクル比較経路**:
  1. **Now 辞書評価**（コンパイル時参照意味論）
  2. **LIR Shadow VM**（[lir_interpreter.scm](../../src/vm/lir_interpreter.scm) + 厳格 UB/Fuel トラップ）
  3. **x86-64 ネイティブ ELF**（Pass 140 / 144 自前ツールチェーン）
  4. **Pass 160 ポータブル C99 → ホスト GCC/Clang**（独立外部コンパイラによるクロスチェック）

差分不一致が発生した際は、[pass_manager.scm](../../src/core/pass_manager.scm) の `--disable-pass` / `--dump-after` と組み合わせて「どの最適化パス・どのターゲットで意味が壊れたか」を自動バイセクト特定し、Shrinker で最小再現ケースを `proteus/tests/` に出力する。

---

### 4. C99 フロントエンド × Pass 160（C99 バックエンド）× SAST/DAST 統合パイプライン

#### 4.1 C99 → 共通 IR → C99 変換の 5 つの構造的意義

「C99 フロントエンド（[frontend_c/](../../src/frontends/c99/)）→ 共通 IR（MIR/LIR）→ Pass 160 C99 バックエンド（[160_backend_c.scm](../../src/backends/c/160_backend_c.scm)）」は単なるソース往復ではなく、コンパイラ工学およびセキュリティ実運用上、以下の 5 つの価値を持つ。

1. **フロントエンドとネイティブバックエンドの完全切り分け（差分オラクル）**: C99 プログラムの動作異常時、Pass 160 出力を GCC/Clang でビルドして突合することで、「C99 フロントエンド／MIR 変換のバグ」と「x86-64 コード生成／ABI のバグ」を分離できる。
2. **未対応 CPU アーキテクチャへの即時移植**: 自前ネイティブバックエンドを持たないターゲット（RISC-V、Cortex-M 等）に対しても、マクロ展開・型解決・構造体レイアウト計算済みのフラットで純粋なポータブル C99 を供給できる。
3. **コンパイル時安全計装の注入（Source-to-Source Hardening）**: プリプロセス後の型付き IR・MIR 上で SAST / テイント / 境界チェックを織り込み、安全化済み C99 として再出力できる。
4. **多言語混在コードの単一 C99 ソース統合**: R7RS Scheme、Python サブセット、独自 DSL と C99 コードを共通 IR 上で結合し、外部ビルドシステム不要の自己完結型単一 C99 ソース（または共有ライブラリ用 C ソース）へパッケージングできる。
5. **外部バックエンド最適化の借用**: Proteus 上で高水準解析・SAST 最適化を終えたコードを GCC/Clang `-O3` へ渡し、SIMD ベクトル化等の恩恵を併用できる。

#### 4.2 セキュリティ特化出力モード（`--emit-hardened-c99` / `--emit-libfuzzer-harness`）

Pass 160（[160_backend_c.scm](../../src/backends/c/160_backend_c.scm)）および [c_driver.scm](../../src/driver/c_driver.scm) に以下の 2 つのセキュリティ出力モードを新設する（[Issue #1015](../issues/closed/1000-1499/1015-advance-embedded-sast-dast-taint-and-hardened-c99-pipeline.md)）。

```mermaid
flowchart LR
    Src["入力ソース<br/>(レガシー C99 / Scheme + C99 混在)"] --> FE["C99/Scheme フロントエンド<br/>(マクロ展開・Sema・CST 監査)"]
    FE --> MIR["共通 MIR SSA<br/>(テイント追跡・Proof 検証)"]
    MIR -->|"Proof-Guided 選択的計装<br/>(境界チェック / オーバーフロー / Fuel)"| P160["Pass 160 (160_backend_c.scm)"]
    P160 -->|"--emit-hardened-c99"| HardC["ハードニング済み単一 C99<br/>(任意の組込み/GCC/Clang でビルド可能)"]
    P160 -->|"--emit-libfuzzer-harness"| FuzzC["LLVMFuzzerTestOneInput 付き C99<br/>(clang -fsanitize=fuzzer,address,undefined)"]
```

1. **`--emit-hardened-c99`（レガシー C99 自動堅牢化モード）**:
   - 複雑な `#ifdef` やネストマクロを正規化・展開しつつ、MIR テイント解析と `proof_verifier.scm` の結果に基づき、**安全証明が取れなかった配列アクセス・整数演算・ループにのみ境界チェック／オーバーフロー罠／Fuel 減算を埋め込んだ単一ポータブル C99 ソース**を出力する。
   - 多言語混在プロジェクト（例：DSL で書いた入力パーサ＋既存 C99 エンジン）も言語境界を跨いだテイント監査済みの 1 ファイル C99 として出荷できる。
2. **`--emit-libfuzzer-harness`（外部カバレッジ誘導ファザー直結モード）**:
   - 対象エントリ関数に対し `int LLVMFuzzerTestOneInput(const uint8_t *Data, size_t Size)` 互換ハーネスとテイント／境界監視フックを自動生成して C99 出力に付与する。
   - ホストの `clang -fsanitize=fuzzer,address,undefined`（または AFL++）でビルドするだけで、Proteus 独自の `<lir-vm>` 検証に加え、業界標準のカバレッジ誘導型ファジングと ASan/UBSan をシームレスに連動できる。

---

### 5. ブートストラップ閉ループ統合と段階的導入ロードマップ

Proteus の 3 段階セルフホスティング（[bootstrap.sh](../../bootstrap.sh)：Stage 1 → Stage 2 → Stage 3）に SAST・DAST を段階的に組み込み、コンパイラ開発者とフロントエンド利用者の双方に対して継続的な安全性保証を提供する。

| フェーズ | 対象機能と主要コンポーネント | 状態 / 対応 Issue | 完了・品質ゲート基準 |
| :---: | :--- | :---: | :--- |
| **Phase 1** | **基礎 Self-SAST ＆ Self-DAST 確立**：`define-attopass-suite`（CWE-119/843/400, Self-Host 001〜006, CSP-001）、SARIF 2.1.0 出力、PEG 反転ファザー（15 文法）、3 重差分オラクル＋Shrinker | **完了** ([Issue #993](../issues/closed/0500-0999/993-implement-self-sast-fused-attopass-and-sarif-gate.md), [Issue #996](../issues/closed/0500-0999/996-implement-self-dast-peg-fuzzing-triple-oracle-and-shrinking.md)) | `test_self_sast` / `test_self_dast` 全 PASS、違反 0 件 |
| **Phase 2** | **C99 `frontend-attopass` ＆ MIR クロス言語テイント ＆ Pass 160 ハードニング出力**：表層 C99 監査（CWE-134/190/195）、`dataflow.scm` テイント格子、Proof-Guided 選択的計装、`--emit-hardened-c99` / `--emit-libfuzzer-harness` | **起票・計画中** ([Issue #1015](../issues/closed/1000-1499/1015-advance-embedded-sast-dast-taint-and-hardened-c99-pipeline.md)) | クロス言語テイント検出テスト PASS、libFuzzer ハーネス正常ビルド・動作 |
| **Phase 3** | **ブートストラップ完全閉ループ化 ＆ 四重差分・自動修復**：`bootstrap.sh` への Self-SAST + 時間制限 Self-DAST 必須組込、Pass 160 経由 4 経路差分オラクル＋メタモルフィック摂動、`diagnostic.scm` `(patch ...)` 自動修復ループ | **起票・計画中** ([Issue #1015](../issues/closed/1000-1499/1015-advance-embedded-sast-dast-taint-and-hardened-c99-pipeline.md)) | `Stage 2 == Stage 3` 一致＋Self-SAST/Self-DAST ゲート通過、CI 常時回帰ゼロ |

#### 5.1 将来の個別製品切り出しを見据えた疎結合設計方針

SAST・DAST（本書 `DSN-33-45`）および証明検証器（[DSN-33-46](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）は、まずは Proteus コンパイラ内蔵機能として高速に開発・自己適用を進めるが、将来的にそれぞれ **独立した単体製品（スタンドアロン SAST/DAST ツール、独立検証器）として切り出す可能性が大きい**。そのため、コンパイラ本体とのインターフェースは **共通 IR（`L_mir_ssa` / `L_lir_core`）S 式、`(diagnostic ...)` / SARIF 2.1.0 出力、および `*proof-seal-cap*` 封緘トークン契約** のみに限定し、コンパイラ内部の可変状態へ直接依存しない疎結合構成を維持する（詳細は [DSN-33-46 §5](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) を参照）。

---

## 11. コンパイラ内蔵証明検証器（Axiom）・関係等価性検証 ＆ Verified AI Superoptimization（旧 `DSN-33-46` 統合）

> [!NOTE]
> 本節は旧 `DSN-33-46`（Issue #1288 により本正本 `DSN-33-42` へ SSOT 統合）の仕様を保持する。

### 1. 概要と基本設計思想

汎用コンパイラの `-O2` / `-O3` 最適化は、コンパイル時間制限や汎用性、あるいは呼び出し元アプリ固有の入力範囲制約（例：$0 \le x < 2^{16}$）やターゲット CPU 固有命令を活かしきれないことがある。本設計書は、NoCompiler（Lean 4 による型付きアセンブリ検証および機能等価性検証）の設計思想を取り入れ、Proteus が既に保有する **[proof_verifier.scm](../../src/axiom/proof_verifier.scm)**（`define/total`, `define-theorem`, `*proof-seal-cap*`）と **[lir_semantics.scm](../../src/lir/lir_semantics.scm)**（`define-lir-op` 単一正本）を拡張した **コンパイラ内蔵証明検証器（Embedded Proof Verifier v2）** のアーキテクチャを定義する。

#### 1.1 「生成・探索」と「検証（極小 TCB カーネル）」の完全分離

本アーキテクチャの中核原則は、**「最適化候補や証明書を生成する AI エージェント／外部探索器を一切信頼せず、独立した小さな証明検証カーネルだけが採用可否を決定する」** 点にある（TCB: Trusted Computing Base の極小化）。

```mermaid
flowchart LR
    Prof["1. ホット関数抽出<br/>(Profiler / Benchmark)"] --> Orig["通常コンパイル済み<br/>L_lir_core ホット関数 (cL)"]
    Orig --> Agent["2. AI エージェント書き換え探索<br/>(未信頼: 任意の最適化を探索)"]
    Agent -->|"最適化候補 (cR) ＋<br/>equiv-proof v2 (Matching Points /補題)"| Prefilter["3. Reference VM 差分フィルタ<br/>(lir_interpreter.scm ms 級弾き)"]
    Prefilter -->|"明らかなバグ"| Agent
    Prefilter -->|"事前検査通過"| Kernel["4. 内蔵 Axiom 極小 TCB カーネル<br/>(symexec + normalize + bv_solver + security_check)"]
    Kernel -->|"失敗: (diagnostic ...)<br/>反例・失敗 Matching Point"| Agent
    Kernel -->|":equiv-verified #t<br/>(*proof-seal-cap* 封緘)"| Backend["5. LIR パッチ適用 (Pass 133+)<br/>ELF / C99 / AArch64 出力"]
```

- **AI エージェント側**: 分岐除去（`cmov` / ビット演算化）、命令スケジューリング、ループ内の冗長リロードのレジスタ保持＋比較フォールバック（ICU 型投機最適化）、入力範囲制約を活かした数式簡約などを自由に探索し、候補プログラム `cR` と `equiv-proof` v2 S 式証明書を出力する。重い CDCL/SMT 探索（`bv_search`）も非信頼探索層としてここに位置づけ、探索アルゴリズムの不具合が TCB を侵さない構造とする。
- **証明検証カーネル側（`(proteus axiom equiv)`）**: 候補の探索手法や探索器の正しさには一切依存せず（高速計算結果を無検証公理として受理しない原則：`native_decide` 型リスク排除）、単一正本 `lir_semantics.scm` に基づいて **Matching Points シミュレーション＋ガード付きフォールバック＋LRAT 証明書検査 (`lrat_checker`)＋ABI/定数時間性検査** を機械的に検査し、合格した場合のみ偽造不能トークン `*proof-seal-cap*` と `:equiv-verified #t` を付与してバックエンドへ引き渡す。

#### 1.2 DSN-33-42 / DSN-33-45 との責務境界

| 文書番号 | 単一責務（正本） | 主な対象・手法 |
| :---: | :--- | :--- |
| **[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** | LIR 実行可能形式意味論（`define-lir-op`）・`<lir-vm>` 参照 VM・パス単位の動的翻訳検証 | 最適化パス単体の VM 差分翻訳検証、事後 O(V+E) チェッカー |
| **[DSN-33-45](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** | コンパイラ内蔵 SAST・DAST・Pass 160 ハードニング C99 出力 | CST/MIR テイント解析、PEG 反転ファジング、4 重差分オラクル、libFuzzer 連携 |
| **`DSN-33-46` (本書)** | **Lean 型契約・静的機能等価性証明検証器 ＆ Verified AI Superoptimization** | `define/total`, `define-theorem`, 記号実行、Cut Point 証明書、`TotalEquiv` |

---

### 2. 現行実装済み基盤（`proof_verifier.scm` / Issue #994・#1016）

[proof_verifier.scm](../../src/axiom/proof_verifier.scm)（1,586 行）には [Issue #994](../issues/closed/0500-0999/994-implement-proteus-proof-dsl-totality-theorems-and-bce.md) および [Issue #1016](../issues/closed/1000-1499/1016-implement-embedded-proof-verifier-relational-equivalence-and-ai-superopt.md) により以下の契約・証明基盤が既に実装され、Stage 0b ゲート・`test_proof_equiv_v2` (20/20 PASS)・`test_proof_dsl` (28/28 PASS) で常時検証されている。

1. **偽造不能能力トークン (`*proof-seal-cap*`)**: `(make-vector 1 '%proof-seal-cap)` を `eq?` ポインタ同一性で照合し、ユーザー記述の偽装属性（`PROOF-CWE-807`）を拒否する信頼境界を確立済み。
2. **`define/total` ＆ `define-theorem`**: 構造的減少・`:measure` 停止性証明、純粋関数タクティク、および `:bounds-checked` / `:terminating` 属性封緘を実装済み。
3. **v2 関係等価性基盤 (`proof-sym-step`, `equiv-norm-expr`, `define-equiv-certificate`)**: `lir_semantics.scm` の `lir-sem-op-sym-kind` から射影した記号実行、Hash-consed DAG 正規化、`--verify-equiv` / `--export-lean4` CLI、および単一 Cut Point 証明書検査を実装済み。

一方で、Tacit Research が実証した水準の「プロファイラ連動の自由な低水準最適化と完全自動証明」へ引き上げるには、以下の v3 拡張（Phase F1〜F6）が必要となる。

1. **TCB 極小分離と固定 ABI スペック**: `proof_verifier.scm` 内の統計・DSL・CLI 層から検証カーネルを切り離し、関数ごとに人間が `ObsEq` を書かずに済む固定スペック `define-obs-spec` を導入する。
2. **マルチ Matching Points ＆ ガード付き投機フォールバック**: 単一 Cut Point を拡張し、ループ不変条件＋投機ガード失敗時の元コード合流点（`L_reload_point <-> R_fallback`）を正式に検証する。
3. **純粋 Scheme BV/CDCL ソルバと具体反例**: 正規化で閉じないビット演算・分岐条件を決定し、具体的な反例レジスタ/メモリ値を含む `(diagnostic ...)` を生成する。
4. **ABI 構造安全・定数時間性検査 ＆ Reference VM 連携**: `:secret` 入力依存の分岐/アドレス禁止、事前差分ファジング・反例再現検証、および Pass 133+ への verified パッチ自動反映を行う。

---

### 3. 機械語・LIR レベルの機能等価性検証アーキテクチャ

既存および次期拡張（[Issue #1016](../issues/closed/1000-1499/1016-implement-embedded-proof-verifier-relational-equivalence-and-ai-superopt.md) 実装済み、`#1038`–`#1043` 拡張対象）では、単一プログラムの性質検証（`Meets(c, σ)`）に加え、**2 つのプログラム $c_L, c_R$ が機能的に等価であること** を検証する関係検証器（Relational Verifier）を統合する。

#### 3.1 単一正本（SSOT）上の 3 層等価性定義（`ObsEq` / `PartialEquiv` / `TotalEquiv`）

意味論の二重管理を防ぐため、関係検証器も [lir_semantics.scm](../../src/lir/lir_semantics.scm) の `define-lir-op` 定義から単一射影する。

1. **観測等価性 (`ObsEq`)**:
   比較対象レジスタ集合 $R_{\mathrm{outs}}$（戻り値 `%rax` / `%xmm0`、Callee-saved レジスタ）と、関数自身のスタックフレーム領域 $Z(s_0)$ を除くメモリ、制御遷移先 `pc`、終了状態 `exit`、外部システムコールイベント列 `trace` の一致のみを要求する。一時レジスタの使われ方や命令数・命令順序の違いは許容する。
   $$\mathrm{ObsEq}(s_0, s_L, s_R) \iff \mathrm{pc}_L = \mathrm{pc}_R \land \mathrm{exit}_L = \mathrm{exit}_R \land \mathrm{trace}_L = \mathrm{trace}_R \land (\forall r \in R_{\mathrm{outs}}, R_L(r) = R_R(r)) \land (\forall a \notin Z(s_0), M_L(a) = M_R(a))$$
2. **Partial Equivalence (`PartialEquiv`)**:
   事前条件 $P(s_0)$（入力値範囲・メモリ非重複性など）の下で、$c_L$ と $c_R$ の**両方が終了する場合に** $\mathrm{ObsEq}(s_0, s_L, s_R)$ が成立すること。
3. **Total Equivalence (`TotalEquiv` / `equiv-of-meets`)**:
   `PartialEquiv` だけでは「無限ループへのすり替え（非停止）」や「範囲外メモリの読み捨て」を防げない。そこで、既存の停止性・安全性証明 $\mathrm{Meets}(c, \sigma)$（`define/total` ＋ [sast.scm](../../src/core/sast.scm) / [lir_verifier.scm](../../src/lir/lir_verifier.scm)）と合成する。
   $$\mathrm{Meets}(c_L, \sigma_L) \land \mathrm{Meets}(c_R, \sigma_R) \land \mathrm{PartialEquiv}(c_L, c_R, P, O) \land (P_L \implies P_R) \implies \mathrm{TotalEquiv}(c_L, c_R, P, O)$$
   （※ 置換後の関数 $c_R$ が元の関数 $c_L$ より強い事前条件を要求しないことも `P_L => P_R` として同時検査する。）
4. **非停止プログラム向け観測イベント列前向き模倣 (`TracePrefixSimulation` / Phase V4-4)**:
   REPL・イベントループ・並行アクター（`runtime/concurrency/`）等の非停止プログラムには `decreases k` ベースの `TotalEquiv` をそのまま適用できない。CompCert4Lean の全関数トレース表現（`Nat -> Event` 相当）を取り入れ、「同一入力および無限・有限の外部イベントプレフィクス $\tau_k$ に対して $c_R$ が $c_L$ の安全性・イベント順序を保存する前向き模倣関係が存在する」ことを検証する第 2 モード（[Issue #1061](../issues/closed/1000-1499/1061-extend-equivalence-to-trace-simulation-interpreter-refinement-and-jit-deopt.md)）を併設する。

#### 3.2 LIR 記号実行・算術/キャリー正規化・条件付き書き換え補題

ループを含まない直線コードおよび条件分岐を含むコードに対しては、記号実行と正規化により等価性を自動検証する。

- **LIR 記号実行器 (`sym-step`)**:
  各レジスタ・メモリ値を mod $2^{64}$ のビットベクトル記号式として追跡し、分岐命令では両分岐の経路条件（Path Condition: $\Phi_{L,i}, \Phi_{R,j}$）を記録して、整合する全経路ペアについて $P \land \Phi_{L,i} \land \Phi_{R,j} \implies \mathrm{ObsEq}(s_0, s_{L,i}, s_{R,j})$ を検査する。
- **算術・キャリー正規化と Hash-consed DAG**:
  - 加算・定数倍を含む式を線形正規形 $c + \sum_{i=1}^{n} k_i t_i \pmod{2^{64}}$ へ変換し、共通部分式を DAG 上で共有（Hash-consing）することで構文同型比較を高速化する。
  - 多倍長演算や固定小数点演算におけるキャリー計算順序の差異を吸収するため、$\mathrm{carry}(x, y) = \lfloor (x + y) / 2^{64} \rfloor$ を記号項として正規化する。
- **条件付き書き換え補題 (`define-rewrite-lemma`)**:
  ビット演算恒等式（例：$x + y = (x \oplus y) + 2(x \& y) \pmod{2^{64}}$）や入力範囲付き最適化（例：$\forall x, y.\; x < 2^{64-k} \implies \mathrm{mulhu}(x \ll k, y) = \lfloor xy / 2^{64-k} \rfloor$）など、線形正規化のみで閉じない変換は、検証カーネル本体を改変せず補題として追加登録できるようにする。

#### 3.3 ループ等価性のための S 式証明書（Cut Point ＆ 関係不変条件）と単項事実再利用

ループを含む関数（配列走査、暗号・数値ループ、Lua VM ループ等）では、全展開せずに **Cut Point と関係不変条件 $I(s_L, s_R)$ を記述した S 式証明書** を用いて帰納的に検証する。

```scheme
(define-equiv-certificate sum_loop_sched
  :pre  ((valid-slice %rdi %rsi) (disjoint-mem %rdi %rdx))
  :obs  ((outs %rax) (exclude-frame-bytes 64))
  :cuts ((entry  .Lentry_L .Lentry_R (= %rdi_L %rdi_R) (= %rsi_L %rsi_R) (= %rax_L %rax_R) (= mem_L mem_R))
         (loop   .Lloop_L  .Lloop_R  (= %rdi_L %rdi_R) (= %rsi_L %rsi_R) (= %rax_L %rax_R) (= mem_L mem_R))
         (exit   .Ldone_L  .Ldone_R  (= %rax_L %rax_R) (= mem_L mem_R))))
```

- **Cut Point 間記号実行**: 検証器は「`Pre => I_entry`」「`I_i => I_j`（Cut Point 間の記号実行による保存）」「`I_exit => ObsEq`」の 3 点のみを検査する。
- **既存解析の単項事実（Unary Facts）再利用**: [dataflow.scm](../../src/core/dataflow.scm) やエイリアス・エスケープ解析が確定した非重複ポインタ制約（$[p, p+8) \cap [q, q+8) = \emptyset$）や型・範囲不変条件を証明書検証へ供給し、ロード／ストア順序変更の正当性証明を自動補助する。

#### 3.4 固定 ABI 観測スペック（`define-obs-spec`）・マルチ Matching Points・ガード付き投機フォールバック（`equiv-proof` v2）

関数ごとに人間や AI が個別の `ObsEq` を定義する手間とバグを防ぐため、ABI レベルの観測等価性をあらかじめ固定テンプレート **`define-obs-spec`**（`sysv-amd64-obs`, `aapcs64-obs`）として定義する。

- **固定 ABI 観測等価性 (`define-obs-spec`)**:
  - **一致必須要素**: 戻り値レジスタ（`%rax` / `%xmm0` または `x0` / `v0`）、Callee-saved レジスタの呼出し前後復元、自関数スクラッチスタック領域以外の全メモリ（`mem-eq-outside-scratch?`）、および `%c-call` / `%syscall` 外部呼び出し列・引数の一致。
  - **差異許容要素**: 命令数・一時スクラッチレジスタ（`%r10`, `%r11` 等）の最終値・自スタックフレーム内作業領域の書換え。
- **マルチ Matching Points ＆ ガード付き投機フォールバック (`equiv-proof` v2)**:
  SSA の `%block` ラベル（Entry / Loop Head / Call 前後 / Return / Fallback 合流点）間の関係不変条件を記述する。特に ICU エンコーダ最適化（ループ内の冗長なスタックリロードをレジスタ保持＋比較ガード付きフォールバックへ置換）では、ガード不成立時に元コード側の基本ブロック `L_reload_point` へ合流する点を `((L_reload_point R_fallback) (relation (equal-machine-state? L R)))` として宣言することで、フォールバック後の等価性を自明に放電する。

```scheme
;; AI エージェントがパッチと共に提出する equiv-proof v2 S 式証明書の例
(equiv-proof
  (target-fn "utf16le_encode_loop")
  (precondition (and (non-overlapping? %rdi %rsi %rdx)
                     (aligned? %rsp 16)))
  (matching-points
    ((L_entry R_entry)
     (relation (equal-machine-state? L R)))
    ((L_loop_head R_loop_head)
     (relation (and (= L.%rdi R.%rdi)
                    (= R.%r8 (load64 L.mem (+ L.%rsp 8)))
                    (mem-eq-outside-scratch? L.mem R.mem))))
    ;; ガード失敗時のフォールバック合流点（以降は元コードと同一経路で等価）
    ((L_reload_point R_fallback)
     (relation (equal-machine-state? L R))))
  (lemmas
    ((bit-trick-1 (forall (x y) (= (+ x y) (+ (bit-xor x y) (shl (bit-and x y) 1)))))))
  (obs-spec sysv-amd64-obs))
```

- **検証済みプログラム分割（Compositional Region Splitting / LARK パターン・Phase V4-3）**:
  Lua VM ディスパッチループや大型パーサなどでは単一関数全体の一括記号実行が経路爆発を起こしやすい。LARK の手法を取り入れ、`equiv-proof` v2 に `(regions ((B_entry_i B_exit_i) ...) ...)` 分割宣言を導入する（[Issue #1060](../issues/closed/1000-1499/1060-add-compositional-region-splitting-to-equiv-proof-v2.md)）。カーネルは「分割グラフの CFG 被覆網羅性」「各リージョン単体の局所等価性」「リージョン境界での非変更レジスタ・非重複メモリフレーム保存」を個別に検査・合成し、DAG 爆発を抑えつつ関数全体の `TotalEquiv` を確立する。
- **JIT Deopt 復帰検証との共通基盤化（SafeJIT パターン・Phase V4-4）**:
  上記のガード付き投機フォールバック（`(L_reload_point R_fallback)`）機構を、トレーシング JIT ランタイム（[deopt.scm](../../src/jit/runtime/deopt.scm)）のガード失敗→インタプリタ状態復元検証にも共通適用し、投機コンパイル済みネイティブトレースと参照インタプリタ間の観測等価性を保証する（[Issue #1061](../issues/closed/1000-1499/1061-extend-equivalence-to-trace-simulation-interpreter-refinement-and-jit-deopt.md)）。

#### 3.5 純粋 Scheme ビットベクトル決定手続き（`bv_solver` → `bv_search` / `lrat_checker` 分離）＆ 構造・定数時間性検査（`security_check.scm`）

1. **探索器 (`bv_search.scm`) と極小 TCB LRAT チェッカー (`lrat_checker.scm`) の二層分離（`bv_decide` パターン・Phase V4-1）**:
   - `normalize.scm` の Hash-consed DAG（mod $2^{64}$ 線形簡約および非エイリアス Read-over-Write 簡約）のみで閉じない含意命題 $\text{Pre} \land \Phi_L \land \Phi_R \implies \text{Relation}'$ に対し、任意の補題適用（`lemmas`）後にビットブラスト（段階的ビット幅拡大：8/16/32/64-bit）と純粋 Scheme 製 CDCL SAT ソルバを起動する。
   - CDCL ソルバのバグが偽の UNSAT（誤最適化受理）を引き起こすのを防ぐため、[bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) を **非信頼探索器 `bv_search.scm`**（LRAT 充足不能証明書を生成・TCB 外）と **極小 TCB `lrat_checker.scm`**（RUP/RAT 単位伝播のみを行う数百行の単純検査器・TCB 内）へ二分割する方針とする（[Issue #1058](../issues/closed/1000-1499/1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)）。計算結果を無検証の公理として信頼しない（`native_decide` 問題の回避）。
   - **反例付き構造化診断**: 充足不能でない（反例が存在する）場合、具体的ビット割り当てモデル（例：`((%rdi . 0) (%rsi . #xffffffffffffffff))`）と失敗 Cut Point を S 式 `(diagnostic ...)` で返却し、AI エージェントの次ターン自己修復へ直接供給する。
2. **ABI 構造安全・定数時間性検査器 (`security_check.scm`)**:
   - **構造安全規則**: `L_lir_core` 書き換え結果に対し、スタックポインタ（`%rsp`）より下位への不正書込禁止、未許可間接ジャンプ・Managed/GC 命令混入の構文走査拒否を実施する。
   - **定数時間性保証**: `:secret` タグ付きの入力レジスタ／引数を持つ関数（暗号・定数時間文字列比較等）では、記号実行後の全 **分岐条件式** および **メモリアドレス計算式** に秘密記号変数が一切含まれないことを検査し、タイミングサイドチャネルを静的に排除する。

#### 3.6 `L_lir_core` 型付きアセンブリ契約（メモリケイパビリティ `borrow` ＆ ランク関数 `decreases`）と `equiv_of_meets` 厳密合成

NoCompiler の Typed Assembly 手法を統合し、低水準 C99 ポインタ・FBIP 一意性解析（破壊的再利用）・プロセス独立アリーナの安全性を機械検証する。

1. **`L_lir_core` 型付き契約 (`typed_lir.scm`)**:
   - 関数入口・ループ先頭・出口に対し、レジスタ型・算術範囲制約・メモリケイパビリティ（`borrow ρ ↦ bytes[8n] ro/rw` 等）および停止性ランク関数（`decreases k`）を S 式注釈として付与する。
   - [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm) 及び [lir_verifier.scm](../../src/lir/lir_verifier.scm) と連携し、境界範囲内のアクセス証明が成立した配列・ポインタ境界チェック命令を安全に消去するとともに $\mathrm{Meets}(c, \sigma)$ を発行する。
2. **ケイパビリティ由来 Unary Facts の DAG 連携 ＆ `equiv_of_meets` 厳密合成**:
   - 型検査器・ケイパビリティ解析が証明した非重複ポインタ制約（`[p, p+8) ∩ [q, q+8) = ∅`）を、共通 Hash-consed Term DAG 及び `normalize.scm` の Read-over-Write 簡約（`load(store(M, q, x), p) = load(M, p)`）へ自動供給する。
   - `equiv_of_meets` 合成時には、`Meets(c_L, σ_L)` と `Meets(c_R, σ_R)` に加えて事前条件の非強化条件 $P_L \implies P_R$ を厳密検証し、より狭い前提を勝手に要求する不正な最適化を拒否する。
3. **分離論理フレーム規則の明文化（`modifies` / `preserves` 契約・Phase V4-5）**:
   - Lean eBPF や Basis Research（`dlmalloc` 検証）で核心となった分離論理フレーム規則を `typed_lir.scm` に統合し、契約に `(modifies <disjoint-footprint>)` / `(preserves <heap-region>)` を明示することで、関数呼び出しやヒープ書換えを跨ぐ区間でも非変更ヒープの不変性を局所推論・継承できるようにする（[Issue #1062](../issues/closed/1000-1499/1062-add-separation-logic-frame-rule-and-hardware-benchmark-significance-gate.md)）。

---

### 4. Tacit 型 5 段階 Verified AI Superoptimization パイプライン ＆ 任意 Lean 4 エクスポート

[Issue #1005](../issues/closed/1000-1499/1005-beat-gcc-o2-across-all-lua-547-workloads.md)（Lua 5.4.7 VM ループや文字列/UTF 変換等）の極限最適化に向け、以下の **5 段階自動パイプライン** で構成する。

1. **Stage 1 — ホット関数抽出 ([c_driver.scm](../../src/driver/c_driver.scm) `--profile-phases` / Benchmark)**: 実行時間の大半を占める `L_lir_core` ホット関数を特定し、元関数 $c_L$・事前条件・利用可能ターゲット命令セットを抽出する。
2. **Stage 2 — AI エージェント書き換え探索**: 未信頼の AI エージェントが投機的最適化・レジスタ保持＋フォールバック・SIMD 化などを施した候補 $c_R$ と `equiv-proof` v2（Matching Points ＆ 補助補題）を生成する。
3. **Stage 3 — Reference VM 差分事前フィルタ (`prefilter.scm` / [lir_interpreter.scm](../../src/vm/lir_interpreter.scm))**: 形式検証を起動する前に、境界値（`0`, `-1`, `INT_MAX` 等）および決定論的 PRNG ランダム入力を Reference VM 上で高速実行し、明らかな誤最適化をミリ秒で弾く。
4. **Stage 4 — 内蔵 Axiom 極小 TCB カーネル検証 (`proteus/axiom/equiv/`)**: `symexec.scm` + `normalize.scm` + `bv_solver.scm` + `security_check.scm` によりシミュレーション・フォールバック健全性・`define-obs-spec`・構造/定数時間性を検査し、失敗時は反例モデル入り `(diagnostic ...)`（[diagnostic.scm](../../src/core/diagnostic.scm)）を Stage 2 へ返却する。また、`bv_solver.scm` が生成した反例は Reference VM 上でも再現クロスチェックし、検証器自身のバグ（False Positive 反例）を検出する。
5. **Stage 5 — verified パッチ適用 (`--verify-equiv` / `--apply-verified-patch`)**: 証明通過候補にのみ偽造不能 `*proof-seal-cap*` ＋ `:equiv-verified #t` を付与し、Pass 133 以降の `L_lir_canonical` へ置換適用して **x86-64 ELF / AArch64 ELF / ポータブル C99** すべてへ展開する。
6. **Stage 5b — 実機マイクロベンチマーク有意性ゲート（Phase V4-5）**: NoCompiler（シミュレータ推定値のみ）や Tacit Research（一部候補が誤差範囲内に留まった実例）の教訓を踏まえ、Stage 4 で証明を通過したパッチであっても実機マイクロベンチマーク計測で統計的に有意な高速化が確認できない場合は最終採用を自動見送りする（[Issue #1062](../issues/closed/1000-1499/1062-add-separation-logic-frame-rule-and-hardware-benchmark-significance-gate.md)）。

- **Zero-Dependency 原則と任意 Lean 4 エクスポート**:
  通常ビルド・セルフホスティング・証明検査では外部の Lean 4 処理系を一切要求せず、純粋 Scheme 製 `(proteus axiom equiv)` が完結して検証を行う（[DSN-33-42 §7](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md#7-複雑アルゴリズムの事後チェッカーresult-checkersと非目標) の方針を遵守）。研究用途向け `--export-lean4` は引き続き保持する。

#### 4.1 バイナリ検証・ELF 差分・インタプリタ仕様リファインメント（`safe skeleton` / `verify-text` / `analyze diff`）

コンパイル済みオブジェクト（`.o`）およびネイティブ ELF レベルまで検証の環を閉じるため、以下のツールおよびリファインメント層を自前ツールチェインへ統合する。

1. **`safe skeleton` / `verify-text` 機械語突合 (`proteus/tools/verify_text.scm`)**:
   - [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm) / [144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm) で生成された `.o` / ELF（Lua 5.4.7・musl ホット関数等）から検証用関数スケルトンを抽出し、契約・等価性証明書を検証したうえで最終バイナリの `.text` バイト列と 1:1 突合する（改ざん・未検証バイト混入を拒否）。
2. **自前 ELF 逆アセンブル・CFG 復元 ＆ 意味論的差分解析 (`proteus/tools/analyze_diff.scm`)**:
   - [bootstrap.sh](../../bootstrap.sh) の Stage 2 vs Stage 3 固定点検証において単なる `cmp` 一致だけでなく、2 つの ELF / `.o` 間で関数単位の逆アセンブル・CFG 復元・命令／レジスタ差分を構造化出力し、最適化変更時の回帰箇所を即座に特定する。
3. **仕様↔コンパイル済み ELF リファインメント検証（Basis Research パターン・Phase V4-4）**:
   - 同階層の $c_L \leftrightarrow c_R$ 比較に加え、[scheme_interp.scm](../../src/workbench/scheme_interp.scm) や C99/Lua サブセットについて高水準参照意味論（BigStep 仕様 / [lir_semantics.scm](../../src/lir/lir_semantics.scm)）とコンパイル済み ELF バイナリの実行トレースとのリファインメント突合を行い、64bit 境界ラップ・バッファ切り詰め・異常終了伝播などの仕様乖離を機械的に検出する（[Issue #1061](../issues/closed/1000-1499/1061-extend-equivalence-to-trace-simulation-interpreter-refinement-and-jit-deopt.md)）。

---

### 5. 将来の個別製品切り出しを見据えた疎結合モジュール設計

**戦略的方針**: [DSN-33-45](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（SAST/DAST・ハードニング C99）および本書 `DSN-33-46`（証明検証器）は、初期段階では Proteus コンパイラ内蔵機能として高速に自己適用・成熟させるが、**将来的にそれぞれ独立した単体製品（スタンドアロン SAST/DAST ツール、独立バイナリ／IR 等価性検証器）として切り出す可能性が高い**。

そのため、実装初期からコンパイラ本体（`frontend/`, `lir/`, `backend/`）と検証器群の結合を以下の **4 つの S 式／契約インターフェースのみ** に限定し、内部状態への直接依存を禁止する。

| 境界インターフェース | 受け渡しデータ（S 式 / 標準形式） | 切り出し時の効果 |
| :--- | :--- | :--- |
| **1. 意味論インターフェース** | `define-lir-op`（[lir_semantics.scm](../../src/lir/lir_semantics.scm)）単一テーブル | 対象アーキテクチャ（x86-64 / AArch64 / RISC-V / Wasm 等）定義を差し替えるだけで独立検証器化可能 |
| **2. 入力 IR / 証明書 I/F** | `L_mir_ssa` / `L_lir_core` S 式 + `define-equiv-certificate` + Unary Facts | コンパイラ内部を通さず外部から IR ペアと証明書を投入する独立 CLI へそのまま移行可能 |
| **3. 信頼封緘 I/F** | `*proof-seal-cap*` トークン（`eq?` 検証契約） | 検証エンジンを別プロセス／独立ライブラリ化しても、署名・封緘検証境界を崩さず統合維持可能 |
| **4. 診断出力 I/F** | 構造化 `(diagnostic ...)` S 式 ＆ OASIS SARIF 2.1.0 | CI / IDE / AI エージェント連携を外部製品化後もそのまま流用可能 |

#### 5.1 TCB 極小化ディレクトリ構成（`proteus/axiom/equiv/`）

探索器・統計収集・CLI パーサを TCB から除外し、以下の独立ライブラリ構成（`(proteus axiom equiv)`）へ責務分離する。

| モジュール | TCB 要否 | 単一責務 |
| :--- | :---: | :--- |
| `proteus/axiom/equiv/kernel.scm` | **YES (極小 TCB)** | Proof Checker 最上位エントリ、`*proof-seal-cap*` 発行、`TotalEquiv` 合成 |
| `proteus/axiom/equiv/obs_spec.scm` | **YES (TCB)** | 固定 ABI 観測等価性スペック `define-obs-spec` (`sysv-amd64-obs`, `aapcs64-obs`) |
| `proteus/axiom/equiv/symexec.scm` | **YES (TCB)** | `lir_semantics.scm` 射影に基づくブロック／Cut-point 間記号実行・経路条件生成 |
| `proteus/axiom/equiv/normalize.scm` | **YES (TCB)** | Hash-consing DAG、mod $2^{64}$ 線形式展開、非エイリアス Read-over-Write 簡約 |
| `proteus/axiom/equiv/simulation.scm` | **YES (TCB)** | マルチ Matching Points 帰納検証・ガード付き投機フォールバック・リージョン分割合成 |
| `proteus/axiom/equiv/lrat_checker.scm` | **YES (極小 TCB)** | RUP/RAT 単位伝播による LRAT 充足不能証明書の独立検証（Phase V4-1 分離目標） |
| `proteus/axiom/equiv/bv_search.scm` | **NO (非信頼探索器)** | ビットブラスト・CDCL 探索・LRAT 証明書および具体反例モデル生成（現 `bv_solver.scm` から分離） |
| `proteus/axiom/equiv/security_check.scm` | **YES (TCB)** | スタック境界・Managed 命令禁止検査、`:secret` 分岐/アドレス定数時間性検証 |
| `proteus/axiom/typed_lir.scm` | **YES (TCB)** | `L_lir_core` 型付きアセンブリ契約（`borrow`, `decreases k`, 分離論理フレーム `modifies`/`preserves`）、`Meets` 検証 |
| `proteus/tools/verify_text.scm` | **YES (バイナリ突合)** | `.o`/ELF `safe skeleton` 抽出 ＆ `.text` 機械語バイト 1:1 突合 |
| `proteus/axiom/equiv/prefilter.scm` | NO (高速フィルタ) | `lir_interpreter.scm` 境界値＋PRNG 差分ファジング、反例 VM 再現クロスチェック |
| `proteus/tools/analyze_diff.scm` | NO (診断ツール) | ELF 逆アセンブル・CFG 復元・Stage 2/3 固定点および最適化回帰の構造化差分解析 |

#### 5.2 証明監査・信頼境界・モデル乖離監視プロトコル（4 段階監査）

証明チェッカー自体の不具合（Lean 4.36.0 スタンドアロンモジュールチェッカーや Nanoda のバグ事例）および形式モデルと実システムの乖離（seL4 / Raft / Basis Research 事例）を多層防御するため、[Issue #1059](../issues/closed/1000-1499/1059-implement-4-stage-proof-audit-and-vacuous-precondition-checks.md) として以下 4 段階の監査プロトコルを義務付ける。

1. **公理・補題依存監査 (`--audit-axioms`)**:
   証明が依存した `define-rewrite-lemma`・`:assume`・外部関数仮定を推移的に列挙し、未証明補題（`sorry` 相当）や無検証公理が 1 件でも残存する場合はゲート拒否する。
2. **フレッシュ環境独立再検証 (`--fresh` ＆ `--export-lean4`)**:
   プロセス内キャッシュやモジュール状態の持ち越し欠陥を遮断するため、クリーン環境からの独立再検証（`--fresh`）をサポートし、暗号ルーチン・Lua ホットパス等の最重要パッチについては `--export-lean4` 出力を介した外部 Lean 4 / 独立カーネル交差検証を可能にする。
3. **空虚な前提 (Vacuous Truth) ＆ 記法偽装 (Pollack Spoofing) 検査**:
   - `equiv-proof` v2 の `precondition` が矛盾（`False => anything`）して証明が空虚に成立していないか、`bv_search` / `lir_interpreter.scm` による **precondition 充足可能性 (SAT) 検査** を必須とする。
   - マクロ展開後・エイリアス展開後の最終定理文を完全表記（Lean の `pp.all` 相当）でダンプ出力し、構文糖衣・変数捕捉・名前衝突による意図外定理の混入をレビュー可能にする。
4. **保証範囲外（Model Boundary）の明文化 ＆ 差分オラクル継続監視**:
   | 保証対象内 (Verified Scope) | 保証対象外 (Trusted / Monitored External Boundary) |
   | :--- | :--- |
   | `L_lir_core` 間の `TotalEquiv` / `TracePrefixSimulation`・型/ケイパビリティ安全・`:secret` 定数時間性・`.text` `verify-text` 突合 | ホスト OS カーネル / システムコール実装、物理 CPU マイクロアーキテクチャ状態（投機実行物理側を除く定数時間契約外）、外部アセンブラ (`as`)・リンカ (`ld`) 自体の実装（`144a_x86_assembler.scm` 直接 ELF 出力時は TCB 縮小）、パーサ前段及び明示的未定義動作入力 |
   対象外境界での乖離は [DSN-33-45](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) の 4 重差分オラクルおよび QEMU/実機実行テストによって継続監視する。

---

### 6. 段階的導入ロードマップ

| フェーズ | 実装対象と主要コンポーネント | 状態 / 対応 Issue | 完了・品質ゲート基準 |
| :---: | :--- | :---: | :--- |
| **Phase 0** | **Lean 型契約基礎ゲート確立**：`*proof-seal-cap*`, `define/total`, `define-theorem`（0-byte 消去）, `:bounds-checked` / `:terminating` 封緘 | **完了** ([Issue #994](../issues/closed/0500-0999/994-implement-proteus-proof-dsl-totality-theorems-and-bce.md)) | Stage 0b ゲート通過、既存テスト全 PASS |
| **Phase 1–3 (v2)** | **LIR 記号実行・DAG 正規化・単一 Cut Point 証明書・`--verify-equiv` / `--export-lean4` CLI** | **完了** ([Issue #1016](../issues/closed/1000-1499/1016-implement-embedded-proof-verifier-relational-equivalence-and-ai-superopt.md)) | `test_proof_equiv_v2` 20/20 PASS、Stage 2 == Stage 3 不動点維持 |
| **Phase F1** | **TCB 極小化分離 ＆ 固定 ABI 観測等価性スペック (`define-obs-spec`)** (`kernel.scm`, `obs_spec.scm`) | **完了** ([Issue #1038](../issues/closed/1000-1499/1038-split-proof-verifier-tcb-kernel-and-add-define-obs-spec.md)) | カーネルと非信頼層の分離、SysV/AArch64 `ObsEq` 検査 PASS (`test_axiom_kernel` 42/42 PASS) |
| **Phase F2** | **マルチ Matching Points ＆ ガード付き投機フォールバック検証 (`equiv-proof` v2)** (`symexec.scm`, `normalize.scm`, `simulation.scm`) | **完了** ([Issue #1039](../issues/closed/1000-1499/1039-implement-multi-matching-points-and-guarded-fallback-simulation.md)) | ICU 型レジスタ昇格＋比較フォールバック証明受理、誤最適化拒否 (`test_axiom_simulation` 19/19 PASS) |
| **Phase F3** | **純粋 Scheme ビットベクトル決定手続き（`bv_solver.scm`）＆ 具体反例生成** | **完了** ([Issue #1040](../issues/closed/1000-1499/1040-implement-pure-scheme-bv-cdcl-solver-and-counterexample-gen.md)) | $\text{Pre}\land\Phi_L\land\Phi_R \implies \text{Rel}'$ 決定および具体反例 `(diagnostic ...)` 出力 PASS (`test_axiom_bv_solver` 21/21 PASS) |
| **Phase F4** | **ABI 構造安全 ＆ 定数時間性セキュリティ検査器 (`security_check.scm`)** | **完了** ([Issue #1041](../issues/closed/1000-1499/1041-implement-abi-safety-and-constant-time-security-checker.md)) | スタック下位書込・`:secret` 依存分岐/アドレス 100% 静的拒否 (`test_axiom_security_check` 48/48 PASS) |
| **Phase F5** | **Reference VM（`lir_interpreter.scm`）高速事前フィルタ ＆ 反例クロスチェック統合** (`prefilter.scm`) | **完了** ([Issue #1042](../issues/closed/1000-1499/1042-integrate-lir-vm-differential-prefilter-and-counterexample-crosscheck.md)) | ミリ秒級バグ棄却 ＆ F3 反例の実 VM 再現検証 PASS (`test_axiom_prefilter` 23/23 PASS) |
| **Phase F6** | **プロファイラ連動ホット関数抽出 → 検証済み LIR パッチ自動適用パイプライン** (`c_driver.scm` / Pass 133+) | **完了** ([Issue #1043](../issues/closed/1000-1499/1043-build-profiler-driven-verified-lir-patch-superopt-pipeline.md)) | `--apply-verified-patch` で `:equiv-verified #t` パッチのみ ELF/C99 反映 (`test_axiom_superopt_pipeline` 34/34 PASS) |
| **Phase N1** | **`L_lir_core` 型付きアセンブリ契約（`borrow` ケイパビリティ ＆ `decreases k`）と `Meets` 検査器** (`typed_lir.scm`) | **完了** ([Issue #1044](../issues/closed/1000-1499/1044-implement-typed-lir-capability-contracts-and-meets-verifier.md)) | C99 ポインタ／FBIP／独立アリーナの安全性・停止性証明 (`test_axiom_typed_lir` 33/33 PASS) |
| **Phase N2** | **ケイパビリティ由来非重複 Unary Facts の Term DAG / Read-over-Write 連携 ＆ `equiv_of_meets` 厳密合成** | **完了** ([Issue #1045](../issues/closed/1000-1499/1045-connect-capability-unary-facts-to-dag-symexec-and-strict-equiv-of-meets.md)) | 非重複配列アクセス簡約自動化、`P_L => P_R` 検査 PASS (`test_axiom_equiv_of_meets` 16/16 PASS) |
| **Phase N3** | **`safe skeleton` / `verify-text` バイナリ機械語突合ツール** (`proteus/tools/verify_text.scm`) | **完了** ([Issue #1046](../issues/closed/1000-1499/1046-implement-safe-skeleton-and-verify-text-binary-matching-tool.md)) | Lua/musl `.o`/ELF スケルトン抽出 ＆ `.text` バイト 1:1 突合 PASS (`test_verify_text` 23/23 PASS) |
| **Phase N4** | **自前 ELF 逆アセンブル・CFG 復元 ＆ 意味論的差分解析 (`analyze diff`)** (`proteus/tools/analyze_diff.scm`) | **完了** ([Issue #1047](../issues/closed/1000-1499/1047-implement-elf-disasm-cfg-and-semantic-analyze-diff-toolkit.md)) | Stage 2/3 固定点および最適化変更の関数単位 CFG/命令差分診断 PASS (`test_analyze_diff` 24/24 PASS) |
| **Phase V4-1** | **`bv_solver.scm` の非信頼探索器 (`bv_search.scm`) と極小 TCB LRAT チェッカー (`lrat_checker.scm`) 分離** | **完了** ([Issue #1058](../issues/closed/1000-1499/1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)) | CDCL/ビットブラストの TCB 除外 ＆ RUP/RAT LRAT 証明独立検査 PASS |
| **Phase V4-2** | **4 段階証明監査プロトコル（`--audit-axioms` / `--fresh` 再検証 / Vacuous Truth SAT / Model Boundary 明文化）** | **完了** ([Issue #1059](../issues/closed/1000-1499/1059-implement-4-stage-proof-audit-and-vacuous-precondition-checks.md)) | 未証明補題・空虚前提 0 件保証、クリーン再検証 ＆ `--export-lean4` 交差検査 PASS |
| **Phase V4-3** | **`equiv-proof` v2 検証済みプログラム分割（Compositional Region Splitting / LARK パターン）** | **完了** ([Issue #1060](../issues/closed/1000-1499/1060-add-compositional-region-splitting-to-equiv-proof-v2.md)) | 大型関数リージョン分割網羅性 ＆ 境界フレーム保存合成 PASS |
| **Phase V4-4** | **非停止トレース模倣 (`TracePrefixSimulation`)・インタプリタ仕様リファインメント ＆ JIT Deopt 統合** | **完了** ([Issue #1061](../issues/closed/1000-1499/1061-extend-equivalence-to-trace-simulation-interpreter-refinement-and-jit-deopt.md)) | アクター/REPL トレース模倣、`deopt` 復元 ＆ インタプリタ ELF リファインメント検証 PASS |
| **Phase V4-5** | **分離論理フレーム規則 (`modifies`/`preserves`) ＆ Stage 5b 実機マイクロベンチマーク有意性ゲート** | **完了** ([Issue #1062](../issues/closed/1000-1499/1062-add-separation-logic-frame-rule-and-hardware-benchmark-significance-gate.md)) | 非宣言領域書込拒否 ＆ ノイズ水準 `_alt` パッチ自動見送り PASS |
| **Phase V5 (`DSN-33-25`)** | **Axiom × AI 自律修復プロトコル統一（反例付き `--diag-format=sexpr`・終了コード規約・Cogen `--verify-oracle`・`superopt-verify`）** | **New** ([Issue #1137](../issues/closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)) | AI 自律修復閉ループ＆導出 DSL 自動差動等価性検査 E2E PASS |
| **IR-V1** | **既存 Self-SAST / Self-DAST / Axiom CI 統合・`test_self_dast` ゼロ Gauche 化・`--verify-ir=fast\|full` CLI** | **完了** ([Issue #1293](../issues/closed/1000-1499/1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)) | SAST/DAST/TV/Peephole/Axiom/軽量 EMI が CI 必須化、`test_self_dast` ゼロ Gauche、`--verify-ir=fast` 回帰＆RSS 予算 PASS |
| **IR-V2** | **MIR/LIR O(V+E) 事後チェッカー（SSA/`mem2reg`/Regalloc/Stackmap）＆ 実パス→Axiom 自動検証ブリッジ** | **完了** ([Issue #1294](../issues/closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)) | 正常系/故障注入負例 PASS、`133*`/`133d`/`143*` 書換え断片の不健全反例 0 件、`--verify-each-pass-vm` PASS |
| **IR-V3** | **HIR 盲点解消（Scheme `040`〜`120` 不変条件＆前後評価オラクル・C99 `sema` 型付き AST / Self-SAST 監査）** | **完了** ([Issue #1295](../issues/closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)) | HIR 不変条件＆SRFI 252 等価性 PBT PASS、C99 `verify-c99-typed-unit`＋Self-SAST/SARIF 2.1.0 出力 PASS |
| **IR-V4** | **Axiom Proof-Carrying 最適化（`%proof-seal` 消費）＆ 構造認識 IR 直接ミューテーション DAST** | **完了** ([Issue #1296](../issues/closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)) | 検証済み `%proof-seal` 消費＆偽造拒否 PASS、IR 直接ミューテーション＋シュリンカ自己テスト（`<= 12` 命令）PASS |
