#!/usr/bin/env bash
# =======================================================================
# E2E & Contract Test Suite: Unified Wasm32 Compile Pipeline (Issue #1199)
# Verifies SSOT static contract, zero-FS contract, CLI vs Browser Wasm
# parity (Scheme & Direct Cogen), CWE-20/CWE-125 negative guards, and
# Playground hof compile-time non-regression (< 750 ms).
# =======================================================================
set -euo pipefail

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
COMPILER_WASM="${PROTEUS_COMPILER_WASM:-build/proteus-compiler.wasm}"
TMP_DIR="$(mktemp -d /tmp/proteus_wasm_pipe_e2e.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ ! -x "$PROTEUS" ]; then
  echo "FAIL: $PROTEUS not found or not executable" >&2
  exit 1
fi
if [ ! -f "$COMPILER_WASM" ]; then
  echo "FAIL: $COMPILER_WASM not found (run 'make wasm-compiler')" >&2
  exit 1
fi

echo "=== [1/4] Static SSOT & zero-FS contract checks ==="
python3 - <<'PY'
from pathlib import Path
import re

def strip_comments(src: str) -> str:
    out = []
    for line in src.splitlines():
        in_str = False
        esc = False
        buf = []
        for ch in line:
            if esc:
                buf.append(ch); esc = False
            elif in_str:
                buf.append(ch)
                if ch == "\\": esc = True
                elif ch == '"': in_str = False
            else:
                if ch == ";":
                    break
                buf.append(ch)
                if ch == '"': in_str = True
        out.append("".join(buf))
    return "\n".join(out)

wc_path = Path("src/driver/wasm_compiler_main.scm")
wc_src = wc_path.read_text(encoding="utf-8")
wc_lines = len(wc_src.splitlines())
# Note: #1261 added the fail-closed AOT import allowlist scanner (348 lines).
assert wc_lines < 400, f"wasm_compiler_main.scm too large: {wc_lines} lines"
wc_code = strip_comments(wc_src)
for sym in (
    "closure-convert",
    "generate-lir",
    "build-wasm32-obj-bv-opts",
    "build-wasm32-module-bv-opts",
    "wasm-link-objects-bv",
    "%cogen-host-specialize",
    "%cogen-host-parse-guest",
    "%wc-compile-to-lir",
    "%wc-obj-needs-extern-tu?",
    "%wc-read-all-forms",
):
    assert sym not in wc_code, f"duplicated orchestration symbol in wasm_compiler_main.scm: {sym}"

assert "wasm-pipeline-compile-scheme-forms" in wc_code
assert "wasm-pipeline-compile-cogen-source" in wc_code
assert "wasm-pipeline-slim-compile-to-lir" in wc_code

wp_path = Path("src/backends/wasm/170d_wasm_pipeline.scm")
wp_code = strip_comments(wp_path.read_text(encoding="utf-8"))
for fs_sym in (
    "open-input-file",
    "open-output-file",
    "sys-open",
    "sbi-read-file-bytes",
    "elf64-write-binary-file!",
    "file-exists?",
    "file-readable?",
):
    assert fs_sym not in wp_code, f"forbidden host FS call in 170d_wasm_pipeline.scm: {fs_sym}"

print(f"  [PASS] wasm_compiler_main.scm={wc_lines} lines (0 duplicated calls); 170d_wasm_pipeline.scm=0 FS calls")

