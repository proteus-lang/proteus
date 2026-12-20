#!/usr/bin/env python3
import os
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BIN_PROTEUS = os.path.join(ROOT, "bin", "proteus")
BIN_CNG = os.path.join(ROOT, "bin", "proteus-cng")
BIN_VM = os.path.join(ROOT, "bin", "proteus-vm")
TEST_SCM = os.path.join(ROOT, "tests", "runtime", "test_lib_cache_and_split_aot.scm")


def run_cmd(cmd, env, check=True):
    return subprocess.run(
        cmd,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=check,
    )


def snapshot_files(d, ext):
    out = {}
    if not os.path.isdir(d):
        return out
    for name in os.listdir(d):
        if name.endswith(ext):
            p = os.path.join(d, name)
            st = os.lstat(p)
            out[name] = (st.st_ino, st.st_mtime_ns, st.st_size)
    return out


def copy_net_lib(dst_root):
    dst = os.path.join(dst_root, "proteus", "net")
    os.makedirs(dst, exist_ok=True)
    src = os.path.join(ROOT, "lib", "proteus", "net")
    for name in os.listdir(src):
        shutil.copy2(os.path.join(src, name), os.path.join(dst, name))
    return dst


def patch_file(path, old, new):
    with open(path, "r", encoding="utf-8") as fh:
        data = fh.read()
    assert old in data, f"Pattern {old!r} not found in {path}"
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(data.replace(old, new, 1))


