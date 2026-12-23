#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: Browser Playground UI, Wasm32 Assets & Strict CSP (#1189)
# =======================================================================
set -euo pipefail

TMP_DIR="$(mktemp -d /tmp/proteus_playground_e2e.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "=== [1/4] Asset sync & manifest integrity ==="
cmp -s examples/export/wasm/proteus-wasm-host.js site/proteus-wasm-host.js
python3 - <<'PY'
import json
from pathlib import Path
site = Path("site")
manifest = json.loads((site / "playground-assets/manifest.json").read_text(encoding="utf-8"))
compiler = manifest.get("compiler")
assert isinstance(compiler, dict), "manifest.json must include compiler object"
cp = site / compiler["wasm"]
assert cp.is_file() and cp.stat().st_size == compiler["wasmBytes"], "compiler wasm size mismatch"
assert isinstance(compiler.get("imports"), list), "compiler.imports must be a list"
assert len(manifest["presets"]) == 3
for p in manifest["presets"]:
    wp = site / p["wasm"]
    assert wp.is_file() and wp.stat().st_size == p["wasmBytes"], f"size mismatch for {p['id']}"
    assert isinstance(p.get("descEn"), str) and p["descEn"].strip(), f"missing descEn for {p['id']}"
    assert isinstance(p.get("descJa"), str) and p["descJa"].strip(), f"missing descJa for {p['id']}"
    assert isinstance(p.get("cliCommands"), str) and p["cliCommands"].strip(), f"missing cliCommands for {p['id']}"
discount_p = next(p for p in manifest["presets"] if p["id"] == "discount")
assert discount_p.get("header") == "playground-assets/discount_rules.h"
hdr_path = site / discount_p["header"]
assert hdr_path.is_file() and hdr_path.stat().st_size > 0

# Phase 1 (#1224): dynamic sizes, no stale hardcoded values, no awkward "輸出", UI bug regression guards
mr_p = next(p for p in manifest["presets"] if p["id"] == "mini_rules")
spec_str = f"{mr_p['wasmBytes']:,} B"
eval_str = f"{mr_p['runnerWasmBytes']:,} B"
for key in ("descEn", "descJa"):
    assert spec_str in mr_p[key], f"mini_rules.{key} must include actual {spec_str}"
    assert eval_str in mr_p[key], f"mini_rules.{key} must include actual {eval_str}"

for path_obj in (
    site / "playground.html",
    site / "playground.js",
    site / "playground-assets/manifest.json",
    Path("scripts/build_playground_assets.sh"),
):
    txt = path_obj.read_text(encoding="utf-8")
    for stale in ("4,385", "31,242"):
        assert stale not in txt, f"stale size '{stale}' found in {path_obj}"
    assert "輸出" not in txt, f"awkward literal '輸出' found in {path_obj}"

pg_html = (site / "playground.html").read_text(encoding="utf-8")
assert 'class="tab-btn"' not in pg_html, "playground.html must use .tab-button instead of .tab-btn"
assert pg_html.count('class="tab-button"') == 4, "expected 4 preview tabs with .tab-button"

css_txt = (site / "styles.css").read_text(encoding="utf-8")
assert "--bg-soft" not in css_txt, "undefined CSS variable --bg-soft must not remain in styles.css"
assert css_txt.count("{") == css_txt.count("}"), "styles.css braces must remain balanced"
assert "white-space: pre;" in css_txt, "styles.css .pg-textarea must disable soft wrapping for gutter sync"

# Phase 2 (#1225): tooltips, tab guides, Try Next hint card, 5-step tour & glossary
for marker in (
    'id="pg-glossary"',
    'id="pg-tour-s5"',
    'id="pg-tour-callout"',
    'id="pg-try-next"',
    'id="pg-try-cta"',
    'id="pg-guide-wat"',
    'id="pg-guide-lir"',
    'id="pg-guide-abi"',
    'id="pg-guide-info"',
):
    assert marker in pg_html, f"missing #1225 element {marker} in playground.html"
