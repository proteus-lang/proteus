#!/usr/bin/env python3
"""Static security and asset integrity verifier for the Proteus GitHub Pages site."""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlparse


REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SITE_DIR = (REPO_ROOT / "site").resolve()

REQUIRED_FILES = (
    ".nojekyll",
    "index.html",
    "playground.html",
    "404.html",
    "styles.css",
    "app.js",
    "playground.js",
    "playground-worker.js",
    "playground-sw.js",
    "proteus-wasm-host.js",
    "favicon.svg",
)

REQUIRED_CSP_DIRECTIVES = {
    "default-src": ("'self'",),
    "script-src": ("'self'",),
    "style-src": ("'self'",),
    "object-src": ("'none'",),
    "base-uri": ("'self'",),
    "form-action": ("'none'",),
}

PLAYGROUND_REQUIRED_CSP_DIRECTIVES = {
    "worker-src": ("'self'",),
    "frame-src": ("'self'",),
}

FORBIDDEN_CSP_TOKENS = (
    "unsafe-inline",
    "unsafe-eval",
)

FORBIDDEN_JS_PATTERNS = (
    ("innerHTML", re.compile(r"\.innerHTML\b")),
    ("outerHTML", re.compile(r"\.outerHTML\b")),
    ("insertAdjacentHTML", re.compile(r"\.insertAdjacentHTML\b")),
    ("document.write", re.compile(r"\bdocument\.write(?:ln)?\s*\(")),
    ("eval(", re.compile(r"\beval\s*\(")),
    ("new Function", re.compile(r"\bnew\s+Function\b")),
    ("alert(", re.compile(r"\balert\s*\(")),
    ("confirm(", re.compile(r"\bconfirm\s*\(")),
    ("prompt(", re.compile(r"\bprompt\s*\(")),
    ("console.log(", re.compile(r"\bconsole\.log\s*\(")),
    ("localStorage", re.compile(r"\blocalStorage\b")),
)


def parse_csp(csp: str) -> dict[str, list[str]]:
    directives: dict[str, list[str]] = {}
    for raw_part in csp.split(";"):
        part = raw_part.strip()
        if not part:
            continue
        tokens = part.split()
        name = tokens[0].lower()
        values = [tok.lower() for tok in tokens[1:]]
        directives[name] = values
    return directives


