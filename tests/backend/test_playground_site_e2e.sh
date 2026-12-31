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
assert len(manifest["presets"]) == 5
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
assert pg_html.count('class="tab-button"') == 7, "expected 7 unified right tabs with .tab-button"

css_txt = (site / "styles.css").read_text(encoding="utf-8")
assert "--bg-soft" not in css_txt, "undefined CSS variable --bg-soft must not remain in styles.css"
assert css_txt.count("{") == css_txt.count("}"), "styles.css braces must remain balanced"
assert "white-space: pre;" in css_txt, "styles.css .pg-textarea must disable soft wrapping for gutter sync"

# Phase 2/3 & Plan A Clean Collapsible IDE (#1225/#1226/#1227/#1228)
pg_js = (site / "playground.js").read_text(encoding="utf-8")
index_html = (site / "index.html").read_text(encoding="utf-8")

# Absence guards (removed legacy/clutter UI elements & old left/top-collapse chrome)
for gone in (
    "pg-glossary", "pg-glossary-link", "pg-try-next", "pg-value-pill", "pg-tour-launch",
    "pg-pipeline", "pg-status-hint", "pg-split-toggle", "pg-guide-wat-cta",
    "pg-mobile-home", "pg-intro", "pg-tip-btn-", "pg-snippet-more", "pg-limits-panel",
    "pg-toggle-top", "pg-left-panel", "pg-toggle-left", "pg-drawer-backdrop", "pg-mode-tabs",
):
    assert gone not in pg_html, f"removed element '{gone}' must not remain in playground.html"
for gone_js in ("renderGlossary", "glossaryTitle", "glossaryListEl", "glossaryLinkEl", "starterComment", "renderTryNext", "echoStatusHint"):
    assert gone_js not in pg_js, f"removed symbol '{gone_js}' must not remain in playground.js"
for gone_css in (".pg-glossary", ".pg-tip-pop", ".pg-tip-btn", ".pg-mobile-home", ".pg-try-next", ".pg-pipeline"):
    assert gone_css not in css_txt, f"removed selector '{gone_css}' must not remain in styles.css"

# Header parity with index.html
assert "MIT · Verified Workbench" in pg_html, "playground.html header must match index.html brand badge"
for nav_href in ("./#features", "./#architecture", "./#benchmarks", "./#quickstart", "./#docs", "./playground.html"):
    assert f'href="{nav_href}"' in pg_html, f"playground.html header missing link {nav_href}"
assert 'href="./playground.html" aria-current="page"' in pg_html, "playground.html nav must mark current page"
assert "MIT · Verified Workbench" in index_html, "index.html brand badge changed unexpectedly"

# Default clean 2-pane state (no top-collapse or left sidebar)
assert 'data-panel-right="open"' in pg_html, "Plan A must start with data-panel-right='open'"
assert "data-panel-top=" not in pg_html, "Plan A must remove data-panel-top attribute"
assert "data-panel-left=" not in pg_html, "Plan A must remove data-panel-left attribute"

# Strict site/app.js contract: single right tablist with 7 [role=tab] and 7 [role=tabpanel]
import re as _re
assert len(_re.findall(r'role="tab"', pg_html)) == 7, "expected 7 role='tab' in unified right pane"
assert len(_re.findall(r'role="tabpanel"', pg_html)) == 7, "expected 7 role='tabpanel' in unified right pane"
for m in _re.finditer(r'<([a-z0-9]+)\b[^>]*\bdata-en="[^"]*"[^>]*\bdata-ja="[^"]*"[^>]*>(.*?)</\1>', pg_html, _re.S):
    assert "<" not in m.group(2), f"[data-en][data-ja] element <{m.group(1)}> must contain plain text only: {m.group(2)!r}"

# Google Docs-style menubar, cascading submenus, visual SVG pane toggles & native dialogs
for marker in (
    'id="pg-shell"',
    'id="pg-top-bar"',
    'id="pg-menubar"',
    'role="menubar"',
    'id="pg-menu-btn-mode"',
    'id="pg-menu-btn-examples"',
    'id="pg-menu-btn-code"',
    'id="pg-menu-btn-run"',
    'id="pg-menu-btn-view"',
    'id="pg-menu-btn-guide"',
    'class="pg-submenu-wrap"',
    'id="pg-top-progress"',
    'id="pg-center-panel"',
    'id="pg-right-panel"',
    'id="pg-settings-dialog"',
    'id="pg-cli-dialog"',
    'id="pg-tour-s5"',
    'id="pg-tour-callout"',
    'id="pg-toggle-right"',
    'id="pg-right-close"',
    'id="pg-reopen-right"',
    '<svg ',
    'id="pg-tab-output"',
    'id="pg-tab-wat"',
    'id="pg-tab-codegen"',
    'id="pg-mi-view-codegen"',
    'id="pg-panel-codegen"',
    'id="pg-codegen-pipeline-btn"',
    'id="pg-codegen-pipeline-popover"',
    'id="pg-codegen-open-cli"',
    'id="pg-codegen-target"',
    'id="pg-codegen-run"',
    'id="pg-codegen-dce"',
    'id="pg-codegen-exec-vm"',
    'id="pg-codegen-func-select"',
    'id="pg-codegen-filter"',
    'id="pg-codegen-toggle-full"',
    'id="pg-copy-codegen"',
    'id="pg-dl-codegen"',
    'id="pg-codegen-meta"',
    'id="pg-preview-codegen"',
    'id="pg-tab-lir"',
    'id="pg-tab-abi"',
    'id="pg-tab-info"',
    'id="pg-tab-bench"',
    'id="pg-compile-notice"',
    'id="pg-compile-notice-text"',
    'id="pg-compile-copy-res-btn"',
    'id="pg-compile-bench-btn"',
    'id="pg-bench-spec-size-name"',
    'id="pg-bench-spec-time-name"',
    'id="pg-cancel"',
    'id="pg-dirty-pill"',
    'id="pg-progress-banner"',
    'id="pg-error-actions"',
    'id="pg-recover-fuel"',
    'id="pg-highlight-layer"',
    'id="pg-info-summary"',
    'id="pg-info-protocol"',
    'id="pg-mi-mode-net"',
    'id="pg-mi-mode-c99"',
    'id="pg-input-net"',
    'id="pg-net-result-wrap"',
    'id="pg-net-wire"',
    'id="pg-net-preview-wrap"',
    'id="pg-net-preview-frame"',
    'id="pg-net-preview-url"',
    'id="pg-net-preview-reload"',
    'sandbox=""',
    'id="pg-tooltip"',
):
    assert marker in pg_html, f"missing #1228 element {marker} in playground.html"

assert pg_html.count('role="tooltip"') == 1, "expected exactly 1 portal tooltip role='tooltip'"
assert 'id="pg-guide-codegen"' not in pg_html, "permanent #pg-guide-codegen banner must remain removed (#1421)"
assert 'id="pg-codegen-dce" class="btn btn-ghost pg-mini-btn pg-toggle-btn" type="button" aria-pressed="true" data-tip-key="codegenDce">DCE: ON</button>' in pg_html, "playground.html must default #pg-codegen-dce to ON (#1407)"
assert '<option value="scheme-lib">R7RS Library (.sld)</option>' in pg_html, "playground.html must include scheme-lib target option (#1407)"
assert pg_html.count('aria-live="polite"') >= 4, "expected >= 4 aria-live='polite' regions"

static_tip_keys = set(_re.findall(r'\bdata-tip-key="([^"]+)"', pg_html))
assert 12 <= len(static_tip_keys) <= 28, f"expected 12..28 targeted data-tip-key values, got {len(static_tip_keys)}"

pg_worker = (site / "playground-worker.js").read_text(encoding="utf-8")
assert 'type: "progress"' in pg_worker, "playground-worker.js must emit staged progress messages"
for sym in ("liveCogenModuleCache", "RULE_FIELD_WHITELIST", "ALLOWED_LIVE_IMPORTS", "ALLOWED_CODEGEN_TARGETS", "runC99Preset"):
    assert sym in pg_worker, f"missing #1235/#1236/#1237 symbol '{sym}' in playground-worker.js"
for sym in ("setupMenuBar", "bindSubmenuWrap", "syncMenuChecks", "tourCallouts", "tabGuides", "renderSyntaxHighlight", "cancelCurrent", "32768", "setupPortalTooltips", "mr-constfold", "mr-custom-sla", "compileBtnCogen", "runCodegenPreview", "codegenPreviewCache", "c99-hello", "c99-bounds-trap", "c99-fuel-loop", "buildCodegenCacheKey", "formatCodegenDceDelta", "setupCodegenPipelineDisclosure", "renderCodegenPipelineDisclosure"):
    assert sym in pg_js, f"missing #1228/#1235/#1236/#1237/#1407 symbol '{sym}' in playground.js"
assert "let codegenDceEnabled = true;" in pg_js, "playground.js must default codegenDceEnabled to true (#1407)"
assert "unused Scheme runtime helpers" not in pg_js, "playground.js must update stale codegenDce tooltip (#1407)"
assert '"scheme-lib"' in pg_worker and 'msg.preset !== "discount"' in pg_worker, "playground-worker.js must allow scheme-lib and discount preview (#1407)"
assert 'preset.id !== "discount"' in pg_js and 'preset.id === "discount"' in pg_js, "discount preset must be enabled for codegen preview (#1407)"
dc_mf = json.loads((site / "playground-assets/manifest.json").read_text(encoding="utf-8"))
assert "scheme-lib" in dc_mf["codegenPreview"]["targets"], "manifest.json must list scheme-lib target (#1407)"
dc_preset_mf = next(p for p in dc_mf["presets"] if p["id"] == "discount")
assert "..." not in dc_preset_mf["defaultSource"], "discount.defaultSource must be real compilable source (#1407)"
assert dc_preset_mf["defaultSource"].strip() == Path("examples/export/discount_rules.scm").read_text(encoding="utf-8").strip(), "discount.defaultSource must match examples/export/discount_rules.scm"

# WCAG AA tokens & reduced motion
for css_tok in ("#8496ae", "--success-text: #047857", "--danger-text: #b91c1c", "prefers-reduced-motion"):
    assert css_tok in css_txt, f"missing WCAG/A11y token '{css_tok}' in styles.css"

# Layout stability (zero button jitter) & tab border anti-clipping regressions
assert pg_html.index('class="pg-menubar-status"') < pg_html.index('class="pg-menubar-actions"'), (
    "pg-menubar-status must appear before pg-menubar-actions so variable status text never shifts buttons"
)
cancel_tag = _re.search(r'<button[^>]*id="pg-cancel"[^>]*>', pg_html)
assert cancel_tag and "disabled" in cancel_tag.group(0) and "hidden" not in cancel_tag.group(0), (
    "#pg-cancel must stay mounted with disabled (not hidden) to prevent layout shift"
)
pg_tabs_block = css_txt.split(".pg-tabs {", 1)[1].split("}", 1)[0]
for req_css in ("border-bottom: 0;", "flex-wrap: nowrap;", "padding: 4px 4px;"):
    assert req_css in pg_tabs_block, f".pg-tabs must override inherited .tab-list with '{req_css}'"
assert "body.pg-workbench .btn:hover" in css_txt and "transform: none;" in css_txt, (
    "body.pg-workbench .btn:hover must disable vertical translateY hop"
)

print(f"  [PASS] manifest.json, #1228 Google Docs menu IDE, header parity, app.js contract & {len(static_tip_keys)} targeted tip keys verified")
PY

