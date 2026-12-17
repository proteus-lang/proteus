# DSN-38 Examples (TCP Echo / HTTP/1.1 M1 & Concurrent M2) Network Performance Benchmark (Issues #1122, #1127, #1128, #1129, #1130)

## 1. Benchmark Conditions & Environment
- **OS / Arch**: `Linux 6.18.58.1-microsoft-standard-WSL2 (x86_64)`
- **CPU**: `11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz`
- **Toolchains**: `rustc 1.75.0 (82e1608df 2023-12-21) (built from a source tarball)`, `go version go1.22.2 linux/amd64`, `Erlang OTP 25`, `Python 3.12.3`
- **Proteus Sources**:
  - L4 TCP Echo (M1): [minimal_echo_server.scm](../../examples/tcp/minimal_echo_server.scm)
  - L7 HTTP/1.1 Keep-Alive (M1, `c = 1`): [minimal_http_server.scm](../../examples/http/minimal_http_server.scm)
  - L7 HTTP/1.1 Concurrent Keep-Alive (M2, SRFI 18 M:1 Green Threads + Non-Blocking SRFI 106 `epoll`): [concurrent_http_server.scm](../../examples/http/concurrent_http_server.scm)
- **Comparison Servers (Stdlib Only)**: [servers/](servers/) (`echo_server.{erl,go,rs,py}`, `http_server.{erl,go,rs,py}`, `http_server_concurrent.{erl,go,rs,py}`)
- **Load Generator**: [loadgen.go](loadgen.go) (`127.0.0.1`, `TCP_NODELAY`, persistent keep-alive connections: M1 `c = 1` 5 x 1000ms trials, M2 `c = 64 / 256 / 1000` 3 x 1500ms trials; median reported)

## 2. M1: L4 TCP Echo (`c = 1`, 64-Byte Payload Round-Trip)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 15,029.7 | 67.4 | 86.9 | 112.4 | 0.6 | 2.1 | PASS |
| Proteus tiered | proteus-interp | 14,500.4 | 68.5 | 89.5 | 112.2 | 4.1 | 11.2 | PASS |
| Python 3.12.3 | external | 14,188.5 | 68.5 | 90.7 | 111.9 | 26.6 | 11.2 | PASS |
| Proteus vm | proteus-interp | 14,179.5 | 69.7 | 89.6 | 106.0 | 1.2 | 7.5 | PASS |
| Proteus trace | proteus-interp | 14,170.8 | 69.8 | 89.6 | 107.7 | 4.0 | 12.4 | PASS |
| Proteus cng | proteus-interp | 14,097.1 | 70.2 | 90.1 | 111.0 | 17.6 | 14.6 | PASS |
| Proteus AOT ELF | proteus-aot | 13,997.0 | 70.1 | 91.6 | 113.9 | 0.6 | 6.8 | PASS |
| Erlang OTP 25 | external | 13,754.4 | 72.0 | 91.4 | 121.1 | 111.9 | 48.6 | PASS |
| Proteus eval | proteus-interp | 13,703.6 | 72.3 | 96.4 | 116.8 | 4.4 | 12.4 | PASS |
| Go 1.22.2 | external | 12,853.1 | 76.6 | 105.1 | 128.4 | 6.6 | 4.1 | PASS |

## 3. M1: L7 HTTP/1.1 Keep-Alive (`c = 1`, `GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Proteus cng | proteus-interp | 13,722.5 | 71.3 | 93.2 | 115.9 | 30.6 | 15.5 | PASS |
| Rust 1.75.0 (-O) | external | 13,582.2 | 71.9 | 95.0 | 117.9 | 0.6 | 2.1 | PASS |
| Proteus tiered | proteus-interp | 13,321.5 | 73.2 | 96.0 | 118.9 | 4.2 | 15.2 | PASS |
| Proteus AOT ELF | proteus-aot | 13,300.5 | 74.1 | 96.3 | 121.5 | 0.8 | 7.1 | PASS |
| Proteus eval | proteus-interp | 13,024.0 | 76.5 | 98.3 | 122.3 | 6.8 | 12.6 | PASS |
| Proteus trace | proteus-interp | 12,634.5 | 75.6 | 111.5 | 146.0 | 4.7 | 12.6 | PASS |
| Proteus vm | proteus-interp | 12,453.0 | 76.5 | 107.5 | 142.8 | 1.4 | 7.6 | PASS |
| Python 3.12.3 | external | 11,857.9 | 79.9 | 111.6 | 147.4 | 49.0 | 13.1 | PASS |
| Go 1.22.2 | external | 11,444.1 | 84.6 | 115.7 | 141.2 | 7.1 | 9.0 | PASS |
| Erlang OTP 25 | external | 10,458.7 | 83.7 | 148.8 | 178.7 | 120.5 | 54.9 | PASS |

