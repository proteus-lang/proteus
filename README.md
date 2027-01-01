# Proteus

**Proteus** is a self-hosting, homoiconic **Verified Meta-Compiler & Language Workbench** (`https://proteus-lang.org` / `https://github.com/proteus-lang/proteus`). Built around a single S-expression core, Proteus turns declarative PEG grammars and stage-polymorphic evaluators (`Now` / `Later`) into **Zero-libc AOT native ELF64 binaries**, **portable C99 code**, and **verified concurrent runtimes** — with zero external LLVM/Z3/Lean dependencies.

```text
PEG + Staged Evaluator  →  Direct Cogen  →  Nanopass + Axiom  →  Zero-libc ELF / C99 / Synapse
```

- **License**: [MIT License](LICENSE)
- **Website**: https://proteus-lang.org
- **Repository**: https://github.com/proteus-lang/proteus
- **Start Here**: [30-Min Verified DSL Tutorial (`guide_dsl_workbench.md`)](docs/guide_dsl_workbench.md) | [Flagship Example (`examples/dsl/mini_rules/`)](examples/dsl/mini_rules/) | [Verified Manifest (`VERIFIED_MANIFEST.md`)](benchmarks/VERIFIED_MANIFEST.md)
- **Contributing / Security**: [CONTRIBUTING.md](CONTRIBUTING.md) | [SECURITY.md](SECURITY.md)
- **Technical Reference**: [docs/README.md](docs/README.md) | [Document Ledger (MNG-01)](docs/processes/MNG-01-document_ledger.md)
  - [Verified Language Workbench Architecture (`DSN-33-25`)](docs/designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [Pipeline & Nanopass Architecture](docs/spec_pipeline.md) | [Nanopass Language Spec](docs/spec_nanopass.md) | [Canonical LIR Spec](docs/spec_lir.md)
  - [First-Class Continuations & `dynamic-wind`](docs/spec_continuations_and_unwind.md) | [GC & Memory Model](docs/spec_gc_and_memory.md) | [Backend & Codegen](docs/spec_backend.md)
  - [3-Stage Bootstrap](docs/guide_bootstrap.md) | [Testing Guide](docs/guide_testing.md) | [Portable Build](docs/guide_portable_build.md) | [R7RS Compliance](docs/ref_r7rs_compliance.md)

---

## 1. 60-Second Language Workbench Demo (`examples/dsl/mini_rules/`)

Define an HTTP/TCP integer packet-filter rule language in ~20 lines of PEG and ~40 lines of staged evaluator, collapse the interpreter via Direct Cogen, and emit a standalone Zero-libc ELF64 binary (exit codes: `0 = ALLOW`, `1 = DROP`, `2 = ALERT`):

```bash
# 1. Interpret at Now stage (expected exit=2 ALERT)
./bin/proteus run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -- 503 250 443 1; echo "Now exit=$?"

# 2. Derive Tower-Collapsed residual code via Direct Cogen (1st Futamura)
./bin/proteus cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -o build/mini_rules_compiled.scm

# 3. Compile to standalone Zero-libc ELF64 & execute
./bin/proteus build build/mini_rules_compiled.scm -o build/mini_rules_bin
./build/mini_rules_bin 503 250 443 1; echo "ALERT=$?"   # 2
./build/mini_rules_bin 200 50 22 1;   echo "DROP=$?"    # 1
./build/mini_rules_bin 200 50 443 1;  echo "ALLOW=$?"   # 0
```

See [docs/guide_dsl_workbench.md](docs/guide_dsl_workbench.md) for the full 30-minute walkthrough and [src/workbench/examples/cti_ql.scm](src/workbench/examples/cti_ql.scm) for an advanced example.

---

## 2. Unified `proteus` CLI & Core Libraries

| Command / Library | Role |
| :--- | :--- |
| **`proteus run [opts] <file>`** | Execute Scheme / DSL evaluators (default tiered JIT/VM/CNG) |
| **`proteus build [opts] <file> -o <out>`** | Compile Scheme / LIR to standalone Zero-libc ELF64 (default `--target=elf`) |
| **`proteus cogen [opts]`** | Direct Cogen: derive specialized residual code (1st Futamura) or compiler CLI (2nd) |
| **`proteus verify [opts]`** | Run Self-SAST / Axiom equivalence / proof verification gates |
| **`proteus cc [opts]`** | Native AOT C99 compiler (`proteus-cc`) |
| **`proteus export [opts]`** | Export portable C99 artifacts (default `--target=c`) |
| **`(proteus workbench)`** | Stage-polymorphic `Now`/`Later` primitives, guest frames, PEG & dual-span diagnostics |
| **`(proteus axiom ...)`** | Built-in formal verification kernel, BV solver, equivalence checker & zero-byte theorem erasure |
| **`(proteus synapse ...)`** | Parallel actor/channel/scheduler runtime & affine/FBIP passes |

*Backward Compatibility*: Individual binaries (`bin/proteus-cng`, `bin/proteus-vm`, `bin/proteus-cc`, `bin/proteus-cogen`, `build/proteus-modular`) and direct flags (`proteus -e '...'`) remain 100% supported.

---

## 3. Proven Foundation (Verified Evidence)

All headline reliability and performance claims are tracked with reproduction commands in [benchmarks/VERIFIED_MANIFEST.md](benchmarks/VERIFIED_MANIFEST.md) and checked by `python3 scripts/verify_public_claims.py --check`.

| Metric | Verified Result | Source / Reproduction |
| :--- | :--- | :--- |
| **R7RS-small Conformance** | **923 / 923 PASS** (JIT / CNG / Pure-AOT / VM) | `make test_r7rs_jit_cng` |
| **3-Stage Self-Hosting** | **`Stage 2 == Stage 3` bit-exact** (14 modules + stdlib + ELF) | `./bootstrap.sh` |
| **Real-World C99 (`proteus-cc`)** | Unmodified **Lua 5.4.7 (33 TUs) + musl-1.2.5** → `393,768 B` static ELF (`all.lua` 171/171 & `big.lua` PASS) | `benchmarks/BASELINE.md` §16 / `make test_lua_e2e` |
| **Zero-libc AOT ELF** | **`11,400 B`** freestanding x86-64 ELF (`fib(30)` `1.81 ms`, `loop(10M)` `0.31 ms`) | `benchmarks/baselines/latest.json` |
| **Synapse Concurrency** | **`3.61M tasks/s`**, **`14.97M msgs/s`** AOT channel throughput (`66 ns/pair`) | `docs/benchmarks/concurrency_evaluation.md` |

---

## 4. Prerequisites, Build & Bootstrap Seed Transparency (`bin/proteus-boot`)

**Prerequisites (Linux x86-64)**: `gcc`, `binutils` (`as`, `ld`, `objcopy`, `strip`), `python3`, and optional `gosh` (Gauche, required only when bootstrapping from scratch via `--with-gosh`).

```bash
make -j4 jit cng vm        # Build bin/proteus, bin/proteus-cng, bin/proteus-vm
./bootstrap.sh             # 3-stage self-hosting fixed-point verification (Stage 2 == Stage 3)
make test_mini_rules_e2e   # Verify mini_rules DSL workflow & unified CLI parity
make test_fast             # Run fast verification suite
make verify_public_claims  # Verify published hashes, metrics, and relative links
```

Proteus currently includes a pre-built bootstrap seed (`bin/proteus-boot`, SHA-256: `d6057839a31cbbe38f1409a89e1bbb7c8ff23ec44898dcf10d983938e06006d5`) for convenience on hosts without Gauche installed.

- **Build without trusting the pre-built seed**:
  ```bash
  rm -f bin/proteus-boot
  ./bootstrap.sh --with-gosh
  ```
- **CI Artifact & Future Removal Roadmap**: `.github/workflows/ci.yml` regenerates `proteus-boot` and `proteus-boot.sha256` from source via 3-stage fixed-point bootstrap as CI artifacts; future releases aim to remove the checked-in binary completely. See [SECURITY.md](SECURITY.md), [benchmarks/VERIFIED_MANIFEST.md](benchmarks/VERIFIED_MANIFEST.md), and [docs/guide_bootstrap.md](docs/guide_bootstrap.md).

---

## 5. Try Instantly with Standalone `docker` (`FROM scratch`, NIST SP 800-190)

Because Proteus produces Zero-libc statically linked ELF64 binaries, both container targets in [Dockerfile](Dockerfile) run directly on **`FROM scratch`** with zero OS packages, zero libc, zero shell (`/bin/sh`), and non-root numeric `USER 65532:65532` (no `compose.yaml` required):

- **`runtime` (default)**: `proteus`, `proteus-cng`, `proteus-modular`, `lib/`, prebuilt stdlib `.o`, and `examples/` (Scheme evaluation, Direct Cogen, Zero-libc ELF64 AOT build, Self-SAST).
- **`vm` (strict W^X)**: `proteus-vm` + `lib/` only (pure bytecode VM with zero `PROT_EXEC` JIT memory).

```bash
# Build images (linux/amd64; optional --build-arg PROTEUS_BOOTSTRAP_FROM_GOSH=1 for zero-trust Gauche rebuild)
docker build -t proteus:runtime .
docker build --target vm -t proteus:vm .

# Evaluate Scheme / stdin under strict NIST SP 800-190 sandbox flags
docker run --rm --read-only --cap-drop=ALL --security-opt=no-new-privileges:true \
  --network=none --pids-limit=64 --memory=256m \
  proteus:runtime -p -e '(+ 20 22)'

printf '(import (scheme base) (srfi 1)) (fold + 0 (list 1 2 3 4))\n' | \
  docker run --rm -i --read-only --cap-drop=ALL --security-opt=no-new-privileges:true \
    --network=none --pids-limit=64 --memory=256m \
    proteus:vm -p

# Run flagship examples/dsl/mini_rules/ at Now stage (expected exit=2 ALERT)
docker run --rm --read-only --cap-drop=ALL --security-opt=no-new-privileges:true \
  --network=none --pids-limit=64 --memory=256m \
  proteus:runtime run /usr/local/share/proteus/examples/dsl/mini_rules/rules_interp.scm \
    --grammar /usr/local/share/proteus/examples/dsl/mini_rules/rules.peg \
    --input /usr/local/share/proteus/examples/dsl/mini_rules/sample.rules \
    -- 503 250 443 1; echo "Now exit=$?"

# Emit a standalone Zero-libc ELF64 binary into a mounted scratch directory
mkdir -p out && chmod 0777 out
docker run --rm --read-only --cap-drop=ALL --security-opt=no-new-privileges:true \
  --network=none --pids-limit=64 --memory=256m \
  --tmpfs /tmp:rw,nosuid,nodev,size=64m -v "$PWD/out:/work:rw" \
  proteus:runtime build --target=elf -e '(display "hello from scratch ELF\n")' -o /work/hello
./out/hello

# Run full container hardening & E2E audit suite (also enforced in CI via .github/workflows/container.yml)
bash scripts/verify_docker_hardening.sh --runtime-image proteus:runtime --vm-image proteus:vm
```

See [Dockerfile](Dockerfile), [.dockerignore](.dockerignore), [scripts/verify_docker_hardening.sh](scripts/verify_docker_hardening.sh), and [.github/workflows/container.yml](.github/workflows/container.yml) for details.

---

## 6. Repository Layout

```text
proteus/
├── src/               ; Compiler, frontends (scheme/, c99/), lir/, backends/, jit/, vm/, driver/, runtime/, axiom/, workbench/, peg/
├── lib/               ; R7RS libraries (scheme/, srfi/, proteus/{workbench,axiom,synapse,net}/) & core/
├── examples/          ; Flagship DSL tutorial (dsl/mini_rules/) & TCP/HTTP Dual Execution servers (tcp/, http/)
├── tests/             ; Domain-structured test suites (workbench/, axiom/, c99/, r7rs/, srfi/, lir/, backend/, ...) & runners/
├── benchmarks/        ; VERIFIED_MANIFEST.md, BASELINE.md, baselines/latest.json & benchmark harnesses
├── scripts/           ; verify_public_claims.py, verify_pages_site.py, verify_docker_hardening.sh, lint_sexpr.scm & helpers
├── tools/             ; Standalone developer utilities (macro loader, differential tester)
├── mk/                ; Modular Makefile definitions included by root Makefile
├── docs/              ; Specifications, guide_dsl_workbench.md, DSN-33-25, MNG-01, and issue ledger
├── site/              ; Static GitHub Pages landing site (deployed via .github/workflows/pages.yml)
├── bin/               ; Compiled CLI binaries & bootstrap seed (bin/proteus-boot)
├── build/             ; Generated build artifacts & unified compiler (build/compiler.scm)
├── Dockerfile         ; NIST SP 800-190 multi-stage FROM scratch container build (runtime / vm)
├── .dockerignore      ; Strict whitelist build context filter
├── bootstrap.sh       ; 3-stage self-hosting bootstrap & fixed-point verification script
├── LICENSE            ; MIT License
├── CONTRIBUTING.md    ; Contributor workflow & quality gates
├── SECURITY.md        ; Vulnerability reporting & bootstrap seed transparency
└── Makefile           ; Thin build & test orchestration (includes mk/*.mk)
```
