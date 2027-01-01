---
ID: 1436
種別: Bug
優先度: High
ステータス: Closed
完了日: 2027-01-01
---

# [BUG/SEC] CNG `--cng-whole-module` / `--ucng-cache` の `-l` プリロード統合 ＆ VM / CNG / `--load-ubc` 組み込み環境パリティ修正 (ID: 1436)

## 1. 概要 / Summary
個別 AOT 検証・生成ツール群（14 本）および一般スクリプトを `bin/proteus`（`--mode=cng --cng-whole-module --ucng-cache`）および `bin/proteus-vm` へ統合する際の以下 3 件の不具合・環境パリティ欠落をすべて修正し、フル 3-stage セルフホスティング固定点一致（`stage2 == stage3`）と回帰テスト（19/19 PASS）で検証した。

1. **`-l <file>` プリロード指定時の `--ucng-cache` バイパス解消**（`miss` 68 ms → `hit` 20 ms、順序変更・内容編集で確実に無効化）
2. **`cond-expand` 内 `(import (srfi 170))` による `current-directory` 解決の `--mode=cng` / `--load-ubc`（VM・CNG 双方）統一**
3. **`bin/proteus-vm` の UTF-8 `substring` / `string-copy` コードポイント単位化による `MD-LINK-001` 偽陽性の完全解消**（全リポジトリ 125 ファイル 0 エラー）

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)
- [x] [src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm)
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)
- [x] [lib/core/string.scm](../../../../lib/core/string.scm)
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [tests/compiler/test_cng_preload_env_parity.sh](../../../../tests/compiler/test_cng_preload_env_parity.sh)（新規回帰テスト）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **Bug 1**: [src/driver/jit.scm](../../../../src/driver/jit.scm)（2218 行目）の `(null? (cli-opts-actions parsed))` ガードが `-l <file>` を含む実行を `.ucng` キャッシュから除外しており、[src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm) の `ucng-compute-source-key-sha256-file-with-tier` は単一ファイルのみを受け取っていた。
2. **Bug 2**: `current-directory` は `(srfi 170)` で提供されるが、[`%ubc-compile-entries`](../../../../src/vm/bytecode_compiler.scm) および [`cng-flatten-begins`](../../../../src/driver/jit.scm) がトップレベル `(cond-expand ...)` を展開していなかったため、`(import (srfi 170))` が `.ubc` 再生時・`--mode=cng` 同期時に実行されなかった。
3. **Bug 3**: [lib/core/eval.scm](../../../../lib/core/eval.scm) および `src/vm/bytecode_vm.scm` で `string-length` / `string-ref` / `string-set!` が `%utf8-string-*`（コードポイント単位）に束縛されていた一方、`substring` / `string-copy`（2/3 引数）がバイト単位のままだった。

---

## 4. 実装内容 / Implementation Summary
Target Branch: `fix/1436-cng-preload-ucng-cache-and-env-parity`

- **Batch A**: [src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm) に `ucng-compute-source-key-sha256-files-with-tier`（各ファイルの 32 バイト SHA-256 を順序付き連結して再ハッシュ; 1 バイト変更・順序入替で確実に無効化）を追加。[src/driver/jit.scm](../../../../src/driver/jit.scm) に `%cng-all-load-actions?` / `%cng-load-action-paths` を追加し、`-l` のみを含む実行で `.ucng` キャッシュを有効化。
- **Batch B**: [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) の `%ubc-compile-entries` および [src/driver/jit.scm](../../../../src/driver/jit.scm) の `cng-flatten-begins` でトップレベル `cond-expand` を展開・フラット化。
- **Batch C**: [lib/core/string.scm](../../../../lib/core/string.scm) に `%utf8-substring`（ASCII 高速経路・範囲検証・コードポイント単位変換）を追加し、[lib/core/eval.scm](../../../../lib/core/eval.scm) の `substring` および `%eval-string-copy`（2/3 引数）へ配線。
- **Batch D**: 新規 [tests/compiler/test_cng_preload_env_parity.sh](../../../../tests/compiler/test_cng_preload_env_parity.sh)（19/19 PASS）と `test_cng_preload_env_parity` ターゲットを追加。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `./bin/proteus --mode=cng --cng-whole-module --ucng-cache <dir> -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm` が 0 エラーで完走し、`.ucng` スラブ（102 KiB）生成・再利用（68 ms → 20 ms）・順序変更／内容変更時の無効化を確認。
- [x] `--mode=cng`（非 whole-module）および `--load-ubc`（`bin/proteus-vm` / `bin/proteus`）で `cond-expand` 内 `(import (srfi 170))` の `current-directory` が正常に解決された。
- [x] `./bin/proteus-vm -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm --paths docs/AI_AGENT_GUIDE.md` および全リポジトリ `--check`（125 ファイル）が 0 エラーで完走。
- [x] マルチバイト UTF-8 の `substring` / `string-copy` がコードポイント単位で動作し、範囲外アクセスが fail-closed 拒否された。
- [x] 3-stage `./bootstrap.sh`（`stage2 == stage3`・全 18 モジュール + ELF SHA-256 `d895ac3a536bbe73848b4e6d55ffedb138b90c380f6a728b3af71f2ac0684574`）、`make -j4 jit cng vm`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`（73/73）が 100% PASS。
