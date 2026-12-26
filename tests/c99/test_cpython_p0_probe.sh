#!/usr/bin/env bash
# =======================================================================
# Issue #1256: CPython 3.12.12 Phase P0 Baseline & Gap Measurement Harness
# - Pinned SHA-256 verification (CWE-494) & safe tar inspection (CWE-22)
# - Out-of-tree GCC minimal reference build & smoke check
# - Direct `CC=bin/proteus-cc ./configure` probe
# - Bounded-parallel core TU compilation probe (CWE-400) with zero eval (CWE-78)
# - Generates machine-readable gap_summary.json & gap_summary.md in build/
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

CPYTHON_VER="3.12.12"
CPYTHON_SHA256="fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4"
CPYTHON_URL="https://www.python.org/ftp/python/${CPYTHON_VER}/Python-${CPYTHON_VER}.tar.xz"

THIRD_PARTY_DIR="$ROOT_DIR/build/third_party"
TARBALL_PATH="$THIRD_PARTY_DIR/Python-${CPYTHON_VER}.tar.xz"
SRC_DIR="$THIRD_PARTY_DIR/Python-${CPYTHON_VER}"
GCC_DIR="$ROOT_DIR/build/cpython312_gcc_min"
PROBE_DIR="$ROOT_DIR/build/cpython312_p0_probe"
CC_BIN="$ROOT_DIR/bin/proteus-cc"
TIMEOUT_SEC="${CPYTHON_TU_TIMEOUT:-20}"

# -----------------------------------------------------------------------
# Security Helpers (CWE-494 & CWE-22)
# -----------------------------------------------------------------------
verify_sha256() {
  local file="$1"
  local expected="$2"
  local actual
  actual="$(sha256sum "$file" | awk '{print $1}')"
  if [ "$actual" != "$expected" ]; then
    echo "ERROR [CWE-494]: SHA-256 mismatch for $file" >&2
    echo "  Expected: $expected" >&2
    echo "  Actual:   $actual" >&2
    return 1
  fi
  echo "  [PASS] SHA-256 verified for $(basename "$file"): $actual"
}

check_tar_safe() {
  local tarball="$1"
  local list_flag="$2"
  local bad_entries
  if bad_entries="$(tar "$list_flag" "$tarball" | grep -E '(^/|^\.\./|/\.\./|/\.\.$|\\|^[A-Za-z]:)' || true)"; then
    if [ -n "$bad_entries" ]; then
      echo "ERROR [CWE-22]: Unsafe archive entry detected in $tarball:" >&2
      printf '%s\n' "$bad_entries" | head -n 10 >&2
      return 1
    fi
  fi
  echo "  [PASS] Archive path safety verified for $(basename "$tarball") (CWE-22)"
}

run_security_selftest() {
  local st_dir="$PROBE_DIR/sec_selftest"
  rm -rf "$st_dir"
  mkdir -p "$st_dir"
  trap 'rm -rf "$st_dir"' RETURN

  echo "========================================================================"
  echo " CPython P0 Harness Security Self-Test (CWE-494 / CWE-22)"
  echo "========================================================================"

  # CWE-494 negative test: corrupted payload must fail SHA-256 check
  printf 'corrupted-payload\n' > "$st_dir/bad.tar.xz"
  if verify_sha256 "$st_dir/bad.tar.xz" "$CPYTHON_SHA256" >/dev/null 2>&1; then
    echo "ERROR: CWE-494 negative test unexpectedly passed!" >&2
    exit 1
  fi
  echo "  [PASS] CWE-494 negative test: corrupted tarball rejected (fail-closed)"

  # CWE-22 negative tests: ../escape.txt and /tmp/abs.txt must fail check_tar_safe
  python3 - "$st_dir" <<'PY'
import io, os, sys, tarfile

st_dir = sys.argv[1]
for fname, entry_name in (
    ("traversal.tar.xz", "../escape.txt"),
    ("absolute.tar.xz", "/tmp/abs.txt"),
):
    path = os.path.join(st_dir, fname)
    with tarfile.open(path, "w:xz") as tf:
        data = b"bad"
        ti = tarfile.TarInfo(name=entry_name)
        ti.size = len(data)
        tf.addfile(ti, io.BytesIO(data))
PY

  if check_tar_safe "$st_dir/traversal.tar.xz" "-tJf" >/dev/null 2>&1; then
    echo "ERROR: CWE-22 traversal negative test unexpectedly passed!" >&2
    exit 1
  fi
  echo "  [PASS] CWE-22 negative test: '../escape.txt' archive rejected (fail-closed)"

  if check_tar_safe "$st_dir/absolute.tar.xz" "-tJf" >/dev/null 2>&1; then
    echo "ERROR: CWE-22 absolute-path negative test unexpectedly passed!" >&2
    exit 1
  fi
  echo "  [PASS] CWE-22 negative test: '/tmp/abs.txt' archive rejected (fail-closed)"
  echo "[PASS] All CPython P0 security self-tests passed."
}

