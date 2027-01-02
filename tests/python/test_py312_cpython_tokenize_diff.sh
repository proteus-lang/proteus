#!/usr/bin/env bash
# Differential Tokenization Oracle: Proteus py312-tokenize-raw (proteus-vm)
# vs Host CPython 3.12+ tokenize.generate_tokens (Issue #1461 / Phase Py0).
set -euo pipefail

if ! command -v python3 >/dev/null 2>&1; then
  echo "[SKIP] python3 not found; skipping CPython 3.12 tokenize differential check."
  exit 0
fi

PY_OK="$(python3 -c 'import sys; print(1 if sys.version_info >= (3, 12) else 0)')"
if [ "$PY_OK" != "1" ]; then
  echo "[SKIP] host python3 < 3.12; skipping PEP 701 tokenize differential check."
  exit 0
fi

if [ ! -x ./bin/proteus-vm ]; then
  echo "[FAIL] ./bin/proteus-vm not found." >&2
  exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_py312_diff.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

cat > "$TMP_DIR/dump_toks.scm" << 'EOF'
(define (hex-digit n)
  (string-ref "0123456789abcdef" n))

(define (string->hex s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv))
         (out (make-string (* n 2))))
    (let loop ((i 0))
      (if (>= i n)
          out
          (let ((b (bytevector-u8-ref bv i)))
            (string-set! out (* i 2) (hex-digit (quotient b 16)))
            (string-set! out (+ (* i 2) 1) (hex-digit (modulo b 16)))
            (loop (+ i 1)))))))

(define (read-all path)
  (call-with-input-file path
    (lambda (p)
      (let loop ((acc '()))
        (let ((ch (read-char p)))
          (if (eof-object? ch)
              (list->string (reverse acc))
              (loop (cons ch acc))))))))

(define (main args)
  (let* ((fpath (car args))
         (src (read-all fpath))
         (res (py312-tokenize-raw src fpath)))
    (if (not (eq? (car res) 'ok))
        (begin
          (display "ERR|") (display (cadr res)) (display "|") (display (caddr res)) (newline)
          1)
        (let* ((vec (cadr res))
               (len (vector-length vec)))
          (let loop ((i 0))
            (if (< i len)
                (let ((t (vector-ref vec i)))
                  (display (peg-token-kind t))
                  (display "|")
                  (display (string->hex (peg-token-value t)))
                  (display "|")
                  (display (peg-token-line t))
                  (display "|")
                  (display (peg-token-col t))
                  (display "|")
                  (display (peg-token-end-line t))
                  (display "|")
                  (display (peg-token-end-col t))
                  (newline)
                  (loop (+ i 1)))))
          0))))

(exit (main (cdr (command-line))))
EOF

# Write tricky Python 3.12 test cases
cat > "$TMP_DIR/case01_indent.py" << 'EOF'
def fact(n):
    if n <= 1:
        return 1

    # comment line
    return n * fact(n - 1)
EOF

cat > "$TMP_DIR/case02_brackets_cont.py" << 'EOF'
xs = [
    1, # item 1
    2 + \
    3,
]
EOF

cat > "$TMP_DIR/case03_numbers_ops.py" << 'EOF'
a = 0xff_00 + 0o755 - 0b1010_01
b = 3.14e-2 + .5 + 1. + 2j
a <<= 2
a //= 3
c = (a := 42)
...
EOF

cat > "$TMP_DIR/case04_strings.py" << 'EOF'
s1 = 'hello\n'
s2 = r"raw\n\"quote"
s3 = b'bytes'
s4 = """multi
line"""
EOF

cat > "$TMP_DIR/case05_pep701_basic.py" << 'EOF'
x = f"hello {name!r:10}"
y = f"{{escaped}} {{{val}}}"
z = f"{a:{w}d}"
e = f""
EOF

cat > "$TMP_DIR/case06_pep701_nested.py" << 'EOF'
msg = f"hi {f'inner {val}'}!"
cmt = f"{
  val # inline comment
}"
rawf = rf"{a}\n"
dbg = f"{x=}"
EOF

cat > "$TMP_DIR/case07_pep695_pep634.py" << 'EOF'
type Point[T] = tuple[T, T]

def handle(v):
    match v:
        case 0:
            return "zero"
        case _:
            return "other"
EOF

cat > "$TMP_DIR/case08_dict_in_fstring.py" << 'EOF'
s = f"{ {'k': 1, 'v': 2} }"
t = f"{'same_quote'}"
EOF

cat > "$TMP_DIR/case09_walrus_comp.py" << 'EOF'
ys = [last := x for x in range(10) if x % 2 == 0]
EOF

cat > "$TMP_DIR/case10_try_star.py" << 'EOF'
try:
    pass
except* ValueError as e:
    pass
EOF

PASS_COUNT=0
for f in "$TMP_DIR"/case*.py; do
  name="$(basename "$f")"
  ./bin/proteus-vm -l src/peg/token_runtime.scm -l src/frontends/python/tokenizer.scm "$TMP_DIR/dump_toks.scm" "$f" > "$TMP_DIR/$name.proteus"
  python3 - "$f" > "$TMP_DIR/$name.cpython" << 'PYEOF'
import sys, tokenize
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    for tok in tokenize.generate_tokens(fh.readline):
        tname = tokenize.tok_name[tok.type]
        shex = tok.string.encode("utf-8").hex()
        print(f"{tname}|{shex}|{tok.start[0]}|{tok.start[1]}|{tok.end[0]}|{tok.end[1]}")
PYEOF
  if ! diff -u "$TMP_DIR/$name.cpython" "$TMP_DIR/$name.proteus"; then
    echo "[FAIL] Token mismatch on $name (left=CPython 3.12, right=Proteus)" >&2
    exit 1
  fi
  echo "[MATCH] $name ($(wc -l < "$TMP_DIR/$name.cpython") tokens)"
  PASS_COUNT=$((PASS_COUNT + 1))
done

echo "[PASS] CPython 3.12 differential tokenize oracle matched $PASS_COUNT/$PASS_COUNT cases."
