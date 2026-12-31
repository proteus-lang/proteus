#!/usr/bin/env bash
# ==============================================================================
# Regression Test Suite for scripts/lint_dockerfile.sh (Issue #1423)
# Verifies positive checks on real Dockerfile & workflows, plus negative
# cases for SC3011, SC3045, SC3010, SC3020, DL3006, DL3002, /bin/sh -n,
# invalid workflow YAML, and missing timeout-minutes.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
LINTER="${ROOT_DIR}/scripts/lint_dockerfile.sh"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_test_lint_df.XXXXXX")"
trap 'rm -rf "${TMP_DIR}"' EXIT

PASS=0
TOTAL=0

expect_pass() {
  local name="$1"
  shift
  TOTAL=$((TOTAL + 1))
  if "$@" >/dev/null 2>&1; then
    echo "  [PASS] ${name}"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] ${name} (expected exit 0)" >&2
    exit 1
  fi
}

expect_fail_pattern() {
  local name="$1"
  local pattern="$2"
  shift 2
  TOTAL=$((TOTAL + 1))
  local out
  set +e
  out="$("$@" 2>&1)"
  local rc=$?
  set -e
  if [ "${rc}" -eq 0 ]; then
    echo "  [FAIL] ${name} (expected non-zero exit, got 0)" >&2
    exit 1
  fi
  if ! printf '%s\n' "${out}" | grep -qE "${pattern}"; then
    echo "  [FAIL] ${name} (missing pattern '${pattern}' in output):" >&2
    printf '%s\n' "${out}" >&2
    exit 1
  fi
  echo "  [PASS] ${name}"
  PASS=$((PASS + 1))
}

echo "=== [test_lint_dockerfile] Verifying Issue #1423 ==="

# 1. Positive test on repository Dockerfile and workflows
expect_pass "real Dockerfile + workflows pass" \
  bash "${LINTER}" --dockerfile "${ROOT_DIR}/Dockerfile" --workflows-dir "${ROOT_DIR}/.github/workflows"

# Base valid Dockerfile template for synthetic negative tests
write_valid_df() {
  local path="$1"
  local run_body="$2"
  cat > "${path}" <<EOF
FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09 AS builder
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
RUN ${run_body}
FROM scratch AS runtime
USER 65532:65532
ENTRYPOINT ["/app"]
EOF
}

# 2. SC3011 (here-string <<<)
write_valid_df "${TMP_DIR}/sc3011.df" 'grep -q ok <<< "ok"'
expect_fail_pattern "rejects SC3011 (<<<)" "SC3011" \
  bash "${LINTER}" --dockerfile "${TMP_DIR}/sc3011.df" --skip-workflows --no-external

# 3. SC3045 (read -d)
write_valid_df "${TMP_DIR}/sc3045.df" "find . -type f -print0 | while IFS= read -r -d '' f; do echo \"\$f\"; done"
expect_fail_pattern "rejects SC3045 (read -d)" "SC3045" \
  bash "${LINTER}" --dockerfile "${TMP_DIR}/sc3045.df" --skip-workflows --no-external

# 4. SC3010 ([[ extended test)
write_valid_df "${TMP_DIR}/sc3010.df" 'if [[ -f foo ]]; then printf "ok\n"; fi'
expect_fail_pattern "rejects SC3010 ([[ test)" "SC3010" \
  bash "${LINTER}" --dockerfile "${TMP_DIR}/sc3010.df" --skip-workflows --no-external

# 5. SC3020 (&> redirect)
write_valid_df "${TMP_DIR}/sc3020.df" 'true &> /dev/null'
expect_fail_pattern "rejects SC3020 (&> redirect)" "SC3020" \
  bash "${LINTER}" --dockerfile "${TMP_DIR}/sc3020.df" --skip-workflows --no-external

# 6. DL3006 (unpinned FROM)
cat > "${TMP_DIR}/dl3006.df" <<'EOF'
FROM ubuntu:24.04 AS builder
RUN printf "ok\n"
FROM scratch AS runtime
USER 65532:65532
EOF
expect_fail_pattern "rejects DL3006 (unpinned FROM)" "DL3006" \
  bash "${LINTER}" --dockerfile "${TMP_DIR}/dl3006.df" --skip-workflows --no-external

# 7. DL3002 (missing non-root numeric USER in final stage)
cat > "${TMP_DIR}/dl3002.df" <<'EOF'
FROM scratch AS runtime
ENTRYPOINT ["/app"]
EOF
expect_fail_pattern "rejects DL3002 (missing non-root USER)" "DL3002" \
  bash "${LINTER}" --dockerfile "${TMP_DIR}/dl3002.df" --skip-workflows --no-external

# 8. /bin/sh -n syntax error in RUN
write_valid_df "${TMP_DIR}/syntax.df" 'if true; then printf "unclosed\n"'
expect_fail_pattern "rejects /bin/sh -n syntax error" "syntax error" \
  bash "${LINTER}" --dockerfile "${TMP_DIR}/syntax.df" --skip-workflows --no-external

# 9. Positive POSIX regex class [[:space:]] must NOT trigger SC3010
write_valid_df "${TMP_DIR}/posix_class.df" 'printf "a b\n" | grep -qE "[[:space:]]+b"'
expect_pass "allows [[:space:]] regex class without SC3010 false positive" \
  bash "${LINTER}" --dockerfile "${TMP_DIR}/posix_class.df" --skip-workflows --no-external

# 10. Workflow YAML checks (when PyYAML is installed)
if command -v python3 >/dev/null 2>&1 && python3 -c "import yaml" >/dev/null 2>&1; then
  mkdir -p "${TMP_DIR}/wf_bad_yaml"
  printf 'name: bad\njobs: [unclosed\n' > "${TMP_DIR}/wf_bad_yaml/bad.yml"
  expect_fail_pattern "rejects invalid workflow YAML" "invalid YAML" \
    bash "${LINTER}" --dockerfile "${ROOT_DIR}/Dockerfile" --workflows-dir "${TMP_DIR}/wf_bad_yaml" --no-external

  mkdir -p "${TMP_DIR}/wf_no_timeout"
  cat > "${TMP_DIR}/wf_no_timeout/no_tm.yml" <<'EOF'
name: no-timeout
jobs:
  build:
    runs-on: ubuntu-24.04
    steps:
      - run: echo ok
EOF
  expect_fail_pattern "rejects workflow job missing timeout-minutes" "timeout-minutes" \
    bash "${LINTER}" --dockerfile "${ROOT_DIR}/Dockerfile" --workflows-dir "${TMP_DIR}/wf_no_timeout" --no-external
fi

echo "=== [PASS] test_lint_dockerfile: ${PASS}/${TOTAL} checks passed ==="
