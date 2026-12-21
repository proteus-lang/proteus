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
assert len(manifest["presets"]) == 3
for p in manifest["presets"]:
    wp = site / p["wasm"]
    assert wp.is_file() and wp.stat().st_size == p["wasmBytes"], f"size mismatch for {p['id']}"
    assert isinstance(p.get("descEn"), str) and p["descEn"].strip(), f"missing descEn for {p['id']}"
    assert isinstance(p.get("descJa"), str) and p["descJa"].strip(), f"missing descJa for {p['id']}"
discount_p = next(p for p in manifest["presets"] if p["id"] == "discount")
assert discount_p.get("header") == "playground-assets/discount_rules.h"
hdr_path = site / discount_p["header"]
assert hdr_path.is_file() and hdr_path.stat().st_size > 0
print("  [PASS] manifest.json & all 3 preset assets match byte sizes + bilingual descriptions + header")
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

echo "=== [3/4] Node.js syntax check, ABI header check & Wasm execution ==="
node --check site/app.js
node --input-type=module --check < site/playground.js
node --input-type=module --check < site/playground-worker.js
node --input-type=module --check < site/proteus-wasm-host.js
echo "  [PASS] node --check passed for all 4 site JS files"

grep -q "discount_eval_discount" site/playground-assets/discount_rules.h
grep -q "PROTEUS_ERR_FUEL_EXHAUSTED" site/playground-assets/discount_rules.h
echo "  [PASS] discount_rules.h contains expected C ABI symbols"

node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

async function load(path) {
  const bytes = fs.readFileSync(path);
  assert.ok(WebAssembly.validate(bytes), `${path} must validate`);
  return WebAssembly.compile(bytes);
}

// 1. scheme_eval.wasm
const schemeMod = await load("site/playground-assets/scheme_eval.wasm");
for (const [src, expRes, expOut] of [
  ["(+ 1 1)", 2n, "\x1f2"],
  ["(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2))))) (display \"fib=\") (display (fib 10)) (newline) (fib 10)", 55n, "fib=55\n\x1f55"],
  ["(define (make-adder k) (lambda (x) (+ k x))) (define add10 (make-adder 10)) (display \"add10(32) = \") (display (add10 32)) (newline) (add10 32)", 42n, "add10(32) = 42\n\x1f42"],
  ["#!fuel=25\n(let loop ((i 0)) (loop (+ i 1)))", -1n, "\x1fError: fuel limit exceeded"],
]) {
  const h = createProteusHost({ stdin: src });
  const inst = await WebAssembly.instantiate(schemeMod, h.imports);
  h.setMemory(inst.exports.memory);
  assert.equal(inst.exports.proteus_main(), expRes);
  assert.equal(h.getStdout(), expOut);
}
console.log("  [PASS] scheme_eval.wasm (+ 1 1, fib(10), fuel guard)");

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
    "/playground-assets/scheme_eval.wasm",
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
