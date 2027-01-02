---
ID: 1471
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] `bin/proteus-boot` 最適化 Phase 3: プロローグ固定フレーム化・`fuse-rules` アウトライン化・`.text.cold` 分離 (ID: 1471)

## 1. 概要 / Summary
`bin/proteus-boot` のバイナリサイズ削減および実行・コンパイル速度改善の **Phase 3（構造最適化・冷温分離 / 推定 -1.5〜2.5 MB、任意シード分離併用でさらに削減）** を行う。

1. **関数プロローグ固定フレーム化による呼出毎 `sub/add rsp` 廃止（推定 -1.0〜1.2 MB）**:
   - 現状 126,020 対（約 1.13 MB、25.2 万命令）の呼出毎 `sub rsp, frame_shift; call ...; add rsp, frame_shift` を、関数プロローグ／エピローグ（および末尾呼出）での一括フレーム確保・解放へ移行する。GC スタックマップおよび例外ハンドラの `rsp` 相対オフセット整合を保証する。
2. **Nanopass `fuse-rules` / Peephole 巨大関数のアウトライン化（推定 -0.5〜1.0 MB）**:
   - [030_desugar.scm](../../src/frontends/scheme/030_desugar.scm)（77 行 → `.L_lambda_787` 429 KB、モジュール全体で 7.51 倍膨張）や [143a_x86_peephole_rules.scm](../../src/backends/x86_64/143a_x86_peephole_rules.scm)（`.L_lambda_1720` 301 KB）等の異常膨張を抑え、ルール本体を直接呼出可能なトップレベル小関数へ分離して L1i キャッシュ効率とコンパイル時間を改善する。
3. **算術スローパスの Fixnum 推論強化 ＆ `.text.cold` 分離（推定 -0.3〜0.5 MB）**:
   - 114,549 命令（約 527 KB）ある `.bin_imm_slow_*` / `.cmp_imm_slow_*` 等のスローパスについて、Pass 080/090 のループ帰納変数 Fixnum 推論で削減しつつ、残存スローパスを `.text.cold` セクションへ分離してホットパスの I-cache 密度を向上させる。
4. **（任意構成検討）パッケージング最適化**:
   - `build/stdlib_bundle.scm`（401 KB 生文字列）の軽量圧縮（-200〜250 KB）、または `proteus-boot` 最小セルフホストシードとフルツールチェーン（`backend_multi_tools` / `compiler_base_proof` / `aarch64` / `wasm` / `lir_c99_opt`）分離の要否を `polish-issue` で決定する。

前提／関連フェーズ: [ID 1469 (Phase 1, Closed)](closed/1000-1499/1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md)、[ID 1470 (Phase 2, Closed)](closed/1000-1499/1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md)。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [mk/bootstrap.mk](../../mk/bootstrap.mk)
  - [mk/sources.mk](../../mk/sources.mk)
  - 関連 Issue: [1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md](closed/1000-1499/1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md), [1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md](closed/1000-1499/1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [134_lir_frame_finalize.scm](../../src/lir/134_lir_frame_finalize.scm)（固定フレームサイズ算出・プロローグ/エピローグ統合）
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm) / [141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm)（呼出毎 `sub/add rsp` 廃止・GC スタックマップ整合）
- [ ] [128b_hot_cold_split.scm](../../src/lir/128b_hot_cold_split.scm) / [140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm) / [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（`.text.cold` セクション配置）
- [ ] [nanopass.scm](../../src/core/nanopass.scm) / [030_desugar.scm](../../src/frontends/scheme/030_desugar.scm) / [143a_x86_peephole_rules.scm](../../src/backends/x86_64/143a_x86_peephole_rules.scm)（`fuse-rules` 展開アウトライン化）
- [ ] [080a_absint_types.scm](../../src/frontends/scheme/080a_absint_types.scm) / [090a_rtyper_unbox.scm](../../src/frontends/scheme/090a_rtyper_unbox.scm)（ループ帰納変数 Fixnum 推論強化）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細設計・GC/例外整合・任意構成方針を確定します。 -->
Target Branch: `feat/1471-proteus-boot-phase3-fixed-frame-and-cold-split`

1. TBD（`polish-issue` にて策定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的な数値目標と品質ゲートを確定します。 -->
- [ ] TBD（`polish-issue` にて策定）
