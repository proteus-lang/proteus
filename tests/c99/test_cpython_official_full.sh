#!/usr/bin/env bash
# tests/c99/test_cpython_official_full.sh
# CPython 3.12.12 Official regrtest Tier 2 Full Suite Differential Oracle (Issue #1322)
#
# Verifies:
#   1. SHA-256 pinning (CWE-494) & tar path-safety (CWE-22) on Python-3.12.12.tar.xz
#   2. Full `make build_all` (`sharedmods` + `checksharedmods` + `Programs/_testembed`)
#      for both GCC and Proteus (`--with-computed-gotos --without-ensurepip`)
#   3. Dynamic extension `.so` parity audit (exact module set match vs GCC, 0 TEXTREL,
#      `make checksharedmods` pass, `Programs/_testembed` parity)
#   4. Full official `python -B -m test --list-tests` differential oracle (492 suites)
#      under `-u none`, isolated `--tempdir`, process-group timeout kill, flaky retry,
#      checkpointed `--resume`, optional `--auto-bisect`, and JSON + Markdown reports:
#        - build/cpython312_full_test_report.json
#        - build/cpython312_full_test_summary.md

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PCC="$ROOT/bin/proteus-cc"
THIRD_PARTY="$ROOT/build/third_party"
TARBALL="$THIRD_PARTY/Python-3.12.12.tar.xz"
SRC_DIR="$THIRD_PARTY/Python-3.12.12"
EXPECTED_SHA256="fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4"

GCC_BUILD="$ROOT/build/cpython312_gcc_tier2"
PCC_BUILD="$ROOT/build/cpython312_proteus_tier2"
GCC_PY="$GCC_BUILD/python"
PCC_PY="$PCC_BUILD/python"

JOBS="${CPYTHON_T2_JOBS:-2}"
BUILD_JOBS="${CPYTHON_T2_BUILD_JOBS:-2}"
MEM_MAX="${CPYTHON_T2_MEM_MAX:-7500M}"
TIMEOUT_SEC="${CPYTHON_T2_TIMEOUT:-60}"
REBUILD="${CPYTHON_T2_REBUILD:-0}"
RESUME=1
AUTO_BISECT=0
STRICT_GAPS=0
FILTER_REGEX=""
LIMIT=0
REPORT_JSON="$ROOT/build/cpython312_full_test_report.json"
REPORT_MD="$ROOT/build/cpython312_full_test_summary.md"

while [ $# -gt 0 ]; do
  case "$1" in
    --rebuild)       REBUILD=1; shift ;;
    --resume)        RESUME=1; shift ;;
    --fresh)         RESUME=0; shift ;;
    --auto-bisect)   AUTO_BISECT=1; shift ;;
    --strict-gaps)   STRICT_GAPS=1; shift ;;
    --jobs)          JOBS="$2"; shift 2 ;;
    --jobs=*)        JOBS="${1#--jobs=}"; shift ;;
    --timeout)       TIMEOUT_SEC="$2"; shift 2 ;;
    --timeout=*)     TIMEOUT_SEC="${1#--timeout=}"; shift ;;
    --filter)        FILTER_REGEX="$2"; shift 2 ;;
    --filter=*)      FILTER_REGEX="${1#--filter=}"; shift ;;
    --limit)         LIMIT="$2"; shift 2 ;;
    --limit=*)       LIMIT="${1#--limit=}"; shift ;;
    --report-json)   REPORT_JSON="$2"; shift 2 ;;
    --report-md)     REPORT_MD="$2"; shift 2 ;;
    -h|--help)
      cat <<'EOF'
Usage: tests/c99/test_cpython_official_full.sh [OPTIONS]
  --rebuild          Force clean rebuild of GCC and Proteus Tier 2 trees
  --resume           Resume from checkpoint if present (default)
  --fresh            Clear checkpoint and run all suites from scratch
  --auto-bisect      Run .so swap bisection on any confirmed COMPILER_REGRESSION
  --jobs N           Concurrent test workers (default: 2)
  --timeout SEC      Per-suite timeout in seconds (default: 60)
  --filter REGEX     Run only suites matching Python regex (for targeted re-runs)
  --limit N          Run at most N suites (0 = all)
  --report-json PATH JSON report output path
  --report-md PATH   Markdown summary output path