class PagesHTMLValidator(HTMLParser):
    """HTML parser validating CSP, inline code absence, attributes, and link safety."""

    def __init__(self, file_path: Path, site_root: Path) -> None:
        super().__init__(convert_charrefs=True)
        self.file_path = file_path
        self.site_root = site_root
        self.errors: list[str] = []
        self.csp_values: list[str] = []
        self._in_script = False
        self._script_has_src = False
        self._in_style = False
        self.has_todo_security = False

    def handle_comment(self, data: str) -> None:
        if "TODO(security)" in data:
            self.has_todo_security = True

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        attr_map = {k.lower(): (v or "") for k, v in attrs}

        for attr_name, attr_val in attrs:
            lower_name = attr_name.lower()
            if lower_name.startswith("on"):
                self.errors.append(
                    f"{self.file_path.name}: forbidden inline event handler '{attr_name}' on <{tag}>"
                )
            if lower_name == "style":
                self.errors.append(
                    f"{self.file_path.name}: forbidden inline style attribute on <{tag}>"
                )
            if attr_val and lower_name in ("href", "src", "action"):
                self._validate_url_attr(tag, lower_name, attr_val)

        if tag.lower() == "script":
            self._in_script = True
            self._script_has_src = "src" in attr_map
            if not self._script_has_src:
                self.errors.append(
                    f"{self.file_path.name}: <script> without external src is forbidden"
                )
        elif tag.lower() == "style":
            self._in_style = True
            self.errors.append(f"{self.file_path.name}: inline <style> block is forbidden")
        elif tag.lower() == "iframe":
            if "sandbox" not in attr_map:
                self.errors.append(
                    f"{self.file_path.name}: <iframe> must specify strict empty sandbox=\"\" (Issue #1239)"
                )
            elif attr_map["sandbox"].strip() != "":
                self.errors.append(
                    f"{self.file_path.name}: <iframe> sandbox must be empty (forbidden token(s): '{attr_map['sandbox'].strip()}')"
                )
        elif tag.lower() == "meta":
            if attr_map.get("http-equiv", "").strip().lower() == "content-security-policy":
                content = attr_map.get("content", "").strip()
                if content:
                    self.csp_values.append(content)
        elif tag.lower() == "a":
            if attr_map.get("target", "").strip() == "_blank":
                rel_tokens = set(attr_map.get("rel", "").lower().split())
                if not {"noopener", "noreferrer"}.issubset(rel_tokens):
                    self.errors.append(
                        f"{self.file_path.name}: external _blank link missing rel='noopener noreferrer': "
                        f"{attr_map.get('href', '')}"
                    )

    def handle_endtag(self, tag: str) -> None:
        if tag.lower() == "script":
            self._in_script = False
            self._script_has_src = False
        elif tag.lower() == "style":
            self._in_style = False

    def handle_data(self, data: str) -> None:
        if self._in_script and data.strip():
            self.errors.append(
                f"{self.file_path.name}: inline <script> body is forbidden"
            )

    def _validate_url_attr(self, tag: str, attr_name: str, raw_url: str) -> None:
        url = raw_url.strip()
        lower = url.lower()
        if lower.startswith(("javascript:", "vbscript:")):
            self.errors.append(
                f"{self.file_path.name}: forbidden script URL in <{tag} {attr_name}>: {url}"
            )
            return
        if lower.startswith("http://"):
            self.errors.append(
                f"{self.file_path.name}: insecure http:// URL in <{tag} {attr_name}>: {url}"
            )
            return
        if lower.startswith("https://"):
            return
        if url.startswith("#"):
            return
        if url.startswith("/"):
            self.errors.append(
                f"{self.file_path.name}: root-relative URL '{url}' breaks subpath GitHub Pages; use './'"
            )
            return

        parsed = urlparse(url)
        rel_path = parsed.path
        if rel_path in ("", "./"):
            target = (self.file_path.parent / "index.html").resolve()
        else:
            target = (self.file_path.parent / rel_path).resolve()

        if not target.is_relative_to(self.site_root):
            self.errors.append(
                f"{self.file_path.name}: CWE-22 path traversal outside site/: {url}"
            )
            return
        if not target.exists():
            self.errors.append(
                f"{self.file_path.name}: broken local asset target '{url}'"
            )


def verify_required_files(site_root: Path) -> list[str]:
    errors: list[str] = []
    if not site_root.is_dir():
        return [f"site directory does not exist: {site_root}"]

    for path in site_root.rglob("*"):
        if path.is_symlink():
            resolved = path.resolve()
            if not resolved.is_relative_to(site_root):
                errors.append(f"CWE-22 symlink escape detected: {path} -> {resolved}")

    for rel in REQUIRED_FILES:
        candidate = (site_root / rel).resolve()
        if not candidate.is_relative_to(site_root):
            errors.append(f"CWE-22 path boundary violation: {rel}")
        elif not candidate.is_file():
            errors.append(f"missing required site file: site/{rel}")
    return errors


