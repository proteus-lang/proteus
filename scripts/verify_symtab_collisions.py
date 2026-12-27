#!/usr/bin/env python3
"""Static audit gate for proteus_symtab_sec symbol hash collisions & canonical 47-bit hash (Issue #1302).

Supports:
  - ELF64 ET_EXEC / ET_DYN executables with proteus_symtab_sec
  - Multiple ELF64 ET_REL (.o) object files checked together for cross-TU collisions
  - --self-test: verifies Fail-Closed detection (SYMTAB-COLLISION-001) on synthetic colliding
                 ET_EXEC and ET_REL inputs and non-canonical hash rejection.
"""

from __future__ import annotations

import argparse
import os
import struct
import sys
import tempfile
from typing import Dict, List, Optional, Tuple

SYM_HASH_SEED = 2166136261
SYM_HASH_BASE = 10007
SYM_HASH_MOD = 140737488355213  # 2^47 - 115 (prime)

ET_REL = 1
ET_EXEC = 2
ET_DYN = 3
PT_LOAD = 1
SHT_SYMTAB = 2
SHT_STRTAB = 3
SHT_RELA = 4
R_X86_64_64 = 1
R_AARCH64_ABS64 = 257


def canonical_sym_hash_47(name: str) -> int:
    """Matches src/core/helpers.scm symbol-hash-str and lib/core/string.scm %symbol-hash-str bit-for-bit."""
    h = SYM_HASH_SEED
    for ch in name:
        h = (h * SYM_HASH_BASE + (ord(ch) + 1)) % SYM_HASH_MOD
    return (h * SYM_HASH_BASE + (len(name) + 1)) % SYM_HASH_MOD


def canonical_sym_id_47(name: str) -> int:
    return (canonical_sym_hash_47(name) << 8) | 2


def _read_cstr_bounded(data: bytes, off: int, max_len: int = 65536) -> Optional[str]:
    if off < 0 or off >= len(data):
        return None
    end_limit = min(len(data), off + max_len)
    nul = data.find(b"\x00", off, end_limit)
    if nul == -1:
        raw = data[off:end_limit]
    else:
        raw = data[off:nul]
    return raw.decode("utf-8", errors="replace")


def _parse_elf_sections(data: bytes) -> Tuple[int, List[Tuple[str, int, int, int, int, int, int, int, int, int]]]:
    if len(data) < 64 or data[:4] != b"\x7fELF" or data[4] != 2 or data[5] != 1:
        raise ValueError("not a little-endian ELF64 file")
    e_type = struct.unpack_from("<H", data, 16)[0]
    e_shoff = struct.unpack_from("<Q", data, 40)[0]
    e_shentsize, e_shnum, e_shstrndx = struct.unpack_from("<HHH", data, 58)
    if e_shoff == 0 or e_shnum == 0:
        return e_type, []
    shstr_off = struct.unpack_from("<Q", data, e_shoff + e_shstrndx * e_shentsize + 24)[0]
    sections = []
    for i in range(e_shnum):
        base = e_shoff + i * e_shentsize
        sh_name, sh_type, sh_flags, sh_addr, sh_offset, sh_size, sh_link, sh_info, sh_addralign, sh_entsize = (
            struct.unpack_from("<IIQQQQIIQQ", data, base)
        )
        name = _read_cstr_bounded(data, shstr_off + sh_name, 4096) or ""
        sections.append((name, sh_type, sh_flags, sh_addr, sh_offset, sh_size, sh_link, sh_info, sh_addralign, sh_entsize))
    return e_type, sections


