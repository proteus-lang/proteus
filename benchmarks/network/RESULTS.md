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
| Rust 1.75.0 (-O) | external | 15,762.2 | 64.7 | 78.9 | 94.3 | 0.6 | 2.1 | PASS |
| Proteus AOT ELF | proteus-aot | 15,390.3 | 65.7 | 80.1 | 98.6 | 0.6 | 6.6 | PASS |
| Python 3.12.3 | external | 15,135.2 | 67.2 | 81.8 | 99.5 | 20.7 | 11.2 | PASS |
| Proteus vm | proteus-interp | 14,955.6 | 65.9 | 83.2 | 101.0 | 1.6 | 6.9 | PASS |
| Proteus cng | proteus-interp | 14,953.6 | 65.7 | 84.3 | 101.4 | 41.2 | 15.7 | PASS |
| Proteus tiered | proteus-interp | 14,800.1 | 65.9 | 84.8 | 104.3 | 4.2 | 11.2 | PASS |
| Proteus eval | proteus-interp | 14,631.5 | 67.8 | 84.3 | 103.3 | 4.0 | 15.6 | PASS |
| Proteus trace | proteus-interp | 14,602.3 | 67.5 | 86.2 | 105.9 | 3.9 | 15.6 | PASS |
| Erlang OTP 25 | external | 14,341.2 | 70.1 | 85.8 | 101.4 | 112.5 | 48.4 | PASS |
| Go 1.22.2 | external | 13,827.6 | 71.8 | 92.3 | 102.2 | 6.4 | 4.1 | PASS |

## 3. L7 HTTP/1.1 Keep-Alive (`GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 14,270.7 | 69.0 | 87.0 | 104.8 | 0.6 | 2.2 | PASS |
| Proteus cng | proteus-interp | 14,097.8 | 69.5 | 87.6 | 105.6 | 191.5 | 20.5 | PASS |
| Proteus AOT ELF | proteus-aot | 14,037.3 | 69.6 | 89.6 | 106.0 | 0.5 | 6.8 | PASS |
| Proteus tiered | proteus-interp | 13,339.2 | 74.5 | 94.9 | 115.2 | 10.0 | 15.6 | PASS |
| Python 3.12.3 | external | 12,494.5 | 78.8 | 99.2 | 128.3 | 24.9 | 13.0 | PASS |
| Go 1.22.2 | external | 12,292.3 | 79.9 | 104.8 | 122.5 | 6.4 | 9.2 | PASS |
| Erlang OTP 25 | external | 12,209.9 | 78.4 | 101.3 | 129.2 | 116.5 | 52.5 | PASS |
| Proteus vm | proteus-interp | 11,098.3 | 84.7 | 116.4 | 146.5 | 3.1 | 6.5 | PASS |
| Proteus eval | proteus-interp | 1,771.1 | 522.9 | 672.2 | 1794.3 | 5.2 | 13.7 | PASS |
| Proteus trace | proteus-interp | 1,721.8 | 537.3 | 674.3 | 1787.4 | 5.3 | 13.6 | PASS |

## 4. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Peak RSS (`VmHWM`) and cold startup-to-`LISTENING` latency are captured alongside request/s and p50/p95/p99 microseconds.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
