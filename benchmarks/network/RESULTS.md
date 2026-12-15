# DSN-38 Examples (TCP Echo / HTTP/1.1 M1 & Concurrent M2) Network Performance Benchmark (Issues #1122, #1127, #1128)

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
| Rust 1.75.0 (-O) | external | 15,906.9 | 64.3 | 80.4 | 97.2 | 0.6 | 2.1 | PASS |
| Proteus trace | proteus-interp | 15,523.8 | 65.1 | 80.6 | 98.7 | 3.8 | 12.6 | PASS |
| Proteus AOT ELF | proteus-aot | 15,505.7 | 65.3 | 80.1 | 98.3 | 0.5 | 6.7 | PASS |
| Proteus vm | proteus-interp | 15,447.8 | 64.8 | 82.0 | 98.1 | 1.2 | 7.5 | PASS |
| Proteus cng | proteus-interp | 15,441.8 | 65.5 | 80.1 | 97.1 | 16.6 | 14.6 | PASS |
| Proteus tiered | proteus-interp | 15,338.7 | 65.6 | 81.0 | 96.8 | 3.7 | 11.3 | PASS |
| Python 3.12.3 | external | 15,166.3 | 66.4 | 81.8 | 99.5 | 18.7 | 11.2 | PASS |
| Proteus eval | proteus-interp | 15,125.9 | 65.4 | 83.4 | 100.8 | 3.8 | 12.6 | PASS |
| Erlang OTP 25 | external | 14,758.2 | 68.8 | 84.8 | 115.4 | 101.7 | 48.6 | PASS |
| Go 1.22.2 | external | 13,940.9 | 71.7 | 93.6 | 109.0 | 6.5 | 4.0 | PASS |

## 3. M1: L7 HTTP/1.1 Keep-Alive (`c = 1`, `GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 14,760.0 | 68.1 | 85.6 | 103.4 | 0.5 | 2.2 | PASS |
| Proteus cng | proteus-interp | 14,602.9 | 69.1 | 86.8 | 104.7 | 28.7 | 15.6 | PASS |
| Proteus AOT ELF | proteus-aot | 14,408.6 | 69.4 | 88.0 | 108.5 | 0.7 | 7.1 | PASS |
| Proteus trace | proteus-interp | 14,211.9 | 69.9 | 88.2 | 109.7 | 5.9 | 12.7 | PASS |
| Proteus vm | proteus-interp | 14,200.3 | 69.8 | 89.2 | 107.2 | 1.4 | 7.6 | PASS |
| Proteus tiered | proteus-interp | 14,128.5 | 69.7 | 88.6 | 108.4 | 3.8 | 11.4 | PASS |
| Proteus eval | proteus-interp | 13,917.7 | 70.6 | 89.2 | 112.2 | 4.2 | 12.7 | PASS |
| Python 3.12.3 | external | 12,590.8 | 78.1 | 98.4 | 126.1 | 24.8 | 13.1 | PASS |
| Go 1.22.2 | external | 12,434.9 | 78.5 | 105.3 | 123.5 | 6.0 | 9.1 | PASS |
| Erlang OTP 25 | external | 11,965.9 | 80.6 | 102.7 | 133.9 | 111.8 | 52.9 | PASS |

## 4. M2: L7 HTTP/1.1 Concurrent Keep-Alive (`c = 64 / 256 / 1000`)

### 4.1 Concurrency `c = 64`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 200,198.4 | 23.4 | 1291.8 | 6787.1 | 0 | 0.7 | 3.9 | PASS |
| Go 1.22.2 (goroutine) | external | 194,435.2 | 242.6 | 772.2 | 2074.4 | 0 | 7.2 | 10.5 | PASS |
| Proteus cng (M2) | proteus-interp | 94,537.0 | 541.3 | 2146.4 | 2556.6 | 0 | 35.2 | 59.8 | PASS |
| Python 3.12.3 (selectors) | external | 93,525.2 | 635.0 | 1179.4 | 1445.8 | 0 | 25.2 | 13.2 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 89,894.7 | 632.4 | 1627.5 | 2522.2 | 0 | 111.4 | 56.1 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 81,467.4 | 547.0 | 1212.4 | 6517.0 | 0 | 0.6 | 37.2 | PASS |
| Proteus vm (M2) | proteus-interp | 68,480.9 | 544.1 | 2103.6 | 10904.1 | 0 | 1.5 | 52.2 | PASS |
| Proteus tiered (M2) | proteus-interp | 63,588.7 | 554.9 | 4784.9 | 13217.3 | 0 | 4.6 | 56.2 | PASS |

### 4.2 Concurrency `c = 256`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 203,234.2 | 18.9 | 8150.2 | 20316.5 | 0 | 0.7 | 6.5 | PASS |
| Go 1.22.2 (goroutine) | external | 190,190.6 | 980.2 | 4225.0 | 6872.2 | 0 | 1.6 | 11.6 | PASS |
| Python 3.12.3 (selectors) | external | 93,515.0 | 2613.7 | 4619.1 | 5407.8 | 0 | 24.1 | 13.5 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 90,292.2 | 2709.7 | 6003.0 | 8156.7 | 0 | 111.9 | 69.5 | PASS |
| Proteus cng (M2) | proteus-interp | 87,261.2 | 2433.6 | 5407.0 | 7043.3 | 0 | 35.3 | 61.0 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 79,341.1 | 2301.6 | 8833.1 | 14690.6 | 0 | 0.7 | 52.5 | PASS |
| Proteus vm (M2) | proteus-interp | 65,860.8 | 2376.4 | 12462.5 | 16686.6 | 0 | 1.3 | 53.4 | PASS |
| Proteus tiered (M2) | proteus-interp | 56,547.7 | 2482.5 | 15361.4 | 18662.0 | 0 | 4.2 | 57.3 | PASS |

### 4.3 Concurrency `c = 1000`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 206,818.1 | 18.0 | 28602.4 | 49971.3 | 0 | 0.5 | 16.1 | PASS |
| Go 1.22.2 (goroutine) | external | 173,415.3 | 4929.6 | 13293.5 | 19404.4 | 0 | 1.7 | 22.7 | PASS |
| Python 3.12.3 (selectors) | external | 83,144.7 | 11688.0 | 17356.5 | 20969.0 | 0 | 24.0 | 13.9 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 82,147.5 | 10916.4 | 24950.6 | 31948.1 | 0 | 113.5 | 111.0 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 65,572.6 | 14055.9 | 24828.0 | 31893.8 | 0 | 0.7 | 55.4 | PASS |
| Proteus cng (M2) | proteus-interp | 62,730.9 | 15122.3 | 24953.6 | 32421.5 | 0 | 33.5 | 66.4 | PASS |
| Proteus vm (M2) | proteus-interp | 52,006.5 | 18630.7 | 32558.5 | 37822.2 | 0 | 1.4 | 58.0 | PASS |
| Proteus tiered (M2) | proteus-interp | 46,784.2 | 20799.7 | 36160.2 | 48886.4 | 0 | 4.2 | 61.3 | PASS |

## 5. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Proteus M2 uses non-blocking SRFI 106 sockets (`O_NONBLOCK` + `-EAGAIN` automatic fiber park via persistent demand-driven `EPOLLET` `epoll`) and SRFI 18 M:1 cooperative green threads with a single pre-allocated 256-event `epoll` buffer, O(1) FD waiter/ready tables, `sys-close` automatic unregistration, and an O(1)-depth root scheduler trampoline.
- Peak RSS (`VmHWM`), cold startup-to-`LISTENING` latency, aggregated throughput (req/s), p50/p95/p99 latency percentiles, and error counts are reported.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