EOF
      exit 0 ;;
    *)
      echo "[FAIL] Unknown option: $1" >&2; exit 2 ;;
  esac
done

run_capped() {
  if command -v systemd-run >/dev/null 2>&1; then
    systemd-run --quiet --scope -p "MemoryMax=$MEM_MAX" -p MemorySwapMax=0 "$@"
  else
    "$@"
  fi
}

echo "=== [CPython 3.12.12 Official regrtest Tier 2 Full Harness (Issue #1322)] ==="

# 1. Integrity & path-safety verification (CWE-494 / CWE-22)
[ -x "$PCC" ] || { echo "[FAIL] bin/proteus-cc missing"; exit 1; }
[ -f "$TARBALL" ] || { echo "[FAIL] $TARBALL missing"; exit 1; }
ACTUAL_SHA256="$(sha256sum "$TARBALL" | awk '{print $1}')"
if [ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]; then
  echo "[FAIL] SHA-256 mismatch on $TARBALL: got $ACTUAL_SHA256 expected $EXPECTED_SHA256"
  exit 1
fi
if tar -tJf "$TARBALL" | grep -qE '(^/|^\.\./|/\.\./|/\.\.$)'; then
  echo "[FAIL] Unsafe path detected in $TARBALL (CWE-22)"
  exit 1
fi
echo "[PASS] 1. Tarball SHA-256 pinned & tar entries path-safe"

if [ ! -d "$SRC_DIR" ]; then
  tar -xJf "$TARBALL" -C "$THIRD_PARTY"
fi

# 2. Ensure Tier 2 GCC & Proteus `make build_all` trees exist
if [ "$REBUILD" = "1" ] || [ ! -x "$GCC_PY" ] || [ ! -x "$GCC_BUILD/Programs/_testembed" ] || [ ! -f "$GCC_BUILD/pybuilddir.txt" ]; then
  echo "[INFO] Building GCC Tier 2 (build_all, --with-computed-gotos) in $GCC_BUILD (-j4)..."
  rm -rf "$GCC_BUILD"
  mkdir -p "$GCC_BUILD"
  (cd "$GCC_BUILD" && "$SRC_DIR/configure" --with-computed-gotos --without-ensurepip > configure.log 2>&1 && \
   make -j4 build_all > make_t2.log 2>&1)
fi

if [ "$REBUILD" = "1" ] || [ ! -x "$PCC_PY" ] || [ ! -x "$PCC_BUILD/Programs/_testembed" ] || [ ! -f "$PCC_BUILD/pybuilddir.txt" ]; then
  echo "[INFO] Building Proteus Tier 2 (build_all, --with-computed-gotos) in $PCC_BUILD (-j$BUILD_JOBS, MemoryMax=$MEM_MAX)..."
  rm -rf "$PCC_BUILD"
  mkdir -p "$PCC_BUILD/Modules"
  # CPython 3.12 configure unconditionally appends literal `-I$(srcdir)/Modules/_sqlite`
  # during sqlite3.h probing, which proteus-cc's CWE-78 -I check intentionally rejects.
  # Enable _sqlite3 cleanly via Modules/Setup.local where make expands $(srcdir).
  if [ -f /usr/include/sqlite3.h ]; then
    cat > "$PCC_BUILD/Modules/Setup.local" <<'EOF'