if [ "${1:-}" = "--self-test-security" ]; then
  run_security_selftest
  exit 0
fi

# -----------------------------------------------------------------------
# Bounded Parallelism (CWE-400)
# -----------------------------------------------------------------------
if [ -z "${JOBS:-}" ]; then
  CPU_JOBS="$(nproc 2>/dev/null || echo 4)"
  if [ -r /proc/meminfo ]; then
    MEM_AVAIL_KB="$(awk '/^MemAvailable:/ {print $2; exit}' /proc/meminfo 2>/dev/null || echo 0)"
    MEM_JOBS=$(( MEM_AVAIL_KB / (1200 * 1024) ))
    [ "$MEM_JOBS" -lt 1 ] && MEM_JOBS=1
    [ "$MEM_JOBS" -lt "$CPU_JOBS" ] && JOBS="$MEM_JOBS" || JOBS="$CPU_JOBS"
  else
    JOBS="$CPU_JOBS"
  fi
fi
[ "$JOBS" -lt 1 ] && JOBS=1
[ "$JOBS" -gt 6 ] && JOBS=6

if [ ! -x "$CC_BIN" ]; then
  echo "ERROR: $CC_BIN not found or not executable; run 'make proteus-cc' first." >&2
  exit 1
fi

echo "========================================================================"
echo " CPython ${CPYTHON_VER} Phase P0 Baseline & Gap Probe (Issue #1256)"
echo " JOBS=${JOBS}  CPYTHON_TU_TIMEOUT=${TIMEOUT_SEC}s"
echo "========================================================================"

mkdir -p "$THIRD_PARTY_DIR" "$PROBE_DIR"

# -----------------------------------------------------------------------
# 1. Fetch, Verify (CWE-494 / CWE-22) & Extract CPython Source
# -----------------------------------------------------------------------
echo "--- Stage 1: Source fetch, SHA-256 verification & safe extraction ---"
if [ ! -f "$TARBALL_PATH" ]; then
  echo "  [INFO] Downloading $CPYTHON_URL ..."
  curl -fsSL --proto '=https' --tlsv1.2 --retry 3 --output "$TARBALL_PATH.part" "$CPYTHON_URL"
  mv "$TARBALL_PATH.part" "$TARBALL_PATH"
fi
verify_sha256 "$TARBALL_PATH" "$CPYTHON_SHA256"
check_tar_safe "$TARBALL_PATH" "-tJf"

if [ ! -f "$SRC_DIR/Include/Python.h" ]; then
  tar --no-same-owner -xJf "$TARBALL_PATH" -C "$THIRD_PARTY_DIR"
  echo "  [PASS] Extracted Python-${CPYTHON_VER} to $SRC_DIR"
else
  echo "  [INFO] Source tree already present at $SRC_DIR"
fi