def test_selective_ubc_invalidation(label, cmd_prefix):
    print(f"=== [1] Selective .ubc Invalidation ({label}) ===")
    with tempfile.TemporaryDirectory(prefix="proteus_1150_ubc_") as tmp:
        lib_dir = os.path.join(tmp, "lib")
        cache_dir = os.path.join(tmp, "cache")
        net_dir = copy_net_lib(lib_dir)
        os.makedirs(cache_dir, exist_ok=True)
        env = os.environ.copy()
        env["PROTEUS_LIB_PATH"] = lib_dir
        env["PROTEUS_LIB_CACHE_DIR"] = cache_dir

        # Cold run: creates tcp + http .ubc files
        r1 = run_cmd(cmd_prefix + [TEST_SCM], env)
        assert "text/plain; charset=utf-8" in r1.stdout, r1.stdout
        snap1 = snapshot_files(cache_dir, ".ubc")
        assert len(snap1) == 2, f"Expected 2 .ubc files (tcp+http), got {len(snap1)}: {snap1}"

        # Warm run: reuses exact same 2 files (no new files, unchanged inode/mtime)
        r2 = run_cmd(cmd_prefix + [TEST_SCM], env)
        assert "text/plain; charset=utf-8" in r2.stdout, r2.stdout
        snap2 = snapshot_files(cache_dir, ".ubc")
        assert snap2 == snap1, f"Warm run mutated .ubc cache: {snap1} -> {snap2}"

        # Modify http_impl.scm by 1 line -> ONLY 1 new .ubc (http) created; tcp reused
        http_impl = os.path.join(net_dir, "http_impl.scm")
        patch_file(http_impl, "text/plain; charset=utf-8", "text/plain; charset=utf-8; x-1150=http1")
        r3 = run_cmd(cmd_prefix + [TEST_SCM], env)
        assert "x-1150=http1" in r3.stdout, f"http edit not reflected: {r3.stdout!r}"
        snap3 = snapshot_files(cache_dir, ".ubc")
        added_after_http = set(snap3.keys()) - set(snap1.keys())
        assert len(added_after_http) == 1, f"Expected 1 new .ubc (http only), got {len(added_after_http)}: {added_after_http}"
        for k in snap1:
            assert snap3[k] == snap1[k], f"Existing .ubc file {k} was unexpectedly mutated"

        # Modify tcp_impl.scm by 1 line -> BOTH tcp and http regenerated (2 new .ubc files)
        tcp_impl = os.path.join(net_dir, "tcp_impl.scm")
        with open(tcp_impl, "a", encoding="utf-8") as fh:
            fh.write("\n;; issue-1150 tcp touch\n")
        r4 = run_cmd(cmd_prefix + [TEST_SCM], env)
        assert "x-1150=http1" in r4.stdout, f"http output lost after tcp edit: {r4.stdout!r}"
        snap4 = snapshot_files(cache_dir, ".ubc")
        added_after_tcp = set(snap4.keys()) - set(snap3.keys())
        assert len(added_after_tcp) == 2, f"Expected 2 new .ubc (tcp+http), got {len(added_after_tcp)}: {added_after_tcp}"
        print(f"  [PASS] {label}: cold=2, warm=hit, http-edit(+1 only), tcp-edit(+2 both)")

        # Security: 1-bit flip in cached .ubc -> fail-closed rejection & clean recompilation
        target_ubc = os.path.join(cache_dir, next(iter(added_after_tcp)))
        with open(target_ubc, "rb") as fh:
            raw = bytearray(fh.read())
        raw[len(raw) // 2] ^= 0x01
        with open(target_ubc, "wb") as fh:
            fh.write(raw)
        r5 = run_cmd(cmd_prefix + [TEST_SCM], env)
        assert "x-1150=http1" in r5.stdout, f"Corrupt .ubc recovery failed: {r5.stdout!r}"
        print(f"  [PASS] {label}: 1-bit flipped .ubc rejected fail-closed & recovered")

        # Security: symlink as cache file -> fail-closed (no follow, no crash)
        decoy = os.path.join(tmp, "decoy.txt")
        with open(decoy, "w", encoding="utf-8") as fh:
            fh.write("SYMLINK-DECOY\n")
        os.unlink(target_ubc)
        os.symlink(decoy, target_ubc)
        r6 = run_cmd(cmd_prefix + [TEST_SCM], env)
        assert "x-1150=http1" in r6.stdout, f"Symlink .ubc file failed: {r6.stdout!r}"
        with open(decoy, "r", encoding="utf-8") as fh:
            assert fh.read() == "SYMLINK-DECOY\n", "Symlink target was overwritten!"
        print(f"  [PASS] {label}: symlink .ubc file ignored safely")


def test_ucng_external_cache_and_hot_reload():
    print("=== [2] .ucng External .sld Cache Hit / Stale / Tamper (proteus-cng) ===")
    with tempfile.TemporaryDirectory(prefix="proteus_1150_ucng_") as tmp:
        lib_dir = os.path.join(tmp, "lib")
        cache_dir = os.path.join(tmp, "cache")
        net_dir = copy_net_lib(lib_dir)
        os.makedirs(cache_dir, exist_ok=True)
        env = os.environ.copy()
        env["PROTEUS_LIB_PATH"] = lib_dir
        env["PROTEUS_LIB_CACHE_DIR"] = cache_dir

        r1 = run_cmd([BIN_CNG, "--stats", TEST_SCM], env)
        assert "text/plain; charset=utf-8" in r1.stdout, r1.stdout
        assert "ucng-cache=miss" in r1.stderr, f"Expected miss on 1st run, got: {r1.stderr!r}"

        r2 = run_cmd([BIN_CNG, "--stats", TEST_SCM], env)
        assert "text/plain; charset=utf-8" in r2.stdout, r2.stdout
        assert "ucng-cache=hit" in r2.stderr, f"Expected hit on 2nd run, got: {r2.stderr!r}"

        http_impl = os.path.join(net_dir, "http_impl.scm")
        patch_file(http_impl, "text/plain; charset=utf-8", "text/plain; charset=utf-8; x-1150=cng-hr")
        r3 = run_cmd([BIN_CNG, "--stats", TEST_SCM], env)
        assert "x-1150=cng-hr" in r3.stdout, f"CNG hot-reload failed: {r3.stdout!r}"
        assert "ucng-cache=stale" in r3.stderr, f"Expected stale after edit, got: {r3.stderr!r}"

        r4 = run_cmd([BIN_CNG, "--stats", TEST_SCM], env)
        assert "x-1150=cng-hr" in r4.stdout, r4.stdout
        assert "ucng-cache=hit" in r4.stderr, f"Expected hit after refresh, got: {r4.stderr!r}"

        # 1-bit flip in .ucng -> fail-closed rejection & recompile
        ucngs = snapshot_files(cache_dir, ".ucng")
        assert len(ucngs) == 1, f"Expected 1 .ucng file, got {ucngs}"
        ucng_path = os.path.join(cache_dir, next(iter(ucngs.keys())))
        with open(ucng_path, "rb") as fh:
            raw = bytearray(fh.read())
        raw[-1] ^= 0x01
        with open(ucng_path, "wb") as fh:
            fh.write(raw)
        r5 = run_cmd([BIN_CNG, "--stats", TEST_SCM], env)
        assert "x-1150=cng-hr" in r5.stdout, f"Corrupt .ucng recovery failed: {r5.stdout!r}"
        assert "ucng-cache=hit" not in r5.stderr, f"Corrupt .ucng falsely hit: {r5.stderr!r}"
        print("  [PASS] proteus-cng: miss -> hit -> stale(hot-reload) -> hit -> 1-bit flip recovered")


def test_security_and_controls():
    print("=== [3] Security Controls (CWE-22 / CWE-59 / --no-lib-cache / LIB_PATH Switch) ===")
    with tempfile.TemporaryDirectory(prefix="proteus_1150_sec_") as tmp:
        lib1 = os.path.join(tmp, "lib1")
        lib2 = os.path.join(tmp, "lib2")
        net1 = copy_net_lib(lib1)
        net2 = copy_net_lib(lib2)
        patch_file(os.path.join(net1, "http_impl.scm"), "text/plain; charset=utf-8", "text/plain; charset=utf-8; src=L1")
        patch_file(os.path.join(net2, "http_impl.scm"), "text/plain; charset=utf-8", "text/plain; charset=utf-8; src=L2")

        # CWE-22: '..' rejected fail-closed
        for bin_cmd in ([BIN_VM], [BIN_PROTEUS, "--mode=tiered"], [BIN_CNG]):
            env = os.environ.copy()
            env["PROTEUS_LIB_CACHE_DIR"] = "/tmp/../tmp/bad"
            r = run_cmd(bin_cmd + [TEST_SCM], env, check=False)
            assert r.returncode != 0, f"CWE-22 '..' was NOT rejected by {bin_cmd}"
        print("  [PASS] CWE-22 '..' rejected across vm/tiered/cng")

        # CWE-59: symlink as cache directory rejected safely (no files written into target)
        real_dir = os.path.join(tmp, "real_cache")
        os.makedirs(real_dir)
        sym_dir = os.path.join(tmp, "sym_cache")
        os.symlink(real_dir, sym_dir)
        for bin_cmd in ([BIN_VM], [BIN_PROTEUS, "--mode=tiered"], [BIN_CNG]):
            env = os.environ.copy()
            env["PROTEUS_LIB_PATH"] = lib1
            env["PROTEUS_LIB_CACHE_DIR"] = sym_dir
            r = run_cmd(bin_cmd + [TEST_SCM], env)
            assert "src=L1" in r.stdout, f"Symlink cache dir broke execution for {bin_cmd}"
        assert os.listdir(real_dir) == [], f"Symlink cache dir was followed! {os.listdir(real_dir)}"
        print("  [PASS] CWE-59 symlink cache dir never followed")

        # --no-lib-cache bypasses cache and writes nothing
        nocache_dir = os.path.join(tmp, "nocache")
        os.makedirs(nocache_dir)
        for bin_cmd in ([BIN_VM], [BIN_PROTEUS, "--mode=tiered"], [BIN_CNG]):
            env = os.environ.copy()
            env["PROTEUS_LIB_PATH"] = lib1
            env["PROTEUS_LIB_CACHE_DIR"] = nocache_dir
            r = run_cmd(bin_cmd + ["--no-lib-cache", TEST_SCM], env)
            assert "src=L1" in r.stdout
        assert os.listdir(nocache_dir) == [], f"--no-lib-cache wrote files: {os.listdir(nocache_dir)}"
        print("  [PASS] --no-lib-cache wrote 0 files across vm/tiered/cng")

        # PROTEUS_LIB_PATH switch -> zero false cache hits across paths
        shared_cache = os.path.join(tmp, "shared_cache")
        os.makedirs(shared_cache)
        for name, bin_cmd in [("vm", [BIN_VM]), ("tiered", [BIN_PROTEUS, "--mode=tiered"]), ("cng", [BIN_CNG])]:
            env1 = os.environ.copy()
            env1["PROTEUS_LIB_PATH"] = lib1
            env1["PROTEUS_LIB_CACHE_DIR"] = shared_cache
            r1 = run_cmd(bin_cmd + [TEST_SCM], env1)
            assert "src=L1" in r1.stdout, f"{name} lib1 failed: {r1.stdout!r}"

            env2 = os.environ.copy()
            env2["PROTEUS_LIB_PATH"] = lib2
            env2["PROTEUS_LIB_CACHE_DIR"] = shared_cache
            r2 = run_cmd(bin_cmd + [TEST_SCM], env2)
            assert "src=L2" in r2.stdout, f"{name} lib2 falsely hit lib1 cache: {r2.stdout!r}"
        print("  [PASS] PROTEUS_LIB_PATH switch has 0 false hits across vm/tiered/cng")


def main():
    test_selective_ubc_invalidation("proteus-vm", [BIN_VM])
    test_selective_ubc_invalidation("proteus --mode=tiered", [BIN_PROTEUS, "--mode=tiered"])
    test_ucng_external_cache_and_hot_reload()
    test_security_and_controls()
    print("PASS: test_lib_cache_and_split_aot (all sections)")


if __name__ == "__main__":
    main()
