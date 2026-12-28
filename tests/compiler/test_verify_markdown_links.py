#!/usr/bin/env python3
"""Unit tests for scripts/verify_markdown_links.py (Issue #1313)."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "verify_markdown_links.py"


def run_audit(root: Path, extra_args: list[str] | None = None) -> subprocess.CompletedProcess[str]:
    cmd = [sys.executable, str(SCRIPT), "--root", str(root)]
    if extra_args:
        cmd.extend(extra_args)
    return subprocess.run(cmd, capture_output=True, text=True, check=False)


class VerifyMarkdownLinksTest(unittest.TestCase):
    def _write(self, root: Path, rel: str, content: str) -> Path:
        p = root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(content, encoding="utf-8")
        return p

    def test_valid_links_anchors_and_external_urls(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            self._write(root, "docs/other.md", "# Other\n")
            self._write(
                root,
                "docs/index.md",
                "[ok](other.md)\n"
                "[anchor](other.md#other)\n"
                "[local](#top)\n"
                "[web](https://example.com/a)\n"
                "[mail](mailto:test@example.com)\n",
            )
            res = run_audit(root, ["--check"])
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[PASS]", res.stdout)

    def test_broken_relative_link_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            self._write(root, "docs/bad.md", "[missing](nope.md)\n")
            res = run_audit(root, ["--check"])
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("MD-LINK-001", res.stderr)

    def test_absolute_paths_rejected_outside_code(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            self._write(root, "docs/abs1.md", "[a](file:///workspace/x.md)\n")
            self._write(root, "docs/abs2.md", "See /root/foo.md\n")
            res = run_audit(root, ["--check"])
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("MD-ABS-001", res.stderr)
            self.assertIn("abs1.md", res.stderr)
            self.assertIn("abs2.md", res.stderr)

    def test_code_fences_and_inline_spans_ignored(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            self._write(
                root,
                "docs/code.md",
                "Inline `[fake](missing.md)` and `/workspace/foo`.\n"
                "```markdown\n"
                "[fake](also_missing.md)\n"
                "file:///root/ignored.md\n"
                "```\n"
                "~~~\n"
                "[tilde](nope.md)\n"
                "~~~\n",
            )
            res = run_audit(root, ["--check"])
            self.assertEqual(res.returncode, 0, res.stderr)

    def test_ignore_marker_honored(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            self._write(
                root,
                ".agents/template.md",
                "- [placeholder](../path/to/file) <!-- link-audit-ignore -->\n",
            )
            res = run_audit(root, ["--check"])
            self.assertEqual(res.returncode, 0, res.stderr)

    def test_cwe22_escape_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            self._write(root, "docs/escape.md", "[esc](../../../../etc/passwd)\n")
            res = run_audit(root, ["--check"])
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("MD-CWE-22", res.stderr)

    def test_closed_skipped_by_default_and_checked_with_paths(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            self._write(root, "docs/issues/closed/0001-0499/old.md", "[old](missing.md)\n")
            res_default = run_audit(root, ["--check"])
            self.assertEqual(res_default.returncode, 0, res_default.stderr)
            res_paths = run_audit(root, ["--paths", "docs/issues/closed/0001-0499/old.md"])
            self.assertNotEqual(res_paths.returncode, 0)
            self.assertIn("MD-LINK-001", res_paths.stderr)


if __name__ == "__main__":
    unittest.main()