# -----------------------------------------------------------------------
# 2. Out-of-tree GCC Minimal Reference Build & Smoke Verification
# -----------------------------------------------------------------------
echo "--- Stage 2: GCC minimal reference baseline ($GCC_DIR) ---"
REBUILD_CPYTHON_GCC="${REBUILD_CPYTHON_GCC:-0}"
if [ "$REBUILD_CPYTHON_GCC" = "1" ]; then
  rm -rf "$GCC_DIR"
fi

if [ ! -x "$GCC_DIR/python" ]; then
  mkdir -p "$GCC_DIR"
  (
    cd "$GCC_DIR"
    "$SRC_DIR/configure" CC=gcc \
      --without-computed-gotos \
      --disable-test-modules \
      --without-ensurepip \
      > "$PROBE_DIR/gcc_configure.log" 2>&1
    make -j"$JOBS" python > "$PROBE_DIR/gcc_build.log" 2>&1
  )
  echo "  [PASS] Built GCC reference python: $GCC_DIR/python"
else
  echo "  [INFO] Reusing existing GCC reference python: $GCC_DIR/python"
fi

GCC_SMOKE_OUT="$("$GCC_DIR/python" -c "import sys, json; print(sys.version_info[:3], sum(range(100)), json.dumps({'ok': True}))")"
echo "  [PASS] GCC smoke: $GCC_SMOKE_OUT"
GCC_UNITTEST_OUT="$("$GCC_DIR/python" -c "import unittest
class T(unittest.TestCase):
    def test_arith(self): self.assertEqual(sum(range(101)), 5050)
    def test_str(self): self.assertEqual('py'.upper(), 'PY')
res = unittest.TextTestRunner(verbosity=0).run(unittest.defaultTestLoader.loadTestsFromTestCase(T))
assert res.wasSuccessful()
print('UNITTEST_OK', res.testsRun)" 2>&1)"
echo "  [PASS] GCC unittest smoke: $GCC_UNITTEST_OUT"

# Extract authoritative core TU list & effective compiler flags from Makefile
cat > "$PROBE_DIR/dump_meta.mk" <<'MK'
print-p0-meta:
	@echo "PY_CORE_CFLAGS=$(PY_CORE_CFLAGS)"
	@echo "PY_CORE_LDFLAGS=$(PY_CORE_LDFLAGS)"
	@echo "PY_CPPFLAGS=$(PY_CPPFLAGS)"
	@echo "BASECFLAGS=$(BASECFLAGS)"
	@echo "OPT=$(OPT)"
	@echo "CONFIGURE_CFLAGS=$(CONFIGURE_CFLAGS)"
	@echo "CONFIGURE_CPPFLAGS=$(CONFIGURE_CPPFLAGS)"
	@echo "LIBRARY_OBJS=$(LIBRARY_OBJS)"
	@echo "MODULE_OBJS=$(MODULE_OBJS)"
	@echo "OBJECT_OBJS=$(OBJECT_OBJS)"
	@echo "PYTHON_OBJS=$(PYTHON_OBJS)"
	@echo "PARSER_OBJS=$(PARSER_OBJS)"
	@echo "PROGRAM_OBJS=Programs/python.o"
MK

make -C "$GCC_DIR" --no-print-directory -f Makefile -f "$PROBE_DIR/dump_meta.mk" print-p0-meta > "$PROBE_DIR/make_meta.txt"

# -----------------------------------------------------------------------
# 3. Direct `CC=bin/proteus-cc ./configure` Probe
# -----------------------------------------------------------------------
echo "--- Stage 3: Direct CC=bin/proteus-cc ./configure probe ---"
CONF_DIR="$PROBE_DIR/configure_probe"
rm -rf "$CONF_DIR"
mkdir -p "$CONF_DIR"
set +e
(
  cd "$CONF_DIR"
  timeout 120 "$SRC_DIR/configure" \
    CC="$CC_BIN" \
    --without-computed-gotos \
    --disable-test-modules \
    --without-ensurepip
) > "$CONF_DIR/configure.out" 2>&1
CONF_RC=$?
set -e
printf '%s\n' "$CONF_RC" > "$CONF_DIR/configure.rc"
echo "  [INFO] configure exit code: $CONF_RC (log: $CONF_DIR/config.log)"
if [ -f "$CONF_DIR/configure.out" ]; then
  tail -n 10 "$CONF_DIR/configure.out" | sed 's/^/    /'
