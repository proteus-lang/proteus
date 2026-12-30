#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 3g: Multi-Backend Output Size, Basic-Block
# Count & Forbidden-Symbol Ratchet Gate (Issue #1355)
#
# Modes:
#   default      Measure 5 representative fixtures x all backends +
#                Playground preview Wasm (#!dce=1), write deterministic
#                JSON report to build/tests/test_backend_dce_ratchet/
#                ratchet_report.json, enforce caps & semantic parity.
#   --self-test  Feed synthetic forbidden-symbol, BB-bloat, byte-bloat,
#                and missing-export violations to the Python evaluator
#                and verify Fail-Closed non-zero exit for every case.
#
# Security:
#   - Isolated workdir under build/tests/test_backend_dce_ratchet/
#   - All shell variables double-quoted; zero eval; Python json.dump
# =======================================================================
set -euo pipefail

BOOT="${BOOT:-./bin/proteus-boot}"
PCC="${PCC:-./bin/proteus-cc}"
PVM="${PVM:-./bin/proteus-vm}"
PREVIEW_WASM="${PREVIEW_WASM:-build/proteus-codegen-preview.wasm}"
OUT_DIR="build/tests/test_backend_dce_ratchet"
REPORT_JSON="${OUT_DIR}/ratchet_report.json"

MODE="run"
if [ "${1:-}" = "--self-test" ]; then
  MODE="self-test"
elif [ -n "${1:-}" ]; then
  echo "Usage: $0 [--self-test]" >&2
  exit 2
fi

if [ "$MODE" = "self-test" ]; then
  echo "=== [Self-Test] Backend DCE Ratchet Fail-Closed Negative Checks ==="
  python3 - <<'PY'
import sys

def eval_entry(label, entry, cap):
    errs = []
    if "max_bytes" in cap and entry["bytes_on"] > cap["max_bytes"]:
        errs.append(f"{label}: bytes_on {entry['bytes_on']} > max_bytes {cap['max_bytes']}")
    if "max_bbs" in cap and entry["bb_count"] > cap["max_bbs"]:
        errs.append(f"{label}: bb_count {entry['bb_count']} > max_bbs {cap['max_bbs']}")
    if "max_tramps" in cap and entry["trampoline_count"] > cap["max_tramps"]:
        errs.append(f"{label}: trampoline_count {entry['trampoline_count']} > max_tramps {cap['max_tramps']}")
    if entry.get("forbidden_hits"):
        errs.append(f"{label}: forbidden symbols present: {entry['forbidden_hits']}")
    if entry.get("missing_required"):
        errs.append(f"{label}: missing required symbols/exports: {entry['missing_required']}")
    return errs

ok_entry = {
    "bytes_on": 1492,
    "bb_count": 0,
    "trampoline_count": 0,
    "forbidden_hits": [],
    "missing_required": [],
}
ok_cap = {"max_bytes": 1650, "max_bbs": 0, "max_tramps": 0}

cases = [
    ("control valid", ok_entry, ok_cap, False),
    ("forbidden symbol injected", {**ok_entry, "forbidden_hits": ["*scm-mem*"]}, ok_cap, True),
    ("BB count bloat", {**ok_entry, "bb_count": 4}, ok_cap, True),
    ("byte size bloat", {**ok_entry, "bytes_on": 9999}, ok_cap, True),
    ("missing required export", {**ok_entry, "missing_required": ["discount_eval_discount"]}, ok_cap, True),
]

failed = 0
for name, entry, cap, expect_fail in cases:
    errs = eval_entry(name, entry, cap)
    got_fail = len(errs) > 0
    if got_fail == expect_fail:
        print(f"  [PASS] self-test: {name} -> {'REJECTED' if got_fail else 'ACCEPTED'}")
    else:
        print(f"  [FAIL] self-test: {name} (got_fail={got_fail}, expect_fail={expect_fail}, errs={errs})")
        failed += 1

sys.exit(1 if failed else 0)
PY
  echo "=== Self-Test Summary: ALL 5/5 PASSED ==="
  exit 0
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

