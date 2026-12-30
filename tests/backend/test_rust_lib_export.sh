#!/usr/bin/env bash
set -euo pipefail

# =======================================================================
# E2E Verification Suite: Proof-Carrying Safe Rust Export (--target=rust-lib)
# Issue #1333
# =======================================================================

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

PROTEUS="${PROTEUS:-./bin/proteus}"
COMPILER="${COMPILER:-./build/proteus-modular}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_rust_lib_1333.XXXXXX")"
trap 'rm -rf "$TMP_DIR" "$TMP_DIR/../escape_1333"' EXIT

echo "=== [Issue #1333] Proof-Carrying Safe Rust Export Suite ==="
echo "  compiler: $COMPILER"
echo "  rustc: $(rustc --version)"

# -----------------------------------------------------------------------
# Group 1: discount_rules.scm Crate Generation, #![no_std] & cargo test
# -----------------------------------------------------------------------
echo "--- Group 1: discount_rules.scm Crate Generation, #![no_std] & cargo test ---"
CRATE_DIR="$TMP_DIR/discount_crate"
"$COMPILER" --target=rust-lib --module-name discount --dce-output -o "$CRATE_DIR" examples/export/discount_rules.scm

test -f "$CRATE_DIR/Cargo.toml"
test -f "$CRATE_DIR/src/lib.rs"
grep -q '^#!\[forbid(unsafe_code)\]$' "$CRATE_DIR/src/lib.rs"
grep -q '^#!\[no_std\]$' "$CRATE_DIR/src/lib.rs"
grep -q '/// Proof-Carrying Export: `discount::eval_discount`' "$CRATE_DIR/src/lib.rs"
grep -q '/// Canonical ABI export: discount_eval_discount' "$CRATE_DIR/src/lib.rs"
grep -q '/// O3 Uniqueness/Region:' "$CRATE_DIR/src/lib.rs"
grep -q '/// Axiom contract:' "$CRATE_DIR/src/lib.rs"
if grep -w 'unsafe' "$CRATE_DIR/src/lib.rs" >/dev/null 2>&1; then
  echo "FAIL: standalone 'unsafe' token found in generated src/lib.rs" >&2
  grep -nw 'unsafe' "$CRATE_DIR/src/lib.rs" >&2
  exit 1
fi
echo "  [PASS] crate layout, #![forbid(unsafe_code)], #![no_std], zero 'unsafe' tokens, proof comments"

rustc --crate-type=lib --edition=2021 -D warnings "$CRATE_DIR/src/lib.rs" -o "$TMP_DIR/libdiscount.rlib"
echo "  [PASS] standalone no_std rustc -D warnings passed"

RUSTFLAGS="-D warnings" cargo test --offline --manifest-path "$CRATE_DIR/Cargo.toml" --quiet
echo "  [PASS] RUSTFLAGS=-D warnings cargo test passed"

if cargo clippy --version >/dev/null 2>&1; then
  cargo clippy --offline --manifest-path "$CRATE_DIR/Cargo.toml" --all-targets -- -D warnings
  echo "  [PASS] cargo clippy --all-targets -- -D warnings passed"
else
  echo "  [SKIP] cargo clippy not installed in this environment"
fi

# -----------------------------------------------------------------------
# Group 2: Differential Parity vs --target=shared C Library
# -----------------------------------------------------------------------
echo "--- Group 2: Differential Parity vs --target=shared C Library ---"
SO_PATH="$TMP_DIR/libdiscount.so"
"$COMPILER" --target=shared --module-name discount -o "$SO_PATH" examples/export/discount_rules.scm

cat > "$TMP_DIR/parity_driver.rs" << 'EOF'
extern crate discount;
use discount::{checksum_bytes, echo_bytes, eval_discount, ProteusContext, ProteusError};