assert pg_html.count('role="tooltip"') >= 4, "expected at least 4 tooltips in playground.html"

pg_js = (site / "playground.js").read_text(encoding="utf-8")
for sym in ("tourCallouts", "snippetHints", "tabGuides", "glossary", "mini_rules_edited"):
    assert sym in pg_js, f"missing #1225 symbol '{sym}' in playground.js"

# Phase 3 (#1226): mode tabs without role=tab conflict, aria-live, progress/cancel, syntax highlight, info summary
m_modes = pg_html.split('id="pg-mode-tabs"', 1)[1].split("</div>", 1)[0]
assert 'role="tab"' not in m_modes, "#pg-mode-tabs must NOT use role='tab' (conflicts with app.js)"
assert pg_html.count('aria-live="polite"') >= 4, "expected >= 4 aria-live='polite' regions"
for marker in (
    'id="pg-cancel"',
    'id="pg-dirty-pill"',
    'id="pg-progress-banner"',
    'id="pg-error-actions"',
    'id="pg-recover-fuel"',
    'id="pg-highlight-layer"',
    'id="pg-limits-panel"',
    'id="pg-snippet-more"',
    'id="pg-info-summary"',
    'id="pg-info-protocol"',
    'pg-mobile-home',
):
    assert marker in pg_html, f"missing #1226 element {marker} in playground.html"

pg_worker = (site / "playground-worker.js").read_text(encoding="utf-8")
assert 'type: "progress"' in pg_worker, "playground-worker.js must emit staged progress messages"
for sym in ("renderSyntaxHighlight", "cancelCurrent", "32768"):
    assert sym in pg_js, f"missing #1226 symbol '{sym}' in playground.js"

print("  [PASS] manifest.json & all 3 preset assets match byte sizes + bilingual descriptions + cliCommands + header + #1224/#1225/#1226 checks")
PY

echo "=== [2/4] Static security & CSP positive/negative verification ==="
python3 scripts/verify_pages_site.py

# Helper to copy site/ into temp dir for negative mutation tests
make_copy() {
  local name="$1"
  local dest="$TMP_DIR/$name"
  rm -rf "$dest"
  cp -a site "$dest"
  echo "$dest"
}

# Negative 1: 'unsafe-eval' in playground.html CSP MUST FAIL
d1="$(make_copy neg_unsafe_eval)"
python3 -c '
from pathlib import Path
p = Path("'"$d1"'/playground.html")
p.write_text(p.read_text().replace("'\''wasm-unsafe-eval'\''", "'\''unsafe-eval'\''"))
'
if python3 scripts/verify_pages_site.py --site-dir "$d1" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject 'unsafe-eval'" >&2; exit 1
fi
echo "  [PASS] 'unsafe-eval' rejected"

# Negative 2: 'unsafe-inline' in playground.html CSP MUST FAIL
d2="$(make_copy neg_unsafe_inline)"
python3 -c '
from pathlib import Path
p = Path("'"$d2"'/playground.html")
p.write_text(p.read_text().replace("style-src '\''self'\''", "style-src '\''self'\'' '\''unsafe-inline'\''"))
'
if python3 scripts/verify_pages_site.py --site-dir "$d2" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject 'unsafe-inline'" >&2; exit 1
fi
echo "  [PASS] 'unsafe-inline' rejected"

# Negative 3: missing worker-src 'self' in playground.html CSP MUST FAIL
d3="$(make_copy neg_no_worker_src)"
python3 -c '
from pathlib import Path
p = Path("'"$d3"'/playground.html")
p.write_text(p.read_text().replace("worker-src '\''self'\''; ", ""))
'
if python3 scripts/verify_pages_site.py --site-dir "$d3" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject missing worker-src 'self'" >&2; exit 1
fi
echo "  [PASS] missing worker-src 'self' rejected"

