#!/usr/bin/env bash
# ==============================================================================
# Proteus Dockerfile POSIX-sh / Hadolint-Parity & Workflow YAML Auditor (#1423)
#
# Checks:
#   1. Extracts every Dockerfile RUN instruction (handling line continuations)
#      and verifies POSIX syntax via `/bin/sh -n`.
#   2. Detects common ShellCheck POSIX-sh bashisms (SC3011, SC3045, SC3010,
#      SC3020, SC3037, SC3040, SC3046, SC2112, SC3001).
#   3. Checks structural Hadolint rules (DL3006, DL3015, DL3009, DL4006, DL3002).
#   4. Runs `hadolint` and `shellcheck -s sh` automatically when installed
#      (unless --no-external is given).
#   5. Validates `.github/workflows/*.yml` YAML syntax and positive integer
#      `timeout-minutes` on every job (CWE-400) when PyYAML is available.
# ==============================================================================
set -euo pipefail

DOCKERFILE="Dockerfile"
WORKFLOWS_DIR=".github/workflows"
SKIP_WORKFLOWS=0
NO_EXTERNAL=0

usage() {
  cat <<'EOF'
Usage: scripts/lint_dockerfile.sh [options]

Options:
  --dockerfile <path>     Path to Dockerfile (default: Dockerfile)
  --workflows-dir <dir>   Path to GitHub Actions workflows dir (default: .github/workflows)
  --skip-workflows        Skip workflow YAML and timeout-minutes validation
  --no-external           Skip external hadolint/shellcheck invocations
  -h, --help              Show this help message
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dockerfile)
      [ $# -ge 2 ] || { echo "[FAIL] --dockerfile requires an argument" >&2; exit 2; }
      DOCKERFILE="$2"
      shift 2
      ;;
    --workflows-dir)
      [ $# -ge 2 ] || { echo "[FAIL] --workflows-dir requires an argument" >&2; exit 2; }
      WORKFLOWS_DIR="$2"
      shift 2
      ;;
    --skip-workflows)
      SKIP_WORKFLOWS=1
      shift
      ;;
    --no-external)
      NO_EXTERNAL=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "[FAIL] Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

[ -f "${DOCKERFILE}" ] || { echo "[FAIL] Dockerfile not found: ${DOCKERFILE}" >&2; exit 1; }

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_lint_df.XXXXXX")"
cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

ERRORS=0
fail_msg() {
  echo "[FAIL] $1" >&2
  ERRORS=$((ERRORS + 1))
}

# ------------------------------------------------------------------------------
# 1. Extract Dockerfile instructions (RUN blocks, FROM, SHELL, USER)
# ------------------------------------------------------------------------------
RUN_DIR="${TMP_DIR}/runs"
mkdir -p "${RUN_DIR}"
META_FILE="${TMP_DIR}/meta.tsv"
: > "${META_FILE}"

awk -v run_dir="${RUN_DIR}" -v meta_file="${META_FILE}" '
function flush_inst() {
  if (cur_kind == "") return
  if (cur_kind == "RUN") {
    run_idx++
    out = sprintf("%s/run_%03d_%d.sh", run_dir, run_idx, cur_start)
    print cur_body > out
    close(out)
    printf "RUN\t%d\t%s\n", cur_start, out >> meta_file
  } else if (cur_kind == "FROM" || cur_kind == "SHELL" || cur_kind == "USER") {
    printf "%s\t%d\t%s\n", cur_kind, cur_start, cur_body >> meta_file
  }
  cur_kind = ""
  cur_body = ""
  cur_start = 0
}
{
  line = $0
  sub(/\r$/, "", line)

  if (in_cont) {
    if (line ~ /^[[:space:]]*#/) {
      if (cur_kind == "RUN") {
        cur_body = cur_body "\n" line
      }
      next
    }
    cont = (line ~ /\\[[:space:]]*$/)
    if (cur_kind == "RUN") {
      cur_body = cur_body "\n" line
    } else {
      if (cont) sub(/\\[[:space:]]*$/, "", line)
      cur_body = cur_body " " line
    }
    in_cont = cont
    if (!in_cont) flush_inst()
    next
  }

  if (line ~ /^[[:space:]]*$/ || line ~ /^[[:space:]]*#/) {
    next
  }

  if (match(line, /^[[:space:]]*[A-Za-z]+[[:space:]]+/)) {
    head = substr(line, 1, RLENGTH)
    body = substr(line, RLENGTH + 1)
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", head)
    kw = toupper(head)
    cont = (body ~ /\\[[:space:]]*$/)
    if (kw != "RUN" && cont) sub(/\\[[:space:]]*$/, "", body)
    cur_kind = kw
    cur_start = NR
    cur_body = body
    in_cont = cont
    if (!in_cont) flush_inst()
  }
}
END {
  flush_inst()
}
' "${DOCKERFILE}"

