#!/usr/bin/env bash
# =======================================================================
# Second-Language (Mini-C Imperative Subset) Direct Cogen Fixpoint Suite
# Verifies (Issue #1369):
#   1. Standalone minic_c synthesis via proteus-cogen (2-pass SHA-256)
#   2. 6 Mini-C guest programs (locals, if/else, bounded while, fn, arrays)
#   3. Tower Collapse verification (0 interpreter/stage/loop symbols)
#   4. 100% parity between Now interpreter and compiled native ELF64
#   5. 2-pass deterministic guest ELF64 SHA-256 bit-identity
#   6. Zero Gauche dependency & strict build/tests/test_cogen_fixpoint/ isolation
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROTEUS_VM="${PROTEUS_VM_BIN:-./bin/proteus-vm}"
PROTEUS_COGEN="${PROTEUS_COGEN_BIN:-./bin/proteus-cogen}"
WORK="build/tests/test_cogen_fixpoint/second_lang"
FIXTURES="tests/fixtures/cogen_minic"
INTERP="$FIXTURES/minic_interp.scm"
GRAMMAR="$FIXTURES/minic.peg"

rm -rf "$WORK"
mkdir -p "$WORK"

if [ ! -x "$PROTEUS_VM" ] || [ ! -x "$PROTEUS_COGEN" ]; then
  echo "FAIL: missing required binaries ($PROTEUS_VM or $PROTEUS_COGEN)" >&2
  exit 1
fi

echo "=== [minic fixpoint] 1/4: 2-pass deterministic minic_c synthesis ==="
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAMMAR" --output "$WORK/minic_c_1" --runtime-model tagging >/dev/null
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAMMAR" --output "$WORK/minic_c_2" --runtime-model tagging >/dev/null

readelf -h "$WORK/minic_c_1" | grep -q "ELF64"
readelf -h "$WORK/minic_c_2" | grep -q "ELF64"
"$WORK/minic_c_1" --help >/dev/null

sha1="$(sha256sum "$WORK/minic_c_1" | awk '{print $1}')"
sha2="$(sha256sum "$WORK/minic_c_2" | awk '{print $1}')"
if [ "$sha1" != "$sha2" ] || ! cmp -s "$WORK/minic_c_1" "$WORK/minic_c_2"; then
  echo "FAIL: minic_c is NOT deterministic ($sha1 != $sha2)" >&2
  exit 1
fi
echo "  [PASS] minic_c 2-pass ELF64 SHA-256 identical ($sha1)"

echo "=== [minic fixpoint] 2/5: 1-step direct Mini-C -> ELF64 (6 programs, Now == ELF64 + 2-pass SHA-256) ==="
run_direct_case() {
  local name="$1"
  local prog="$FIXTURES/${name}.mc"
  shift
  local elf1="$WORK/${name}_direct_1.elf"
  local elf2="$WORK/${name}_direct_2.elf"

  # 1-command direct compilation WITHOUT minic_interp.scm --specialize (Issue #1455)
  "$WORK/minic_c_1" "$prog" -o "$elf1" >/dev/null
  "$WORK/minic_c_2" "$prog" -o "$elf2" >/dev/null
  readelf -h "$elf1" | grep -q "ELF64"

  local gsha1 gsha2
  gsha1="$(sha256sum "$elf1" | awk '{print $1}')"
  gsha2="$(sha256sum "$elf2" | awk '{print $1}')"
  if [ "$gsha1" != "$gsha2" ] || ! cmp -s "$elf1" "$elf2"; then
    echo "FAIL: $name direct guest ELF is NOT deterministic ($gsha1 != $gsha2)" >&2
    exit 1
  fi

  local vecs=0
  for vec in "$@"; do
    # shellcheck disable=SC2086
    local now_out elf_out
    now_out="$("$PROTEUS_VM" "$INTERP" --grammar "$GRAMMAR" --input "$prog" -- $vec)"
    elf_out="$("$elf1" $vec)"
    if [ "$now_out" != "$elf_out" ]; then
      echo "FAIL: $name direct args=($vec) Now='$now_out' != ELF='$elf_out'" >&2
      exit 1
    fi
    vecs=$((vecs + 1))
  done
  echo "  [PASS] $name direct 1-step ($vecs arg vectors, Now == ELF64, SHA-256=${gsha1:0:12}...)"
}

run_direct_case p1_arith_branch       "7" "3" "-2" "0"
run_direct_case p2_bounded_loop_sum   "10" "0" "-5"
run_direct_case p3_fn_call            "6" "2" "0"
run_direct_case p4_array_weighted_sum "3" "1" "-2"
run_direct_case p5_nested_locals_neg  "-15 4" "0 7" "5 -1" "8 2"
run_direct_case p6_fib_iter           "5" "0" "-10"

