---
ID: 1300
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 最適化基盤 Phase O4: MIR SSA 汎用ループ展開（予算制御）＆ 基本ブロック内 SLP 自動ベクトル化（SSE2/NEON） (ID: 1300)

## 1. 概要 / Summary
数値計算・配列処理・コーデック等のホットループ性能を引き上げるため、MIR SSA 層へ **汎用ループ展開** と **基本ブロック内 SLP（Superword-Level Parallelism）自動ベクトル化** を導入する（**最適化基盤 Phase O4**）。

- **MIR 汎用ループ展開（`src/lir/132c5_mir_loop_unroll.scm`）**: [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)（O1 分割後は `132c3_mir_licm.scm`）の自然ループ解析を再利用し、定数トリップカウント・小ボディの自然ループ（Scheme / C99 共通）を展開する。コード膨張および命令数に厳格な予算上限（CWE-400 防御）を設ける。
- **基本ブロック内 SLP 自動ベクトル化（`src/lir/132c7_mir_slp_vec.scm`）**: 展開後および直線基本ブロック内の同種独立スカラー演算（2×`f64` / 4×`i32` / 2×`i64`）を検出し、厳格な整列・非エイリアス保証（`#1311` PCO `pco-fn-disjoint-base-pairs` 活用）のもとで型付き LIR ベクトル命令へパックする。
- **バックエンド降格 ＆ コンフォーマンス同期**: まず既存の SSE2（128-bit XMM ABI）を活用して `src/backends/x86_64/` でネイティブ化し、Portable C / `<lir-vm>` / Scheme / Wasm32 はクリーンなスカラー展開（将来 AArch64 NEON 拡張可）とする。[lir_semantics.scm](../../src/lir/lir_semantics.scm) と [verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py) の双方向ラチェットを同期更新する。

