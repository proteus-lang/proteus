# [DSN-33-46] Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証（equiv / Superopt）設計書

- **文書番号**: `DSN-33-46` *（`DSN-33-42` §11 より Axiom 専任 SSOT として独立再正本化）*
- **上位文書**: [[DSN-33] Proteus 全体アーキテクチャ設計書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連正本設計書**:
  - [[DSN-33-42] LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証（TV）設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [[DSN-33-45] コンパイラ内蔵 Self-SAST / IR DAST・多層差分オラクル ＆ ハードニング C99 設計書](DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)
  - [[DSN-33-12] 階層型最適化パイプライン設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-13] 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-14] 外部 ABI 輸出工場 ＆ Polyglot 双方向連携設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [[DSN-33-22] 言語ワークベンチ ＆ Direct Cogen 設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- **対象サブシステム**: `src/axiom/` (`proof_verifier.scm`, `typed_lir.scm`, `equiv/*.scm`), `lib/proteus/axiom/`, `src/core/verify/` (`verify_text.scm`, `analyze_diff.scm`, `peephole_exhaustive_verifier.scm`)
- **文書ステータス**: `APPROVED / ACTIVE (Core F1–F6, N1–N4, V4-1–V4-5, PCO Implemented; DSL / Solver / Multi-Target / Standalone Library Extensions Tracked in #1339–#1348, #1356–#1361)`

---

## 目次

- [1. 設計哲学と極小 TCB 原則](#1-設計哲学と極小-tcb-原則)
- [2. 宣言的証明 DSL 体系（`(proteus axiom)` 5 本柱）](#2-宣言的証明-dsl-体系proteus-axiom-5-本柱)
- [3. 極小 TCB カーネル・機能等価性検証（`(proteus axiom equiv)`）](#3-極小-tcb-カーネル機能等価性検証proteus-axiom-equiv)
- [4. 型付きアセンブリ契約（`Meets` / `TotalEquiv`）＆ バイナリ突合](#4-型付きアセンブリ契約meets--totalequiv-バイナリ突合)
- [5. パイプライン統合・PCO・ハイブリッド TV ＆ 自律 AI Superopt](#5-パイプライン統合pcoハイブリッド-tv-自律-ai-superopt)
- [6. 信頼境界（保証範囲 vs 非保証範囲）・4 段階監査・外部独立証明書](#6-信頼境界保証範囲-vs-非保証範囲4-段階監査外部独立証明書)
- [7. 実装到達点 ＆ 拡張ロードマップ（Issue トレーサビリティ）](#7-実装到達点-拡張ロードマップissue-トレーサビリティ)

---

## 1. 設計哲学と極小 TCB 原則

Proteus の内蔵形式検証基盤 **Axiom（`(proteus axiom)`）** の目的は、コンパイラや言語基盤全体を丸ごと形式証明することではなく、**「極小の信頼核（TCB: Trusted Computing Base）だけを切り出し、普段は自由な Scheme / C99 で開発しながら、急所（意味論・停止性・境界安全・最適化の等価性・定数時間性）にだけ数学的保証を打ち込む」** ことにある。

### 1.1 「生成・探索」と「検証（極小 TCB カーネル）」の完全分離

```mermaid
flowchart LR
    Prof["1. ホット関数 / 最適化対象抽出<br/>(Profiler / Pass Manager)"] --> Orig["元プログラム<br/>L_lir_core (cL)"]
    Orig --> Agent["2. 非信頼探索層<br/>(AI エージェント / bv_search / 最適化器)"]
    Agent -->|"候補 (cR) ＋ equiv-proof v2<br/>/ LRAT 証明書 / 補題"| Prefilter["3. Reference VM 事前フィルタ<br/>(prefilter.scm ms 級弾き)"]
    Prefilter -->|"明らかなバグ"| Agent
    Prefilter -->|"通過"| Kernel["4. 極小 TCB カーネル<br/>(kernel + obs_spec + symexec + normalize<br/>+ simulation + lrat_checker + security_check)"]
    Kernel -->|"失敗: (diagnostic ...)<br/>反例・失敗 Cut-point・修復ヒント"| Agent
    Kernel -->|":equiv-verified / %proof-seal<br/>(*proof-seal-cap* 封緘)"| Backend["5. PCO 最適化 / パッチ適用<br/>＆ バイナリ突合 (verify_text)"]
```

- **非信頼探索層（TCB 外）**: AI エージェント・ローカルスーパーオプティマイザ・CDCL SAT 探索器（[bv_search.scm](../../src/axiom/equiv/bv_search.scm)）・Reference VM 差分事前フィルタ（[prefilter.scm](../../src/axiom/equiv/prefilter.scm)）・外部 SMT-LIB2 連携。探索器のバグが偽の証明受理へ繋がらない構造を徹底する。
- **極小 TCB カーネル（TCB 内）**: 偽造不能能力トークン `*proof-seal-cap*` を独占所有する [kernel.scm](../../src/axiom/equiv/kernel.scm)、[obs_spec.scm](../../src/axiom/equiv/obs_spec.scm)、[symexec.scm](../../src/axiom/equiv/symexec.scm)、[normalize.scm](../../src/axiom/equiv/normalize.scm)、[simulation.scm](../../src/axiom/equiv/simulation.scm)、[lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm)、[security_check.scm](../../src/axiom/equiv/security_check.scm)、[typed_lir.scm](../../src/axiom/typed_lir.scm) のみで構成し、`make verify_kernel_boundary` により CLI / ファイル I/O / 探索器 / `eval` 依存混入を 0 件に強制する。

### 1.2 隣接正本との SSOT 責務境界

| 正本番号 | 単一責務（SSOT） |
| :---: | :--- |
| **[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** | `define-lir-op` 実行可能意味論、参照 VM (`<lir-vm>`)、UB モデル（`%poison`/`%ub`）、パス単位翻訳検証（TV）、Peephole 網羅検証、O(V+E) 事後チェッカー |
| **[DSN-33-45](DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)** | 宣言的 S 式 Self-SAST ルールエンジン＆4 大セキュリティパック、PEG ファザー、構造認識 IR ミューテーション DAST、多層差分オラクル、Pass 160 ハードニング C99 |
| **`DSN-33-46`（本書）** | **Axiom 宣言的証明 DSL（`define/total`, `define/verified`, `define-semantics`, `define-theorem`, `with-reuse`）、極小 TCB 機能等価性検証（`(proteus axiom equiv)` / LRAT）、型付き LIR 契約（`Meets` / `TotalEquiv`）、PCO 封印・バイナリ `.text` 突合・AI Superopt** |
| **[DSN-33-14](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)** | 輸出成果物（`.so` / Wasm / Safe Rust）への検証証明書マニフェスト（`.proteus-attestation.json`）同梱 |

---

## 2. 宣言的証明 DSL 体系（`(proteus axiom)` 5 本柱）

ユーザーおよび AI エージェントが証明カーネル内部を知らずに宣言的マクロだけで検証機能を使えるよう、`(proteus axiom)`（[proof.sld](../../lib/proteus/axiom/proof.sld), [proof_verifier.scm](../../src/axiom/proof_verifier.scm)）を以下の 5 サブ領域で整備する。

| サブ領域 | 提供 DSL | 役割・PCO 効果 | 実装状況 / 関連 Issue |
| :--- | :--- | :--- | :--- |
| **totality** | `(define/total ...)` | 構造的減少・`:measure` 測度減少を静的検証し、`:terminating #t` 封印により Fuel 注入および CTFE / Cogen 展開制限を安全バイパス | 実装済み（[#994](../issues/closed/0500-0999/994-implement-proteus-proof-dsl-totality-theorems-and-bce.md), [#1311](../issues/closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)）、標準ライブラリ実適用（[#1342](../issues/closed/1000-1499/1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)） |
| **refine** | `(define/verified ...)` | 引数・戻り値に篩型を付与し、内蔵ソルバで静的証明できた箇所のみ `:bounds-checked #t` 封印→BCE 消去、未証明部は自動的に実行時契約チェックへ残すハイブリッド検証 | 実装済み（[#1339](../issues/closed/1000-1499/1339-axiom-define-verified-refinement-types-and-hybrid-bce.md)） |
| **semantics** | `(define-semantics ...)` | `define-language` の横に操作意味論を宣言し、参照オラクル・記号実行遷移・VC 生成器を単一正本（SSOT）から自動導出 | 実装済み（[#1340](../issues/closed/1000-1499/1340-axiom-define-semantics-declarative-dsl-and-oracle-vc-gen.md)） |
| **tactic** | `(define-theorem ...)` | `unfold`, `simp-arithmetic`, `omega-diff`, `induct-list` 等に加え `induct-nat` / `cases` / `bv-decide` / `omega-lia` を組み合わせビルド時証明＆0 バイト消去 | 実装済み（[tactics.scm](../../lib/proteus/axiom/tactics.scm), [#1342](../issues/closed/1000-1499/1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)） |
| **perceus** | `(with-reuse ...)` | Phase O3 静的一意性解析（[120c_uniqueness_region.scm](../../src/frontends/scheme/120c_uniqueness_region.scm)）および [122_fbip_reuse.scm](../../src/frontends/scheme/122_fbip_reuse.scm) と直結し、ゼロ割付インプレース更新（FBIP）を明示検証・`:meets-verified` 契約化 | 実装済み（[#1341](../issues/closed/1000-1499/1341-axiom-user-with-reuse-fbip-dsl-and-perceus-contract-bridge.md)） |

---

## 3. 極小 TCB カーネル・機能等価性検証（`(proteus axiom equiv)`）

### 3.1 3 層等価性定義（`ObsEq` / `PartialEquiv` / `TotalEquiv`）と非停止トレース模倣

意味論の二重管理を防ぐため、関係検証器は [lir_semantics.scm](../../src/lir/lir_semantics.scm) の `define-lir-op` 単一正本から射影する。

1. **観測等価性 (`ObsEq` / `define-obs-spec`)**:
   戻り値レジスタ集合 $R_{\mathrm{outs}}$・Callee-saved レジスタ・自関数スクラッチフレーム $Z(s_0)$ 以外の全メモリ・制御遷移・外部呼び出しトレースの一致を要求する。
   $$\mathrm{ObsEq}(s_0, s_L, s_R) \iff \mathrm{pc}_L = \mathrm{pc}_R \land \mathrm{exit}_L = \mathrm{exit}_R \land \mathrm{trace}_L = \mathrm{trace}_R \land (\forall r \in R_{\mathrm{outs}}, R_L(r) = R_R(r)) \land (\forall a \notin Z(s_0), M_L(a) = M_R(a))$$
   組み込み ABI テンプレートとして `sysv-amd64-obs` / `aapcs64-obs` に加え、`wasm32-obs` / `win64-amd64-obs` / `darwin-arm64-obs` を実装済み（[#1344](../issues/closed/1000-1499/1344-axiom-obs-spec-wasm32-and-cross-os-abi-templates.md)）。
2. **Partial Equivalence (`PartialEquiv`)** ＆ **Total Equivalence (`TotalEquiv` / `equiv_of_meets`)**:
   $$\mathrm{Meets}(c_L, \sigma_L) \land \mathrm{Meets}(c_R, \sigma_R) \land \mathrm{PartialEquiv}(c_L, c_R, P, O) \land (P_L \implies P_R) \implies \mathrm{TotalEquiv}(c_L, c_R, P, O)$$
   事前条件を不当に強める最適化（$P_L \not\implies P_R$）を厳密拒否する。
3. **非停止プログラム向け観測トレース模倣 (`TracePrefixSimulation`)**:
   REPL・イベントループ・並行アクター・JIT Deopt 復元（[deopt.scm](../../src/jit/runtime/deopt.scm)）向けに、イベント列プレフィクスの前向き模倣を検証する（[#1061](../issues/closed/1000-1499/1061-extend-equivalence-to-trace-simulation-interpreter-refinement-and-jit-deopt.md)）。

### 3.2 記号実行・`O(1)` Hash-Consed DAG・事前条件付き書き換え補題

- **マルチ Matching Points・ガード付きフォールバック・リージョン分割（`equiv-proof` v2）**:
  Entry / Loop Head / Call / Return / 投機ガード失敗合流点（`(L_reload_point R_fallback)`）および大型関数向けの Compositional Region Splitting（[#1039](../issues/closed/1000-1499/1039-implement-multi-matching-points-and-guarded-fallback-simulation.md), [#1060](../issues/closed/1000-1499/1060-add-compositional-region-splitting-to-equiv-proof-v2.md)）を [simulation.scm](../../src/axiom/equiv/simulation.scm) で検証する。
- **真の `O(1)` 整数 ID Hash-Consing E-DAG ＆ キャリー正規化**:
  [normalize.scm](../../src/axiom/equiv/normalize.scm) の文字列化＋線形 `assoc` インターンをバケットハッシュ＋整数ノード ID 比較へ刷新し、mod $2^{64}$ 分配則・シフト統一・多倍長キャリー伝播正規化を高速化する（[#1357](../issues/1357-axiom-equiv-o1-hash-consing-dag-and-carry-normalizer.md)）。
- **事前条件付き書き換え補題 (`define-rewrite-lemma`) と自動健全性ゲート**:
  `(define-rewrite-lemma name (forall (x ...) #:when pre (= lhs rhs)))` を登録時に [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) ＋ [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm) で自動証明し、誤補題や空虚前提を `AXIOM-LEMMA-UNSOUND` で拒否する（[#1358](../issues/1358-axiom-equiv-guarded-rewrite-lemma-dsl-and-soundness-gate.md)）。

### 3.3 純粋 Scheme BV ソルバ（`bv_search` / `lrat_checker` 分離）・演算拡張・汎用 R7RS ライブラリ化

- **探索器と LRAT 検証器の分離（ゼロ外部ソルバ原則）**:
  ビットブラスト・CDCL 探索（[bv_search.scm](../../src/axiom/equiv/bv_search.scm)）の UNSAT 主張は、必ず極小 TCB の [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm)（RUP/RAT 単位伝播）を通過した証明のみ受理する（[#1058](../issues/closed/1000-1499/1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)）。SAT 反例は [prefilter.scm](../../src/axiom/equiv/prefilter.scm) で Reference VM 上で再現クロスチェックし、検証器バグ（`AXIOM-INTERNAL-SPURIOUS-CEX`）を防ぐ。
- **演算カバレッジ拡張 ＆ インクリメンタル LRAT キャッシュ**:
  除算・剰余（`sdiv`/`udiv`/`srem`/`urem`）・異幅 `sext`/`zext`/`trunc`・Phase O4 の 128-bit SIMD レーン分解・IEEE-754 ビット等価性へ拡張し、正規化 VC ハッシュをキーとする LRAT キャッシュで再検証をミリ秒化する（[#1343](../issues/closed/1000-1499/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)）。
- **ABI 安全・定数時間性検査（[security_check.scm](../../src/axiom/equiv/security_check.scm)）**:
  スタック下位書込・未許可間接ジャンプ・Managed 命令混入を拒否し、`:secret` タグ入力が分岐条件・メモリアドレスへ漏洩しないこと（`AXIOM-SEC-003` / CWE-208）を静的保証する。
- **汎用スタンドアロン R7RS ライブラリ化**:
  `lib/proteus/axiom/equiv.sld` として `(proteus axiom equiv)`（`verify-lir-equiv`, `optimize-with-oracle`）を公開し、コンパイラ外部の REPL・ワークベンチ・AI ハーネスからも直接インポート可能にする（[#1356](../issues/1356-proteus-axiom-equiv-standalone-r7rs-library-api.md)）。

---

## 4. 型付きアセンブリ契約（`Meets` / `TotalEquiv`）＆ バイナリ突合

- **`L_lir_core` 型付き契約（[typed_lir.scm](../../src/axiom/typed_lir.scm)）**:
  `define-lir-contract` による `:reg-types`, `:borrow` (`ro`/`rw`), `:modifies` / `:preserves`（分離論理フレーム規則）, `:decreases` ランク減少を検証し、非重複 Unary Facts を `normalize.scm` の Read-over-Write 簡約へ自動供給する（[#1044](../issues/closed/1000-1499/1044-implement-typed-lir-capability-contracts-and-meets-verifier.md), [#1045](../issues/closed/1000-1499/1045-connect-capability-unary-facts-to-dag-symexec-and-strict-equiv-of-meets.md), [#1062](../issues/closed/1000-1499/1062-add-separation-logic-frame-rule-and-hardware-benchmark-significance-gate.md)）。
- **依存長スライス ＆ 並行 `Meets` 拡張**:
  定数長 `bytes[N]` のみだった `:borrow` 契約をレジスタ依存長 `bytes[len_reg]` へ拡張し、さらに C11 `_Atomic` 順序・Synapse チャネル所有権移動のデータ競合フリー `Meets`（`AXIOM-MEETS-004`）を追加する（[#1345](../issues/1345-axiom-typed-lir-dynamic-slice-bounds-and-concurrent-atomic-meets.md)）。
- **バイナリ機械語突合 ＆ 意味論的 CFG 差分（[verify_text.scm](../../src/core/verify/verify_text.scm), [analyze_diff.scm](../../src/core/verify/analyze_diff.scm)）**:
  ELF64 `.text` の 1:1 バイト突合（`--verify-text`）および逆アセンブル CFG 差分（`--analyze-diff`）を、x86-64 に加え **AArch64 (`EM_AARCH64=183`)・Wasm32 Code セクション** へ拡張済み（[#1344](../issues/closed/1000-1499/1344-axiom-obs-spec-wasm32-and-cross-os-abi-templates.md)）。

---

## 5. パイプライン統合・PCO・ハイブリッド TV ＆ 自律 AI Superopt

1. **Proof-Carrying Optimization（PCO）全面接続**:
   `*proof-seal-cap*` 認証済み `%proof-seal`（`:bounds-checked`, `:terminating`, `non-overlapping?`, `:meets-verified`）を Scheme BCE・C99 `restrict`・Fuel 免除（[#1311](../issues/closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md) 完了）から、さらに **Phase O4 SLP ベクトル化（エイリアスガード省略）・Phase O5 宣言的 Peephole 全規則の CI LRAT 網羅検証** へ接続する（[#1346](../issues/1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)）。
2. **パス別オンラインハイブリッド翻訳検証（`--tv-pass=128,132c,133`）**:
   [pass_manager.scm](../../src/core/pass_manager.scm) に「Stage 1: Reference VM Prefilter → Stage 2: 記号 DAG + BV/LRAT 証明」の 2 段階オンライン翻訳検証モードを組み込む（[#1359](../issues/1359-axiom-equiv-per-pass-hybrid-translation-validation-mode.md)）。
3. **自律 AI スーパーオプティマイザ CLI（`proteus --superopt`）＆ 統計ベンチゲート**:
   既存の静的パッチ検証（`--superopt-verify` / [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)）をライブ反復オーケストレータ（`optimize-with-oracle` / `proteus --superopt`）へ拡張し、誤候補の VM 再現済み反例 `(diagnostic ...)` を提案器へ返して最大 `K` 回自動修復＋統計有意性ベンチゲート通過後にのみ `:equiv-verified` 適用する（[#1361](../issues/1361-axiom-equiv-autonomous-superopt-cli-and-oracle-repair-loop.md)）。

---

## 6. 信頼境界（保証範囲 vs 非保証範囲）・4 段階監査・外部独立証明書

### 6.1 信頼境界（Verified Scope vs Non-Verified Boundary）

| 保証対象内（Axiom 数学的検証範囲） | 保証対象外（信頼前提・差分オラクル監視対象） |
| :--- | :--- |
| `define/total` 停止性、`define/verified` 静的証明済み境界安全、`L_lir_core` 間の `TotalEquiv` / `TracePrefixSimulation`、`:borrow` / `Meets`、`:secret` 定数時間性、LRAT UNSAT 独立検査、`.text` `verify-text` 1:1 突合 | 無限ループの意図挙動、ホスト OS カーネル・外部ツールチェイン（`as`/`ld`/`wat2wasm` 等）、物理 CPU のマイクロアーキテクチャ投機漏洩、ユーザーソース仕様自体の意図の正しさ |

### 6.2 段階的検証プロファイル（`--axiom-level=0..3`）・4 段階監査・外部証明書輸出

- **段階導入 CLI ＆ AI 自己修復統一プロトコル**（[#1348](../issues/1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)）:
  `--axiom-level=0`（無効）→ `1`（`define/total`）→ `2`（`define/verified` + BCE + Self-SAST）→ `3`（`equiv-proof` / `Meets` / `security_check` / `verify_text` フル監査）を統一提供し、全 `PROOF-*`/`AXIOM-*` 失敗を機械可読 S 式 `(diagnostic ...)` で出力する。
- **4 段階証明監査**（[audit.scm](../../src/axiom/equiv/audit.scm) / [#1059](../issues/closed/1000-1499/1059-implement-4-stage-proof-audit-and-vacuous-precondition-checks.md)）:
  ① 公理・未証明補題依存監査 (`--audit-axioms`)、② クリーン環境再検証 (`--fresh`)、③ 空虚前提（Vacuous Truth）SAT 検査 ＆ 完全表記ダンプ、④ Model Boundary 差分オラクル継続監視。
- **外部独立監査向け証明書輸出 ＆ TCB ラチェット**（[#1347](../issues/1347-axiom-lean4-and-lrat-independent-certificate-export-audit.md), [#1360](../issues/1360-axiom-equiv-optional-smtlib2-exporter-and-crosscheck.md)）:
  通常ビルドのゼロ外部依存を維持したまま、非 TCB エクスポータから標準 DIMACS+LRAT（`--emit-lrat-cert`）・オプション Lean 4 定理スケルトン（`--emit-lean4-stub`）・オプション SMT-LIB2 `QF_ABV`（`--emit-smt2`、Z3/Bitwuzla 交差検証用）を出力し、TCB 総行数・禁止依存ラチェットを CI へ常設化する。

---

## 7. 実装到達点 ＆ 拡張ロードマップ（Issue トレーサビリティ）

| フェーズ | 内容 | 状態 / Issue |
| :---: | :--- | :--- |
| **Phase 0 / v2** | `*proof-seal-cap*`, `define/total`, `define-theorem`, v2 関係等価性基礎 | **完了** ([#994](../issues/closed/0500-0999/994-implement-proteus-proof-dsl-totality-theorems-and-bce.md), [#1016](../issues/closed/1000-1499/1016-implement-embedded-proof-verifier-relational-equivalence-and-ai-superopt.md)) |
| **Phase F1–F6** | TCB 分離・`obs_spec`・`equiv-proof` v2・BV ソルバ・定数時間・VM Prefilter・Superopt 基盤 | **完了** (`#1038`–`#1043`) |
| **Phase N1–N4** | `typed_lir`・`equiv_of_meets`・`verify_text`・`analyze_diff` | **完了** (`#1044`–`#1047`) |
| **Phase V4-1–V5 / PCO** | LRAT 分離・4 段監査・リージョン分割・トレース模倣・分離論理フレーム・AI 修復プロトコル・PCO 自動封印 E2E | **完了** (`#1058`–`#1062`, [#1137](../issues/closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md), [#1296](../issues/closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md), [#1311](../issues/closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)) |
| **Phase A1（宣言的 DSL 完結）** | `define/verified` 篩型ハイブリッド BCE・`define-semantics` SSOT・`with-reuse` FBIP DSL・タクティク拡充＆標準ライブラリ適用 | **完了** ([#1339](../issues/closed/1000-1499/1339-axiom-define-verified-refinement-types-and-hybrid-bce.md), [#1340](../issues/closed/1000-1499/1340-axiom-define-semantics-declarative-dsl-and-oracle-vc-gen.md), [#1341](../issues/closed/1000-1499/1341-axiom-user-with-reuse-fbip-dsl-and-perceus-contract-bridge.md), [#1342](../issues/closed/1000-1499/1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)) |
| **Phase A2（ソルバ・契約・多環境）** | `bv_solver` 除算/SIMD/LRAT キャッシュ・`obs_spec`/`verify_text` マルチターゲット・`typed_lir` 動的长/並行 `Meets`・`O(1)` DAG 正規化・条件付き補題ゲート | **Open** ([#1343](../issues/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md), [#1344](../issues/closed/1000-1499/1344-axiom-obs-spec-wasm32-and-cross-os-abi-templates.md), [#1345](../issues/1345-axiom-typed-lir-dynamic-slice-bounds-and-concurrent-atomic-meets.md), [#1357](../issues/1357-axiom-equiv-o1-hash-consing-dag-and-carry-normalizer.md), [#1358](../issues/1358-axiom-equiv-guarded-rewrite-lemma-dsl-and-soundness-gate.md)) |
| **Phase A1（宣言的 DSL 完結）** | `define/verified` 篩型ハイブリッド BCE・`define-semantics` SSOT・`with-reuse` FBIP DSL・タクティク拡充＆標準ライブラリ適用 | **Open** ([#1339](../issues/closed/1000-1499/1339-axiom-define-verified-refinement-types-and-hybrid-bce.md), [#1340](../issues/closed/1000-1499/1340-axiom-define-semantics-declarative-dsl-and-oracle-vc-gen.md), [#1341](../issues/closed/1000-1499/1341-axiom-user-with-reuse-fbip-dsl-and-perceus-contract-bridge.md), [#1342](../issues/1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)) |
| **Phase A2（ソルバ・契約・多環境）** | `bv_solver` 除算/SIMD/LRAT キャッシュ・`obs_spec`/`verify_text` マルチターゲット・`typed_lir` 動的长/並行 `Meets`・`O(1)` DAG 正規化・条件付き補題ゲート | **Open** ([#1343](../issues/closed/1000-1499/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md), [#1344](../issues/closed/1000-1499/1344-axiom-obs-spec-wasm32-and-cross-os-abi-templates.md), [#1345](../issues/1345-axiom-typed-lir-dynamic-slice-bounds-and-concurrent-atomic-meets.md), [#1357](../issues/1357-axiom-equiv-o1-hash-consing-dag-and-carry-normalizer.md), [#1358](../issues/1358-axiom-equiv-guarded-rewrite-lemma-dsl-and-soundness-gate.md)) |
| **Phase A3（ライブラリ化・TV・自律 Superopt・監査）** | `(proteus axiom equiv)` R7RS ライブラリ・O4/O5 PCO 接続・`--tv-pass` ハイブリッド TV・`proteus --superopt` 自律修復・LRAT/Lean4/SMT-LIB2 輸出＆TCB ラチェット・`--axiom-level=0..3` | **Open** ([#1346](../issues/1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md), [#1347](../issues/1347-axiom-lean4-and-lrat-independent-certificate-export-audit.md), [#1348](../issues/1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md), [#1356](../issues/1356-proteus-axiom-equiv-standalone-r7rs-library-api.md), [#1359](../issues/1359-axiom-equiv-per-pass-hybrid-translation-validation-mode.md), [#1360](../issues/1360-axiom-equiv-optional-smtlib2-exporter-and-crosscheck.md), [#1361](../issues/1361-axiom-equiv-autonomous-superopt-cli-and-oracle-repair-loop.md)) |