# Write representative fixtures (isolated inside build/tests/test_backend_dce_ratchet/)
printf '%s\n' '(+ 1 1)' > "$OUT_DIR/min_add.scm"
cat <<'EOF' > "$OUT_DIR/fib10.scm"
(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF
cat <<'EOF' > "$OUT_DIR/c99_hello.c"
#include <stdio.h>
static int unused_helper_dead(int x) { return x * 17 + 31; }
static int fib(int n) { return (n < 2) ? n : fib(n - 1) + fib(n - 2); }
int main(void) {
    printf("fib10=%d\n", fib(10));
    return 0;
}
EOF
cat <<'EOF' > "$OUT_DIR/c99_lib_subset.c"
#include <stdint.h>
static uint32_t dead_crc_unused(uint32_t x) { return (x ^ 0xdeadbeefU) * 2654435761U; }
static int32_t dead_helper2(int32_t a, int32_t b) { return a * 13 - b * 7; }
int32_t sum_range(int32_t n) {
    int32_t acc = 0;
    for (int32_t i = 1; i <= n; i++) acc += i;
    return acc;
}
int32_t mix_hash(int32_t a, int32_t b) {
    return (a * 31) ^ (b + 17);
}
EOF

echo "=== [1/3] Multi-Backend Output Size, BB Count & Forbidden-Symbol Ratchet ==="
BOOT="$BOOT" PCC="$PCC" PVM="$PVM" PREVIEW_WASM="$PREVIEW_WASM" OUT_DIR="$OUT_DIR" REPORT_JSON="$REPORT_JSON" python3 - <<'PY'
import json
import os
import re
import shutil
import subprocess
import sys

BOOT = os.environ["BOOT"]
PCC = os.environ["PCC"]
PVM = os.environ["PVM"]
PREVIEW_WASM = os.environ["PREVIEW_WASM"]
OUT_DIR = os.environ["OUT_DIR"]
REPORT_JSON = os.environ["REPORT_JSON"]

def run(cmd, env=None):
    merged_env = os.environ.copy()
    if env:
        merged_env.update(env)
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=merged_env)

def parse_wasm(path):
    b = open(path, "rb").read()
    if b[:4] != b"\x00asm":
        raise ValueError(f"invalid wasm magic in {path}")
    i = 8
    def uleb():
        nonlocal i
        v = 0
        s = 0
        while True:
            c = b[i]
            i += 1
            v |= (c & 0x7F) << s
            if not (c & 0x80):
                return v
            s += 7
    funcs = 0
    pages = 0
    exports = []
    while i < len(b):
        sid = b[i]
        i += 1
        slen = uleb()
        end = i + slen
        if sid == 3:
            funcs = uleb()
        elif sid == 5:
            cnt = uleb()
            if cnt > 0:
                _flags = uleb()
                pages = uleb()
        elif sid == 7:
            cnt = uleb()
            for _ in range(cnt):
                nl = uleb()
                exports.append(b[i:i + nl].decode("utf-8", errors="replace"))
                i += nl
                _kind = b[i]
                i += 1
                _idx = uleb()
        i = end
    return {"funcs": funcs, "pages": pages, "exports": exports}

def analyze_text(text, backend):
    lines = text.count("\n")
    if backend in ("scheme", "scheme-high", "scheme-lib"):
        helpers = len(re.findall(r"^\(define\s+\(?scm-", text, re.M))
        bbs = len(re.findall(r"\(bb_[A-Za-z0-9_]+\s*\(", text))
        tramps = len(re.findall(r"\(bb_[A-Za-z0-9_]+\s*\(lambda\s*\([^)]*\)\s*\(bb_[A-Za-z0-9_]+\s*\)\)\)", text))
    elif backend == "c":
        helpers = len(re.findall(r"^\s*static\s+.*proteus_", text, re.M))
        bbs = len(re.findall(r"^\s*(?!default\b|case\b)[A-Za-z_][A-Za-z0-9_]*:\s*;?\s*$", text, re.M))
        tramps = 0
    else:
        helpers = len(re.findall(r"^[A-Za-z_][A-Za-z0-9_]*:\s*$", text, re.M))
        bbs = len(re.findall(r"^\.L[A-Za-z0-9_]+:\s*$", text, re.M))
        tramps = 0
    return lines, helpers, bbs, tramps

