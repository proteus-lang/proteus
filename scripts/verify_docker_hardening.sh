#!/usr/bin/env bash
# ============================================================================
# Proteus Container Hardening & Functional Audit (NIST SP 800-190, Issue #1399)
# Verifies both `runtime` and `vm` scratch images under strict runtime flags:
#   --read-only --cap-drop=ALL --security-opt=no-new-privileges:true
#   --network=none --pids-limit=64 --memory=256m
# ============================================================================
set -euo pipefail

RUNTIME_IMAGE="proteus:runtime"
VM_IMAGE="proteus:vm"
MAX_RUNTIME_MB=65
MAX_VM_MB=18

usage() {
  cat <<'EOF'
Usage: scripts/verify_docker_hardening.sh [options]

Options:
  --runtime-image <ref>   Docker image reference for runtime target (default: proteus:runtime)
  --vm-image <ref>        Docker image reference for vm target (default: proteus:vm)
  --max-runtime-mb <int>  Max uncompressed runtime image size in MiB (default: 65)
  --max-vm-mb <int>       Max uncompressed vm image size in MiB (default: 18)
  -h, --help              Show this help message
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --runtime-image)
      [ $# -ge 2 ] || { echo "ERROR: --runtime-image requires an argument" >&2; exit 2; }
      RUNTIME_IMAGE="$2"
      shift 2
      ;;
    --vm-image)
      [ $# -ge 2 ] || { echo "ERROR: --vm-image requires an argument" >&2; exit 2; }
      VM_IMAGE="$2"
      shift 2
      ;;
    --max-runtime-mb)
      [ $# -ge 2 ] || { echo "ERROR: --max-runtime-mb requires an argument" >&2; exit 2; }
      MAX_RUNTIME_MB="$2"
      shift 2
      ;;
    --max-vm-mb)
      [ $# -ge 2 ] || { echo "ERROR: --max-vm-mb requires an argument" >&2; exit 2; }
      MAX_VM_MB="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "${MAX_RUNTIME_MB}" in
  ''|*[!0-9]*) echo "ERROR: --max-runtime-mb must be a positive integer" >&2; exit 2 ;;
esac
case "${MAX_VM_MB}" in
  ''|*[!0-9]*) echo "ERROR: --max-vm-mb must be a positive integer" >&2; exit 2 ;;
esac

command -v docker >/dev/null 2>&1 || { echo "ERROR: docker CLI not found" >&2; exit 1; }
command -v tar >/dev/null 2>&1 || { echo "ERROR: tar not found" >&2; exit 1; }
command -v readelf >/dev/null 2>&1 || { echo "ERROR: readelf not found" >&2; exit 1; }

TMP_WORK="$(mktemp -d)"
CREATED_CONTAINERS=()
cleanup() {
  for cid in "${CREATED_CONTAINERS[@]:-}"; do
    [ -n "${cid}" ] && docker rm -f "${cid}" >/dev/null 2>&1 || true
  done
  rm -rf "${TMP_WORK}"
}
trap cleanup EXIT

HARDENED_FLAGS=(
  --rm
  --read-only
  --cap-drop=ALL
  --security-opt=no-new-privileges:true
  --network=none
  --pids-limit=64
  --memory=256m
)

PASS_COUNT=0
pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf '  [PASS %02d] %s\n' "${PASS_COUNT}" "$1"
}

fail() {
  echo "  [FAIL] $1" >&2
  exit 1
}

check_metadata_and_size() {
  local label="$1"
  local img="$2"
  local max_mb="$3"
  local max_bytes=$((max_mb * 1024 * 1024))

  local user
  user="$(docker image inspect -f '{{.Config.User}}' "${img}")"
  [ "${user}" = "65532:65532" ] || fail "${label}: expected Config.User=65532:65532, got '${user}'"
  pass "${label}: non-root numeric USER 65532:65532 verified"

  local title source_url license version
  title="$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.title"}}' "${img}")"
  source_url="$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.source"}}' "${img}")"
  license="$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.licenses"}}' "${img}")"
  version="$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.version"}}' "${img}")"
  [ -n "${title}" ] || fail "${label}: missing OCI title label"
  [ -n "${source_url}" ] || fail "${label}: missing OCI source label"
  [ "${license}" = "MIT" ] || fail "${label}: expected OCI licenses=MIT, got '${license}'"
  [ -n "${version}" ] || fail "${label}: missing OCI version label"
  pass "${label}: OCI Image Spec labels present (${title}, v${version}, ${license})"

  local size_bytes size_mb
  size_bytes="$(docker image inspect -f '{{.Size}}' "${img}")"
  size_mb=$(( (size_bytes + 1048575) / 1048576 ))
  [ "${size_bytes}" -le "${max_bytes}" ] || fail "${label}: image size ${size_bytes} B (~${size_mb} MiB) exceeds ${max_mb} MiB cap"
  pass "${label}: uncompressed size ${size_bytes} B (~${size_mb} MiB <= ${max_mb} MiB cap)"
}