def verify_html_files(site_root: Path) -> list[str]:
    errors: list[str] = []
    html_files = sorted(site_root.glob("*.html"))
    if not html_files:
        return ["no HTML files found in site/"]

    for html_file in html_files:
        text = html_file.read_text(encoding="utf-8")
        validator = PagesHTMLValidator(html_file, site_root)
        validator.feed(text)
        validator.close()
        errors.extend(validator.errors)

        if not validator.csp_values:
            errors.append(f"{html_file.name}: missing Content-Security-Policy <meta> tag")
        else:
            directives = parse_csp(validator.csp_values[0])
            required = dict(REQUIRED_CSP_DIRECTIVES)
            if html_file.name == "playground.html":
                required.update(PLAYGROUND_REQUIRED_CSP_DIRECTIVES)

            for d_name, req_tokens in required.items():
                if d_name not in directives:
                    errors.append(
                        f"{html_file.name}: CSP missing required directive '{d_name}'"
                    )
                    continue
                present = directives[d_name]
                for tok in req_tokens:
                    if tok.lower() not in present:
                        errors.append(
                            f"{html_file.name}: CSP directive '{d_name}' missing token '{tok}'"
                        )

            for d_name, tokens in directives.items():
                for tok in tokens:
                    normalized = tok.strip("'\"").lower()
                    if normalized in FORBIDDEN_CSP_TOKENS:
                        errors.append(
                            f"{html_file.name}: CSP directive '{d_name}' must not allow '{normalized}'"
                        )

        if not validator.has_todo_security:
            errors.append(
                f"{html_file.name}: missing TODO(security) HTTP header limitation comment"
            )
    return errors


def verify_css(site_root: Path) -> list[str]:
    errors: list[str] = []
    css_file = (site_root / "styles.css").resolve()
    if not css_file.is_file():
        return []
    css_text = css_file.read_text(encoding="utf-8")
    if re.search(r"@import\b", css_text, re.IGNORECASE):
        errors.append("styles.css: external @import is forbidden")
    if re.search(r"https?://", css_text, re.IGNORECASE):
        errors.append("styles.css: external HTTP/HTTPS URLs are forbidden")
    return errors


def verify_js(site_root: Path) -> list[str]:
    errors: list[str] = []
    js_files = sorted(site_root.glob("*.js"))
    for js_file in js_files:
        resolved = js_file.resolve()
        if not resolved.is_relative_to(site_root):
            errors.append(f"CWE-22 JS path escape: {js_file.name}")
            continue
        js_text = resolved.read_text(encoding="utf-8")
        for label, pattern in FORBIDDEN_JS_PATTERNS:
            if pattern.search(js_text):
                errors.append(f"{js_file.name}: forbidden sink or unsafe API '{label}'")
    return errors