SCM_MIN_FORBIDDEN = [
    "*scm-mem*", "scm-init-memory!", "*scm-tls-base*", "*scm-hp*",
    "scm-make-fregs", "scm-make-flags", "scm-cc?", "scm-u8",
    "bin_imm_slow", "bb___scm_cont_", "bb__x2e_L_hot_exit_",
]
C_MIN_FORBIDDEN = [
    "proteus_platform_alloc_heap", "proteus_gc_collect", "proteus_gc_state",
    "reg_f0", "cmp_pf", "bin_imm_slow",
]

MATRIX = [
    # min_add
    ("min_add", f"{OUT_DIR}/min_add.scm", "scm", "scheme",
     {"max_bytes": 1650, "max_bbs": 0, "max_tramps": 0, "forbidden": SCM_MIN_FORBIDDEN}),
    ("min_add", f"{OUT_DIR}/min_add.scm", "scm", "scheme-high",
     {"max_bytes": 1620, "max_bbs": 0, "max_tramps": 0, "forbidden": SCM_MIN_FORBIDDEN}),
    ("min_add", f"{OUT_DIR}/min_add.scm", "scm", "c",
     {"max_bytes": 6300, "max_bbs": 0, "forbidden": C_MIN_FORBIDDEN}),
    ("min_add", f"{OUT_DIR}/min_add.scm", "scm", "x86_64",
     {"max_bytes": 32000, "max_bbs": 130}),
    ("min_add", f"{OUT_DIR}/min_add.scm", "scm", "aarch64",
     {"max_bytes": 2100, "max_bbs": 0}),
    ("min_add", f"{OUT_DIR}/min_add.scm", "scm", "wasm",
     {"max_bytes": 2100, "max_wasm_pages": 8, "min_wasm_func_drop": 5}),
    # fib10
    ("fib10", f"{OUT_DIR}/fib10.scm", "scm", "scheme",
     {"max_bytes": 11900, "max_bbs": 22, "forbidden": ["scm-make-fregs", "scm-init-memory!", "*scm-hp*", "scm-u8"]}),
    ("fib10", f"{OUT_DIR}/fib10.scm", "scm", "scheme-high",
     {"max_bytes": 10600, "max_bbs": 22, "forbidden": ["*scm-mem*", "scm-init-memory!", "scm-u8"]}),
    ("fib10", f"{OUT_DIR}/fib10.scm", "scm", "c",
     {"max_bytes": 16500, "max_bbs": 14, "forbidden": ["proteus_platform_alloc_heap", "proteus_gc_collect", "proteus_gc_state"]}),
    ("fib10", f"{OUT_DIR}/fib10.scm", "scm", "x86_64",
     {"max_bytes": 40500, "max_bbs": 140}),
    ("fib10", f"{OUT_DIR}/fib10.scm", "scm", "aarch64",
     {"max_bytes": 8500, "max_bbs": 8}),
    ("fib10", f"{OUT_DIR}/fib10.scm", "scm", "wasm",
     {"max_bytes": 2900, "max_wasm_pages": 8, "min_wasm_func_drop": 5}),
    # c99_hello
    ("c99_hello", f"{OUT_DIR}/c99_hello.c", "c", "scheme",
     {"max_bytes": 19000, "max_bbs": 8, "forbidden": ["unused_helper_dead"]}),
    ("c99_hello", f"{OUT_DIR}/c99_hello.c", "c", "scheme-high",
     {"max_bytes": 19100, "max_bbs": 8, "forbidden": ["unused_helper_dead"]}),
    ("c99_hello", f"{OUT_DIR}/c99_hello.c", "c", "c",
     {"max_bytes": 7500, "max_bbs": 4, "forbidden": ["unused_helper_dead"]}),
    ("c99_hello", f"{OUT_DIR}/c99_hello.c", "c", "x86_64",
     {"max_bytes": 1350, "max_bbs": 6, "forbidden": ["unused_helper_dead"]}),
    # discount_rules
    ("discount_rules", "examples/export/discount_rules.scm", "export", "scheme",
     {"max_bytes": 26700, "required": ["eval_discount"]}),
    ("discount_rules", "examples/export/discount_rules.scm", "export", "scheme-high",
     {"max_bytes": 26800, "required": ["eval_discount"]}),
    ("discount_rules", "examples/export/discount_rules.scm", "export", "c",
     {"max_bytes": 26100, "required": ["proteus_fn_eval_discount", "proteus_fn_checksum_bytes", "proteus_fn_echo_bytes"]}),
    ("discount_rules", "examples/export/discount_rules.scm", "export", "x86_64",
     {"max_bytes": 118000, "required": ["proteus_fn_eval_discount", "proteus_fn_checksum_bytes", "proteus_fn_echo_bytes"]}),
    ("discount_rules", "examples/export/discount_rules.scm", "export", "aarch64",
     {"max_bytes": 29000, "required": ["proteus_fn_eval_discount", "proteus_fn_checksum_bytes", "proteus_fn_echo_bytes"]}),
    ("discount_rules", "examples/export/discount_rules.scm", "export", "wasm",
     {"max_bytes": 6200, "required_exports": ["discount_eval_discount", "discount_checksum_bytes", "discount_echo_bytes"]}),
    # c99_lib_subset
    ("c99_lib_subset", f"{OUT_DIR}/c99_lib_subset.c", "clib", "scheme-lib",
     {"max_bytes": 14300, "max_bbs": 8, "forbidden": ["dead_crc_unused", "dead_helper2"], "required": ["clib-sum-range", "clib-mix-hash"]}),
    ("c99_lib_subset", f"{OUT_DIR}/c99_lib_subset.c", "clib", "c",
     {"max_bytes": 7600, "max_bbs": 8, "required": ["sum_range", "mix_hash"]}),
]