fi

# -----------------------------------------------------------------------
# 4. Flag Compatibility Probe & Multi-Mode Core TU Quantitative Probe
# -----------------------------------------------------------------------
echo "--- Stage 4: Flag compatibility & multi-mode core TU probes ---"
python3 - "$ROOT_DIR" "$SRC_DIR" "$GCC_DIR" "$PROBE_DIR" "$CC_BIN" "$JOBS" "$TIMEOUT_SEC" "$CPYTHON_VER" "$CPYTHON_SHA256" "$GCC_SMOKE_OUT" "$GCC_UNITTEST_OUT" "$CONF_RC" <<'PY'
import collections
import concurrent.futures
import json
import os
import re
import shlex
import subprocess
import sys
import time

(
    root_dir, src_dir, gcc_dir, probe_dir, cc_bin,
    jobs_s, timeout_s, py_ver, py_sha256,
    gcc_smoke, gcc_unittest, conf_rc_s,
) = sys.argv[1:13]
jobs = int(jobs_s)
timeout_sec = int(timeout_s)
conf_rc = int(conf_rc_s)

# Parse make_meta.txt
meta_raw = {}
with open(os.path.join(probe_dir, "make_meta.txt"), encoding="utf-8") as f:
    for line in f:
        line = line.rstrip("\n")
        if "=" in line:
            k, v = line.split("=", 1)
            meta_raw[k] = v

# Collect unique core .o -> .c mapping
obj_tokens = []
for k in ("LIBRARY_OBJS", "OBJECT_OBJS", "PYTHON_OBJS", "PARSER_OBJS", "MODULE_OBJS", "PROGRAM_OBJS"):
    obj_tokens.extend(meta_raw.get(k, "").split())

seen_objs = set()
core_tus = []
missing_sources = []
for tok in obj_tokens:
    if not tok.endswith(".o"):
        continue
    if tok in seen_objs:
        continue
    seen_objs.add(tok)
    rel_c = tok[:-2] + ".c"
    cand_gcc = os.path.join(gcc_dir, rel_c)
    cand_src = os.path.join(src_dir, rel_c)
    if os.path.isfile(cand_gcc):
        src_path = cand_gcc
        origin = "generated"
    elif os.path.isfile(cand_src):
        src_path = cand_src
        origin = "source"
    else:
        missing_sources.append(tok)
        continue
    top_dir = rel_c.split("/", 1)[0]
    core_tus.append({
        "obj": tok,
        "rel_c": rel_c,
        "src_path": src_path,
        "dir": top_dir,
        "origin": origin,
    })

core_meta = {
    "cpython_version": py_ver,
    "cpython_sha256": py_sha256,
    "gcc_smoke": gcc_smoke,
    "gcc_unittest": gcc_unittest,
    "core_tu_count": len(core_tus),
    "missing_sources": missing_sources,
    "dir_counts": dict(collections.Counter(t["dir"] for t in core_tus)),
    "py_core_cflags": meta_raw.get("PY_CORE_CFLAGS", ""),
    "py_cppflags": meta_raw.get("PY_CPPFLAGS", ""),
    "configure_cflags": meta_raw.get("CONFIGURE_CFLAGS", ""),
    "configure_cppflags": meta_raw.get("CONFIGURE_CPPFLAGS", ""),
    "tus": core_tus,
}
with open(os.path.join(probe_dir, "core_meta.json"), "w", encoding="utf-8") as f:
    json.dump(core_meta, f, indent=2)
print(f"  [INFO] Core TUs discovered: {len(core_tus)} (dirs: {core_meta['dir_counts']}, missing: {len(missing_sources)})")