audit_rootfs_tar() {
  local label="$1"
  local img="$2"
  local kind="$3"
  local listing="${TMP_WORK}/${label}_rootfs.txt"

  local cid
  cid="$(docker create "${img}")"
  CREATED_CONTAINERS+=("${cid}")
  docker export "${cid}" | tar -tvf - > "${listing}"
  docker rm -f "${cid}" >/dev/null 2>&1 || true

  # 1. Zero shells, package managers, dynamic libraries, debug artifacts, secrets
  if grep -E '(^|[[:space:]/])(bin/sh|bin/bash|bin/dash|bin/ash|bin/zsh|busybox|apt|apt-get|dpkg|apk|yum|dnf|pip3?)$' "${listing}"; then
    fail "${label}: forbidden shell or package manager found in rootfs"
  fi
  pass "${label}: zero shells and package managers in rootfs"

  if grep -E '(\.so(\.[0-9]+)*|ld-linux[^[:space:]]*|ld-musl[^[:space:]]*)[[:space:]]*$' "${listing}"; then
    fail "${label}: dynamic shared library or loader found in scratch rootfs"
  fi
  pass "${label}: zero dynamic libraries / loaders in rootfs"

  if grep -E '(\.debug|\.dwp|/\.git/|\.env([^[:space:]]*)?|\.pem|\.key|id_rsa|id_ed25519)[[:space:]]*$' "${listing}"; then
    fail "${label}: debug symbol, VCS metadata, or secret file leaked into rootfs"
  fi
  pass "${label}: zero debug symbols, VCS metadata, or secrets in rootfs"

  # 2. Zero SUID/SGID or world-writable permissions (symlinks always carry lrwxrwxrwx on Linux)
  if grep -E '^[-bcdps][rwx-]{2}[sS]|^[-bcdps][rwx-]{5}[sS]' "${listing}"; then
    fail "${label}: SUID/SGID file detected in rootfs"
  fi
  if grep -E '^[-bcdps][rwx-]{7}w' "${listing}"; then
    fail "${label}: world-writable path detected in rootfs"
  fi
  pass "${label}: zero SUID/SGID and zero world-writable paths in rootfs"

  # 3. Minimal /etc/passwd & /etc/group present
  grep -qE '[[:space:]](\./)?etc/passwd$' "${listing}" || fail "${label}: missing /etc/passwd"
  grep -qE '[[:space:]](\./)?etc/group$' "${listing}" || fail "${label}: missing /etc/group"
  pass "${label}: minimal /etc/passwd and /etc/group present"

  # 4. Strict vm target isolation (no compiler/stdlib objects/JIT binary)
  if [ "${kind}" = "vm" ]; then
    if grep -E '(proteus-modular|proteus-cng|proteus_stdlib(_gc)?\.o|usr/local/bin/proteus$)' "${listing}"; then
      fail "${label}: unexpected compiler/JIT artifact found inside vm image"
    fi
    pass "${label}: strict W^X isolation verified (proteus-vm + lib/ only)"
  fi
}

echo "=== [1/5] Metadata, Non-Root USER & Size Budget Audit ==="
check_metadata_and_size "runtime" "${RUNTIME_IMAGE}" "${MAX_RUNTIME_MB}"
check_metadata_and_size "vm" "${VM_IMAGE}" "${MAX_VM_MB}"

echo "=== [2/5] Root Filesystem Export Audit (Zero Shell/libc/Debug/SUID) ==="
audit_rootfs_tar "runtime" "${RUNTIME_IMAGE}" "runtime"
audit_rootfs_tar "vm" "${VM_IMAGE}" "vm"