echo "=== [2/4] Static security & CSP positive/negative verification ==="
./build/verify_pages_site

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
if ./build/verify_pages_site --site-dir "$d1" >/dev/null 2>&1; then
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
if ./build/verify_pages_site --site-dir "$d2" >/dev/null 2>&1; then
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
if ./build/verify_pages_site --site-dir "$d3" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject missing worker-src 'self'" >&2; exit 1
fi
echo "  [PASS] missing worker-src 'self' rejected"

# Negative 4: forbidden sink innerHTML in playground.js & playground-worker.js MUST FAIL
for jsf in playground.js playground-worker.js; do
  dn="$(make_copy "neg_${jsf}")"
  printf '\n// test\nel.innerHTML = "";\n' >>"$dn/$jsf"
  if ./build/verify_pages_site --site-dir "$dn" >/dev/null 2>&1; then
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
if ./build/verify_pages_site --site-dir "$d5" >/dev/null 2>&1; then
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
if ./build/verify_pages_site --site-dir "$d6" >/dev/null 2>&1; then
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
if ./build/verify_pages_site --site-dir "$d7" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject CWE-22 compiler.wasm traversal in manifest.json" >&2; exit 1
fi
echo "  [PASS] manifest.json compiler.wasm traversal (CWE-22) rejected"

# Negative 8: CWE-22 escape in manifest.json "codegenPreview.wasm" MUST FAIL
d8="$(make_copy neg_codegen_traversal)"
python3 -c '
import json
from pathlib import Path
p = Path("'"$d8"'/playground-assets/manifest.json")
data = json.loads(p.read_text(encoding="utf-8"))
data["codegenPreview"]["wasm"] = "../index.html"
p.write_text(json.dumps(data), encoding="utf-8")
'
if ./build/verify_pages_site --site-dir "$d8" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject CWE-22 codegenPreview.wasm traversal in manifest.json" >&2; exit 1
fi
echo "  [PASS] manifest.json codegenPreview.wasm traversal (CWE-22) rejected"

# Negative 9/10/11: iframe sandbox enforcement (Issue #1239)
d9="$(make_copy neg9_no_sandbox)"
python3 - "$d9/playground.html" <<'PY'
import sys
from pathlib import Path
p = Path(sys.argv[1])
p.write_text(p.read_text(encoding="utf-8").replace(' sandbox=""', ''), encoding="utf-8")
PY
if ./build/verify_pages_site --site-dir "$d9" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject iframe without sandbox" >&2; exit 1
fi
echo "  [PASS] iframe without sandbox rejected"

d10="$(make_copy neg10_allow_scripts)"
python3 - "$d10/playground.html" <<'PY'
import sys
from pathlib import Path
p = Path(sys.argv[1])
p.write_text(p.read_text(encoding="utf-8").replace('sandbox=""', 'sandbox="allow-scripts"'), encoding="utf-8")
PY
if ./build/verify_pages_site --site-dir "$d10" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject iframe sandbox='allow-scripts'" >&2; exit 1
fi
echo "  [PASS] iframe sandbox='allow-scripts' rejected"

d11="$(make_copy neg11_allow_same_origin)"
python3 - "$d11/playground.html" <<'PY'
import sys
from pathlib import Path
p = Path(sys.argv[1])
p.write_text(p.read_text(encoding="utf-8").replace('sandbox=""', 'sandbox="allow-same-origin"'), encoding="utf-8")
PY
if ./build/verify_pages_site --site-dir "$d11" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject iframe sandbox='allow-same-origin'" >&2; exit 1
fi
echo "  [PASS] iframe sandbox='allow-same-origin' rejected"

# Negative 12: CWE-22 traversal & SHA-256 tamper in manifest.json r7rsSamples MUST FAIL (#1267)
d12="$(make_copy neg12_r7rs_traversal)"
python3 - "$d12/playground-assets/manifest.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text(encoding="utf-8"))
data["r7rsSamples"]["aot"]["path"] = "../index.html"
p.write_text(json.dumps(data), encoding="utf-8")
PY
if ./build/verify_pages_site --site-dir "$d12" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject CWE-22 r7rsSamples traversal" >&2; exit 1
fi
echo "  [PASS] manifest.json r7rsSamples traversal (CWE-22) rejected"

d13="$(make_copy neg13_r7rs_sha)"
python3 - "$d13/playground-assets/manifest.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text(encoding="utf-8"))
data["r7rsSamples"]["full"]["sha256"] = "0" * 64
p.write_text(json.dumps(data), encoding="utf-8")
PY
if ./build/verify_pages_site --site-dir "$d13" >/dev/null 2>&1; then
  echo "FAIL: verifier must reject r7rsSamples SHA-256 mismatch" >&2; exit 1
fi
echo "  [PASS] manifest.json r7rsSamples SHA-256 mismatch rejected"

echo "=== [3/4] Node.js syntax check, ABI header check & Wasm execution ==="
node --check site/playground-sw.js
node --input-type=module <<'MJS'
import fs from "node:fs";
import vm from "node:vm";
import assert from "node:assert/strict";

const swCode = fs.readFileSync("site/playground-sw.js", "utf8");
const ctx = vm.createContext({
  URL,
  Headers,
  Response,
  TextEncoder,
  Uint8Array,
  ArrayBuffer,
  Set,
  setTimeout,
  clearTimeout,
});
vm.runInContext(swCode, ctx);

// Subpath-compatible routing (Issue #1239)
const scope = "https://proteus-lang.org/proteus/";
assert.equal(ctx.extractVirtualPath("https://proteus-lang.org/proteus/__virtual-http__/page", scope), "/page");
assert.equal(ctx.extractVirtualPath("https://proteus-lang.org/proteus/__virtual-http__/api/v1?x=1", scope), "/api/v1?x=1");
assert.equal(ctx.extractVirtualPath("https://proteus-lang.org/proteus/playground.html", scope), null);
assert.equal(ctx.extractVirtualPath("https://evil.example/__virtual-http__/page", scope), null);

// Header sanitization & forced security headers
const safeHdrs = ctx.sanitizeVirtualHeaders([
  { name: "Content-Type", value: "text/html; charset=utf-8" },
  { name: "Set-Cookie", value: "sid=evil" },
  { name: "Clear-Site-Data", value: '"*"' },
  { name: "Service-Worker-Allowed", value: "/" },
  { name: "Location", value: "https://evil.example/phish" },
  { name: "Content-Security-Policy", value: "default-src *" },
], "https://proteus-lang.org");
assert.equal(safeHdrs.get("set-cookie"), null);
assert.equal(safeHdrs.get("clear-site-data"), null);
assert.equal(safeHdrs.get("service-worker-allowed"), null);
assert.equal(safeHdrs.get("location"), null);
assert.equal(safeHdrs.get("x-content-type-options"), "nosniff");
assert.equal(safeHdrs.get("referrer-policy"), "no-referrer");
assert.ok((safeHdrs.get("content-security-policy") || "").includes("default-src 'none'"));

// 64 KiB body cap & status clamping
const bigResp = ctx.buildSafeVirtualResponse({ status: 999, headers: [], bodyBytes: new Uint8Array(70000) }, "https://proteus-lang.org");
assert.equal(bigResp.status, 502);
const bigBuf = new Uint8Array(await bigResp.arrayBuffer());
assert.equal(bigBuf.byteLength, 65536);
console.log("  [PASS] playground-sw.js routing, header sanitization, 64 KiB cap & status clamp verified");
MJS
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

