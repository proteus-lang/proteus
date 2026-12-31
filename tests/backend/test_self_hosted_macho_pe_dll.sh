#!/usr/bin/env bash
# =======================================================================
# Structural & Security Test Suite: Self-Hosted Mach-O 64-bit .dylib &
# PE32+ .dll / .def / .dll.a Builders (Issue #1417 Phases 2 & 3)
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROTEUS="$ROOT_DIR/bin/proteus"
PCC="$ROOT_DIR/bin/proteus-cc"
TMP="$(mktemp -d /tmp/proteus_macho_pe_1417.XXXXXX)"
cleanup() {
  rm -rf "$TMP"
}
trap cleanup EXIT

cat > "$TMP/sample.c" <<'EOF'
int sample_bias = 10;
int sample_add(int a, int b) {
    return a + b + sample_bias;
}
int sample_mul(int a, int b) {
    return a * b;
}
EOF
"$PCC" -O2 -fPIC -c "$TMP/sample.c" -o "$TMP/sample.o"

echo "=== [1/3] Mach-O 64-bit .dylib (x86_64 & arm64) structure, trie & determinism ==="
"$PROTEUS" --build-dylib --arch=x86_64 --install-name=@rpath/libsample.dylib \
  -o "$TMP/libsample_x64.dylib" "$TMP/sample.o"
"$PROTEUS" --build-dylib --arch=x86_64 --install-name=@rpath/libsample.dylib \
  -o "$TMP/libsample_x64_b.dylib" "$TMP/sample.o"
cmp "$TMP/libsample_x64.dylib" "$TMP/libsample_x64_b.dylib"

"$PROTEUS" --build-dylib --arch=arm64 --install-name=@rpath/libsample_arm.dylib \
  -o "$TMP/libsample_arm64.dylib" "$TMP/sample.o"

python3 - "$TMP/libsample_x64.dylib" "$TMP/libsample_arm64.dylib" <<'PY'
import struct, sys

def check_macho(path, expect_cpu, expect_iname):
    data = open(path, "rb").read()
    magic, cputype, cpusub, filetype, ncmds, sizeofcmds, flags, _ = struct.unpack_from("<8I", data, 0)
    assert magic == 0xfeedfacf, f"bad magic {hex(magic)}"
    assert cputype == expect_cpu, f"bad cputype {hex(cputype)}"
    assert filetype == 6, f"expected MH_DYLIB (6), got {filetype}"
    assert ncmds == 10, f"expected 10 load cmds, got {ncmds}"
    off = 32
    seen = set()
    segs = {}
    id_name = None
    export_off = export_sz = 0
    symoff = nsyms = stroff = strsize = 0
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<2I", data, off)
        seen.add(cmd)
        if cmd == 0x19:
            sname = data[off+8:off+24].split(b"\x00", 1)[0].decode()
            segs[sname] = struct.unpack_from("<4Q2I", data, off+24)
        elif cmd == 0x0d:
            str_off = struct.unpack_from("<I", data, off+8)[0]
            id_name = data[off+str_off:off+cmdsize].split(b"\x00", 1)[0].decode()
        elif cmd == 0x80000022:
            export_off, export_sz = struct.unpack_from("<2I", data, off+40)
        elif cmd == 0x02:
            symoff, nsyms, stroff, strsize = struct.unpack_from("<4I", data, off+8)
        off += cmdsize
    assert off == 32 + sizeofcmds
    assert {"__TEXT", "__DATA_CONST", "__DATA", "__LINKEDIT"}.issubset(segs.keys())
    assert id_name == expect_iname, f"bad install_name: {id_name}"
    assert 0x0c in seen and 0x0b in seen and 0x32 in seen
    assert export_sz > 0 and nsyms >= 3
    strtab = data[stroff:stroff+strsize]
    names = []
    for i in range(nsyms):
        n_strx = struct.unpack_from("<I", data, symoff + i * 16)[0]
        names.append(strtab[n_strx:].split(b"\x00", 1)[0].decode())
    assert "_sample_add" in names and "_sample_mul" in names and "_sample_bias" in names
    # Verify export trie contains root edge count >= 3
    assert data[export_off] == 0 and data[export_off+1] >= 3

check_macho(sys.argv[1], 0x01000007, "@rpath/libsample.dylib")
check_macho(sys.argv[2], 0x0100000c, "@rpath/libsample_arm.dylib")
print("  [PASS] Mach-O 64-bit x86_64 & arm64 MH_DYLIB verified (deterministic)")
PY

echo "=== [2/3] PE32+ .dll + .def + .dll.a structure, .edata, COFF import lib & determinism ==="
"$PROTEUS" --build-dll --dll-name=sample.dll -o "$TMP/sample.dll" "$TMP/sample.o"
"$PROTEUS" --build-dll --dll-name=sample.dll -o "$TMP/sample_b.dll" "$TMP/sample.o"
cmp "$TMP/sample.dll" "$TMP/sample_b.dll"
test -s "$TMP/sample.def"
test -s "$TMP/sample.dll.a"

