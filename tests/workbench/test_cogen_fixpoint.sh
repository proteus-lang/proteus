#!/usr/bin/env bash
# =======================================================================
# Unified Zero-Gauche Direct Cogen Multilang Fixpoint & Oracle CI Gate
# Issue #1369: make test_cogen_fixpoint
#   1. Zero-Gauche pre-expanded Quadruple Oracle (19 cases) & Case-C suite
#   2. Native AOT (bin/proteus-boot) parity cross-check on oracle expressions
#   3. Scheme self-regeneration 2-pass ELF64 SHA-256 bit-identity (6 programs)
#   4. Second-language Mini-C fixpoint suite (6 programs + 2-pass SHA-256)
# All artifacts strictly isolated under build/tests/test_cogen_fixpoint/.
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

WORK="build/tests/test_cogen_fixpoint"
rm -rf "$WORK"
mkdir -p "$WORK/oracle" "$WORK/aot_parity" "$WORK/scheme_self_regen"

START_NS="$(date +%s%N)"

for bin in ./bin/proteus-boot ./bin/proteus-vm ./bin/proteus ./bin/proteus-cogen; do
  if [ ! -x "$bin" ]; then
    echo "FAIL: missing required executable $bin" >&2
    exit 1
  fi
done

echo "=== [test_cogen_fixpoint] 1/4: Zero-Gauche Quadruple Oracle (19 cases) & Case-C ==="
cat \
  src/core/helpers.scm \
  src/core/diagnostic.scm \
  src/core/primitives.scm \
  src/lir/lir_program_accessors.scm \
  src/lir/lir_inline_asm.scm \
  src/lir/lir_op_meta.scm \
  src/lir/lir_semantics.scm \
  src/core/nanopass_meta.scm \
  src/core/nanopass_meta_extra.scm \
  src/core/nanopass.scm \
  src/core/verifier.scm \
  lib/proteus/axiom/diff_logic.scm \
  lib/proteus/axiom/tactics.scm \
  src/axiom/equiv/obs_spec.scm \
  src/axiom/equiv/normalize.scm \
  src/axiom/equiv/lrat_checker.scm \
  src/axiom/equiv/bv_search.scm \
  src/axiom/equiv/bv_solver.scm \
  src/axiom/equiv/symexec.scm \
  src/axiom/equiv/simulation.scm \
  src/axiom/equiv/security_check.scm \
  src/axiom/equiv/kernel.scm \
  src/axiom/equiv/audit.scm \
  src/axiom/equiv/patch_apply.scm \
  src/axiom/typed_lir.scm \
  src/axiom/proof_verifier.scm \
  src/core/dataflow.scm \
  src/core/binding.scm \
  src/core/scope.scm \
  src/core/eval_in_language.scm \
  src/core/value_repr.scm \
  src/workbench/frame.scm \
  src/workbench/value_tagging.scm \
  src/workbench/nan_boxing.scm \
  src/workbench/cogen.scm \
  src/workbench/cogen_meta_gen.scm \
  src/lir/128b_hot_cold_split.scm \
  src/lir/130_lir.scm \
  src/lir/131_lir_safepoint.scm \
  src/vm/lir_interpreter.scm \
  src/jit/core/delimcc.scm \
  src/jit/tracer/tracer.scm \
  src/jit/core/annotations.scm \
  src/jit/tracer/auto_instrument.scm \
  src/jit/optimizer/pe.scm \
  src/jit/optimizer/virtuals.scm \
  src/jit/runtime/deopt.scm \
  src/jit/runtime/jit_buffer.scm \
  src/jit/bridge/to_lir.scm \
  src/workbench/scheme_interp.scm \
  src/jit/case_b_eval.scm \
  tests/passes/common.scm \
  > "$WORK/oracle/base.scm"

./bin/proteus-boot --expand-dsl "$WORK/oracle/base.scm" -o "$WORK/oracle/base_exp.scm"
./bin/proteus-vm -l "$WORK/oracle/base_exp.scm" tests/workbench/test_quadruple_futamura_oracle.scm
./bin/proteus-vm -l "$WORK/oracle/base_exp.scm" tests/workbench/test_case_c_offline_futamura_cogen.scm

echo "=== [test_cogen_fixpoint] 2/4: Native AOT (bin/proteus-boot) Parity Cross-Check ==="
check_aot_case() {
  local name="$1"
  local expr="$2"
  local expected="$3"
  local src="$WORK/aot_parity/${name}.scm"
  local exe="$WORK/aot_parity/${name}.elf"
  local pure_expr
  pure_expr="$(printf '%s' "$expr" | sed -E 's/\(stage-(now|later) ([^()]+|\([^()]*\))\)/\2/g')"
  cat > "$src" <<EOF
(display ${pure_expr})
(newline)
EOF
  ./bin/proteus-boot --target=elf "$src" -o "$exe" >/dev/null
  local got
  got="$("$exe")"
  if [ "$got" != "$expected" ]; then
    echo "FAIL: AOT parity $name got='$got' expected='$expected'" >&2
    exit 1
  fi
  echo "  [PASS] AOT parity $name => $got"
}