// 5. URL hash Base64URL + deflate-raw (#v2:) / deflate (#v2z:) / legacy (#pg=) round-trip, ratio & CWE-20/CWE-400/CWE-409 guards (#1410)
const zlib = await import("node:zlib");
const { Duplex } = await import("node:stream");
const pgSrc = fs.readFileSync("site/playground.js", "utf8");
const pgHtml = fs.readFileSync("site/playground.html", "utf8");
assert.ok(pgHtml.includes("id=\"pg-share-dl-source\""), "download source fallback button must exist in playground.html (#1410)");
const mShareBlock = pgSrc.match(/\/\* --- URL Hash Share[\s\S]*?\/\* --- End URL Hash Share --- \*\//);
assert.ok(mShareBlock, "URL Hash Share block must exist in playground.js");
const buildShareHelpers = (CS, DS) => {
  const fn = new Function(
    "SHARE_MAX_HASH", "SHARE_WARN_URL_CHARS", "SHARE_MAX_DECOMPRESSED_BYTES",
    "SHARE_MAX_SOURCE", "SHARE_MAX_INPUT", "SHARE_MAX_FUEL",
    "SHARE_DEFAULT_FUEL", "SHARE_DEFAULT_TARGET",
    "CompressionStream", "DecompressionStream",
    `${mShareBlock[0]}\nreturn { bytesToBase64Url, base64UrlToBytes, toBase64Url, encodeShareHashAsync, decodeShareHash, decodeShareHashAsync, compressStream };`
  );
  return fn(16384, 4096, 32768, 8192, 1024, 100000, 10000, "x86-64", CS, DS);
};
// Shim deflate-raw via node:zlib for Node 18 runtimes lacking CompressionStream("deflate-raw")
class ZlibRawCompressionStream {
  constructor(format) {
    if (format !== "deflate-raw") {
      throw new TypeError(`Unsupported format: ${format}`);
    }
    const web = Duplex.toWeb(zlib.createDeflateRaw());
    this.readable = web.readable;
    this.writable = web.writable;
  }
}
class ZlibRawDecompressionStream {
  constructor(format) {
    if (format !== "deflate-raw") {
      throw new TypeError(`Unsupported format: ${format}`);
    }
    const web = Duplex.toWeb(zlib.createInflateRaw());
    this.readable = web.readable;
    this.writable = web.writable;
  }
}
const rawHelpers = buildShareHelpers(ZlibRawCompressionStream, ZlibRawDecompressionStream);
const nativeHelpers = buildShareHelpers(globalThis.CompressionStream, globalThis.DecompressionStream);
const { bytesToBase64Url, toBase64Url, encodeShareHashAsync, decodeShareHash, decodeShareHashAsync, compressStream } = rawHelpers;
const validIds = ["scheme", "mini_rules", "discount"];

// 5a. Legacy #pg= v1 round-trip & backward compatibility
const okHash = "#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "scheme", s: "(+ 1 2) ; 日本語", i: "", f: 5000 }));
const parsed = decodeShareHash(okHash, validIds);
assert.equal(parsed.presetId, "scheme");
assert.equal(parsed.source, "(+ 1 2) ; 日本語");
assert.equal(parsed.fuel, 5000);
assert.equal(parsed.clamped, false);
assert.equal(parsed.dce, true, "legacy v1 hash must default dce to true (#1407)");
assert.equal(parsed.target, "x86-64", "legacy v1 hash must default target to x86-64 (#1407)");
const parsedAsync = await decodeShareHashAsync(okHash, validIds);
assert.deepEqual(parsedAsync, parsed);

// d/t round-trip & CWE-20 negative checks (#1407)
const dtOff = decodeShareHash("#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "discount", s: "(+ 1 1)", i: "", f: 1000, d: false, t: "scheme-lib" })), validIds);
assert.equal(dtOff.presetId, "discount");
assert.equal(dtOff.dce, false);
assert.equal(dtOff.target, "scheme-lib");
const dtOn = decodeShareHash("#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "scheme", s: "(+ 1 1)", i: "", f: 1000, d: true, t: "c" })), validIds);
assert.equal(dtOn.dce, true);
assert.equal(dtOn.target, "c");
assert.equal(decodeShareHash("#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "scheme", s: "", i: "", f: 1, d: "yes" })), validIds), null);
assert.equal(decodeShareHash("#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "scheme", s: "", i: "", f: 1, t: "mips" })), validIds), null);
assert.equal(decodeShareHash("#pg=" + toBase64Url(JSON.stringify({ v: 1, p: "scheme", s: "", i: "", f: 1, t: 123 })), validIds), null);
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

// Shared ~2.5 KiB Scheme sample for compression ratio checks
const sampleBlock = [
  "(define (filter pred xs)",
  "  (if (null? xs) (quote ())",
  "      (if (pred (car xs))",
  "          (cons (car xs) (filter pred (cdr xs)))",
  "          (filter pred (cdr xs)))))",
  "(define (fold-left f acc xs)",
  "  (if (null? xs) acc (fold-left f (f acc (car xs)) (cdr xs))))",
  "(define (sum-even lst)",
  "  (fold-left + 0 (filter (lambda (n) (= (modulo n 2) 0)) lst)))",
  "",
].join("\n");
const realisticSrc = sampleBlock.repeat(8);
assert.ok(realisticSrc.length >= 2000 && realisticSrc.length <= 4096, `unexpected sample len ${realisticSrc.length}`);

// 5b. Path A: #v2: deflate-raw primary (round-trip, ratio, CWE-409/CWE-20)
const v2DefEnc = await encodeShareHashAsync({ presetId: "scheme", source: "(+ 1 2) ; 日本語\n".repeat(30), input: "", fuel: 10000, dce: true, target: "x86-64" });
assert.equal(v2DefEnc.ok, true);
assert.equal(v2DefEnc.format, "v2");
const v2DefDec = await decodeShareHashAsync(`#${v2DefEnc.fragment}`, validIds);
assert.equal(v2DefDec.presetId, "scheme");
assert.equal(v2DefDec.source, "(+ 1 2) ; 日本語\n".repeat(30));
assert.equal(v2DefDec.input, "");
assert.equal(v2DefDec.fuel, 10000);
assert.equal(v2DefDec.dce, true);
assert.equal(v2DefDec.target, "x86-64");

const v2NonDefEnc = await encodeShareHashAsync({ presetId: "discount", source: "(define (f x) (+ x 1))\n".repeat(20), input: "tier=2 amount=1000", fuel: 2500, dce: false, target: "scheme-lib" });
assert.equal(v2NonDefEnc.ok, true);
assert.equal(v2NonDefEnc.format, "v2");
const v2NonDefDec = await decodeShareHashAsync(`#${v2NonDefEnc.fragment}`, validIds);
assert.equal(v2NonDefDec.presetId, "discount");
assert.equal(v2NonDefDec.input, "tier=2 amount=1000");
assert.equal(v2NonDefDec.fuel, 2500);
assert.equal(v2NonDefDec.dce, false);
assert.equal(v2NonDefDec.target, "scheme-lib");

const ratioEnc = await encodeShareHashAsync({ presetId: "scheme", source: realisticSrc, input: "", fuel: 10000, dce: true, target: "x86-64" });
assert.equal(ratioEnc.ok, true);
assert.equal(ratioEnc.format, "v2");
assert.ok(ratioEnc.compressedLength < ratioEnc.rawLength * 0.6, `expected <60% ratio, got ${ratioEnc.compressedLength}/${ratioEnc.rawLength}`);
const ratioDec = await decodeShareHashAsync(`#${ratioEnc.fragment}`, validIds);
assert.equal(ratioDec.source, realisticSrc);
console.log(`  [PASS] #v2: deflate-raw ratio: #pg=${ratioEnc.rawLength} -> #v2:=${ratioEnc.compressedLength} chars (-${ratioEnc.savingsPct}%)`);

const bombBytes = await compressStream("deflate-raw", new TextEncoder().encode("A".repeat(65536)));
const bombHash = `#v2:${bytesToBase64Url(bombBytes)}`;
assert.ok(bombHash.length < 512, "zip bomb payload should be compact on the wire");
assert.equal(await decodeShareHashAsync(bombHash, validIds), null, "CWE-409 zip bomb (#v2:) must be rejected");
assert.equal(await decodeShareHashAsync("#v2:AAAA", validIds), null, "corrupted deflate-raw must be rejected");
assert.equal(await decodeShareHashAsync("#v2:!!!bad!!!", validIds), null, "invalid base64url (#v2:) must be rejected");
assert.equal(await decodeShareHashAsync(`#v2:${"A".repeat(17000)}`, validIds), null, "oversized hash (#v2:) must be rejected");
const wrongVerBytes = await compressStream("deflate-raw", new TextEncoder().encode(JSON.stringify({ v: 1, p: "scheme", s: "1" })));
assert.equal(await decodeShareHashAsync(`#v2:${bytesToBase64Url(wrongVerBytes)}`, validIds), null, "wrong version inside #v2: must be rejected");
const wrongVer99Bytes = await compressStream("deflate-raw", new TextEncoder().encode(JSON.stringify({ v: 99, p: "scheme", s: "1" })));
assert.equal(await decodeShareHashAsync(`#v2:${bytesToBase64Url(wrongVer99Bytes)}`, validIds), null, "version 99 inside #v2: must be rejected");

// 5c. Path B: #v2z: native CompressionStream("deflate") fallback (Node 18 / Chrome 80-102)
const v2zEnc = await nativeHelpers.encodeShareHashAsync({ presetId: "scheme", source: realisticSrc, input: "", fuel: 10000, dce: true, target: "x86-64" });
assert.equal(v2zEnc.ok, true);
assert.ok(v2zEnc.format === "v2z" || v2zEnc.format === "v2", `expected v2z or v2 fallback, got ${v2zEnc.format}`);
assert.ok(v2zEnc.compressedLength < v2zEnc.rawLength * 0.6, `expected <60% fallback ratio, got ${v2zEnc.compressedLength}/${v2zEnc.rawLength}`);
const v2zDec = await nativeHelpers.decodeShareHashAsync(`#${v2zEnc.fragment}`, validIds);
assert.equal(v2zDec.source, realisticSrc);
console.log(`  [PASS] #${v2zEnc.format}: native stream ratio: #pg=${v2zEnc.rawLength} -> #${v2zEnc.format}:=${v2zEnc.compressedLength} chars (-${v2zEnc.savingsPct}%)`);

const zBombBytes = await nativeHelpers.compressStream("deflate", new TextEncoder().encode("A".repeat(65536)));
const zBombHash = `#v2z:${bytesToBase64Url(zBombBytes)}`;
assert.ok(zBombHash.length < 512, "deflate zip bomb payload should be compact on the wire");
assert.equal(await nativeHelpers.decodeShareHashAsync(zBombHash, validIds), null, "CWE-409 zip bomb (#v2z:) must be rejected");
assert.equal(await nativeHelpers.decodeShareHashAsync("#v2z:AAAA", validIds), null, "corrupted deflate must be rejected");
assert.equal(await nativeHelpers.decodeShareHashAsync("#v2z:!!!bad!!!", validIds), null, "invalid base64url (#v2z:) must be rejected");
assert.equal(await nativeHelpers.decodeShareHashAsync(`#v2z:${"A".repeat(17000)}`, validIds), null, "oversized hash (#v2z:) must be rejected");
const zWrongVerBytes = await nativeHelpers.compressStream("deflate", new TextEncoder().encode(JSON.stringify({ v: 1, p: "scheme", s: "1" })));
assert.equal(await nativeHelpers.decodeShareHashAsync(`#v2z:${bytesToBase64Url(zWrongVerBytes)}`, validIds), null, "wrong version inside #v2z: must be rejected");

// 5d. Path C: Fallback when CompressionStream is unavailable & short-input non-expansion
const noCsHelpers = buildShareHelpers(undefined, globalThis.DecompressionStream);
const fbEnc = await noCsHelpers.encodeShareHashAsync({ presetId: "scheme", source: "(+ 1 2)", input: "", fuel: 10000, dce: true, target: "x86-64" });
assert.equal(fbEnc.ok, true);
assert.equal(fbEnc.format, "pg");
assert.equal((await noCsHelpers.decodeShareHashAsync(`#${fbEnc.fragment}`, validIds)).source, "(+ 1 2)");
const tinyEnc = await encodeShareHashAsync({ presetId: "scheme", source: "1", input: "", fuel: 10000, dce: true, target: "x86-64" });
assert.equal(tinyEnc.ok, true);
assert.ok(tinyEnc.compressedLength <= tinyEnc.rawLength, "encoded fragment must never exceed legacy #pg=");
assert.equal(await noCsHelpers.decodeShareHashAsync(`#${v2zEnc.fragment}`, validIds).then((r) => r.source), realisticSrc);

// 5e. Oversized input/source must refuse silent truncation (CWE-400)
const overSrc = await encodeShareHashAsync({ presetId: "scheme", source: "a".repeat(8193), input: "", fuel: 10000, dce: true, target: "x86-64" });
assert.equal(overSrc.ok, false);
assert.equal(overSrc.oversized, true);
const overIn = await encodeShareHashAsync({ presetId: "scheme", source: "1", input: "b".repeat(1025), fuel: 10000, dce: true, target: "x86-64" });
assert.equal(overIn.ok, false);
assert.equal(overIn.oversized, true);
console.log("  [PASS] URL hash share v1/v2/v2z round-trip, fallback & CWE-20/CWE-400/CWE-409 guards");

// 6. proteus-compiler.wasm live compile smoke (scheme + cogen)
const ALLOWED_IMPORTS = new Set([
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
]);
function assertAllowedImports(mod) {
  for (const imp of WebAssembly.Module.imports(mod)) {
    const key = `${imp.module}.${imp.name}`;
    assert.ok(imp.kind === "function" && ALLOWED_IMPORTS.has(key), `disallowed import ${key} (${imp.kind})`);
  }
}
const compMod = await load("site/playground-assets/proteus-compiler.wasm");
for (const [stdin, checkFn] of [
  ["#!mode=scheme\n(+ 1 1)", async (bytes) => {
    const m = await WebAssembly.compile(bytes);
    assertAllowedImports(m);
    const h = createProteusHost();
    const inst = await WebAssembly.instantiate(m, h.imports);
    h.setMemory(inst.exports.memory);
    assert.equal(Number(inst.exports.proteus_main()), 2);
  }],
  ["#!mode=cogen\n(status == 200) ? 1 : 0", async (bytes, fields) => {
    assert.equal(fields, "status");
    const m = await WebAssembly.compile(bytes);
    assertAllowedImports(m);
    const h = createProteusHost();
    const inst = await WebAssembly.instantiate(m, h.imports);
    h.setMemory(inst.exports.memory);
    const ctx = inst.exports.mini_rules_ctx_create(4096, 100n);
    assert.equal(inst.exports.mini_rules_eval_rule(ctx, 200n), 1n);
    assert.equal(inst.exports.mini_rules_eval_rule(ctx, 500n), 0n);
  }],
  ["#!mode=cogen\n(100 > 50) ? 0 : 1", async (bytes, fields) => {
    assert.equal(fields.trim(), "");
    const m = await WebAssembly.compile(bytes);
    assertAllowedImports(m);
    const h = createProteusHost();
    const inst = await WebAssembly.instantiate(m, h.imports);
    h.setMemory(inst.exports.memory);
    const ctx = inst.exports.mini_rules_ctx_create(4096, 100n);
    assert.equal(inst.exports.mini_rules_eval_rule(ctx), 0n);
  }],
  ["#!mode=cogen\n(status >= 500 || latency > 150) ? 2 : 0", async (bytes, fields) => {
    assert.equal(fields.trim(), "status latency");
    const m = await WebAssembly.compile(bytes);
    assertAllowedImports(m);
    const h = createProteusHost();
    const inst = await WebAssembly.instantiate(m, h.imports);
    h.setMemory(inst.exports.memory);
    const ctx = inst.exports.mini_rules_ctx_create(4096, 100n);
    assert.equal(inst.exports.mini_rules_eval_rule(ctx, 503n, 20n), 2n);
    assert.equal(inst.exports.mini_rules_eval_rule(ctx, 200n, 200n), 2n);
    assert.equal(inst.exports.mini_rules_eval_rule(ctx, 200n, 20n), 0n);
  }],
  ["#!dce=1\n#!mode=scheme\n(+ 1 1)", async (bytes) => {
    const readUleb = (pos) => {
      let res = 0, shift = 0;
      while (true) {
        const b = bytes[pos++];
        res |= (b & 0x7f) << shift;
        if ((b & 0x80) === 0) return [res, pos];
        shift += 7;
      }
    };
    let pos = 8, initPages = -1;
    while (pos < bytes.byteLength) {
      const sid = bytes[pos++];
      const [slen, start] = readUleb(pos);
      if (sid === 5) {
        const [, p0] = readUleb(start);
        const [, p1] = readUleb(p0);
        [initPages] = readUleb(p1);
        break;
      }
      pos = start + slen;
    }
    assert.equal(initPages, 5, `expected zero-heap initial-pages=5 for (+ 1 1) #!dce=1, got ${initPages}`);
    const m = await WebAssembly.compile(bytes);
    assertAllowedImports(m);
    const h = createProteusHost();
    const inst = await WebAssembly.instantiate(m, h.imports);
    h.setMemory(inst.exports.memory);
    assert.equal(Number(inst.exports.proteus_main()), 2);
  }],
  ["#!dce=1\n#!mode=cogen\n(status == 200) ? 1 : 0", async (bytes, fields) => {
    assert.equal(fields, "status");
    const m = await WebAssembly.compile(bytes);
    assertAllowedImports(m);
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
{
  const wk1406 = fs.readFileSync("site/playground-worker.js", "utf8");
  assert.ok(wk1406.includes("const dceHdr = dce ? \"#!dce=1\\n\" : \"\";"), "playground-worker.js must forward #!dce=1");
  assert.ok(wk1406.includes("const stdin = `${dceHdr}#!mode=${mode}\\n${msg.source || \"\"}`;"), "compileAndRun must prepend dceHdr");
  assert.ok(pgSrc.includes("dce: codegenDceEnabled,"), "playground.js must pass dce: codegenDceEnabled");
}
console.log("  [PASS] proteus-compiler.wasm live compile smoke (scheme + cogen + #!dce=1 zero-heap)");

// 6b. proteus-codegen-preview.wasm live smoke (x86-64 / aarch64 / c / scheme / scheme-high / scheme-lib + discount)
const cgMod = await load("site/playground-assets/proteus-codegen-preview.wasm");
for (const [target, marker] of [
  ["x86-64", ".intel_syntax"],
  ["aarch64", "ret"],
  ["c", "scheme_entry"],
  ["scheme", "fn_proteus_fn_add2"],
  ["scheme-high", "fn_proteus_fn_add2"],
  ["scheme-lib", "(define-library (proteus preview)"],
]) {
  const h = createProteusHost({
    stdin: `#!target=${target}\n#!mode=scheme\n(define (add2 x y) (+ x y)) (add2 3 4)`,
    maxOutputBytes: 512 * 1024,
  });
  const inst = await WebAssembly.instantiate(cgMod, h.imports);
  h.setMemory(inst.exports.memory);
  assert.equal(Number(inst.exports.proteus_main()), 0);
  const out = h.getStdout();
  assert.ok(out.startsWith("OK\n"));
  const [text, , trunc] = out.slice(3).split("\x1f");
  assert.equal(trunc, "0");
  assert.ok(text.includes(marker), `codegen-preview ${target} missing ${marker}`);
}
{
  const mf1407 = JSON.parse(fs.readFileSync("site/playground-assets/manifest.json", "utf8"));
  const dcSrc1407 = mf1407.presets.find((p) => p.id === "discount").defaultSource;
  const h = createProteusHost({
    stdin: `#!dce=1\n#!target=scheme-lib\n#!mode=scheme\n${dcSrc1407}`,
    maxOutputBytes: 512 * 1024,
  });
  const inst = await WebAssembly.instantiate(cgMod, h.imports);
  h.setMemory(inst.exports.memory);
  assert.equal(Number(inst.exports.proteus_main()), 0);
  const out = h.getStdout();
  assert.ok(out.startsWith("OK\n"));
  for (const mk of ["(define-library (proteus preview)", "eval_discount", "checksum_bytes", "echo_bytes"]) {
    assert.ok(out.includes(mk), `discount scheme-lib DCE preview missing ${mk}`);
  }
}
console.log("  [PASS] proteus-codegen-preview.wasm live smoke (x86-64, aarch64, c, scheme, scheme-high, scheme-lib + discount)");

// 6c. proteus-cc.wasm live smoke (run + 2-stage codegen preview)
const ccMod = await load("site/playground-assets/proteus-cc.wasm");
{
  const h = createProteusHost({
    stdin: "#!mode=run\n#include <stdio.h>\nint main(void){ puts(\"hi\"); return 7; }",
    maxOutputBytes: 512 * 1024,
  });
  const inst = await WebAssembly.instantiate(ccMod, h.imports);
  h.setMemory(inst.exports.memory);
  assert.equal(Number(inst.exports.proteus_main()), 0);
  const out = h.getStdout();
  assert.ok(out.startsWith("OK\n"));
  const [rcStr, , so] = out.slice(3).split("\x1f");
  assert.equal(rcStr, "7");
  assert.equal(so, "hi\n");
}
{
  const h1 = createProteusHost({
    stdin: "#!mode=lir\nint add2(int a, int b){ return a + b; }\nint main(void){ return add2(3, 4); }",
    maxOutputBytes: 2 * 1024 * 1024,
  });
  const i1 = await WebAssembly.instantiate(ccMod, h1.imports);
  h1.setMemory(i1.exports.memory);
  assert.equal(Number(i1.exports.proteus_main()), 0);
  const out1 = h1.getStdout();
  assert.ok(out1.startsWith("LIR\n"));
  const h2 = createProteusHost({
    stdin: "#!target=c\n#!mode=lir\n#!gc=c-tu\n" + out1.slice(4),
    maxOutputBytes: 512 * 1024,
  });
  const i2 = await WebAssembly.instantiate(cgMod, h2.imports);
  h2.setMemory(i2.exports.memory);
  assert.equal(Number(i2.exports.proteus_main()), 0);
  assert.ok(h2.getStdout().includes("add2"));
}
console.log("  [PASS] proteus-cc.wasm live smoke (run + 2-stage codegen preview)");

// 7. Targeted I18N JA/EN tips & data-tip-key 100% parity
const htmlSrc = fs.readFileSync("site/playground.html", "utf8");
const staticKeys = [...new Set([...htmlSrc.matchAll(/\bdata-tip-key="([^"]+)"/g)].map((m) => m[1]))];
const i18nMatch = pgSrc.match(/const I18N = (\{[\s\S]*?\n\});\n/);
assert.ok(i18nMatch, "I18N object must exist in playground.js");
const I18N = new Function(`return (${i18nMatch[1]});`)();
const jaTipKeys = Object.keys(I18N.ja.tips).sort();
const enTipKeys = Object.keys(I18N.en.tips).sort();
assert.deepEqual(jaTipKeys, enTipKeys, "I18N.ja.tips and I18N.en.tips keys must match exactly");
for (const k of staticKeys) {
  assert.ok(I18N.ja.tips[k], `missing I18N.ja.tips.${k}`);
  assert.ok(I18N.en.tips[k], `missing I18N.en.tips.${k}`);
}
console.log(`  [PASS] Targeted I18N tips parity (${jaTipKeys.length} keys, ${staticKeys.length} static)`);

// 8. Output panel zero-CLS regression guards (Issue #1240)
{
  const cssSrc = fs.readFileSync("site/styles.css", "utf8");
  const openBraces = (cssSrc.match(/\{/g) || []).length;
  const closeBraces = (cssSrc.match(/\}/g) || []).length;
  assert.equal(openBraces, closeBraces, `styles.css brace mismatch: {=${openBraces} vs }=${closeBraces}`);

  assert.ok(!/\.pg-stdout-pre:empty\b/.test(cssSrc), ".pg-stdout-pre:empty shrink rule must stay removed");
  assert.ok(/\.pg-stdout-pre\s*\{[^}]*min-height:\s*84px\b/.test(cssSrc), ".pg-stdout-pre must keep min-height: 84px");
  assert.ok(/\.pg-tab-panel\s*\{[^}]*position:\s*relative\b/.test(cssSrc), ".pg-tab-panel must set position: relative");
  assert.ok(/\.pg-tab-panel\s*\{[^}]*scrollbar-gutter:\s*stable\b/.test(cssSrc), ".pg-tab-panel must set scrollbar-gutter: stable");
  assert.ok(/\.pg-progress-banner\s*\{[^}]*position:\s*absolute\b/.test(cssSrc), ".pg-progress-banner must be a non-shifting overlay");
  assert.ok(/\.pg-stdout-pre\[data-running="true"\],\s*\.pg-result-pre\[data-running="true"\]\s*\{[^}]*opacity:\s*0\.55/.test(cssSrc), "dimmed data-running style must exist");
  assert.ok(/@media\s*\(prefers-reduced-motion:\s*reduce\)\s*\{[\s\S]*?\.pg-stdout-pre\[data-running="true"\]/.test(cssSrc), "reduced-motion must disable data-running transition");

  const gridIdx = htmlSrc.indexOf("class=\"pg-output-grid\"");
  const noticeIdx = htmlSrc.indexOf("id=\"pg-compile-notice\"");
  assert.ok(gridIdx > 0 && noticeIdx > gridIdx, "#pg-compile-notice must be placed below .pg-output-grid");
  for (const id of ["pg-progress-banner", "pg-compile-notice", "pg-compile-notice-text", "pg-compile-copy-res-btn", "pg-compile-bench-btn", "pg-stdout", "pg-result"]) {
    assert.ok(htmlSrc.includes(`id="${id}"`), `missing required DOM id: ${id}`);
  }

  const delayMatch = pgSrc.match(/const PROGRESS_BANNER_DELAY_MS\s*=\s*(\d+)\s*;/);
  assert.ok(delayMatch && Number(delayMatch[1]) >= 150, "PROGRESS_BANNER_DELAY_MS must be >= 150 ms");
  assert.ok(pgSrc.includes("function hideProgressBanner()"), "hideProgressBanner() must exist");
  assert.ok(/function setRunning\([\s\S]*?setAttribute\("data-running"/.test(pgSrc), "setRunning() must toggle data-running");

  const runBodyMatch = pgSrc.match(/function runCurrent\(\)\s*\{([\s\S]*?)pendingTimer\s*=/);
  const compBodyMatch = pgSrc.match(/function compileCurrent\(\)\s*\{([\s\S]*?)pendingTimer\s*=/);
  assert.ok(runBodyMatch && !/stdoutPre\.textContent\s*=\s*""/.test(runBodyMatch[1]), "runCurrent() must not eagerly clear stdoutPre");
  assert.ok(runBodyMatch && !/resultPre\.textContent\s*=\s*""/.test(runBodyMatch[1]), "runCurrent() must not eagerly clear resultPre");
  assert.ok(compBodyMatch && !/stdoutPre\.textContent\s*=\s*""/.test(compBodyMatch[1]), "compileCurrent() must not eagerly clear stdoutPre");
  assert.ok(compBodyMatch && !/resultPre\.textContent\s*=\s*""/.test(compBodyMatch[1]), "compileCurrent() must not eagerly clear resultPre");
  assert.ok(!/if\s*\(progressBanner\)\s*progressBanner\.hidden\s*=\s*true;/.test(pgSrc.replace(/function hideProgressBanner\(\)[\s\S]*?\n\}/, "")), "all progressBanner hides must route through hideProgressBanner()");

  // Behavioral debounce test using extracted helper logic
  const hideFnMatch = pgSrc.match(/const PROGRESS_BANNER_DELAY_MS\s*=\s*\d+;[\s\S]*?function renderProgress\(msg\)\s*\{[\s\S]*?\n\}/);
  assert.ok(hideFnMatch, "progress banner debounce block must be extractable");
  const fakeTimers = new Map();
  let nextTid = 1;
  const fakeBanner = { hidden: true, textContent: "" };
  const fakeWin = {
    setTimeout(fn, ms) { const id = nextTid++; fakeTimers.set(id, { fn, ms }); return id; },
    clearTimeout(id) { fakeTimers.delete(id); },
  };
  const sim = new Function("window", "progressBanner", "t", "getRunning", `
    let isRunningNow = true;
    ${hideFnMatch[0]}
    return { renderProgress, hideProgressBanner, setRunningFlag: (v) => { isRunningNow = v; } };
  `)(fakeWin, fakeBanner, () => ({ progressText: (m) => `loading:${m.stage}` }), () => true);

  // Fast run: stays hidden and cancels pending timer cleanly
  sim.renderProgress({ stage: "running" });
  assert.equal(fakeBanner.hidden, true, "fast run must keep progressBanner hidden");
  assert.equal(fakeTimers.size, 1, "debounce timer should be scheduled");
  sim.hideProgressBanner();
  assert.equal(fakeTimers.size, 0, "hideProgressBanner() must cancel pending timer");
  assert.equal(fakeBanner.hidden, true);

  // Slow run: shows after delay and updates live when already visible
  sim.renderProgress({ stage: "downloading" });
  assert.equal(fakeBanner.hidden, true);
  const [entry] = [...fakeTimers.values()];
  assert.equal(entry.ms, Number(delayMatch[1]));
  fakeTimers.clear();
  entry.fn();
  assert.equal(fakeBanner.hidden, false, "slow run must reveal progressBanner after delay");
  assert.equal(fakeBanner.textContent, "loading:downloading");
  sim.renderProgress({ stage: "instantiating" });
  assert.equal(fakeBanner.textContent, "loading:instantiating");
  sim.hideProgressBanner();
  assert.equal(fakeBanner.hidden, true);
  console.log(`  [PASS] Output panel zero-CLS guards (CSS ${openBraces}==${closeBraces}, delay=${delayMatch[1]}ms, atomic swap, debounce)`);
}

// 9. All 33 snippets, live-compile diagnostics, C99 3-target codegen & Issue #1247 UI guards
{
  const manifest = JSON.parse(fs.readFileSync("site/playground-assets/manifest.json", "utf8"));
  const presetMap = Object.fromEntries(manifest.presets.map((p) => [p.id, p]));
  const applyMatch = pgSrc.match(/function applySnippet\(kind\)\s*\{[\s\S]*?\n\}/);
  assert.ok(applyMatch, "applySnippet must exist in playground.js");
  const swSrc = fs.readFileSync("site/playground-sw.js", "utf8");
  const rpcTimeoutMatch = swSrc.match(/const RPC_TIMEOUT_MS\s*=\s*(\d+)\s*;/);
  assert.ok(rpcTimeoutMatch && Number(rpcTimeoutMatch[1]) >= 10000, "SW RPC_TIMEOUT_MS must be >= 10000 ms");
  assert.ok(swSrc.includes("playground.html"), "SW must prefer playground.html client");
  const assetTimeoutMatch = pgSrc.match(/const ASSET_LOAD_TIMEOUT_MS\s*=\s*(\d+)\s*;/);
  assert.ok(assetTimeoutMatch && Number(assetTimeoutMatch[1]) >= 30000, "ASSET_LOAD_TIMEOUT_MS must be >= 30000 ms");
  assert.ok(pgSrc.includes("timeoutSetByLoopSnippet"), "loop-timeout reset guard must exist");

  // isLiveCompileSupported behavioral check
  const liveCapMatch = pgSrc.match(/function isLiveCompileSupported\(preset\)\s*\{[\s\S]*?\n\}/);
  assert.ok(liveCapMatch, "isLiveCompileSupported must exist in playground.js");
  const isLiveCompileSupported = new Function(`${liveCapMatch[0]}; return isLiveCompileSupported;`)();
  assert.equal(isLiveCompileSupported(presetMap.scheme), true);
  assert.equal(isLiveCompileSupported(presetMap.mini_rules), true);
  assert.equal(isLiveCompileSupported(presetMap.discount), false);
  assert.equal(isLiveCompileSupported(presetMap.net), false);
  assert.equal(isLiveCompileSupported(presetMap.c99), false);

  // analyzeParens behavioral check (net default, R7RS edge cases #1277 & all 36 samples)
  const parenMatch = pgSrc.match(/function analyzeParens\(text, presetId\)\s*\{[\s\S]*?\n\}/);
  assert.ok(parenMatch, "analyzeParens must exist in playground.js");
  const analyzeParens = new Function(`${parenMatch[0]}; return analyzeParens;`)();
  assert.deepEqual(analyzeParens(presetMap.net.defaultSource, "net"), { ok: true }, "net default source parens must be OK");
  assert.deepEqual(analyzeParens("(test-write-syntax \"|\\\"|\" \x27|\\\"|)", "scheme"), { ok: true }, "#1277 pipe symbol with escaped quote");
  assert.deepEqual(analyzeParens("(test-write-syntax \"|\\\\||\" \x27|\\||)", "scheme"), { ok: true }, "#1277 pipe symbol with escaped bar");
  assert.deepEqual(analyzeParens("(define |a(b\"c| 1) |a(b\"c|", "scheme"), { ok: true }, "#1277 pipe symbol with paren and quote");
  assert.deepEqual(analyzeParens("#| (unclosed \"str |# (+ 1 2)", "scheme"), { ok: true }, "#1277 block comment");
  assert.deepEqual(analyzeParens("#| ( #| ) |# ( |# (+ 1 2)", "scheme"), { ok: true }, "#1277 nested block comment");
  assert.deepEqual(analyzeParens("(list #\\( #\\) #\\\" #\\| #\\\\)", "scheme"), { ok: true }, "#1277 char literals");
  assert.deepEqual(analyzeParens("#\\\n(+ 1 2", "scheme"), { ok: false, kind: "unclosed", ch: "(", line: 2 }, "#1277 newline after char literal increments line");
  assert.deepEqual(analyzeParens("(+ 1 2))", "scheme"), { ok: false, kind: "unexpected", ch: ")", line: 1 }, "#1277 genuine unexpected paren");
  assert.deepEqual(analyzeParens("([)]", "scheme"), { ok: false, kind: "mismatch", ch: ")", expected: "]", line: 1 }, "#1277 genuine mismatched bracket");
  assert.deepEqual(analyzeParens("int f(int a, int b) { return (a | b); }", "c99"), { ok: true }, "#1277 C99 bitwise OR non-regression");

  // renderSyntaxHighlight behavioral check (#1277: R7RS |...|, #|...|#, #\\...)
  const hlMatch = pgSrc.match(/function renderSyntaxHighlight\(text, presetId\)\s*\{[\s\S]*?\n\}/);
  assert.ok(hlMatch, "renderSyntaxHighlight must exist in playground.js");
  assert.ok(hlMatch[0].includes("!/[;\"|()[\\]0-9A-Za-z_?!+\\-*/<>=#]/"), "renderSyntaxHighlight fallback regex must stop at |");
  const hlTokens = [];
  const fakeFrag = { appendChild: (node) => hlTokens.push(node) };
  const fakeLayer = { textContent: "", scrollTop: 0, scrollLeft: 0, appendChild: () => {} };
  const fakeArea = { scrollTop: 0, scrollLeft: 0 };
  const renderHL = new Function(
    "highlightLayer", "HIGHLIGHT_MAX_CHARS", "C99_KEYWORDS", "SCHEME_KEYWORDS", "RULE_KEYWORDS",
    "document", "appendTokSpan", "sourceArea",
    `${hlMatch[0]}; return renderSyntaxHighlight;`
  )(
    fakeLayer, 200000, new Set(), new Set(["define"]), new Set(),
    { createDocumentFragment: () => fakeFrag, createTextNode: (t) => ({ cls: "", text: t }) },
    (_p, cls, text) => hlTokens.push({ cls, text }),
    fakeArea
  );
  renderHL("(test-write-syntax \"|\\\"|\" \x27|\\\"|)\n#| (a |# #\\\" (+ 1 2)", "scheme");
  assert.ok(hlTokens.some((tok) => tok.cls === "tok-comment" && tok.text === "#| (a |#"), "#1277 block comment highlighted as tok-comment");
  assert.ok(hlTokens.some((tok) => tok.cls === "tok-string" && tok.text === "#\\\""), "#1277 char literal #\\\" highlighted as tok-string");
  assert.ok(!hlTokens.some((tok) => tok.cls === "tok-string" && tok.text.includes("(+ 1 2)")), "#1277 pipe symbol must not spill tok-string onto (+ 1 2)");
  assert.deepEqual(analyzeParens(fs.readFileSync("site/playground-assets/r7rs_aot_sample.scm", "utf8"), "scheme"), { ok: true }, "#1277 r7rs_aot_sample.scm parens OK");
  assert.deepEqual(analyzeParens(fs.readFileSync("site/playground-assets/r7rs_full_sample.scm", "utf8"), "scheme"), { ok: true }, "#1277 r7rs_full_sample.scm parens OK");

  // Extract all 33 snippets
  const snippets = [];
  for (const [presetId, list] of Object.entries(I18N.en.snippets)) {
    const preset = presetMap[presetId];
    for (const item of list) {
      const sourceArea = { value: preset.defaultSource || "" };
      const inputField = { value: preset.defaultInput || "" };
      const fuelInput = { value: String(preset.defaultFuel || 100000) };
      const timeoutInput = { value: "2000" };
      const modeLabel = { textContent: "" };
      const netProtoEl = { value: "http" };
      const netMethodEl = { value: "GET" };
      const netPathEl = { value: "/json" };
      const netBodyEl = { value: "" };
      const netMethodWrap = { hidden: false };
      const netPathWrap = { hidden: false };
      const fn = new Function(
        "getCurrentPreset", "sourceArea", "inputField", "fuelInput", "timeoutInput",
        "modeLabel", "netProtoEl", "netMethodEl", "netPathEl", "netBodyEl",
        "netMethodWrap", "netPathWrap", "syncNetProtoUi", "t",
        "clearLiveCogenState", "syncRulesFormFromRaw", "updateMiniRulesEngineState",
        "syncDiscountFormFromRaw", "updateContextLabel", "syncCompileAvailability", "syncMenuChecks",
        "updateLineNumbers", "updateCursorAndParens", "runCurrent", "loadBundledSampleSource",
        `let lastSnippetId = ""; let timeoutSetByLoopSnippet = false; let snippetLoadSeq = 0; ${applyMatch[0]}; return (k) => applySnippet(k);`
      )(
        () => preset, sourceArea, inputField, fuelInput, timeoutInput,
        modeLabel, netProtoEl, netMethodEl, netPathEl, netBodyEl,
        netMethodWrap, netPathWrap, () => {
          const isRaw = netProtoEl.value === "raw";
          netMethodWrap.hidden = isRaw;
          netPathWrap.hidden = isRaw;
        }, () => I18N.en,
        () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => {},
        (_key, relPath, fuelVal) => {
          sourceArea.value = fs.readFileSync(`site/${relPath}`, "utf8");
          fuelInput.value = String(fuelVal);
        }
      );
      fn(item.id);
      snippets.push({
        presetId,
        id: item.id,
        source: sourceArea.value,
        input: inputField.value,
        fuel: parseInt(fuelInput.value, 10),
        netProto: netProtoEl.value,
        netMethod: netMethodEl.value,
        netPath: netPathEl.value,
        netBody: netBodyEl.value,
      });
    }
  }
  assert.equal(snippets.length, 36, `expected 36 snippets, got ${snippets.length}`);

  const netMod = await load("site/playground-assets/proteus-net-vm.wasm");
  let runChecked = 0;
  for (const s of snippets) {
    assert.deepEqual(analyzeParens(s.source, s.presetId), { ok: true }, `${s.presetId}/${s.id} parens must be OK`);
    const p = presetMap[s.presetId];
    if (s.presetId === "scheme") {
      if (s.id === "loop-timeout") continue;
      const h = createProteusHost({ stdin: `#!fuel=${s.fuel}\n${s.source}`, maxOutputBytes: 256 * 1024 });
      const inst = await WebAssembly.instantiate(schemeMod, h.imports);
      h.setMemory(inst.exports.memory);
      const rc = Number(inst.exports.proteus_main());
      const out = h.getStdout();
      const sep = out.indexOf("\x1f");
      const tail = sep >= 0 ? out.slice(sep + 1) : String(rc);
      const isErr = rc === -1 && tail.startsWith("Error:");
      if (s.id === "loop-fuel") assert.equal(isErr, true, "loop-fuel must halt with fuel error");
      else assert.equal(isErr, false, `scheme/${s.id} failed: ${tail}`);
      runChecked += 1;
    } else if (s.presetId === "mini_rules") {
      const nums = s.input.match(/-?\d+/g).slice(0, 4).map(Number);
      if (s.source.trim() === p.canonicalSource.trim()) {
        const h = createProteusHost({ maxOutputBytes: 64 * 1024 });
        const inst = await WebAssembly.instantiate(mrMod, h.imports);
        h.setMemory(inst.exports.memory);
        const ctx = inst.exports.mini_rules_ctx_create(8192, BigInt(s.fuel));
        assert.ok(Number(inst.exports.mini_rules_eval_rule(ctx, ...nums.map(BigInt))) >= 0);
      } else {
        const h = createProteusHost({ stdin: `${nums.join(" ")}\n${s.source}`, maxOutputBytes: 64 * 1024 });
        const inst = await WebAssembly.instantiate(reMod, h.imports);
        h.setMemory(inst.exports.memory);
        assert.ok(Number(inst.exports.proteus_main()) >= 0);
        assert.ok(!h.getStdout().startsWith("Error:"));
      }
      runChecked += 1;
    } else if (s.presetId === "discount") {
      const tier = parseInt(s.input.match(/tier=(-?\d+)/)[1], 10);
      const amount = parseInt(s.input.match(/amount=(-?\d+)/)[1], 10);
      const inst = await WebAssembly.instantiate(dcMod, {});
      const ctx = inst.exports.discount_ctx_create(8192, BigInt(s.fuel));
      assert.ok(Number(inst.exports.discount_eval_discount(ctx, BigInt(tier), BigInt(amount))) >= 0);
      runChecked += 1;
    } else if (s.presetId === "net") {
      let reqStr;
      if (s.netProto === "raw") reqStr = s.netBody;
      else if (s.id === "net-http-bad") reqStr = "BROKEN_REQUEST\r\n\r\n";
      else reqStr = `${s.netMethod} ${s.netPath} HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n${s.netBody}`;
      const h = createProteusHost({
        stdin: `#!fuel=${s.fuel}\n#!net-port=8080\n#!net-max-conns=1\n${s.source}`,
        maxOutputBytes: 256 * 1024,
        virtualNet: { requests: [reqStr], maxFds: 64, maxBufBytes: 65536, maxRequests: 16 },
      });
      const inst = await WebAssembly.instantiate(netMod, h.imports);
      h.setMemory(inst.exports.memory);
      assert.equal(Number(inst.exports.proteus_main()), 0, `net/${s.id} non-zero exit`);
      const exs = h.getVirtualNetExchanges();
      assert.ok(exs.length > 0 && exs[0].responseBytes.byteLength > 0, `net/${s.id} empty response`);
      runChecked += 1;
    } else if (s.presetId === "c99") {
      assert.deepEqual(analyzeParens(s.source, "c99"), { ok: true }, `c99/${s.id} parens must be OK`);
      const h = createProteusHost({ stdin: `#!mode=run\n#!fuel=${s.fuel}\n${s.source}`, maxOutputBytes: 512 * 1024 });
      const inst = await WebAssembly.instantiate(ccMod, h.imports);
      h.setMemory(inst.exports.memory);
      assert.equal(Number(inst.exports.proteus_main()), 0, `c99/${s.id} non-zero exit`);
      const out = h.getStdout();
      if (s.id === "c99-bounds-trap" || s.id === "c99-fuel-loop") {
        assert.ok(out.startsWith("TRAP\n"), `c99/${s.id} expected TRAP, got ${out.slice(0, 80)}`);
        if (s.id === "c99-bounds-trap") {
          assert.ok(out.startsWith("TRAP\nuse-after-free\x1f"), `c99-bounds-trap expected use-after-free, got ${out.slice(0, 80)}`);
          const parts = out.slice(5).split("\x1f");
          assert.ok((parts[4] || "").includes("Allocated p: *p = 42"), `c99-bounds-trap missing alloc stdout: ${parts[4]}`);
          assert.ok((parts[4] || "").includes("Freed p; attempting use-after-free read..."), `c99-bounds-trap missing free stdout: ${parts[4]}`);
        }
      } else {
        assert.ok(out.startsWith("OK\n"), `c99/${s.id} expected OK, got ${out.slice(0, 80)}`);
      }
      runChecked += 1;
    }
  }

  // Live compile all 16 scheme + 6 mini_rules snippets
  let compPass = 0;
  for (const s of snippets) {
    if (s.presetId !== "scheme" && s.presetId !== "mini_rules") continue;
    const mode = s.presetId === "mini_rules" ? "cogen" : "scheme";
    const h = createProteusHost({ stdin: `#!mode=${mode}\n${s.source}`, maxOutputBytes: 4 * 1024 * 1024 });
    const inst = await WebAssembly.instantiate(compMod, h.imports);
    h.setMemory(inst.exports.memory);
    const rc = Number(inst.exports.proteus_main());
    const out = h.getStdout();
    if (s.id === "vm-json-regex" || s.id === "vm-srfi-pure") {
      assert.equal(rc, -1, `${s.id} should cleanly refuse AOT compile`);
      assert.ok(out.includes("Wasm32 AOT does not bundle VM-only library"), `${s.id} unexpected msg: ${out}`);
      assert.ok(!out.includes("unresolved function symbol"), `${s.id} must not hit linker error`);
    } else if (s.id === "r7rs-full") {
      assert.equal(rc, -1, `${s.id} should cleanly refuse oversized AOT compile`);
      assert.ok(out.includes("input exceeds 32 KiB limit (CWE-400)"), `${s.id} unexpected msg: ${out}`);
      assert.ok(!out.includes("unresolved function symbol"), `${s.id} must not hit linker error`);
    } else {
      assert.equal(rc, 0, `compile ${s.presetId}/${s.id} failed: ${out}`);
      assert.ok(out.startsWith("OK\n"), `compile ${s.presetId}/${s.id} missing OK`);
      const [b64] = out.slice(3).split("\x1f");
      const bytes = Uint8Array.from(Buffer.from(b64, "base64"));
      assert.ok(WebAssembly.validate(bytes), `compile ${s.presetId}/${s.id} invalid wasm`);
    }
    compPass += 1;
  }

  // C99 5 snippets x 3 targets (15/15) codegen preview
  let cgPass = 0;
  for (const s of snippets) {
    if (s.presetId !== "c99") continue;
    const cch = createProteusHost({ stdin: `#!mode=lir\n${s.source}`, maxOutputBytes: 2 * 1024 * 1024 });
    const cci = await WebAssembly.instantiate(ccMod, cch.imports);
    cch.setMemory(cci.exports.memory);
    assert.equal(Number(cci.exports.proteus_main()), 0, `c99 lir ${s.id} failed`);
    const ccout = cch.getStdout();
    assert.ok(ccout.startsWith("LIR\n"));
    for (const target of ["x86-64", "aarch64", "c"]) {
      const h = createProteusHost({
        stdin: `#!target=${target}\n#!mode=lir\n#!gc=c-tu\n${ccout.slice(4)}`,
        maxOutputBytes: 512 * 1024,
      });
      const inst = await WebAssembly.instantiate(cgMod, h.imports);
      h.setMemory(inst.exports.memory);
      assert.equal(Number(inst.exports.proteus_main()), 0, `cg ${s.id}/${target} failed: ${h.getStdout()}`);
      const out = h.getStdout();
      assert.ok(out.startsWith("OK\n"), `cg ${s.id}/${target} missing OK`);
      if (target === "aarch64") {
        if (s.id === "c99-hello") assert.ok(out.includes("b.gt"), "c99-hello aarch64 must emit b.gt");
        if (s.id === "c99-struct-ptr") assert.ok(out.includes("b.ge"), "c99-struct-ptr aarch64 must emit b.ge");
        if (s.id === "c99-math-float") {
          assert.ok(out.includes("adrp") && out.includes(".L_c99_fp64_"), "c99-math-float aarch64 must emit adrp & fp64 rodata");
        }
      }
      cgPass += 1;
    }
  }
  console.log(`  [PASS] #1247 full matrix: ${runChecked}/35 runs, ${compPass}/23 live compiles, ${cgPass}/15 C99 codegen previews, UI guards`);

  // Issue #1307: Generated R7RS Scheme (scheme / scheme-high) executes cleanly in proteus-vm.wasm
  {
    const ioFibSrc = `(define (fib n)\n  (if (<= n 1)\n      n\n      (+ (fib (- n 1)) (fib (- n 2)))))\n(display "1 + 1 = ")\n(display (+ 1 1))\n(newline)\n(display "fib(10) = ")\n(display (fib 10))\n(newline)\n(fib 10)\n`;
    const runWasmCodegen = async (tgt, src) => {
      const h = createProteusHost({ stdin: `#!target=${tgt}\n#!mode=scheme\n${src}` });
      const inst = await WebAssembly.instantiate(cgMod, h.imports);
      h.setMemory(inst.exports.memory);
      return { rc: Number(inst.exports.proteus_main()), out: h.getStdout() };
    };
    const runWasmVm = async (src) => {
      const h = createProteusHost({ stdin: `#!fuel=2000000\n${src}` });
      const inst = await WebAssembly.instantiate(schemeMod, h.imports);
      h.setMemory(inst.exports.memory);
      return { rc: Number(inst.exports.proteus_main()), out: h.getStdout() };
    };
    for (const tgt of ["scheme", "scheme-high"]) {
      const cg = await runWasmCodegen(tgt, ioFibSrc);
      assert.equal(cg.rc, 0, `#1307 codegen ${tgt} failed`);
      const [genCode] = cg.out.slice(3).split("\x1f");
      const vr = await runWasmVm(genCode);
      assert.equal(vr.rc, 0, `#1307 vm ${tgt} failed: ${JSON.stringify(vr.out)}`);
      assert.equal(vr.out, "1 + 1 = 2\nfib(10) = 55\n\x1f55", `#1307 vm ${tgt} stdout mismatch`);
    }
    assert.ok(pgSrc.includes("runGeneratedSchemeInVm"), "playground.js must define runGeneratedSchemeInVm");
    console.log("  [PASS] #1307 R7RS Scheme (scheme / scheme-high) -> proteus-vm.wasm round-trip + UI button");
  }
}

// 10. Issue #1248: [hidden] overrides, compact #pg-input-net grid & srcdoc Live Preview guards
{
  const cssSrc = fs.readFileSync("site/styles.css", "utf8");
  assert.ok(/body\.pg-workbench\s+\[hidden\]\s*\{[^}]*display:\s*none\s*!important/.test(cssSrc), "body.pg-workbench [hidden] must enforce display: none !important");
  assert.ok(/\.pg-net-preview-wrap\[hidden\]\s*\{[^}]*display:\s*none/.test(cssSrc), ".pg-net-preview-wrap[hidden] must hide preview wrap");
  assert.ok(/\.pg-field\[hidden\]\s*\{[^}]*display:\s*none/.test(cssSrc), ".pg-field[hidden] must hide fields");
  assert.ok(/#pg-input-net\s+\.pg-field-grid\s*\{/.test(cssSrc), "#pg-input-net .pg-field-grid must be defined for single-row layout");
  assert.ok(/#pg-input-net\[data-proto="raw"\]\s+\.pg-field-grid\s*\{/.test(cssSrc), "#pg-input-net[data-proto=\"raw\"] .pg-field-grid must be defined");
  const frameHeightMatch = cssSrc.match(/\.pg-net-preview-frame\s*\{[^}]*height:\s*(\d+)px/);
  assert.ok(frameHeightMatch && Number(frameHeightMatch[1]) <= 160, ".pg-net-preview-frame height must be compact (<= 160px)");

  assert.ok(pgSrc.includes("netPreviewFrameEl.srcdoc"), "playground.js must render preview via srcdoc (avoiding opaque-origin SW bypass 404)");
  assert.ok(!pgSrc.includes("./__virtual-http__/"), "playground.js must not navigate sandbox=\"\" iframe to ./__virtual-http__/");

  const escMatch = pgSrc.match(/function escapeHtmlText\(str\)\s*\{[\s\S]*?\n\}/);
  const hdrMatch = pgSrc.match(/function getHttpHeaderValue\(headers, name\)\s*\{[\s\S]*?\n\}/);
  const isHtmlMatch = pgSrc.match(/function isHtmlHttpResponse\(parsed\)\s*\{[\s\S]*?\n\}/);
  const srcdocMatch = pgSrc.match(/function buildPreviewSrcdoc\(parsed\)\s*\{[\s\S]*?\n\}/);
  assert.ok(escMatch && hdrMatch && isHtmlMatch && srcdocMatch, "srcdoc preview helpers must exist in playground.js");
  const previewApi = new Function(
    "PREVIEW_MAX_BYTES",
    `${escMatch[0]}\n${hdrMatch[0]}\n${isHtmlMatch[0]}\n${srcdocMatch[0]}\nreturn { isHtmlHttpResponse, buildPreviewSrcdoc };`
  )(65536);

  assert.equal(previewApi.isHtmlHttpResponse({ headers: [{ name: "Content-Type", value: "text/html; charset=utf-8" }], body: "<p>hi</p>" }), true);
  assert.equal(previewApi.isHtmlHttpResponse({ headers: [{ name: "Content-Type", value: "application/json" }], body: "{}" }), false);
  assert.equal(previewApi.isHtmlHttpResponse({ headers: [{ name: "Content-Type", value: "text/plain" }], body: "OK" }), false);
  assert.equal(previewApi.isHtmlHttpResponse({ headers: [], body: "<!doctype html><html></html>" }), true);

  const escapedDoc = previewApi.buildPreviewSrcdoc({ headers: [{ name: "Content-Type", value: "text/plain" }], body: "<script>alert(1)</script>" });
  assert.ok(escapedDoc.includes("&lt;script&gt;alert(1)&lt;/script&gt;") && !escapedDoc.includes("<script>"), "non-HTML preview must escape script tags");
  const htmlBody = "<!doctype html><html><body><h3>Proteus Virtual HTTP</h3></body></html>";
  assert.equal(previewApi.buildPreviewSrcdoc({ headers: [{ name: "Content-Type", value: "text/html; charset=utf-8" }], body: htmlBody }), htmlBody);
  console.log(`  [PASS] #1248 preview visibility, srcdoc escaping & compact layout (frame=${frameHeightMatch[1]}px)`);
}

// 11. Issue #1249: LIR pprint default-ON toggle & iterative formatter
{
  assert.ok(htmlSrc.includes("id=\"pg-lir-pprint\""), "playground.html must include #pg-lir-pprint toggle");
  assert.ok(/id="pg-lir-pprint"[^>]*aria-pressed="true"/.test(htmlSrc), "#pg-lir-pprint must default to aria-pressed=\"true\"");
  assert.ok(/id="pg-lir-pprint"[^>]*data-tip-key="lirPprint"/.test(htmlSrc), "#pg-lir-pprint must bind data-tip-key=\"lirPprint\"");

  const ppBlockMatch = pgSrc.match(/const LIR_BLOCK_HEADS = new Set\([\s\S]*?function formatLirPretty\(rawText\)\s*\{[\s\S]*?\n\}/);
  assert.ok(ppBlockMatch, "formatLirPretty block must exist in playground.js");
  const { formatLirPretty } = new Function(`${ppBlockMatch[0]}; return { formatLirPretty };`)();

  const dcLirRaw = fs.readFileSync("site/playground-assets/discount_rules.lir.txt", "utf8");
  const dcPretty = formatLirPretty(dcLirRaw);
  assert.ok(dcPretty.split("\n").length > 20, "single-line discount_rules.lir.txt must expand to many lines");
  assert.ok(dcPretty.includes("(%lir-program\n"), "pretty LIR must start (%lir-program block");
  assert.ok(dcPretty.includes("  (%lir-functions\n"), "pretty LIR must indent (%lir-functions");
  assert.ok(dcPretty.includes("    (%lir-function "), "pretty LIR must indent (%lir-function");
  assert.ok(dcPretty.includes("      (body\n"), "pretty LIR must indent (body");
  assert.ok(dcPretty.includes("        (%label "), "pretty LIR must indent body instructions");

  const vmLirRaw = fs.readFileSync("site/playground-assets/proteus-vm.lir.txt", "utf8");
  const vmPretty = formatLirPretty(vmLirRaw);
  assert.ok(vmPretty.startsWith(";; Representative LIR preview"), "leading comment lines must be preserved");
  assert.ok(vmPretty.includes("\n(%lir-program\n"), "proteus-vm.lir.txt must pretty-print after comments");

  const truncated = dcLirRaw.slice(0, 600);
  const truncPretty = formatLirPretty(truncated);
  assert.ok(truncPretty.includes("(%lir-program\n"), "truncated LIR must format without throwing");

  const mixed = `=== Residual Scheme ===\n(define (f x) x)\n\n=== Lowered LIR ===\n${dcLirRaw}`;
  const mixedPretty = formatLirPretty(mixed);
  assert.ok(mixedPretty.startsWith("=== Residual Scheme ===\n(define (f x) x)\n\n=== Lowered LIR ===\n(%lir-program\n"), "mixed prefix must stay intact while LIR is pretty-printed");

  assert.equal(formatLirPretty("Loading IR preview..."), "Loading IR preview...", "non-LIR text must remain unchanged");
  assert.ok(pgSrc.includes("let lirPprintEnabled = true;"), "lirPprintEnabled must default to true");
  assert.ok(pgSrc.includes("lirPprintEnabled ? formatLirPretty(currentLirRaw) : currentLirRaw"), "raw toggle must return unmodified currentLirRaw");
  console.log(`  [PASS] #1249 LIR pprint default-ON toggle (dc=${dcPretty.split("\n").length} lines, vm=${vmPretty.split("\n").length} lines, truncated & mixed OK)`);

  // 12. Issue #1261: detectUnbundledAotImport, syncCompileAvailability, compile-ready & compiledOk preservation
  const wkSrc = fs.readFileSync("site/playground-worker.js", "utf8");
  const detStart = pgSrc.indexOf("const AOT_BUNDLED_SCHEME_LIBS =");
  const detEnd = pgSrc.indexOf("\nfunction syncCompileAvailability()");
  assert.ok(detStart > 0 && detEnd > detStart, "missing detectUnbundledAotImport block in playground.js");
  const detectUnbundledAotImport = vm.runInNewContext(`${pgSrc.slice(detStart, detEnd)}\ndetectUnbundledAotImport;`);
  assert.equal(detectUnbundledAotImport("(import (scheme json)) (string->json \"{}\")"), "(scheme json)");
  assert.equal(detectUnbundledAotImport("(import (scheme flexvector) (srfi 159)) 1"), "(scheme flexvector)");
  assert.equal(detectUnbundledAotImport("(import (scheme base) (srfi 132)) (list-sort < (quote (2 1)))"), "(srfi 132)");
  assert.equal(detectUnbundledAotImport("(import (only (scheme box) box)) (box 1)"), "(scheme box)");
  assert.equal(detectUnbundledAotImport("(define-library (bad) (export f) (import (srfi 128)) (begin (define f 1))) (import (bad)) f"), "(srfi 128)");
  assert.equal(detectUnbundledAotImport("(define (fib n) n) (fib 10)"), null);
  assert.equal(detectUnbundledAotImport("(let loop ((i 0)) (loop (+ i 1)))"), null);
  assert.equal(detectUnbundledAotImport("(define-library (demo math) (export sq) (import (scheme base)) (begin (define (sq x) (* x x)))) (import (demo math)) (sq 4)"), null);
  assert.equal(detectUnbundledAotImport("; (import (scheme json))\n(import (scheme base) (srfi 1) (srfi 151)) (iota 3)"), null);
  assert.equal(detectUnbundledAotImport("#| (import (srfi 132)) |# (import (scheme base) (srfi 26)) ((cut + <> 1) 2)"), null);
  assert.equal(detectUnbundledAotImport(fs.readFileSync("site/playground-assets/r7rs_aot_sample.scm", "utf8")), null);
  assert.ok(detectUnbundledAotImport(fs.readFileSync("site/playground-assets/r7rs_full_sample.scm", "utf8")) !== null);

  const readyIdx = wkSrc.indexOf("self.postMessage(readyPayload);");
  const entryIdx = wkSrc.indexOf("userInst.exports.scheme_entry()");
  assert.ok(readyIdx > 0 && entryIdx > readyIdx, "worker must emit compile-ready BEFORE executing scheme_entry()");
  assert.ok(wkSrc.includes("compiledOk: true"), "worker must return compiledOk: true on runtime failure");
  assert.ok(pgSrc.includes("msg.type === \"compile-ready\""), "playground.js must handle compile-ready");
  assert.ok(pgSrc.includes("handleCompiledExecTimeout"), "playground.js must separate exec timeout after compile-ready");
  assert.ok(pgSrc.includes("} else if (msg.compiledOk) {"), "renderCompileResponse must preserve artifacts when compiledOk");
  const apdMatch = pgSrc.match(/function applyPresetDefaults\(preset\)\s*\{([\s\S]*?)sourceArea\.readOnly/);
  assert.ok(apdMatch && apdMatch[1].includes("syncCompileAvailability();"), "applyPresetDefaults must sync both compileBtn and miCompile via syncCompileAvailability()");
  assert.ok(pgSrc.includes("compileBtn.setAttribute(\"data-vm-only-lib\""), "compileBtn must track vm-only library tooltip state");
  console.log("  [PASS] #1261 AOT import allowlist scanner, compile-ready 2-phase worker, timeout separation & UI sync SSOT");

  // 13. Issue #1266: structured C99 Shadow Memory safety trap classification & amber UX
  assert.ok(wkSrc.includes("trap: {") && wkSrc.includes("type: trapType") && wkSrc.includes("message: trapMsg"), "worker must emit structured trap metadata");
  const trapStart = pgSrc.indexOf("const C99_SAFETY_TRAP_TYPES =");
  const trapEnd = pgSrc.indexOf("\n/* --- Responses --- */");
  assert.ok(trapStart > 0 && trapEnd > trapStart, "missing C99_SAFETY_TRAP_TYPES / isC99SafetyTrap in playground.js");
  const isC99SafetyTrap = vm.runInNewContext(`${pgSrc.slice(trapStart, trapEnd)}\nisC99SafetyTrap;`);
  for (const tt of ["use-after-free", "heap-out-of-bounds", "out-of-bounds", "double-free", "invalid-jmp-buf"]) {
    assert.equal(isC99SafetyTrap({ ok: false, trap: { type: tt } }), true, `expected trap=true for ${tt}`);
  }
  assert.equal(isC99SafetyTrap({ ok: false, trap: { type: "out-of-fuel" } }), false, "out-of-fuel must remain error");
  assert.equal(isC99SafetyTrap({ ok: false, trap: { type: "unknown-trap" } }), false, "unknown trap must fail-closed to error");
  assert.equal(isC99SafetyTrap({ ok: false }), false, "compile error without trap must remain error");
  assert.equal(isC99SafetyTrap({ ok: true, trap: { type: "use-after-free" } }), false, "ok=true must not trigger trap");
  assert.ok(typeof I18N.ja.safetyTrapStatus === "string" && I18N.ja.safetyTrapStatus.length > 0);
  assert.ok(typeof I18N.en.safetyTrapStatus === "string" && I18N.en.safetyTrapStatus.length > 0);
  const sampleTrap = { type: "use-after-free", message: "Heap use-after-free read", pc: "(main . 11)", steps: "14" };
  assert.ok(I18N.ja.safetyTrapResult(sampleTrap).includes("use-after-free") && I18N.ja.safetyTrapResult(sampleTrap).includes("Shadow Memory"));
  assert.ok(I18N.en.safetyTrapResult(sampleTrap).includes("use-after-free") && I18N.en.safetyTrapResult(sampleTrap).includes("Shadow Memory"));
  const cssTrap = fs.readFileSync("site/styles.css", "utf8");
  assert.ok(cssTrap.includes(".pg-status-text[data-state=\"trap\"]"), "styles.css missing .pg-status-text[data-state=\"trap\"]");
  assert.ok(cssTrap.includes("#pg-result[data-state=\"trap\"]"), "styles.css missing #pg-result[data-state=\"trap\"]");
  assert.ok(cssTrap.includes("[data-theme=\"light\"] #pg-result[data-state=\"trap\"]"), "styles.css missing light-theme trap style");
  console.log("  [PASS] #1266 C99 Shadow Memory safety trap payload, allowlist, JA/EN messages & theme styles");

  // 14. Issue #1409 / #1421: progressive-disclosure pipeline pill & popover (JA/EN) + dynamic CLI --dce-output helper
  assert.ok(!htmlSrc.includes("id=\"pg-guide-codegen\""), "permanent #pg-guide-codegen banner must be removed (#1421)");
  assert.ok(!I18N.ja.tabGuides.codegen && !I18N.en.tabGuides.codegen, "tabGuides.codegen must be removed (#1421)");
  assert.ok(/id="pg-codegen-pipeline-btn"[^>]*aria-expanded="false"[^>]*aria-controls="pg-codegen-pipeline-popover"[^>]*data-tip-key="codegenPipeline"/.test(htmlSrc), "missing ARIA/tooltip attrs on #pg-codegen-pipeline-btn (#1421)");
  assert.ok(/id="pg-codegen-pipeline-popover"[^>]*role="region"[^>]*aria-labelledby="pg-codegen-pipeline-title"[^>]*hidden/.test(htmlSrc), "missing ARIA/hidden attrs on #pg-codegen-pipeline-popover (#1421)");
  assert.ok(typeof I18N.ja.tips.codegenPipeline === "string" && I18N.ja.tips.codegenPipeline.length > 0);
  assert.ok(typeof I18N.en.tips.codegenPipeline === "string" && I18N.en.tips.codegenPipeline.length > 0);
  for (const [langKey, cp] of [["ja", I18N.ja.codegenPipeline], ["en", I18N.en.codegenPipeline]]) {
    const txt = [cp.slimLabel, cp.slimPasses, cp.cliLabel, cp.cliPasses, cp.sizeNote("7.29 MB"), cp.openCliBtn].join(" ");
    for (const kw of ["desugar", "CP0", "LVN", "ANF", "LIR", "Pass 135 DCE", "Annotator", "RTyper", "Braun SSA", "Peephole", "CLI", "--dce-output", "7.29 MB"]) {
      assert.ok(txt.includes(kw), `I18N.${langKey}.codegenPipeline missing "${kw}"`);
    }
  }
  const cssPipe = fs.readFileSync("site/styles.css", "utf8");
  for (const sel of [".pg-codegen-meta-row", ".pg-cgpipe-pill", ".pg-cgpipe-popover", "[data-theme=\"light\"] .pg-cgpipe-popover"]) {
    assert.ok(cssPipe.includes(sel), `styles.css missing ${sel} (#1421)`);
  }
  const cliStart = pgSrc.indexOf("const CLI_TARGET_EXTS =");
  const cliEnd = pgSrc.indexOf("\nfunction updateCliCommands()");
  assert.ok(cliStart > 0 && cliEnd > cliStart, "missing formatCliCommands block in playground.js");
  const { formatCliCommands } = new Function(`${pgSrc.slice(cliStart, cliEnd)}; return { formatCliCommands };`)();
  const baseScheme = { id: "scheme", cliCommands: "make wasm-vm" };
  const cmdX86 = formatCliCommands(baseScheme, "x86-64", true);
  assert.ok(cmdX86.includes("--target=x86-64 --dce-output -o out.s input.scm"), cmdX86);
  const cmdLib = formatCliCommands(baseScheme, "scheme-lib", true);
  assert.ok(cmdLib.includes("--target=scheme-lib --scheme-lib-name \x27(proteus preview)\x27 --dce-output -o out.sld input.scm"), cmdLib);
  const cmdCOff = formatCliCommands(baseScheme, "c", false);
  assert.ok(cmdCOff.includes("--target=c -o out.c input.scm") && !cmdCOff.includes("--dce-output"), cmdCOff);
  const cmdC99 = formatCliCommands({ id: "c99", cliCommands: "" }, "aarch64", true);
  assert.ok(cmdC99.includes("./bin/proteus-cc --target=aarch64 --dce-output -o out.arm64.s input.c"), cmdC99);
  const cmdBad = formatCliCommands(baseScheme, "evil;rm -rf /", true);
  assert.ok(cmdBad.includes("--target=x86-64 --dce-output -o out.s input.scm") && !cmdBad.includes("evil"), cmdBad);
  console.log("  [PASS] #1409/#1421 progressive-disclosure pipeline pill/popover (JA/EN, A11y, light/dark) & dynamic formatCliCommands (CWE-20 fail-closed)");
}
'

echo "=== [4/4] Local 127.0.0.1 HTTP smoke test & 3-stage C99->Scheme->VM E2E (#1324) ==="
node --input-type=module <<'MJS'
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

const manifest = JSON.parse(fs.readFileSync("site/playground-assets/manifest.json", "utf8"));
const c99Preset = manifest.presets.find((p) => p.id === "c99");
assert.ok(c99Preset && c99Preset.defaultSource, "manifest.json missing c99 preset defaultSource");

const ccMod = await WebAssembly.compile(fs.readFileSync("site/playground-assets/proteus-cc.wasm"));
const cgMod = await WebAssembly.compile(fs.readFileSync("site/playground-assets/proteus-codegen-preview.wasm"));
const vmMod = await WebAssembly.compile(fs.readFileSync("site/playground-assets/proteus-vm.wasm"));

async function runWasm(mod, stdin, maxOutputBytes = 512 * 1024) {
  const host = createProteusHost({ stdin, maxOutputBytes });
  const inst = await WebAssembly.instantiate(mod, host.imports);
  host.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  return { rc, out: host.getStdout(), err: host.getStderr() };
}

const rCc = await runWasm(ccMod, `#!mode=lir\n${c99Preset.defaultSource}`, 2 * 1024 * 1024);
assert.equal(rCc.rc, 0, `proteus-cc.wasm failed: ${rCc.out}`);
assert.ok(rCc.out.startsWith("LIR\n"), `unexpected proteus-cc.wasm header: ${rCc.out.slice(0, 40)}`);
const lirText = rCc.out.slice(4);

const expectedStdout = "Hello from Proteus C99 in Wasm32!\nfib(10) = 55\n!\n";
for (const target of ["scheme", "scheme-high"]) {
  for (const dce of [false, true]) {
    const dceHdr = dce ? "#!dce=1\n" : "";
    const rCg = await runWasm(cgMod, `${dceHdr}#!target=${target}\n#!mode=lir\n#!gc=c-tu\n${lirText}`);
    assert.equal(rCg.rc, 0, `codegen preview ${target} dce=${dce} failed: ${rCg.out}`);
    assert.ok(rCg.out.startsWith("OK\n"), `codegen preview ${target} dce=${dce} unexpected header`);
    const parts = rCg.out.slice(3).split("\x1f");
    assert.equal(parts.length, 3, `codegen preview ${target} dce=${dce} expected 3 fields`);
    const genScheme = parts[0];

    const rVm = await runWasm(vmMod, `#!fuel=2000000\n${genScheme}`);
    assert.equal(rVm.rc, 0, `VM exec ${target} dce=${dce} failed: rc=${rVm.rc} out=${rVm.out}`);
    const sep = rVm.out.indexOf("\x1f");
    assert.ok(sep >= 0, `VM exec ${target} dce=${dce} missing U+001F separator`);
    const userOut = rVm.out.slice(0, sep);
    const tailVal = rVm.out.slice(sep + 1);
    assert.equal(userOut, expectedStdout, `VM exec ${target} dce=${dce} stdout mismatch: ${JSON.stringify(userOut)}`);
    assert.equal(tailVal, "55", `VM exec ${target} dce=${dce} exit code mismatch: ${JSON.stringify(tailVal)}`);
  }
}
console.log("  [PASS] #1324 3-stage c99-hello -> proteus-codegen-preview.wasm -> proteus-vm.wasm (scheme/scheme-high x dce=0/1)");
MJS
python3 - <<'PY'
import functools, http.server, threading, urllib.request
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory="site")
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
port = server.server_address[1]
t = threading.Thread(target=server.serve_forever, daemon=True)
t.start()
paths = (
    "/", "/playground.html", "/playground.js", "/playground-worker.js", "/playground-sw.js",
    "/proteus-wasm-host.js", "/styles.css", "/app.js", "/favicon.svg",
    "/playground-assets/manifest.json",
    "/playground-assets/proteus-vm.wasm",
    "/playground-assets/proteus-net-vm.wasm",
    "/playground-assets/proteus-compiler.wasm",
    "/playground-assets/proteus-codegen-preview.wasm",
    "/playground-assets/proteus-cc.wasm",
    "/playground-assets/proteus-cc.wat",
    "/playground-assets/proteus-vm.wat",
    "/playground-assets/proteus-net-vm.wat",
    "/playground-assets/proteus-vm.lir.txt",
    "/playground-assets/rules_eval.wasm",
    "/playground-assets/mini_rules.wasm",
    "/playground-assets/discount_rules.wasm",
    "/playground-assets/discount_rules.h",
    "/playground-assets/r7rs_aot_sample.scm",
    "/playground-assets/r7rs_full_sample.scm",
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