# Negative 4: forbidden sink innerHTML in playground.js & playground-worker.js MUST FAIL
for jsf in playground.js playground-worker.js; do
  dn="$(make_copy "neg_${jsf}")"
  printf '\n// test\nel.innerHTML = "";\n' >>"$dn/$jsf"
  if python3 scripts/verify_pages_site.py --site-dir "$dn" >/dev/null 2>&1; then
    echo "FAIL: verifier must reject innerHTML in $jsf" >&2; exit 1
  fi
  echo "  [PASS] innerHTML rejected in $jsf"
done

# Negative 5: CWE-22 escape in manifest.json "header" MUST FAIL
d5="$(make_copy neg_header_traversal)"
python3 -c '
import json
from pathlib import Path
p = Path("'"$d5"'/playground-assets/manifest.json")
data = json.loads(p.read_text(encoding="utf-8"))
for item in data["presets"]:
    if item["id"] == "discount":
        item["header"] = "../index.html"
p.write_text(json.dumps(data), encoding="utf-8")
'
if python3 scripts/verify_pages_site.py --site-dir "$d5" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject CWE-22 header traversal in manifest.json" >&2; exit 1
fi
echo "  [PASS] manifest.json header traversal (CWE-22) rejected"

# Negative 6: inline style="..." attribute in playground.html MUST FAIL
d6="$(make_copy neg_inline_style)"
python3 -c '
from pathlib import Path
p = Path("'"$d6"'/playground.html")
p.write_text(p.read_text().replace("<main id=\"main-content\"", "<main style=\"color:red\" id=\"main-content\""))
'
if python3 scripts/verify_pages_site.py --site-dir "$d6" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject inline style attribute in playground.html" >&2; exit 1
fi
echo "  [PASS] inline style attribute rejected in playground.html"

# Negative 7: CWE-22 escape in manifest.json "compiler.wasm" MUST FAIL
d7="$(make_copy neg_compiler_traversal)"
python3 -c '
import json
from pathlib import Path
p = Path("'"$d7"'/playground-assets/manifest.json")
data = json.loads(p.read_text(encoding="utf-8"))
data["compiler"]["wasm"] = "../index.html"
p.write_text(json.dumps(data), encoding="utf-8")
'
if python3 scripts/verify_pages_site.py --site-dir "$d7" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject CWE-22 compiler.wasm traversal in manifest.json" >&2; exit 1
fi
echo "  [PASS] manifest.json compiler.wasm traversal (CWE-22) rejected"

echo "=== [3/4] Node.js syntax check, ABI header check & Wasm execution ==="
node --check site/app.js
node --input-type=module --check < site/playground.js
node --input-type=module --check < site/playground-worker.js
node --input-type=module --check < site/proteus-wasm-host.js
echo "  [PASS] node --check passed for all 4 site JS files"

grep -q "discount_eval_discount" site/playground-assets/discount_rules.h
grep -q "PROTEUS_ERR_FUEL_EXHAUSTED" site/playground-assets/discount_rules.h
echo "  [PASS] discount_rules.h contains expected C ABI symbols"

python3 - <<'PY'
import re
from pathlib import Path
html_ids = set(re.findall(r'\bid="([^"]+)"', Path("site/playground.html").read_text(encoding="utf-8")))
js_ids = re.findall(r'document\.getElementById\("([^"]+)"\)', Path("site/playground.js").read_text(encoding="utf-8"))
missing = [i for i in js_ids if i not in html_ids]
assert not missing, f"Missing DOM IDs in playground.html: {missing}"
print(f"  [PASS] DOM ID parity ({len(js_ids)}/{len(js_ids)} matched)")
PY

node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

async function load(path) {
  const bytes = fs.readFileSync(path);
  assert.ok(WebAssembly.validate(bytes), `${path} must validate`);
  return WebAssembly.compile(bytes);
}

