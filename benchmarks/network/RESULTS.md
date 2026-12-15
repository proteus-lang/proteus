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
| Rust 1.75.0 (-O) | external | 15,432.0 | 64.9 | 82.0 | 99.5 | 0.6 | 2.1 | PASS |
| Proteus AOT ELF | proteus-aot | 15,354.2 | 65.2 | 82.4 | 102.5 | 0.4 | 6.6 | PASS |
| Proteus cng | proteus-interp | 15,250.1 | 64.7 | 84.7 | 104.8 | 27.0 | 15.6 | PASS |
| Python 3.12.3 | external | 15,066.5 | 65.8 | 83.0 | 104.3 | 18.2 | 11.2 | PASS |
| Proteus tiered | proteus-interp | 14,792.1 | 66.2 | 86.0 | 106.4 | 3.9 | 11.2 | PASS |
| Erlang OTP 25 | external | 14,675.4 | 68.7 | 87.2 | 105.2 | 113.8 | 48.0 | PASS |
| Proteus vm | proteus-interp | 14,622.5 | 68.4 | 85.7 | 107.5 | 1.5 | 6.9 | PASS |
| Proteus eval | proteus-interp | 14,307.8 | 68.8 | 88.0 | 109.1 | 21.9 | 16.6 | PASS |
| Go 1.22.2 | external | 14,261.8 | 71.6 | 92.9 | 107.1 | 7.2 | 4.1 | PASS |
| Proteus trace | proteus-interp | 14,218.7 | 69.6 | 89.0 | 108.5 | 22.5 | 16.7 | PASS |

## 3. L7 HTTP/1.1 Keep-Alive (`GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 14,211.3 | 69.7 | 90.3 | 109.8 | 0.5 | 2.1 | PASS |
| Proteus cng | proteus-interp | 13,581.8 | 71.2 | 92.7 | 114.1 | 175.8 | 20.5 | PASS |
| Proteus AOT ELF | proteus-aot | 13,575.3 | 71.5 | 94.6 | 117.4 | 0.5 | 6.8 | PASS |
| Proteus tiered | proteus-interp | 12,791.2 | 76.2 | 98.0 | 122.2 | 6.0 | 15.7 | PASS |
| Python 3.12.3 | external | 12,151.7 | 78.9 | 106.7 | 140.1 | 25.3 | 13.1 | PASS |
| Go 1.22.2 | external | 12,003.6 | 81.3 | 108.0 | 135.5 | 6.4 | 9.0 | PASS |
| Erlang OTP 25 | external | 11,933.8 | 79.5 | 106.3 | 134.7 | 114.0 | 53.0 | PASS |
| Proteus vm | proteus-interp | 10,777.3 | 86.6 | 123.5 | 155.6 | 3.2 | 6.4 | PASS |
| Proteus eval | proteus-interp | 1,758.4 | 526.1 | 719.6 | 1714.5 | 92.3 | 19.9 | PASS |
| Proteus trace | proteus-interp | 1,746.1 | 528.1 | 725.6 | 1704.9 | 113.5 | 21.7 | PASS |

## 4. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Peak RSS (`VmHWM`) and cold startup-to-`LISTENING` latency are captured alongside request/s and p50/p95/p99 microseconds.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
