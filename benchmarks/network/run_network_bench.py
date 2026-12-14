#!/usr/bin/env python3
"""Benchmark orchestrator comparing DSN-38 Proteus TCP/HTTP examples against
Erlang, Go, Rust, and Python across identical loopback keep-alive workloads.
"""

from __future__ import annotations

import json
import os
import platform
import shutil
import signal
import statistics
import subprocess
import sys
import time
from dataclasses import dataclass
from typing import Dict, List, Optional


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NET_DIR = os.path.join(ROOT, "benchmarks", "network")
SERVERS_DIR = os.path.join(NET_DIR, "servers")
BUILD_DIR = os.path.join(ROOT, "build", "bench_net")
RESULTS_JSON = os.path.join(BUILD_DIR, "results.json")
RESULTS_MD = os.path.join(NET_DIR, "RESULTS.md")


@dataclass
class TargetSpec:
    name: str
    kind: str  # "proteus-aot" | "proteus-interp" | "external"
    cmd: List[str]


def run_build(cmd: List[str], label: str) -> None:
    print(f"[BUILD] {label}: {' '.join(cmd)}", flush=True)
    subprocess.run(cmd, cwd=ROOT, check=True)


def build_artifacts() -> Dict[str, str]:
    os.makedirs(BUILD_DIR, exist_ok=True)
    bins = {
        "loadgen": os.path.join(BUILD_DIR, "loadgen"),
        "echo_go": os.path.join(BUILD_DIR, "echo_go"),
        "http_go": os.path.join(BUILD_DIR, "http_go"),
        "echo_rs": os.path.join(BUILD_DIR, "echo_rs"),
        "http_rs": os.path.join(BUILD_DIR, "http_rs"),
        "echo_aot": os.path.join(BUILD_DIR, "echo_proteus_aot"),
        "http_aot": os.path.join(BUILD_DIR, "http_proteus_aot"),
    }
    run_build(["go", "build", "-o", bins["loadgen"], os.path.join(NET_DIR, "loadgen.go")], "loadgen (Go)")
    run_build(["go", "build", "-o", bins["echo_go"], os.path.join(SERVERS_DIR, "echo_server.go")], "echo_server.go")
    run_build(["go", "build", "-o", bins["http_go"], os.path.join(SERVERS_DIR, "http_server.go")], "http_server.go")
    run_build(["rustc", "-O", "-o", bins["echo_rs"], os.path.join(SERVERS_DIR, "echo_server.rs")], "echo_server.rs")
    run_build(["rustc", "-O", "-o", bins["http_rs"], os.path.join(SERVERS_DIR, "http_server.rs")], "http_server.rs")
    run_build(["erlc", "-o", BUILD_DIR, os.path.join(SERVERS_DIR, "echo_server.erl")], "echo_server.erl")
    run_build(["erlc", "-o", BUILD_DIR, os.path.join(SERVERS_DIR, "http_server.erl")], "http_server.erl")
    run_build(
        [
            os.path.join(ROOT, "build", "proteus-modular"),
            "--target=elf",
            "-o",
            bins["echo_aot"],
            os.path.join(ROOT, "examples", "tcp", "minimal_echo_server.scm"),
        ],
        "minimal_echo_server.scm (AOT ELF)",
    )
    run_build(
        [
            os.path.join(ROOT, "build", "proteus-modular"),
            "--target=elf",
            "-o",
            bins["http_aot"],
            os.path.join(ROOT, "examples", "http", "minimal_http_server.scm"),
        ],
        "minimal_http_server.scm (AOT ELF)",
    )
    return bins