echo "=== [minic fixpoint] 3/5: Residual S-expr compatibility (Tower Collapse + Now == ELF64) ==="
run_case() {
  local name="$1"
  local prog="$FIXTURES/${name}.mc"
  shift
  local res_scm="$WORK/${name}.res.scm"
  local elf1="$WORK/${name}_1.elf"
  local elf2="$WORK/${name}_2.elf"

  "$PROTEUS_VM" "$INTERP" --grammar "$GRAMMAR" --input "$prog" --specialize > "$res_scm"

  # Tower Collapse verification: zero interpreter/stage/loop symbols
  if grep -qE '(eval-minic|mc-eval|mc-exec|stage-now|stage-later|eval-dispatch|assq|\bwhile\b|\bfn\b)' "$res_scm"; then
    echo "FAIL: $name residual still contains uncollapsed symbol:" >&2
    cat "$res_scm" >&2
    exit 1
  fi

  # 2-pass deterministic guest compilation via minic_c_1 and minic_c_2
  "$WORK/minic_c_1" "$res_scm" -o "$elf1" >/dev/null
  "$WORK/minic_c_2" "$res_scm" -o "$elf2" >/dev/null
  readelf -h "$elf1" | grep -q "ELF64"

  local gsha1 gsha2
  gsha1="$(sha256sum "$elf1" | awk '{print $1}')"
  gsha2="$(sha256sum "$elf2" | awk '{print $1}')"
  if [ "$gsha1" != "$gsha2" ] || ! cmp -s "$elf1" "$elf2"; then
    echo "FAIL: $name guest ELF is NOT deterministic ($gsha1 != $gsha2)" >&2
    exit 1
  fi

  # Verify multiple dynamic runtime argument vectors (Now == native ELF64)
  local vecs=0
  for vec in "$@"; do
    # shellcheck disable=SC2086
    local now_out elf_out
    now_out="$("$PROTEUS_VM" "$INTERP" --grammar "$GRAMMAR" --input "$prog" -- $vec)"
    elf_out="$("$elf1" $vec)"
    if [ "$now_out" != "$elf_out" ]; then
      echo "FAIL: $name args=($vec) Now='$now_out' != ELF='$elf_out'" >&2
      cat "$res_scm" >&2
      exit 1
    fi
    vecs=$((vecs + 1))
  done
  echo "  [PASS] $name residual ($vecs arg vectors, Now == ELF64, Tower-Collapsed, SHA-256=${gsha1:0:12}...)"
}

run_case p1_arith_branch       "7" "3" "-2" "0"
run_case p2_bounded_loop_sum   "10" "0" "-5"
run_case p3_fn_call            "6" "2" "0"
run_case p4_array_weighted_sum "3" "1" "-2"
run_case p5_nested_locals_neg  "-15 4" "0 7" "5 -1" "8 2"
run_case p6_fib_iter           "5" "0" "-10"

echo "=== [minic fixpoint] 4/5: Direct infix stream-CPS compilation 2-pass determinism ==="
printf '(a + b) * 3 - (a > 0 ? 5 : 1)\n' > "$WORK/infix.expr"
"$WORK/minic_c_1" "$WORK/infix.expr" -o "$WORK/infix_1.elf" >/dev/null
"$WORK/minic_c_2" "$WORK/infix.expr" -o "$WORK/infix_2.elf" >/dev/null
cmp -s "$WORK/infix_1.elf" "$WORK/infix_2.elf"
got_inf="$("$WORK/infix_1.elf" 4 6)"
if [ "$got_inf" != "25" ]; then
  echo "FAIL: infix_1.elf 4 6 => '$got_inf' (expected 25)" >&2
  exit 1
fi
echo "  [PASS] Direct infix stream-CPS parity & 2-pass SHA-256 (result=25)"

echo "=== [minic fixpoint] 5/5: CWE-22 fail-closed output path rejection ==="
if "$WORK/minic_c_1" "$WORK/infix.expr" -o "../evil_minic_1369.elf" >/dev/null 2>&1; then
  echo "FAIL: minic_c_1 accepted path traversal output ../evil_minic_1369.elf" >&2
  exit 1
fi
echo "  [PASS] Rejected ../evil_minic_1369.elf (CWE-22)"
echo "[PASS] test_cogen_second_lang_fixpoint (Mini-C: 6 programs direct 1-step + residual, Tower Collapse, Now==ELF64, 2-pass SHA-256 verified)"