*shared*
_sqlite3 _sqlite/blob.c _sqlite/connection.c _sqlite/cursor.c _sqlite/microprotocols.c _sqlite/module.c _sqlite/prepare_protocol.c _sqlite/row.c _sqlite/statement.c _sqlite/util.c -I$(srcdir)/Modules/_sqlite -DHAVE_LIBSQLITE3 -DPY_SQLITE_HAVE_SERIALIZE -lsqlite3
EOF
  fi
  (cd "$PCC_BUILD" && "$SRC_DIR/configure" CC="$PCC" \
    CPPFLAGS="-isystem /usr/include/x86_64-linux-gnu -isystem /usr/include" \
    CFLAGS="-std=c11 -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include" \
    LDFLAGS="-Wl,-Bsymbolic-functions" \
    --with-computed-gotos --without-ensurepip > configure.log 2>&1)
  run_capped bash -c "cd '$PCC_BUILD' && make -j'$BUILD_JOBS' \
    LIBMPDEC_CFLAGS='-I\$(srcdir)/Modules/_decimal/libmpdec -DCONFIG_64=1 -DANSI=1 \$(PY_STDMODULE_CFLAGS) \$(CCSHARED)' \
    MODULE__DECIMAL_CFLAGS='-I\$(srcdir)/Modules/_decimal/libmpdec -DCONFIG_64=1 -DANSI=1' \
    build_all > make_t2.log 2>&1"
fi

# 3. Audit computed gotos, dynamic .so parity, 0 TEXTREL, checksharedmods, and _testembed
grep -q '^#define HAVE_COMPUTED_GOTOS 1$' "$PCC_BUILD/pyconfig.h" || { echo "[FAIL] HAVE_COMPUTED_GOTOS!=1"; exit 1; }
grep -q '^#define USE_COMPUTED_GOTOS 1$' "$PCC_BUILD/pyconfig.h" || { echo "[FAIL] USE_COMPUTED_GOTOS!=1"; exit 1; }

AUDIT_JSON="$ROOT/build/tests/cpython_official_tier2/build_audit.json"
mkdir -p "$(dirname "$AUDIT_JSON")"

python3 - "$GCC_BUILD" "$PCC_BUILD" "$AUDIT_JSON" <<'PY'
import glob, json, os, subprocess, sys

gcc_dir, pcc_dir, audit_out = sys.argv[1:]
gcc_sos = sorted(os.path.basename(p) for p in glob.glob(os.path.join(gcc_dir, "Modules", "*.cpython-312-x86_64-linux-gnu.so")))
pcc_sos = sorted(os.path.basename(p) for p in glob.glob(os.path.join(pcc_dir, "Modules", "*.cpython-312-x86_64-linux-gnu.so")))

only_gcc = sorted(set(gcc_sos) - set(pcc_sos))
only_pcc = sorted(set(pcc_sos) - set(gcc_sos))
textrels = []
for name in pcc_sos:
    path = os.path.join(pcc_dir, "Modules", name)
    out = subprocess.check_output(["readelf", "-d", path], text=True)
    if "TEXTREL" in out:
        textrels.append(name)

gcc_te_r = subprocess.run([os.path.join(gcc_dir, "Programs", "_testembed"), "--list"], cwd=gcc_dir, capture_output=True, text=True)
pcc_te_r = subprocess.run([os.path.join(pcc_dir, "Programs", "_testembed"), "--list"], cwd=pcc_dir, capture_output=True, text=True)
gcc_te = [l.strip() for l in (gcc_te_r.stdout + "\n" + gcc_te_r.stderr).splitlines() if l.strip().startswith("test_")]
pcc_te = [l.strip() for l in (pcc_te_r.stdout + "\n" + pcc_te_r.stderr).splitlines() if l.strip().startswith("test_")]

audit = {
    "gcc_so_count": len(gcc_sos),
    "proteus_so_count": len(pcc_sos),
    "so_exact_match": (gcc_sos == pcc_sos),
    "only_in_gcc": only_gcc,
    "only_in_proteus": only_pcc,
    "textrel_count": len(textrels),
    "textrel_modules": textrels,
    "proteus_so_modules": [s.split(".")[0] for s in pcc_sos],
    "testembed_tests_count": len(pcc_te),
    "testembed_list_match": (gcc_te == pcc_te),
}
with open(audit_out, "w", encoding="utf-8") as f:
    json.dump(audit, f, indent=2)
    f.write("\n")