# ------------------------------------------------------------------------------
# 2. Structural Hadolint rules (DL3006, DL3015, DL3009, DL4006, DL3002)
#    and POSIX-sh checks on every extracted RUN block
# ------------------------------------------------------------------------------
HAS_PIPEFAIL_SHELL=0
LAST_USER=""
STAGE_COUNT=0
RUN_COUNT=0

while IFS="$(printf '\t')" read -r kind lineno payload; do
  case "${kind}" in
    FROM)
      STAGE_COUNT=$((STAGE_COUNT + 1))
      LAST_USER=""
      # Strip optional --platform=... flags
      img="$(printf '%s\n' "${payload}" | sed -E 's/^[[:space:]]*//; s/--[^[:space:]]+[[:space:]]+//g; s/[[:space:]].*$//')"
      if [ "${img}" != "scratch" ]; then
        if ! printf '%s\n' "${img}" | grep -qE '@sha256:[0-9a-f]{64}$'; then
          fail_msg "${DOCKERFILE}:${lineno}: DL3006: base image '${img}' must be pinned with @sha256:<64-hex>"
        fi
      fi
      ;;
    SHELL)
      if printf '%s\n' "${payload}" | grep -q 'pipefail'; then
        HAS_PIPEFAIL_SHELL=1
      fi
      ;;
    USER)
      LAST_USER="$(printf '%s\n' "${payload}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
      ;;
    RUN)
      RUN_COUNT=$((RUN_COUNT + 1))
      script_path="${payload}"

      # POSIX /bin/sh syntax verification
      if ! sh_err="$(/bin/sh -n "${script_path}" 2>&1)"; then
        fail_msg "${DOCKERFILE}:${lineno}: POSIX /bin/sh -n syntax error in RUN block: ${sh_err}"
      fi

      # SC3011: here-string <<<
      if grep -nE '<<<' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC3011: non-POSIX here-string '<<<' in RUN block (use 'printf ... | grep')"
      fi

      # SC3045: read with non-POSIX flags (-d, -a, -p, -t, -n, -u, -s)
      if grep -nE '(^|[[:space:];|&])read([[:space:]]+-[A-Za-z]+)*[[:space:]]+-[A-Za-z]*[daptnus]' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC3045: non-POSIX 'read' option in RUN block (e.g. 'read -d'); use POSIX 'find ... -exec sh -eu -c ...'"
      fi

      # SC3010: extended test [[ ... ]] (avoid matching regex classes like [[:space:]])
      if grep -nE '(^|[[:space:];|&(!])\[\[[[:space:]]' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC3010: non-POSIX '[[' test in RUN block (use POSIX '[ ... ]')"
      fi

      # SC3020 / SC3021: &> or &>>
      if grep -nE '(^|[^0-9>])&>' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC3020: non-POSIX '&>' redirect in RUN block (use '>file 2>&1')"
      fi

      # SC3037: echo -e / -n
      if grep -nE '(^|[[:space:];|&])echo[[:space:]]+-[eEn]+([[:space:]]|$)' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC3037: non-POSIX 'echo -e/-n' in RUN block (use 'printf')"
      fi

      # SC3040: set -o pipefail inside RUN (must be configured via SHELL)
      if grep -nE '(^|[[:space:];|&])set[[:space:]].*(-o[[:space:]]+pipefail|-[A-Za-z]*o[[:space:]]*pipefail)' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC3040: 'set -o pipefail' inside RUN block is undefined in POSIX sh"
      fi

      # SC3046: source builtin
      if grep -nE '(^|[[:space:];|&])source[[:space:]]+' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC3046: non-POSIX 'source' builtin in RUN block (use '.')"
      fi

      # SC2112: function keyword
      if grep -nE '(^|[[:space:];|&])function[[:space:]]+[A-Za-z_][A-Za-z0-9_]*' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC2112: non-POSIX 'function' keyword in RUN block"
      fi

      # SC3001: process substitution <( or >(
      if grep -nE '(^|[[:space:]])[<>]\(' "${script_path}" >&2; then
        fail_msg "${DOCKERFILE}:${lineno}: SC3001: non-POSIX process substitution in RUN block"
      fi

      # DL3015: apt-get install must pass --no-install-recommends
      if grep -qE 'apt-get[[:space:]]+install' "${script_path}"; then
        if ! grep -qE -- '--no-install-recommends' "${script_path}"; then
          fail_msg "${DOCKERFILE}:${lineno}: DL3015: 'apt-get install' must include '--no-install-recommends'"
        fi
      fi

      # DL3009: apt-get update must remove /var/lib/apt/lists/*
      if grep -qE 'apt-get[[:space:]]+update' "${script_path}"; then
        if ! grep -qF '/var/lib/apt/lists/*' "${script_path}"; then
          fail_msg "${DOCKERFILE}:${lineno}: DL3009: 'apt-get update' must delete '/var/lib/apt/lists/*'"
        fi
      fi

      # DL4006: pipefail SHELL required before any RUN using a pipe '|'
      if grep -qE '([^|]|^)\|([^|]|$)' "${script_path}"; then
        if [ "${HAS_PIPEFAIL_SHELL}" -ne 1 ]; then
          fail_msg "${DOCKERFILE}:${lineno}: DL4006: RUN uses pipe '|' without preceding SHELL containing pipefail"
        fi
      fi
      ;;
  esac
