---
ID: 509
種別: Feature
優先度: High
ステータス: Closed (Resolved)
---

# [FEAT/ENH] MLisp JIT 実行基盤による Proteus コンパイラ (compiler.scm) のコンパイルと自己ホスティングバイナリ出力 (ID: 509)

## 1. 概要 / Summary
MLisp の内因的メタトレーシング JIT 実行基盤（shift/reset 限定継続、トレーサ、PE 最適化、LIR ブリッジ、JIT バッファ）を用いて Proteus コンパイラ（`compiler.scm`）を実行し、Proteus のコア言語処理系（`build/proteus_core.scm`）をコンパイルしてネイティブアセンブリ（`build/stage_mlisp.s`）およびスタンドアロン ELF バイナリ（`build/scheme-from-mlisp`）を出力する。
これにより、Python（ILisp）に依存していた Stage 1 のブートストラップコンパイルを MLisp の JIT 実行基盤へと置き換え可能とし、MLisp と Proteus の完全自己ホスティング循環コンパイルを実証する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書: [DSN-34: MLisp 内因的メタトレーシング JIT アーキテクチャ仕様書 §5.1 ビルド時パイプライン (Pure Scheme JIT VM)](../designs/DSN-34-mlisp_endogenous_meta_tracing_jit_architecture_specification.md)
- 関連 Issue: [Issue 508: MLisp の AOT 統合および JIT 内蔵型ワンバイナリ (scheme-jit) の生成](closed/508-integrate-mlisp-with-proteus-aot-compiler.md)
- 関連 Issue: [Issue 493: Proteus Phase 7 セルフホスティングブートストラップ連鎖と不動点検証](closed/493-implement-proteus-phase7-self-hosting-bootstrap-and-fixed-point.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [mlisp/Makefile](../../mlisp/Makefile) (`compile_proteus` ターゲット追加)
- [x] [proteus/Makefile](../../proteus/Makefile) (`stage_mlisp`, `run_mlisp_stage` ターゲット追加)
- [x] [mlisp/driver/compile_proteus_runner.scm](../../mlisp/driver/compile_proteus_runner.scm) (MLisp JIT 統合コンパイルランナー)
- [x] [build/scheme-from-mlisp](../../build/scheme-from-mlisp) (MLisp 経由で生成された Proteus ネイティブバイナリ)
- [x] [mlisp/README.md](../../mlisp/README.md) (MLisp による Proteus コンパイル手順の記載)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/509-compile-proteus-via-mlisp-jit`

1. **MLisp JIT 統合コンパイルランナーの作成**:
   - MLisp のコアモジュール（`delimcc.scm`, `tracer.scm`, `pe.scm`, `virtuals.scm`, `to_lir.scm`, `jit_buffer.scm`）と Proteus コンパイラ（`compiler.scm`）を結合するランナーを構築。
   - `build/proteus_core.scm` を入力として標準入力から読み込み、Proteus Pass 0〜7 を実行して x86-64 アセンブリを出力。
2. **Makefile ビルドターゲットの整備**:
   - `proteus/Makefile` に `stage_mlisp` ターゲットを追加し、MLisp 経由で `build/stage_mlisp.s` を生成、GCC で `proteus/runtime.c` とリンクして `build/scheme-from-mlisp` をビルド。
   - `mlisp/Makefile` に `compile_proteus` ターゲットを追加。
3. **自己ホスティングバイナリの動作検証**:
   - 生成された `build/scheme-from-mlisp` を実行し、Scheme ソースコードのコンパイルが正常に行われることを検証。
4. **品質ゲートのパスとドキュメント化**:
   - `make -C mlisp test` および既存テストが 100% PASS することを確認。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] MLisp JIT 基盤を用いて `compiler.scm` を実行し、`build/proteus_core.scm` から `build/stage_mlisp.s` が生成されること
- [x] GCC によるリンクを経て、スタンドアロン実行可能ファイル `build/scheme-from-mlisp` が正常に出力されること
- [x] 生成された `scheme-from-mlisp` バイナリがネイティブ実行され、Scheme プログラムのコンパイルを行えること
- [x] `make -C mlisp test` および全品質ゲートが 100% PASS すること

---

## 6. 検証結果 / Verification Results
1. **Proteus コアライブラリの拡張**:
   - `lib/string.scm` に Pure Scheme 実装の `substring` 手続きを追加し、LIR 変換時の未定義シンボル参照を解消。
2. **MLisp JIT 統合ランナー (`mlisp/driver/compile_proteus_runner.scm`)**:
   - MLisp の限定継続、トレーサ、PE 最適化、LIR ブリッジ、JIT バッファと Proteus コンパイラを結合。
   - `build/proteus_core.scm` から 1.7MB の完全 x86-64 アセンブリ `build/stage_mlisp.s` を出力。
3. **スタンドアロン ELF バイナリ (`build/scheme-from-mlisp`)**:
   - GCC によるリンク完了（サイズ 414KB ELF）。
   - `(+ 40 2)` のコンパイルおよび実行結果 `42` の照合に PASS。
   - 再帰関数 `(fact 5)` のコンパイルおよび実行結果 `120` の照合に PASS。
   - `scheme-from-mlisp` 自身による `proteus_core.scm` の完全自己コンパイル（1.7MB の次期ステージアセンブリ出力および実行 `(+ 100 200) = 300` 検証）に PASS。
4. **Makefile ターゲット統合**:
   - `proteus/Makefile`: `stage_mlisp`, `run_mlisp_stage` ターゲット実装完了。
   - `mlisp/Makefile`: `compile_proteus` ターゲット実装完了。
5. **テストスイート & 品質ゲート**:
   - `make -C mlisp test`: 70項目 100% PASS。
   - `make py_compile`: 100% PASS。
