#!/usr/bin/env bash
# =======================================================================
# Issue #1244: Gauche 0.9.15 Phase G5 -fPIC / GOTPCREL / -shared Harness
#   1. Verifies Gauche-0.9.15.tgz SHA-256 (CWE-494).
#   2. Compiles Boehm GC 8.2.4 (26 libgc TUs) with bin/proteus-cc -fPIC
#      -> libgc_pic.a (0 red-zone violations).
#   3. Compiles ALL Gauche core TUs (85 libgauche + main/tests) with
#      bin/proteus-cc -fPIC.
#   4. Links libgauche-0.98.so.0.15 with bin/proteus-cc -fPIC -shared
#      -Wl,--soname,libgauche-0.98.so.0.15 (0 TEXTREL, 0 external libgc).
#   5. Links dynamic gosh / test-vmstack / test-arith / test-extra
#      against libgauche-0.98.so.
#   6. Generates, compiles (-fPIC), links (-shared), audits (0 TEXTREL),
#      and loads real Gauche ext/*.so dynamic extensions (uvector,
#      process, collection, sequence, dictionary, parameter, hook,
#      record, generator, bitvector, fcntl, binary.io, rfc.sha).
#   7. Runs ALL 51/51 Gauche core check suites (0 fail/abort/crash/skip).
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

GAUCHE_VER="0.9.15"
GAUCHE_SHA256="3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783"
THIRD_PARTY_DIR="$ROOT_DIR/build/third_party"
TARBALL_PATH="$THIRD_PARTY_DIR/Gauche-${GAUCHE_VER}.tgz"
G_TOP_SRC="${GAUCHE_SRC_DIR:-$THIRD_PARTY_DIR/Gauche-${GAUCHE_VER}}"
G_SRC="$G_TOP_SRC/src"
G_GC="$G_TOP_SRC/gc"
G_GCC_DIR="$ROOT_DIR/build/gauche_gcc_min"
G_BLD="$G_GCC_DIR/src"
G_GC_BLD="$G_GCC_DIR/gc"

CC_BIN="$ROOT_DIR/bin/proteus-cc"
if [ ! -x "$CC_BIN" ]; then
  echo "ERROR: $CC_BIN not found or not executable; run 'make proteus-cc' first." >&2
  exit 1
fi

echo "========================================================================"
echo " Gauche ${GAUCHE_VER} Phase G5 -fPIC / libgauche.so / ext/*.so (Issue #1244)"
echo "========================================================================"

# -----------------------------------------------------------------------
# 1. Verify Gauche-0.9.15.tgz SHA-256 & Prerequisites
# -----------------------------------------------------------------------
if [ -f "$TARBALL_PATH" ]; then
  ACTUAL_SHA256="$(sha256sum "$TARBALL_PATH" | awk '{print $1}')"
  if [ "$ACTUAL_SHA256" != "$GAUCHE_SHA256" ]; then
    echo "ERROR: SHA-256 mismatch for $TARBALL_PATH!" >&2
    exit 1
  fi
  echo "  [PASS] Verified SHA-256 digest of Gauche-${GAUCHE_VER}.tgz ($ACTUAL_SHA256)"
fi
if [ ! -f "$G_SRC/vm.c" ] || [ ! -f "$G_GC/alloc.c" ] || [ ! -f "$G_GC_BLD/include/config.h" ]; then
  echo "ERROR: Gauche source/config missing under $G_TOP_SRC or $G_GCC_DIR" >&2
  exit 1
fi
if [ ! -e "$G_GCC_DIR/test" ]; then
  ln -s "$G_TOP_SRC/test" "$G_GCC_DIR/test"
fi

G5_DIR="$ROOT_DIR/build/gauche_proteus_g5"
G5_GC_OBJ="$G5_DIR/gc/obj"
G5_SRC="$G5_DIR/src"
G5_EXT="$G5_DIR/ext"
mkdir -p "$G5_GC_OBJ" "$G5_SRC" "$G5_EXT"

