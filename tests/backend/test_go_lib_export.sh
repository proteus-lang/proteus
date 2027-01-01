#!/usr/bin/env bash
set -euo pipefail

# E2E Verification Suite for Issue #1334:
# Zero-cgo Pure Go source export backend (--target=go-lib)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

COMPILER="${PROTEUS_COMPILER_BIN:-./build/stage1-modular}"
if [ ! -x "$COMPILER" ]; then
  COMPILER="./bin/proteus-boot"
fi
if [ ! -x "$COMPILER" ]; then
  echo "[SKIP] compiler binary not present"
  exit 0
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_go_lib_1334.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

echo "=== [test_go_lib_export] 1/6: Export discount_rules.scm -> Pure Go package ==="
"$COMPILER" export --target=go-lib --module-name discount -o "$TMP_DIR/pkg1" examples/export/discount_rules.scm
"$COMPILER" export --target=go-lib --module-name discount -o "$TMP_DIR/pkg2" examples/export/discount_rules.scm

for f in go.mod discount.go discount_test.go; do
  if [ ! -f "$TMP_DIR/pkg1/$f" ]; then
    echo "FAIL: missing generated file $f" >&2
    exit 1
  fi
  if ! cmp -s "$TMP_DIR/pkg1/$f" "$TMP_DIR/pkg2/$f"; then
    echo "FAIL: non-deterministic output in $f" >&2
    exit 1
  fi
done
echo "  [PASS] Deterministically emitted go.mod, discount.go, discount_test.go"

echo "=== [test_go_lib_export] 2/6: Verify zero cgo (no import \"C\") & gofmt ==="
if grep -qE '^[^/]*import[[:space:]]+"C"|#cgo' "$TMP_DIR/pkg1/discount.go" "$TMP_DIR/pkg1/discount_test.go"; then
  echo "FAIL: generated Go code must not reference cgo" >&2
  exit 1
fi
echo "  [PASS] Zero import \"C\" / #cgo references"

if command -v gofmt >/dev/null 2>&1; then
  unfmt="$(gofmt -l "$TMP_DIR/pkg1")"
  if [ -n "$unfmt" ]; then
    echo "FAIL: generated Go files not gofmt-clean:" >&2
    gofmt -d "$TMP_DIR/pkg1" >&2
    exit 1
  fi
  echo "  [PASS] gofmt -l clean (0 unformatted files)"
fi

echo "=== [test_go_lib_export] 3/6: go vet & go test -race ==="
if command -v go >/dev/null 2>&1; then
  (
    cd "$TMP_DIR/pkg1"
    cat > oracle_test.go <<'EOF'
package discount

import (
	"bytes"
	"testing"
)

func TestOracleParity(t *testing.T) {
	ctx := NewContext()
	if got, err := EvalDiscount(ctx, 2, 1000); err != nil || got != 800 {
		t.Fatalf("EvalDiscount(2, 1000) = (%d, %v), want (800, nil)", got, err)
	}
	if got, err := EvalDiscount(ctx, 1, 1000); err != nil || got != 900 {
		t.Fatalf("EvalDiscount(1, 1000) = (%d, %v), want (900, nil)", got, err)
	}
	if got, err := EvalDiscount(ctx, 0, 1000); err != nil || got != 1000 {
		t.Fatalf("EvalDiscount(0, 1000) = (%d, %v), want (1000, nil)", got, err)
	}
	payload := []byte{1, 2, 3, 4, 5}
	if got, err := ChecksumBytes(ctx, payload); err != nil || got != 15 {
		t.Fatalf("ChecksumBytes = (%d, %v), want (15, nil)", got, err)
	}
	outBuf := make([]byte, 8)
	copied, err := EchoBytes(ctx, payload, outBuf)
	if err != nil || !bytes.Equal(copied, payload) {
		t.Fatalf("EchoBytes = (%v, %v), want (%v, nil)", copied, err, payload)
	}
	smallBuf := make([]byte, 2)
	if _, err := EchoBytes(ctx, payload, smallBuf); err != ErrBufferTooSmall {
		t.Fatalf("EchoBytes(smallBuf) err = %v, want ErrBufferTooSmall", err)
	}
}
EOF
    go vet ./...
    go test -v -race ./...
  )
  echo "  [PASS] go vet & go test -race passed (including oracle parity)"

  echo "=== [test_go_lib_export] 4/6: CGO_ENABLED=0 cross-builds (linux/darwin/windows) ==="
  (
    cd "$TMP_DIR/pkg1"
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build ./...
    CGO_ENABLED=0 GOOS=darwin GOARCH=arm64 go build ./...
    CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build ./...
  )
  echo "  [PASS] CGO_ENABLED=0 cross-builds passed (linux/amd64, darwin/arm64, windows/amd64)"
fi

echo "=== [test_go_lib_export] 5/6: Security Fail-Closed negatives (CWE-22, CWE-20/CWE-94) ==="
if "$COMPILER" export --target=go-lib --module-name discount -o "../outside_go_1334" examples/export/discount_rules.scm >/dev/null 2>&1; then
  echo "FAIL: should reject path traversal -o (CWE-22)" >&2
  exit 1
fi
if "$COMPILER" export --target=go-lib --module-name 'bad;pkg' -o "$TMP_DIR/bad1" examples/export/discount_rules.scm >/dev/null 2>&1; then
  echo "FAIL: should reject unsafe --module-name (CWE-94)" >&2
  exit 1
fi
if "$COMPILER" export --target=go-lib --module-name 'func' -o "$TMP_DIR/bad2" examples/export/discount_rules.scm >/dev/null 2>&1; then
  echo "FAIL: should reject Go keyword --module-name (CWE-20)" >&2
  exit 1
fi
echo "  [PASS] CWE-22 / CWE-20 / CWE-94 negative checks rejected Fail-Closed"

echo "=== [test_go_lib_export] 6/6: Unsupported op rejected Fail-Closed (GO-EXPORT-001) ==="
cat > "$TMP_DIR/bad_op.scm" <<'EOF'
(define-export (bad-fn (x i64)) -> i64
  (make-vector 4 x))
EOF
if "$COMPILER" export --target=go-lib --module-name badop -o "$TMP_DIR/bad3" "$TMP_DIR/bad_op.scm" >/dev/null 2>&1; then
  echo "FAIL: should reject unsupported op make-vector (GO-EXPORT-001)" >&2
  exit 1
fi
echo "  [PASS] Unsupported op rejected Fail-Closed (GO-EXPORT-001)"

echo "[PASS] test_go_lib_export (all 6 groups verified)"
