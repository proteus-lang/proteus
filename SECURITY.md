# Security Policy & Bootstrap Seed Transparency

## 1. Reporting a Vulnerability

If you discover a security vulnerability in **Proteus** (compiler, JIT/VM/CNG runtime, C99 frontend, Axiom kernel, or build/benchmark tooling), please report it responsibly without disclosing exploit details publicly:

- Open a **GitHub Security Advisory** (Private Vulnerability Reporting) on the repository, or contact the maintainer directly.
- Please include reproduction steps, affected version/commit, and expected vs actual behavior.

---

## 2. Bootstrap Seed Transparency (`bin/proteus-boot`)

Because Proteus is a self-hosting compiler, the repository currently includes a pre-built x86-64 ELF bootstrap seed at `bin/proteus-boot` so contributors can run 3-stage builds quickly without requiring an external host Scheme interpreter.

- **Tracked Seed SHA-256 (`bin/proteus-boot`)**:
  ```text
  1d5d33f83246b20458232a70411141a3dc87d3db916806c49677107921425ea0  bin/proteus-boot
  ```
  Verified continuously against [benchmarks/VERIFIED_MANIFEST.md](benchmarks/VERIFIED_MANIFEST.md) via `python3 scripts/verify_public_claims.py --check`.

### Zero-Trust Rebuild From Source (Without Using `bin/proteus-boot`)

Anyone auditing or building from pure source without trusting `bin/proteus-boot` can remove the seed binary and bootstrap from scratch using Gauche (`gosh`):

```bash
rm -f bin/proteus-boot
./bootstrap.sh --with-gosh
```

This runs Stage 0 under Gauche and verifies that Stage 2 and Stage 3 self-compiled outputs converge to bit-identical SHA-256 fixed points (`stage2-modular == stage3-modular`).

### CI Artifact Transition Roadmap

- [ci.yml](.github/workflows/ci.yml) runs `./bootstrap.sh`, verifies the Stage 2 == Stage 3 bit-exact fixed point on every push and pull request, and publishes the resulting `proteus-boot` binary together with `proteus-boot.sha256` as a verifiable GitHub Actions artifact (`proteus-boot-linux-x86_64`).
- In a future release milestone, the pre-built binary will be removed from Git tracking and distributed strictly through reproducible CI / release artifacts.

---

## 3. Built-In Compiler & Runtime Defenses

- **W^X Memory Protection**: JIT / CNG executable code slabs transition through write-then-execute protection rather than permanent RWX mappings.
- **Self-SAST / DAST & Axiom Verification**: Built-in static/dynamic analysis (`src/core/sast.scm`), hardened C99 emission, and TCB-separated formal proof checking (`src/axiom/`).
- **Resource & Path Boundary Guards**: File-size limits, recursion/fuel limits, division-by-zero checks, and repository-root path validation (`CWE-22` / `CWE-369` / `CWE-400`).
