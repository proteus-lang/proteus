#!/usr/bin/env bash
# =======================================================================
# Builtin Self-Hosted ELF64 --strip & UNIX --ar Verification Suite
# Issue #1414
# =======================================================================
set -euo pipefail

PROTEUS_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
PROTEUS_BIN="${PROTEUS_BIN:-$PROTEUS_DIR/build/proteus-modular}"
case "$PROTEUS_BIN" in
    /*) ;;
    *) PROTEUS_BIN="$PWD/$PROTEUS_BIN" ;;
esac

if [ ! -x "$PROTEUS_BIN" ]; then
    echo "ERROR: compiler binary not executable: $PROTEUS_BIN" >&2
    exit 1
fi

TMPDIR="$(mktemp -d /tmp/proteus_strip_ar.XXXXXX)"
trap 'rm -rf "$TMPDIR"' EXIT

echo "=== [test_builtin_strip_ar] Verifying Issue #1414 using $PROTEUS_BIN ==="

# -----------------------------------------------------------------------
# Helper: assemble a tiny .s snippet using builtin --as --64
# -----------------------------------------------------------------------
cat > "$TMPDIR/a.s" <<'EOF'
    .intel_syntax noprefix
    .section .text
    .globl helper_add
helper_add:
    mov rax, rdi
    add rax, rsi
    ret
    .globl proteus_symtab_marker
    .section proteus_symtab_sec,"a",@progbits
proteus_symtab_marker:
    .quad 0x123456789abcdef0
    .section proteus_globals_sec,"aw",@progbits
    .globl proteus_globals_marker
proteus_globals_marker:
    .quad 42
EOF

cat > "$TMPDIR/very_long_member_filename_exceeding_15_chars.s" <<'EOF'
    .intel_syntax noprefix
    .section .text
    .globl helper_mul
helper_mul:
    mov rax, rdi
    imul rax, rsi
    ret
EOF

cat > "$TMPDIR/main.s" <<'EOF'
    .intel_syntax noprefix
    .section .text
    .globl _start
_start:
    mov rdi, 19
    mov rsi, 23
    call helper_add
    mov rdi, rax
    mov rsi, 1
    call helper_mul
    mov rdi, rax
    mov rax, 60
    syscall
EOF

env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --as --64 "$TMPDIR/a.s" -o "$TMPDIR/a.o"
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --as --64 "$TMPDIR/very_long_member_filename_exceeding_15_chars.s" -o "$TMPDIR/very_long_member_filename_exceeding_15_chars.o"
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --as --64 "$TMPDIR/main.s" -o "$TMPDIR/main.o"

# -----------------------------------------------------------------------
# Group 1: --strip on ELF64 ET_EXEC (--strip-all & --strip-debug)
# -----------------------------------------------------------------------
echo "--- Group 1: ELF64 --strip (--strip-all, --strip-debug, in-place) ---"

# Build an unstripped ET_EXEC (with .symtab & .strtab) using host ld if present,
# else build with --ld so we still verify stripping & runtime section preservation.
if command -v ld >/dev/null 2>&1; then
    ld -m elf_x86_64 -static -e _start "$TMPDIR/main.o" "$TMPDIR/a.o" "$TMPDIR/very_long_member_filename_exceeding_15_chars.o" -o "$TMPDIR/prog_unstripped"
    HAS_SYMTAB=1
else
    env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ld -e _start "$TMPDIR/main.o" "$TMPDIR/a.o" "$TMPDIR/very_long_member_filename_exceeding_15_chars.o" -o "$TMPDIR/prog_unstripped"
    HAS_SYMTAB=0
fi

# Test --strip-all -o
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip --strip-all -o "$TMPDIR/prog_stripped" "$TMPDIR/prog_unstripped"
test -x "$TMPDIR/prog_stripped"

# Verify execution yields exit code 42 (19 + 23 = 42, * 1 = 42)
set +e
"$TMPDIR/prog_stripped"
rc=$?
set -e
if [ "$rc" -ne 42 ]; then
    echo "FAIL: stripped binary exited with $rc (expected 42)" >&2
    exit 1
fi

# Verify in-place --strip
cp -f "$TMPDIR/prog_unstripped" "$TMPDIR/prog_inplace"
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip "$TMPDIR/prog_inplace"
cmp -s "$TMPDIR/prog_stripped" "$TMPDIR/prog_inplace"

# Verify runtime sections preserved & .symtab removed (when readelf is present)
if command -v readelf >/dev/null 2>&1; then
    secs="$(readelf -SW "$TMPDIR/prog_stripped")"
    if grep -qE '\.symtab\b|\.debug_' <<< "$secs"; then
        echo "FAIL: --strip-all left .symtab or .debug_* sections!" >&2
        echo "$secs" >&2
        exit 1
    fi
    if ! grep -q 'proteus_symtab_sec' <<< "$secs"; then
        echo "FAIL: --strip-all dropped allocatable proteus_symtab_sec!" >&2
        exit 1
    fi
    if ! grep -q 'proteus_globals_sec' <<< "$secs"; then
        echo "FAIL: --strip-all dropped allocatable proteus_globals_sec!" >&2
        exit 1
    fi
    if [ "$HAS_SYMTAB" -eq 1 ]; then
        sz_orig=$(wc -c < "$TMPDIR/prog_unstripped")
        sz_strip=$(wc -c < "$TMPDIR/prog_stripped")
        if [ "$sz_strip" -ge "$sz_orig" ]; then
            echo "FAIL: stripped size ($sz_strip) not smaller than unstripped ($sz_orig)" >&2
            exit 1
        fi
        echo "  [PASS] --strip-all shrunk binary ${sz_orig} B -> ${sz_strip} B, removed .symtab, kept proteus_*_sec"
    fi

    # Verify --strip-debug keeps .symtab while removing .debug_*
    if [ "$HAS_SYMTAB" -eq 1 ]; then
        env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip --strip-debug -o "$TMPDIR/prog_sdbg" "$TMPDIR/prog_unstripped"
        sdbg_secs="$(readelf -SW "$TMPDIR/prog_sdbg")"
        if ! grep -q '\.symtab' <<< "$sdbg_secs"; then
            echo "FAIL: --strip-debug unexpectedly removed .symtab!" >&2
            exit 1
        fi
        if grep -q '\.debug_' <<< "$sdbg_secs"; then
            echo "FAIL: --strip-debug left .debug_* section!" >&2
            exit 1
        fi
        echo "  [PASS] --strip-debug kept .symtab and dropped .debug_*"
    fi
fi

# Verify --strip-debug on a synthetic ET_REL with .debug_info removes .debug_info and keeps .text/.symtab
python3 - "$TMPDIR/with_debug.o" <<'PY'
import struct, sys

shstr = b"\x00.text\x00.debug_info\x00.shstrtab\x00"
text_data = b"\xc3" # ret
dbg_data = b"\xde\xad\xbe\xef" * 8
sh_off = 64
# Align payloads simply
text_off = 64
dbg_off = text_off + len(text_data)
shstr_off = dbg_off + len(dbg_data)
shdr_off = (shstr_off + len(shstr) + 7) & ~7

ehdr = bytearray(64)
ehdr[0:4] = b"\x7fELF"
ehdr[4] = 2 # ELF64
ehdr[5] = 1 # LE
ehdr[6] = 1 # EV_CURRENT
struct.pack_into("<HHIQQQIHHHHHH", ehdr, 16, 1, 62, 1, 0, 0, shdr_off, 0, 64, 0, 0, 64, 4, 3)

def shdr(name, typ, flags, addr, off, sz, link, info, align, entsz):
    return struct.pack("<IIQQQQIIQQ", name, typ, flags, addr, off, sz, link, info, align, entsz)

s0 = shdr(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
s1 = shdr(1, 1, 6, 0, text_off, len(text_data), 0, 0, 1, 0)
s2 = shdr(7, 1, 0, 0, dbg_off, len(dbg_data), 0, 0, 1, 0)
s3 = shdr(19, 3, 0, 0, shstr_off, len(shstr), 0, 0, 1, 0)

out = bytearray(shdr_off + 4 * 64)
out[0:64] = ehdr
out[text_off:text_off+len(text_data)] = text_data
out[dbg_off:dbg_off+len(dbg_data)] = dbg_data
out[shstr_off:shstr_off+len(shstr)] = shstr
out[shdr_off:shdr_off+256] = s0 + s1 + s2 + s3
open(sys.argv[1], "wb").write(out)
PY

env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip --strip-debug -o "$TMPDIR/no_debug.o" "$TMPDIR/with_debug.o"
if command -v readelf >/dev/null 2>&1; then
    nd_secs="$(readelf -SW "$TMPDIR/no_debug.o")"
    if grep -q '\.debug_info' <<< "$nd_secs"; then
        echo "FAIL: --strip-debug did not remove .debug_info from ET_REL!" >&2
        exit 1
    fi
    if ! grep -q '\.text' <<< "$nd_secs"; then
        echo "FAIL: --strip-debug removed .text from ET_REL!" >&2
        exit 1
    fi
fi
echo "  [PASS] --strip-debug removed .debug_info from ET_REL and kept .text"

# -----------------------------------------------------------------------
# Group 2: --strip Fail-Closed Security Negatives (CWE-125/190/755)
# -----------------------------------------------------------------------
echo "--- Group 2: --strip Fail-Closed negatives ---"

printf "tiny" > "$TMPDIR/bad_tiny"
if env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip -o "$TMPDIR/bad_out" "$TMPDIR/bad_tiny" 2>/dev/null; then
    echo "FAIL: --strip accepted truncated file!" >&2; exit 1
fi

python3 -c 'import sys; d=bytearray(128); d[0:4]=b"NOPE"; open(sys.argv[1],"wb").write(d)' "$TMPDIR/bad_magic"
if env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip -o "$TMPDIR/bad_out" "$TMPDIR/bad_magic" 2>/dev/null; then
    echo "FAIL: --strip accepted bad magic!" >&2; exit 1
fi

python3 -c 'import sys; d=bytearray(128); d[0:6]=b"\x7fELF\x01\x01"; open(sys.argv[1],"wb").write(d)' "$TMPDIR/bad_elf32"
if env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip -o "$TMPDIR/bad_out" "$TMPDIR/bad_elf32" 2>/dev/null; then
    echo "FAIL: --strip accepted ELF32!" >&2; exit 1
fi

python3 -c 'import struct,sys; d=bytearray(64); d[0:6]=b"\x7fELF\x02\x01"; struct.pack_into("<H",d,16,2); struct.pack_into("<Q",d,40,999999); struct.pack_into("<HHH",d,58,64,2,1); open(sys.argv[1],"wb").write(d)' "$TMPDIR/bad_shoff"
if env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip -o "$TMPDIR/bad_out" "$TMPDIR/bad_shoff" 2>/dev/null; then
    echo "FAIL: --strip accepted OOB e_shoff!" >&2; exit 1
fi

if env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --strip --strip-all --strip-debug -o "$TMPDIR/bad_out" "$TMPDIR/prog_unstripped" 2>/dev/null; then
    echo "FAIL: --strip accepted conflicting --strip-all --strip-debug!" >&2; exit 1
fi
echo "  [PASS] All 5 --strip Fail-Closed negative tests rejected"

# -----------------------------------------------------------------------
# Group 3: --ar (rcs / rcS / t / x), long filenames, reproducibility & --ld
# -----------------------------------------------------------------------
echo "--- Group 3: UNIX --ar rcs / rcS / t / x & --ld round-trip ---"

env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar rcs "$TMPDIR/libtest1.a" "$TMPDIR/a.o" "$TMPDIR/very_long_member_filename_exceeding_15_chars.o"
sleep 1
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar rcs "$TMPDIR/libtest2.a" "$TMPDIR/a.o" "$TMPDIR/very_long_member_filename_exceeding_15_chars.o"
if ! cmp -s "$TMPDIR/libtest1.a" "$TMPDIR/libtest2.a"; then
    echo "FAIL: --ar rcs output is not byte-for-byte deterministic!" >&2
    exit 1
fi
echo "  [PASS] --ar rcs is byte-for-byte deterministic"

listing="$(env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar t "$TMPDIR/libtest1.a")"
expected_listing="$(printf 'a.o\nvery_long_member_filename_exceeding_15_chars.o')"
if [ "$listing" != "$expected_listing" ]; then
    echo "FAIL: --ar t mismatch:" >&2
    echo "  got:      [$listing]" >&2
    echo "  expected: [$expected_listing]" >&2
    exit 1
fi
echo "  [PASS] --ar t resolved short + GNU // long filename"

# Host GNU ar interop check (if available)
if command -v ar >/dev/null 2>&1; then
    gnu_list="$(ar t "$TMPDIR/libtest1.a")"
    if [ "$gnu_list" != "$expected_listing" ]; then
        echo "FAIL: GNU ar t rejected or misread Proteus --ar archive: [$gnu_list]" >&2
        exit 1
    fi
    echo "  [PASS] GNU ar t interoperates cleanly with Proteus --ar rcs archive"
fi

# Static link via builtin --ld against Proteus --ar archive
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ld -e _start "$TMPDIR/main.o" "$TMPDIR/libtest1.a" -o "$TMPDIR/prog_from_ar"
set +e
"$TMPDIR/prog_from_ar"
rc_ar=$?
set -e
if [ "$rc_ar" -ne 42 ]; then
    echo "FAIL: binary linked via --ld against libtest1.a exited with $rc_ar (expected 42)" >&2
    exit 1
fi
echo "  [PASS] --ld linked static executable against --ar archive (exit 42)"

# Extract via --ar x and compare bytes
mkdir -p "$TMPDIR/extract"
(cd "$TMPDIR/extract" && env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar x "$TMPDIR/libtest1.a")
cmp -s "$TMPDIR/a.o" "$TMPDIR/extract/a.o"
cmp -s "$TMPDIR/very_long_member_filename_exceeding_15_chars.o" "$TMPDIR/extract/very_long_member_filename_exceeding_15_chars.o"
echo "  [PASS] --ar x extracted identical member bytes"

# Symbol-table-less rcS + member replacement via rcs
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar rcS "$TMPDIR/libnosym.a" "$TMPDIR/a.o"
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar rcs "$TMPDIR/libnosym.a" "$TMPDIR/very_long_member_filename_exceeding_15_chars.o"
env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ld -e _start "$TMPDIR/main.o" "$TMPDIR/libnosym.a" -o "$TMPDIR/prog_from_nosym"
set +e
"$TMPDIR/prog_from_nosym"
rc_ns=$?
set -e
if [ "$rc_ns" -ne 42 ]; then
    echo "FAIL: rcS -> rcs updated archive link exited with $rc_ns (expected 42)" >&2
    exit 1
fi
echo "  [PASS] --ar rcS and incremental rcs update verified"

# -----------------------------------------------------------------------
# Group 4: --ar Security Fail-Closed Negatives (CWE-22 / CWE-125 / CWE-400)
# -----------------------------------------------------------------------
echo "--- Group 4: --ar CWE-22 / CWE-125 / CWE-400 Fail-Closed negatives ---"

make_evil_ar() {
    local out_path="$1"
    local evil_name="$2"
    python3 - "$out_path" "$evil_name" <<'PY'
import sys
out_path, name = sys.argv[1], sys.argv[2]
payload = b"EVIL"
hdr = f"{name:<16}{'0':<12}{'0':<6}{'0':<6}{'100644':<8}{len(payload):<10}`\n".encode("ascii")
open(out_path, "wb").write(b"!<arch>\n" + hdr + payload)
PY
}

mkdir -p "$TMPDIR/jail"
for evil in "../escape.o" "/abs.o" "sub/dir.o"; do
    ev_ar="$TMPDIR/evil.a"
    make_evil_ar "$ev_ar" "$evil"
    if (cd "$TMPDIR/jail" && env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar x "$ev_ar" 2>/dev/null); then
        echo "FAIL: --ar x allowed unsafe member name: $evil" >&2
        exit 1
    fi
done
if [ -n "$(ls -A "$TMPDIR/jail")" ]; then
    echo "FAIL: --ar x wrote files into jail directory on rejected archive!" >&2
    exit 1
fi
echo "  [PASS] --ar x rejected CWE-22 traversal/abs/subdir members with 0 files written"

# Truncated / corrupt trailer / OOB size
printf "!<arch>\nshort" > "$TMPDIR/ar_trunc.a"
if env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar t "$TMPDIR/ar_trunc.a" 2>/dev/null; then
    echo "FAIL: --ar t accepted truncated archive header!" >&2; exit 1
fi

python3 -c 'import sys; h=b"a.o/            0           0     0     100644  4         XX"; open(sys.argv[1],"wb").write(b"!<arch>\n"+h+b"1234")' "$TMPDIR/ar_bad_trailer.a"
if env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar t "$TMPDIR/ar_bad_trailer.a" 2>/dev/null; then
    echo "FAIL: --ar t accepted corrupt header trailer!" >&2; exit 1
fi

python3 -c 'import sys; h=b"a.o/            0           0     0     100644  99999     `\n"; open(sys.argv[1],"wb").write(b"!<arch>\n"+h+b"1234")' "$TMPDIR/ar_oob_sz.a"
if env PROTEUS_GC_PROFILE=compiler "$PROTEUS_BIN" --ar t "$TMPDIR/ar_oob_sz.a" 2>/dev/null; then
    echo "FAIL: --ar t accepted out-of-bounds member size!" >&2; exit 1
fi
echo "  [PASS] --ar t rejected truncated, corrupt-trailer, and OOB-size archives"

echo "PASS: test_builtin_strip_ar (all 4 groups verified)"