if only_gcc:
    print(f"[FAIL] Missing .so modules vs GCC ({len(only_gcc)}): {only_gcc}", file=sys.stderr)
    sys.exit(1)
if textrels:
    print(f"[FAIL] TEXTREL detected in {len(textrels)} .so modules: {textrels}", file=sys.stderr)
    sys.exit(1)
if gcc_te != pcc_te:
    print("[FAIL] Programs/_testembed --list mismatch between GCC and Proteus", file=sys.stderr)
    sys.exit(1)
print(f"[PASS] 2. Dynamic .so audit: {len(pcc_sos)}/{len(gcc_sos)} exact match, 0 TEXTREL, _testembed={len(pcc_te)} tests matched")
PY

make -C "$GCC_BUILD" checksharedmods > "$ROOT/build/tests/cpython_official_tier2/gcc_checksharedmods.log" 2>&1
make -C "$PCC_BUILD" checksharedmods > "$ROOT/build/tests/cpython_official_tier2/pcc_checksharedmods.log" 2>&1
echo "[PASS] 3. make checksharedmods passed on both GCC and Proteus (0 failed on import)"

# 4. Run full official regrtest differential oracle (resumable, process-group timeout safe)
WORK_DIR="$ROOT/build/tests/cpython_official_tier2"
CHECKPOINT="$WORK_DIR/checkpoint.jsonl"
REG_DIR="$WORK_DIR/regressions"
if [ "$RESUME" = "0" ] && [ -z "$FILTER_REGEX" ] && [ "$LIMIT" = "0" ]; then
  rm -f "$CHECKPOINT"
  rm -rf "$REG_DIR"
fi
mkdir -p "$WORK_DIR" "$REG_DIR"

run_capped python3 - \
  "$GCC_BUILD" "$PCC_BUILD" "$WORK_DIR" "$CHECKPOINT" "$REG_DIR" \
  "$AUDIT_JSON" "$REPORT_JSON" "$REPORT_MD" \
  "$JOBS" "$TIMEOUT_SEC" "$RESUME" "$AUTO_BISECT" "$STRICT_GAPS" "$FILTER_REGEX" "$LIMIT" <<'PY'
import concurrent.futures
import datetime
import glob
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time

(
    gcc_dir, pcc_dir, work_dir, ckpt_path, reg_dir,
    audit_json_path, report_json_path, report_md_path,
    jobs_s, timeout_s, resume_s, auto_bisect_s, strict_gaps_s, filter_re, limit_s
) = sys.argv[1:]

jobs = max(1, int(jobs_s))
timeout_sec = max(5, int(timeout_s))
resume = (resume_s == "1")
auto_bisect = (auto_bisect_s == "1")
strict_gaps = (strict_gaps_s == "1")
limit = max(0, int(limit_s))

# Explicitly tracked unimplemented language/debug features (NOT silent skips:
# every suite still executes and any CRASH or TIMEOUT immediately fails as a
# hard COMPILER_REGRESSION).
TRACKED_FEATURE_GAPS = {
    "test_ctypes": {
        "issue": "#1386",
        "reason": "x86-64 SysV 80-bit x87 long double (f80) ABI mismatch with host libffi (3/524 longdouble tests)",
    },
    "test.test_gdb.test_misc": {
        "issue": "#1387",
        "reason": "DWARF-4 .debug_info type/static-subprogram DIE emission for gdb python-gdb.py",
    },
    "test.test_gdb.test_pretty_print": {
        "issue": "#1387",
        "reason": "DWARF-4 .debug_info type/static-subprogram DIE emission for gdb python-gdb.py",
    },
}

gcc_py = os.path.join(gcc_dir, "python")
pcc_py = os.path.join(pcc_dir, "python")

