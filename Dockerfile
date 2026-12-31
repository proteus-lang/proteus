# syntax=docker/dockerfile:1
# ============================================================================
# Proteus Minimal Zero-libc Scratch Container Images (NIST SP 800-190)
# Targets (linux/amd64):
#   - vm      : Pure bytecode VM (proteus-vm + lib/), strict W^X (zero PROT_EXEC)
#   - runtime : Default full CLI (proteus / proteus-cng / proteus-modular +
#               lib/ + stdlib .o + examples/) on FROM scratch
# ============================================================================

# Pinned Ubuntu 24.04 LTS multi-arch index digest (linux/amd64 manifest:
# sha256:2cdbdced2e493da98397988c0b9d4da21e8d4e4294a9bda51ee17d2df95e246a).
# Proteus native ELF64 bootstrap and runtime targets linux/amd64.
# hadolint ignore=DL3029
FROM --platform=linux/amd64 ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09 AS builder

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]

ARG DEBIAN_FRONTEND=noninteractive
ARG PROTEUS_BOOTSTRAP_FROM_GOSH=0
ARG PROTEUS_LIB_PROFILE=standard
ARG GAUCHE_TARBALL_URL=https://github.com/practical-scheme/setup-gauche-binary/releases/download/v1/gauche-binary-ubuntu-latest.tar.gz
ARG GAUCHE_TARBALL_SHA256=c781fee5210d851723a79b2aab6629351e638d24ea171c36387a781f9f705dd8

# Ephemeral builder stage only: zero Ubuntu packages are copied into FROM scratch.
# Default build (PROTEUS_BOOTSTRAP_FROM_GOSH=0) requires zero Gauche and zero external downloads.
# hadolint ignore=DL3008
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      binutils \
      gcc \
      make \
      python3 && \
    if [ "${PROTEUS_BOOTSTRAP_FROM_GOSH}" = "1" ]; then \
      apt-get install -y --no-install-recommends ca-certificates curl && \
      curl -fsSL "${GAUCHE_TARBALL_URL}" -o /tmp/gauche.tar.gz && \
      printf '%s  /tmp/gauche.tar.gz\n' "${GAUCHE_TARBALL_SHA256}" | sha256sum -c - && \
      tar -xzf /tmp/gauche.tar.gz -C / && \
      rm -f /tmp/gauche.tar.gz; \
    fi && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /src

COPY LICENSE Makefile SECURITY.md bootstrap.sh ./
COPY mk/ ./mk/
COPY src/ ./src/
COPY lib/ ./lib/
COPY scripts/ ./scripts/
COPY examples/ ./examples/
COPY bin/proteus-boot ./bin/proteus-boot

# Verify bootstrap seed integrity against SECURITY.md (or perform optional
# zero-trust Gauche 3-stage bootstrap), build static binaries, strip symbols,
# enforce ELF hardening invariants, and assemble minimal read-only rootfs trees.
RUN if [ "${PROTEUS_BOOTSTRAP_FROM_GOSH}" = "1" ]; then \
      rm -f bin/proteus-boot && \
      BOOTSTRAP_SKIP_DAST=1 ./bootstrap.sh --with-gosh; \
    else \
      seed_line="$(grep -E '^[[:space:]]*[0-9a-f]{64}[[:space:]]+bin/proteus-boot$' SECURITY.md)" && \
      test "$(printf '%s\n' "${seed_line}" | wc -l)" -eq 1 && \
      printf '%s\n' "${seed_line}" | sha256sum -c -; \
    fi && \
    make -j"$(nproc)" USE_GOSH=0 PROTEUS_LIB_PROFILE="${PROTEUS_LIB_PROFILE}" \
      build/proteus-modular \
      build/proteus_stdlib_gc.o \
      build/proteus_stdlib.o \
      jit cng vm && \
    install -d \
      /out-vm/etc \
      /out-vm/tmp \
      /out-vm/work \
      /out-vm/usr/local/bin \
      /out-vm/usr/local/lib/proteus \
      /out-vm/usr/local/share/licenses/proteus \
      /out-runtime/etc \
      /out-runtime/tmp \
      /out-runtime/work \
      /out-runtime/usr/local/bin \
      /out-runtime/usr/local/lib/proteus \
      /out-runtime/usr/local/share/licenses/proteus \
      /out-runtime/usr/local/share/proteus/examples && \
    printf 'proteus:x:65532:65532:Proteus Non-Root:/nonexistent:/sbin/nologin\n' > /out-vm/etc/passwd && \
    printf 'proteus:x:65532:\n' > /out-vm/etc/group && \
    chmod 0444 /out-vm/etc/passwd /out-vm/etc/group && \
    cp -p /out-vm/etc/passwd /out-runtime/etc/passwd && \
    cp -p /out-vm/etc/group /out-runtime/etc/group && \
    install -m 0555 bin/proteus-vm /out-vm/usr/local/bin/proteus-vm && \
    install -m 0555 bin/proteus /out-runtime/usr/local/bin/proteus && \
    ln -s proteus /out-runtime/usr/local/bin/proteus-cng && \
    install -m 0555 build/proteus-modular /out-runtime/usr/local/bin/proteus-modular && \
    install -m 0444 build/proteus_stdlib_gc.o /out-runtime/usr/local/lib/proteus/proteus_stdlib_gc.o && \
    install -m 0444 build/proteus_stdlib.o /out-runtime/usr/local/lib/proteus/proteus_stdlib.o && \
    install -m 0444 LICENSE /out-vm/usr/local/share/licenses/proteus/LICENSE && \
    install -m 0444 LICENSE /out-runtime/usr/local/share/licenses/proteus/LICENSE && \
    find lib -type f \( -name '*.sld' -o -name '*.scm' \) -print0 | while IFS= read -r -d '' f; do \
      rel="${f#lib/}"; \
      install -D -m 0444 "${f}" "/out-vm/usr/local/lib/proteus/${rel}"; \
      install -D -m 0444 "${f}" "/out-runtime/usr/local/lib/proteus/${rel}"; \
    done && \
    find examples -type f -print0 | while IFS= read -r -d '' f; do \
      rel="${f#examples/}"; \
      install -D -m 0444 "${f}" "/out-runtime/usr/local/share/proteus/examples/${rel}"; \
    done && \
    for bin in \
      /out-vm/usr/local/bin/proteus-vm \
      /out-runtime/usr/local/bin/proteus \
      /out-runtime/usr/local/bin/proteus-modular; do \
      sections="$(readelf -SW "${bin}" 2>/dev/null || true)"; \
      if printf '%s\n' "${sections}" | grep -qE '[[:space:]]\.(symtab|debug_[^[:space:]]*)[[:space:]]'; then \
        chmod 0755 "${bin}"; \
        strip --strip-all "${bin}"; \
        chmod 0555 "${bin}"; \
        sections="$(readelf -SW "${bin}" 2>/dev/null || true)"; \
      fi; \
      if printf '%s\n' "${sections}" | grep -qE '[[:space:]]\.gnu_debuglink[[:space:]]'; then \
        chmod 0755 "${bin}"; \
        objcopy --remove-section=.gnu_debuglink "${bin}"; \
        chmod 0555 "${bin}"; \
        sections="$(readelf -SW "${bin}" 2>/dev/null || true)"; \
      fi; \
      if printf '%s\n' "${sections}" | grep -qE '[[:space:]]\.(symtab|debug_[^[:space:]]*|gnu_debuglink)[[:space:]]'; then \
        echo "ERROR: symtab/debug/debuglink section remains in ${bin}" >&2; \
        exit 1; \
      fi; \
      phdrs="$(readelf -lW "${bin}")"; \
      if printf '%s\n' "${phdrs}" | grep -qE '^[[:space:]]*(INTERP|DYNAMIC)[[:space:]]'; then \
        echo "ERROR: dynamic loader or dynamic section found in ${bin}" >&2; \
        exit 1; \
      fi; \
      if printf '%s\n' "${phdrs}" | grep -qE '^[[:space:]]*GNU_STACK[[:space:]].*[[:space:]]RWE([[:space:]]|$)'; then \
        echo "ERROR: executable GNU_STACK found in ${bin}" >&2; \
        exit 1; \
      fi; \
    done && \
    find /out-vm /out-runtime -mindepth 1 -type d -exec chmod 0555 {} + && \
    test -z "$(find /out-vm /out-runtime \( -perm /6000 -o -perm -0002 -o -name '*.debug' \) ! -type l)"