results = []
errors = []

for name, src, kind, backend, cap in MATRIX:
    ext = ".wasm" if backend == "wasm" else (".c" if backend == "c" else (".s" if backend in ("x86_64", "aarch64") else ".scm"))
    if backend == "scheme-lib":
        ext = ".sld"
    out_off = f"{OUT_DIR}/{name}_{backend}_off{ext}"
    out_on = f"{OUT_DIR}/{name}_{backend}_on{ext}"
    if kind == "scm":
        cmd_off = [BOOT, f"--target={backend}", "--no-dce-output", src, "-o", out_off]
        cmd_on = [BOOT, f"--target={backend}", "--dce-output", src, "-o", out_on]
    elif kind == "export":
        cmd_off = [BOOT, f"--target={backend}", "--module-name=discount", "--no-dce-output", src, "-o", out_off]
        cmd_on = [BOOT, f"--target={backend}", "--module-name=discount", "--dce-output", src, "-o", out_on]
    elif kind == "c":
        extra = ["-S"] if backend in ("c", "x86_64", "aarch64") else []
        cmd_off = [PCC] + extra + [f"--target={backend}", "--no-dce-output", src, "-o", out_off]
        cmd_on = [PCC] + extra + [f"--target={backend}", "--dce-output", src, "-o", out_on]
    else:
        if backend == "scheme-lib":
            cmd_off = [PCC, "--target=scheme-lib", "--no-dce-output", "--scheme-lib-name=test.clib", "--scheme-lib-prefix=clib-", src, "-o", out_off]
            cmd_on = [PCC, "--target=scheme-lib", "--dce-output", "--scheme-lib-name=test.clib", "--scheme-lib-prefix=clib-", src, "-o", out_on]
        else:
            # -shared preserves public library entrypoints in C target output (Fail-Closed)
            cmd_off = [PCC, "-shared", "-S", "--target=c", "--no-dce-output", src, "-o", out_off]
            cmd_on = [PCC, "-shared", "-S", "--target=c", "--dce-output", src, "-o", out_on]

    r_off = run(cmd_off)
    r_on = run(cmd_on)
    if r_off.returncode != 0 or r_on.returncode != 0:
        msg = f"{name}/{backend}: compile failed (off={r_off.returncode}, on={r_on.returncode}): {r_on.stderr[:200]}"
        errors.append(msg)
        print(f"  [FAIL] {msg}")
        continue

    bytes_off = os.path.getsize(out_off)
    bytes_on = os.path.getsize(out_on)
    reduction_pct = round((1.0 - bytes_on / bytes_off) * 100.0, 1) if bytes_off > 0 else 0.0
    forb_hits = []
    missing_req = []
    entry = {
        "fixture": name,
        "backend": backend,
        "bytes_off": bytes_off,
        "bytes_on": bytes_on,
        "reduction_pct": reduction_pct,
        "lines_on": 0,
        "helper_count": 0,
        "bb_count": 0,
        "trampoline_count": 0,
        "forbidden_hits": forb_hits,
    }

    if backend == "wasm":
        w_off = parse_wasm(out_off)
        w_on = parse_wasm(out_on)
        entry["wasm_funcs_off"] = w_off["funcs"]
        entry["wasm_funcs_on"] = w_on["funcs"]
        entry["wasm_pages_off"] = w_off["pages"]
        entry["wasm_pages_on"] = w_on["pages"]
        if "max_wasm_pages" in cap and w_on["pages"] > cap["max_wasm_pages"]:
            errors.append(f"{name}/{backend}: wasm_pages {w_on['pages']} > {cap['max_wasm_pages']}")
        if "min_wasm_func_drop" in cap:
            dropped = w_off["funcs"] - w_on["funcs"]
            if dropped < cap["min_wasm_func_drop"]:
                errors.append(f"{name}/{backend}: wasm func drop {dropped} < {cap['min_wasm_func_drop']}")
        for sym in cap.get("required_exports", []):
            if sym not in w_on["exports"]:
                missing_req.append(sym)
    else:
        txt = open(out_on, "r", encoding="utf-8", errors="replace").read()
        lines_on, helpers, bbs, tramps = analyze_text(txt, backend)
        entry["lines_on"] = lines_on
        entry["helper_count"] = helpers
        entry["bb_count"] = bbs
        entry["trampoline_count"] = tramps
        for sym in cap.get("forbidden", []):
            if sym in txt:
                forb_hits.append(sym)
        for sym in cap.get("required", []):
            if sym not in txt:
                missing_req.append(sym)
        if "max_bbs" in cap and bbs > cap["max_bbs"]:
            errors.append(f"{name}/{backend}: bb_count {bbs} > max_bbs {cap['max_bbs']}")
        if "max_tramps" in cap and tramps > cap["max_tramps"]:
            errors.append(f"{name}/{backend}: trampoline_count {tramps} > max_tramps {cap['max_tramps']}")

    if bytes_on > cap["max_bytes"]:
        errors.append(f"{name}/{backend}: bytes_on {bytes_on} > max_bytes {cap['max_bytes']}")
    if forb_hits:
        errors.append(f"{name}/{backend}: forbidden symbols present: {forb_hits}")
    if missing_req:
        errors.append(f"{name}/{backend}: missing required symbols/exports: {missing_req}")

    entry_errs = [e for e in errors if e.startswith(f"{name}/{backend}:")]
    entry["status"] = "FAIL" if entry_errs else "PASS"
    results.append(entry)
    print(f"  [{entry['status']}] {name:14s}/{backend:11s} {bytes_off:7d} -> {bytes_on:7d} B ({reduction_pct:5.1f}%) lines={entry['lines_on']:4d} h={entry['helper_count']:2d} bb={entry['bb_count']:3d} tr={entry['trampoline_count']}")

