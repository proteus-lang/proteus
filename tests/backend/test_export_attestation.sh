#!/bin/sh
# =======================================================================
# E2E Test Suite: Proof-Carrying ABI Attestation Manifest &
# Offline Verifier (Issue #1328)
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
SRC="examples/export/discount_rules.scm"
TMP_DIR="$(mktemp -d /tmp/proteus_att_1328.XXXXXX)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

mkdir -p "$TMP_DIR/clib" "$TMP_DIR/shared" "$TMP_DIR/obj" "$TMP_DIR/wasmc" "$TMP_DIR/wasm" \
         "$TMP_DIR/r1" "$TMP_DIR/r2" "$TMP_DIR/tamper" "$TMP_DIR/neg"

echo "=== [1/6] Emit & verify attestation across all 5 export targets ==="
"$PROTEUS" export --target=c-lib --self-sast --verify-proofs --emit-attestation \
  --module-name discount -o "$TMP_DIR/clib/libdiscount" "$SRC"
"$PROTEUS" verify-attestation \
  "$TMP_DIR/clib/libdiscount.c" "$TMP_DIR/clib/discount.proteus-attestation.json"

"$PROTEUS" export --target=shared --target-os=linux --self-sast --verify-proofs --emit-attestation \
  --module-name discount -o "$TMP_DIR/shared/libdiscount.so" "$SRC"
"$PROTEUS" verify-attestation \
  "$TMP_DIR/shared/libdiscount.so" "$TMP_DIR/shared/discount.proteus-attestation.json"

cat > "$TMP_DIR/obj/mode2_mod.scm" << 'EOF'
(define-export (add-vals (a i64) (b i64)) -> i64
  (+ a b))
EOF
"$PROTEUS" export --target=obj --self-sast --verify-proofs --emit-attestation \
  --module-name m2obj -o "$TMP_DIR/obj/m2obj.o" "$TMP_DIR/obj/mode2_mod.scm"
"$PROTEUS" verify-attestation \
  "$TMP_DIR/obj/m2obj.o" "$TMP_DIR/obj/m2obj.proteus-attestation.json"

"$PROTEUS" export --target=wasm-via-c --self-sast --verify-proofs --emit-attestation \
  --module-name discount -o "$TMP_DIR/wasmc/discount.wasm" "$SRC"
"$PROTEUS" verify-attestation \
  "$TMP_DIR/wasmc/discount.wasm" "$TMP_DIR/wasmc/discount.proteus-attestation.json"

"$PROTEUS" export --target=wasm --self-sast --verify-proofs --emit-attestation \
  --module-name discount -o "$TMP_DIR/wasm/discount.wasm" "$SRC"
"$PROTEUS" verify-attestation \
  "$TMP_DIR/wasm/discount.wasm" "$TMP_DIR/wasm/discount.proteus-attestation.json"

python3 - "$TMP_DIR" << 'EOF'
import json, pathlib, sys
tmp = pathlib.Path(sys.argv[1])
manifests = [
    tmp / "clib/discount.proteus-attestation.json",
    tmp / "shared/discount.proteus-attestation.json",
    tmp / "obj/m2obj.proteus-attestation.json",
    tmp / "wasmc/discount.proteus-attestation.json",
    tmp / "wasm/discount.proteus-attestation.json",
]
pco_keys = [
    "c99_bce", "forged_seals", "fuel_elided", "pco_alias", "pco_bce",
    "pco_fuel", "pco_meets", "proof_errors", "scheme_bce", "theorem_erased",
    "theorem_proved", "total_proved",
]
for mp in manifests:
    raw = mp.read_text(encoding="utf-8")
    assert str(tmp) not in raw, f"absolute temp path leaked into {mp}"
    assert "/workspace/" not in raw, f"workspace path leaked into {mp}"
    doc = json.loads(raw)
    assert list(doc.keys()) == sorted(doc.keys()), f"top-level keys not sorted in {mp}"
    assert doc["schemaVersion"] == "1.0"
    assert doc["predicateType"] == "https://proteus.dev/attestation/abi/v1"
    assert doc["sast"]["enabled"] is True
    assert doc["sast"]["violations"] == 0
    assert "builtin-core" in doc["sast"]["rule_packs"]
    assert list(doc["pco"].keys()) == pco_keys, f"pco keys mismatch in {mp}: {list(doc['pco'].keys())}"
    assert doc["pco"]["proof_errors"] == 0
    assert doc["pco"]["forged_seals"] == 0
    assert "/" not in doc["artifact"]["name"], f"artifact.name must be basename in {mp}"