done < "${META_FILE}"

if [ "${STAGE_COUNT}" -eq 0 ]; then
  fail_msg "${DOCKERFILE}: no FROM instruction found"
fi

# DL3002: final stage must set a non-root numeric USER
if ! printf '%s\n' "${LAST_USER}" | grep -qE '^[1-9][0-9]*(:[1-9][0-9]*)?$'; then
  fail_msg "${DOCKERFILE}: DL3002: final stage must specify a non-root numeric USER (got '${LAST_USER}')"
fi

# ------------------------------------------------------------------------------
# 3. External hadolint & shellcheck (when available and not suppressed)
# ------------------------------------------------------------------------------
EXT_USED=""
if [ "${NO_EXTERNAL}" -eq 0 ]; then
  if command -v hadolint >/dev/null 2>&1; then
    EXT_USED="${EXT_USED} hadolint"
    if ! hadolint --failure-threshold warning "${DOCKERFILE}"; then
      fail_msg "${DOCKERFILE}: hadolint reported warnings/errors"
    fi
  fi
  if command -v shellcheck >/dev/null 2>&1; then
    EXT_USED="${EXT_USED} shellcheck"
    for f in "${RUN_DIR}"/*.sh; do
      [ -f "${f}" ] || continue
      if ! shellcheck -s sh "${f}"; then
        fail_msg "${DOCKERFILE}: shellcheck -s sh failed on $(basename "${f}")"
      fi
    done
  fi
fi

# ------------------------------------------------------------------------------
# 4. Workflow YAML syntax & timeout-minutes audit (CWE-400)
# ------------------------------------------------------------------------------
WF_STATUS="workflows skipped"
if [ "${SKIP_WORKFLOWS}" -eq 0 ]; then
  if [ ! -d "${WORKFLOWS_DIR}" ]; then
    fail_msg "Workflows directory not found: ${WORKFLOWS_DIR}"
  else
    shopt -s nullglob
    wf_files=( "${WORKFLOWS_DIR}"/*.yml )
    shopt -u nullglob
    if [ "${#wf_files[@]}" -eq 0 ]; then
      fail_msg "No workflow YAML files found in ${WORKFLOWS_DIR}"
    elif command -v python3 >/dev/null 2>&1 && python3 -c "import yaml" >/dev/null 2>&1; then
      if python3 - "${WORKFLOWS_DIR}" <<'PY'; then
import glob, os, sys, yaml

wf_dir = sys.argv[1]
files = sorted(glob.glob(os.path.join(wf_dir, "*.yml")))
if not files:
    print(f"[FAIL] No workflow YAML files found in {wf_dir}", file=sys.stderr)
    sys.exit(1)

errs = []
for path in files:
    try:
        with open(path, "r", encoding="utf-8") as fh:
            doc = yaml.safe_load(fh)
    except Exception as exc:
        errs.append(f"{path}: invalid YAML: {exc}")
        continue
    if not isinstance(doc, dict):
        errs.append(f"{path}: top-level YAML must be a mapping")
        continue
    jobs = doc.get("jobs")
    if not isinstance(jobs, dict) or not jobs:
        errs.append(f"{path}: missing or empty 'jobs' mapping")
        continue
    for jid, jdef in jobs.items():
        if not isinstance(jdef, dict):
            errs.append(f"{path}: job '{jid}' must be a mapping")
            continue
        tm = jdef.get("timeout-minutes")
        if isinstance(tm, bool) or not isinstance(tm, int) or tm <= 0:
            errs.append(f"{path}: job '{jid}' missing positive integer 'timeout-minutes' (got {tm!r})")

if errs:
    for e in errs:
        print(f"[FAIL] {e}", file=sys.stderr)
    sys.exit(1)
PY
        WF_STATUS="${#wf_files[@]} workflow file(s) YAML + timeout-minutes verified"
      else
        ERRORS=$((ERRORS + 1))
      fi
    else
      WF_STATUS="${#wf_files[@]} workflow file(s) present (PyYAML not installed)"
    fi
  fi
fi

if [ "${ERRORS}" -gt 0 ]; then
  echo "[FAIL] lint_dockerfile failed with ${ERRORS} error(s)." >&2
  exit 1
fi

if [ -n "${EXT_USED}" ]; then
  EXT_MSG="external:${EXT_USED}"
else
  EXT_MSG="built-in POSIX/DL checks"
fi
echo "[PASS] lint_dockerfile passed (${RUN_COUNT} RUN block(s), ${EXT_MSG}; ${WF_STATUS})."