raw_list = subprocess.check_output([gcc_py, "-B", "-m", "test", "--list-tests"], text=True)
all_suites = []
for line in raw_list.splitlines():
    mod = line.strip()
    if mod and re.match(r"^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$", mod):
        all_suites.append(mod)

suites = list(all_suites)
if filter_re:
    pat = re.compile(filter_re)
    suites = [m for m in suites if pat.search(m)]
if limit > 0:
    suites = suites[:limit]

# Load existing checkpoint if resuming
completed = {}
if resume and os.path.exists(ckpt_path):
    with open(ckpt_path, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                rec = json.loads(line)
                m = rec.get("module")
                if m:
                    completed[m] = rec
            except Exception:
                pass

pending = [m for m in suites if m not in completed]
print(f"[INFO] Official regrtest suites: total={len(all_suites)}, selected={len(suites)}, cached={len(suites)-len(pending)}, pending={len(pending)}, jobs={jobs}, timeout={timeout_sec}s", flush=True)

def classify(rc, timed_out, out_txt, err_txt):
    if timed_out or rc in (124, 137) or "timed out" in out_txt:
        return "TIMEOUT"
    if rc < 0 or rc > 128 or "Fatal Python error:" in err_txt or "Fatal Python error:" in out_txt:
        return "CRASH"
    if rc == 0:
        has_ok = bool(re.search(r"^\d+ tests? OK\.", out_txt, re.M))
        has_skip = bool(re.search(r"^\d+ tests? skipped:", out_txt, re.M)) or ("skipped --" in out_txt and not has_ok)
        if has_skip and not has_ok:
            return "SKIP"
        return "PASS"
    return "FAIL"

def run_one(pybin, mod, extra_env=None):
    td = tempfile.mkdtemp(prefix=f"t2_{mod}_", dir=work_dir)
    env = os.environ.copy()
    env.pop("PROTEUS_GC_PROFILE", None)
    if extra_env:
        env.update(extra_env)
    cmd = [pybin, "-B", "-m", "test", "-u", "none", f"--timeout={timeout_sec}", f"--tempdir={td}", mod]
    t0 = time.monotonic()
    timed_out = False
    rc = 0
    out_txt = ""
    err_txt = ""
    try:
        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            errors="replace",
            env=env,
            start_new_session=True,
        )
        try:
            out_txt, err_txt = proc.communicate(timeout=timeout_sec + 15)
            rc = proc.returncode
        except subprocess.TimeoutExpired:
            timed_out = True
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            try:
                out_txt, err_txt = proc.communicate(timeout=5)
            except Exception:
                pass
            rc = 124
    finally:
        shutil.rmtree(td, ignore_errors=True)
    dt_ms = int((time.monotonic() - t0) * 1000)
    st = classify(rc, timed_out, out_txt, err_txt)
    return st, rc, dt_ms, out_txt, err_txt

def is_regression_pair(g_st, p_st):
    if g_st == "PASS" and p_st != "PASS":
        return True
    if g_st != "CRASH" and p_st == "CRASH":
        return True
    if g_st == "SKIP" and p_st in ("FAIL", "TIMEOUT", "CRASH"):
        return True
    return False