print("  [PASS] All 5 target manifests verified (schema, key order, 12 PCO fields, no host paths)")
EOF

echo "=== [2/6] Reproducible deterministic emission (2 independent builds) ==="
"$PROTEUS" export --target=shared --target-os=linux --self-sast --verify-proofs --emit-attestation \
  --module-name discount -o "$TMP_DIR/r1/libdiscount.so" "$SRC"
"$PROTEUS" export --target=shared --target-os=linux --self-sast --verify-proofs --emit-attestation \
  --module-name discount -o "$TMP_DIR/r2/libdiscount.so" "$SRC"
cmp "$TMP_DIR/r1/discount.proteus-attestation.json" "$TMP_DIR/r2/discount.proteus-attestation.json"
echo "  [PASS] Identical inputs produced byte-for-byte identical manifests"

echo "=== [3/6] Binary 1-byte tamper & manifest policy tamper rejection ==="
cp "$TMP_DIR/shared/libdiscount.so" "$TMP_DIR/tamper/libdiscount.so"
python3 - "$TMP_DIR/tamper/libdiscount.so" << 'EOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
data = bytearray(p.read_bytes())
data[-1] ^= 0x01
p.write_bytes(data)
EOF
if "$PROTEUS" verify-attestation "$TMP_DIR/tamper/libdiscount.so" "$TMP_DIR/shared/discount.proteus-attestation.json" 2>"$TMP_DIR/tamper/err.txt"; then
  echo "FAIL: tampered binary was accepted" >&2
  exit 1
fi
grep -q "SHA-256" "$TMP_DIR/tamper/err.txt"

python3 - "$TMP_DIR/shared/discount.proteus-attestation.json" "$TMP_DIR/tamper" << 'EOF'
import json, pathlib, sys
src = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
out = pathlib.Path(sys.argv[2])
cases = [
    ("viol", lambda d: d["sast"].__setitem__("violations", 1)),
    ("sast_off", lambda d: d["sast"].__setitem__("enabled", False)),
    ("proof_err", lambda d: d["pco"].__setitem__("proof_errors", 1)),
    ("forged", lambda d: d["pco"].__setitem__("forged_seals", 1)),
    ("bad_sym", lambda d: d["exports"][0].__setitem__("c_name", "discount_nonexistent_fn")),
]
for name, mutate in cases:
    d = json.loads(json.dumps(src))
    mutate(d)
    (out / f"{name}.json").write_text(json.dumps(d, sort_keys=True, indent=2) + "\n", encoding="utf-8")
EOF
for c in viol sast_off proof_err forged bad_sym; do
  if "$PROTEUS" verify-attestation "$TMP_DIR/shared/libdiscount.so" "$TMP_DIR/tamper/$c.json" 2>/dev/null; then
    echo "FAIL: tampered manifest '$c' was accepted" >&2
    exit 1
  fi
done
echo "  [PASS] Binary tamper and all 5 manifest policy tampers rejected Fail-Closed"

echo "=== [4/6] Fail-Closed emission refusal (SAST disabled & SAST violation) ==="
if "$PROTEUS" export --target=shared --target-os=linux --emit-attestation \
  --module-name discount -o "$TMP_DIR/neg/no_sast.so" "$SRC" 2>"$TMP_DIR/neg/e1.txt"; then
  echo "FAIL: --emit-attestation without --self-sast must fail" >&2
  exit 1
