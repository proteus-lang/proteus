#!/bin/sh
# =======================================================================
# E2E Test Suite: Multi-Language Typed Bindings Generator (Issue #1327)
# Verifies Python, Rust, Go, and C++20 bindings generated from
# export_abi.scm SSOT via --emit-bindings=python,rust,go,cpp.
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
SRC="examples/export/discount_rules.scm"
TMP_DIR="$(mktemp -d /tmp/proteus_bindings_1327.XXXXXX)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

mkdir -p "$TMP_DIR/out" "$TMP_DIR/out2" "$TMP_DIR/kw" "$TMP_DIR/neg"

echo "=== [1/6] Export libdiscount.so + Python/Rust/Go/C++20 bindings ==="
"$PROTEUS" export --target=shared --target-os=linux \
  --module-name discount \
  --emit-bindings=python,rust,go,cpp \
  --bindings-dir="$TMP_DIR/out/bindings" \
  -o "$TMP_DIR/out/libdiscount.so" "$SRC"

BDIR="$TMP_DIR/out/bindings"
for f in \
  "$BDIR/python/discount.py" \
  "$BDIR/python/discount.pyi" \
  "$BDIR/python/pyproject.toml" \
  "$BDIR/rust/discount-sys/Cargo.toml" \
  "$BDIR/rust/discount-sys/src/lib.rs" \
  "$BDIR/rust/discount/Cargo.toml" \
  "$BDIR/rust/discount/src/lib.rs" \
  "$BDIR/go/go.mod" \
  "$BDIR/go/discount.go" \
  "$BDIR/cpp/discount.hpp"; do
  test -s "$f" || { echo "FAIL: missing or empty binding file: $f" >&2; exit 1; }
done
echo "  [PASS] All 10 binding artifacts generated"

echo "=== [2/6] Python 3 syntax, .pyi AST, runtime, retry, fuel, 8-thread ==="
python3 -m py_compile "$BDIR/python/discount.py"
python3 - "$BDIR/python" "$TMP_DIR/out/libdiscount.so" << 'EOF'
import ast, pathlib, sys
from concurrent.futures import ThreadPoolExecutor

py_dir = pathlib.Path(sys.argv[1])
so_path = sys.argv[2]
ast.parse((py_dir / "discount.pyi").read_text(encoding="utf-8"))

sys.path.insert(0, str(py_dir))
import discount

with discount.Context(so_path, arena_bytes=65536, fuel_limit=100) as ctx:
    assert ctx.eval_discount(2, 1000) == 800
    assert ctx.eval_discount(1, 1000) == 900
    assert ctx.eval_discount(0, 1000) == 1000
    assert ctx.checksum_bytes(b"") == 0
    payload = b"proteus-py-bindings\x00ok"
    assert ctx.checksum_bytes(payload) == sum(payload)
    # Trigger -5 (PROTEUS_ERR_BUFFER_TOO_SMALL) automatic doubling retry
    assert ctx.echo_bytes(payload, initial_cap=4) == payload

ctx.close()  # idempotent double close

with discount.Context(so_path, arena_bytes=65536, fuel_limit=2) as fctx:
    assert fctx.eval_discount(2, 100) == 80
    assert fctx.eval_discount(1, 100) == 90
    try:
        fctx.eval_discount(2, 100)
        raise AssertionError("expected ProteusFuelExhaustedError")
    except discount.ProteusFuelExhaustedError as exc:
        assert exc.code == discount.PROTEUS_ERR_FUEL_EXHAUSTED
    fctx.reset()
    assert fctx.eval_discount(2, 100) == 80

def worker(tid: int) -> int:
    data = f"py-worker-{tid}".encode("ascii")
    s = sum(data)
    with discount.Context(so_path, arena_bytes=65536, fuel_limit=1000) as wctx:
        total = 0
        for _ in range(50):
            total += wctx.eval_discount(2, 100)
            assert wctx.checksum_bytes(data) == s
            assert wctx.echo_bytes(data, initial_cap=2) == data
            wctx.reset()
        return total

with ThreadPoolExecutor(max_workers=8) as ex:
    res = list(ex.map(worker, range(8)))