// 1. proteus-vm.wasm (real proteus-vm, wasm-minimal via --target=wasm-js-via-c)
const vmWatSize = fs.statSync("site/playground-assets/proteus-vm.wat").size;
const vmLirSize = fs.statSync("site/playground-assets/proteus-vm.lir.txt").size;
assert.ok(vmWatSize > 0 && vmWatSize <= 256 * 1024, `proteus-vm.wat out of bounds: ${vmWatSize}`);
assert.ok(vmLirSize > 0 && vmLirSize <= 128 * 1024, `proteus-vm.lir.txt out of bounds: ${vmLirSize}`);
const schemeMod = await load("site/playground-assets/proteus-vm.wasm");
for (const [src, expRes, expOut] of [
  ["(+ 1 1)", 0, "\x1f2"],
  ["(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2))))) (display \"fib=\") (display (fib 10)) (newline) (fib 10)", 0, "fib=55\n\x1f55"],
  ["(define (make-adder k) (lambda (x) (+ k x))) (define add10 (make-adder 10)) (display \"add10(32) = \") (display (add10 32)) (newline) (add10 32)", 0, "add10(32) = 42\n\x1f42"],
  ["(define nums (list 1 2 3 4 5 6 7 8 9 10)) (define evens (filter even? nums)) (define squares (map (lambda (x) (* x x)) evens)) (fold-left (lambda (acc x) (+ acc x)) 0 squares)", 0, "\x1f220"],
  ["(define (qsort xs) (if (null? xs) (quote ()) (let* ((p (car xs)) (rest (cdr xs)) (lo (filter (lambda (x) (< x p)) rest)) (hi (filter (lambda (x) (>= x p)) rest))) (append (qsort lo) (list p) (qsort hi))))) (define data (list 3 1 4 1 5 9 2 6)) (display \"sorted = \") (display (qsort data)) (newline) (length (qsort data))", 0, "sorted = (1 1 2 3 4 5 6 9)\n\x1f8"],
  ["(define (tak x y z) (if (<= x y) z (tak (tak (- x 1) y z) (tak (- y 1) z x) (tak (- z 1) x y)))) (tak 12 6 0)", 0, "\x1f1"],
  ["(define-syntax my-when (syntax-rules () ((my-when test body ...) (if test (begin body ...) #f)))) (my-when #t (+ 40 2))", 0, "\x1f42"],
  ["(define-library (demo math) (export sq) (import (scheme base)) (begin (define (sq x) (* x x)))) (import (demo math)) (sq 9)", 0, "\x1f81"],
  ["(list (+ 1/3 1/6) (abs -7) (reverse (list 1 2 3)) (odd? 5))", 0, "\x1f(1/2 7 (3 2 1) #t)"],
  ["(guard (e ((eq? e (quote boom)) (quote ok))) (raise (quote boom)))", 0, "\x1fok"],
  ["#!fuel=25\n(let loop ((i 0)) (loop (+ i 1)))", -1, "\x1fError: proteus-vm: fuel limit exceeded"],
]) {
  const h = createProteusHost({ stdin: src });
  const inst = await WebAssembly.instantiate(schemeMod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  assert.equal(rc, expRes, `rc mismatch for ${src}`);
  if (expRes === -1) {
    assert.ok(h.getStdout().startsWith(expOut), `stdout mismatch for ${src}: ${h.getStdout()}`);
  } else {
    assert.equal(h.getStdout(), expOut, `stdout mismatch for ${src}`);
  }
}
console.log(`  [PASS] proteus-vm.wasm (11/11 cases + wat=${vmWatSize} B, lir=${vmLirSize} B)`);

// 2. mini_rules.wasm (Futamura-specialized)
const mrMod = await load("site/playground-assets/mini_rules.wasm");
{
  const h = createProteusHost();
  const inst = await WebAssembly.instantiate(mrMod, h.imports);
  h.setMemory(inst.exports.memory);
  const ctx = inst.exports.mini_rules_ctx_create(8192, 1000n);
  for (const [s, l, p, e, exp] of [
    [503n, 250n, 443n, 1n, 2n],
    [200n, 10n, 22n, 1n, 1n],
    [200n, 10n, 443n, 0n, 0n],
    [500n, 201n, 80n, 0n, 2n],
    [499n, 250n, 22n, 0n, 0n],
  ]) {
    assert.equal(inst.exports.mini_rules_eval_rule(ctx, s, l, p, e), exp);
  }
}
console.log("  [PASS] mini_rules.wasm (5/5 specialized cases)");

// 3. rules_eval.wasm (live edited PEG rule)
const reMod = await load("site/playground-assets/rules_eval.wasm");
for (const [stdin, exp] of [
  ["503 250 443 1\n(status >= 500 && latency > 200) ? 2 : (port == 22 && is_external == 1) ? 1 : 0", 2n],
  ["#!bench=200\n503 250 443 1\n(status >= 500 && latency > 200) ? 2 : (port == 22 && is_external == 1) ? 1 : 0", 2n],
  ["200 10 80 1\n(status == 200 && port == 80) ? 42 : 0", 42n],
  ["200 10 80 1\n(status ==", -1n],
]) {
  const h = createProteusHost({ stdin });
  const inst = await WebAssembly.instantiate(reMod, h.imports);
  h.setMemory(inst.exports.memory);
  assert.equal(inst.exports.proteus_main(), exp);
}
console.log("  [PASS] rules_eval.wasm (canonical, edited, syntax error)");

// 4. discount_rules.wasm (0-import + bounds/fuel)
const dcMod = await load("site/playground-assets/discount_rules.wasm");
assert.equal(WebAssembly.Module.imports(dcMod).length, 0);
{
  const inst = await WebAssembly.instantiate(dcMod, {});
  const ex = inst.exports;
  const ctx = ex.discount_ctx_create(8192, 1000n);
  assert.equal(ex.discount_eval_discount(ctx, 2n, 1000n), 800n);
  assert.equal(ex.discount_eval_discount(0, 2n, 1000n), -1n);
  const fctx = ex.discount_ctx_create(4096, 1n);
  assert.equal(ex.discount_eval_discount(fctx, 2n, 1000n), 800n);
  assert.equal(ex.discount_eval_discount(fctx, 2n, 1000n), -3n);
}
console.log("  [PASS] discount_rules.wasm (0-import, scalar, NULL, fuel)");

// 5. URL hash Base64URL round-trip & CWE-20/CWE-400 guard check
const pgSrc = fs.readFileSync("site/playground.js", "utf8");
const mEnc = pgSrc.match(/function toBase64Url[\s\S]*?\n\}/);
const mDec = pgSrc.match(/function fromBase64Url[\s\S]*?\n\}/);
const mDecode = pgSrc.match(/function decodeShareHash[\s\S]*?\n\}/);
assert.ok(mEnc && mDec && mDecode, "share helpers must exist in playground.js");
const shareFn = new Function(
  "SHARE_MAX_HASH", "SHARE_MAX_SOURCE", "SHARE_MAX_INPUT", "SHARE_MAX_FUEL",
  `${mEnc[0]}\n${mDec[0]}\n${mDecode[0]}\nreturn { toBase64Url, decodeShareHash };`
);
const { toBase64Url, decodeShareHash } = shareFn(16384, 8192, 1024, 100000);
const validIds = ["scheme", "mini_rules", "discount"];
const okHash = "#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "scheme", s: "(+ 1 2) ; 日本語", i: "", f: 5000 }));
const parsed = decodeShareHash(okHash, validIds);
assert.equal(parsed.presetId, "scheme");
assert.equal(parsed.source, "(+ 1 2) ; 日本語");
assert.equal(parsed.fuel, 5000);
assert.equal(parsed.clamped, false);
// fuel=0 must clamp safely (CWE-400)
const clampHash = "#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "scheme", s: "(+ 1 1)", i: "", f: 0 }));
const clamped = decodeShareHash(clampHash, validIds);
assert.equal(clamped.fuel, 10000);
assert.equal(clamped.clamped, true);
// invalid preset / version / oversized / malformed must return null (CWE-20)
assert.equal(decodeShareHash("#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "evil", s: "", i: "", f: 1 })), validIds), null);
assert.equal(decodeShareHash("#pg=" + toBase64Url(JSON.stringify({ v: 2, p: "scheme", s: "", i: "", f: 1 })), validIds), null);
assert.equal(decodeShareHash("#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "scheme", s: "x".repeat(9000), i: "", f: 1 })), validIds), null);
assert.equal(decodeShareHash("#pg=!!!not-base64!!!", validIds), null);
console.log("  [PASS] URL hash share round-trip & CWE-20/CWE-400 guards");

// 6. proteus-compiler.wasm live compile smoke (scheme + cogen)
const compMod = await load("site/playground-assets/proteus-compiler.wasm");
for (const [stdin, checkFn] of [
  ["#!mode=scheme\n(+ 1 1)", async (bytes) => {
    const m = await WebAssembly.compile(bytes);
    const h = createProteusHost();
    const inst = await WebAssembly.instantiate(m, h.imports);
    h.setMemory(inst.exports.memory);
    assert.equal(Number(inst.exports.proteus_main()), 2);
  }],
  ["#!mode=cogen\n(status == 200) ? 1 : 0", async (bytes, fields) => {
    assert.equal(fields, "status");
    const m = await WebAssembly.compile(bytes);
    const h = createProteusHost();
    const inst = await WebAssembly.instantiate(m, h.imports);
    h.setMemory(inst.exports.memory);
    const ctx = inst.exports.mini_rules_ctx_create(4096, 100n);
    assert.equal(inst.exports.mini_rules_eval_rule(ctx, 200n), 1n);
    assert.equal(inst.exports.mini_rules_eval_rule(ctx, 500n), 0n);
  }],
]) {
  const h = createProteusHost({ stdin, maxOutputBytes: 2 * 1024 * 1024 });
  const inst = await WebAssembly.instantiate(compMod, h.imports);
  h.setMemory(inst.exports.memory);
  assert.equal(Number(inst.exports.proteus_main()), 0);
  const out = h.getStdout();
  assert.ok(out.startsWith("OK\n"));
  const [b64, , , , fields] = out.slice(3).split("\x1f");
  const bytes = Uint8Array.from(Buffer.from(b64, "base64"));
  assert.ok(WebAssembly.validate(bytes));
  await checkFn(bytes, fields);
}
console.log("  [PASS] proteus-compiler.wasm live compile smoke (scheme + cogen)");
'

echo "=== [4/4] Local 127.0.0.1 HTTP smoke test ==="
python3 - <<'PY'
import functools, http.server, threading, urllib.request
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory="site")
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
port = server.server_address[1]
t = threading.Thread(target=server.serve_forever, daemon=True)
t.start()
paths = (
    "/", "/playground.html", "/playground.js", "/playground-worker.js",
    "/proteus-wasm-host.js", "/styles.css", "/app.js", "/favicon.svg",
    "/playground-assets/manifest.json",
    "/playground-assets/proteus-vm.wasm",
    "/playground-assets/proteus-compiler.wasm",
    "/playground-assets/proteus-vm.wat",
    "/playground-assets/proteus-vm.lir.txt",
    "/playground-assets/rules_eval.wasm",
    "/playground-assets/mini_rules.wasm",
    "/playground-assets/discount_rules.wasm",
    "/playground-assets/discount_rules.h",
)
try:
    for path in paths:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}{path}", timeout=5) as resp:
            assert resp.status == 200, f"{path}: HTTP {resp.status}"
            assert len(resp.read()) > 0, f"{path}: empty body"
finally:
    server.shutdown()
    server.server_close()
print(f"  [PASS] HTTP 200 on all {len(paths)} site & playground assets")
PY

echo "PASS: test_playground_site_e2e (all 4 groups verified)"
