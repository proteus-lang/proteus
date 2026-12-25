#!/usr/bin/env bash
# =======================================================================
# Issue #1242: Cross-Bootstrap Diverse Double-Compiling (DDC) Harness
# Executes build/c_driver_runner.scm on TWO independently compiled Gauche
# 0.9.15 interpreters:
#   Chain A: GCC-compiled       build/gauche_gcc_min/src/gosh
#   Chain B: proteus-cc-compiled build/gauche_gcc_min/src/gosh-proteus
# in completely isolated source/output directories (normalized via
# -ffile-prefix-map, CWE-494 mitigation) to build Lua 5.4.7 static ELF64
# via Pass 144 linker + musl-1.2.5. Asserts bit-exact SHA-256 identity
# across all 33 .o files and final ELF64 binaries, and executes the full
# official Lua 5.4.7 test suite (bwcoercion.lua + all.lua) on both ELFs.
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

echo "========================================================================"
echo " Gauche 0.9.15 Cross-Bootstrap DDC Harness (Issue #1242)"
echo " GCC gosh vs proteus-cc gosh -> Lua 5.4.7 static ELF64 Bit-Identity"
echo "========================================================================"

assert_sha256_equal() {
  local label="$1"
  local file_a="$2"
  local file_b="$3"
  local sha_a sha_b
  sha_a="$(sha256sum "$file_a" | awk '{print $1}')"
  sha_b="$(sha256sum "$file_b" | awk '{print $1}')"
  if [ "$sha_a" != "$sha_b" ]; then
    echo "  [FAIL] SHA-256 mismatch for $label!" >&2
    echo "         A ($file_a): $sha_a ($(stat -c%s "$file_a")B)" >&2
    echo "         B ($file_b): $sha_b ($(stat -c%s "$file_b")B)" >&2
    echo "         --- Forensic cmp -l (first 30 differing bytes) ---" >&2
    cmp -l "$file_a" "$file_b" | head -n 30 >&2 || true
    echo "         --- Forensic readelf -SW diff ---" >&2
    diff -u <(readelf -SW "$file_a" 2>/dev/null || true) <(readelf -SW "$file_b" 2>/dev/null || true) | head -n 40 >&2 || true
    exit 1
  fi
  echo "  [PASS] SHA-256 bit-identical ($sha_a): $label"
}

# -----------------------------------------------------------------------
# 1. Resolve Prerequisites (Fail-Closed)
# -----------------------------------------------------------------------
G_TOP_SRC="$ROOT_DIR/build/third_party/Gauche-0.9.15"
GOSH_GCC="$ROOT_DIR/build/gauche_gcc_min/src/gosh"
GOSH_PCC="$ROOT_DIR/build/gauche_gcc_min/src/gosh-proteus"
if [ -x "$ROOT_DIR/build/gauche_proteus_g3/src/gosh-proteus" ]; then
  GOSH_PCC="$ROOT_DIR/build/gauche_proteus_g3/src/gosh-proteus"
fi

if [ ! -f "$ROOT_DIR/build/c_driver_runner.scm" ]; then
  make -C "$ROOT_DIR" build/c_driver_runner.scm >/dev/null
fi
if [ ! -x "$GOSH_GCC" ]; then
  echo "ERROR: GCC-built gosh not found at $GOSH_GCC" >&2
  exit 1
fi
if [ ! -x "$GOSH_PCC" ]; then
  echo "ERROR: proteus-cc-built gosh not found at $GOSH_PCC; run 'make test_gauche_core_check' first." >&2
  exit 1
fi

MUSL_LIB_DIR="$ROOT_DIR/build/musl_build/obj/lib"
if [ ! -f "$MUSL_LIB_DIR/crt1.o" ] || [ ! -f "$MUSL_LIB_DIR/libc.a" ]; then
  echo "  [INFO] Building musl-1.2.5 crt1.o & libc.a via test_compile_musl.sh ..."
  USE_GOSH=1 bash "$ROOT_DIR/tests/c99/test_compile_musl.sh"
fi

LUA_SRC_ORIG="$ROOT_DIR/build/third_party/lua-5.4.7/src"
LUA_TESTS_ORIG="$ROOT_DIR/build/third_party/lua-5.4.7-tests"
if [ ! -f "$LUA_SRC_ORIG/lapi.c" ]; then
  echo "ERROR: Lua 5.4.7 sources missing at $LUA_SRC_ORIG" >&2
  exit 1
fi
if [ ! -f "$LUA_TESTS_ORIG/all.lua" ]; then
  echo "ERROR: Lua 5.4.7 test suite missing at $LUA_TESTS_ORIG" >&2
  exit 1
fi

GOSH_LIB_FLAG=(-ftest -I "$G_TOP_SRC/lib")
SCHEME_MODS=(-usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I "$ROOT_DIR")