check_aot_case aot_1_12_closure   '(let ((make-adder (lambda (k) (lambda (x) (+ x k))))) ((make-adder 10) 32))' '42'
check_aot_case aot_1_13_gcd       '(letrec ((gcd (lambda (a b) (if (= b 0) a (gcd b (modulo a b)))))) (gcd 48 18))' '6'
check_aot_case aot_1_14_neg_div   '(let ((a -25) (b 4)) (+ (* (quotient a b) 10) (+ (remainder a b) (modulo a b))))' '-58'
check_aot_case aot_1_16_cond_bool '(let ((a 7) (b -3)) (if (and (> a 0) (not (= b 0))) (if (or (< a 5) (> (- a b) 8)) (* a (- 0 b)) 1) -1))' '21'
check_aot_case aot_1_17_bitwise   '(let ((m (bitwise-ior (arithmetic-shift 3 4) 5))) (bitwise-xor (bitwise-and m 63) 15))' '58'
check_aot_case aot_1_18_mixed       '(let ((x 11)) (let* ((base (+ (* 3 7) 4)) (dyn x) (scaled (if (> base 20) (* dyn 2) dyn))) (+ scaled (quotient base 5))))' '27'
check_aot_case aot_1_20_let_closure '(let ((k 10)) (let ((adder (lambda (x) (+ x k)))) (adder 32)))' '42'
check_aot_case aot_1_22_shadow      '(let ((x 10)) ((lambda (x) (+ x 1)) 5))' '6'

echo "=== [test_cogen_fixpoint] 3/4: Scheme Self-Regeneration 2-Pass SHA-256 Fixpoint ==="
SR="$WORK/scheme_self_regen"
cp src/peg/grammars/scheme_s_expr.peg "$SR/scheme_s_expr.peg"
./bin/proteus-cogen --interpreter src/workbench/scheme_interp.scm --grammar "$SR/scheme_s_expr.peg" --output "$SR/scheme_c_1" --runtime-model tagging >/dev/null
./bin/proteus-cogen --interpreter src/workbench/scheme_interp.scm --grammar "$SR/scheme_s_expr.peg" --output "$SR/scheme_c_2" --runtime-model tagging >/dev/null
readelf -h "$SR/scheme_c_1" | grep -q "ELF64"
"$SR/scheme_c_1" --help >/dev/null

sc_sha1="$(sha256sum "$SR/scheme_c_1" | awk '{print $1}')"
sc_sha2="$(sha256sum "$SR/scheme_c_2" | awk '{print $1}')"
if [ "$sc_sha1" != "$sc_sha2" ] || ! cmp -s "$SR/scheme_c_1" "$SR/scheme_c_2"; then
  echo "FAIL: scheme_c self-regeneration is NOT bit-identical ($sc_sha1 != $sc_sha2)" >&2
  exit 1
fi
echo "  [PASS] scheme_c 2-pass ELF64 SHA-256 identical ($sc_sha1)"

check_scheme_guest() {
  local name="$1"
  local expr="$2"
  local expected="$3"
  local src="$SR/${name}.scm"
  local e1="$SR/${name}_1.elf"
  local e2="$SR/${name}_2.elf"
  local aot="$SR/${name}_aot.elf"
  printf '%s\n' "$expr" > "$src"
  "$SR/scheme_c_1" "$src" -o "$e1" >/dev/null
  "$SR/scheme_c_2" "$src" -o "$e2" >/dev/null
  readelf -h "$e1" | grep -q "ELF64"
  local g1 g2 out eval_out aot_out
  g1="$(sha256sum "$e1" | awk '{print $1}')"
  g2="$(sha256sum "$e2" | awk '{print $1}')"
  if [ "$g1" != "$g2" ] || ! cmp -s "$e1" "$e2"; then
    echo "FAIL: $name guest ELF not deterministic ($g1 != $g2)" >&2
    exit 1
  fi
  out="$("$e1")"
  eval_out="$("$SR/scheme_c_1" "$src" --target=eval)"
  if [ "$out" != "$expected" ] || [ "$eval_out" != "$expected" ]; then
    echo "FAIL: $name elf='$out' eval='$eval_out' expected='$expected'" >&2
    exit 1
  fi
  printf '(display %s)(newline)\n' "$expr" > "$SR/${name}_aot.scm"
  ./bin/proteus-boot --target=elf "$SR/${name}_aot.scm" -o "$aot" >/dev/null
  aot_out="$("$aot")"
  if [ "$aot_out" != "$expected" ]; then
    echo "FAIL: $name AOT='$aot_out' expected='$expected'" >&2
    exit 1
  fi
  echo "  [PASS] $name => $out (scheme_c == eval == AOT, SHA-256=${g1:0:12}...)"
}

check_scheme_guest s1_arith_let      '(let ((a (+ 10 5))) (* a 2))' '30'
check_scheme_guest s2_nested_branch  '(let ((x 14)) (if (> x 10) (if (< x 20) (+ (* x 3) 1) 0) -1))' '43'
check_scheme_guest s3_let_star_seq   '(let* ((a 7) (b (+ a 8)) (c (* b 2))) (- c a))' '23'
check_scheme_guest s4_neg_zero       '(let ((z 0) (n -19)) (+ (* z 999) (- 0 n)))' '19'
check_scheme_guest s5_bool_cond      '(let ((a 7) (b -3)) (if (and (> a 0) (not (= b 0))) (if (or (< a 5) (> (- a b) 8)) (* a (- 0 b)) 1) -1))' '21'
check_scheme_guest s6_multi_let_neg  '(let ((x -9) (y 4)) (if (< x 0) (- 0 (* x y)) (+ x y)))' '36'

echo "=== [test_cogen_fixpoint] 4/4: Second-Language (Mini-C) Fixpoint Suite ==="
bash tests/workbench/test_cogen_second_lang_fixpoint.sh

END_NS="$(date +%s%N)"
ELAPSED_MS=$(( (END_NS - START_NS) / 1000000 ))
echo "[PASS] test_cogen_fixpoint completed in ${ELAPSED_MS} ms (Zero-Gauche, isolated under $WORK)"
