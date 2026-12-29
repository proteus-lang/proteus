---
ID: 1387
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] C99/C11 DWARF-4 `.debug_info` 構造体・型・静的関数 DIE 出力による GDB / CPython `python-gdb.py` (`test_gdb`) 完全対応 (ID: 1387)

## 1. 概要 / Summary
CPython 3.12 公式 `regrtest` Tier 2 全 492 スイート差動検証（[Issue #1322](./closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)）において、`test.test_gdb.test_misc`（2 failures）および `test.test_gdb.test_pretty_print`（22 errors）が失敗した。

現状の `proteus-cc -g` は `.debug_line`（ソース行番号マッピング）およびコンパイル単位ヘッダのみを出力しており、CPython の GDB 拡張 `Tools/gdb/libpython.py`（`python-gdb.py`）が要求する以下の DWARF-4 `.debug_info` / `.debug_abbrev` / `.symtab` 情報を出力していないためである：
1. `static` 関数のシンボル名（`builtin_id` がローカル `.L_c99_static_fn_builtin_id` としてストリップされ、GDB が `Function "builtin_id" not defined.` となる）。
2. C 構造体・型・関数引数 DIE（`DW_TAG_subprogram`, `DW_TAG_formal_parameter`, `DW_TAG_structure_type`, `DW_TAG_member`, `DW_TAG_typedef`, `DW_TAG_base_type` — `PyObject`, `PyLongObject`, `PyUnicodeObject`, `_PyInterpreterFrame` 等を GDB から型解決するために必須）。

### 最小再現手順
```bash
build/cpython312_proteus_tier2/python -B -m test -u none -v test.test_gdb.test_misc test.test_gdb.test_pretty_print
# -> Function "builtin_id" not defined. / python-gdb.py cannot resolve PyObject struct DIEs
```

---

## 2. トレーサビリティ / Traceability
- 発見元 Issue: [Issue #1322 (CPython 3.12 公式 regrtest Tier 2 全 492 スイート差動検証)](./closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/c99/sema.scm` / `c99_lower_abi.scm`（`-g` 時の静的関数元名保持・型／構造体／引数メタデータ収集）
- [ ] `src/backends/x86_64/144a_x86_assembler.scm` / `src/backends/common/elf64_builder.scm`（DWARF-4 `.debug_abbrev` / `.debug_info` / `.debug_str` の `DW_TAG_subprogram`・`DW_TAG_structure_type`・`DW_TAG_member`・`DW_TAG_formal_parameter` 出力、および `-g` 時 `STB_LOCAL` 関数シンボル保持）
- [ ] `tests/c99/test_c99_dwarf_debug.sh`（GDB `--batch` による `static` 関数ブレークポイント＆構造体メンバ `ptype`/`p` 検証追加）

---

## 4. 実装方針 / Implementation Plan
*(To be refined in `/polish-issue`)*

---

## 5. 完了条件 / Success Criteria (DoD)
*(To be refined in `/polish-issue`)*