# Playground preview Wasm check
preview_results = []
if os.path.isfile(PREVIEW_WASM) and shutil.which("node"):
    print("=== [2/3] Playground Preview Wasm (#!dce=1) Ratchet ===")
    js = r"""
import fs from "node:fs";
const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);
const mod = await WebAssembly.compile(fs.readFileSync(process.env.PREVIEW_WASM));
const targets = ["scheme", "scheme-high", "c", "x86-64", "aarch64"];
const cbSrc = "(let ((x (+ 10 20)) (unused (* 7 8))) (if (> x 25) (+ x 12) (+ unused 99)))\n";
const out = {};
for (const tgt of targets) {
  const runP = async (dce, src) => {
    const h = createProteusHost({ stdin: `#!target=${tgt}\n#!mode=scheme\n#!dce=${dce}\n${src}`, maxOutputBytes: 512 * 1024 });
    const inst = await WebAssembly.instantiate(mod, h.imports);
    h.setMemory(inst.exports.memory);
    const rc = Number(inst.exports.proteus_main());
    if (rc !== 0) throw new Error(`preview ${tgt} dce=${dce} rc=${rc}`);
    return h.getStdout().slice(3).split("\x1f")[0];
  };
  out[tgt] = { off: await runP(0, "(+ 1 1)\n"), on: await runP(1, "(+ 1 1)\n") };
  if (tgt === "scheme" || tgt === "c" || tgt === "aarch64") {
    out[`const_branch/${tgt}`] = { off: await runP(0, cbSrc), on: await runP(1, cbSrc) };
  }
}
console.log(JSON.stringify(out));
"""
    rp = run(["node", "--input-type=module", "-e", js], env={"PREVIEW_WASM": PREVIEW_WASM})
    if rp.returncode != 0:
        errors.append(f"preview_wasm: node failed: {rp.stderr[:200]}")
        print(f"  [FAIL] preview_wasm: {rp.stderr[:200]}")
    else:
        pdata = json.loads(rp.stdout)
        pcaps = {
            "scheme": {"max_bytes": 1700, "forbidden": ["bin_imm_slow", "*scm-mem*", "scm-make-fregs", "scm-make-flags", "scm-set-cmp!", "scm-cc?", "scm-u8", "bb___scm_cont_"]},
            "scheme-high": {"max_bytes": 1650, "forbidden": ["bin_imm_slow", "*scm-mem*", "scm-make-fregs", "scm-cc?", "scm-u8", "bb___scm_cont_"]},
            "c": {"max_bytes": 6400, "forbidden": ["bin_imm_slow", "proteus_platform_alloc_heap", "proteus_gc_collect", "proteus_gc_state"]},
            "x86-64": {"max_bytes": 32000, "forbidden": ["bin_imm_slow"]},
            "aarch64": {"max_bytes": 2100, "forbidden": ["bin_imm_slow"]},
            "const_branch/scheme": {"max_bytes": 1800, "forbidden": ["bin_imm_slow", "*scm-mem*", "scm-make-fregs"]},
            "const_branch/c": {"max_bytes": 6200, "forbidden": ["bin_imm_slow", "proteus_gc_collect"]},
            "const_branch/aarch64": {"max_bytes": 1900, "forbidden": ["bin_imm_slow"]},
        }
        for tgt, cap in pcaps.items():
            txt_off = pdata[tgt]["off"]
            txt_on = pdata[tgt]["on"]
            b_off = len(txt_off.encode("utf-8"))
            b_on = len(txt_on.encode("utf-8"))
            red = round((1.0 - b_on / b_off) * 100.0, 1) if b_off > 0 else 0.0
            hits = [s for s in cap["forbidden"] if s in txt_on]
            ok = (b_on <= cap["max_bytes"]) and (not hits)
            if b_on > cap["max_bytes"]:
                errors.append(f"preview/{tgt}: bytes_on {b_on} > max_bytes {cap['max_bytes']}")
            if hits:
                errors.append(f"preview/{tgt}: forbidden symbols present: {hits}")
            preview_results.append({
                "target": tgt,
                "bytes_off": b_off,
                "bytes_on": b_on,
                "reduction_pct": red,
                "forbidden_hits": hits,
                "status": "PASS" if ok else "FAIL",
            })
            print(f"  [{'PASS' if ok else 'FAIL'}] preview/{tgt:11s} {b_off:7d} -> {b_on:7d} B ({red:5.1f}%) forbidden={hits}")