# ============================================================================
# Stage 2: vm — Ultra-Minimal Pure Bytecode VM (Strict W^X, zero PROT_EXEC)
# ============================================================================
# hadolint ignore=DL3029
FROM --platform=linux/amd64 scratch AS vm

ARG VERSION=2.0.0
ARG VCS_REF=unknown
ARG BUILD_DATE=unknown

LABEL org.opencontainers.image.title="Proteus Bytecode VM" \
      org.opencontainers.image.description="Minimal NIST SP 800-190 scratch container running Proteus pure bytecode VM (Zero-libc, strict W^X)" \
      org.opencontainers.image.url="https://proteus-lang.org" \
      org.opencontainers.image.source="https://github.com/proteus-lang/proteus" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.created="${BUILD_DATE}"

COPY --from=builder /out-vm/ /

ENV PATH="/usr/local/bin" \
    PROTEUS_PREFIX="/usr/local" \
    PROTEUS_LIB_PATH="/usr/local/lib/proteus"

USER 65532:65532
WORKDIR /work

ENTRYPOINT ["/usr/local/bin/proteus-vm"]
CMD ["--help"]

# ============================================================================
# Stage 3: runtime (Default) — Full Standalone Proteus CLI on FROM scratch
# ============================================================================
# hadolint ignore=DL3029
FROM --platform=linux/amd64 scratch AS runtime

ARG VERSION=2.0.0
ARG VCS_REF=unknown
ARG BUILD_DATE=unknown

LABEL org.opencontainers.image.title="Proteus Runtime" \
      org.opencontainers.image.description="Minimal NIST SP 800-190 scratch container for Proteus Scheme, Direct Cogen, Zero-libc ELF64 AOT, and Self-SAST" \
      org.opencontainers.image.url="https://proteus-lang.org" \
      org.opencontainers.image.source="https://github.com/proteus-lang/proteus" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.created="${BUILD_DATE}"

COPY --from=builder /out-runtime/ /

ENV PATH="/usr/local/bin" \
    PROTEUS_PREFIX="/usr/local" \
    PROTEUS_LIB_PATH="/usr/local/lib/proteus" \
    PROTEUS_STDLIB_GC="/usr/local/lib/proteus/proteus_stdlib_gc.o" \
    PROTEUS_STDLIB="/usr/local/lib/proteus/proteus_stdlib.o" \
    PROTEUS_STDLIB_MACROS="/usr/local/lib/proteus/core/stdlib_macros.scm" \
    PROTEUS_BUILD_CACHE_DIR="/tmp/.proteus-build-cache"

USER 65532:65532
WORKDIR /work

ENTRYPOINT ["/usr/local/bin/proteus"]
CMD ["--help"]
