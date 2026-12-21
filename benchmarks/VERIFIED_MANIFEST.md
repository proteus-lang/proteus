# Proteus Verified Manifest (`VERIFIED_MANIFEST.md`)

本ファイルは `scripts/verify_public_claims.py --sync` により自動生成され、CI およびローカルで `python3 scripts/verify_public_claims.py --check` により継続照合される第三者再現可能検証マニフェストです。

## 1. Snapshot Metadata

| 項目 | 値 |
| :--- | :--- |
| **Commit** | `e112358a451f` |
| **Generated (UTC)** | `2026-12-21` |
| **Baseline Environment** | `Linux x86_64 / 11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz` (GCC / Linux x86-64) |
| **`bin/proteus-boot` Size** | `10,160,168 B` |
| **`bin/proteus-boot` SHA-256** | `f9c7943a5b33017cae544930cfee7b1a146c7404a251f1912f6d7883f90621b4` |

---

## 2. Proven Foundation (Headline Claims & Evidence)

| 指標 | 公開実測値 | 根拠ファイル | 再現コマンド |
| :--- | :--- | :--- | :--- |
| **R7RS-small 適合テスト** | `923 / 923 PASS` (JIT / CNG / Pure-AOT / VM) | [docs/ref_r7rs_compliance.md](../docs/ref_r7rs_compliance.md) | `make test_r7rs_jit_cng` |
| **3段階セルフホスト不動点** | `Stage 2 == Stage 3` ビット完全一致 (14 モジュール + stdlib + ELF) | [docs/guide_bootstrap.md](../docs/guide_bootstrap.md) | `./bootstrap.sh` |
| **DSL ワークベンチ (`mini_rules`)** | `Now` 解釈 = Tower Collapse Zero-libc ELF (全 6 グループ PASS) | [docs/guide_dsl_workbench.md](../docs/guide_dsl_workbench.md) | `make test_mini_rules_e2e` |
| **実用 C99 (Lua 5.4.7 + musl-1.2.5)** | `393,768 B` 完全静的 ELF (`all.lua` 171/171 & `big.lua` PASS) | [BASELINE.md](BASELINE.md) | `make proteus-cc compile_musl compile_lua test_lua_e2e` |
| **Zero-libc AOT ELF (`fib(30)`)** | `11,400 B` / `1.81 ms` | [baselines/latest.json](baselines/latest.json) | `make test_c` / `benchmarks/benchmark_c_vs_x86.scm` |
| **Synapse 並行スループット** | `3.61M tasks/s` / `14.97M msgs/s` (AOT channel, `66 ns/pair`) | [concurrency_evaluation.md](../docs/benchmarks/concurrency_evaluation.md) | `make test_concurrency_ci` |

---

## 3. Core Scheme Baseline Summary (`benchmarks/baselines/latest.json`)

- Baseline recorded: `2026-11-30T22:51:13.111332+00:00`
- Host: `Linux x86_64` / `11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz`

| Benchmark | Proteus x86-64 | Pure C (`-O2`) | Chez Scheme | Gauche | ELF Size |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **`fib(30)`** | `1.81 ms` | `2.05 ms` | `54.35 ms` | `84.22 ms` | `11,400 B` |
| **`loop(10M)`** | `0.31 ms` | `0.51 ms` | `68.32 ms` | `203.77 ms` | `11,400 B` |

---

## 4. Verification & Zero-Trust Rebuild Commands

```bash
# Check hashes, baseline claims, and relative links (read-only CI gate)
python3 scripts/verify_public_claims.py --check

# Regenerate this manifest and sync bin/proteus-boot SHA-256 across README/SECURITY/site
python3 scripts/verify_public_claims.py --sync

# Rebuild bin/proteus-boot from source without trusting the checked-in seed
rm -f bin/proteus-boot && ./bootstrap.sh --with-gosh
```

関連文書: [README.md](../README.md) | [SECURITY.md](../SECURITY.md) | [docs/ref_benchmarks.md](../docs/ref_benchmarks.md)