else:
    print(f"=== [2/3] Playground Preview Wasm skipped ({PREVIEW_WASM} or node missing) ===")

report = {
    "issue": 1355,
    "preview_wasm_path": PREVIEW_WASM if preview_results else None,
    "results": results,
    "preview_wasm": preview_results,
    "errors": errors,
}
with open(REPORT_JSON, "w", encoding="utf-8") as f:
    json.dump(report, f, indent=2, sort_keys=True)
    f.write("\n")

if errors:
    print("\n=== RATCHET FAILURES ===")
    for e in errors:
        print(f"  - {e}")
    sys.exit(1)
print(f"\n[REPORT] Wrote {REPORT_JSON} ({len(results)} matrix entries, {len(preview_results)} preview entries)")
PY

echo "=== [3/3] Semantic Equivalence Sanity Checks ==="
PASS=0
FAIL=0
check_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    echo "  [PASS] $label"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $label (got='$got', want='$want')"
    FAIL=$((FAIL + 1))
  fi
}

check_eq "min_add/scheme proteus-vm=2" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$OUT_DIR/min_add_scheme_on.scm")" "2"
check_eq "min_add/scheme-high proteus-vm=2" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$OUT_DIR/min_add_scheme-high_on.scm")" "2"
gcc -O1 -Wall -Wextra -Werror "$OUT_DIR/min_add_c_on.c" -o "$OUT_DIR/min_add_c_bin" -lm
check_eq "min_add/c GCC=2" "$(PROTEUS_PRINT_RESULT=1 "$OUT_DIR/min_add_c_bin")" "2"
as --64 "$OUT_DIR/min_add_x86_64_on.s" -o "$OUT_DIR/min_add_x86.o"
ld -nostdlib "$OUT_DIR/min_add_x86.o" -o "$OUT_DIR/min_add_x86_bin"
check_eq "min_add/x86_64=2" "$(PROTEUS_PRINT_RESULT=1 "$OUT_DIR/min_add_x86_bin")" "2"