def bisect_so_for_module(mod):
    """Binary-search over dynamic .so modules using GCC python + swapped PYTHONPATH."""
    gcc_sos = sorted(os.path.basename(p) for p in glob.glob(os.path.join(gcc_dir, "Modules", "*.cpython-312-x86_64-linux-gnu.so")))
    pcc_sos = set(os.path.basename(p) for p in glob.glob(os.path.join(pcc_dir, "Modules", "*.cpython-312-x86_64-linux-gnu.so")))
    # Exclude _testinternalcapi since it reads _PyRuntimeState directly (different tracemalloc_frame packing)
    common_sos = [s for s in gcc_sos if s in pcc_sos and not s.startswith("_testinternalcapi.")]
    if not common_sos:
        return {"kind": "none", "reason": "no_common_so"}

    tmp_so = tempfile.mkdtemp(prefix=f"so_bisect_{mod}_", dir=work_dir)
    try:
        def test_prefix(k):
            d = os.path.join(tmp_so, f"k_{k}")
            if os.path.exists(d):
                shutil.rmtree(d)
            os.makedirs(d)
            for idx, name in enumerate(common_sos):
                src = os.path.join(pcc_dir if idx < k else gcc_dir, "Modules", name)
                os.symlink(src, os.path.join(d, name))
            st, _, _, _, _ = run_one(gcc_py, mod, extra_env={"PYTHONPATH": d})
            shutil.rmtree(d, ignore_errors=True)
            return st == "PASS"

        if test_prefix(len(common_sos)):
            return {"kind": "core_or_internalcapi", "reason": "gcc_py_with_all_proteus_so_passed"}
        if not test_prefix(0):
            return {"kind": "inconclusive", "reason": "gcc_py_with_gcc_so_failed"}

        lo, hi, steps = 0, len(common_sos), 0
        while hi - lo > 1:
            mid = (lo + hi) // 2
            steps += 1
            if test_prefix(mid):
                lo = mid
            else:
                hi = mid
        return {
            "kind": "dynamic_so",
            "culprit_so": common_sos[lo],
            "steps": steps,
            "total_so": len(common_sos),
        }
    finally:
        shutil.rmtree(tmp_so, ignore_errors=True)

lock = threading.Lock()
done_counter = [len(suites) - len(pending)]
reg_counter = [sum(1 for m in suites if m in completed and completed[m].get("verdict") == "COMPILER_REGRESSION")]
t_start = time.monotonic()

def eval_suite(mod):
    g1_st, g1_rc, g1_ms, g1_out, g1_err = run_one(gcc_py, mod)
    p1_st, p1_rc, p1_ms, p1_out, p1_err = run_one(pcc_py, mod)

    retried = False
    g_st, g_rc, g_ms, g_out, g_err = g1_st, g1_rc, g1_ms, g1_out, g1_err
    p_st, p_rc, p_ms, p_out, p_err = p1_st, p1_rc, p1_ms, p1_out, p1_err

    if g1_st != p1_st:
        retried = True
        g2_st, g2_rc, g2_ms, g2_out, g2_err = run_one(gcc_py, mod)
        p2_st, p2_rc, p2_ms, p2_out, p2_err = run_one(pcc_py, mod)
        g_st, g_rc, g_ms, g_out, g_err = g2_st, g2_rc, g2_ms, g2_out, g2_err
        p_st, p_rc, p_ms, p_out, p_err = p2_st, p2_rc, p2_ms, p2_out, p2_err
        if g2_st == p2_st or g2_st != g1_st or p2_st != p1_st:
            verdict = "FLAKY_ENV"
        elif is_regression_pair(g2_st, p2_st):
            if (not strict_gaps) and (mod in TRACKED_FEATURE_GAPS) and p2_st == "FAIL":
                verdict = "TRACKED_FEATURE_GAP"
            else:
                verdict = "COMPILER_REGRESSION"
        elif g2_st != "PASS" and p2_st == "PASS":
            verdict = "PROTEUS_BETTER"
        else:
            verdict = "MATCH_FAIL"
    else:
        if g1_st == "PASS":
            verdict = "MATCH_PASS"
        elif g1_st == "SKIP":
            verdict = "MATCH_SKIP"
        else:
            verdict = "MATCH_FAIL"

    bisect_info = None
    if verdict == "COMPILER_REGRESSION":
        mdir = os.path.join(reg_dir, mod)
        os.makedirs(mdir, exist_ok=True)
        for fn, txt in [("gcc.out", g_out), ("gcc.err", g_err), ("proteus.out", p_out), ("proteus.err", p_err)]:
            with open(os.path.join(mdir, fn), "w", encoding="utf-8") as f:
                f.write(txt)
        if auto_bisect:
            bisect_info = bisect_so_for_module(mod)

    rec = {
        "module": mod,
        "gcc_status": g_st,
        "gcc_rc": g_rc,
        "gcc_ms": g_ms,
        "proteus_status": p_st,
        "proteus_rc": p_rc,
        "proteus_ms": p_ms,
        "retried": retried,
        "verdict": verdict,
    }
    if bisect_info:
        rec["bisect"] = bisect_info
    if verdict == "TRACKED_FEATURE_GAP":
        rec["tracked_gap"] = TRACKED_FEATURE_GAPS[mod]

    with lock:
        completed[mod] = rec
        with open(ckpt_path, "a", encoding="utf-8") as f:
            f.write(json.dumps(rec) + "\n")
            f.flush()
        done_counter[0] += 1
        if verdict == "COMPILER_REGRESSION":
            reg_counter[0] += 1
        idx = done_counter[0]
        if verdict in ("COMPILER_REGRESSION", "TRACKED_FEATURE_GAP", "FLAKY_ENV", "PROTEUS_BETTER") or idx % 20 == 0 or idx == len(suites):
            elapsed = int(time.monotonic() - t_start)
            print(
                f"  [{idx:3d}/{len(suites):3d}] {mod:<28s} gcc={g_st:<7s}({g_ms:5d}ms) proteus={p_st:<7s}({p_ms:5d}ms) -> {verdict} (regs={reg_counter[0]}, {elapsed}s)",
                flush=True,
            )
    return rec