assert all(r == 80 * 50 for r in res)
print("  [PASS] Python 3 bindings verified (py_compile, .pyi, retry, fuel, 8-thread)")
EOF

echo "=== [3/6] Rust sys + safe crates compile, Drop, retry, fuel, 8-thread ==="
if command -v rustc >/dev/null 2>&1; then
  mkdir -p "$TMP_DIR/rust_build"
  rustc --edition 2021 --crate-type=lib --crate-name discount_sys \
    "$BDIR/rust/discount-sys/src/lib.rs" \
    -L "$TMP_DIR/out" -ldiscount \
    -o "$TMP_DIR/rust_build/libdiscount_sys.rlib"
  rustc --edition 2021 --crate-type=lib --crate-name discount \
    "$BDIR/rust/discount/src/lib.rs" \
    --extern "discount_sys=$TMP_DIR/rust_build/libdiscount_sys.rlib" \
    -L "$TMP_DIR/rust_build" -L "$TMP_DIR/out" \
    -o "$TMP_DIR/rust_build/libdiscount.rlib"
  cat > "$TMP_DIR/rust_build/main.rs" << 'EOF'
use discount::{Context, ProteusError};
use std::thread;

fn main() {
    {
        let mut ctx = Context::new(65536, 100).expect("new ctx");
        assert_eq!(ctx.eval_discount(2, 1000).unwrap(), 800);
        assert_eq!(ctx.eval_discount(1, 1000).unwrap(), 900);
        assert_eq!(ctx.checksum_bytes(&[]).unwrap(), 0);
        let payload = b"proteus-rust-bindings";
        let expected: i64 = payload.iter().map(|&b| b as i64).sum();
        assert_eq!(ctx.checksum_bytes(payload).unwrap(), expected);
        assert_eq!(ctx.echo_bytes_with_capacity(payload, 4).unwrap(), payload);
    }

    let mut fctx = Context::new(65536, 2).expect("fuel ctx");
    assert_eq!(fctx.eval_discount(2, 100).unwrap(), 80);
    assert_eq!(fctx.eval_discount(1, 100).unwrap(), 90);
    assert_eq!(fctx.eval_discount(2, 100).unwrap_err(), ProteusError::FuelExhausted);
    fctx.reset();
    assert_eq!(fctx.eval_discount(2, 100).unwrap(), 80);

    let handles: Vec<_> = (0..8)
        .map(|tid| {
            thread::spawn(move || {
                let mut wctx = Context::new(65536, 1000).expect("worker ctx");
                let data = format!("rs-{}", tid);
                let expected: i64 = data.bytes().map(|b| b as i64).sum();
                for _ in 0..50 {
                    assert_eq!(wctx.eval_discount(2, 100).unwrap(), 80);
                    assert_eq!(wctx.checksum_bytes(data.as_bytes()).unwrap(), expected);
                    assert_eq!(wctx.echo_bytes_with_capacity(data.as_bytes(), 2).unwrap(), data.as_bytes());
                    wctx.reset();
                }
            })
        })
        .collect();
    for h in handles {
        h.join().expect("thread join");
    }
    println!("  [PASS] Rust sys+safe bindings verified (Drop, retry, fuel, 8-thread)");
}
EOF
  rustc --edition 2021 "$TMP_DIR/rust_build/main.rs" \
    --extern "discount=$TMP_DIR/rust_build/libdiscount.rlib" \
    -L "$TMP_DIR/rust_build" -L "$TMP_DIR/out" \
    -C "link-arg=-Wl,-rpath,$TMP_DIR/out" \
    -o "$TMP_DIR/rust_build/rust_bindings_test"
  "$TMP_DIR/rust_build/rust_bindings_test"
else
  echo "  [SKIP] rustc not installed; structural checks passed"
fi

echo "=== [4/6] Go cgo package build/test (empty slice, retry, fuel, 8-goroutine) ==="
if command -v go >/dev/null 2>&1; then
  cat > "$BDIR/go/discount_test.go" << 'EOF'
package discount

