#!/usr/bin/env bash
set -euo pipefail

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
TMPDIR_GUIDE="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_GUIDE"' EXIT

if [ ! -x "$PROTEUS" ]; then
  echo "FAIL: $PROTEUS not found or not executable" >&2
  exit 1
fi

pass=0
fail=0

assert_ok() {
  local desc="$1"
  shift
  if "$@"; then
    pass=$((pass + 1))
  else
    echo "FAIL: $desc" >&2
    fail=$((fail + 1))
  fi
}

assert_exit() {
  local expected="$1"
  local desc="$2"
  shift 2
  local rc=0
  "$@" >"$TMPDIR_GUIDE/out" 2>"$TMPDIR_GUIDE/err" || rc=$?
  if [ "$rc" -eq "$expected" ]; then
    pass=$((pass + 1))
  else
    echo "FAIL: $desc (expected exit $expected, got $rc)" >&2
    echo "  stdout: $(head -n 3 "$TMPDIR_GUIDE/out")" >&2
    echo "  stderr: $(head -n 3 "$TMPDIR_GUIDE/err")" >&2
    fail=$((fail + 1))
  fi
}

# 1. Default Markdown output
"$PROTEUS" guide >"$TMPDIR_GUIDE/guide_default.md"
default_bytes=$(wc -c < "$TMPDIR_GUIDE/guide_default.md")
echo "INFO: proteus guide (default md) size = ${default_bytes} bytes"
assert_ok "default md size < 5500 bytes" test "$default_bytes" -lt 5500
assert_ok "default md size > 1000 bytes" test "$default_bytes" -gt 1000
for heading in \
  "## Dialect & Extensions" \
  "## Self-Hosting Constraints" \
  "## Built-in Libraries (168 .sld SSOT)" \
  "## Commands & Quality Gates" \
  "## Diagnostics (Protocol v1.0) & Exit Codes"; do
  assert_ok "default md contains heading: $heading" grep -Fq "$heading" "$TMPDIR_GUIDE/guide_default.md"
done
assert_ok "default md uses v1.0 not v1.1" bash -c "! grep -q 'v1\.1' '$TMPDIR_GUIDE/guide_default.md'"

# 2. S-expression output (both --format=sexpr and --format sexpr)
for form in "eq" "sp"; do
  out="$TMPDIR_GUIDE/guide_${form}.sexpr"
  if [ "$form" = "eq" ]; then
    "$PROTEUS" guide --format=sexpr >"$out"
  else
    "$PROTEUS" guide --format sexpr >"$out"
  fi
  assert_ok "sexpr ($form) parses as single valid proteus-guide v1.0 form" \
    "$PROTEUS" -e "(let* ((p (open-input-file \"$out\")) (g (read p)) (eof (read p))) (close-input-port p) (if (and (pair? g) (eq? (car g) 'proteus-guide) (equal? (cadr g) '(schema-version \"1.0\")) (equal? (caddr g) '(topic all)) (pair? (cadddr g)) (eq? (car (cadddr g)) 'sections) (= (length (cdr (cadddr g))) 5) (eof-object? eof)) (exit 0) (exit 1)))"
done

# 3. All 6 topics in md and sexpr, with both --topic=<t> and --topic <t>
for topic in all dialect selfhost libs commands diagnostics; do
  expected_sections=1
  if [ "$topic" = "all" ]; then
    expected_sections=5
  fi

  "$PROTEUS" guide --topic="$topic" >"$TMPDIR_GUIDE/t_${topic}_eq.md"
  "$PROTEUS" guide --topic "$topic" >"$TMPDIR_GUIDE/t_${topic}_sp.md"
  assert_ok "md --topic=$topic equals --topic $topic" cmp -s "$TMPDIR_GUIDE/t_${topic}_eq.md" "$TMPDIR_GUIDE/t_${topic}_sp.md"

  "$PROTEUS" guide --format=sexpr --topic="$topic" >"$TMPDIR_GUIDE/t_${topic}_eq.sexpr"
  "$PROTEUS" guide --format sexpr --topic "$topic" >"$TMPDIR_GUIDE/t_${topic}_sp.sexpr"
  assert_ok "sexpr --topic=$topic equals --topic $topic" cmp -s "$TMPDIR_GUIDE/t_${topic}_eq.sexpr" "$TMPDIR_GUIDE/t_${topic}_sp.sexpr"

  assert_ok "sexpr topic=$topic valid with $expected_sections section(s)" \
    "$PROTEUS" -e "(let* ((p (open-input-file \"$TMPDIR_GUIDE/t_${topic}_eq.sexpr\")) (g (read p)) (eof (read p))) (close-input-port p) (if (and (pair? g) (eq? (car g) 'proteus-guide) (equal? (cadr g) '(schema-version \"1.0\")) (equal? (caddr g) '(topic $topic)) (= (length (cdr (cadddr g))) $expected_sections) (eof-object? eof)) (exit 0) (exit 1)))"
done

# 4. --help / -h exit 0
assert_exit 0 "guide --help exits 0" "$PROTEUS" guide --help
assert_ok "guide --help shows Usage" grep -Fq "Usage: proteus guide" "$TMPDIR_GUIDE/out"
assert_exit 0 "guide -h exits 0" "$PROTEUS" guide -h

# 5. Invalid flags rejected with exit 1 (CWE-20)
assert_exit 1 "reject --format=json" "$PROTEUS" guide --format=json
assert_ok "stderr mentions invalid --format" grep -Fq "invalid --format" "$TMPDIR_GUIDE/err"
assert_exit 1 "reject --topic=unknown" "$PROTEUS" guide --topic=unknown
assert_ok "stderr mentions invalid --topic" grep -Fq "invalid --topic" "$TMPDIR_GUIDE/err"
assert_exit 1 "reject --unknown-flag" "$PROTEUS" guide --unknown-flag
assert_ok "stderr mentions unknown option" grep -Fq "unknown option" "$TMPDIR_GUIDE/err"
assert_exit 1 "reject missing --format value" "$PROTEUS" guide --format
assert_exit 1 "reject missing --topic value" "$PROTEUS" guide --topic

# 6. Unified --help lists guide
"$PROTEUS" --help >"$TMPDIR_GUIDE/unified_help.txt"
assert_ok "unified --help lists guide subcommand" grep -Eq "^  guide " "$TMPDIR_GUIDE/unified_help.txt"

echo "SUMMARY: test_proteus_guide passed=$pass failed=$fail"
if [ "$fail" -ne 0 ]; then
  exit 1
fi