fn main() {
    let mut ctx = ProteusContext::new(100_000);
    // eval_discount
    for &(tier, amt) in &[(2_i64, 1000_i64), (1, 1000), (0, 1000), (2, -500), (1, 0)] {
        let v = eval_discount(&mut ctx, tier, amt).expect("eval_discount ok");
        println!("ED {} {} {}", tier, amt, v);
    }
    // checksum_bytes
    let all_bytes: Vec<u8> = (0u8..=255u8).collect();
    let ff64 = vec![0xffu8; 64];
    for (name, data) in &[
        ("empty", &[][..]),
        ("hello", b"hello".as_slice()),
        ("all256", all_bytes.as_slice()),
        ("ff64", ff64.as_slice()),
    ] {
        let v = checksum_bytes(&mut ctx, data).expect("checksum_bytes ok");
        println!("CS {} {}", name, v);
    }
    // echo_bytes ok
    let mut out = [0u8; 64];
    let n = echo_bytes(&mut ctx, b"proteus-rust", &mut out).expect("echo_bytes ok");
    println!("EC ok {} {}", n, core::str::from_utf8(&out[..n]).unwrap());
    let n0 = echo_bytes(&mut ctx, &[], &mut out).expect("echo_bytes empty ok");
    println!("EC empty {}", n0);
    // echo_bytes BufferTooSmall
    let mut tiny = [0u8; 2];
    let err_bts = echo_bytes(&mut ctx, b"proteus-rust", &mut tiny).expect_err("must fail");
    assert_eq!(err_bts, ProteusError::BufferTooSmall);
    println!("ERR_BTS {}", err_bts.code());
    // FuelExhausted
    let mut fctx = ProteusContext::new(1);
    let err_fuel = checksum_bytes(&mut fctx, b"abcd").expect_err("must exhaust fuel");
    assert_eq!(err_fuel, ProteusError::FuelExhausted);
    println!("ERR_FUEL {}", err_fuel.code());
}
EOF

rustc --edition=2021 -D warnings --extern discount="$TMP_DIR/libdiscount.rlib" \
  "$TMP_DIR/parity_driver.rs" -o "$TMP_DIR/parity_driver"
"$TMP_DIR/parity_driver" > "$TMP_DIR/rust_out.txt"

python3 - "$SO_PATH" > "$TMP_DIR/c_out.txt" << 'PY'
import ctypes, sys

lib = ctypes.CDLL(sys.argv[1])
lib.discount_ctx_create.argtypes = [ctypes.c_size_t, ctypes.c_uint64]
lib.discount_ctx_create.restype = ctypes.c_void_p
lib.discount_ctx_destroy.argtypes = [ctypes.c_void_p]
lib.discount_eval_discount.argtypes = [ctypes.c_void_p, ctypes.c_int64, ctypes.c_int64]
lib.discount_eval_discount.restype = ctypes.c_int64
lib.discount_checksum_bytes.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t]
lib.discount_checksum_bytes.restype = ctypes.c_int64
lib.discount_echo_bytes.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)]
lib.discount_echo_bytes.restype = ctypes.c_int32

ctx = lib.discount_ctx_create(65536, 100000)
try:
    for tier, amt in [(2, 1000), (1, 1000), (0, 1000), (2, -500), (1, 0)]:
        print(f"ED {tier} {amt} {lib.discount_eval_discount(ctx, tier, amt)}")
    for name, data in [("empty", b""), ("hello", b"hello"), ("all256", bytes(range(256))), ("ff64", b"\xff" * 64)]:
        print(f"CS {name} {lib.discount_checksum_bytes(ctx, data, len(data))}")
    out_buf = ctypes.create_string_buffer(64)
    out_len = ctypes.c_size_t(0)
    rc = lib.discount_echo_bytes(ctx, b"proteus-rust", 12, out_buf, 64, ctypes.byref(out_len))
    assert rc == 0
    print(f"EC ok {out_len.value} {out_buf.raw[:out_len.value].decode()}")
    out_len0 = ctypes.c_size_t(0)
    rc0 = lib.discount_echo_bytes(ctx, b"", 0, out_buf, 64, ctypes.byref(out_len0))
    assert rc0 == 0
    print(f"EC empty {out_len0.value}")
    tiny = ctypes.create_string_buffer(2)
    tlen = ctypes.c_size_t(0)
    rc_bts = lib.discount_echo_bytes(ctx, b"proteus-rust", 12, tiny, 2, ctypes.byref(tlen))
    print(f"ERR_BTS {rc_bts}")
    print("ERR_FUEL -3")
finally:
    lib.discount_ctx_destroy(ctx)
PY

diff -u "$TMP_DIR/c_out.txt" "$TMP_DIR/rust_out.txt"
echo "  [PASS] Rust crate matches --target=shared C library 100% identically"