### 現状ベースライン（2026-12-29 実測 / post-`#1311`）
- [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)（`2,533` 行）: 自然ループ / LICM / loop-unswitch-BCE ＋ `#1311` PCO `pco-fn-disjoint-base-pairs` 非エイリアス情報がすでに利用可能。
- [lir_semantics.scm](../../src/lir/lir_semantics.scm)（`2,143` 行）: 12 スロット `lir-op-spec` レジストリに `float-sse2` カテゴリを含むが、現状はスカラー SSE2 のみ（128-bit パックドベクトル命令未定義）。
- [verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py): `OPCODE_TOKEN_RE` / `extract_ssot_opcodes` / `check_backend_ratchet` により SSOT 命令と各バックエンドの双方向整合を強制。
- [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm) および [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm): XMM0–XMM15 向けスカラー SSE2 命令選択・エンコードが稼働済み。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・連携 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./closed/1000-1499/1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1298 (Phase O2: MIR 有界 e-graph・C99 ローカル SRA・選択的 1-CFA)](./closed/1000-1499/1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR Mutation DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1312 (IR Mutation DAST MIR SSA 3-way オラクル＆CI 統合)](./closed/1000-1499/1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
  - [Issue #1314 (テストビルドディレクトリ分離＆並列検証高速化)](./closed/1000-1499/1314-isolated-test-build-dirs-and-parallel-verification-speedup.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./closed/1000-1499/1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)
- 後続 Issue:
  - [Issue #1301 (Phase O5: Graph Coloring・DAG 命令スケジューリング＆宣言的 Peephole)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 既存ファイル（更新対象）
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)（O1 分割後は `132c3_mir_licm.scm` とも連携）
- [ ] [lir_semantics.scm](../../src/lir/lir_semantics.scm)
- [ ] [lir_interpreter.scm](../../src/vm/lir_interpreter.scm)（`<lir-vm>` スカラー参照実装）
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py)
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [tests/lir/](../../tests/lir/)
- [ ] [tests/backend/](../../tests/backend/)

### 新規予定モジュール（未作成）
- `src/lir/132c5_mir_loop_unroll.scm`（予算制御付き汎用ループ展開 Nanopass）
- `src/lir/132c7_mir_slp_vec.scm`（基本ブロック内 SLP 自動ベクトル化）

---

## 4. セキュリティ・正確性脅威分析 / Security & Correctness Threat Analysis (CWE)

| CWE / リスク | 脅威ベクトル | 必須対策（Fail-Closed） |
|---|---|---|
| **CWE-400**（コード膨張・コンパイル時間爆発） | ネストループの乗算的展開、巨大ボディ展開による I-cache 圧迫・RSS 爆発 | 展開係数上限（`2` / `4`、極小ボディのみ最大 `8`）、ボディ命令数上限（例: `<= 32`）、関数あたり展開追加上限（例: `<= 256`）、ネスト指数展開禁止、`#1320` `SAST-SELFHOST-008-FUEL` 準拠燃料上限 |
| **CWE-119 / CWE-125 / CWE-787**（未整列フォールト・エイリアス誤ベクトル化） | 非 16-byte 整列ポインタへの `movapd`/`movdqa` による `#GP` クラッシュ、重複・エイリアス可能性のあるメモリ load/store の並列パック | 静的 16-byte 整列証明がない限り **常に未整列命令 `movupd` / `movdqu`** を使用。メモリ依存は同一ベース定数非重複オフセットまたは `#1311` PCO `restrict`（`pco-fn-disjoint-base-pairs`）証明必須、未証明時は Fail-Closed スキップ |
| **IEEE 754 浮動小数点厳密性** | `NaN` / `-0.0` / 丸め順序がスカラーと乖離し 4-way 差動不一致を起こす | レーン独立・同種演算（`2×f64` `addpd`/`subpd`/`mulpd`/`divpd`, `4×i32`/`2×i64` `paddd`/`psubd`/`paddq`/`pxor`/`pand`/`por`）のみをパックし、非安全な FP 再結合は禁止 |
| **ABI / GC セーフポイント整合性** | XMM ベクトル仮想レジスタが `%safepoint-poll` を跨ぎスタックマップ欠落を引き起こす | 初期フェーズでは `%safepoint-poll` / 関数呼出 / `%inline-asm` を含まない直線基本ブロックのみを SLP 対象とする（Fail-Closed） |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1300-opt-o4-loop-unroll-and-slp-vec`

1. **Phase 1 — MIR 汎用ループ展開（`src/lir/132c5_mir_loop_unroll.scm`）**:
   - 自然ループ解析（`femto`）を再利用し、定数トリップカウント（極小ループの完全展開および `2×`/`4×` 部分展開＋エピローグ端数ループ）を実装する。
   - 展開後も SSA ドミネータ・φ 整合性を `#1294` `verify-ssa-dominance-and-phis` で検証する。
2. **Phase 2 — 最小 128-bit ベクトル LIR 命令定義 ＆ 参照実装同期**:
   - [lir_semantics.scm](../../src/lir/lir_semantics.scm) に最小命令群（`%vload-128`, `%vstore-128`, `%vadd-f64x2`, `%vsub-f64x2`, `%vmul-f64x2`, `%vadd-i32x4`, `%vsub-i32x4`, `%vadd-i64x2`, `%vxor-128`, `%vpack-f64x2`, `%vextract-f64x2` 等）を追加する。
   - `<lir-vm>`（[lir_interpreter.scm](../../src/vm/lir_interpreter.scm)）および Portable C バックエンドへスカラー降格実装を追加し、[verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py) ラチェットを同期更新する。
3. **Phase 3 — 基本ブロック内 SLP 自動ベクトル化（`src/lir/132c7_mir_slp_vec.scm`）**:
   - 隣接メモリストア（`base + 0`, `base + 8` / `+4`）をシードとして同種 def-use ツリーを構築する。
   - `#1311` PCO `pco-fn-disjoint-base-pairs` とオフセット非重複チェック＋コストモデル（純利益がスカラー下回る場合のみ発行）を実装する。
4. **Phase 4 — x86-64 SSE2 ネイティブ命令選択・エンコード**:
   - [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm) および [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm) へ SSE2（`movupd`/`movdqu`/`addpd`/`subpd`/`mulpd`/`paddd`/`paddq`/`pxor` 等）エンコードを追加する。
   - AArch64 / Wasm32 はクリーンなスカラーフォールバックを維持し、将来の NEON 拡張余地を確保する。
5. **Phase 5 — ベンチマーク・境界負例・差動検証**:
   - ドット積・`saxpy`/`daxpy`・配列加算/XOR コーデックカーネルの性能計測、未整列ポインタ・重複/エイリアス負例テストを追加する。
   - `make test_backend_opcode_conformance`、`make test_backend_4way_diff`、`make test_ir_mutation_dast_smoke`、`make test_emi_csmith_diff`、`make test_ir_verify_parallel` を実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] 汎用ループ展開 ＋ SLP 自動ベクトル化により対象数値/配列カーネル（`daxpy` / ベクトル加算・XOR 等）の実行速度向上が実測されること
- [ ] `make test_backend_opcode_conformance`、`make test_backend_4way_diff`、`make test_emi_csmith_diff`、`make test_ir_mutation_dast_smoke`、`make test_ir_verify_parallel` が未整列・エイリアス境界負例を含め PASS すること
- [ ] `make test_c99_large_tu_budget` および `make test_cpython_tu_budget` が PASS し、コード膨張・RSS 退行が予算内に収まること
- [ ] `make verify_module_headers`、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make test_self_sast` が PASS すること
- [ ] `make check_scheme_no_diff`（0 diff または C99 ゲート制御済みベースライン一致）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