def verify_playground_assets(site_root: Path) -> list[str]:
    errors: list[str] = []
    assets_dir = (site_root / "playground-assets").resolve()
    manifest_path = (assets_dir / "manifest.json").resolve()
    if not assets_dir.is_dir() or not manifest_path.is_file():
        return ["missing playground-assets/manifest.json"]
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        return [f"playground-assets/manifest.json: invalid JSON ({exc})"]

    for top_key in ("compiler", "codegenPreview"):
        entry = manifest.get(top_key)
        if entry is None:
            continue
        if not isinstance(entry, dict):
            errors.append(f"playground-assets/manifest.json: {top_key} entry must be an object")
        else:
            crel = entry.get("wasm")
            if not isinstance(crel, str) or not crel or crel.startswith("/"):
                errors.append(f"manifest {top_key}: invalid relative path for 'wasm': {crel!r}")
            else:
                ctarget = (site_root / crel).resolve()
                if not ctarget.is_relative_to(assets_dir):
                    errors.append(f"manifest {top_key}: CWE-22 path outside playground-assets/: {crel}")
                elif not ctarget.is_file() or ctarget.stat().st_size == 0:
                    errors.append(f"manifest {top_key}: missing or empty asset '{crel}'")

    presets = manifest.get("presets")
    if not isinstance(presets, list) or not presets:
        return ["playground-assets/manifest.json: presets must be a non-empty list"]

    asset_keys = ("wasm", "wat", "lir", "residual", "grammar", "header", "runnerWasm", "runnerWat")
    for preset in presets:
        if not isinstance(preset, dict):
            errors.append("playground-assets/manifest.json: preset entry must be an object")
            continue
        pid = preset.get("id", "<unknown>")
        for key in asset_keys:
            rel = preset.get(key)
            if rel is None:
                continue
            if not isinstance(rel, str) or not rel or rel.startswith("/"):
                errors.append(f"manifest preset '{pid}': invalid relative path for '{key}': {rel!r}")
                continue
            target = (site_root / rel).resolve()
            if not target.is_relative_to(assets_dir):
                errors.append(f"manifest preset '{pid}': CWE-22 path outside playground-assets/: {rel}")
                continue
            if not target.is_file() or target.stat().st_size == 0:
                errors.append(f"manifest preset '{pid}': missing or empty asset '{rel}'")

    r7rs_samples = manifest.get("r7rsSamples")
    if not isinstance(r7rs_samples, dict):
        errors.append("playground-assets/manifest.json: missing 'r7rsSamples' object (Issue #1267)")
    else:
        for skey in ("aot", "full"):
            entry = r7rs_samples.get(skey)
            if not isinstance(entry, dict):
                errors.append(f"manifest r7rsSamples.{skey}: must be an object")
                continue
            rel = entry.get("path")
            if (
                not isinstance(rel, str)
                or not rel.startswith("playground-assets/")
                or ".." in rel
                or not rel.endswith(".scm")
            ):
                errors.append(f"manifest r7rsSamples.{skey}: invalid relative path {rel!r} (CWE-22)")
                continue
            target = (site_root / rel).resolve()
            if not target.is_relative_to(assets_dir):
                errors.append(f"manifest r7rsSamples.{skey}: CWE-22 path outside playground-assets/: {rel}")
                continue
            if not target.is_file() or target.stat().st_size == 0:
                errors.append(f"manifest r7rsSamples.{skey}: missing or empty asset '{rel}'")
                continue
            raw_bytes = target.read_bytes()
            if entry.get("bytes") != len(raw_bytes):
                errors.append(
                    f"manifest r7rsSamples.{skey}: byte size mismatch ({entry.get('bytes')} != {len(raw_bytes)})"
                )
            actual_sha = hashlib.sha256(raw_bytes).hexdigest()
            if entry.get("sha256") != actual_sha:
                errors.append(
                    f"manifest r7rsSamples.{skey}: SHA-256 mismatch ({entry.get('sha256')} != {actual_sha})"
                )
            text = raw_bytes.decode("utf-8", errors="replace")
            if "3-Clause BSD License" not in text or "Copyright (c) 2009-2021 Alex Shinn" not in text:
                errors.append(f"manifest r7rsSamples.{skey}: missing 3-Clause BSD license header")

        ssot_path = REPO_ROOT / "tests" / "r7rs" / "r7rs_tests.scm"
        if site_root == DEFAULT_SITE_DIR and ssot_path.is_file():
            sys.path.insert(0, str(REPO_ROOT / "scripts"))
            try:
                import gen_playground_r7rs_samples as gen_r7rs
                expected_texts, _ = gen_r7rs.build_sample_texts(ssot_path)
                for fname, exp_text in expected_texts.items():
                    fpath = assets_dir / fname
                    if not fpath.is_file() or fpath.read_text(encoding="utf-8") != exp_text:
                        errors.append(
                            f"playground-assets/{fname}: out-of-sync with SSOT tests/r7rs/r7rs_tests.scm "
                            "(run scripts/gen_playground_r7rs_samples.py --write)"
                        )
            finally:
                if str(REPO_ROOT / "scripts") in sys.path:
                    sys.path.remove(str(REPO_ROOT / "scripts"))
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify Proteus GitHub Pages static site security.")
    parser.add_argument(
        "--site-dir",
        type=Path,
        default=DEFAULT_SITE_DIR,
        help="Path to the static site directory (default: site/)",
    )
    args = parser.parse_args(argv)
    site_root = args.site_dir.resolve()

    errors: list[str] = []
    errors.extend(verify_required_files(site_root))
    errors.extend(verify_html_files(site_root))
    errors.extend(verify_css(site_root))
    errors.extend(verify_js(site_root))
    errors.extend(verify_playground_assets(site_root))

    if errors:
        print("Pages static verification FAILED:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    js_count = len(list(site_root.glob("*.js")))
    html_count = len(list(site_root.glob("*.html")))
    print(
        f"Pages static verification PASSED ({html_count} HTML files, {js_count} JS files, "
        f"{len(REQUIRED_FILES)} required assets, playground manifest verified)."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