# Parse configure probe diagnostics
conf_dir = os.path.join(probe_dir, "configure_probe")
conf_out = open(os.path.join(conf_dir, "configure.out"), encoding="utf-8", errors="replace").read()
config_log_path = os.path.join(conf_dir, "config.log")
config_log = open(config_log_path, encoding="utf-8", errors="replace").read() if os.path.isfile(config_log_path) else ""
conf_errors = [ln for ln in conf_out.splitlines() if "error:" in ln.lower() or "configure: error" in ln.lower()]
conf_c99_codes = collections.Counter(re.findall(r"C99-[A-Z]+-\d+", config_log + "\n" + conf_out))
conf_unknown_opts = sorted(set(re.findall(r"Unknown option[^'\n]*|unsupported[^'\n]*", config_log, re.IGNORECASE)))[:25]
conf_summary = {
    "exit_code": conf_rc,
    "error_lines": conf_errors[:20],
    "c99_diag_codes": dict(conf_c99_codes.most_common()),
    "unknown_or_unsupported_samples": conf_unknown_opts,
}
with open(os.path.join(probe_dir, "configure_summary.json"), "w", encoding="utf-8") as f:
    json.dump(conf_summary, f, indent=2)

# Probe unique compiler flags from PY_CORE_CFLAGS + PY_CPPFLAGS
raw_flags = shlex.split(meta_raw.get("PY_CORE_CFLAGS", "") + " " + meta_raw.get("PY_CPPFLAGS", ""))
# Skip value-taking args bound to -I, -D, -U, -isystem, -o, -MF, -MT, -MQ
skip_next = False
cand_flags = []
seen_flags = set()
for tok in raw_flags:
    if skip_next:
        skip_next = False
        continue
    if tok in ("-I", "-D", "-U", "-isystem", "-o", "-MF", "-MT", "-MQ", "-include"):
        skip_next = True
        continue
    if tok.startswith(("-I", "-D", "-U", "$(", ".")):
        continue
    if not tok.startswith("-"):
        continue
    if tok in seen_flags:
        continue
    seen_flags.add(tok)
    cand_flags.append(tok)

trivial_c = os.path.join(probe_dir, "trivial.c")
trivial_o = os.path.join(probe_dir, "trivial.o")
with open(trivial_c, "w", encoding="utf-8") as f:
    f.write("int p0_trivial_fn(void) { return 0; }\n")

flag_compat = {"accepted": [], "rejected": []}
for fl in cand_flags:
    r = subprocess.run(
        [cc_bin, "-c", fl, trivial_c, "-o", trivial_o],
        capture_output=True, text=True, timeout=15, shell=False,
    )
    if r.returncode == 0:
        flag_compat["accepted"].append(fl)
    else:
        msg = (r.stderr + "\n" + r.stdout).strip().splitlines()
        flag_compat["rejected"].append({
            "flag": fl,
            "rc": r.returncode,
            "msg": msg[0] if msg else f"rc={r.returncode}",
        })

with open(os.path.join(probe_dir, "flag_compat.json"), "w", encoding="utf-8") as f:
    json.dump(flag_compat, f, indent=2)
print(f"  [INFO] Flag compat: {len(flag_compat['accepted'])} accepted, {len(flag_compat['rejected'])} rejected")

# Diagnostic classifier
CODE_RE = re.compile(r"(C99-[A-Z0-9]+-\d+)")