JOBS="${JOBS:-4}"
[ "$JOBS" -lt 1 ] && JOBS=1
[ "$JOBS" -gt 8 ] && JOBS=8

DDC_TMP="$ROOT_DIR/build/gauche_g3_ddc_$$"
mkdir -p "$DDC_TMP/chain_a_gcc_gosh/lua_src_a" "$DDC_TMP/chain_a_gcc_gosh/obj" \
         "$DDC_TMP/chain_b_proteus_gosh/lua_src_b" "$DDC_TMP/chain_b_proteus_gosh/obj"
trap 'rm -rf "$DDC_TMP"' EXIT

cp -f "$LUA_SRC_ORIG"/*.c "$LUA_SRC_ORIG"/*.h "$DDC_TMP/chain_a_gcc_gosh/lua_src_a/"
cp -f "$LUA_SRC_ORIG"/*.c "$LUA_SRC_ORIG"/*.h "$DDC_TMP/chain_b_proteus_gosh/lua_src_b/"

LUA_TUS=(
  lapi lcode lctype ldebug ldo ldump lfunc lgc llex lmem
  lobject lopcodes lparser lstate lstring ltable ltm lundump lvm lzio
  lauxlib lbaselib lcorolib ldblib liolib lmathlib
  loadlib loslib lstrlib ltablib lutf8lib linit lua
)

# -----------------------------------------------------------------------
# 2. Helper: Compile 33 Lua TUs & Link Static ELF64 via Given gosh Binary
# -----------------------------------------------------------------------
run_ddc_chain() {
  local chain_name="$1"
  local gosh_bin="$2"
  local src_dir="$3"
  local obj_dir="$4"
  local out_bin="$5"
  local t0 t1 dt

  t0="$(date +%s)"
  local pids=()
  for ((s = 0; s < JOBS; s++)); do
    local shard_srcs=()
    for ((i = s; i < ${#LUA_TUS[@]}; i += JOBS)); do
      shard_srcs+=("$src_dir/${LUA_TUS[$i]}.c")
    done
    if [ "${#shard_srcs[@]}" -gt 0 ]; then
      local shard_scm="$obj_dir/shard_${s}.scm"
      sed '$d' "$ROOT_DIR/build/c_driver_runner.scm" > "$shard_scm"
      printf '(begin\n  (c-driver-main '\''("-fno-pie" "-DLUA_USE_POSIX" "-O2" "-ffile-prefix-map=%s=lua_g3_ddc_src" "-I" "%s" "-c" "-o" "%s"' \
        "$src_dir" "$src_dir" "$obj_dir/" >> "$shard_scm"
      for src in "${shard_srcs[@]}"; do
        printf ' "%s"' "$src" >> "$shard_scm"
      done
      printf '))\n  (exit 0))\n' >> "$shard_scm"
      (
        "$gosh_bin" "${GOSH_LIB_FLAG[@]}" "${SCHEME_MODS[@]}" "$shard_scm"
      ) > "$obj_dir/shard_${s}.log" 2>&1 &
      pids+=("$!")
    fi
  done

  for idx in "${!pids[@]}"; do
    if ! wait "${pids[$idx]}"; then
      echo "ERROR: $chain_name shard $idx failed:" >&2
      cat "$obj_dir/shard_${idx}.log" >&2 || true
      exit 1
    fi
  done

  local objs=()
  for tu in "${LUA_TUS[@]}"; do
    objs+=("$obj_dir/${tu}.o")
  done

  # Link statically via Pass 144 linker with stripped PATH (no host ld/cc/gcc)
  local nohost_bin="$obj_dir/nohostbin"
  mkdir -p "$nohost_bin"
  for tool in uname env sh bash cat rm mkdir chmod; do
    if command -v "$tool" >/dev/null 2>&1; then
      ln -sf "$(command -v "$tool")" "$nohost_bin/$tool"
    fi
  done

  PATH="$nohost_bin" "$gosh_bin" "${GOSH_LIB_FLAG[@]}" "${SCHEME_MODS[@]}" \
    "$ROOT_DIR/build/c_driver_runner.scm" -- \
    --linker=proteus -static -nostdlib \
    "$MUSL_LIB_DIR/crt1.o" "${objs[@]}" "$MUSL_LIB_DIR/libc.a" \
    -o "$out_bin" > "$obj_dir/link.log" 2>&1

  t1="$(date +%s)"
  dt=$((t1 - t0))
  echo "$dt"
}

echo "  [INFO] Chain A (GCC gosh):        $GOSH_GCC (JOBS=$JOBS)"
TIME_A="$(run_ddc_chain "Chain A (GCC gosh)" "$GOSH_GCC" \
  "$DDC_TMP/chain_a_gcc_gosh/lua_src_a" "$DDC_TMP/chain_a_gcc_gosh/obj" \
  "$DDC_TMP/chain_a_gcc_gosh/lua_from_gcc_gosh")"
echo "  [PASS] Chain A completed in ${TIME_A}s ($(stat -c%s "$DDC_TMP/chain_a_gcc_gosh/lua_from_gcc_gosh")B)"

echo "  [INFO] Chain B (proteus-cc gosh): $GOSH_PCC (JOBS=$JOBS)"
TIME_B="$(run_ddc_chain "Chain B (proteus-cc gosh)" "$GOSH_PCC" \
  "$DDC_TMP/chain_b_proteus_gosh/lua_src_b" "$DDC_TMP/chain_b_proteus_gosh/obj" \
  "$DDC_TMP/chain_b_proteus_gosh/lua_from_proteus_gosh")"
echo "  [PASS] Chain B completed in ${TIME_B}s ($(stat -c%s "$DDC_TMP/chain_b_proteus_gosh/lua_from_proteus_gosh")B)"

# -----------------------------------------------------------------------
# 3. Verify Bit-Exact SHA-256 Identity (33 .o files + Final ELF64)
# -----------------------------------------------------------------------
echo ""
echo "--- Verifying SHA-256 Bit-Identity (33 Lua .o + Final Static ELF64) ---"
for tu in "${LUA_TUS[@]}"; do
  assert_sha256_equal "Lua TU ${tu}.o" \
    "$DDC_TMP/chain_a_gcc_gosh/obj/${tu}.o" \
    "$DDC_TMP/chain_b_proteus_gosh/obj/${tu}.o"
done

LUA_BIN_A="$DDC_TMP/chain_a_gcc_gosh/lua_from_gcc_gosh"
LUA_BIN_B="$DDC_TMP/chain_b_proteus_gosh/lua_from_proteus_gosh"
assert_sha256_equal "Final Lua 5.4.7 static ELF64 (GCC gosh vs proteus-cc gosh)" "$LUA_BIN_A" "$LUA_BIN_B"
LUA_ELF_SHA="$(sha256sum "$LUA_BIN_A" | awk '{print $1}')"

# -----------------------------------------------------------------------
# 4. Run Official Lua 5.4.7 Test Suite on BOTH Built ELFs
# -----------------------------------------------------------------------
echo ""
echo "--- Verifying Official Lua 5.4.7 Test Suite on Both Built ELFs ---"
DET_INIT='_U=true; do local r=math.randomseed; math.randomseed=function(a,b) if a==nil then return r(12345678,87654321) else return r(a,b) end end end'
EXPECTED_MODULES=(
  main.lua gc.lua db.lua calls.lua tpack.lua attrib.lua gengc.lua
  locals.lua constructs.lua code.lua cstack.lua nextvar.lua pm.lua
  utf8.lua api.lua events.lua vararg.lua closure.lua coroutine.lua
  goto.lua errors.lua math.lua sort.lua bitwise.lua verybig.lua files.lua
)

run_lua_suite() {
  local label="$1"
  local lua_bin="$2"
  local workdir="$3"
  mkdir -p "$workdir"
  cp -r "$LUA_TESTS_ORIG/." "$workdir/"
  (
    cd "$workdir"
    timeout 30 "$lua_bin" bwcoercion.lua > "$workdir/bw.out" 2>&1
    timeout 120 "$lua_bin" -e "$DET_INIT" all.lua > "$workdir/all.out" 2>&1
  )
  for mod in "${EXPECTED_MODULES[@]}"; do
    if ! grep -q "FILE '${mod}'" "$workdir/all.out"; then
      echo "ERROR: [$label] Missing FILE '${mod}' in all.lua output!" >&2
      exit 1
    fi
  done
  if ! grep -q "final OK !!!" "$workdir/all.out" || ! grep -q ">>> closing state <<<" "$workdir/all.out"; then
    echo "ERROR: [$label] all.lua did not complete cleanly!" >&2
    tail -n 30 "$workdir/all.out" >&2
    exit 1
  fi
  echo "  [PASS] [$label] bwcoercion.lua + all.lua (26 modules, 'final OK !!!')"
}

run_lua_suite "lua_from_gcc_gosh" "$LUA_BIN_A" "$DDC_TMP/lua_test_a"
run_lua_suite "lua_from_proteus_gosh" "$LUA_BIN_B" "$DDC_TMP/lua_test_b"

echo "========================================================================"
echo " SUCCESS: Cross-Bootstrap DDC PASSED (Issue #1242)"
echo "   Chain A (GCC gosh):        ${TIME_A}s"
echo "   Chain B (proteus-cc gosh): ${TIME_B}s"
echo "   Lua 5.4.7 ELF64 SHA-256:   ${LUA_ELF_SHA}"
echo "   Lua Official Tests:        26/26 modules + bwcoercion.lua PASS (both)"
echo "========================================================================"
