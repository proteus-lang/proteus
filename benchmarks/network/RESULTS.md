# DSN-38 Examples (TCP Echo / HTTP/1.1) Network Performance Benchmark (Issue #1122)

## 1. Benchmark Conditions & Environment
- **OS / Arch**: `Linux 6.18.58.1-microsoft-standard-WSL2 (x86_64)`
- **CPU**: `11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz`
- **Toolchains**: `rustc 1.75.0 (82e1608df 2023-12-21) (built from a source tarball)`, `go version go1.22.2 linux/amd64`, `Erlang OTP 25`, `Python 3.12.3`
- **Proteus Sources**:
  - L4 TCP Echo: [minimal_echo_server.scm](../../examples/tcp/minimal_echo_server.scm)
  - L7 HTTP/1.1 Keep-Alive: [minimal_http_server.scm](../../examples/http/minimal_http_server.scm)
- **Comparison Servers (Stdlib Only)**: [servers/](servers/) (`echo_server.{erl,go,rs,py}`, `http_server.{erl,go,rs,py}`)
- **Load Generator**: [loadgen.go](loadgen.go) (`127.0.0.1`, `TCP_NODELAY`, single persistent keep-alive connection, 300ms warmup + 5 x 1000ms sequential measurement trials; median reported; >=1 request per trial guaranteed)

## 2. L4 TCP Echo (64-Byte Payload Round-Trip)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 15,505.8 | 64.5 | 81.5 | 102.0 | 0.7 | 2.1 | PASS |
| Proteus vm | proteus-interp | 14,419.4 | 68.9 | 86.5 | 105.1 | 1.4 | 7.6 | PASS |
| Proteus AOT ELF | proteus-aot | 14,284.4 | 65.8 | 89.3 | 112.1 | 0.4 | 6.6 | PASS |
| Python 3.12.3 | external | 14,228.6 | 69.9 | 104.9 | 166.6 | 16.2 | 11.2 | PASS |
| Proteus tiered | proteus-interp | 14,087.3 | 69.7 | 90.0 | 116.1 | 6.3 | 11.0 | PASS |
| Proteus trace | proteus-interp | 13,945.4 | 68.7 | 89.3 | 110.7 | 23.6 | 16.3 | PASS |
| Proteus cng | proteus-interp | 13,941.0 | 69.3 | 90.4 | 114.7 | 4.2 | 15.0 | PASS |
| Proteus eval | proteus-interp | 13,866.3 | 70.0 | 87.9 | 109.6 | 23.6 | 16.2 | PASS |
| Go 1.22.2 | external | 13,669.4 | 72.4 | 92.6 | 105.6 | 1.5 | 4.1 | PASS |
| Erlang OTP 25 | external | 12,185.6 | 75.0 | 108.7 | 208.8 | 135.4 | 48.5 | PASS |

## 3. L7 HTTP/1.1 Keep-Alive (`GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Proteus AOT ELF | proteus-aot | 12,726.2 | 76.0 | 99.2 | 127.5 | 0.4 | 6.9 | PASS |
| Rust 1.75.0 (-O) | external | 12,163.8 | 80.2 | 110.3 | 135.0 | 0.6 | 2.2 | PASS |
| Erlang OTP 25 | external | 12,141.9 | 78.7 | 103.5 | 129.4 | 118.1 | 54.5 | PASS |
| Python 3.12.3 | external | 12,039.8 | 79.5 | 106.0 | 137.9 | 25.2 | 13.1 | PASS |
| Go 1.22.2 | external | 11,752.9 | 82.9 | 110.5 | 137.6 | 2.3 | 9.3 | PASS |
| Proteus vm | proteus-interp | 10,108.0 | 90.0 | 134.3 | 167.0 | 2.0 | 7.7 | PASS |
| Proteus tiered | proteus-interp | 9,939.0 | 90.4 | 135.2 | 163.6 | 5.3 | 11.7 | PASS |
| Proteus eval | proteus-interp | 3,079.4 | 299.0 | 374.1 | 1338.8 | 94.4 | 20.2 | PASS |
| Proteus trace | proteus-interp | 2,993.1 | 313.3 | 385.6 | 1298.1 | 94.9 | 20.1 | PASS |
| Proteus cng | proteus-interp | 2,910.6 | 307.3 | 399.0 | 1332.2 | 4.4 | 14.2 | PASS |

## 4. Observations & Bottleneck Analysis
- **L4 TCP Echo**: `Proteus vm` (`14,419.4 req/s`, p50 `68.9 us`, startup `1.4 ms`) and `Proteus AOT ELF` (`14,284.4 req/s`, startup `0.4 ms`) match compiled Rust (`15,505.8 req/s`) and Python (`14,228.6 req/s`) and outperform Go (`13,669.4 req/s`) and Erlang OTP 25 (`12,185.6 req/s`). Because loopback `socket-recv`/`socket-send` RTT dominates (~65 us), all five Proteus engines (`eval`, `trace`, `cng`, `tiered`, `vm`, AOT) achieve 13.8k–14.4k req/s.
- **L7 HTTP/1.1 Keep-Alive**:
  - **`Proteus AOT ELF`** ranks **1st overall (`12,726.2 req/s`, p50 `76.0 us`, p99 `127.5 us`, startup `0.4 ms`, RSS `6.9 MiB`)**, ahead of Rust (`12,163.8 req/s`), Erlang OTP 25 (`12,141.9 req/s`), Python (`12,039.8 req/s`), and Go (`11,752.9 req/s`).
  - **`Proteus vm` (`10,108.0 req/s`)** and **`Proteus tiered` (`9,939.0 req/s`)** achieve ~80% of native AOT / Rust / Go throughput (~90 us median latency vs ~76–83 us).
  - **`Proteus eval` (`3,079.4 req/s`)**, **`Proteus trace` (`2,993.1 req/s`)**, and **`Proteus cng` (`2,910.6 req/s`)** spend ~210–230 us more per HTTP request in tree-walk `eval` because [minimal_http_server.scm](../../examples/http/minimal_http_server.scm) imports `(srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json)` dynamically, triggering sticky `eval` fallback in `cng` / `trace`.
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Peak RSS (`VmHWM`) and cold startup-to-`LISTENING` latency are captured alongside request/s and p50/p95/p99 microseconds.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
