# Proteus

**Proteus** is a self-hosting, homoiconic meta-compiler and language workbench (`https://proteus-lang.org` / `https://github.com/proteus-lang/proteus`). Built around a single S-expression core, Proteus adapts dynamically across stages (`Now` / `Later`) into an R7RS interpreter, a meta-tracing JIT, a zero-libc AOT native compiler (`x86-64`, `aarch64`, Portable C99), and a Direct Cogen compiler generator.

- **License**: [MIT License](LICENSE)
- **Website**: https://proteus-lang.org
- **Repository**: https://github.com/proteus-lang/proteus
- **Contributing / Security**: [CONTRIBUTING.md](CONTRIBUTING.md) | [SECURITY.md](SECURITY.md)
- **Technical Reference**: [docs/README.md](docs/README.md) | [Document Ledger (MNG-01)](docs/processes/MNG-01-document_ledger.md)
  - [Pipeline & Nanopass Architecture](docs/spec_pipeline.md)
  - [Nanopass Language Specification](docs/spec_nanopass.md)
  - [Canonical LIR Specification](docs/spec_lir.md)
  - [First-Class Continuations & `dynamic-wind`](docs/spec_continuations_and_unwind.md)
  - [GC & Memory Model](docs/spec_gc_and_memory.md)
  - [Backend & Code Generation](docs/spec_backend.md)
  - [Portable Cross-Platform Build Guide](docs/guide_portable_build.md)
  - [Testing & Verification Guide](docs/guide_testing.md)
  - [3-Stage Bootstrap & Fixed-Point Verification](docs/guide_bootstrap.md)
  - [R7RS Compliance Reference](docs/ref_r7rs_compliance.md)

---

## 1. CLI Binaries & R7RS Libraries

| Binary / Library | Role |
| :--- | :--- |
| **`bin/proteus`** | Unified meta-compiler & tiered/tracing JIT runtime driver |
| **`bin/proteus-cng`** | Symlink alias to `bin/proteus` defaulting to `--mode=cng` (in-memory compile-and-go) |
| **`bin/proteus-vm`** | Standalone 32-instruction verified bytecode VM |
| **`bin/proteus-cc`** | Native AOT C99 compiler driver |
| **`bin/proteus-cogen`** | Direct Cogen standalone compiler generator (`src/workbench/`) |
| **`(proteus synapse ...)`** | Parallel actor/channel/scheduler runtime & affine/FBIP passes (`lib/proteus/synapse/`) |
| **`(proteus axiom ...)`** | Built-in formal verification kernel, equivalence checker & tactics (`lib/proteus/axiom/`) |

---

## 2. Prerequisites & Quick Start

**Prerequisites (Linux x86-64)**: `gcc`, `binutils` (`as`, `ld`, `objcopy`, `strip`), `python3`, and optional `gosh` (Gauche, required only when bootstrapping from scratch via `--with-gosh`).

```bash
# Build unified runtime binaries (bin/proteus, bin/proteus-cng, bin/proteus-vm)
make -j4 jit cng vm

# Run 3-stage self-hosting bootstrap & verify Stage 2 == Stage 3 bit-exact fixed point
./bootstrap.sh

# Run fast verification suite
make test_fast

# Run R7RS first-class continuations & dynamic-wind tests
make test_call_cc

# Run Portable C backend tests
make test_c

# Run 42 demo (x86-64 native / C backend)
make run_42
make run_c_42
```

---

## 3. Bootstrap Seed Transparency (`bin/proteus-boot`)

Proteus currently includes a pre-built bootstrap seed (`bin/proteus-boot`, SHA-256: `8544465a3b45f1f275fdf8220baf8867a7c2fc458820bf159ed16e5a7a4d3b40`) for convenience on hosts without Gauche installed.

- **Build without trusting the pre-built seed**:
  ```bash
  rm -f bin/proteus-boot
  ./bootstrap.sh --with-gosh
  ```
- **CI Artifact & Future Removal Roadmap**: `.github/workflows/ci.yml` regenerates `proteus-boot` and `proteus-boot.sha256` from source via 3-stage fixed-point bootstrap as CI artifacts; future releases aim to remove the checked-in binary completely. See [SECURITY.md](SECURITY.md) and [docs/guide_bootstrap.md](docs/guide_bootstrap.md) for details.

---

## 4. Repository Layout

```text
proteus/
├── src/
│   ├── core/          ; Nanopass framework, SAST, pass manager, verifier, verify/
│   ├── frontends/
│   │   ├── scheme/    ; R7RS reader, macro expander, desugaring, CP0, ANF, closure conversion
│   │   └── c99/       ; C99 preprocessor, PEG parser, semantic analyzer, MIR/LIR lowering
│   ├── lir/           ; Low-level IR passes, SSA, register allocation, peephole optimizations
│   ├── backends/      ; Target codegen (common/, x86_64/, aarch64/, c/) & ELF64 assembler/linker
│   ├── jit/           ; Meta-tracing JIT, partial evaluation, virtuals, W^X code buffer
│   ├── vm/            ; Bytecode ISA, verifier, compiler, VM, and LIR reference interpreter
│   ├── driver/        ; Unified CLI drivers (proteus, proteus-cng, proteus-vm, proteus-cc) & entries/
│   ├── runtime/       ; C99 fast runtime & Synapse concurrency runtime (arena, channel, scheduler)
│   ├── axiom/         ; Built-in formal verification kernel (equiv, BV solver, symexec, audit)
│   ├── workbench/     ; Direct Cogen, dual source spans, DWARF emission, language workbench
│   └── peg/           ; PEG parser generator, direct-style emitter, fuzzer & grammars/
├── lib/               ; R7RS libraries (scheme/, srfi/, proteus/) & core/ implementations
├── tests/             ; Domain-structured test suites (c99/, r7rs/, srfi/, lir/, backend/, ...) & runners/
├── benchmarks/        ; Native AOT/JIT and concurrency benchmark suites
├── scripts/           ; Build, linting, codegen, shard runner, and cross-test helpers
├── tools/             ; Standalone developer utilities (macro loader, differential tester)
├── mk/                ; Modular Makefile definitions included by root Makefile
├── docs/              ; Specifications, guides, designs, and issue ledger (issues/closed/<bucket>/)
├── site/              ; Static GitHub Pages landing site (deployed via .github/workflows/pages.yml)
├── bin/               ; Compiled CLI binaries & bootstrap seed (bin/proteus-boot)
├── build/             ; Generated build artifacts & unified compiler (build/compiler.scm)
├── bootstrap.sh       ; 3-stage self-hosting bootstrap & fixed-point verification script
├── LICENSE            ; MIT License
├── CONTRIBUTING.md    ; Contributor workflow & quality gates
├── SECURITY.md        ; Vulnerability reporting & bootstrap seed transparency
└── Makefile           ; Thin build & test orchestration (includes mk/*.mk)
```