# Issue #1200 / #1201 SSOT & --gc-sections contract checks
stubs_path = Path("src/driver/wasm_compiler_stubs.scm")
stubs_src = stubs_path.read_text(encoding="utf-8")
stubs_lines = len(stubs_src.splitlines())
# Note: #1311 (PCO seal hooks), #1349 (frontend-dirty-mask), and #1409 (CP0 CTFE stubs) brought stubs to 57 lines / 33 defs.
assert stubs_lines <= 62, f"wasm_compiler_stubs.scm too large: {stubs_lines} lines (budget <= 62)"
stubs_code = strip_comments(stubs_src)
stub_defs = re.findall(r'\(define\s+\(?([A-Za-z0-9_!?*+/<>=-]+)', stubs_code)
# Note: #1291/#1303 added 4 POLYGLOT-001 stubs (23), #1311/#1349 added 8 PCO/dirty-mask hooks (31), #1409 added 2 CP0 CTFE hooks (33 total).
assert len(stub_defs) <= 33, f"too many stub defs: {len(stub_defs)} (budget <= 33): {stub_defs}"
for sym in (
    "c-param-location",
    "c99-flatten-data-chunks",
    "*c-export-specs*",
    "*c-export-module-name*",
    "set-c-export-specs!",
    "c-export-specs",
    "set-c-export-module-name!",
    "c-export-module-name",
    "%c-export-sanitize-ident",
    "c-sanitize-label",
    "c-backend-fn-label",
    "%c-export-resolve-fn-label",
    "%wc-formals->syms",
    "%wc-sym-diff",
    "%wc-collect-set-targets",
    "%wc-box-walk",
    "%wc-desugar-box-mutated-locals",
    "%wc-desugar-once",
    "%wc-desugar-all",
    "lir-peephole-optimize",
    "mir-ssa-sccp-optimize",
    "display-stderr",
    "inline-asm-extract-clauses",
    "ctfe-arithmetic-shift",
    "ctfe-bitwise-and",
    "ctfe-bitwise-ior",
    "sbi-read-file-bytes",
    "sbi-write-file-bytes",
    "lir-op-defines-reg?",
    "lir-op-memory-barrier?",
    "bta-annotate-ast-recursive",
    "reset-proof-state!",
):
    assert sym not in stubs_code, f"removed/duplicated symbol still in wasm_compiler_stubs.scm: {sym}"

sources_mk = Path("mk/sources.mk").read_text(encoding="utf-8")
assert "BACKEND_WASM_PASSES =" in sources_mk, "mk/sources.mk must define BACKEND_WASM_PASSES"
for var in ("WASM_COMPILER_BASE_SRCS", "WASM_COMPILER_FRONTEND_SRCS", "WASM_COMPILER_LIR_SRCS"):
    assert re.search(rf"^{var}\s*=\s*\$\(filter-out ", sources_mk, re.M), f"{var} must be derived via $(filter-out ...)"

build_mk = Path("mk/build.mk").read_text(encoding="utf-8")
assert "build/proteus-compiler.wasm: build/proteus_compiler.wasm.o" in build_mk
assert "build/proteus-vm.wasm: build/proteus_vm.wasm.o" in build_mk
assert build_mk.count("--wasm-ld --gc-sections") >= 2, "mk/build.mk must link both Wasm binaries with --wasm-ld --gc-sections"

assert "desugar-nonfused-all" in wc_code, "wasm_compiler_main.scm must pass desugar-nonfused-all"
assert "%wc-desugar-all" not in wc_code, "wasm_compiler_main.scm must not reference %wc-desugar-all"

export_abi_code = strip_comments(Path("src/backends/common/export_abi.scm").read_text(encoding="utf-8"))
assert "(define (c-sanitize-label " in export_abi_code
assert "(define (%c-export-resolve-fn-label " in export_abi_code

backend_c_code = strip_comments(Path("src/backends/c/160_backend_c.scm").read_text(encoding="utf-8"))
for dup_def in ("(define (c-sanitize-label ", "(define (c-param-location ", "(define (c99-flatten-data-chunks "):
    assert dup_def not in backend_c_code, f"duplicate definition still in 160_backend_c.scm: {dup_def}"

boxing_code = strip_comments(Path("src/frontends/scheme/029b_desugar_boxing.scm").read_text(encoding="utf-8"))
assert "(define (desugar-box-mutated-locals " in boxing_code
assert "(define (desugar-nonfused-all " in boxing_code

desugar030_code = strip_comments(Path("src/frontends/scheme/030_desugar.scm").read_text(encoding="utf-8"))
for dup_def in ("(define (desugar-box-mutated-locals ", "(define (%desugar-box-walk "):
    assert dup_def not in desugar030_code, f"duplicate definition still in 030_desugar.scm: {dup_def}"

print(f"  [PASS] wasm_compiler_stubs.scm={stubs_lines} lines / {len(stub_defs)} defs (0 dead/duplicate stubs); declarative sources.mk & --gc-sections verified")
PY

