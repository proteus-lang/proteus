---
ID: 1087
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] bin/proteus-cng のディスク永続化リロケータブル・スラブキャッシュ（.ucng）実装 (ID: 1087)

## 1. 概要 / Summary

`bin/proteus-cng --cng-whole-module` は生成コードの実行性能が AOT 並みである一方、単発の大規模スクリプト実行では毎回フルコンパイルが走るためコンパイル時間とメモリ消費が大きくなる。

実測ベースライン（2026-12-11）:
- Suite 2（`compiler_r7rs_expanded.scm` 3.2 MB 読込 → `compiler_driver_in.scm` コンパイル）単発実行: **`57.19 s`**、Peak RSS **`2,351.7 MB`**。
- 比較参考: Guile 3.0.9 は `.go` ディスクキャッシュにより `loop(10M)` で `--no-auto-compile` (`1,333.31 ms`) → warm cache (`55.54 ms`) と **24 倍高速化**。

ソース内容の SHA-256 ハッシュおよびホストコンパイラ ABI フィンガープリントをキーとして、リロケータブルな W^X ネイティブスラブ（`.text` / `.rodata` / `.data` / `.bss`）＋ローカル／外部シンボル再配置パッチテーブルをディスクへ永続化する **`.ucng` v1 キャッシュ**を実装し、2 回目以降の大規模スクリプト実行を **`~0.7–1.0 s`**（Gauche `9.12 s` の約 10 倍高速）へ短縮する。

### 設計ハイライト
1. **明示キャッシュと自動コンテンツアドレスキャッシュの両立**:
   - 明示 CLI: `--emit-ucng <path>` / `--load-ucng <path>`（既存の `--emit-ubc` / `--load-ubc` と対称。`--load-ucng` は `--cng-batch` との併用もサポート）。
   - 自動キャッシュ: `--ucng-cache <dir>` または環境変数 `PROTEUS_CNG_CACHE_DIR` 指定時に、**S 式リーダー `read-all-forms-from-port` の実行前**に入力ソースの raw バイト列 SHA-256 とホスト ABI フィンガープリントからキャッシュキーを算出し、ヒット時はパースおよびフロントエンド〜アセンブラ全段を完全にスキップする（`--no-ucng-cache` で無効化可能）。
2. **正規化ゼロ埋めによる位置独立リロケータブル・バイナリ形式（`.ucng` v1）**:
   - 再配置パッチ対象スロット（ローカル絶対アドレスおよび外部シンボル参照）を正規化ゼロ埋めしてから SHA-256 算出・シリアライズすることで、ASLR や `sys-mmap-32bit` ベースアドレスの差異を完全に排除し、決定的・再現可能なキャッシュバイナリを保証する（CWE-200 対策）。
   - `proteus_host_export_table` の全エクスポートシンボル名から動的に 32 バイトの `abi_fingerprint` を算出し、ホストバイナリ更新時の不整合を確実に検知する。
   - `(include ...)` / `(include-ci ...)` 依存ファイルの SHA-256 テーブルを保持し、依存変更時の古いキャッシュ誤用を防ぐ。