echo "=== [3/5] Strict NIST SP 800-190 Sandbox Evaluation (runtime & vm) ==="
out="$(docker run "${HARDENED_FLAGS[@]}" "${RUNTIME_IMAGE}" --version)"
grep -q "Proteus" <<< "${out}" || fail "runtime --version output invalid: ${out}"
pass "runtime: --version under strict sandbox"

out="$(docker run "${HARDENED_FLAGS[@]}" "${RUNTIME_IMAGE}" -p -e '(+ 20 22)')"
[ "${out}" = "42" ] || fail "runtime -p -e expected 42, got '${out}'"
pass "runtime: -p -e '(+ 20 22)' => 42"

out="$(printf '(+ 19 23)\n' | docker run -i "${HARDENED_FLAGS[@]}" "${RUNTIME_IMAGE}" -p)"
[ "${out}" = "42" ] || fail "runtime stdin expected 42, got '${out}'"
pass "runtime: stdin evaluation => 42"

out="$(docker run "${HARDENED_FLAGS[@]}" "${RUNTIME_IMAGE}" --no-jit -p -e '(import (scheme base) (srfi 1)) (fold + 0 (list 1 2 3 4))')"
[ "${out}" = "10" ] || fail "runtime --no-jit SRFI-1 import expected 10, got '${out}'"
pass "runtime: --no-jit + (import (srfi 1)) under RO-FS => 10"

out="$(docker run "${HARDENED_FLAGS[@]}" --entrypoint /usr/local/bin/proteus-cng "${RUNTIME_IMAGE}" -p -e '(+ 20 22)')"
[ "${out}" = "42" ] || fail "runtime proteus-cng expected 42, got '${out}'"
pass "runtime: proteus-cng symlink execution => 42"

out="$(docker run "${HARDENED_FLAGS[@]}" "${VM_IMAGE}" --version)"
grep -q "Proteus" <<< "${out}" || fail "vm --version output invalid: ${out}"
pass "vm: --version under strict sandbox"

out="$(docker run "${HARDENED_FLAGS[@]}" "${VM_IMAGE}" -p -e '(+ 20 22)')"
[ "${out}" = "42" ] || fail "vm -p -e expected 42, got '${out}'"
pass "vm: -p -e '(+ 20 22)' => 42"

out="$(printf '(+ 19 23)\n' | docker run -i "${HARDENED_FLAGS[@]}" "${VM_IMAGE}" -p)"
[ "${out}" = "42" ] || fail "vm stdin expected 42, got '${out}'"
pass "vm: stdin evaluation => 42"

out="$(docker run "${HARDENED_FLAGS[@]}" "${VM_IMAGE}" -p -e '(import (scheme base) (srfi 1)) (fold + 0 (list 1 2 3 4))')"
[ "${out}" = "10" ] || fail "vm SRFI-1 import expected 10, got '${out}'"
pass "vm: (import (srfi 1)) under RO-FS => 10"

if docker run "${HARDENED_FLAGS[@]}" "${VM_IMAGE}" --fuel 200 -p -e '(let loop () (loop))' >/dev/null 2>&1; then
  fail "vm: --fuel 200 failed to halt infinite loop (CWE-400)"
fi
pass "vm: --fuel 200 cleanly halted infinite loop (CWE-400)"

echo "=== [4/5] Negative Hardening Tests (No /bin/sh & Read-Only FS Denial) ==="
for pair in "runtime:${RUNTIME_IMAGE}" "vm:${VM_IMAGE}"; do
  lbl="${pair%%:*}"
  img="${pair#*:}"
  if docker run "${HARDENED_FLAGS[@]}" --entrypoint /bin/sh "${img}" -c 'echo pwned' >/dev/null 2>&1; then
    fail "${lbl}: /bin/sh unexpectedly executed"
  fi
  pass "${lbl}: /bin/sh entrypoint rejected (absent)"

  if docker run "${HARDENED_FLAGS[@]}" "${img}" -e '(let ((p (open-output-file "/work/ro_probe.txt"))) (display "x" p) (close-output-port p))' >/dev/null 2>&1; then
    fail "${lbl}: write to /work succeeded under --read-only"
  fi
  pass "${lbl}: write to /work denied under --read-only"
done

