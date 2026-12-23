#!/usr/bin/env python3
"""Build-time canonical lib/core/ stdlib bundle generator (Issue #1197).

Extracts top-level (define ...) and (define-syntax ...) forms (expanding
(cond-expand ... (else ...)) for x86_64/Wasm32) from the canonical
WASM_STDLIB_SRCS list and emits a single self-hosting Scheme file defining:
  *proteus-stdlib-bundle-blob*  - concatenated comment-stripped forms
  *proteus-stdlib-bundle-index* - "name\\tstart\\tend\\tdep1 dep2 ...\\n"

Strictly enforces CWE-22 output path validation and parenthesis balance.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

SYM_RE = re.compile(r"[^\s()\[\]'`,\";]+")
DEF_RE = re.compile(r"^\(\s*(define|define-syntax)\s+(?:\(\s*([^\s()]+)|([^\s()]+))")


def check_safe_output_path(raw: str) -> Path:
    if not raw or "\x00" in raw or "\\" in raw:
        raise ValueError(f"Unsafe output path (CWE-22): {raw!r}")
    parts = Path(raw).parts
    if ".." in parts:
        raise ValueError(f"Path traversal rejected (CWE-22): {raw!r}")
    return Path(raw)


def parse_top_forms(text: str, source_name: str) -> list[str]:
    forms: list[str] = []
    n = len(text)
    i = 0
    while i < n:
        c = text[i]
        if c in " \t\r\n":
            i += 1
            continue
        if c == ";":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c == "#":
            if i + 1 < n and text[i + 1] == "|":
                # Block comment #| ... |#
                i += 2
                lvl = 1
                while i < n and lvl > 0:
                    if i + 1 < n and text[i] == "#" and text[i + 1] == "|":
                        lvl += 1
                        i += 2
                    elif i + 1 < n and text[i] == "|" and text[i + 1] == "#":
                        lvl -= 1
                        i += 2
                    else:
                        i += 1
                continue
        if c == "(":
            start = i
            depth = 0
            while i < n:
                ch = text[i]
                if ch == ";":
                    while i < n and text[i] != "\n":
                        i += 1
                    continue
                if ch == "#":
                    if i + 1 < n and text[i + 1] == "|":
                        i += 2
                        lvl = 1
                        while i < n and lvl > 0:
                            if i + 1 < n and text[i] == "#" and text[i + 1] == "|":
                                lvl += 1
                                i += 2
                            elif i + 1 < n and text[i] == "|" and text[i + 1] == "#":
                                lvl -= 1
                                i += 2
                            else:
                                i += 1
                        continue
                    if i + 1 < n and text[i + 1] == "\\":
                        i += 2
                        if i < n:
                            i += 1
                        while i < n and text[i].isalnum():
                            i += 1
                        continue
                if ch == '"':
                    i += 1
                    while i < n:
                        if text[i] == "\\":
                            i += 2
                        elif text[i] == '"':
                            i += 1
                            break
                        else:
                            i += 1
                    continue
                if ch == "|":
                    # R7RS escaped symbol |...|
                    i += 1
                    while i < n:
                        if text[i] == "\\":
                            i += 2
                        elif text[i] == "|":
                            i += 1
                            break
                        else:
                            i += 1
                    continue
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                    if depth == 0:
                        forms.append(text[start : i + 1])
                        i += 1
                        break
                i += 1
            if depth != 0:
                raise ValueError(f"Unbalanced parentheses in {source_name} at offset {start}")
        else:
            i += 1
    return forms


def strip_comments_and_indent(form: str) -> str:
    """Strip line comments and redundant leading whitespace while preserving literals."""
    out: list[str] = []
    n = len(form)
    i = 0
    at_line_start = False
    while i < n:
        ch = form[i]
        if ch == ";":
            while i < n and form[i] != "\n":
                i += 1
            continue
        if ch == "#":
            if i + 1 < n and form[i + 1] == "|":
                i += 2
                lvl = 1
                while i < n and lvl > 0:
                    if i + 1 < n and form[i] == "#" and form[i + 1] == "|":
                        lvl += 1
                        i += 2
                    elif i + 1 < n and form[i] == "|" and form[i + 1] == "#":
                        lvl -= 1
                        i += 2
                    else:
                        i += 1
                out.append(" ")
                continue
            if i + 1 < n and form[i + 1] == "\\":
                out.append(form[i : i + 2])
                i += 2
                if i < n:
                    out.append(form[i])
                    i += 1
                while i < n and form[i].isalnum():
                    out.append(form[i])
                    i += 1
                at_line_start = False
                continue
        if ch == '"':
            j = i + 1
            while j < n:
                if form[j] == "\\":
                    j += 2
                elif form[j] == '"':
                    j += 1
                    break
                else:
                    j += 1
            out.append(form[i:j])
            i = j
            at_line_start = False
            continue
        if ch == "|":
            j = i + 1
            while j < n:
                if form[j] == "\\":
                    j += 2
                elif form[j] == "|":
                    j += 1
                    break
                else:
                    j += 1
            out.append(form[i:j])
            i = j
            at_line_start = False
            continue
        if ch == "\n":
            # Collapse blank lines / trailing spaces
            while out and out[-1] in (" ", "\t"):
                out.pop()
            if out and out[-1] != "\n":
                out.append("\n")
            at_line_start = True
            i += 1
            continue
        if at_line_start and ch in (" ", "\t"):
            i += 1
            continue
        out.append(ch)
        at_line_start = False
        i += 1
    return "".join(out).strip()


def _tokenize_sexpr(s: str) -> list[str]:
    """Tokenize stripped Scheme form, discarding strings, chars, comments, |...|."""
    toks: list[str] = []
    n = len(s)
    i = 0
    while i < n:
        c = s[i]
        if c in " \t\r\n":
            i += 1
            continue
        if c == ";":
            while i < n and s[i] != "\n":
                i += 1
            continue
        if c == '"':
            i += 1
            while i < n:
                if s[i] == "\\":
                    i += 2
                elif s[i] == '"':
                    i += 1
                    break
                else:
                    i += 1
            continue
        if c == "|":
            i += 1
            while i < n:
                if s[i] == "\\":
                    i += 2
                elif s[i] == "|":
                    i += 1
                    break
                else:
                    i += 1
            continue
        if c == "#" and i + 1 < n and s[i + 1] == "\\":
            i += 2
            if i < n:
                i += 1
            while i < n and s[i].isalnum():
                i += 1
            continue
        if c == "#":
            # Vector/bytevector literal opener #( or #u8(
            if i + 1 < n and s[i + 1] == "(":
                toks.append("(")
                i += 2
                continue
            if s.startswith("#u8(", i):
                toks.append("(")
                i += 4
                continue
            # #t / #f / #x.. etc.
            j = i + 1
            while j < n and s[j] not in " \t\r\n()[]'`,\";":
                j += 1
            i = j
            continue
        if c in "()":
            toks.append(c)
            i += 1
            continue
        if c == "'":
            toks.append("'")
            i += 1
            continue
        if c == "`":
            toks.append("`")
            i += 1
            continue
        if c == ",":
            if i + 1 < n and s[i + 1] == "@":
                toks.append(",@")
                i += 2
            else:
                toks.append(",")
                i += 1
            continue
        j = i
        while j < n and s[j] not in " \t\r\n()[]'`,\";":
            j += 1
        toks.append(s[i:j])
        i = j
    return toks


def _skip_datum(toks: list[str], i: int) -> int:
    n = len(toks)
    if i >= n:
        return n
    t = toks[i]
    if t in ("'", "`", ",", ",@"):
        return _skip_datum(toks, i + 1)
    if t == "(":
        depth = 1
        i += 1
        while i < n and depth > 0:
            if toks[i] == "(":
                depth += 1
            elif toks[i] == ")":
                depth -= 1
            i += 1
        return i
    return i + 1


def extract_deps(stripped: str, self_name: str) -> list[str]:
    """Extract free symbol references skipping quoted datums (quote / ')."""
    toks = _tokenize_sexpr(stripped)
    seen: set[str] = set()
    deps: list[str] = []
    n = len(toks)

    def record(tok: str) -> None:
        if tok == self_name or tok in seen:
            return
        if tok in ("define", "define-syntax", "lambda", "let", "let*", "letrec",
                   "letrec*", "if", "cond", "case", "and", "or", "begin", "set!",
                   "quote", "quasiquote", "unquote", "unquote-splicing", "else",
                   "=>", "...", "syntax-rules", "case-lambda", "do", "when",
                   "unless", "guard", "raise", "values", "call-with-values",
                   ".", "", "(", ")", "'", "`", ",", ",@"):
            return
        if re.match(r"^[+-]?(?:\d+|\d+\.\d+|\d+/\d+)$", tok):
            return
        seen.add(tok)
        deps.append(tok)

    def walk(i: int, in_qq: int) -> int:
        if i >= n:
            return n
        t = toks[i]
        if t == "'":
            return _skip_datum(toks, i + 1)
        if t == "`":
            return walk(i + 1, in_qq + 1)
        if t in (",", ",@"):
            return walk(i + 1, max(0, in_qq - 1))
        if t == "(":
            if i + 1 < n and toks[i + 1] == "quote" and in_qq == 0:
                return _skip_datum(toks, i)
            if i + 1 < n and toks[i + 1] == "quasiquote":
                i += 2
                while i < n and toks[i] != ")":
                    i = walk(i, in_qq + 1)
                return i + 1 if i < n else n
            if i + 1 < n and toks[i + 1] in ("unquote", "unquote-splicing"):
                i += 2
                while i < n and toks[i] != ")":
                    i = walk(i, max(0, in_qq - 1))
                return i + 1 if i < n else n
            if i + 1 < n and toks[i + 1] == "case" and in_qq == 0:
                # (case key ((datum ...) body ...) ...)
                i += 2
                if i < n and toks[i] != ")":
                    i = walk(i, 0)
                while i < n and toks[i] != ")":
                    if toks[i] == "(":
                        i += 1
                        if i < n and toks[i] != ")" and toks[i] != "else":
                            i = _skip_datum(toks, i)
                        elif i < n and toks[i] == "else":
                            i += 1
                        while i < n and toks[i] != ")":
                            i = walk(i, 0)
                        if i < n:
                            i += 1
                    else:
                        i += 1
                return i + 1 if i < n else n
            i += 1
            while i < n and toks[i] != ")":
                i = walk(i, in_qq)
            return i + 1 if i < n else n
        if in_qq == 0:
            record(t)
        return i + 1

    idx = 0
    while idx < n:
        idx = walk(idx, 0)
    return deps


def extract_cond_expand_else(form: str, source_name: str) -> list[str]:
    # Parse direct child clauses inside (cond-expand clause ...)
    inner = form[len("(cond-expand") : -1]
    clauses = parse_top_forms(inner, source_name)
    for cl in clauses:
        m = re.match(r"^\(\s*else\b([\s\S]*)\)$", cl)
        if m:
            return parse_top_forms(m.group(1), source_name)
    return []


def collect_entries(sources: list[str]) -> tuple[str, str, int]:
    blob_parts: list[str] = []
    index_lines: list[str] = []
    pos = 0
    count = 0

    def add_form(raw_form: str, src_name: str) -> None:
        nonlocal pos, count
        if raw_form.startswith("(cond-expand"):
            for sub in extract_cond_expand_else(raw_form, src_name):
                add_form(sub, src_name)
            return
        m = DEF_RE.match(raw_form)
        if not m:
            return
        name = m.group(2) or m.group(3)
        if not name:
            return
        cleaned = strip_comments_and_indent(raw_form)
        if not cleaned or not cleaned.startswith("(") or not cleaned.endswith(")"):
            raise ValueError(f"Invalid cleaned form for {name} in {src_name}")
        # Ensure UTF-8 / ASCII byte offset consistency with Proteus string indexing
        start = pos
        chunk = cleaned + "\n"
        blob_parts.append(chunk)
        pos += len(chunk)
        end = start + len(cleaned)
        deps = extract_deps(cleaned, name)
        # Filter deps to known canonical names after pass 1
        index_lines.append(f"{name}\t{start}\t{end}\t{' '.join(deps)}")
        count += 1

    for fp_str in sources:
        fp = Path(fp_str)
        if not fp.is_file():
            raise FileNotFoundError(f"Missing stdlib source: {fp_str}")
        text = fp.read_text(encoding="utf-8")
        for f in parse_top_forms(text, fp_str):
            add_form(f, fp_str)

    # Prune index deps to only symbols actually defined in the bundle (keeps index tiny!)
    known_names = {line.split("\t", 1)[0] for line in index_lines}
    pruned_index: list[str] = []
    for line in index_lines:
        nm, s, e, deps_s = line.split("\t", 3)
        kept = [d for d in deps_s.split(" ") if d and d in known_names]
        pruned_index.append(f"{nm}\t{s}\t{e}\t{' '.join(kept)}\n")

    return "".join(blob_parts), "".join(pruned_index), count


def scheme_string_literal(s: str) -> str:
    # Escape backslashes, double quotes, and control characters safely for Proteus reader
    out: list[str] = ['"']
    for ch in s:
        code = ord(ch)
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\r":
            out.append("\\r")
        elif code < 32:
            out.append(f"\\x{code:x};")
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def chunked_vector_literal(s: str, chunk_size: int = 4096) -> str:
    """Emit a (vector ...) of bounded-length string literals (<= 4 KiB per .ascii line)."""
    if not s:
        return "(vector)"
    parts = [scheme_string_literal(s[i : i + chunk_size]) for i in range(0, len(s), chunk_size)]
    return "(vector\n  " + "\n  ".join(parts) + ")"


def collect_macro_forms(sources: list[str]) -> tuple[str, int]:
    """Extract only (define-syntax ...) forms (expanding cond-expand else)."""
    parts: list[str] = []
    seen_names: set[str] = set()
    count = 0

    def add_form(raw_form: str, src_name: str) -> None:
        nonlocal count
        if raw_form.startswith("(cond-expand"):
            for sub in extract_cond_expand_else(raw_form, src_name):
                add_form(sub, src_name)
            return
        m = DEF_RE.match(raw_form)
        if not m or m.group(1) != "define-syntax":
            return
        name = m.group(2) or m.group(3)
        if not name or name in seen_names:
            return
        cleaned = strip_comments_and_indent(raw_form)
        if not cleaned or not cleaned.startswith("(") or not cleaned.endswith(")"):
            raise ValueError(f"Invalid cleaned macro form for {name} in {src_name}")
        seen_names.add(name)
        parts.append(cleaned + "\n")
        count += 1

    for fp_str in sources:
        fp = Path(fp_str)
        if not fp.is_file():
            raise FileNotFoundError(f"Missing stdlib source: {fp_str}")
        text = fp.read_text(encoding="utf-8")
        for f in parse_top_forms(text, fp_str):
            add_form(f, fp_str)
    return "".join(parts), count


def main() -> int:
    import base64
    ap = argparse.ArgumentParser(description="Generate canonical lib/core stdlib bundle for Tree-Shaker")
    ap.add_argument("-o", "--output", required=True, help="Output .scm path")
    ap.add_argument("--macros-only", action="store_true", help="Emit define-syntax macro prelude only")
    ap.add_argument("--macros-raw", action="store_true", help="Emit raw Scheme file of define-syntax forms")
    ap.add_argument("--embed-binary", default="", help="Embed a binary file as base64 chunked vector")
    ap.add_argument("--symbol", default="*proteus-embedded-bin-b64*", help="Target Scheme symbol for --embed-binary")
    ap.add_argument("sources", nargs="*", help="Canonical lib/core/*.scm source files")
    args = ap.parse_args()

    out_path = check_safe_output_path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    header = (
        ";;; Auto-generated by scripts/gen_stdlib_bundle.py (Issue #1197 / #1198)\n"
        ";;; DO NOT EDIT DIRECTLY — canonical source is lib/core/*.scm\n"
    )
    if args.embed_binary:
        in_path = check_safe_output_path(args.embed_binary)
        if not in_path.is_file():
            raise FileNotFoundError(f"Missing binary input: {in_path}")
        b64 = base64.b64encode(in_path.read_bytes()).decode("ascii")
        body = f"{header}(define {args.symbol} {chunked_vector_literal(b64)})\n"
        out_path.write_text(body, encoding="utf-8")
        print(f"Embedded {in_path} -> {out_path} ({len(b64)} b64 chars)")
        return 0

    if not args.sources:
        ap.error("at least one source file is required")

    if args.macros_raw:
        macros_src, count = collect_macro_forms(args.sources)
        out_path.write_text(header + macros_src, encoding="utf-8")
        print(f"Generated raw macros {out_path} ({count} macros, {len(macros_src)} B)")
        return 0

    if args.macros_only:
        macros_src, count = collect_macro_forms(args.sources)
        body = f"{header}(define *proteus-stdlib-macros-src* {chunked_vector_literal(macros_src)})\n"
        out_path.write_text(body, encoding="utf-8")
        print(f"Generated macros bundle {out_path} ({count} macros, {len(macros_src)} B)")
        return 0

    blob, index, count = collect_entries(args.sources)
    body = (
        f"{header}"
        f"(define *proteus-stdlib-bundle-blob* {chunked_vector_literal(blob)})\n"
        f"(define *proteus-stdlib-bundle-index* {chunked_vector_literal(index)})\n"
    )
    out_path.write_text(body, encoding="utf-8")
    print(f"Generated {out_path} ({count} defs, blob={len(blob)} B, index={len(index)} B)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