import (
	"bytes"
	"errors"
	"fmt"
	"sync"
	"testing"
)

func TestDiscountBindings(t *testing.T) {
	ctx, err := NewContext(65536, 100)
	if err != nil {
		t.Fatalf("NewContext: %v", err)
	}
	defer ctx.Close()

	if got, err := ctx.EvalDiscount(2, 1000); err != nil || got != 800 {
		t.Fatalf("EvalDiscount(2,1000) = (%d, %v), want (800, nil)", got, err)
	}
	if got, err := ctx.ChecksumBytes(nil); err != nil || got != 0 {
		t.Fatalf("ChecksumBytes(nil) = (%d, %v), want (0, nil)", got, err)
	}
	if got, err := ctx.ChecksumBytes([]byte{}); err != nil || got != 0 {
		t.Fatalf("ChecksumBytes(empty) = (%d, %v), want (0, nil)", got, err)
	}
	payload := []byte("proteus-go-bindings")
	var wantSum int64
	for _, b := range payload {
		wantSum += int64(b)
	}
	if got, err := ctx.ChecksumBytes(payload); err != nil || got != wantSum {
		t.Fatalf("ChecksumBytes = (%d, %v), want (%d, nil)", got, err, wantSum)
	}
	echoed, err := ctx.EchoBytesWithCap(payload, 4)
	if err != nil || !bytes.Equal(echoed, payload) {
		t.Fatalf("EchoBytesWithCap = (%q, %v), want %q", echoed, err, payload)
	}

	fctx, err := NewContext(65536, 2)
	if err != nil {
		t.Fatalf("NewContext fuel: %v", err)
	}
	defer fctx.Close()
	if _, err := fctx.EvalDiscount(2, 100); err != nil {
		t.Fatalf("fuel 1: %v", err)
	}
	if _, err := fctx.EvalDiscount(1, 100); err != nil {
		t.Fatalf("fuel 2: %v", err)
	}
	_, err = fctx.EvalDiscount(2, 100)
	var pe *ProteusError
	if !errors.As(err, &pe) || pe.Code != ErrCodeFuelExhausted {
		t.Fatalf("expected fuel exhausted error, got %v", err)
	}
	fctx.Reset()
	if got, err := fctx.EvalDiscount(2, 100); err != nil || got != 80 {
		t.Fatalf("after reset = (%d, %v), want (80, nil)", got, err)
	}

	var wg sync.WaitGroup
	errCh := make(chan error, 8)
	for g := 0; g < 8; g++ {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			wctx, err := NewContext(65536, 1000)
			if err != nil {
				errCh <- err
				return
			}
			defer wctx.Close()
			data := []byte(fmt.Sprintf("go-%d", id))
			for i := 0; i < 50; i++ {
				if v, err := wctx.EvalDiscount(2, 100); err != nil || v != 80 {
					errCh <- fmt.Errorf("goroutine %d: got (%d, %v)", id, v, err)
					return
				}
				if out, err := wctx.EchoBytesWithCap(data, 2); err != nil || !bytes.Equal(out, data) {
					errCh <- fmt.Errorf("goroutine %d echo: got (%q, %v)", id, out, err)
					return
				}
				wctx.Reset()
			}
		}(g)
	}
	wg.Wait()
	close(errCh)
	for err := range errCh {
		t.Fatal(err)
	}
}
EOF
  (cd "$BDIR/go" && CGO_ENABLED=1 \
    CGO_CFLAGS="-I$TMP_DIR/out" \
    CGO_LDFLAGS="-L$TMP_DIR/out -ldiscount -Wl,-rpath,$TMP_DIR/out" \
    go test -count=1 ./... >/dev/null)
  rm -f "$BDIR/go/discount_test.go"
  echo "  [PASS] Go cgo bindings verified (empty slice, retry, fuel, 8-goroutine)"
else
  echo "  [SKIP] go not installed; structural checks passed"
fi

echo "=== [5/6] C++20 header-only RAII compile/link/run (-Wall -Wextra -Werror) ==="
if command -v g++ >/dev/null 2>&1; then
  cat > "$TMP_DIR/out/test_cpp.cpp" << 'EOF'