def read_peak_rss_kib(pid: int) -> Optional[int]:
    status_path = f"/proc/{pid}/status"
    try:
        with open(status_path, "r", encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("VmHWM:") or line.startswith("VmRSS:"):
                    parts = line.split()
                    if len(parts) >= 2:
                        val = int(parts[1])
                        if line.startswith("VmHWM:"):
                            return val
    except OSError:
        return None
    return None


def wait_for_listening(proc: subprocess.Popen, timeout_s: float = 30.0) -> tuple[int, float]:
    t0 = time.perf_counter()
    assert proc.stdout is not None
    deadline = t0 + timeout_s
    while time.perf_counter() < deadline:
        line = proc.stdout.readline()
        if not line:
            if proc.poll() is not None:
                stderr = proc.stderr.read() if proc.stderr else ""
                raise RuntimeError(f"server exited early rc={proc.returncode}: {stderr.strip()}")
            time.sleep(0.01)
            continue
        s = line.strip()
        if s.startswith("LISTENING "):
            port = int(s.split()[1])
            startup_ms = (time.perf_counter() - t0) * 1000.0
            return port, startup_ms
    raise TimeoutError("timed out waiting for LISTENING <port>")


def terminate_proc(proc: subprocess.Popen) -> None:
    if proc.poll() is not None:
        return
    try:
        os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
    except OSError:
        try:
            proc.terminate()
        except OSError:
            pass
    try:
        proc.wait(timeout=2.0)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
        except OSError:
            try:
                proc.kill()
            except OSError:
                pass
        proc.wait(timeout=2.0)


def bench_target(loadgen_bin: str, mode: str, spec: TargetSpec, trials: int = 5) -> Dict:
    print(f"[BENCH] ({mode}) {spec.name} ...", flush=True)
    env = dict(os.environ)
    env["ERL_CRASH_DUMP"] = "/dev/null"
    proc = subprocess.Popen(
        spec.cmd,
        cwd=ROOT,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
        start_new_session=True,
    )
    try:
        port, startup_ms = wait_for_listening(proc, timeout_s=30.0)
        trial_results = []
        for idx in range(trials):
            warmup_ms = "300" if idx == 0 else "0"
            lg_cmd = [
                loadgen_bin,
                "-mode",
                mode,
                "-addr",
                f"127.0.0.1:{port}",
                "-warmup-ms",
                warmup_ms,
                "-duration-ms",
                "1000",
                "-payload-bytes",
                "64",
            ]
            res = subprocess.run(
                lg_cmd,
                cwd=ROOT,
                capture_output=True,
                text=True,
                timeout=30.0,
                check=True,
            )
            data = json.loads(res.stdout.strip().splitlines()[-1])
            trial_results.append(data)
        rss_kib = read_peak_rss_kib(proc.pid)
        reqs = [t["req_per_sec"] for t in trial_results]
        p50s = [t["p50_us"] for t in trial_results]
        p95s = [t["p95_us"] for t in trial_results]
        p99s = [t["p99_us"] for t in trial_results]
        out = {
            "name": spec.name,
            "kind": spec.kind,
            "status": "PASS",
            "startup_ms": round(startup_ms, 2),
            "peak_rss_kib": rss_kib,
            "trials": trial_results,
            "median_req_per_sec": round(statistics.median(reqs), 2),
            "median_p50_us": round(statistics.median(p50s), 2),
            "median_p95_us": round(statistics.median(p95s), 2),
            "median_p99_us": round(statistics.median(p99s), 2),
        }
        print(
            f"  [PASS] {spec.name}: {out['median_req_per_sec']:.1f} req/s | "
            f"p50={out['median_p50_us']:.1f}us p99={out['median_p99_us']:.1f}us | "
            f"startup={out['startup_ms']:.1f}ms rss={rss_kib} KiB",
            flush=True,
        )
        return out
    except Exception as exc:
        print(f"  [FAIL] {spec.name}: {exc}", flush=True)
        return {
            "name": spec.name,
            "kind": spec.kind,
            "status": "FAIL",
            "error": str(exc),
        }
    finally:
        terminate_proc(proc)


def make_targets(bins: Dict[str, str], proto: str) -> List[TargetSpec]:
    if proto == "tcp-echo":
        scm = os.path.join("examples", "tcp", "minimal_echo_server.scm")
        aot_bin = bins["echo_aot"]
        go_bin = bins["echo_go"]
        rs_bin = bins["echo_rs"]
        erl_mod = "echo_server"
        py_script = os.path.join("benchmarks", "network", "servers", "echo_server.py")
    else:
        scm = os.path.join("examples", "http", "minimal_http_server.scm")
        aot_bin = bins["http_aot"]
        go_bin = bins["http_go"]
        rs_bin = bins["http_rs"]
        erl_mod = "http_server"
        py_script = os.path.join("benchmarks", "network", "servers", "http_server.py")

    return [
        TargetSpec("Rust 1.75.0 (-O)", "external", [rs_bin, "0"]),
        TargetSpec("Go 1.22.2", "external", [go_bin, "0"]),
        TargetSpec("Proteus AOT ELF", "proteus-aot", [aot_bin, "0"]),
        TargetSpec("Erlang OTP 25", "external", ["erl", "-noshell", "-pa", BUILD_DIR, "-s", erl_mod, "main", "0"]),
        TargetSpec("Python 3.12.3", "external", [sys.executable, py_script, "0"]),
        TargetSpec("Proteus cng", "proteus-interp", [os.path.join(".", "bin", "proteus-cng"), "--fuel", "unlimited", scm, "0"]),
        TargetSpec("Proteus tiered", "proteus-interp", [os.path.join(".", "bin", "proteus"), "--mode=tiered", "--fuel", "unlimited", scm, "0"]),
        TargetSpec("Proteus vm", "proteus-interp", [os.path.join(".", "bin", "proteus-vm"), "--fuel", "unlimited", scm, "0"]),
        TargetSpec("Proteus trace", "proteus-interp", [os.path.join(".", "bin", "proteus"), "--mode=trace", scm, "0"]),
        TargetSpec("Proteus eval", "proteus-interp", [os.path.join(".", "bin", "proteus"), "--mode=eval", scm, "0"]),
    ]


def fmt_table(rows: List[Dict]) -> List[str]:
    lines = [
        "| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |",
        "| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |",
    ]
    sorted_rows = sorted(
        rows,
        key=lambda r: (0 if r.get("status") == "PASS" else 1, -(r.get("median_req_per_sec") or 0.0)),
    )
    for r in sorted_rows:
        if r.get("status") != "PASS":
            lines.append(f"| {r['name']} | {r['kind']} | - | - | - | - | - | - | FAIL |")
            continue
        rss_mib = f"{r['peak_rss_kib'] / 1024.0:.1f}" if r.get("peak_rss_kib") else "-"
        lines.append(
            f"| {r['name']} | {r['kind']} | {r['median_req_per_sec']:,.1f} | "
            f"{r['median_p50_us']:.1f} | {r['median_p95_us']:.1f} | {r['median_p99_us']:.1f} | "
            f"{r['startup_ms']:.1f} | {rss_mib} | PASS |"
        )
    return lines


def get_runtime_versions() -> Dict[str, str]:
    out = {
        "os": f"{platform.system()} {platform.release()} ({platform.machine()})",
        "cpu": platform.processor() or "x86_64",
        "python": platform.python_version(),
    }
    try:
        with open("/proc/cpuinfo", "r", encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("model name"):
                    out["cpu"] = line.split(":", 1)[1].strip()
                    break
    except OSError:
        pass
    out["go"] = subprocess.check_output(["go", "version"], text=True).strip()
    out["rustc"] = subprocess.check_output(["rustc", "--version"], text=True).strip()
    out["erlang"] = subprocess.check_output(
        ["erl", "-eval", 'io:format("OTP ~s", [erlang:system_info(otp_release)]), halt().', "-noshell"],
        text=True,
    ).strip()
    return out


def write_markdown_report(versions: Dict[str, str], tcp_rows: List[Dict], http_rows: List[Dict]) -> None:
    md: List[str] = [
        "# DSN-38 Examples (TCP Echo / HTTP/1.1) Network Performance Benchmark (Issue #1122)",
        "",
        "## 1. Benchmark Conditions & Environment",
        f"- **OS / Arch**: `{versions['os']}`",
        f"- **CPU**: `{versions['cpu']}`",
        f"- **Toolchains**: `{versions['rustc']}`, `{versions['go']}`, `Erlang {versions['erlang']}`, `Python {versions['python']}`",
        "- **Proteus Sources**:",
        "  - L4 TCP Echo: [minimal_echo_server.scm](../../examples/tcp/minimal_echo_server.scm)",
        "  - L7 HTTP/1.1 Keep-Alive: [minimal_http_server.scm](../../examples/http/minimal_http_server.scm)",
        "- **Comparison Servers (Stdlib Only)**: [servers/](servers/) (`echo_server.{erl,go,rs,py}`, `http_server.{erl,go,rs,py}`)",
        "- **Load Generator**: [loadgen.go](loadgen.go) (`127.0.0.1`, `TCP_NODELAY`, single persistent keep-alive connection, 300ms warmup + 5 x 1000ms sequential measurement trials; median reported; >=1 request per trial guaranteed)",
        "",
        "## 2. L4 TCP Echo (64-Byte Payload Round-Trip)",
        "",
    ]
    md.extend(fmt_table(tcp_rows))
    md.extend([
        "",
        "## 3. L7 HTTP/1.1 Keep-Alive (`GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)",
        "",
    ])
    md.extend(fmt_table(http_rows))
    md.extend([
        "",
        "## 4. Observations",
        "- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.",
        "- Peak RSS (`VmHWM`) and cold startup-to-`LISTENING` latency are captured alongside request/s and p50/p95/p99 microseconds.",
        "- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).",
        "",
    ])
    with open(RESULTS_MD, "w", encoding="utf-8") as fh:
        fh.write("\n".join(md))


def main() -> int:
    bins = build_artifacts()
    versions = get_runtime_versions()
    tcp_rows = [bench_target(bins["loadgen"], "tcp-echo", spec) for spec in make_targets(bins, "tcp-echo")]
    http_rows = [bench_target(bins["loadgen"], "http", spec) for spec in make_targets(bins, "http")]

    payload = {"versions": versions, "tcp_echo": tcp_rows, "http_keepalive": http_rows}
    with open(RESULTS_JSON, "w", encoding="utf-8") as fh:
        json.dump(payload, fh, indent=2)
    write_markdown_report(versions, tcp_rows, http_rows)

    failures = [r for r in (tcp_rows + http_rows) if r.get("status") != "PASS"]
    print(f"\n[DONE] Report written to {os.path.relpath(RESULTS_MD, ROOT)} | failures={len(failures)}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