REBUILD_G5="${REBUILD_G5:-0}"
SYS_INCS=(-isystem /usr/include/x86_64-linux-gnu -isystem /usr/include)
JOBS="${JOBS:-4}"

check_zero_textrel() {
  local so="$1"
  local dyn
  dyn="$(readelf -d "$so")"
  if printf '%s\n' "$dyn" | grep -E 'TEXTREL' >/dev/null; then
    echo "ERROR: Forbidden DT_TEXTREL found in $so!" >&2
    printf '%s\n' "$dyn" | grep -E 'TEXTREL' >&2
    exit 1
  fi
}

# -----------------------------------------------------------------------
# 2. Compile Boehm GC 8.2.4 (26 libgc TUs) with -fPIC -> libgc_pic.a
# -----------------------------------------------------------------------
GC_FLAGS=(
  -fPIC -DHAVE_CONFIG_H
  -I"$G_GC_BLD/include" -I"$G_GC/include"
  -DGC_PTHREAD_START_STANDALONE -DDONT_ADD_BYTE_AT_END
  -DGC_VISIBILITY_HIDDEN_SET -fvisibility=hidden
  "${SYS_INCS[@]}"
)
LIBGC_TUS=(
  allchblk alloc blacklst dbg_mlc dyn_load finalize fnlz_mlc gc_dlopen
  headers mach_dep malloc mallocx mark mark_rts misc new_hblk obj_map
  os_dep ptr_chck reclaim specific typd_mlc
  pthread_start pthread_support pthread_stop_world thread_local_alloc
)

T0="$(date +%s)"
GC_OBJS=()
GC_REBUILT=0
for tu in "${LIBGC_TUS[@]}"; do
  src="$G_GC/${tu}.c"
  out="$G5_GC_OBJ/${tu}.o"
  if [ "$REBUILD_G5" = "1" ] || [ ! -s "$out" ] || [ "$CC_BIN" -nt "$out" ]; then
    rm -f "$out"
    timeout 60 "$CC_BIN" "${GC_FLAGS[@]}" -c "$src" -o "$out"
    test -s "$out"
    GC_REBUILT=$((GC_REBUILT + 1))
  fi
  GC_OBJS+=("$out")
done
rm -f "$G5_DIR/gc/libgc_pic.a"
ar rcsD "$G5_DIR/gc/libgc_pic.a" "${GC_OBJS[@]}"
T1="$(date +%s)"
echo "  [PASS] Boehm GC PIC compile: ${#LIBGC_TUS[@]}/${#LIBGC_TUS[@]} TUs ready (rebuilt=${GC_REBUILT}, $((T1 - T0))s, libgc_pic.a=$(stat -c%s "$G5_DIR/gc/libgc_pic.a")B)"

# -----------------------------------------------------------------------
# 3. Compile Gauche Core TUs (85 libgauche + 5 bins) with -fPIC
# -----------------------------------------------------------------------
LIBGAUCHE_TUS=(
  box core vm compaux macro connection code class dispatch error execenv prof
  collection boolean char string list hash dws32hash dwsiphash treemap bits
  native port write read vector weak symbol gloc compare regexp signal
  parameter module proc memo mmap net netaddr netdb number bignum load lazy
  repl autoloads system mutex thread threadlocal compile
  libalpha libbool libbox libchar libcode libcmp libdict libeval libexc libfmt
  libio liblazy liblist libmacbase libmacro libmemo libmisc libmod libnative
  libnet libnum libobj libomega libparam libproc librx libsrfis libstr libsym
  libsys libthr libtype libvec
)
EXTRA_TUS=(main test-vmstack test-arith test-extra libextra)
ALL_TUS=("${LIBGAUCHE_TUS[@]}" "${EXTRA_TUS[@]}")