python3 - "$TMP/sample.dll" "$TMP/sample.def" "$TMP/sample.dll.a" <<'PY'
import struct, sys

dll = open(sys.argv[1], "rb").read()
def_txt = open(sys.argv[2], "r", encoding="utf-8").read()
imp = open(sys.argv[3], "rb").read()

assert dll[:2] == b"MZ"
pe_off = struct.unpack_from("<I", dll, 60)[0]
assert dll[pe_off:pe_off+4] == b"PE\x00\x00"
machine, nsec, ts, _, _, opt_sz, chars = struct.unpack_from("<2H3I2H", dll, pe_off+4)
assert machine == 0x8664 and nsec == 5 and ts == 0 and opt_sz == 240
assert chars & 0x2000, "missing IMAGE_FILE_DLL"

opt = pe_off + 24
magic = struct.unpack_from("<H", dll, opt)[0]
assert magic == 0x020b, f"expected PE32+ (0x020b), got {hex(magic)}"
img_base = struct.unpack_from("<Q", dll, opt+24)[0]
assert img_base == 0x180000000
dll_chars = struct.unpack_from("<H", dll, opt+70)[0]
assert (dll_chars & 0x0160) == 0x0160, f"expected HIGH_ENTROPY_VA|DYNAMIC_BASE|NX_COMPAT, got {hex(dll_chars)}"

# Check .edata exports sorted lexicographically
edata_rva, edata_sz = struct.unpack_from("<2I", dll, opt+112)
assert edata_rva > 0 and edata_sz > 40
sec_off = opt + opt_sz
edata_raw = None
for i in range(nsec):
    nm = dll[sec_off+i*40:sec_off+i*40+8].split(b"\x00", 1)[0].decode()
    if nm == ".edata":
        edata_raw = struct.unpack_from("<I", dll, sec_off+i*40+20)[0]
assert edata_raw is not None
nfn, nname, eat_rva, enpt_rva, ord_rva = struct.unpack_from("<5I", dll, edata_raw+20)
assert nfn == nname and nname >= 3
exp_names = []
for i in range(nname):
    nrva = struct.unpack_from("<I", dll, edata_raw + (enpt_rva - edata_rva) + i*4)[0]
    exp_names.append(dll[edata_raw + (nrva - edata_rva):].split(b"\x00", 1)[0].decode())
assert exp_names == sorted(exp_names), f"exports not sorted: {exp_names}"
assert {"sample_add", "sample_mul", "sample_bias"}.issubset(set(exp_names))

# Check .def and .dll.a (Unix ar + COFF short import header)
assert "LIBRARY sample.dll" in def_txt and "sample_add" in def_txt
assert imp[:8] == b"!<arch>\n"
assert struct.unpack_from("<2H", imp, 68) == (0, 0xffff), "missing COFF short import header"
assert struct.unpack_from("<H", imp, 74) == (0x8664,), "bad COFF import machine"
print("  [PASS] PE32+ .dll, .def & COFF .dll.a import archive verified (deterministic)")
PY

echo "=== [3/3] Fail-Closed security negatives (CWE-20/22/78/125) ==="
expect_fail() {
  local label="$1"
  shift
  if "$@" 2>"$TMP/neg_err.txt"; then
    echo "FAIL [$label]: expected non-zero exit" >&2
    exit 1
  fi
}

expect_fail "macho-bad-arch" "$PROTEUS" --build-dylib --arch=mips -o "$TMP/bad.dylib" "$TMP/sample.o"
expect_fail "macho-cwe22" "$PROTEUS" --build-dylib -o "$TMP/../escape.dylib" "$TMP/sample.o"
expect_fail "macho-cwe78" "$PROTEUS" --build-dylib --install-name='@rpath/bad;id.dylib' -o "$TMP/bad2.dylib" "$TMP/sample.o"
expect_fail "pe-cwe22" "$PROTEUS" --build-dll -o "$TMP/../escape.dll" "$TMP/sample.o"
expect_fail "pe-cwe78" "$PROTEUS" --build-dll --dll-name='bad;id.dll' -o "$TMP/bad.dll" "$TMP/sample.o"

printf '\177ELFbad' > "$TMP/trunc.o"
expect_fail "macho-trunc-obj" "$PROTEUS" --build-dylib -o "$TMP/trunc.dylib" "$TMP/trunc.o"
expect_fail "pe-trunc-obj" "$PROTEUS" --build-dll -o "$TMP/trunc.dll" "$TMP/trunc.o"
echo "  [PASS] All Mach-O & PE32+ Fail-Closed negatives rejected"

echo "PASS: test_self_hosted_macho_pe_dll (all 3 groups verified)"