#include <cassert>
#include <cstdint>
#include <numeric>
#include <span>
#include <string>
#include <thread>
#include <vector>
#include "discount.hpp"

int main() {
    using proteus::discount::Context;
    using proteus::discount::ProteusError;

    Context ctx(65536, 100);
    assert(ctx.eval_discount(2, 1000) == 800);
    assert(ctx.eval_discount(1, 1000) == 900);

    // Move-only RAII check
    Context moved = std::move(ctx);
    assert(moved.checksum_bytes({}) == 0);
    const std::string msg = "proteus-cpp20-bindings";
    std::span<const std::uint8_t> sp(
        reinterpret_cast<const std::uint8_t *>(msg.data()), msg.size());
    std::int64_t expected = 0;
    for (unsigned char c : msg) expected += static_cast<std::int64_t>(c);
    assert(moved.checksum_bytes(sp) == expected);
    auto echoed = moved.echo_bytes(sp, 4);
    assert(echoed.size() == sp.size());
    for (std::size_t i = 0; i < sp.size(); ++i) assert(echoed[i] == sp[i]);

    // Fuel exhaustion & reset
    Context fctx(65536, 2);
    assert(fctx.eval_discount(2, 100) == 80);
    assert(fctx.eval_discount(1, 100) == 90);
    bool caught = false;
    try {
        (void)fctx.eval_discount(2, 100);
    } catch (const ProteusError &e) {
        caught = (e.code() == PROTEUS_ERR_FUEL_EXHAUSTED);
    }
    assert(caught);
    fctx.reset();
    assert(fctx.eval_discount(2, 100) == 80);

    // 8-thread parallel isolation
    std::vector<std::thread> threads;
    for (int t = 0; t < 8; ++t) {
        threads.emplace_back([t]() {
            Context wctx(65536, 1000);
            std::string data = "cpp-" + std::to_string(t);
            std::span<const std::uint8_t> dsp(
                reinterpret_cast<const std::uint8_t *>(data.data()), data.size());
            for (int i = 0; i < 50; ++i) {
                assert(wctx.eval_discount(2, 100) == 80);
                auto out = wctx.echo_bytes(dsp, 2);
                assert(out.size() == dsp.size());
                wctx.reset();
            }
        });
    }
    for (auto &th : threads) th.join();
    return 0;
}
EOF
  g++ -std=c++20 -O2 -Wall -Wextra -Werror \
    -I"$TMP_DIR/out" -I"$BDIR/cpp" \
    "$TMP_DIR/out/test_cpp.cpp" \
    -L"$TMP_DIR/out" -ldiscount "-Wl,-rpath,$TMP_DIR/out" \
    -o "$TMP_DIR/out/test_cpp"
  "$TMP_DIR/out/test_cpp"
  echo "  [PASS] C++20 RAII bindings verified (move-only, span, retry, fuel, 8-thread)"
else
  echo "  [SKIP] g++ not installed; structural checks passed"
fi

echo "=== [6/6] Keyword collisions, determinism & CWE-20/22/94 Fail-Closed negatives ==="
# Determinism check (two independent runs produce byte-identical bindings)
"$PROTEUS" export --target=shared --target-os=linux \
  --module-name discount \
  --emit-bindings=python,rust,go,cpp \
  --bindings-dir="$TMP_DIR/out2/bindings" \
  -o "$TMP_DIR/out2/libdiscount.so" "$SRC"
diff -ru -x '__pycache__' "$TMP_DIR/out/bindings" "$TMP_DIR/out2/bindings"

# Keyword collision fixture across Python/Rust/Go/C++20
cat > "$TMP_DIR/kw/kw_rules.scm" << 'EOF'
(define-export (class (from i64) (match i64)) -> i64
  (+ from match))
(define-export (func (type i64) (new i32)) -> i32
  (if (> type new) 1 0))
(define-export (concept (bool_val bool) (self u64)) -> bool
  bool_val)