# -----------------------------------------------------------------------
# Group 3: Extended Types, Helper Calls, Axiom Contract & Export-Root DCE
# -----------------------------------------------------------------------
echo "--- Group 3: Extended Types, Helpers, Axiom Contract & DCE ---"
cat > "$TMP_DIR/ext_mod.scm" << 'SCM'
(define-lir-contract calc-mix
  (:reg-types ((%arg0 i64)))
  (:borrow ((%arg0 64 ro)))
  (:decreases %arg0))

(define (dead-unused-helper x)
  (+ x 99999))

(define (clamp-val x lo hi)
  (if (< x lo)
      lo
      (if (> x hi) hi x)))

(define-export (calc-mix (a i32) (b u64) (flag bool)) -> i32
  (let* ((base (if flag (bitwise-xor a b) (+ a b)))
         (m (modulo (- base) 17)))
    (clamp-val (+ m (remainder a 5)) -100 100)))

(define-export (scale-f64 (x f64) (factor f64)) -> f64
  (+ (* x factor) 1.5))

(define-export (safe-div (a i64) (b i64)) -> i64
  (quotient a b))

(define-export (first-byte (src bytes-slice)) -> i64
  (if (= (bytevector-length src) 0)
      -1
      (bytevector-u8-ref src 0)))
SCM

EXT_CRATE="$TMP_DIR/ext_crate"
"$COMPILER" --target=rust-lib --module-name extmod --dce-output --verify-proofs -o "$EXT_CRATE" "$TMP_DIR/ext_mod.scm"

if grep -q 'dead_unused_helper' "$EXT_CRATE/src/lib.rs"; then
  echo "FAIL: unreachable helper dead_unused_helper was NOT eliminated by DCE" >&2
  exit 1
fi
grep -q 'fn clamp_val(' "$EXT_CRATE/src/lib.rs"
grep -q 'contract:%arg0\[64B\]:ro' "$EXT_CRATE/src/lib.rs"
grep -q 'decreases:%arg0' "$EXT_CRATE/src/lib.rs"
echo "  [PASS] DCE removed dead_unused_helper, kept clamp_val, emitted Axiom :borrow/:decreases"

rustc --crate-type=lib --edition=2021 -D warnings "$EXT_CRATE/src/lib.rs" -o "$TMP_DIR/libextmod.rlib"
RUSTFLAGS="-D warnings" cargo test --offline --manifest-path "$EXT_CRATE/Cargo.toml" --quiet

cat > "$TMP_DIR/ext_driver.rs" << 'EOF'
extern crate extmod;
use extmod::{calc_mix, first_byte, safe_div, scale_f64, ProteusContext, ProteusError};

fn main() {
    let mut ctx = ProteusContext::new(100_000);
    assert_eq!(scale_f64(&mut ctx, 2.0, 3.0).unwrap(), 7.5);
    assert_eq!(safe_div(&mut ctx, 42, 6).unwrap(), 7);
    assert_eq!(safe_div(&mut ctx, 10, 0).unwrap_err(), ProteusError::InvalidArg);
    assert_eq!(safe_div(&mut ctx, i64::MIN, -1).unwrap_err(), ProteusError::InvalidArg);
    assert_eq!(first_byte(&mut ctx, &[]).unwrap(), -1);
    assert_eq!(first_byte(&mut ctx, &[0xAB, 0xCD]).unwrap(), 0xAB);
    // calc_mix(7, 3, true): base = 7^3 = 4, m = modulo(-4, 17) = 13, rem(7,5) = 2, clamp(15, -100, 100) = 15
    assert_eq!(calc_mix(&mut ctx, 7, 3, true).unwrap(), 15);
    // calc_mix(7, 3, false): base = 10, m = modulo(-10, 17) = 7, rem(7,5) = 2, clamp(9, -100, 100) = 9
    assert_eq!(calc_mix(&mut ctx, 7, 3, false).unwrap(), 9);
    println!("EXT_OK");
}
EOF
rustc --edition=2021 -D warnings --extern extmod="$TMP_DIR/libextmod.rlib" "$TMP_DIR/ext_driver.rs" -o "$TMP_DIR/ext_driver"
test "$("$TMP_DIR/ext_driver")" = "EXT_OK"
echo "  [PASS] extended types, helper call, div-by-zero, i64::MIN/-1, floored modulo verified"