def classify_failure(rc, output, timed_out):
    if timed_out:
        return "Timeout", "TIMEOUT", f"Exceeded {timeout_sec}s timeout"
    if rc < 0:
        return "Crash/Other", f"SIG{-rc}", f"Terminated by signal {-rc}"
    lines = [ln.strip() for ln in output.splitlines() if ln.strip()]
    err_lines = [ln for ln in lines if "error" in ln.lower() or "C99-" in ln or "fatal" in ln.lower() or "unhandled" in ln.lower() or "unknown" in ln.lower()]
    primary = err_lines[0] if err_lines else (lines[-1] if lines else f"exit rc={rc}")
    code_m = CODE_RE.search("\n".join(err_lines[:3]) if err_lines else output)
    code = code_m.group(1) if code_m else f"RC-{rc}"
    low = primary.lower()
    if code.startswith("C99-DRV"):
        cat = "Driver/Header"
    elif "header" in low and "not found" in low or "no such file" in low or "cannot find include" in low or "file not found" in low:
        cat = "Header/Include"
    elif code.startswith("C99-CPP") or "#error" in low or "macro" in low or "directive" in low:
        cat = "Preprocessor"
    elif code.startswith("C99-LEX"):
        cat = "Lexer"
    elif code.startswith("C99-PAR") or "syntax error" in low or "expected" in low and "parse" in low:
        cat = "Parser"
    elif code.startswith(("C99-SEMA", "C99-TY", "C99-PTR", "C99-INIT", "C99-JMP", "C99-FUNC", "C99-ATOM", "C99-COMP")):
        cat = "Sema"
    elif code.startswith(("C99-LOW", "C99-LIR", "C99-MIR", "C99-ABI")):
        cat = "Lowering/LIR"
    elif code.startswith(("C99-BE", "C99-X86", "C99-ELF", "C99-ASM")):
        cat = "Backend/ELF"
    elif "undefined" in low or "not supported" in low or "unsupported" in low:
        cat = "Sema"
    else:
        cat = "Crash/Other"
    # Normalize file:line:col prefix for grouping
    norm = re.sub(r"\S+\.(c|h):\d+(?::\d+)?:\s*", "<file>:<line>: ", primary)
    norm = re.sub(r"\b\d+:\d+\b", "<l:c>", norm)
    norm = norm[:180]
    return cat, code, norm

# Base include dirs & safe defines for CPython 3.12 core build
base_includes = [
    "-I", gcc_dir,
    "-I", os.path.join(src_dir, "Include"),
    "-I", os.path.join(src_dir, "Include", "internal"),
    "-I", os.path.join(src_dir, "Python"),
    "-I", os.path.join(src_dir, "Parser"),
    "-I", os.path.join(src_dir, "Modules"),
]
# Extract literal -D flags from PY_CPPFLAGS / CONFIGURE_CPPFLAGS if safe
extra_defines = []
for tok in shlex.split(meta_raw.get("PY_CPPFLAGS", "")):
    if tok.startswith("-D") and "$(" not in tok:
        extra_defines.append(tok)

# Build accepted non-path flags subset (keep -std=c11 / -fwrapv / -fno-strict-aliasing / -fPIC / -fno-semantic-interposition etc.)
safe_mode_flags = [
    f for f in flag_compat["accepted"]
    if f in ("-std=c11", "-fwrapv", "-fno-strict-aliasing", "-fno-omit-frame-pointer", "-fno-semantic-interposition", "-fPIC", "-O2", "-O1", "-O0")
]
if "-std=c11" not in safe_mode_flags:
    safe_mode_flags.insert(0, "-std=c11")

host_sys_includes = [
    "-isystem", "/usr/include/x86_64-linux-gnu",
    "-isystem", "/usr/include",
]

modes = [
    ("mode_b_builtin_only", "Mode B (Built-in headers only)", base_includes + safe_mode_flags + extra_defines),
    ("mode_a_host_glibc", "Mode A (Host glibc + pyconfig.h)", base_includes + host_sys_includes + safe_mode_flags + extra_defines),
    ("mode_a_c11_shim", "Mode A + -D__STDC_VERSION__=201112L", base_includes + host_sys_includes + safe_mode_flags + extra_defines + ["-U__STDC_VERSION__", "-D__STDC_VERSION__=201112L"]),
]