def extract_exec_symtab(path: str, data: bytes, sections: list) -> Optional[List[Tuple[int, str, str]]]:
    symtab_sec = next((s for s in sections if s[0] == "proteus_symtab_sec"), None)
    if symtab_sec is None:
        return None
    e_phoff = struct.unpack_from("<Q", data, 32)[0]
    e_phentsize, e_phnum = struct.unpack_from("<HH", data, 54)
    loads = []
    for i in range(e_phnum):
        p_type, _p_flags, p_offset, p_vaddr, _p_paddr, p_filesz, _p_memsz, _p_align = struct.unpack_from(
            "<IIQQQQQQ", data, e_phoff + i * e_phentsize
        )
        if p_type == PT_LOAD:
            loads.append((p_vaddr, p_offset, p_filesz))

    def vaddr_to_off(va: int) -> Optional[int]:
        for v, o, sz in loads:
            if v <= va < v + sz:
                return o + (va - v)
        return None

    sh_offset, sh_size = symtab_sec[4], symtab_sec[5]
    out: List[Tuple[int, str, str]] = []
    for i in range(sh_size // 16):
        sid, cstr_va = struct.unpack_from("<QQ", data, sh_offset + i * 16)
        coff = vaddr_to_off(cstr_va)
        if coff is None:
            continue
        name = _read_cstr_bounded(data, coff)
        if name is not None and len(name) > 0:
            out.append((sid, name, path))
    return out


def extract_rel_symtab(path: str, data: bytes, sections: list) -> Optional[List[Tuple[int, str, str]]]:
    symtab_idx = next((i for i, s in enumerate(sections) if s[0] == "proteus_symtab_sec"), None)
    if symtab_idx is None:
        return None
    psym_sec = sections[symtab_idx]
    rela_sec = next((s for s in sections if s[1] == SHT_RELA and s[7] == symtab_idx), None)
    if rela_sec is None:
        rela_sec = next((s for s in sections if s[0] == ".rela.proteus_symtab_sec"), None)
    if rela_sec is None:
        return []
    sym_sec = next((s for s in sections if s[1] == SHT_SYMTAB), None)
    if sym_sec is None:
        raise ValueError(f"{path}: ET_REL missing .symtab")
    sym_off, sym_size, sym_entsize = sym_sec[4], sym_sec[5], sym_sec[9] or 24
    # Map r_offset -> (sym_idx, addend)
    rel_map: Dict[int, Tuple[int, int]] = {}
    rela_off, rela_size, rela_entsize = rela_sec[4], rela_sec[5], rela_sec[9] or 24
    for pos in range(rela_off, rela_off + rela_size, rela_entsize):
        r_offset, r_info, r_addend = struct.unpack_from("<QQq", data, pos)
        r_type = r_info & 0xFFFFFFFF
        r_sym = r_info >> 32
        if r_type in (R_X86_64_64, R_AARCH64_ABS64):
            rel_map[r_offset] = (r_sym, r_addend)
    # Build symbol index -> (shndx, st_value)
    syms: List[Tuple[int, int]] = []
    for pos in range(sym_off, sym_off + sym_size, sym_entsize):
        _st_name, _st_info, _st_other, st_shndx, st_value, _st_size = struct.unpack_from("<IBBHQQ", data, pos)
        syms.append((st_shndx, st_value))

    out: List[Tuple[int, str, str]] = []
    ps_off, ps_size = psym_sec[4], psym_sec[5]
    for i in range(ps_size // 16):
        entry_off = i * 16
        sid = struct.unpack_from("<Q", data, ps_off + entry_off)[0]
        rel = rel_map.get(entry_off + 8)
        if rel is None:
            continue
        r_sym, r_addend = rel
        if r_sym <= 0 or r_sym >= len(syms):
            continue
        shndx, st_value = syms[r_sym]
        if shndx == 0 or shndx >= len(sections):
            continue
        tgt_sec = sections[shndx]
        coff = tgt_sec[4] + st_value + r_addend
        name = _read_cstr_bounded(data, coff)
        if name is not None and len(name) > 0:
            out.append((sid, name, path))
    return out


def verify_entries(entries: List[Tuple[int, str, str]], check_canonical: bool = True) -> List[str]:
    errors: List[str] = []
    by_id: Dict[int, Tuple[str, str]] = {}
    for sid, name, origin in entries:
        prev = by_id.get(sid)
        if prev is not None and prev[0] != name:
            errors.append(
                f"SYMTAB-COLLISION-001: id={sid} collision between {prev[0]!r} ({prev[1]}) and {name!r} ({origin})"
            )
        elif prev is None:
            by_id[sid] = (name, origin)
        if check_canonical and name != "?":
            exp = canonical_sym_id_47(name)
            if sid != exp:
                errors.append(
                    f"SYMTAB-HASH-001: non-canonical symbol id for {name!r} in {origin}: got {sid}, expected {exp}"
                )
    return errors


def _audit_paths(paths: List[str], check_canonical: bool = True, allow_missing: bool = False) -> int:
    rel_entries: List[Tuple[int, str, str]] = []
    rel_paths: List[str] = []
    errors: List[str] = []
    checked_exec = 0

    for path in paths:
        if not os.path.exists(path):
            if allow_missing:
                continue
            print(f"[FAIL] file not found: {path}", file=sys.stderr)
            return 1
        with open(path, "rb") as f:
            data = f.read()
        e_type, sections = _parse_elf_sections(data)
        if e_type in (ET_EXEC, ET_DYN):
            entries = extract_exec_symtab(path, data, sections)
            if entries is None:
                print(f"  [SKIP] {path}: no proteus_symtab_sec")
                continue
            errs = verify_entries(entries, check_canonical=check_canonical)
            uniq_ids = len({sid for sid, _, _ in entries})
            uniq_names = len({name for _, name, _ in entries})
            checked_exec += 1
            if errs:
                errors.extend(errs)
                print(f"  [FAIL] {path}: entries={len(entries)} unique_ids={uniq_ids} unique_names={uniq_names} errors={len(errs)}")
            else:
                print(f"  [PASS] {path}: entries={len(entries)} unique_ids={uniq_ids} unique_names={uniq_names} collisions=0")
        elif e_type == ET_REL:
            entries = extract_rel_symtab(path, data, sections)
            if entries:
                rel_entries.extend(entries)
                rel_paths.append(path)
        else:
            print(f"  [SKIP] {path}: unsupported e_type={e_type}")

    if rel_paths:
        errs = verify_entries(rel_entries, check_canonical=check_canonical)
        uniq_ids = len({sid for sid, _, _ in rel_entries})
        uniq_names = len({name for _, name, _ in rel_entries})
        if errs:
            errors.extend(errs)
            print(f"  [FAIL] ET_REL ({len(rel_paths)} objs): entries={len(rel_entries)} unique_ids={uniq_ids} unique_names={uniq_names} errors={len(errs)}")
        else:
            print(f"  [PASS] ET_REL ({len(rel_paths)} objs): entries={len(rel_entries)} unique_ids={uniq_ids} unique_names={uniq_names} collisions=0")

    if errors:
        for e in errors[:25]:
            print(f"    {e}", file=sys.stderr)
        if len(errors) > 25:
            print(f"    ... and {len(errors) - 25} more error(s)", file=sys.stderr)
        return 1
    if checked_exec == 0 and not rel_paths:
        print("  [WARN] no ELF files with proteus_symtab_sec were audited", file=sys.stderr)
    return 0


def _build_synthetic_exec(entries: List[Tuple[int, str]]) -> bytes:
    base_va = 0x400000
    # 64-byte ehdr + 56-byte PT_LOAD phdr
    hdr_end = 120
    rodata = bytearray()
    symtab = bytearray()
    for sid, name in entries:
        off = len(rodata)
        rodata.extend(name.encode("utf-8") + b"\x00")
        symtab.extend(struct.pack("<QQ", sid, base_va + hdr_end + off))
    symtab_off = hdr_end + len(rodata)
    shstr = b"\x00proteus_symtab_sec\x00.shstrtab\x00"
    shstr_off = symtab_off + len(symtab)
    shoff = (shstr_off + len(shstr) + 7) & ~7
    pad = b"\x00" * (shoff - (shstr_off + len(shstr)))
    filesz = shstr_off + len(shstr)
    # Section headers: 0=NULL, 1=proteus_symtab_sec, 2=.shstrtab
    sh0 = b"\x00" * 64
    sh1 = struct.pack("<IIQQQQIIQQ", 1, 1, 2, base_va + symtab_off, symtab_off, len(symtab), 0, 0, 8, 0)
    sh2 = struct.pack("<IIQQQQIIQQ", 20, 3, 0, 0, shstr_off, len(shstr), 0, 0, 1, 0)
    ehdr = (
        b"\x7fELF\x02\x01\x01" + b"\x00" * 9
        + struct.pack("<HHIQQQIHHHHHH", ET_EXEC, 62, 1, base_va, 64, shoff, 0, 64, 56, 1, 64, 3, 2)
    )
    phdr = struct.pack("<IIQQQQQQ", PT_LOAD, 4, 0, base_va, base_va, filesz, filesz, 0x1000)
    return ehdr + phdr + bytes(rodata) + bytes(symtab) + shstr + pad + sh0 + sh1 + sh2


def _build_synthetic_rel(sid: int, name: str) -> bytes:
    rodata = name.encode("utf-8") + b"\x00"
    psym = struct.pack("<QQ", sid, 0)
    # symtab: 0=UNDEF, 1=section .rodata (shndx=1, val=0)
    symtab = b"\x00" * 24 + struct.pack("<IBBHQQ", 0, 3, 0, 1, 0, 0)
    # rela for proteus_symtab_sec (shndx=2): r_offset=8, r_sym=1, r_type=R_X86_64_64, addend=0
    rela = struct.pack("<QQq", 8, (1 << 32) | R_X86_64_64, 0)
    shstr = b"\x00.rodata\x00proteus_symtab_sec\x00.rela.proteus_symtab_sec\x00.symtab\x00.shstrtab\x00"
    o_ro = 64
    o_ps = o_ro + len(rodata)
    o_ps = (o_ps + 7) & ~7
    o_sym = o_ps + len(psym)
    o_rela = o_sym + len(symtab)
    o_shstr = o_rela + len(rela)
    shoff = (o_shstr + len(shstr) + 7) & ~7
    buf = bytearray(shoff + 6 * 64)
    struct.pack_into("<HHIQQQIHHHHHH", buf, 16, ET_REL, 62, 1, 0, 0, shoff, 0, 64, 0, 0, 64, 6, 5)
    buf[0:7] = b"\x7fELF\x02\x01\x01"
    buf[o_ro:o_ro + len(rodata)] = rodata
    buf[o_ps:o_ps + len(psym)] = psym
    buf[o_sym:o_sym + len(symtab)] = symtab
    buf[o_rela:o_rela + len(rela)] = rela
    buf[o_shstr:o_shstr + len(shstr)] = shstr
    # Sections: 0=NULL, 1=.rodata, 2=proteus_symtab_sec, 3=.rela.proteus_symtab_sec, 4=.symtab, 5=.shstrtab
    struct.pack_into("<IIQQQQIIQQ", buf, shoff + 1 * 64, 1, 1, 2, 0, o_ro, len(rodata), 0, 0, 1, 0)
    struct.pack_into("<IIQQQQIIQQ", buf, shoff + 2 * 64, 9, 1, 2, 0, o_ps, len(psym), 0, 0, 8, 0)
    struct.pack_into("<IIQQQQIIQQ", buf, shoff + 3 * 64, 28, SHT_RELA, 0, 0, o_rela, len(rela), 4, 2, 8, 24)
    struct.pack_into("<IIQQQQIIQQ", buf, shoff + 4 * 64, 53, SHT_SYMTAB, 0, 0, o_sym, len(symtab), 0, 2, 8, 24)
    struct.pack_into("<IIQQQQIIQQ", buf, shoff + 5 * 64, 61, SHT_STRTAB, 0, 0, o_shstr, len(shstr), 0, 0, 1, 0)
    return bytes(buf)


def run_self_test() -> int:
    with tempfile.TemporaryDirectory(prefix="proteus_symtab_selftest_") as td:
        # 1. Valid ET_EXEC with formerly colliding pair u8/sz
        ok_exec = os.path.join(td, "ok_exec")
        with open(ok_exec, "wb") as f:
            f.write(_build_synthetic_exec([
                (canonical_sym_id_47("u8"), "u8"),
                (canonical_sym_id_47("sz"), "sz"),
            ]))
        if _audit_paths([ok_exec]) != 0:
            print("[FAIL] self-test: valid ET_EXEC rejected", file=sys.stderr)
            return 1

        # 2. Colliding ET_EXEC must fail with SYMTAB-COLLISION-001
        bad_exec = os.path.join(td, "bad_exec")
        same_id = canonical_sym_id_47("u8")
        with open(bad_exec, "wb") as f:
            f.write(_build_synthetic_exec([(same_id, "u8"), (same_id, "sz")]))
        e_type, secs = _parse_elf_sections(open(bad_exec, "rb").read())
        errs = verify_entries(extract_exec_symtab(bad_exec, open(bad_exec, "rb").read(), secs) or [])
        if not any("SYMTAB-COLLISION-001" in e for e in errs):
            print("[FAIL] self-test: colliding ET_EXEC did not emit SYMTAB-COLLISION-001", file=sys.stderr)
            return 1

        # 3. Non-canonical hash in ET_EXEC must fail with SYMTAB-HASH-001
        bad_hash = os.path.join(td, "bad_hash")
        with open(bad_hash, "wb") as f:
            f.write(_build_synthetic_exec([(1501139458, "u8")]))  # legacy 24-bit DJB2 id
        e_type, secs = _parse_elf_sections(open(bad_hash, "rb").read())
        errs_h = verify_entries(extract_exec_symtab(bad_hash, open(bad_hash, "rb").read(), secs) or [])
        if not any("SYMTAB-HASH-001" in e for e in errs_h):
            print("[FAIL] self-test: legacy 24-bit hash did not emit SYMTAB-HASH-001", file=sys.stderr)
            return 1

        # 4. Cross-ET_REL collision must fail with SYMTAB-COLLISION-001
        r1 = os.path.join(td, "a.o")
        r2 = os.path.join(td, "b.o")
        with open(r1, "wb") as f:
            f.write(_build_synthetic_rel(same_id, "u8"))
        with open(r2, "wb") as f:
            f.write(_build_synthetic_rel(same_id, "sz"))
        e1, s1 = _parse_elf_sections(open(r1, "rb").read())
        e2, s2 = _parse_elf_sections(open(r2, "rb").read())
        rel_all = (extract_rel_symtab(r1, open(r1, "rb").read(), s1) or []) + (
            extract_rel_symtab(r2, open(r2, "rb").read(), s2) or []
        )
        errs_r = verify_entries(rel_all)
        if not any("SYMTAB-COLLISION-001" in e for e in errs_r):
            print("[FAIL] self-test: cross-ET_REL collision did not emit SYMTAB-COLLISION-001", file=sys.stderr)
            return 1

    print("[PASS] verify_symtab_collisions self-test: 4/4 (valid ET_EXEC, colliding ET_EXEC, legacy hash, cross-ET_REL collision)")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Audit proteus_symtab_sec for hash collisions and canonical 47-bit hashes")
    ap.add_argument("paths", nargs="*", help="ELF64 executables and/or ET_REL object files")
    ap.add_argument("--self-test", action="store_true", help="Run synthetic Fail-Closed negative self-tests")
    ap.add_argument("--no-canonical", action="store_true", help="Only check duplicate IDs, skip 47-bit hash equality check")
    ap.add_argument("--allow-missing", action="store_true", help="Skip nonexistent paths")
    args = ap.parse_args()

    if args.self_test:
        rc = run_self_test()
        if rc != 0 or not args.paths:
            return rc
    if not args.paths:
        ap.error("specify at least one ELF file or --self-test")
    return _audit_paths(args.paths, check_canonical=not args.no_canonical, allow_missing=args.allow_missing)


if __name__ == "__main__":
    sys.exit(main())