if pending:
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as ex:
        futs = [ex.submit(eval_suite, m) for m in pending]
        for fut in concurrent.futures.as_completed(futs):
            fut.result()

# Assemble ordered report over selected suites
results = [completed[m] for m in suites if m in completed]
counts = {
    "MATCH_PASS": 0,
    "MATCH_SKIP": 0,
    "MATCH_FAIL": 0,
    "FLAKY_ENV": 0,
    "PROTEUS_BETTER": 0,
    "TRACKED_FEATURE_GAP": 0,
    "COMPILER_REGRESSION": 0,
}
gcc_total_ms = 0
pcc_total_ms = 0
reg_mods = []
gap_mods = []
for r in results:
    v = r["verdict"]
    counts[v] = counts.get(v, 0) + 1
    gcc_total_ms += r["gcc_ms"]
    pcc_total_ms += r["proteus_ms"]
    if v == "COMPILER_REGRESSION":
        reg_mods.append(r["module"])
    elif v == "TRACKED_FEATURE_GAP":
        gap_mods.append(r["module"])

with open(audit_json_path, "r", encoding="utf-8") as f:
    audit = json.load(f)

summary = {
    "total_available": len(all_suites),
    "total_executed": len(results),
    "match_pass": counts["MATCH_PASS"],
    "match_skip": counts["MATCH_SKIP"],
    "match_fail": counts["MATCH_FAIL"],
    "flaky_env": counts["FLAKY_ENV"],
    "proteus_better": counts["PROTEUS_BETTER"],
    "tracked_feature_gaps": counts["TRACKED_FEATURE_GAP"],
    "tracked_gap_modules": gap_mods,
    "compiler_regressions": counts["COMPILER_REGRESSION"],
    "regression_modules": reg_mods,
    "gcc_total_ms": gcc_total_ms,
    "proteus_total_ms": pcc_total_ms,
    "ratio": round(pcc_total_ms / max(1, gcc_total_ms), 2),
}

payload = {
    "schema": "proteus.cpython312.official_regrtest_tier2.v1",
    "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "cpython_version": "3.12.12",
    "computed_gotos": True,
    "build_audit": audit,
    "summary": summary,
    "results": results,
}

os.makedirs(os.path.dirname(report_json_path), exist_ok=True)
with open(report_json_path, "w", encoding="utf-8") as f:
    json.dump(payload, f, indent=2)
    f.write("\n")

