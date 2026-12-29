# [DSN-33-42] LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 宣言的 Self-SAST / IR DAST 設計書

- **文書番号**: `DSN-33-42` *(旧 `DSN-33-45` 内蔵 SAST/DAST 統合；Axiom 形式検証カーネル・宣言的証明 DSL・`equiv` 翻訳検証は独立正本 **[DSN-33-46](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)** へ SSOT 分離)*
- **上位文書**: [[DSN-33] Proteus 全体アーキテクチャ設計書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**:
  - [[DSN-33-11] 多言語フロントエンド設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-12] 階層型最適化パイプライン設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-13] 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-21] ステージ多相メタコンパイラ ＆ 二村射影設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-41] 継続的性能評価・ベンチマーク ＆ サイズ／RSS 回帰監視基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [[DSN-33-46] Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証（equiv / Superopt）設計書](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [[CS-01] Lua 5.4.7 ＆ musl libc セルフホスト実証](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)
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

本設計書では、外部ツールチェイン非依存（Zero-Dependency セルフホスト原則）を維持しつつ段階的に形式検証へ近づける 4 段構成のアーキテクチャを定義する。また、Lean 4 の思想を取り込んだ宣言的証明 DSL・極小 TCB カーネル・機能等価性検証・Verified AI Superoptimization の正本設計は **[DSN-33-46](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)** へ分離・正本化する。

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
| **Phase 2–3** | **C99 `frontend-attopass`・MIR クロス言語テイント・Pass 160 ハードニング ＆ 4 重差分** | **完了** ([Issue #1015](../issues/closed/1000-1499/1015-advance-embedded-sast-dast-taint-and-hardened-c99-pipeline.md)) | クロス言語テイント・ハードニング C99 出力・libFuzzer 連携 PASS |
| **IR-V1–V4** | **CI 統合・`--verify-ir=fast\|full`・MIR/LIR 事後チェッカー・HIR 不変条件・構造認識 IR ミューテーション DAST・3 重オラクル・並列検証高速化** | **完了** ([#1293](../issues/closed/1000-1499/1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md), [#1294](../issues/closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md), [#1295](../issues/closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md), [#1296](../issues/closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md), [#1312](../issues/closed/1000-1499/1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md), [#1314](../issues/closed/1000-1499/1314-isolated-test-build-dirs-and-parallel-verification-speedup.md), [#1315](../issues/closed/1000-1499/1315-c99-sema-sast-struct-array-memcpy-and-loop-bound-audit.md)) | `<lir-vm>` × x86-64 × C99 3 重オラクル・HIR/MIR/LIR 不変条件・並列ゲート PASS |
| **SAST Rule Engine** | **宣言的 S 式 SAST ルールエンジン ＆ 4 大セキュリティルールパック（C99 9 種・Polyglot/FFI/Wasm/Net 5 種・MIR テイント/定数時間 4 種・コンパイラ健全性/PEG ReDoS 3 種）** | **完了** ([#1316](../issues/closed/1000-1499/1316-declarative-sast-rule-engine-and-external-rule-packs.md), [#1317](../issues/closed/1000-1499/1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md), [#1318](../issues/closed/1000-1499/1318-polyglot-ffi-wasm-and-network-boundary-sast-rule-pack.md), [#1319](../issues/closed/1000-1499/1319-mir-lir-taint-dataflow-and-constant-time-sast-rule-pack.md), [#1320](../issues/closed/1000-1499/1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)) | ゼロ `eval`・Fuel 制限・`--sast-rules`/`--sast-only`・SARIF 2.1.0・Lua 20 TU ゼロ FP PASS |

#### 5.1 将来の個別製品切り出しを見据えた疎結合設計方針

SAST・DAST（本書 `DSN-33-42`）および Axiom 形式検証器（**[DSN-33-46](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)**）は、将来的に独立した単体製品として切り出せるよう、コンパイラ本体とのインターフェースを **共通 IR（`L_mir_ssa` / `L_lir_core`）S 式、`(diagnostic ...)` / SARIF 2.1.0 出力、および `*proof-seal-cap*` 封緘トークン契約** のみに限定する。また外部モジュール依存のサプライチェーン SAST ゲートは **[DSN-39](DSN-39-proteus_module_manager_and_supply_chain_architecture.md)**（[#1383](../issues/1383-mod-capability-permissions-and-sast-supply-chain-gate.md)）へ連携する。

---

## 11. Axiom 形式検証・宣言的証明 DSL・翻訳検証（SSOT 委譲）

Lean 4 の設計思想を取り込んだ **Axiom 形式検証カーネル（TCB 分離・`define/total`・`define/verified`・`define-semantics`・`with-reuse`・`(proteus axiom equiv)`・LRAT 検証・`typed_lir` `Meets`/`TotalEquiv`・バイナリ `.text` 突合・自律 AI Superopt）** の正本仕様は、独立設計書 **[[DSN-33-46] Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証（equiv / Superopt）設計書](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)** を参照すること。