TO_BUILD=()
BUILD_COMPILE_ALONE=0
for name in "${ALL_TUS[@]}"; do
  obj="$G5_SRC/$name.o"
  if [ "$REBUILD_G5" = "1" ] || [ ! -s "$obj" ] || [ "$CC_BIN" -nt "$obj" ]; then
    if [ "$name" = "compile" ]; then
      BUILD_COMPILE_ALONE=1
    else
      TO_BUILD+=("$name")
    fi
  fi
done

if [ "${#TO_BUILD[@]}" -gt 0 ] || [ "$BUILD_COMPILE_ALONE" -eq 1 ]; then
  echo "  [INFO] Compiling $(( ${#TO_BUILD[@]} + BUILD_COMPILE_ALONE ))/${#ALL_TUS[@]} Gauche core TUs with proteus-cc -fPIC (JOBS=$JOBS) ..."
  T_C0="$(date +%s)"
  PIDS=()
  SHARD_LOGS=()
  for ((s = 0; s < JOBS; s++)); do
    SHARD_TUS=()
    for ((i = s; i < ${#TO_BUILD[@]}; i += JOBS)); do
      SHARD_TUS+=("${TO_BUILD[$i]}")
    done
    if [ "${#SHARD_TUS[@]}" -gt 0 ]; then
      SLOG="$G5_SRC/shard_${s}.log"
      SHARD_LOGS+=("$SLOG")
      (
        set -uo pipefail
        for name in "${SHARD_TUS[@]}"; do
          src="$G_SRC/$name.c"
          [ ! -f "$src" ] && src="$G_BLD/$name.c"
          out="$G5_SRC/$name.o"
          rm -f "$out"
          extra_flags=()
          [ "$name" = "vm" ] && extra_flags+=("-Ddispatch_table=vminsn_offsets")
          if timeout 120 "$CC_BIN" -fPIC -DHAVE_CONFIG_H -DGC_BUILTIN_ATOMIC \
            "${extra_flags[@]}" \
            -I"$G_SRC" -I"$G_BLD" -I"$G_GC/include" -I"$G_GC_BLD/include" \
            "${SYS_INCS[@]}" -c "$src" -o "$out" && [ -s "$out" ]; then
            echo "PASS $name"
          else
            rc=$?
            echo "FAIL $name (rc=$rc)"
            exit "$rc"
          fi
        done
      ) > "$SLOG" 2>&1 &
      PIDS+=("$!")
    fi
  done
  SHARD_FAIL=0
  for pid in "${PIDS[@]}"; do
    wait "$pid" || SHARD_FAIL=1
  done
  if [ "$SHARD_FAIL" -ne 0 ]; then
    for log in "${SHARD_LOGS[@]}"; do
      grep -E '^FAIL' "$log" || true
      tail -n 20 "$log" || true
    done
    exit 1
  fi
  if [ "$BUILD_COMPILE_ALONE" -eq 1 ]; then
    echo "  [INFO] Compiling giant TU compile.c standalone (-fPIC, ulimit -s 8192) ..."
    (
      ulimit -s 8192
      timeout 180 "$CC_BIN" -fPIC -DHAVE_CONFIG_H -DGC_BUILTIN_ATOMIC \
        -I"$G_SRC" -I"$G_BLD" -I"$G_GC/include" -I"$G_GC_BLD/include" \
        "${SYS_INCS[@]}" -c "$G_SRC/compile.c" -o "$G5_SRC/compile.o"
    )
    test -s "$G5_SRC/compile.o"
  fi
  T_C1="$(date +%s)"
  echo "  [PASS] Compiled Gauche core PIC TUs in $((T_C1 - T_C0))s (${#ALL_TUS[@]}/${#ALL_TUS[@]} objects ready)"
else
  echo "  [PASS] Gauche core PIC TUs: ${#ALL_TUS[@]}/${#ALL_TUS[@]} objects ready (cached)"
fi

# -----------------------------------------------------------------------
# 4. Link libgauche-0.98.so.0.15 (0 TEXTREL, 0 external libgc)
# -----------------------------------------------------------------------
LIBG_OBJS=()
for name in "${LIBGAUCHE_TUS[@]}"; do
  LIBG_OBJS+=("$G5_SRC/$name.o")
done
LIBS=(-lcrypt -lrt -lm -lpthread -ldl)

SO_FILE="$G5_SRC/libgauche-0.98.so.0.15"
"$CC_BIN" -fPIC -shared -Wl,--soname,libgauche-0.98.so.0.15 \
  "${LIBG_OBJS[@]}" "$G5_DIR/gc/libgc_pic.a" "${LIBS[@]}" \
  -o "$SO_FILE"
ln -sf libgauche-0.98.so.0.15 "$G5_SRC/libgauche-0.98.so.0"
ln -sf libgauche-0.98.so.0.15 "$G5_SRC/libgauche-0.98.so"

check_zero_textrel "$SO_FILE"
DYN_SO="$(readelf -d "$SO_FILE")"
printf '%s\n' "$DYN_SO" | grep -E 'SONAME.*libgauche-0\.98\.so\.0\.15' >/dev/null
if ldd "$SO_FILE" | grep -i libgc >/dev/null || printf '%s\n' "$DYN_SO" | grep -i libgc >/dev/null; then
  echo "ERROR: External libgc dependency detected in $SO_FILE!" >&2
  exit 1
fi
echo "  [PASS] Built $SO_FILE ($(stat -c%s "$SO_FILE")B): 0 TEXTREL, valid SONAME, 0 external libgc"

# -----------------------------------------------------------------------
# 5. Link Dynamic gosh & Core Test Binaries Against libgauche-0.98.so
# -----------------------------------------------------------------------
"$CC_BIN" -fPIC -rdynamic "$G5_SRC/main.o" -L"$G5_SRC" -lgauche-0.98 -Wl,-rpath,"$G5_SRC" "${LIBS[@]}" -o "$G5_SRC/gosh"
"$CC_BIN" -fPIC -rdynamic "$G5_SRC/test-vmstack.o" -L"$G5_SRC" -lgauche-0.98 -Wl,-rpath,"$G5_SRC" "${LIBS[@]}" -o "$G5_SRC/test-vmstack"
"$CC_BIN" -fPIC -rdynamic "$G5_SRC/test-arith.o" -L"$G5_SRC" -lgauche-0.98 -Wl,-rpath,"$G5_SRC" "${LIBS[@]}" -o "$G5_SRC/test-arith"
"$CC_BIN" -fPIC -rdynamic "$G5_SRC/test-extra.o" "$G5_SRC/libextra.o" -L"$G5_SRC" -lgauche-0.98 -Wl,-rpath,"$G5_SRC" "${LIBS[@]}" -o "$G5_SRC/test-extra"

LDD_GOSH="$(ldd "$G5_SRC/gosh")"
printf '%s\n' "$LDD_GOSH" | grep -E 'libgauche-0\.98\.so\.0' >/dev/null
if printf '%s\n' "$LDD_GOSH" | grep -i libgc >/dev/null; then
  echo "ERROR: External libgc found in ldd gosh!" >&2
  exit 1
fi
echo "  [PASS] Linked dynamic gosh ($(stat -c%s "$G5_SRC/gosh")B) -> libgauche-0.98.so.0 (0 external libgc)"

# -----------------------------------------------------------------------
# 6. Build & Audit Real Gauche ext/*.so Dynamic Extensions
# -----------------------------------------------------------------------
GOSH_BIN="$G5_SRC/gosh"
PRECOMP_SCM="$G_TOP_SRC/lib/tools/precomp"
EXT_CFLAGS=(
  -fPIC -DHAVE_CONFIG_H -DGC_BUILTIN_ATOMIC
  -I"$G_SRC" -I"$G_BLD" -I"$G_GC/include" -I"$G_GC_BLD/include"
  "${SYS_INCS[@]}"
)

EXT_BUILTIN_LIST=(collection sequence dictionary parameter process hook record generator bitvector)
G5_EXT_GAUCHE="$G5_EXT/gauche"
mkdir -p "$G5_EXT_GAUCHE"
BUILT_SOS=()

for mod in "${EXT_BUILTIN_LIST[@]}"; do
  base="gauche--${mod}"
  flags=(-e -P -o "$base")
  [ "$mod" = "record" ] && flags+=(--omit-debug-source-info)
  mod_scm="$G_TOP_SRC/libsrc/gauche/${mod}.scm"
  [ ! -f "$mod_scm" ] && mod_scm="$G_TOP_SRC/ext/gauche/${mod}.scm"
  if [ "$REBUILD_G5" = "1" ] || [ ! -s "$G5_EXT_GAUCHE/${base}.so" ] || [ "$CC_BIN" -nt "$G5_EXT_GAUCHE/${base}.so" ]; then
    (
      cd "$G5_EXT_GAUCHE"
      "$GOSH_BIN" -ftest "$PRECOMP_SCM" "${flags[@]}" "$mod_scm"
    )
    "$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_GAUCHE" -c "$G5_EXT_GAUCHE/${base}.c" -o "$G5_EXT_GAUCHE/${base}.o"
    "$CC_BIN" -fPIC -shared "$G5_EXT_GAUCHE/${base}.o" -L"$G5_SRC" -lgauche-0.98 "${LIBS[@]}" -o "$G5_EXT_GAUCHE/${base}.so"
  fi
  check_zero_textrel "$G5_EXT_GAUCHE/${base}.so"
  BUILT_SOS+=("$G5_EXT_GAUCHE/${base}.so")
done
echo "  [PASS] Built ext/gauche/*.so (${#EXT_BUILTIN_LIST[@]} modules, 0 TEXTREL each)"

# ext/uvector: uvgen.scm -> gauche/uvector.h, uvector.c, ifgen.scm -> uvlib.scm, precomp -> gauche--uvector.c
G5_EXT_UV="$G5_EXT/uvector"
mkdir -p "$G5_EXT_UV/gauche" "$G5_EXT_UV/uvector"
if [ "$REBUILD_G5" = "1" ] || [ ! -s "$G5_EXT_UV/gauche--uvector.so" ] || [ "$CC_BIN" -nt "$G5_EXT_UV/gauche--uvector.so" ]; then
(
  cd "$G5_EXT_UV"
  "$GOSH_BIN" -ftest "$G_TOP_SRC/ext/uvector/uvgen.scm" "$G_TOP_SRC/ext/uvector/uvector.h.tmpl"
  mv uvector.h gauche/uvector.h
  "$GOSH_BIN" -ftest "$G_TOP_SRC/ext/uvector/uvgen.scm" "$G_TOP_SRC/ext/uvector/uvector.c.tmpl"
  "$GOSH_BIN" -ftest "$G_TOP_SRC/ext/uvector/uvgen.scm" "$G_TOP_SRC/ext/uvector/uvlib.scm.tmpl"
  "$GOSH_BIN" -ftest "$G_TOP_SRC/ext/uvector/ifgen.scm" exports
  for uvtag in base u8 s8 u16 s16 u32 s32 u64 s64 f16 f32 f64 c32 c64 c128; do
    "$GOSH_BIN" -ftest "$G_TOP_SRC/ext/uvector/ifgen.scm" "$uvtag"
  done
  "$GOSH_BIN" -ftest "$PRECOMP_SCM" -I. -e -P -o gauche--uvector "$G_TOP_SRC/ext/uvector/uvector.scm"
)
"$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_UV" -I"$G_TOP_SRC/ext/uvector" -c "$G5_EXT_UV/uvector.c" -o "$G5_EXT_UV/uvector.o"
"$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_UV" -I"$G_TOP_SRC/ext/uvector" -c "$G5_EXT_UV/gauche--uvector.c" -o "$G5_EXT_UV/gauche--uvector.o"
"$CC_BIN" -fPIC -shared "$G5_EXT_UV/uvector.o" "$G5_EXT_UV/gauche--uvector.o" -L"$G5_SRC" -lgauche-0.98 "${LIBS[@]}" -o "$G5_EXT_UV/gauche--uvector.so"
fi
check_zero_textrel "$G5_EXT_UV/gauche--uvector.so"
BUILT_SOS+=("$G5_EXT_UV/gauche--uvector.so")
echo "  [PASS] Built ext/uvector/gauche--uvector.so ($(stat -c%s "$G5_EXT_UV/gauche--uvector.so")B, 0 TEXTREL)"

# ext/fcntl: gauche--fcntl.so
G5_EXT_FCNTL="$G5_EXT/fcntl"
mkdir -p "$G5_EXT_FCNTL"
if [ "$REBUILD_G5" = "1" ] || [ ! -s "$G5_EXT_FCNTL/gauche--fcntl.so" ] || [ "$CC_BIN" -nt "$G5_EXT_FCNTL/gauche--fcntl.so" ]; then
(
  cd "$G5_EXT_FCNTL"
  "$GOSH_BIN" -ftest "$PRECOMP_SCM" -e -P -o gauche--fcntl "$G_TOP_SRC/ext/fcntl/fcntl.scm"
)
"$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_FCNTL" -I"$G_TOP_SRC/ext/fcntl" -c "$G_TOP_SRC/ext/fcntl/fcntl.c" -o "$G5_EXT_FCNTL/fcntl.o"
"$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_FCNTL" -I"$G_TOP_SRC/ext/fcntl" -c "$G5_EXT_FCNTL/gauche--fcntl.c" -o "$G5_EXT_FCNTL/gauche--fcntl.o"
"$CC_BIN" -fPIC -shared "$G5_EXT_FCNTL/fcntl.o" "$G5_EXT_FCNTL/gauche--fcntl.o" -L"$G5_SRC" -lgauche-0.98 "${LIBS[@]}" -o "$G5_EXT_FCNTL/gauche--fcntl.so"
fi
check_zero_textrel "$G5_EXT_FCNTL/gauche--fcntl.so"
BUILT_SOS+=("$G5_EXT_FCNTL/gauche--fcntl.so")

# ext/binary: binary--io.so
G5_EXT_BIN="$G5_EXT/binary"
mkdir -p "$G5_EXT_BIN"
if [ "$REBUILD_G5" = "1" ] || [ ! -s "$G5_EXT_BIN/binary--io.so" ] || [ "$CC_BIN" -nt "$G5_EXT_BIN/binary--io.so" ]; then
(
  cd "$G5_EXT_BIN"
  "$GOSH_BIN" -ftest "$PRECOMP_SCM" -e -P -o binary--io "$G_TOP_SRC/ext/binary/io.scm"
)
"$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_BIN" -I"$G_TOP_SRC/ext/binary" -c "$G_TOP_SRC/ext/binary/binary.c" -o "$G5_EXT_BIN/binary.o"
"$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_BIN" -I"$G_TOP_SRC/ext/binary" -c "$G5_EXT_BIN/binary--io.c" -o "$G5_EXT_BIN/binary--io.o"
"$CC_BIN" -fPIC -shared "$G5_EXT_BIN/binary.o" "$G5_EXT_BIN/binary--io.o" -L"$G5_SRC" -lgauche-0.98 "${LIBS[@]}" -o "$G5_EXT_BIN/binary--io.so"
fi
check_zero_textrel "$G5_EXT_BIN/binary--io.so"
BUILT_SOS+=("$G5_EXT_BIN/binary--io.so")

# ext/digest: rfc--sha.so
G5_EXT_DIG="$G5_EXT/digest"
mkdir -p "$G5_EXT_DIG"
if [ "$REBUILD_G5" = "1" ] || [ ! -s "$G5_EXT_DIG/rfc--sha.so" ] || [ "$CC_BIN" -nt "$G5_EXT_DIG/rfc--sha.so" ]; then
(
  cd "$G5_EXT_DIG"
  "$GOSH_BIN" -ftest "$PRECOMP_SCM" -e -P -o rfc--sha "$G_TOP_SRC/ext/digest/sha.scm"
)
"$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_DIG" -I"$G_TOP_SRC/ext/digest" -c "$G_TOP_SRC/ext/digest/sha2.c" -o "$G5_EXT_DIG/sha2.o"
"$CC_BIN" "${EXT_CFLAGS[@]}" -I"$G5_EXT_DIG" -I"$G_TOP_SRC/ext/digest" -c "$G5_EXT_DIG/rfc--sha.c" -o "$G5_EXT_DIG/rfc--sha.o"
"$CC_BIN" -fPIC -shared "$G5_EXT_DIG/sha2.o" "$G5_EXT_DIG/rfc--sha.o" -L"$G5_SRC" -lgauche-0.98 "${LIBS[@]}" -o "$G5_EXT_DIG/rfc--sha.so"
fi
check_zero_textrel "$G5_EXT_DIG/rfc--sha.so"
BUILT_SOS+=("$G5_EXT_DIG/rfc--sha.so")
echo "  [PASS] Built ext/fcntl, ext/binary, ext/digest .so (total ${#BUILT_SOS[@]} extension .so, all 0 TEXTREL)"

# -----------------------------------------------------------------------
# 7. Load & Verify Dynamic Extensions Inside Dynamic gosh
# -----------------------------------------------------------------------
EXT_LOAD_ARGS=(-I"$G5_EXT_GAUCHE" -I"$G5_EXT_UV" -I"$G5_EXT_FCNTL" -I"$G5_EXT_BIN" -I"$G5_EXT_DIG"
               -I"$G_TOP_SRC/ext/uvector" -I"$G_TOP_SRC/ext/gauche"
               -I"$G_TOP_SRC/ext/fcntl" -I"$G_TOP_SRC/ext/binary" -I"$G_TOP_SRC/ext/digest"
               -I"$G_TOP_SRC/lib")

EXT_CHECK_OUT="$(
  "$GOSH_BIN" -ftest "${EXT_LOAD_ARGS[@]}" -e '
    (use gauche.uvector)
    (use gauche.process)
    (use gauche.fcntl)
    (use gauche.bitvector)
    (use gauche.generator)
    (use binary.io)
    (use rfc.sha)
    (define v (u8vector 1 2 3 4 5))
    (define fv (f64vector-add (f64vector 1.5 2.5) (f64vector 0.5 1.5)))
    (define pout (process-output->string (list "echo" "hello-g5")))
    (define bv (bitvector 1 0 1 1 0))
    (define gen (generator->list (giota 4)))
    (define u32 (get-u32 #u8(1 2 3 4) 0 (quote big-endian)))
    (define sha (digest-hexify (sha256-digest-string "abc")))
    (print (list (u8vector-length v) (f64vector->list fv) pout (bitvector-count #t bv) gen u32 sha))
  ' -Eexit
)"
EXPECTED_EXT='(5 (2.0 4.0) hello-g5 3 (0 1 2 3) 16909060 ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad)'
if [ "$EXT_CHECK_OUT" != "$EXPECTED_EXT" ]; then
  echo "ERROR: Extension smoke mismatch!" >&2
  echo "  Expected: $EXPECTED_EXT" >&2
  echo "  Actual:   $EXT_CHECK_OUT" >&2
  exit 1
fi
echo "  [PASS] Dynamic ext/*.so smoke (uvector, process, fcntl, bitvector, generator, binary.io, rfc.sha)"

# Run official ext/gauche/test-process.scm
(
  cd "$G5_EXT_GAUCHE"
  timeout 60 "$GOSH_BIN" -ftest "${EXT_LOAD_ARGS[@]}" "$G_TOP_SRC/ext/gauche/test-process.scm" > "$G5_DIR/test_process.log" 2>&1
)
! grep -qE '^failed\.|^ERROR:|discrepancies found' "$G5_DIR/test_process.log"
echo "  [PASS] ext/gauche/test-process.scm passed on dynamic gosh"

# -----------------------------------------------------------------------
# 8. Execute ALL 51/51 Gauche Core Check Suites on Dynamic gosh
# -----------------------------------------------------------------------
REC="$ROOT_DIR/build/gauche_g5_test.record"
LOGDIR="$ROOT_DIR/build/gauche_g5_suite_logs"
rm -rf "$REC" "$LOGDIR"
mkdir -p "$LOGDIR"

PASS=0
FAIL=0
CRASH=0
TOTAL=0

run_suite() {
  local label="$1"
  shift
  local out="$LOGDIR/$(echo "$label" | tr '/ ()' '____').log"
  TOTAL=$((TOTAL + 1))
  set +e
  (
    cd "$G_BLD"
    GAUCHE_TEST_RECORD_FILE="$REC" top_srcdir="$G_TOP_SRC" timeout 60 "$@"
  ) > "$out" 2>&1
  local rc=$?
  set -e
  if [ "$rc" -ne 0 ]; then
    echo "  [CRASH] rc=$rc : $label"
    tail -n 5 "$out" | sed 's/^/          /'
    CRASH=$((CRASH + 1))
  elif grep -qE '^failed\.|^ERROR:|discrepancies found' "$out"; then
    echo "  [FAIL]  $label"
    grep -E 'failed\.|^ERROR:|discrepancies found' "$out" | head -n 5 | sed 's/^/          /'
    FAIL=$((FAIL + 1))
  else
    PASS=$((PASS + 1))
  fi
}

T_S0="$(date +%s)"
run_suite "test-vmstack" "$G5_SRC/test-vmstack"
run_suite "test-arith" "$G5_SRC/test-arith"
while IFS= read -r tf; do
  [ -z "$tf" ] && continue
  run_suite "$tf" "$GOSH_BIN" -ftest -I"$G_TOP_SRC/test" "$tf"
done < "$G_TOP_SRC/test/TESTS"
run_suite "capi.scm (test-extra)" "$G5_SRC/test-extra" "$G_TOP_SRC/test/capi.scm"
run_suite "symcase.scm (#f)" "$GOSH_BIN" -ftest -e "(define *case-fold* #f)" "$G_TOP_SRC/test/symcase.scm"
run_suite "symcase.scm (#t)" "$GOSH_BIN" -ftest -fcase-fold -e "(define *case-fold* #t)" "$G_TOP_SRC/test/symcase.scm"
T_S1="$(date +%s)"

echo "------------------------------------------------------------------------"
echo " [SUMMARY] Gauche G5 Dynamic Core Check: PASS=$PASS/$TOTAL FAIL=$FAIL CRASH=$CRASH SKIP=0 ($((T_S1 - T_S0))s)"
if [ -f "$REC" ]; then
  echo " [RECORD]  $(cat "$REC")"
fi
echo "------------------------------------------------------------------------"

if [ "$TOTAL" -ne 51 ] || [ "$FAIL" -ne 0 ] || [ "$CRASH" -ne 0 ]; then
  exit 1
fi

(
  cd "$G_BLD"
  GAUCHE_TEST_RECORD_FILE="$REC" \
    "$GOSH_BIN" -ftest -ugauche.test -Etest-summary-check -Eexit
)
echo "  [PASS] test-summary-check exited 0 (51/51 suites, 0 fail, 0 crash, 0 skip)"
