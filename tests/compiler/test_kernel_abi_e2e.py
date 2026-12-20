#!/usr/bin/env python3
import os
import re
import subprocess
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BIN_PROTEUS = os.path.join(ROOT, "bin", "proteus")
BIN_CNG = os.path.join(ROOT, "bin", "proteus-cng")
BIN_VM = os.path.join(ROOT, "bin", "proteus-vm")
COMPILER = os.path.join(ROOT, "build", "proteus-modular")

INTERP_MODES = [
    ("tiered", [BIN_PROTEUS, "--mode=tiered"]),
    ("trace",  [BIN_PROTEUS, "--mode=trace"]),
    ("eval",   [BIN_PROTEUS, "--mode=eval"]),
    ("cng",    [BIN_CNG]),
    ("vm",     [BIN_VM]),
]


def run_cmd(cmd, env, check=False):
    return subprocess.run(
        cmd,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=check,
    )


def write_lib(root, rel_path, sld_text, scm_text=None):
    full = os.path.join(root, rel_path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w", encoding="utf-8") as fh:
        fh.write(sld_text)
    if scm_text is not None:
        scm_path = os.path.join(os.path.dirname(full), "impl.scm")
        with open(scm_path, "w", encoding="utf-8") as fh:
            fh.write(scm_text)


def main():
    with tempfile.TemporaryDirectory(prefix="proteus_1151_e2e_") as tmp:
        lib_dir = os.path.join(tmp, "lib")
        os.makedirs(lib_dir)

        # Compatible ABI lib
        write_lib(
            lib_dir, "demo/abigood.sld",
            "(define-library (demo abigood)\n"
            "  (proteus-abi 1 2)\n"
            "  (export abi-good-val)\n"
            "  (import (scheme base))\n"
            "  (begin (define (abi-good-val) 1151)))\n",
        )
        # Incompatible ABI libs
        write_lib(
            lib_dir, "demo/abibadhigh.sld",
            "(define-library (demo abibadhigh)\n"
            "  (proteus-abi 99)\n"
            "  (export abi-bad-val)\n"
            "  (import (scheme base))\n"
            "  (begin (define (abi-bad-val) 0)))\n",
        )
        write_lib(
            lib_dir, "demo/abibadmax.sld",
            "(define-library (demo abibadmax)\n"
            "  (proteus-abi 1 0)\n"
            "  (export abi-bad-max)\n"
            "  (import (scheme base))\n"
            "  (begin (define (abi-bad-max) 0)))\n",
        )
        # Hint lib with legitimate safe + forged safe
        write_lib(
            lib_dir, "demo/hints.sld",
            "(define-library (demo hints)\n"
            "  (proteus-abi 1)\n"
            "  (proteus-jit-hints (safe legit-sum forged-eval))\n"
            "  (export legit-sum forged-eval)\n"
            "  (import (scheme base) (scheme eval))\n"
            "  (begin\n"
            "    (define (legit-sum n acc)\n"
            "      (if (= n 0) acc (legit-sum (- n 1) (+ acc n))))\n"
            "    (define (forged-eval x) (eval x (environment '(scheme base))))))\n",
        )

        good_prog = os.path.join(tmp, "good.scm")
        with open(good_prog, "w", encoding="utf-8") as fh:
            fh.write("(import (scheme base) (scheme write) (demo abigood))\n(display (abi-good-val))\n(newline)\n")

        bad_high_prog = os.path.join(tmp, "bad_high.scm")
        with open(bad_high_prog, "w", encoding="utf-8") as fh:
            fh.write("(import (scheme base) (scheme write) (demo abibadhigh))\n(display (abi-bad-val))\n(newline)\n")

        bad_max_prog = os.path.join(tmp, "bad_max.scm")
        with open(bad_max_prog, "w", encoding="utf-8") as fh:
            fh.write("(import (scheme base) (scheme write) (demo abibadmax))\n(display (abi-bad-max))\n(newline)\n")

        hints_prog = os.path.join(tmp, "hints.scm")
        with open(hints_prog, "w", encoding="utf-8") as fh:
            fh.write(
                "(import (scheme base) (scheme write) (demo hints))\n"
                "(let ((s (legit-sum 200 0))\n"
                "      (ok1 (proteus-verified-jit-safe? 'legit-sum))\n"
                "      (ok2 (not (proteus-verified-jit-safe? 'forged-eval)))\n"
                "      (rejs (length (proteus-jit-hint-rejections))))\n"
                "  (display (list s ok1 ok2 (> rejs 0)))\n"
                "  (newline))\n"
            )

        env = os.environ.copy()
        env["PROTEUS_LIB_PATH"] = lib_dir

        print("=== [1] Compatible (proteus-abi 1 2) across 5 modes + AOT ===")
        for name, cmd in INTERP_MODES:
            r = run_cmd(cmd + [good_prog], env)
            assert r.returncode == 0 and r.stdout.strip() == "1151", f"{name}: rc={r.returncode} out={r.stdout!r} err={r.stderr!r}"
            print(f"  [PASS] {name}: 1151")
        good_elf = os.path.join(tmp, "good_aot")
        rc_aot = run_cmd([COMPILER, "-I", lib_dir, "--target=elf", "-o", good_elf, good_prog], env)
        assert rc_aot.returncode == 0, f"AOT good failed: {rc_aot.stderr!r}"
        r_aot = run_cmd([good_elf], env)
        assert r_aot.returncode == 0 and r_aot.stdout.strip() == "1151", r_aot.stdout
        print("  [PASS] AOT ELF: 1151")

        print("=== [2] Incompatible (proteus-abi 99) & (proteus-abi 1 0) fail-closed across 5 modes + AOT ===")
        for label, prog in [("(99)", bad_high_prog), ("(1 0)", bad_max_prog)]:
            for name, cmd in INTERP_MODES:
                r = run_cmd(cmd + [prog], env)
                combined = r.stdout + r.stderr
                assert r.returncode != 0 and "proteus-abi" in combined, f"{name} {label}: rc={r.returncode} out={combined!r}"
            bad_elf = os.path.join(tmp, "bad_aot")
            rc_aot = run_cmd([COMPILER, "-I", lib_dir, "--target=elf", "-o", bad_elf, prog], env)
            combined_aot = rc_aot.stdout + rc_aot.stderr
            assert rc_aot.returncode != 0 and "proteus-abi" in combined_aot, f"AOT {label}: rc={rc_aot.returncode} out={combined_aot!r}"
            print(f"  [PASS] ABI {label} rejected fail-closed across 5 modes + AOT ELF")

        print("=== [3] Forged safe hint rejected & legit safe hint accepted across vm/tiered/trace/eval ===")
        for name, cmd in INTERP_MODES:
            if name == "cng":
                continue  # cng whole-module compiles to native W^X slab directly
            r = run_cmd(cmd + [hints_prog], env)
            assert r.returncode == 0 and r.stdout.strip() == "(20100 #t #t #t)", (
                f"{name}: rc={r.returncode} out={r.stdout!r} err={r.stderr!r}"
            )
            print(f"  [PASS] {name}: {r.stdout.strip()}")

        # Also verify Tiered JIT promotes legit-sum when cached & hot
        cdir = os.path.join(tmp, "cache_t")
        os.makedirs(cdir)
        env_t = env.copy()
        env_t["PROTEUS_LIB_CACHE_DIR"] = cdir
        hot_prog = os.path.join(tmp, "hot.scm")
        with open(hot_prog, "w", encoding="utf-8") as fh:
            fh.write(
                "(import (scheme base) (scheme write) (demo hints))\n"
                "(let loop ((i 0) (acc 0))\n"
                "  (if (= i 100)\n"
                "      (begin (display (list acc (proteus-verified-jit-safe? 'legit-sum) (not (proteus-verified-jit-safe? 'forged-eval)))) (newline))\n"
                "      (loop (+ i 1) (+ acc (legit-sum 200 0)))))\n"
            )
        r1 = run_cmd([BIN_PROTEUS, "--mode=tiered", "--stats", hot_prog], env_t)
        assert r1.returncode == 0 and "(2010000 #t #t)" in r1.stdout, f"tiered cold: {r1.stdout!r} {r1.stderr!r}"
        r2 = run_cmd([BIN_PROTEUS, "--mode=tiered", "--stats", hot_prog], env_t)
        assert r2.returncode == 0 and "(2010000 #t #t)" in r2.stdout, f"tiered warm: {r2.stdout!r} {r2.stderr!r}"
        assert re.search(r"\bpromotions=([1-9]\d*)", r2.stderr), f"expected Tier-1 promotion: {r2.stderr!r}"
        print("  [PASS] tiered hot+cached: legit-sum promoted, forged-eval still rejected")

        print("PASS: test_kernel_abi_e2e (all sections)")


if __name__ == "__main__":
    main()