check_eq "fib10/scheme proteus-vm=55" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$OUT_DIR/fib10_scheme_on.scm")" "55"
check_eq "fib10/scheme-high proteus-vm=55" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$OUT_DIR/fib10_scheme-high_on.scm")" "55"
gcc -O1 -Wall -Wextra -Werror "$OUT_DIR/fib10_c_on.c" -o "$OUT_DIR/fib10_c_bin" -lm
check_eq "fib10/c GCC=55" "$(PROTEUS_PRINT_RESULT=1 "$OUT_DIR/fib10_c_bin")" "55"
as --64 "$OUT_DIR/fib10_x86_64_on.s" -o "$OUT_DIR/fib10_x86.o"
ld -nostdlib "$OUT_DIR/fib10_x86.o" -o "$OUT_DIR/fib10_x86_bin"
check_eq "fib10/x86_64=55" "$(PROTEUS_PRINT_RESULT=1 "$OUT_DIR/fib10_x86_bin")" "55"

if command -v node >/dev/null 2>&1; then
  for spec in "min_add:2" "fib10:55"; do
    name="${spec%%:*}"
    want="${spec#*:}"
    got="$(WASM_FILE="$OUT_DIR/${name}_wasm_on.wasm" node --input-type=module -e '
import fs from "node:fs";
const mod = await WebAssembly.compile(fs.readFileSync(process.env.WASM_FILE));
const inst = await WebAssembly.instantiate(mod, {});
const raw = Number(inst.exports.proteus_main());
console.log(raw);
')"
    check_eq "${name}/wasm node=${want}" "$got" "$want"
  done
fi

check_eq "c99_hello/scheme proteus-vm=fib10=55" "$("$PVM" "$OUT_DIR/c99_hello_scheme_on.scm")" "fib10=55"
gcc -O1 -Wall -Wextra -Werror "$OUT_DIR/c99_hello_c_on.c" -o "$OUT_DIR/c99_hello_c_bin" -lm
check_eq "c99_hello/c GCC=fib10=55" "$("$OUT_DIR/c99_hello_c_bin")" "fib10=55"

mkdir -p "$OUT_DIR/libpath/test"
cp "$OUT_DIR/c99_lib_subset_scheme-lib_on.sld" "$OUT_DIR/libpath/test/clib.sld"
cat <<'EOF' > "$OUT_DIR/use_clib.scm"
(import (scheme base) (scheme write) (test clib))
(display (clib-sum-range 10))
(display " ")
(display (clib-mix-hash 3 4))
(newline)
EOF
check_eq "c99_lib_subset/scheme-lib proteus-vm=55 72" "$(PROTEUS_LIB_PATH="$OUT_DIR/libpath" "$PVM" "$OUT_DIR/use_clib.scm" | tail -n1)" "55 72"

echo "=== Summary: PASS=${PASS} FAIL=${FAIL} ==="
[ "$FAIL" -eq 0 ]