## 4. M2: L7 HTTP/1.1 Concurrent Keep-Alive (`c = 64 / 256 / 1000`)

### 4.1 Concurrency `c = 64`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 185,697.3 | 23.3 | 1558.5 | 7042.4 | 0 | 0.7 | 5.1 | PASS |
| Go 1.22.2 (goroutine) | external | 174,820.6 | 264.8 | 888.9 | 2291.8 | 0 | 8.3 | 10.5 | PASS |
| Proteus cng (M2) | proteus-interp | 101,488.3 | 590.3 | 1027.7 | 1323.2 | 0 | 42.5 | 31.1 | PASS |
| Proteus tiered (M2) | proteus-interp | 99,477.8 | 600.3 | 1065.1 | 1317.9 | 0 | 5.0 | 31.2 | PASS |
| Proteus vm (M2) | proteus-interp | 98,328.2 | 609.2 | 1067.8 | 1353.5 | 0 | 1.6 | 23.3 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 96,517.9 | 621.8 | 1129.1 | 1390.7 | 0 | 0.7 | 23.0 | PASS |
| Python 3.12.3 (selectors) | external | 87,887.6 | 675.9 | 1253.9 | 1540.9 | 0 | 27.0 | 13.3 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 83,045.6 | 669.5 | 1725.9 | 2973.5 | 0 | 126.5 | 54.3 | PASS |

### 4.2 Concurrency `c = 256`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 192,578.8 | 22.7 | 8359.8 | 21314.0 | 0 | 0.5 | 6.5 | PASS |
| Go 1.22.2 (goroutine) | external | 169,965.6 | 1070.9 | 4686.9 | 7475.3 | 0 | 1.9 | 11.4 | PASS |
| Proteus cng (M2) | proteus-interp | 99,027.2 | 2433.2 | 4359.8 | 5387.3 | 0 | 35.5 | 31.6 | PASS |
| Proteus tiered (M2) | proteus-interp | 96,962.2 | 2484.1 | 4506.6 | 5807.0 | 0 | 5.2 | 32.0 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 95,670.3 | 2526.4 | 4580.3 | 5573.9 | 0 | 0.7 | 23.9 | PASS |
| Proteus vm (M2) | proteus-interp | 95,337.1 | 2543.3 | 4553.4 | 5878.0 | 0 | 1.6 | 24.2 | PASS |
| Python 3.12.3 (selectors) | external | 87,202.3 | 2798.2 | 4932.2 | 5994.4 | 0 | 47.3 | 13.5 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 83,195.1 | 2937.2 | 6693.5 | 9584.5 | 0 | 132.7 | 69.4 | PASS |

### 4.3 Concurrency `c = 1000`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 196,713.7 | 19.2 | 28267.8 | 46671.0 | 0 | 0.8 | 16.0 | PASS |
| Go 1.22.2 (goroutine) | external | 159,794.2 | 5145.1 | 13949.5 | 20124.2 | 0 | 1.3 | 22.4 | PASS |
| Proteus cng (M2) | proteus-interp | 82,306.4 | 11873.6 | 17143.9 | 19591.9 | 0 | 77.7 | 34.4 | PASS |
| Proteus tiered (M2) | proteus-interp | 82,305.9 | 11879.1 | 16667.6 | 19047.6 | 0 | 5.0 | 34.5 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 81,691.6 | 11005.4 | 25299.6 | 34530.2 | 0 | 117.3 | 101.7 | PASS |
| Proteus vm (M2) | proteus-interp | 79,928.9 | 12127.6 | 16815.0 | 20354.7 | 0 | 2.0 | 25.9 | PASS |
| Python 3.12.3 (selectors) | external | 72,450.5 | 12673.9 | 22062.8 | 28798.3 | 0 | 25.5 | 13.9 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 72,342.6 | 12310.4 | 20306.9 | 28618.8 | 0 | 0.8 | 25.9 | PASS |

## 5. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Proteus M2 uses non-blocking SRFI 106 sockets (`O_NONBLOCK` + `-EAGAIN` automatic fiber park via persistent demand-driven `EPOLLET` `epoll`) and SRFI 18 M:1 cooperative green threads with a single pre-allocated 256-event `epoll` buffer, O(1) FD waiter/ready tables, `sys-close` automatic unregistration, and an O(1)-depth root scheduler trampoline.
- Peak RSS (`VmHWM`), cold startup-to-`LISTENING` latency, aggregated throughput (req/s), p50/p95/p99 latency percentiles, and error counts are reported.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
