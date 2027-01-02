#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT_DIR"

RUNNER="build/test_c99_stage_poly_ctfe_and_cogen_runner.scm"
PROTEUS_CC="${PROTEUS_CC:-$ROOT_DIR/bin/proteus-cc}"
PROTEUS_BOOT="${PROTEUS_BOOT:-$ROOT_DIR/bin/proteus-boot}"
OUT_DIR="$(mktemp -d /tmp/proteus_c99_stage_poly.XXXXXX)"
cleanup() { rm -rf "$OUT_DIR"; }
trap cleanup EXIT

echo "=== [1/2] Running Scheme Unit + Now vs 2nd-Futamura VM Oracle ==="
if [ -n "${RUN_SCHEME:-}" ]; then
  CSP_OUT_DIR="$OUT_DIR" eval "$RUN_SCHEME \"$RUNNER\""
elif [ -x "$ROOT_DIR/bin/proteus-cng" ]; then
  CSP_OUT_DIR="$OUT_DIR" "$ROOT_DIR/bin/proteus-cng" "$RUNNER"
else
  CSP_OUT_DIR="$OUT_DIR" "$ROOT_DIR/bin/proteus" "$RUNNER"
fi

echo "=== [2/2] Running 4-Way Native E2E Oracle (Now == 2nd-Proj ELF == proteus-cc == gcc) ==="
pass=0
fail=0
for cfile in "$OUT_DIR"/*.c; do
  base="$(basename "$cfile" .c)"
  exp="$(cat "$OUT_DIR/${base}.expected")"
  sfile="$OUT_DIR/${base}.s"
  ofile="$OUT_DIR/${base}.o"
  elf_2nd="$OUT_DIR/${base}_2nd"
  elf_cc="$OUT_DIR/${base}_cc"
  elf_gcc="$OUT_DIR/${base}_gcc"

  # 2nd-Futamura Derived Compiler ELF (assembled by built-in proteus-boot --as)
  "$PROTEUS_BOOT" --as --64 "$sfile" -o "$ofile"
  gcc -no-pie "$ofile" -o "$elf_2nd"
  set +e
  "$elf_2nd" >/dev/null 2>&1; rc_2nd=$?
  set -e

  # Production bin/proteus-cc -O2 ELF
  "$PROTEUS_CC" -std=c99 -O2 "$cfile" -o "$elf_cc"
  set +e
  "$elf_cc" >/dev/null 2>&1; rc_cc=$?
  set -e

  # Host gcc -std=c99 -O2 ELF
  gcc -std=c99 -O2 "$cfile" -o "$elf_gcc"
  set +e
  "$elf_gcc" >/dev/null 2>&1; rc_gcc=$?
  set -e

  if [ "$exp" = "$rc_2nd" ] && [ "$exp" = "$rc_cc" ] && [ "$exp" = "$rc_gcc" ]; then
    echo "  [PASS] 4-way $base (now=$exp, 2nd=$rc_2nd, proteus-cc=$rc_cc, gcc=$rc_gcc)"
    pass=$((pass + 1))
  else
    echo "  [FAIL] 4-way $base (now=$exp, 2nd=$rc_2nd, proteus-cc=$rc_cc, gcc=$rc_gcc)"
    fail=$((fail + 1))
  fi
done

echo "=== 4-Way Oracle Summary: $pass passed, $fail failed ==="
[ "$fail" -eq 0 ]