fi
test ! -e "$TMP_DIR/neg/discount.proteus-attestation.json"

cat > "$TMP_DIR/neg/sast_bad.scm" << 'EOF'
(define-export (bad-fn (x i64)) -> i64
  (set! x (+ x 1))
  x)
EOF
if "$PROTEUS" export --target=shared --target-os=linux --self-sast --emit-attestation \
  --module-name badmod -o "$TMP_DIR/neg/badmod.so" "$TMP_DIR/neg/sast_bad.scm" 2>"$TMP_DIR/neg/e2.txt"; then
  echo "FAIL: --emit-attestation with SAST violation must fail" >&2
  exit 1
fi
test ! -e "$TMP_DIR/neg/badmod.proteus-attestation.json"
echo "  [PASS] SAST disabled & SAST violation emission refused Fail-Closed"

echo "=== [5/6] Fail-Closed forged seal refusal (PROOF-CWE-807) ==="
cat > "$TMP_DIR/neg/forged_seal_4.scm" << 'EOF'
(define-export (forged-fn (x i64)) -> i64
  (%proof-seal fake-cap (:bounds-checked) x))
EOF
if timeout 15 "$PROTEUS" export --target=c-lib --self-sast --verify-proofs --emit-attestation \
  --module-name forgedmod4 -o "$TMP_DIR/neg/forgedmod4" "$TMP_DIR/neg/forged_seal_4.scm" 2>"$TMP_DIR/neg/e3a.txt"; then
  echo "FAIL: 4-element forged %proof-seal must fail closed" >&2
  exit 1
fi
grep -q "PROOF-CWE-807\|CWE-807" "$TMP_DIR/neg/e3a.txt"
test ! -e "$TMP_DIR/neg/forgedmod4.proteus-attestation.json"

cat > "$TMP_DIR/neg/forged_seal_3.scm" << 'EOF'
(define-export (forged-fn (x i64)) -> i64
  (%proof-seal :bounds-checked x))
EOF
if timeout 15 "$PROTEUS" export --target=c-lib --self-sast --verify-proofs --emit-attestation \
  --module-name forgedmod3 -o "$TMP_DIR/neg/forgedmod3" "$TMP_DIR/neg/forged_seal_3.scm" 2>"$TMP_DIR/neg/e3b.txt"; then
  echo "FAIL: 3-element malformed forged %proof-seal must fail closed" >&2
  exit 1
fi
grep -q "PROOF-CWE-807\|CWE-807" "$TMP_DIR/neg/e3b.txt"
test ! -e "$TMP_DIR/neg/forgedmod3.proteus-attestation.json"
echo "  [PASS] Forged %proof-seal (4-arg & malformed 3-arg) rejected Fail-Closed (PROOF-CWE-807)"

echo "=== [6/6] CWE-22 path traversal rejection ==="
if "$PROTEUS" export --target=c-lib --self-sast --emit-attestation \
  --attestation-out="$TMP_DIR/../escape_1328.json" \
  --module-name discount -o "$TMP_DIR/neg/ok" "$SRC" 2>"$TMP_DIR/neg/e4.txt"; then
  echo "FAIL: CWE-22 --attestation-out traversal must fail" >&2
  exit 1
fi
grep -q "CWE-22" "$TMP_DIR/neg/e4.txt"
test ! -e "$TMP_DIR/../escape_1328.json"

if "$PROTEUS" verify-attestation "$TMP_DIR/../nonexistent" "$TMP_DIR/shared/discount.proteus-attestation.json" 2>"$TMP_DIR/neg/e5.txt"; then
  echo "FAIL: CWE-22 verify-attestation traversal must fail" >&2
  exit 1
fi
grep -q "CWE-22" "$TMP_DIR/neg/e5.txt"
echo "  [PASS] CWE-22 traversal rejected Fail-Closed"

echo "PASS: test_export_attestation (all 6 groups verified)"