EOF
"$PROTEUS" export --target=shared --target-os=linux \
  --module-name kwtest \
  --emit-bindings=python,rust,go,cpp \
  --bindings-dir="$TMP_DIR/kw/bindings" \
  -o "$TMP_DIR/kw/libkwtest.so" "$TMP_DIR/kw/kw_rules.scm"

python3 -m py_compile "$TMP_DIR/kw/bindings/python/kwtest.py"
if command -v rustc >/dev/null 2>&1; then
  rustc --edition 2021 --crate-type=lib --crate-name kwtest_sys \
    "$TMP_DIR/kw/bindings/rust/kwtest-sys/src/lib.rs" \
    -L "$TMP_DIR/kw" -lkwtest -o "$TMP_DIR/kw/libkwtest_sys.rlib"
  rustc --edition 2021 --crate-type=lib --crate-name kwtest \
    "$TMP_DIR/kw/bindings/rust/kwtest/src/lib.rs" \
    --extern "kwtest_sys=$TMP_DIR/kw/libkwtest_sys.rlib" \
    -L "$TMP_DIR/kw" -o "$TMP_DIR/kw/libkwtest.rlib"
fi
if command -v go >/dev/null 2>&1; then
  (cd "$TMP_DIR/kw/bindings/go" && CGO_ENABLED=1 \
    CGO_CFLAGS="-I$TMP_DIR/kw" \
    CGO_LDFLAGS="-L$TMP_DIR/kw -lkwtest" \
    go build ./...)
fi
if command -v g++ >/dev/null 2>&1; then
  printf '#include "kwtest.hpp"\nint main() { return 0; }\n' > "$TMP_DIR/kw/check_kw.cpp"
  g++ -std=c++20 -Wall -Wextra -Werror -fsyntax-only \
    -I"$TMP_DIR/kw" -I"$TMP_DIR/kw/bindings/cpp" "$TMP_DIR/kw/check_kw.cpp"
fi

# Security Fail-Closed negative tests
expect_fail() {
  LABEL="$1"
  PATTERN="$2"
  shift 2
  ERR_FILE="$TMP_DIR/neg/err.txt"
  if "$@" 2>"$ERR_FILE"; then
    echo "FAIL [$LABEL]: expected non-zero exit" >&2
    exit 1
  fi
  if [ -n "$PATTERN" ] && ! grep -q "$PATTERN" "$ERR_FILE"; then
    echo "FAIL [$LABEL]: expected '$PATTERN' in stderr:" >&2
    cat "$ERR_FILE" >&2
    exit 1
  fi
}

expect_fail "bad-lang" "CWE-20" \
  "$PROTEUS" export --target=shared --emit-bindings=ruby -o "$TMP_DIR/neg/a.so" "$SRC"
expect_fail "trailing-comma" "CWE-20" \
  "$PROTEUS" export --target=shared --emit-bindings=python, -o "$TMP_DIR/neg/a.so" "$SRC"
expect_fail "empty-bindings" "CWE-20" \
  "$PROTEUS" export --target=shared --emit-bindings= -o "$TMP_DIR/neg/a.so" "$SRC"
expect_fail "cwe22-bindings-dir" "CWE-22" \
  "$PROTEUS" export --target=shared --emit-bindings=python --bindings-dir="$TMP_DIR/../escape_1327" -o "$TMP_DIR/neg/a.so" "$SRC"
expect_fail "cwe94-mod-semicolon" "CWE-94" \
  "$PROTEUS" export --target=c-lib --module-name 'bad;id' --emit-bindings=python --bindings-dir="$TMP_DIR/neg/b1" -o "$TMP_DIR/neg/b1_lib" "$SRC"
expect_fail "cwe94-mod-quote" "CWE-94" \
  "$PROTEUS" export --target=c-lib --module-name 'bad"inj' --emit-bindings=rust --bindings-dir="$TMP_DIR/neg/b2" -o "$TMP_DIR/neg/b2_lib" "$SRC"
test ! -e "$TMP_DIR/neg/b1"
test ! -e "$TMP_DIR/neg/b2"
echo "  [PASS] Determinism, keyword collisions, and CWE-20/22/94 negatives verified"

echo "PASS: test_export_bindings_e2e (all 6 groups verified)"