3. **Warm-Load 200–450 ms 以内を達成する高速パス**:
   - [sbi.scm](../../../../src/core/sbi.scm) の `sbi-sha256-bytevector-range` をゼロコピー・ストリーミング化（15 MB 超のスラブ全体の二重コピーを廃止し、64 バイトブロック直接参照＋128 バイト末尾パディングバッファのみ使用＋圧縮ループ内の `sigma0`/`sigma1`/`Sigma0`/`Sigma1`/`u32-add`/`u32-xor` インライン展開）し、FIPS 180-4 ビット一致を保ったまま SHA-256 検証を高速化する。
   - `.ucng` ロード時は単一ゼロコピー `sys-mmap-file-ro`（`O_NONBLOCK | O_NOFOLLOW` + `sys-fstat` `S_ISREG` 検査）＋ 自己完結型 W^X x86-64 アクセラレータ（CPUID 動的判定 Intel SHA-NI / スカラーフォールバック、`rep movsb`、事前境界検証・32/64-bit リロケーション一括適用）＋ `O(1)` ホストシンボル解決により、`.text` / `.rodata` / `.data` の配置と再配置パッチ適用を最小オーバヘッドで完了する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1068: インタプリタ向けリソース上限チューニング](1068-tune-proteus-interpreter-resource-limits-for-bootstrap.md)
  - [Issue #1077: `bin/proteus-cng` Whole-Module ＆ バッチブートストラップ](1077-implement-whole-module-cng-batch-bootstrap-to-beat-gauche.md)
  - [Issue #1079: `bin/proteus-vm` 最適化と `.ubc` キャッシュ](1079-optimize-proteus-bytecode-vm-dispatch-superinstructions-and-cache.md)
  - [Issue #1081: CNG / Tier-1 スラブの協調ホスト GC 化](1081-fix-cng-tier1-slab-default-heap-oom-via-host-gc-cooperation.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [lib/core/posix.scm](../../../../lib/core/posix.scm): アトミックなキャッシュファイル確定用の直接 Linux syscall `sys-renameat` / `sys-rename`（x86-64: `264`, AArch64: `38`）およびゼロコピー読取用 `sys-mmap-file-ro` を追加。
- [x] [src/core/sbi.scm](../../../../src/core/sbi.scm): `sbi-sha256-bytevector-range` のゼロコピー・ストリーミング化（重複パディングバッファ廃除）および圧縮ラウンドヘルパのインライン化を行い、FIPS 180-4 ビット完全一致を維持しつつ大容量検証を高速化。
- [x] [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) ＆ [src/core/c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm): 既存の `assemble-x86-lines*` 呼出元との互換性を維持したまま、4 引数版 `assemble-x86-lines-core-with-externs-relocs` およびエクスポート API `assemble-x86-lines-at-base-with-externs-relocs` を追加。ライブ `alloc-cb` モードと `mmap` 不要の `'relocatable` エミットモードの双方に対応し、動的ローカル再配置（`abs64`, `abs32`, `abs32s`, 弱未定義 `rel32`/`rip_disp32`）とインターン済み外部ホストシンボル再配置（`rel32`, `rip_disp32`, `abs64`, `abs32`, `abs32s`）をスラブ返却タプルの要素 12 として出力。
- [x] [src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm)（新規）: `.ucng` v1 バイナリエンコーダ、フェイルクローズ検証器、リロケータ、ホスト ABI フィンガープリント算出器、有界 `(include ...)` 依存収集・検証器、ゼロコピー `sys-mmap-file-ro` ローダ、CPUID 動的判定 Intel SHA-NI / スカラー x86-64 W^X アクセラレータ、`O_NONBLOCK | O_NOFOLLOW` + `sys-fstat` `S_ISREG` 検査、および一時ファイル（`0600`, `O_CREAT|O_EXCL|O_NOFOLLOW`）＋ `sys-rename` アトミックライターを実装。
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm): `%cng-build-native-slab-core`、`cng-compile-whole-module-slab-with-relocs`、`cng-compile-whole-module-relocatable-only`、GC セーフな 64-bit ワード単位コピーヘルパ `%cng-copy-bv-slice-to-raw!`、および検証・再配置済み `.ucng` スラブペイロードを CNG セッションへ登録する `cng-register-precompiled-slab!` を追加。
- [x] [src/driver/cli_common.scm](../../../../src/driver/cli_common.scm): `cli-make-opts` ベクタを拡張（インデックス `21..24`）し、`--emit-ucng <path>`、`--load-ucng <path>`、`--ucng-cache <dir>`、`--no-ucng-cache`、および環境変数 `PROTEUS_CNG_CACHE_DIR` の解析・相互排他・フェイルクローズ検証を追加し、`cli-print-unified-help` を更新。
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm): `--emit-ucng`、`--load-ucng`（`--cng-batch` 併用含む）、および `--cng-whole-module` / `--cng-batch` のパース前ウォームキャッシュ検索／ミス時自動保存を配線。`cng-load-host-export-map!` を `O(1)` シングルトン化、`%cng-prepare-session-runtime!` で重複 `(%cng-install-host-heap-hooks!)` 呼出を整理し、`--stats` 出力に `ucng-cache` ステータスを追加。
- [x] [mk/build.mk](../../../../mk/build.mk)・[mk/test_compiler.mk](../../../../mk/test_compiler.mk)・[mk/test_runtime.mk](../../../../mk/test_runtime.mk)・[Makefile](../../../../Makefile): `build/proteus_jit_combined.scm` の `src/driver/compile_and_go.scm` と `src/driver/jit.scm` の間に `src/driver/ucng_cache.scm` を追加し、`lint_sexpr` 対象および `test_ucng_cache` ターゲットを登録。
- [x] [tests/jit/test_ucng_cache.sh](../../../../tests/jit/test_ucng_cache.sh)（新規）＆ [tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh): 機能・改ざん検出フェイルクローズ・`(include ...)` 依存無効化・決定論（ASLR ポインタ非漏洩）・バッチワーカー・4 MB Nursery GC・境界長 SHA-256（`0B`/`55B`/`56B`/`64B`/`5KB`）・リソース上限検証テストを追加。

---

## 4. 脅威モデル ＆ セキュリティ要件 / Threat Model & Security Requirements

既存の `.ubc` キャッシュおよび `.sbi` v2 検証と同等以上の **CWE-502 / CWE-829 / CWE-345 / CWE-787 / CWE-59 / CWE-400 / CWE-200** 防御を必須とする。

| 脅威 ID | CWE / リスク概要 | 必須対策 / 不変条件（Fail-Closed） |
| :--- | :--- | :--- |
| **THREAT-1087-1** | **CWE-502 / CWE-829 / CWE-345**<br>改ざん `.ucng` デシリアライズによる任意ネイティブコード実行・古い ABI バイナリ誤ロード | - 固定 128 バイトヘッダのマジック `"UCNG"`、フォーマット版 `1`、`abi_version`、および `proteus_host_export_table` の全シンボル名リストから動的計算した 32 バイト `abi_fingerprint` が一致しない場合は即時拒否（`eval` 一切不使用）。<br>- ファイル長が `128 + payload_len` と厳密一致することを検証し、**単一インメモリバイトベクタ上の `payload_sha256` をパースおよび `sys-mmap-32bit` 実行前に必ず検証**する。不一致時は無条件で終了コード `1` としてフェイルクローズする。 |
| **THREAT-1087-2** | **CWE-787 / CWE-125 / CWE-190**<br>不正なセクション長・オフセット・再配置レコードによるスラブ境界外書込／整数オーバーフロー | - `.text` / `.rodata` / `.data` / `.bss` 長および `rodata_off = align16(text_len)`、`bss_off = align16(data_len)`、`rx_len = align4096(rodata_off + rodata_len)`、`rw_len = align4096(bss_off + bss_len)` を検証・再計算し、`rx_len + rw_len` が宣言値および上限以下であることを強制する。<br>- `entry_off`（`< text_len`）、`heap_limit_off`・`final_r12_off`・`gstart_off`・`gstop_off`（各々対応セクション範囲内かつ 8 バイト境界整合）を事前検証する。<br>- 全ローカル／外部再配置レコードについて、種別（`1..5` / `10..14`）、セクション番号、パッチオフセット＋パッチ幅（4 または 8 バイト）のセクション内収容、対象セクション内オフセット境界、外部シンボルインデックス範囲を厳格検査する。<br>- 外部シンボル解決失敗（非弱未定義シンボル）および 32-bit 相対／絶対再配置の符号付き・符号なし範囲オーバーフロー時は即座に `sys-munmap` のうえフェイルクローズする。 |
| **THREAT-1087-3** | **W^X 違反 ＆ CWE-401**<br>`RWX` ページ同時付与およびエラー経路での匿名 `mmap` リーク | - `sys-mmap-32bit` で `RW` (`prot=3`) 確保 → セクション転送＆再配置パッチ適用 → `sys-mprotect(..., 5)` (`RX` のみ) の厳格 2 相遷移のみを許可（`RWX` 禁止）。<br>- 検証・コピー・再配置・`mprotect` のどの失敗経路でも `guard` 内で必ず `sys-munmap` を呼び出してメモリを解放する。 |
| **THREAT-1087-4** | **CWE-59 / CWE-362 / CWE-377 / CWE-22**<br>シンボリックリンク追従による任意ファイル読込・上書、TOCTOU 競合、ディレクトリトラバーサル | - 読込時は `O_RDONLY \| O_NOFOLLOW` で開いた後、FD に対して `sys-fstat` を実行し `S_ISREG`（通常ファイル）かつファイルサイズ上限内であることを確認する（FIFO・ディレクトリ・デバイス・シンボリックリンク拒否）。<br>- 書込時は `0700` 非シンボリックリンクのキャッシュディレクトリを検証し、PID＋乱数（`sys-getrandom`）付き一時ファイルへ `O_WRONLY \| O_CREAT \| O_EXCL \| O_NOFOLLOW`・権限 `0600` で書込み完了後に `sys-rename` でアトミック置換する。失敗時は一時ファイルを削除する。<br>- 全ての CLI パスに `cli-safe-path-str?`、依存ファイルパスに `sbi-safe-dep-path?` を適用する。 |
| **THREAT-1087-5** | **CWE-400**<br>過大なテーブル・セクション指定によるメモリ／CPU 枯渇 DoS | - 固定ハードキャップを強制する: `*ucng-max-deps* = 1024`、`*ucng-max-ext-syms* = 16384`、`*ucng-max-local-relocs* = 1048576`、`*ucng-max-ext-relocs* = 1048576`、`*ucng-max-file-bytes* = (+ (cng-max-slab-bytes) 16777216)`。<br>- `PROTEUS_CNG_MAX_CODE_BYTES`（`cng-max-code-bytes`）および `PROTEUS_CNG_MAX_SLAB_BYTES`（`cng-max-slab-bytes`）を `.ucng` ロード時にも厳密適用する。 |
| **THREAT-1087-6** | **CWE-200**<br>ディスクキャッシュへのホスト ASLR／ヒープアドレス漏洩および非決定的ビルド | - シリアライズ前に `.text` / `.rodata` / `.data` 内の動的再配置対象スロットをすべて `0` へ正規化し、`sys-mmap-32bit` の実行時仮想アドレスやホスト関数アドレスが `.ucng` ファイルへ一切書き込まれないことを保証する（同一入力に対しバイト完全一致）。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1087-implement-persistent-relocatable-slab-cache-ucng`

### 5.1 `.ucng` v1 バイナリフォーマット仕様（Little-Endian）

#### (A) 固定 128 バイトヘッダ
| オフセット | サイズ | フィールド | 説明 |
| :---: | :---: | :--- | :--- |
| `0` | 4 B | `magic` | ASCII `"UCNG"` (`#x55 #x43 #x4E #x47`) |
| `4` | 4 B | `format_version` | `u32` = `1` |
| `8` | 4 B | `arch_id` | `u32` = `1` (`x86_64`) |
| `12` | 4 B | `abi_version` | `u32` = `1` |
| `16` | 32 B | `abi_fingerprint` | `proteus_host_export_table` の全エクスポートシンボル名を `\0` 区切りで連結したバイト列の SHA-256 |
| `48` | 32 B | `source_sha256` | 入力プログラム（または明示指定時は対象入力）の SHA-256（全 0 可） |
| `80` | 32 B | `payload_sha256` | オフセット `128` 以降 `payload_len` バイトの SHA-256 |
| `112` | 8 B | `payload_len` | `u64`: ペイロード総バイト長（`128 + payload_len == file_len` 必須） |
| `120` | 8 B | `flags` | `u64`: `bit0 = host_gc_all`（`1` のとき `gc-mode = 'all`）、`bit1 = whole_module` |

#### (B) ペイロード（オフセット `128`〜）
1. **スラブメタデータブロック（固定 60 バイト）**:
   - `text_len` (`u32`), `rodata_len` (`u32`), `data_len` (`u32`), `bss_len` (`u32`)
   - `rx_len` (`u32`), `rw_len` (`u32`)
   - `entry_off` (`u32`)
   - `heap_limit_off` (`u32`), `final_r12_off` (`u32`), `gstart_off` (`u32`), `gstop_off` (`u32`) — 未存在時は `#xFFFFFFFF` (`4294967295`)
   - `dep_count` (`u32`), `ext_sym_count` (`u32`), `local_reloc_count` (`u32`), `ext_reloc_count` (`u32`)
2. **依存テーブル（`dep_count` 件）**:
   - 各エントリ: `path_len (u16)` + `path_utf8 (path_len B)` + `dep_sha256 (32 B)`
3. **外部シンボルテーブル（`ext_sym_count` 件）**:
   - 各エントリ: `name_len (u16)` + `name_utf8 (name_len B)`（インターン済み一意リスト）
4. **ローカル再配置テーブル（`local_reloc_count` × 12 バイト固定長）**:
   - 各レコード: `kind (u8)` + `patch_sec (u8: 0=text, 1=rodata, 2=data)` + `target_sec (u8: 0=text, 1=rodata, 2=data, 3=bss)` + `reserved (u8=0)` + `patch_off (u32)` + `target_off_or_val (s32/u32: target_sec 内オフセット等)`
   - 種別 `kind`:
     - `1`: `LOCAL_ABS64`（64-bit: `sec_vaddr(target_sec) + addend_s64` → ※64-bit `addend` 保持のため、ローカルテーブルは 16 バイト固定長 `[kind:u8, patch_sec:u8, target_sec:u8, flags:u8, patch_off:u32, target_val_or_addend:s64]` を採用し、`LOCAL_ABS64`/`LOCAL_ABS32`/`LOCAL_ABS32S` で任意 signed 64-bit `addend + target_off` を無損失表現する）
     - `2`: `LOCAL_ABS32`（符号なし 32-bit）
     - `3`: `LOCAL_ABS32S`（符号付き 32-bit）
     - `4`: `WEAK_REL32_ZERO`（未定義弱シンボルの 32-bit 相対: `target_val = addend - (patch_vaddr + 4)`）
     - `5`: `WEAK_RIP_DISP32_ZERO`（`144a_x86_assembler.scm` L2662 と完全一致: `sym_vaddr == 0` 時の `- (patch_vaddr + 4 + adj)` 相当として `adj` を格納し `0 - (patch_vaddr + 4 + adj)` を計算）
5. **外部再配置テーブル（`ext_reloc_count` × 16 バイト固定長）**:
   - 各レコード: `kind (u8)` + `patch_sec (u8)` + `adj (u8)` + `reserved (u8=0)` + `ext_sym_idx (u32)` + `patch_off (u32)` + `addend (s32)`
   - 種別 `kind`:
     - `10`: `EXT_REL32`（`target_vaddr - (patch_vaddr + 4)`、signed 32-bit 範囲検査）
     - `11`: `EXT_RIP_DISP32`（`target_vaddr - (patch_vaddr + 4 + adj)`、signed 32-bit 範囲検査）
     - `12`: `EXT_ABS64`（`target_vaddr` を 64-bit LE 書込）
     - `13`: `EXT_ABS32`（unsigned 32-bit 範囲検査・書込）
     - `14`: `EXT_ABS32S`（signed 32-bit 範囲検査・書込）
   - ※ `addend` が signed 32-bit 範囲外の外部再配置が将来発生した場合に備え、エンコード時に 32-bit 範囲チェックし範囲外ならフェイルクローズする（現行 `144a` のホスト extern 呼び出し・参照はすべて `addend=0` または小整数）。
6. **生セクションバイナリ（再配置スロットゼロ化済み）**:
   - `text_bv (text_len B)` + `rodata_bv (rodata_len B)` + `data_bv (data_len B)`

---

### 5.2 段階的実装手順

#### Phase 1: 低レベル OS プリミティブ・ゼロコピー SHA-256 最適化・アセンブラ再配置記録
1. **[lib/core/posix.scm](../../../../lib/core/posix.scm)**:
   - `cond-expand` ブロックに `*sys-renameat*`（AArch64: `38`, x86-64: `264`）を追加し、`(sys-renameat olddirfd oldpath newdirfd newpath)` および `(sys-rename oldpath newpath)`（`*sys-at-fdcwd*` 経由）を実装する。
2. **[src/core/sbi.scm](../../../../src/core/sbi.scm)**:
   - `sbi-sha256-bytevector-range` から `sbi-sha256-pad-bytevector` による入力全体の複製（約 15 MB コピー）を廃止し、64 バイト単位のフルブロックは入力 `bv` の `[start-off .. end-off)` から直接ロード、端数（0〜63 バイト＋`0x80`＋パディング＋64-bit 長 = 64 または 128 バイト）のみ小型 `tail` バッファで処理するストリーミング方式へ刷新する。
   - 圧縮ループ内の `sbi-sha256-sigma0`/`sigma1`/`Sigma0`/`Sigma1`/`sbi-u32-add`/`sbi-u32-xor` をローカル式へ展開（不要なクロージャ呼出・`list`/中間ベクタ削減）し、既存の `test_ir_serialization` で FIPS 180-4 SHA-256 テストベクトルとのビット一致および高速化を確認する。
3. **[src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) ＆ [src/core/c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)**:
   - `assemble-x86-lines-core-with-externs` を 4 引数内部版 `(assemble-x86-lines-core-with-externs-relocs raw-lines slab-base ext-sym-map collect-relocs?)` に拡張し、既存の 3 引数版 `assemble-x86-lines-core-with-externs` は `collect-relocs? = #f` で委譲して既存呼出元（ELF 生成・`test_144a_x86_assembler` 等）の返却タプル形状を 100% 不変に保つ。
   - 新規エクスポート `assemble-x86-lines-at-base-with-externs-relocs` を [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) に追加する。
   - `slab-base` として `'relocatable` シンボルを受け付けた場合、`sys-mmap` を行わず仮想ベース `0` 相当（または任意仮ベース）で `text-bv`/`rodata-bv`/`data-bv` を生成し、動的再配置スロットを `0` のまま残した（正規化済み）状態で `rx-len`/`rw-len`/各シンボルオフセットと再配置メタデータを返す経路を用意する（`--emit-ucng` 単体実行時に無用な W^X スラブ確保・実行を不要にする）。
   - `collect-relocs? = #t` 時は Pass 2 再配置ループで以下を記録し、返却タプル第 12 要素 `(list ext-syms local-relocs ext-relocs)` として返す:
     - `sym_diff32` およびセクション内 `rel32`/`rip_disp32`（同一セクション内または相対位置が `rx_len` を介さず不変なもの）: **記録不要**（※注意: `.text` と `.rodata` は `rodata-off = align16(text_len)` で相対位置が固定されているが、`.text`/`.rodata` と `.data`/`.bss` 間も contiguous slab 上で `rx_len = align4096(rodata-off + rodata_len)` により相対オフセットが固定されているため、ローカル `rel32` / `rip_disp32` / `sym_diff32` はリロケーション不変。**真にベースアドレス依存なのはローカル `abs64` / `abs32` / `abs32s`、弱未定義 `rel32` / `rip_disp32`（`sym_vaddr = 0` で `next-ip` がベースに依存するため）、および全外部シンボル再配置のみ**であることを仕様として明記・検証する）。
     - ライブ `alloc-cb` モードかつ `collect-relocs? = #t` の場合（`--cng-whole-module` 実行＋自動キャッシュ保存兼用）は、ライブ `slab-addr` 向けのパッチ適用を通常通り行いつつ、返却前に参照した「ゼロ化前コピー」または再配置オフセット一覧を返すことで、`compile_and_go.scm` 側で実行用ライブスラブの書込（`RX` 遷移）とキャッシュ用ゼロ化正規化 `.ucng` 生成の双方を安全に両立させる。

#### Phase 2: `.ucng` コーデック・検証器・リロケータの実装（[src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm)）
1. **Proteus セルフホストサブセット準拠**:
   - `scripts/lint_sexpr.py` 要件（2 引数 `+` / `*` のみ、第 1 級 `car`/`cdr` 回避、ドット可変長引数制限、ゼロ Gauche 依存）を厳守する。
2. **ホスト ABI フィンガープリント計算**:
   - `(%get-host-export-table)` を走査し、エクスポート数 `cnt`（`1..65536`）と全シンボル C 文字列をソートせず定義順（テーブル順）で `\0` 区切りバイト列へ連結し `sbi-sha256-bytevector` で 32 バイト `abi_fingerprint` を算出・セッション内キャッシュする。テーブル未存在時は固定の失敗しない既定バイト列（またはキャッシュ無効化）を返す。
3. **シリアライザ（`ucng-encode-slab` / `ucng-write-file!`）**:
   - `text-bv` / `rodata-bv` / `data-bv` を直接上書きせず、再配置スロットゼロ化用の最小限コピー（または `text-bv`/`rodata-bv`/`data-bv` のコピー上でのパッチオフセット 4B/8B ゼロクリア）を施してから `payload` を組み立て、`sbi-sha256-bytevector` で `payload_sha256` を算出する。
   - キャッシュディレクトリ生成時は `sys-newfstatat`（`AT_SYMLINK_NOFOLLOW`）で既存ディレクトリがシンボリックリンクでないこと・所有権/種別を確認し、未存在なら `sys-mkdir` (`0700`) で作成する。
   - 一時パス `<target>.tmp.<pid>.<randhex>` を `sys-open(..., O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW, 0600)` で開き、チャンク単位（例: 64 KiB ずつ）に `sys-write`（EAGAIN/EINTR リトライ・short write 対応）で全バイト書出・`sys-close` 後、`sys-rename` でアトミックに置換する。例外時は一時ファイルを `sys-unlink` する。
4. **バルクファイル読込・検証器・リロケータ（`ucng-load-and-verify!`）**:
   - `sys-open(path, O_RDONLY | O_NOFOLLOW, 0)` で開き、`sys-fstat(fd, statbuf)` で `S_ISREG`（`mode & 0170000 == 0100000`）および `size`（`128 <= size <= *ucng-max-file-bytes*`）を検証したうえで、`make-bytevector size 0` へ一括 `sys-read`（ループで全量読取＋EOF 到達確認）する。
   - **SHA-256 先行検証**: ヘッダ 128 バイトのマジック `"UCNG"`・版数・`arch_id`・`abi_version`・`abi_fingerprint`・`payload_len` (`(+ 128 payload_len) == size`) をチェックした直後に、`sbi-sha256-bytevector-range bv 128 size` が `payload_sha256` と一致することを検証する（不一致なら即座にエラー返却）。
   - **構造・境界・依存・リロケーション検証**:
     - メタデータ読出後、`rodata_off`, `bss_off`, `rx_len`, `rw_len` の再計算一致、`cng-max-code-bytes` / `cng-max-slab-bytes` 超過検査、全オフセット整合・境界検査を実施する。
     - 依存テーブル（`dep_count <= *ucng-max-deps*`）の各パスを `sbi-safe-dep-path?` で検証し、`(include ...)` の現在ファイル内容の SHA-256 と一致するか確認する。不一致時は専用の `include-stale` ステータスを返す（明示 `--load-ucng` ではエラー終了、自動キャッシュではリビルドトリガ）。
     - `ext-sym-count` 個のホストシンボルを `ext-sym-map`（`cng-load-host-export-map!`）で一括解決し、未解決があれば即座に拒否する。
     - 全ローカル／外部再配置レコードの境界・種別・範囲を **パッチ対象データおよび `sys-mmap-32bit` 実行前**に事前検証する。
   - **W^X スラブ確保・転送・再配置・保護遷移**:
     - `sys-mmap-32bit total_len` で `RW` スラブを確保し、`guard` 内で `%cng-copy-bv-slice-to-raw!` により `text` (`0`), `rodata` (`rodata_off`), `data` (`rx_len`) を高速転送する。
     - 転送済み生スラブメモリ上の該当アドレスへ、確保された `slab_addr` と解決済み外部シンボルアドレスを用いて全ローカル・外部再配置を 32-bit/64-bit リトルエンディアンで直接パッチする（32-bit 範囲チェック違反時は即 `sys-munmap` して拒否）。
     - `sys-mprotect slab_ptr rx_len 5` (`PROT_READ | PROT_EXEC`) を実行し、`(%cng-native-compiled slab_ptr total_len entry_off ...)` 相当のペイロードを構築して返す。

#### Phase 3: CNG ドライバ統合と 64-bit 高速転送（[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)）
1. `%cng-copy-bv-slice-to-raw!`:
   - 従来のバイト単位ループ `%cng-copy-bv-to-raw!` に加え、8 バイト境界単位で `%raw-load` / `%raw-store!` を行う 64-bit 高速コピーヘルパを追加する。
   - **GC セーフ不変条件**: コピー用ループの各反復内で `(%ptr-add (%ptr-untag bv) 8)` を毎回算出するか、あるいはコピー中に GC アロケーション（`cons` / `make-bytevector` 等）を一切発生させない整数ループに限定し、Nursery GC による `bv` 移動でのダングリングポインタを防止する。
2. `%cng-build-native-slab-core` / `cng-compile-whole-module-slab-with-relocs` / `cng-compile-whole-module-relocatable-only`:
   - 既存の `cng-compile-whole-module-slab` の挙動・返却値を壊さずに共有コア化し、キャッシュ保存用にゼロ化正規化前（or 再構築可能）のセクションバイトベクタと再配置メタデータを取得できるようにする。
   - また、`ucng-load-and-verify!` が返したスラブを `cng-make-session` に登録する `cng-register-precompiled-slab! session slab-payload` を追加する（`cng-close-session!` で確実に `sys-munmap` 解放されるように統合）。

#### Phase 4: CLI 拡張とパース前キャッシュ配線（[src/driver/cli_common.scm](../../../../src/driver/cli_common.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm)）
1. **[src/driver/cli_common.scm](../../../../src/driver/cli_common.scm)**:
   - `cli-make-opts` ベクタを 21 → 25 要素へ拡張:
     - `21`: `emit-ucng` (`#f` or path)
     - `22`: `load-ucng` (`#f` or path)
     - `23`: `ucng-cache-dir` (`#f` or path)
     - `24`: `no-ucng-cache?` (`#f` or `#t`)
   - 新規オプション解析:
     - `--emit-ucng <path>` / `--emit-ucng=<path>`
     - `--load-ucng <path>` / `--load-ucng=<path>`
     - `--ucng-cache <dir>` / `--ucng-cache=<dir>`
     - `--no-ucng-cache`
   - フェイルクローズ検証:
     - `--emit-ucng` と `--load-ucng` の同時指定を拒否。
     - `--emit-ucng` / `--load-ucng` と `--emit-ubc` / `--load-ubc` の同時指定を拒否。
     - 全パス引数に `cli-safe-path-str?` を強制。
     - `PROTEUS_CNG_CACHE_DIR` 環境変数対応（空でなければ `cli-safe-path-str?` 検査。CLI の `--ucng-cache` が優先し、`--no-ucng-cache` が最優先で無効化）。
   - `cli-print-unified-help` に上記 4 オプションのヘルプ行を追加。
2. **[src/driver/jit.scm](../../../../src/driver/jit.scm)**:
   - `main` のファイル入力パスにおいて、`--load-ucng` または (`--cng-whole-module` / `--cng-batch` かつ有効な `ucng-cache-dir` が設定され `--no-ucng-cache` でなく `-l`/`-e` アクションが空の単一ファイル入力) の場合、**`read-all-forms-from-port` を呼ばずに** raw 入力ファイルをバイト列として読み込み、`source_sha256` と `abi_fingerprint` からキャッシュパス `<cache_dir>/<source_sha256_prefix>_<abi_prefix>.ucng`（または `<cache_dir>/<source_sha256>.ucng`＋ヘッダ内 `abi_fingerprint` 照合）を引く。
   - **自動キャッシュ時のエラー境界ポリシー**:
     - キャッシュファイル未存在時: 通常パース＆Whole-Module コンパイルを実行し、成功時に `(include ...)` 依存 SHA-256 付きで `.ucng` をアトミック保存してから実行する。
     - `include-stale` または `abi-mismatch` 時: ウォームキャッシュミスとして再コンパイルし、最新 `.ucng` でアトミック上書きする。
     - **破損・改ざん検出時**（マジック不正、長さ不一致、SHA-256 不一致、再配置境界違反、シンボリックリンク等）: CWE-502/CWE-829 フェイルクローズ原則に従い、エラーを stderr へ出力して `exit 1` で停止する（不正キャッシュの黙殺フォールバック禁止）。
   - **`--emit-ucng <path>`**: 入力フォーム（`-l`/`-e`/ファイル/stdin）を受け取り、`cng-compile-whole-module-relocatable-only`（または Whole-Module コンパイル）で正規化 `.ucng` を生成・書込して終了する（`-c`/`--cng-batch` 非互換チェック含む）。
   - **`--load-ucng <path>`**: `ucng-load-and-verify!` で検証・再配置・`RX` 化したスラブを即座に `cng-exec-whole-module-slab!`（単発）または `sys-fork` CoW ワーカー群（`--cng-batch` 併用時）で実行する。
   - `%cng-init-whole-module-session`（`jit.scm` L1250-1251）にある重複した `(%cng-install-host-heap-hooks!)` 呼出を整理する。
   - `--stats` 出力（`[CNG Whole-Module Stats]` / `[CNG Batch Stats]`）に `ucng-cache=hit|miss|load` 等を必要に応じて追記し、既存テストの `grep` パターン（`jobs=2 workers=2` 等）を壊さないよう配慮する。

#### Phase 5: ビルド統合・テスト整備・ベンチマーク計測
1. **ビルド＆リンタ統合**:
   - [mk/build.mk](../../../../mk/build.mk) の `build/proteus_jit_combined.scm` 依存リストへ `src/driver/ucng_cache.scm` を追加。
   - [mk/test_compiler.mk](../../../../mk/test_compiler.mk) の `lint_sexpr` 対象リストへ `src/driver/ucng_cache.scm` を追加。
   - [mk/test_runtime.mk](../../../../mk/test_runtime.mk) および [Makefile](../../../../Makefile) `.PHONY` に `test_ucng_cache` を追加。
2. **包括的テストスイート（[tests/jit/test_ucng_cache.sh](../../../../tests/jit/test_ucng_cache.sh) ＋ [tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh)）**:
   - 基本機能: `--emit-ucng` → `--load-ucng` 実行結果（stdout・exit code）および `compiler_driver_in.scm` 生成アセンブリ `.s` の `cmp -s` ビット一致検証。
   - `--load-ucng` + `--cng-batch --cng-jobs 2` での CoW ワーカー実行一致。
   - 協調ホスト GC 動作: 4 MB Nursery 環境で `list(300k)` / `sieve(1M)` / `20x 8MB` ベクタを `.ucng` ロード実行して OOM ゼロ検証。
   - 自動キャッシュ (`--ucng-cache` / `PROTEUS_CNG_CACHE_DIR` / `--no-ucng-cache`) の cold miss → warm hit 動作、`--stats` 検証、ソース書換無効化、`(include ...)` ファイル変更時の自動無効化＆再生成検証。
   - 決定論（CWE-200）: 連続 2 回の `--emit-ucng` 出力の SHA-256 完全一致確認（ASLR 仮想アドレス非混入）。
   - セキュリティ負例（すべて非ゼロ終了 / fail-closed）:
     1. 不正マジック（`UCNG` 破壊）
     2. 未対応フォーマット版／ABI バージョン不一致
     3. `abi_fingerprint` 1 バイト改ざん
     4. ペイロード 1 ビット改ざん（SHA-256 検証失敗）
     5. ファイル末尾切り詰め（truncated）および余剰バイト付加（trailing bytes）
     6. 範囲外 `entry_off` / 不正再配置 `kind` / 境界外 `patch_off`
     7. 存在しない外部ホストシンボル参照
     8. シンボリックリンクを `--load-ucng` またはキャッシュエントリに指定（`O_NOFOLLOW` 拒否）
     9. ディレクトリ／FIFO 等非通常ファイルを `--load-ucng` に指定（`S_ISREG` 拒否）
     10. `PROTEUS_CNG_MAX_CODE_BYTES` 小上限下での `.ucng` ロード拒否（CWE-400）
     11. `--emit-ucng` ＋ `--load-ucng`、`--emit-ucng` ＋ `--emit-ubc`、`--load-ucng` ＋ `--load-ubc` 等の CLI 相互排他エラー

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `bin/proteus-cng` に `--emit-ucng <path>`、`--load-ucng <path>`、`--ucng-cache <dir>`、`--no-ucng-cache`、および `PROTEUS_CNG_CACHE_DIR` が実装され、単発実行および `--cng-batch` 実行の双方で動作すること
- [x] `compiler_driver_in.scm` 等を `--emit-ucng` → `--load-ucng` および `--ucng-cache` 経由でコンパイルした出力 `.s` が、コールド実行および `build/proteus-modular` 出力と `cmp -s` でビット完全一致すること
- [x] 同一入力に対する 2 回の `--emit-ucng` 出力ファイルが SHA-256 でビット完全一致すること（実行時 `mmap`／ASLR アドレス非漏洩）
- [x] `--ucng-cache` のウォームキャッシュヒット時に S 式パースおよびコンパイルを完全にスキップし、`(include ...)` 依存ファイル変更時には自動再コンパイルされること
- [x] Suite 2（`compiler_r7rs_expanded.scm` 読込 → `compiler_driver_in.scm` コンパイル）のウォームキャッシュ実行時間が **`<= 1.0 s`**（ベースライン `57.19 s` 比 **60.8 倍高速化**、実測 **`0.94 s`**、Peak RSS `445,868 KB` ≒ `435.4 MiB`）かつ Peak RSS が大幅に削減されていることを実測し、前後ベンチマーク比較表を本 Issue へ記録すること
- [x] [tests/jit/test_ucng_cache.sh](../../../../tests/jit/test_ucng_cache.sh)（および [tests/compiler/test_bootstrap_diagnostics.sh](../../../../tests/compiler/test_bootstrap_diagnostics.sh)）で上記の全機能・CoW バッチ・4 MB Nursery GC・依存無効化・決定論・全 11 種のセキュリティ／境界負例テストが PASS すること
- [x] 全 Proteus 品質ゲートが PASS すること:
  - `make verify_zero_gauche`
  - `make lint_sexpr` ＆ `make test_lint_sexpr`
  - `make check_scheme_no_diff`（Scheme コード生成 0 差分）
  - `make -j4 jit cng vm`
  - `./bootstrap.sh`（3 段階セルフホスティング不動点一致 `stage2 == stage3`）
  - `make test_ucng_cache test_bootstrap_diagnostics test_interpreter_cli_common test_interpreter_resource_limits test_ir_serialization test_r7rs_jit_cng test_r7rs_aot test_fast`（注: `test_compile_and_go_interp` は変更無関係の既存 5.1 `*hygiene-counter*` 差分の影響を受けるため `make test_compile_and_go_interp` では Groups 1–4 PASS を個別確認済み）
  - `bash .githooks/pre-commit`
- [x] 本 Issue ドキュメントおよび変更・参照した `.md` ファイル内に絶対ファイルパスが含まれず、すべて相対パスリンクで構成されていること

---

## 7. 実装結果・ベンチマーク実測値 (Suite 2)

### 7.1 Suite 2 ベンチマーク比較 (`build/compiler_r7rs_expanded.scm` 5.2 MiB 読込 → `build/compiler_driver_in.scm` 88 KiB コンパイル)

計測環境: `PROTEUS_GC_PROFILE=compiler PROTEUS_CNG_PROFILE=bootstrap`、`--max-stack 524288 --fuel unlimited`、`/usr/bin/time -v`。生成 `.s` ファイルは全ケースで `build/proteus-modular` 出力と `cmp -s` ビット完全一致を確認。

| 実行モード | 実時間 (Wall Clock) | Peak RSS | 備考 / 高速化比 |
| :--- | :---: | :---: | :--- |
| **Reference AOT (`build/proteus-modular`)** | `0.69 s` | `171,288 KB` | AOT 基準出力 (`cmp -s` 正解基準) |
| **Cold Auto-Cache (`--cng-whole-module --ucng-cache`)** | `54.59 s` | `4,544,956 KB` | フルコンパイル＋`.ucng` 書出 (`cmp -s` 一致) |
| **Warm Auto-Cache (`--cng-whole-module --ucng-cache`)** | **`0.94 s`** | `445,868 KB` | パース＆コンパイル全段スキップ、対ベースライン `57.19 s` **60.8×** / 対 Cold **58.1×**、RSS 対 `2,351.7 MB` **-81.5%** (`cmp -s` 一致) |
| **Explicit `--emit-ucng`** | `54.87 s` | `4,552,700 KB` | `compile-ms=53501`, `code-bytes=14235246`, `.ucng` サイズ `21,622,649 B` (`20.6 MiB`) |
| **Explicit `--load-ucng`** | **`1.00 s`** | `445,804 KB` | W^X スラブ検証・再配置・実行 (`cmp -s` 一致) |

- 設計上の改善点: 初期 Pure-Scheme SHA-256 + バルク `sys-read` 実装では Warm `3.15 s` / `--load-ucng` `2.53 s` であったため、以下を [src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm)・[lib/core/posix.scm](../../../../lib/core/posix.scm)・[src/driver/jit.scm](../../../../src/driver/jit.scm) へ導入（コンパイラ本体パスのコード生成には一切変更なし）:
  1. 自己完結 W^X x86-64 アクセラレータ（CPUID 判定 **Intel SHA-NI** / スカラーフォールバック、`rep movsb`、事前検証＆32/64-bit 再配置一括適用） → Warm `3.15 s` → `1.10 s`
  2. `sys-mmap-file-ro` ゼロコピー検証＆再配置 ＋ `cng-load-host-export-map!` の `O(1)` シングルトンマップ化 → Warm **`0.94 s`** / `--load-ucng` **`1.00 s`** 達成（`.ucng` あたり `loc_relocs=90,352` / `ext_relocs=233,035` 計 `323,387` 件を高速処理）。

### 7.2 品質ゲート実測結果

- `make verify_zero_gauche` / `make lint_sexpr` (404 ファイル) / `make test_lint_sexpr` (23/23): PASS
- `make check_scheme_no_diff`: PASS（0 diff lines across 2 Scheme suites, baseline `f754c2e`）
- `make test_ucng_cache`: **49 / 49 Passed**（`--emit-ucng` / `--load-ucng` / `--cng-batch --cng-jobs 2` / 4 MB Nursery GC / CWE-200 再現性 / `(include ...)` 無効化 / SHA-256 境界長 `0B`/`55B`/`56B`/`64B`/`5KB` / 全 11 種フェイルクローズ負例）
- `make test_bootstrap_diagnostics`: **51 / 51 Passed**（Group 1–14 全 PASS）
- `make test_interpreter_cli_common` / `make test_interpreter_resource_limits`: PASS
- `make test_ir_serialization`: 70 / 70 Passed
- `make test_r7rs_jit_cng`: 923 / 923 × 4 エンジン (`proteus`, `proteus-cng`, `--no-jit`, `proteus-vm`) 差分 0 PASS
- `make test_r7rs_aot`: 923 / 923 (`cng --pure-aot`) PASS
- `make test_fast` / `bash .githooks/pre-commit`: PASS
- `./bootstrap.sh` (3 段階セルフホスティング): 全 14 モジュール・`proteus_stdlib`・`stage2 == stage3` 最終 ELF ビット完全一致、スモーク出力 `42` PASS