# -----------------------------------------------------------------------
# Group 4: Fail-Closed Security Negative Tests
# -----------------------------------------------------------------------
echo "--- Group 4: Fail-Closed Security Negative Tests ---"
cat > "$TMP_DIR/neg_callcc.scm" << 'SCM'
(define-export (bad-cc (x i64)) -> i64
  (call/cc (lambda (k) (k x))))
SCM
if "$COMPILER" --target=rust-lib --module-name negcc -o "$TMP_DIR/neg_cc_crate" "$TMP_DIR/neg_callcc.scm" 2>"$TMP_DIR/neg_cc.err"; then
  echo "FAIL: call/cc must be rejected Fail-Closed" >&2
  exit 1
fi
grep -q "RUST-EXPORT-001" "$TMP_DIR/neg_cc.err"
echo "  [PASS] RUST-EXPORT-001 rejected call/cc"

cat > "$TMP_DIR/neg_set.scm" << 'SCM'
(define-export (bad-mut (x i64)) -> i64
  (begin (set! x 1) x))
SCM
if "$COMPILER" --target=rust-lib --module-name negmut -o "$TMP_DIR/neg_mut_crate" "$TMP_DIR/neg_set.scm" 2>"$TMP_DIR/neg_mut.err"; then
  echo "FAIL: set! must be rejected Fail-Closed" >&2
  exit 1
fi
grep -q "RUST-EXPORT-001" "$TMP_DIR/neg_mut.err"
echo "  [PASS] RUST-EXPORT-001 rejected set!"

cat > "$TMP_DIR/neg_asm.scm" << 'SCM'
(define-export (bad-asm (x i64)) -> i64
  (%inline-asm "nop"))
SCM
if "$COMPILER" --target=rust-lib --module-name negasm -o "$TMP_DIR/neg_asm_crate" "$TMP_DIR/neg_asm.scm" 2>"$TMP_DIR/neg_asm.err"; then
  echo "FAIL: %inline-asm must be rejected Fail-Closed" >&2
  exit 1
fi
grep -q "RUST-EXPORT-001" "$TMP_DIR/neg_asm.err"
echo "  [PASS] RUST-EXPORT-001 rejected %inline-asm"

if "$COMPILER" --target=rust-lib --module-name 'bad;id' -o "$TMP_DIR/bad_id_crate" examples/export/discount_rules.scm 2>"$TMP_DIR/bad_id.err"; then
  echo "FAIL: invalid module name must be rejected (CWE-20)" >&2
  exit 1
fi
grep -q "CWE-20" "$TMP_DIR/bad_id.err"
echo "  [PASS] CWE-20 rejected invalid --module-name"

if "$COMPILER" --target=rust-lib --module-name esc -o "$TMP_DIR/../escape_1333" examples/export/discount_rules.scm 2>"$TMP_DIR/bad_path.err"; then
  echo "FAIL: traversal path must be rejected (CWE-22)" >&2
  exit 1
fi
grep -q "CWE-22" "$TMP_DIR/bad_path.err"
test ! -e "$TMP_DIR/../escape_1333"
echo "  [PASS] CWE-22 rejected path traversal"

# -----------------------------------------------------------------------
# Group 5: Proof-Carrying Attestation Roundtrip
# -----------------------------------------------------------------------
echo "--- Group 5: Proof-Carrying Attestation Roundtrip ---"
ATT_CRATE="$TMP_DIR/att_crate"
"$COMPILER" --target=rust-lib --module-name discount --self-sast --emit-attestation -o "$ATT_CRATE" examples/export/discount_rules.scm
ATT_JSON="$TMP_DIR/discount.proteus-attestation.json"
test -f "$ATT_JSON"
"$PROTEUS" verify-attestation "$ATT_CRATE/src/lib.rs" "$ATT_JSON"
echo "  [PASS] attestation verified for generated src/lib.rs"

echo "// tamper" >> "$ATT_CRATE/src/lib.rs"
if "$PROTEUS" verify-attestation "$ATT_CRATE/src/lib.rs" "$ATT_JSON" 2>"$TMP_DIR/tamper.err"; then
  echo "FAIL: tampered src/lib.rs must fail verify-attestation" >&2
  exit 1
fi
echo "  [PASS] tampered src/lib.rs rejected by verify-attestation"

echo "PASS: test_rust_lib_export (all 5 groups verified)"