def run_one(mode_id, tu, common_flags, out_dir):
    obj_name = tu["rel_c"].replace("/", "__")[:-2] + ".o"
    out_obj = os.path.join(out_dir, obj_name)
    per_tu_defs = ["-DPy_BUILD_CORE_BUILTIN"] if tu["dir"] == "Modules" else ["-DPy_BUILD_CORE"]
    if tu["dir"] == "Modules":
        per_tu_defs.append("-DPy_BUILD_CORE")
    cmd = [cc_bin, "-c"] + common_flags + per_tu_defs + [tu["src_path"], "-o", out_obj]
    t0 = time.monotonic()
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout_sec, shell=False)
        elapsed = round(time.monotonic() - t0, 3)
        if r.returncode == 0 and os.path.isfile(out_obj) and os.path.getsize(out_obj) > 0:
            return {
                "rel_c": tu["rel_c"], "dir": tu["dir"], "status": "PASS",
                "rc": 0, "elapsed_s": elapsed, "category": "", "code": "", "msg": "",
            }
        out_txt = (r.stderr + "\n" + r.stdout).strip()
        cat, code, norm = classify_failure(r.returncode, out_txt, False)
        return {
            "rel_c": tu["rel_c"], "dir": tu["dir"], "status": "FAIL",
            "rc": r.returncode, "elapsed_s": elapsed, "category": cat, "code": code,
            "msg": norm, "raw_head": "\n".join(out_txt.splitlines()[:6])[:400],
        }
    except subprocess.TimeoutExpired:
        elapsed = round(time.monotonic() - t0, 3)
        return {
            "rel_c": tu["rel_c"], "dir": tu["dir"], "status": "TIMEOUT",
            "rc": 124, "elapsed_s": elapsed, "category": "Timeout", "code": "TIMEOUT",
            "msg": f"Exceeded {timeout_sec}s timeout",
        }

all_results = {}
for mode_id, mode_label, common_flags in modes:
    out_dir = os.path.join(probe_dir, "objs", mode_id)
    os.makedirs(out_dir, exist_ok=True)
    t_start = time.monotonic()
    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as ex:
        futs = [ex.submit(run_one, mode_id, tu, common_flags, out_dir) for tu in core_tus]
        for fut in concurrent.futures.as_completed(futs):
            results.append(fut.result())
    results.sort(key=lambda x: x["rel_c"])
    wall = round(time.monotonic() - t_start, 2)
    counts = collections.Counter(r["status"] for r in results)
    cat_counts = collections.Counter(r["category"] for r in results if r["status"] != "PASS")
    code_counts = collections.Counter(r["code"] for r in results if r["status"] != "PASS")
    root_counts = collections.Counter((r["category"], r["code"], r["msg"]) for r in results if r["status"] != "PASS")
    per_dir = {}
    for d in sorted(set(r["dir"] for r in results)):
        dr = [r for r in results if r["dir"] == d]
        per_dir[d] = dict(collections.Counter(r["status"] for r in dr))
    all_results[mode_id] = {
        "label": mode_label,
        "wall_s": wall,
        "total": len(results),
        "pass": counts.get("PASS", 0),
        "fail": counts.get("FAIL", 0),
        "timeout": counts.get("TIMEOUT", 0),
        "by_dir": per_dir,
        "by_category": dict(cat_counts.most_common()),
        "by_code": dict(code_counts.most_common()),
        "top_root_causes": [
            {"count": cnt, "category": c, "code": cd, "msg": m,
             "sample_tus": [r["rel_c"] for r in results if r["category"] == c and r["code"] == cd and r["msg"] == m][:3]}
            for (c, cd, m), cnt in root_counts.most_common(30)
        ],
        "passing_tus": [r["rel_c"] for r in results if r["status"] == "PASS"],
        "timeout_tus": [r["rel_c"] for r in results if r["status"] == "TIMEOUT"],
        "tus": results,
    }
    print(
        f"  [{mode_id}] total={len(results)} PASS={counts.get('PASS',0)} "
        f"FAIL={counts.get('FAIL',0)} TIMEOUT={counts.get('TIMEOUT',0)} wall={wall}s"
    )

