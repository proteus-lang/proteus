#!/usr/bin/env bash
set -euo pipefail

# E2E Verification Suite for Issue #1439:
# Pass 015 pre-expansion (--expand-dsl) producing deterministic,
# zero-define-macro pure R7RS output runnable on bin/proteus --mode=cng --cng-whole-module --ucng-cache.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

if [ ! -x ./bin/proteus-boot ] || [ ! -x ./bin/proteus ]; then
  echo "[SKIP] ./bin/proteus-boot or ./bin/proteus not present"
  exit 0
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_expand_dsl_1439.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

echo "=== [test_expand_dsl_cng] 1/3: Determinism & zero define-macro on build/compiler_passes.scm ==="
if [ ! -f build/compiler_passes.scm ]; then
  make --no-print-directory build/compiler_passes.scm
fi
./bin/proteus-boot --expand-dsl build/compiler_passes.scm -o "$TMP_DIR/passes_1.scm"
./bin/proteus-boot --expand-dsl build/compiler_passes.scm -o "$TMP_DIR/passes_2.scm"
if ! cmp -s "$TMP_DIR/passes_1.scm" "$TMP_DIR/passes_2.scm"; then
  echo "FAIL: --expand-dsl output is not byte-for-byte deterministic" >&2
  exit 1
fi
python3 - "$TMP_DIR/passes_1.scm" <<'PY'
import re, sys
with open(sys.argv[1], "r", encoding="utf-8", errors="replace") as f:
    text = f.read()
patterns = [
    r'\(define-macro\b',
    r'^\(define-language\b',
    r'^\(define-pass\b',
    r'^\(define-picopass\b',
    r'^\(define-femtopass\b',
    r'^\(define-attopass\b',
    r'^\(define-pipeline\b',
    r'^\(define-value-repr\b',
    r'^\(define-mem-check\b',
]
bad = 0
for pat in patterns:
    hits = len(re.findall(pat, text, flags=re.M))
    if hits != 0:
        print(f"FAIL: pattern {pat} matched {hits} time(s)", file=sys.stderr)
        bad = 1
if bad:
    sys.exit(1)
print(f"  [PASS] 0 define-macro / 0 unexpanded Nanopass DSL forms ({len(text)} bytes, deterministic)")
PY

echo "=== [test_expand_dsl_cng] 2/3: CWE-22 Fail-Closed output path rejection ==="
if ./bin/proteus-boot --expand-dsl build/compiler_passes.scm -o "../outside_1439.scm" >/dev/null 2>&1; then
  echo "FAIL: --expand-dsl accepted path traversal output ../outside_1439.scm" >&2
  exit 1
fi
echo "  [PASS] Rejected ../outside_1439.scm (CWE-22)"

echo "=== [test_expand_dsl_cng] 3/3: Expand DSL fixture & execute on CNG + .ucng (cold + warm) ==="
cat > "$TMP_DIR/dsl_fixture.scm" <<'EOF'
(define-macro (host-only-ignored x) x)

(define (make-mem-check-from-clauses name clauses)
  (cons name clauses))
(define (register-mem-check! spec)
  spec)

(define-mem-check mem-check:demo-bounds
  (:cwe "CWE-121")
  (:trap out-of-bounds))

(define (check-demo-mem x)
  (car mem-check:demo-bounds))

(define (picopass-fold-zero x)
  (cond
    ((and (pair? x) (eq? (car x) '+) (pair? (cdr x)) (eqv? (cadr x) 0))
     (caddr x))
    (else x)))

(display (if (eq? (check-demo-mem 'ok) 'mem-check:demo-bounds)
             "mem-check:demo-bounds"
             "mismatch"))
(display " ")
(display (picopass-fold-zero '(+ 0 42)))
(newline)
EOF

./bin/proteus-boot --expand-dsl "$TMP_DIR/dsl_fixture.scm" -o "$TMP_DIR/dsl_fixture_exp.scm"
if grep -qE '\(define-macro\b|\(define-mem-check\b' "$TMP_DIR/dsl_fixture_exp.scm"; then
  echo "FAIL: fixture still contains define-macro or define-mem-check after --expand-dsl" >&2
  cat "$TMP_DIR/dsl_fixture_exp.scm" >&2
  exit 1
fi

mkdir -p "$TMP_DIR/ucng"
python3 - "$TMP_DIR/ucng" "$TMP_DIR/dsl_fixture_exp.scm" <<'PY'
import glob, os, subprocess, sys, time
ucng_dir, script = sys.argv[1], sys.argv[2]
cmd = ["./bin/proteus", "--mode=cng", "--cng-whole-module", "--ucng-cache", ucng_dir, script]
for label in ("cold", "warm"):
    t0 = time.monotonic()
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    dt = (time.monotonic() - t0) * 1000.0
    if r.returncode != 0 or r.stdout.strip() != "mem-check:demo-bounds 42":
        print(f"FAIL ({label}): rc={r.returncode} stdout={r.stdout!r} stderr={r.stderr!r}", file=sys.stderr)
        sys.exit(1)
    print(f"  [PASS] CNG {label}: {dt:.1f} ms (stdout={r.stdout.strip()!r})")
if len(glob.glob(os.path.join(ucng_dir, "*.ucng"))) < 1:
    print("FAIL: expected at least 1 .ucng cache file", file=sys.stderr)
    sys.exit(1)
PY

echo "[PASS] test_expand_dsl_cng (determinism + zero define-macro + CWE-22 + CNG cold/warm verified)"