echo "=== [5/5] Runtime E2E: examples/dsl/mini_rules/, Direct Cogen, ELF64 AOT & Self-SAST ==="
set +e
docker run "${HARDENED_FLAGS[@]}" "${RUNTIME_IMAGE}" \
  run /usr/local/share/proteus/examples/dsl/mini_rules/rules_interp.scm \
  --grammar /usr/local/share/proteus/examples/dsl/mini_rules/rules.peg \
  --input /usr/local/share/proteus/examples/dsl/mini_rules/sample.rules \
  -- 503 250 443 1
mini_rc=$?
set -e
[ "${mini_rc}" -eq 2 ] || fail "runtime mini_rules Now-stage expected exit=2, got ${mini_rc}"
pass "runtime: examples/dsl/mini_rules/ Now-stage execution => exit 2 (ALERT)"

OUT_DIR="${TMP_WORK}/aot_out"
mkdir -p "${OUT_DIR}"
chmod 0777 "${OUT_DIR}"

docker run "${HARDENED_FLAGS[@]}" \
  --tmpfs /tmp:rw,nosuid,nodev,size=64m \
  -v "${OUT_DIR}:/work:rw" \
  "${RUNTIME_IMAGE}" \
  cogen /usr/local/share/proteus/examples/dsl/mini_rules/rules_interp.scm \
  --grammar /usr/local/share/proteus/examples/dsl/mini_rules/rules.peg \
  --input /usr/local/share/proteus/examples/dsl/mini_rules/sample.rules \
  -o /work/mini_rules_compiled.scm >/dev/null
[ -s "${OUT_DIR}/mini_rules_compiled.scm" ] || fail "runtime cogen produced empty residual file"
pass "runtime: Direct Cogen emitted residual /work/mini_rules_compiled.scm"

docker run "${HARDENED_FLAGS[@]}" \
  --tmpfs /tmp:rw,nosuid,nodev,size=64m \
  -v "${OUT_DIR}:/work:rw" \
  "${RUNTIME_IMAGE}" \
  build --target=elf /work/mini_rules_compiled.scm -o /work/mini_rules_bin >/dev/null
[ -x "${OUT_DIR}/mini_rules_bin" ] || fail "runtime build --target=elf did not produce executable binary"
elf_hdr="$(readelf -h "${OUT_DIR}/mini_rules_bin")"
grep -q 'ELF64' <<< "${elf_hdr}" || fail "emitted binary is not ELF64"
elf_phdrs="$(readelf -lW "${OUT_DIR}/mini_rules_bin")"
if grep -qE '^[[:space:]]*(INTERP|DYNAMIC)[[:space:]]' <<< "${elf_phdrs}"; then
  fail "emitted ELF64 binary is not static Zero-libc"
fi
set +e
"${OUT_DIR}/mini_rules_bin" 503 250 443 1; rc_alert=$?
"${OUT_DIR}/mini_rules_bin" 200 50 22 1;   rc_drop=$?
"${OUT_DIR}/mini_rules_bin" 200 50 443 1;  rc_allow=$?
set -e
[ "${rc_alert}" -eq 2 ] && [ "${rc_drop}" -eq 1 ] && [ "${rc_allow}" -eq 0 ] || \
  fail "emitted ELF64 exit codes mismatch (alert=${rc_alert}, drop=${rc_drop}, allow=${rc_allow})"
pass "runtime: Zero-libc ELF64 AOT binary built & verified (ALERT=2, DROP=1, ALLOW=0)"

printf '(define (add1 x) (+ x 1))\n(add1 41)\n' > "${OUT_DIR}/clean_verify.scm"
chmod 0444 "${OUT_DIR}/clean_verify.scm"
docker run "${HARDENED_FLAGS[@]}" \
  -v "${OUT_DIR}:/work:ro" \
  "${RUNTIME_IMAGE}" \
  verify --audit-only /work/clean_verify.scm >/dev/null
pass "runtime: proteus verify --audit-only succeeded under RO-FS"

if [ -f Dockerfile ]; then
  if grep -nE '<<<' Dockerfile; then
    fail "Dockerfile contains non-POSIX here-string '<<<' (Hadolint SC3011)"
  fi
  pass "Dockerfile: zero non-POSIX '<<<' here-strings (Hadolint SC3011)"
fi

echo "============================================================================"
echo "[PASS] All ${PASS_COUNT} NIST SP 800-190 container hardening & E2E checks passed!"
echo "============================================================================"