summary = {
    "cpython_version": py_ver,
    "cpython_sha256": py_sha256,
    "gcc_smoke": gcc_smoke,
    "gcc_unittest": gcc_unittest,
    "core_tu_count": len(core_tus),
    "dir_counts": core_meta["dir_counts"],
    "missing_sources": missing_sources,
    "safe_mode_flags": safe_mode_flags,
    "configure_probe": conf_summary,
    "flag_compat": flag_compat,
    "modes": all_results,
}
with open(os.path.join(probe_dir, "gap_summary.json"), "w", encoding="utf-8") as f:
    json.dump(summary, f, indent=2)

# Render human-readable markdown report
md = []
md.append(f"# CPython {py_ver} Phase P0 Gap Summary\n")
md.append(f"- **SHA-256**: `{py_sha256}`")
md.append(f"- **GCC Smoke**: `{gcc_smoke}`")
md.append(f"- **GCC Unittest**: `{gcc_unittest}`")
md.append(f"- **Core TUs**: {len(core_tus)} (`{core_meta['dir_counts']}`, missing={len(missing_sources)})")
md.append(f"- **Per-TU Timeout**: {timeout_sec}s / **Jobs**: {jobs}\n")

md.append("## 1. `CC=bin/proteus-cc ./configure` Probe\n")
md.append(f"- **Exit Code**: `{conf_rc}`")
if conf_errors:
    md.append("- **Error Lines**:")
    for ln in conf_errors[:10]:
        md.append(f"  - `{ln}`")
if conf_c99_codes:
    md.append(f"- **C99 Diagnostic Codes**: `{dict(conf_c99_codes.most_common())}`")
md.append("")

md.append("## 2. Flag Compatibility (`PY_CORE_CFLAGS` + `PY_CPPFLAGS`)\n")
md.append(f"- **Accepted ({len(flag_compat['accepted'])})**: " + ", ".join(f"`{x}`" for x in flag_compat["accepted"]))
md.append(f"- **Rejected ({len(flag_compat['rejected'])})**:")
for item in flag_compat["rejected"]:
    md.append(f"  - `{item['flag']}` (rc={item['rc']}): `{item['msg']}`")
md.append("")

md.append("## 3. Core TU Probe Overview\n")
md.append("| Mode | Total | PASS | FAIL | TIMEOUT | Wall (s) |")
md.append("| :--- | :---: | :---: | :---: | :---: | :---: |")
for mode_id, _, _ in modes:
    m = all_results[mode_id]
    md.append(f"| {m['label']} | {m['total']} | {m['pass']} | {m['fail']} | {m['timeout']} | {m['wall_s']} |")
md.append("")

for mode_id, _, _ in modes:
    m = all_results[mode_id]
    md.append(f"## 4. Detailed Breakdown: {m['label']}\n")
    md.append(f"- **By Category**: `{m['by_category']}`")
    md.append(f"- **By Code**: `{m['by_code']}`")
    md.append(f"- **By Dir**: `{m['by_dir']}`")
    if m["passing_tus"]:
        md.append(f"- **Passing TUs ({len(m['passing_tus'])})**: " + ", ".join(f"`{x}`" for x in m["passing_tus"][:25]) + (" ..." if len(m["passing_tus"]) > 25 else ""))
    if m["timeout_tus"]:
        md.append(f"- **Timeout TUs ({len(m['timeout_tus'])})**: " + ", ".join(f"`{x}`" for x in m["timeout_tus"]))
    md.append("\n| Count | Category | Code | Root Cause | Sample TUs |")
    md.append("| :---: | :--- | :--- | :--- | :--- |")
    for rc_item in m["top_root_causes"]:
        samples = ", ".join(f"`{s}`" for s in rc_item["sample_tus"])
        msg_esc = rc_item["msg"].replace("|", "\\|")
        md.append(f"| {rc_item['count']} | {rc_item['category']} | `{rc_item['code']}` | `{msg_esc}` | {samples} |")
    md.append("")

md_path = os.path.join(probe_dir, "gap_summary.md")
with open(md_path, "w", encoding="utf-8") as f:
    f.write("\n".join(md) + "\n")
print(f"  [PASS] Wrote {md_path} and gap_summary.json")
PY

echo "[PASS] CPython ${CPYTHON_VER} Phase P0 probe completed."