echo "=== [2/4] CLI (--target=wasm-js) vs proteus-compiler.wasm Scheme parity ==="
cat > "$TMP_DIR/add.scm" <<'EOF'
(+ 1 1)
EOF
cat > "$TMP_DIR/hof.scm" <<'EOF'
(define nums (list 1 2 3 4 5 6 7 8 9 10))
(define evens (filter even? nums))
(define squares (map (lambda (x) (* x x)) evens))
(define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))
(display "evens   = ") (display evens) (newline)
(display "squares = ") (display squares) (newline)
(display "sum     = ") (display total) (newline)
total
EOF
cat > "$TMP_DIR/tower.scm" <<'EOF'
(define (fact n) (if (<= n 1) 1 (* n (fact (- n 1)))))
(define f50 (fact 50))
(define r (+ 1/3 1/6))
(display "50!     = ") (display f50) (newline)
(display "1/3+1/6 = ") (display r) (newline)
(display "inexact = ") (display (exact->inexact r)) (newline)
r
EOF
cat > "$TMP_DIR/guard.scm" <<'EOF'
(define (safe-div a b)
  (guard (err (else 'caught-zero))
    (if (= b 0) (raise 'div-by-zero) (quotient a b))))
(display (list (safe-div 10 2) (safe-div 10 0))) (newline)
0
EOF
cat > "$TMP_DIR/export.scm" <<'EOF'
(define-export (add2 (a i64) (b i64)) -> i64 (+ a b))
EOF
cat > "$TMP_DIR/setbox.scm" <<'EOF'
(define (make-counter start)
  (let ((n start))
    (lambda (step)
      (set! n (+ n step))
      n)))
(define (mut-param x)
  (let ((get (lambda () x)))
    (set! x (+ x 10))
    (+ x (get))))
(define (letrec-box)
  (letrec ((acc 1)
           (bump (lambda (k) (set! acc (+ acc k)) acc)))
    (bump 4)
    (bump 5)))
(define c (make-counter 3))
(define r1 (c 2))
(define r2 (c 7))
(define r3 (mut-param 5))
(define r4 (letrec-box))
(display (list r1 r2 r3 r4)) (newline)
(+ (+ r1 r2) (+ r3 r4))
EOF
cat > "$TMP_DIR/callcc.scm" <<'EOF'
(let ((k #f) (n 0))
  (let ((r (call/cc (lambda (c) (set! k c) 1))))
    (set! n (+ n 1))
    (if (< n 2)
        (k 2)
        (begin (display r) (newline) r))))
EOF

PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/add_cli.wasm" "$TMP_DIR/add.scm"
PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/hof_cli.wasm" "$TMP_DIR/hof.scm"
PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/tower_cli.wasm" "$TMP_DIR/tower.scm"
PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/guard_cli.wasm" "$TMP_DIR/guard.scm"
PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/setbox_cli.wasm" "$TMP_DIR/setbox.scm"
PATH=/nonexistent "$PROTEUS" build --target=wasm-js -o "$TMP_DIR/callcc_cli.wasm" "$TMP_DIR/callcc.scm"
PATH=/nonexistent "$PROTEUS" export --target=wasm --module-name user_mod -o "$TMP_DIR/export_cli.wasm" "$TMP_DIR/export.scm"

echo "=== [3/4] Direct Cogen CLI vs proteus-compiler.wasm (#!mode=cogen) parity ==="
PATH=/nonexistent "$PROTEUS" cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  --module-name mini_rules --target=wasm-js \
  --emit-embedded-package "$TMP_DIR/mr_pkg" >/dev/null 2>&1

TMP_DIR="$TMP_DIR" COMPILER_WASM="$COMPILER_WASM" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

const tmp = process.env.TMP_DIR;
const compBytes = fs.readFileSync(process.env.COMPILER_WASM);
assert.ok(compBytes.byteLength < 10 * 1024 * 1024, `proteus-compiler.wasm exceeds 10 MiB: ${compBytes.byteLength}`);
const compMod = await WebAssembly.compile(compBytes);
assert.equal(WebAssembly.Module.imports(compMod).length, 4, "proteus-compiler.wasm must have strictly 4 imports");
if (fs.existsSync("build/proteus-vm.wasm")) {
  const vmBytes = fs.readFileSync("build/proteus-vm.wasm");
  assert.ok(vmBytes.byteLength < 8 * 1024 * 1024, `proteus-vm.wasm exceeds 8 MiB: ${vmBytes.byteLength}`);
  const vmMod = await WebAssembly.compile(vmBytes);
  assert.equal(WebAssembly.Module.imports(vmMod).length, 4, "proteus-vm.wasm must have strictly 4 imports");
}

async function compileWasm(stdin) {
  const h = createProteusHost({ stdin, maxOutputBytes: 4 * 1024 * 1024 });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(compMod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  const ms = performance.now() - t0;
  return { rc, ms, stdout: h.getStdout() };
}

function parseOk(out) {
  assert.ok(out.startsWith("OK\n"), `expected OK prefix, got: ${out.slice(0, 120)}`);
  const parts = out.slice(3).split("\x1f");
  assert.equal(parts.length, 5);
  const bytes = Uint8Array.from(Buffer.from(parts[0], "base64"));
  assert.ok(WebAssembly.validate(bytes));
  return { bytes, residual: parts[3], fields: parts[4] };
}

async function execScheme(bytes) {
  const m = await WebAssembly.compile(bytes);
  const h = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const inst = await WebAssembly.instantiate(m, h.imports);
  if (inst.exports.memory) h.setMemory(inst.exports.memory);
  const rv = inst.exports.scheme_entry();
  const stdout = h.getStdout();
  let pval = "";
  if (typeof inst.exports.proteus_print_val === "function") {
    const base = h.getStdout().length;
    inst.exports.proteus_print_val(rv);
    pval = h.getStdout().slice(base);
  }
  return { rv: Number(rv), stdout, pval };
}

// Warm up V8 Wasm tier-up before timing hof
await compileWasm("#!mode=scheme\n(display \"w\") 0");

let hofMs = Infinity;
for (const name of ["add", "hof", "tower", "guard", "setbox", "callcc"]) {
  const src = fs.readFileSync(`${tmp}/${name}.scm`, "utf8");
  const cliBytes = fs.readFileSync(`${tmp}/${name}_cli.wasm`);
  const cr = await compileWasm(`#!mode=scheme\n${src}`);
  assert.equal(cr.rc, 0, `${name} compiler failed: ${cr.stdout}`);
  if (name === "hof") {
    const cr2 = await compileWasm(`#!mode=scheme\n${src}`);
    assert.equal(cr2.rc, 0);
    const cr3 = await compileWasm(`#!mode=scheme\n${src}`);
    assert.equal(cr3.rc, 0);
    hofMs = Math.min(cr.ms, cr2.ms, cr3.ms);
  }
  const web = parseOk(cr.stdout);
  if (name === "add") {
    assert.ok(cliBytes.byteLength < 16384, `CLI add too large: ${cliBytes.byteLength}`);
    assert.ok(web.bytes.byteLength < 16384, `web add too large: ${web.bytes.byteLength}`);
  }
  const cRes = await execScheme(cliBytes);
  const wRes = await execScheme(web.bytes);
  assert.equal(wRes.stdout, cRes.stdout, `${name} stdout mismatch`);
  assert.equal(wRes.pval, cRes.pval, `${name} pval mismatch`);
  if (name !== "tower") assert.equal(wRes.rv, cRes.rv, `${name} rv mismatch`);
  console.log(`  [PASS] scheme ${name.padEnd(6)} cli=${cliBytes.byteLength} B web=${web.bytes.byteLength} B (${cr.ms.toFixed(1)} ms)`);
}

// 0-import define-export parity
{
  const src = fs.readFileSync(`${tmp}/export.scm`, "utf8");
  const cliBytes = fs.readFileSync(`${tmp}/export_cli.wasm`);
  const web = parseOk((await compileWasm(`#!mode=scheme\n${src}`)).stdout);
  for (const [label, b] of [["cli", cliBytes], ["web", web.bytes]]) {
    const m = await WebAssembly.compile(b);
    assert.equal(WebAssembly.Module.imports(m).length, 0, `${label} define-export must have 0 imports`);
    const inst = await WebAssembly.instantiate(m, {});
    const ctx = inst.exports.user_mod_ctx_create(4096, 100n);
    assert.equal(inst.exports.user_mod_add2(ctx, 19n, 23n), 42n);
  }
  console.log("  [PASS] scheme define-export 0-import parity (add2(19,23)=42)");
}

// Direct Cogen canonical parity
{
  const ruleSrc = fs.readFileSync("examples/dsl/mini_rules/sample.rules", "utf8");
  const cliBytes = fs.readFileSync(`${tmp}/mr_pkg/mini_rules.wasm`);
  const webRes = parseOk((await compileWasm(`#!mode=cogen\n${ruleSrc}`)).stdout);
  const cliMod = await WebAssembly.compile(cliBytes);
  const webMod = await WebAssembly.compile(webRes.bytes);
  const hCli = createProteusHost();
  const hWeb = createProteusHost();
  const iCli = await WebAssembly.instantiate(cliMod, hCli.imports);
  const iWeb = await WebAssembly.instantiate(webMod, hWeb.imports);
  hCli.setMemory(iCli.exports.memory);
  hWeb.setMemory(iWeb.exports.memory);
  const cCli = iCli.exports.mini_rules_ctx_create(4096, 100n);
  const cWeb = iWeb.exports.mini_rules_ctx_create(4096, 100n);
  for (const args of [
    [503n, 250n, 443n, 1n],
    [200n, 50n, 22n, 1n],
    [200n, 50n, 443n, 0n],
    [500n, 200n, 22n, 1n],
  ]) {
    assert.equal(
      iWeb.exports.mini_rules_eval_rule(cWeb, ...args),
      iCli.exports.mini_rules_eval_rule(cCli, ...args),
      `mini_rules mismatch on ${args}`
    );
  }
  // Syntax error fail-closed
  const errRes = await compileWasm("#!mode=cogen\n(status ==");
  assert.equal(errRes.rc, -1);
  assert.ok(errRes.stdout.includes("COGEN-PARSE-ERROR"), errRes.stdout);
  console.log(`  [PASS] cogen mini_rules CLI==web parity (4/4) & COGEN-PARSE-ERROR fail-closed`);
}

// Non-regression: default hof < 750 ms (#1215: SRFI 88/89 stdlib adds +3.69% obj size / +27.1 ms [+5.1%] vs #1201 533.5 ms same-host min; still ~3x faster than pre-#1198 2239.58 ms).
// Shared CI runners may set PROTEUS_HOF_BUDGET_MS (validated integer in [100, 5000], e.g. 1500) to avoid transient jitter flakes (#1427).
const rawBudget = process.env.PROTEUS_HOF_BUDGET_MS;
let budgetMs = 750;
if (rawBudget !== undefined && rawBudget !== "") {
  assert.match(rawBudget, /^\d+$/, `Invalid PROTEUS_HOF_BUDGET_MS (expected positive integer): ${rawBudget}`);
  const parsed = Number(rawBudget);
  assert.ok(parsed >= 100 && parsed <= 5000, `PROTEUS_HOF_BUDGET_MS out of range [100, 5000]: ${parsed}`);
  budgetMs = parsed;
}
if (budgetMs > 750 && hofMs >= 750) {
  console.log(`  [WARN] hof compile jitter: ${hofMs.toFixed(2)} ms (>= 750 ms baseline, within relaxed CI budget ${budgetMs} ms)`);
}
assert.ok(hofMs < budgetMs, `hof compile exceeded ${budgetMs} ms budget: ${hofMs.toFixed(2)} ms`);
console.log(`  [PASS] hof compile budget: ${hofMs.toFixed(2)} ms (< ${budgetMs} ms)`);
'

echo "=== [4/4] Negative CWE-125 / CWE-20 pipeline validation ==="
"$PROTEUS" -e '
(begin
  (define bad-trunc (make-bytevector 4 0))
  (define ok-trunc?
    (guard (e (else #t))
      (begin (wasm-obj-needs-extern-tu? bad-trunc) #f)))
  (define bad-sec (bytevector 0 97 115 109 1 0 0 0 2 5 1 0))
  (define ok-sec?
    (guard (e (else #t))
      (begin (wasm-obj-needs-extern-tu? bad-sec) #f)))
  (define ok-mode?
    (guard (e (else #t))
      (begin (wasm-pipeline-prepare-scheme-forms (quote ((+ 1 1))) (quote ((host-mode . evil)))) #f)))
  (define ok-std?
    (guard (e (else #t))
      (begin (wasm-pipeline-prepare-scheme-forms (quote ((+ 1 1))) (quote ((stdlib-mode . evil)))) #f)))
  (if (and ok-trunc? ok-sec? ok-mode? ok-std?)
      (begin (display "  [PASS] CWE-125 truncated obj/sec2 and CWE-20 invalid modes rejected\n") 0)
      (begin (display "FAIL: pipeline guard did not reject invalid input\n") (exit 1))))
'

echo "PASS: test_wasm_pipeline_parity_e2e (all 4 groups verified)"