md_lines = [
    "# CPython 3.12.12 Official `regrtest` Tier 2 Differential Summary (Issue #1322)",
    "",
    f"- **Generated**: `{payload['generated_at']}`",
    f"- **Dynamic `.so` Extensions**: `{audit['proteus_so_count']} / {audit['gcc_so_count']}` (exact match: `{audit['so_exact_match']}`, `TEXTREL`: `{audit['textrel_count']}`)",
    f"- **`Programs/_testembed` Tests**: `{audit['testembed_tests_count']}` (list parity: `{audit['testembed_list_match']}`)",
    f"- **Suites Executed**: `{summary['total_executed']} / {summary['total_available']}` (`-u none --timeout={timeout_sec}`)",
    f"- **Cumulative Wall Time**: Proteus `{pcc_total_ms/1000:.2f}s` vs GCC `{gcc_total_ms/1000:.2f}s` (**`{summary['ratio']}x`**)",
    "",
    "| Verdict | Count |",
    "| :--- | ---: |",
    f"| `MATCH_PASS` | **{summary['match_pass']}** |",
    f"| `MATCH_SKIP` | {summary['match_skip']} |",
    f"| `MATCH_FAIL` | {summary['match_fail']} |",
    f"| `FLAKY_ENV` | {summary['flaky_env']} |",
    f"| `PROTEUS_BETTER` | {summary['proteus_better']} |",
    f"| `TRACKED_FEATURE_GAP` | {summary['tracked_feature_gaps']} |",
    f"| `COMPILER_REGRESSION` | **{summary['compiler_regressions']}** |",
    "",
]
if gap_mods:
    md_lines.append("## Tracked Unimplemented Feature Gaps (Zero Crashes / Follow-Up Issues Opened)")
    md_lines.append("")
    md_lines.append("| Module | GCC | Proteus | Tracking Issue | Reason |")
    md_lines.append("| :--- | :---: | :---: | :---: | :--- |")
    for r in results:
        if r["verdict"] == "TRACKED_FEATURE_GAP":
            g = r.get("tracked_gap", TRACKED_FEATURE_GAPS.get(r["module"], {}))
            md_lines.append(
                f"| `{r['module']}` | {r['gcc_status']} ({r['gcc_ms']}ms) | {r['proteus_status']} ({r['proteus_ms']}ms) | {g.get('issue', '-')} | {g.get('reason', '-')} |"
            )
    md_lines.append("")
if reg_mods:
    md_lines.append("## Confirmed Compiler Regressions")
    md_lines.append("")
    md_lines.append("| Module | GCC | Proteus | Bisect |")
    md_lines.append("| :--- | :---: | :---: | :--- |")
    for r in results:
        if r["verdict"] == "COMPILER_REGRESSION":
            b = r.get("bisect", {})
            btxt = b.get("culprit_so") or b.get("kind") or "-"
            md_lines.append(f"| `{r['module']}` | {r['gcc_status']} ({r['gcc_ms']}ms) | {r['proteus_status']} ({r['proteus_ms']}ms) | `{btxt}` |")
    md_lines.append("")

with open(report_md_path, "w", encoding="utf-8") as f:
    f.write("\n".join(md_lines) + "\n")

print("")
print("=== [Tier 2 Official regrtest Summary] ===")
for k in ("total_executed", "match_pass", "match_skip", "match_fail", "flaky_env", "proteus_better", "tracked_feature_gaps", "compiler_regressions", "ratio"):
    print(f"  {k:<22s}: {summary[k]}")
print(f"  JSON Report           : {report_json_path}")
print(f"  Markdown Summary      : {report_md_path}")
if reg_mods:
    print(f"[FAIL] {len(reg_mods)} confirmed COMPILER_REGRESSION(s): {', '.join(reg_mods)}")
    print(f"       Logs saved under: {reg_dir}")
    sys.exit(1)
print(f"[PASS] CPython 3.12.12 Official regrtest Tier 2: 0 COMPILER_REGRESSIONS across {summary['total_executed']} suites!")
PY
