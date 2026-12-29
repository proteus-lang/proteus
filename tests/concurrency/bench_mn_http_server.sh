#!/usr/bin/env bash
# ==============================================================================
# Issue #1377 Benchmark:
#   Single-Address-Space M:N 4-OS-Thread + Real Kernel io_uring SQ/CQ HTTP
#   vs Prefork 4-Process epoll HTTP Server (w=4, c=1000 Keep-Alive)
#   Measures real Peak RSS (VmHWM across process tree), RPS, and errors=0
#   for both GET /health and allocating GET /json workloads.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

COMPILER="${PROTEUS_BOOT:-./bin/proteus-boot}"
AS="${AS:-as}"
ASFLAGS="${ASFLAGS:---64}"
LD="${LD:-ld}"
LDFLAGS="${LDFLAGS:--m elf_x86_64 -static --gc-sections}"
TMP_DIR="$(mktemp -d /tmp/proteus_1377_bench.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

make -s build/context.o build/thread.o build/futex.o build/io_uring.o build/proteus_stdlib_gc.o

cat > "$TMP_DIR/mn_http_bench_in.scm" <<'EOF'
(!allow-extern #t)
EOF
cat lib/core/stdlib_macros.scm \
    src/runtime/concurrency/atomic.scm \
    src/runtime/concurrency/arena.scm \
    src/runtime/concurrency/queue.scm \
    src/runtime/concurrency/channel.scm \
    src/runtime/concurrency/context.scm \
    src/runtime/concurrency/deque.scm \
    src/runtime/concurrency/thread.scm \
    src/runtime/concurrency/futex.scm \
    src/runtime/concurrency/io_uring.scm \
    >> "$TMP_DIR/mn_http_bench_in.scm"

cat >> "$TMP_DIR/mn_http_bench_in.scm" <<'EOF'
;; Minimal M:N 4-OS-Thread SO_REUSEPORT + Real Kernel io_uring SQ/CQ HTTP Server
(define *max-fds* 4096)
(define *sock-nonblock-cloexec* (+ 2048 524288))
(define *pollin* 1)
(define *sol-socket* 1)
(define *so-reuseaddr* 2)
(define *so-reuseport* 15)
(define *ipproto-tcp* 6)
(define *tcp-nodelay* 1)
(define *f-setfl* 4)
(define *o-nonblock* 2048)

(define *health-resp-bv*
  (string->utf8 "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: keep-alive\r\n\r\nok"))
(define *health-resp-len* (bytevector-length *health-resp-bv*))

(define *json-prefix-bv*
  (string->utf8 "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 27\r\nConnection: keep-alive\r\n\r\n{\"status\":\"ok\",\"worker\":"))
(define *json-suffix-bv*
  (string->utf8 "}\r\n"))

(define (make-reuseport-listener port)
  (let ((fd (%to-fixnum (%raw-syscall (%to-raw 41) (%to-raw 2) (%to-raw (+ 1 *sock-nonblock-cloexec*)) (%to-raw 0) 0 0 0))))
    (if (< fd 0) (error "socket() failed" fd))
    (let ((one (make-bytevector 4 0)))
      (bytevector-u8-set! one 0 1)
      (%raw-syscall (%to-raw 54) (%to-raw fd) (%to-raw *sol-socket*) (%to-raw *so-reuseaddr*) (%ptr-add (%ptr-untag one) 8) (%to-raw 4) 0)
      (%raw-syscall (%to-raw 54) (%to-raw fd) (%to-raw *sol-socket*) (%to-raw *so-reuseport*) (%ptr-add (%ptr-untag one) 8) (%to-raw 4) 0))
    (let ((addr (make-bytevector 16 0)))
      (bytevector-u8-set! addr 0 2)
      (bytevector-u8-set! addr 2 (quotient port 256))
      (bytevector-u8-set! addr 3 (modulo port 256))
      (bytevector-u8-set! addr 4 127)
      (bytevector-u8-set! addr 7 1)
      (let ((rc (%to-fixnum (%raw-syscall (%to-raw 49) (%to-raw fd) (%ptr-add (%ptr-untag addr) 8) (%to-raw 16) 0 0 0))))
        (if (< rc 0) (error "bind() failed" rc)))
      (let ((lrc (%to-fixnum (%raw-syscall (%to-raw 50) (%to-raw fd) (%to-raw 1024) 0 0 0 0))))
        (if (< lrc 0) (error "listen() failed" lrc)))
      (let ((len-bv (make-bytevector 4 0)))
        (bytevector-u8-set! len-bv 0 16)
        (%raw-syscall (%to-raw 51) (%to-raw fd) (%ptr-add (%ptr-untag addr) 8) (%ptr-add (%ptr-untag len-bv) 8) 0 0 0)
        (cons fd (+ (* (bytevector-u8-ref addr 2) 256) (bytevector-u8-ref addr 3)))))))

(define (set-fd-nonblock-nodelay! fd)
  (%raw-syscall (%to-raw 72) (%to-raw fd) (%to-raw *f-setfl*) (%to-raw *o-nonblock*) 0 0 0)
  (let ((one (make-bytevector 4 0)))
    (bytevector-u8-set! one 0 1)
    (%raw-syscall (%to-raw 54) (%to-raw fd) (%to-raw *ipproto-tcp*) (%to-raw *tcp-nodelay*) (%ptr-add (%ptr-untag one) 8) (%to-raw 4) 0)))

(define (raw-send-all fd bv len)
  (let loop ((sent 0))
    (if (>= sent len)
        #t
        (let ((rc (%to-fixnum (%raw-syscall (%to-raw 44) (%to-raw fd)
                                            (%ptr-add (%ptr-untag bv) (+ 8 sent))
                                            (%to-raw (- len sent))
                                            (%to-raw 16384) 0 0)))) ; MSG_NOSIGNAL
          (cond
            ((> rc 0) (loop (+ sent rc)))
            ((= rc -4) (loop sent))
            ((= rc -11) (loop sent))
            (else #f))))))

(define (handle-http-bytes! fd wid buf n)
  ;; Fast path: check GET /json vs GET /health (byte 5 == 'j' (106) or 'h' (104))
  (if (and (>= n 10) (= (bytevector-u8-ref buf 5) 106))
      ;; Allocating JSON response path (exercises concurrent TLAB + STW GC!)
      (let* ((resp (string-append "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 26\r\nConnection: keep-alive\r\n\r\n{\"status\":\"ok\",\"worker\":"
                                  (number->string wid) "}\n"))
             (rbv (string->utf8 resp)))
        (raw-send-all fd rbv (bytevector-length rbv)))
      ;; Zero-alloc /health response path
      (raw-send-all fd *health-resp-bv* *health-resp-len*)))

(define (run-worker-io-uring! wid lfd stop-box ready-box)
  (let* ((ring (make-io-uring 2048))
         (mapped? (io-uring-ring-mapped? ring))
         (rx-buf (make-bytevector 1024 0))
         (armed (make-bytevector *max-fds* 0))
         (ts (make-bytevector 16 0)))
    ;; 100 ms timeout
    (bytevector-u8-set! ts 8 0)
    (bytevector-u8-set! ts 9 225)
    (bytevector-u8-set! ts 10 245)
    (bytevector-u8-set! ts 11 5)
    (if (not mapped?)
        (begin
          ;; Safe epoll fallback inside worker OS thread
          (io-uring-close! ring)
          (run-worker-epoll! wid lfd stop-box ready-box))
        (begin
          (io-uring-real-submit-accept! ring lfd *sock-nonblock-cloexec* 1)
          (atomic-fetch-add! ready-box 1)
          (let ev-loop ((pending 1) (to-armed? #f))
            (if (= (atomic-ref stop-box) 1)
                (begin (io-uring-close! ring) (%raw-syscall (%to-raw 3) (%to-raw lfd) 0 0 0 0 0) #t)
                (let* ((p2 (if (not to-armed?)
                               (if (io-uring-real-submit-timeout! ring ts 0 0 3) (+ pending 1) pending)
                               pending)))
                  (io-uring-real-enter! ring p2 1 IORING_ENTER_GETEVENTS)
                  (let reap-loop ((new-pend 0) (new-to? to-armed?))
                    (let ((cqe (io-uring-real-reap! ring)))
                      (if (not cqe)
                          (ev-loop new-pend new-to?)
                          (let ((ud (car cqe))
                                (res (cadr cqe)))
                            (cond
                              ((= ud 1) ; ACCEPT
                               (let ((p1 (if (io-uring-real-submit-accept! ring lfd *sock-nonblock-cloexec* 1)
                                             (+ new-pend 1) new-pend)))
                                 (if (and (>= res 0) (< res *max-fds*))
                                     (begin
                                       (set-fd-nonblock-nodelay! res)
                                       (bytevector-u8-set! armed res 1)
                                       (let ((p2 (if (io-uring-real-submit-poll-add! ring res *pollin* (+ 16 res))
                                                     (+ p1 1) p1)))
                                         (reap-loop p2 new-to?)))
                                     (reap-loop p1 new-to?))))
                              ((= ud 3) ; TIMEOUT
                               (reap-loop new-pend #f))
                              ((>= ud 16) ; Client POLL_ADD
                               (let ((cfd (- ud 16)))
                                 (bytevector-u8-set! armed cfd 0)
                                 (if (< res 0)
                                     (begin (%raw-syscall (%to-raw 3) (%to-raw cfd) 0 0 0 0 0) (reap-loop new-pend new-to?))
                                     (let ((nr (%to-fixnum (%raw-syscall (%to-raw 45) (%to-raw cfd) (%ptr-add (%ptr-untag rx-buf) 8) (%to-raw 1024) (%to-raw 0) 0 0))))
                                       (cond
                                         ((= nr -11)
                                          (bytevector-u8-set! armed cfd 1)
                                          (let ((p1 (if (io-uring-real-submit-poll-add! ring cfd *pollin* ud) (+ new-pend 1) new-pend)))
                                            (reap-loop p1 new-to?)))
                                         ((<= nr 0)
                                          (%raw-syscall (%to-raw 3) (%to-raw cfd) 0 0 0 0 0)
                                          (reap-loop new-pend new-to?))
                                         (else
                                          (let ((ok? (handle-http-bytes! cfd wid rx-buf nr)))
                                            (if ok?
                                                (begin
                                                  (bytevector-u8-set! armed cfd 1)
                                                  (let ((p1 (if (io-uring-real-submit-poll-add! ring cfd *pollin* ud) (+ new-pend 1) new-pend)))
                                                    (reap-loop p1 new-to?)))
                                                (begin
                                                  (%raw-syscall (%to-raw 3) (%to-raw cfd) 0 0 0 0 0)
                                                  (reap-loop new-pend new-to?))))))))))
                              (else
                               (reap-loop new-pend new-to?))))))))))))))

(define (run-worker-epoll! wid lfd stop-box ready-box)
  (let ((epfd (%to-fixnum (%raw-syscall (%to-raw 291) (%to-raw 524288) 0 0 0 0 0)))
        (ev (make-bytevector 12 0))
        (evs (make-bytevector (* 64 12) 0))
        (rx-buf (make-bytevector 1024 0)))
    (bytevector-u8-set! ev 0 1)
    (bytevector-u8-set! ev 4 (bitwise-and lfd 255))
    (bytevector-u8-set! ev 5 (bitwise-and (quotient lfd 256) 255))
    (%raw-syscall (%to-raw 233) (%to-raw epfd) (%to-raw 1) (%to-raw lfd) (%ptr-add (%ptr-untag ev) 8) 0 0)
    (atomic-fetch-add! ready-box 1)
    (let eloop ()
      (if (= (atomic-ref stop-box) 1)
          (begin (%raw-syscall (%to-raw 3) (%to-raw epfd) 0 0 0 0 0) (%raw-syscall (%to-raw 3) (%to-raw lfd) 0 0 0 0 0) #t)
          (let ((nev (%to-fixnum (%raw-syscall (%to-raw 232) (%to-raw epfd) (%ptr-add (%ptr-untag evs) 8) (%to-raw 64) (%to-raw 100) 0 0))))
            (let ploop ((i 0))
              (if (< i nev)
                  (let* ((off (+ (* i 12) 4))
                         (cfd (+ (bytevector-u8-ref evs off)
                                 (+ (* (bytevector-u8-ref evs (+ off 1)) 256)
                                    (* (bytevector-u8-ref evs (+ off 2)) 65536)))))
                    (if (= cfd lfd)
                        (let aloop ()
                          (let ((pfd (%to-fixnum (%raw-syscall (%to-raw 288) (%to-raw lfd) 0 0 (%to-raw *sock-nonblock-cloexec*) 0 0))))
                            (if (>= pfd 0)
                                (begin
                                  (set-fd-nonblock-nodelay! pfd)
                                  (bytevector-u8-set! ev 0 1)
                                  (bytevector-u8-set! ev 4 (bitwise-and pfd 255))
                                  (bytevector-u8-set! ev 5 (bitwise-and (quotient pfd 256) 255))
                                  (%raw-syscall (%to-raw 233) (%to-raw epfd) (%to-raw 1) (%to-raw pfd) (%ptr-add (%ptr-untag ev) 8) 0 0)
                                  (aloop)))))
                        (let ((nr (%to-fixnum (%raw-syscall (%to-raw 45) (%to-raw cfd) (%ptr-add (%ptr-untag rx-buf) 8) (%to-raw 1024) (%to-raw 0) 0 0))))
                          (if (<= nr 0)
                              (if (not (= nr -11))
                                  (begin
                                    (%raw-syscall (%to-raw 233) (%to-raw epfd) (%to-raw 2) (%to-raw cfd) 0 0 0)
                                    (%raw-syscall (%to-raw 3) (%to-raw cfd) 0 0 0 0 0)))
                              (if (not (handle-http-bytes! cfd wid rx-buf nr))
                                  (begin
                                    (%raw-syscall (%to-raw 233) (%to-raw epfd) (%to-raw 2) (%to-raw cfd) 0 0 0)
                                    (%raw-syscall (%to-raw 3) (%to-raw cfd) 0 0 0 0 0))))))
                    (ploop (+ i 1)))))
            (eloop))))))

(define (main)
  ;; Ignore SIGPIPE
  (let ((act (make-bytevector 32 0)))
    (bytevector-u8-set! act 0 1)
    (%raw-syscall (%to-raw 13) (%to-raw 13) (%ptr-add (%ptr-untag act) 8) 0 (%to-raw 8) 0 0))
  (let* ((lp0 (make-reuseport-listener 0))
         (lfd0 (car lp0))
         (port (cdr lp0))
         (stop-box (make-atomic-box 0))
         (ready-box (make-atomic-box 0))
         (force-epoll? (let ((v (get-environment-variable "PROTEUS_IO_BACKEND")))
                         (and (string? v) (string=? v "epoll"))))
         (probe-ring (if force-epoll? #f (make-io-uring 16)))
         (use-uring? (and probe-ring (io-uring-ring-mapped? probe-ring))))
    (if probe-ring (io-uring-close! probe-ring))
    (let ((runner (if use-uring? run-worker-io-uring! run-worker-epoll!)))
      (let sp ((w 1))
        (if (< w 4)
            (let* ((lp (make-reuseport-listener port))
                   (wfd (car lp)))
              (spawn-native-thread (lambda (wid) (runner wid wfd stop-box ready-box)) w)
              (sp (+ w 1)))))
      (display "BACKEND=")
      (display (if use-uring? "io_uring" "epoll"))
      (newline)
      (display "LISTENING ")
      (display port)
      (newline)
      (flush-output-port)
      (runner 0 lfd0 stop-box ready-box))))

(main)
EOF

echo "=== Building M:N 4-OS-Thread + Real io_uring HTTP Server Benchmark Binary ==="
env PROTEUS_GC_PROFILE=compiler "$COMPILER" "$TMP_DIR/mn_http_bench_in.scm" > "$TMP_DIR/mn_http_bench.s"
"$AS" $ASFLAGS "$TMP_DIR/mn_http_bench.s" -o "$TMP_DIR/mn_http_bench.o"
"$LD" $LDFLAGS "$TMP_DIR/mn_http_bench.o" build/proteus_stdlib_gc.o build/context.o build/thread.o build/futex.o build/io_uring.o -o "$TMP_DIR/mn_http_bench"

echo "=== Building Prefork 4-Process Reference Binary ==="
./build/proteus-modular --target=elf -o "$TMP_DIR/prefork_http" examples/http/concurrent_http_server.scm

python3 - "$TMP_DIR/mn_http_bench" "$TMP_DIR/prefork_http" <<'PY'
import os, signal, socket, subprocess, sys, threading, time

mn_bin, prefork_bin = sys.argv[1], sys.argv[2]

def tree_rss_hwm_kib(root_pid):
    pids = [root_pid]
    try:
        for entry in os.listdir("/proc"):
            if entry.isdigit():
                p = int(entry)
                if p == root_pid:
                    continue
                try:
                    with open(f"/proc/{p}/status") as f:
                        for line in f:
                            if line.startswith("PPid:") and int(line.split()[1]) == root_pid:
                                pids.append(p)
                                break
                except OSError:
                    pass
    except OSError:
        pass
    total_rss = 0
    total_hwm = 0
    total_threads = 0
    for p in pids:
        try:
            with open(f"/proc/{p}/status") as f:
                for line in f:
                    if line.startswith("VmRSS:"):
                        total_rss += int(line.split()[1])
                    elif line.startswith("VmHWM:"):
                        total_hwm += int(line.split()[1])
                    elif line.startswith("Threads:"):
                        total_threads += int(line.split()[1])
        except OSError:
            pass
    return len(pids), total_threads, total_rss, total_hwm

def bench(label, cmd, env_extra, path, conns, reqs_per_conn):
    env = os.environ.copy()
    env.pop("PROTEUS_GC_PROFILE", None)
    env.pop("PROTEUS_IO_BACKEND", None)
    env.update(env_extra)
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
    backend = "prefork-epoll"
    port = None
    deadline = time.perf_counter() + 15.0
    while time.perf_counter() < deadline:
        line = proc.stdout.readline()
        if not line:
            if proc.poll() is not None:
                raise RuntimeError(f"{label} exited early: {proc.stderr.read()}")
            time.sleep(0.01)
            continue
        if line.startswith("BACKEND="):
            backend = line.strip().split("=", 1)[1]
        elif line.startswith("LISTENING "):
            port = int(line.split()[1])
            break
    assert port is not None, f"{label}: no LISTENING port"
    time.sleep(0.05)

    # Open 1000 persistent Keep-Alive connections in batches to stay under listen backlog
    socks = []
    for i in range(conns):
        s = socket.create_connection(("127.0.0.1", port), timeout=10.0)
        s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        socks.append(s)

    req_bytes = f"GET {path} HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".encode("ascii")
    errs = [0]
    done = [0]
    lock = threading.Lock()
    barrier = threading.Barrier(8)

    def worker(slice_socks):
        local_err = 0
        local_ok = 0
        barrier.wait()
        for r in range(reqs_per_conn):
            for s in slice_socks:
                try:
                    s.sendall(req_bytes)
                    buf = b""
                    while b"\r\n\r\n" not in buf:
                        c = s.recv(4096)
                        if not c:
                            raise RuntimeError("eof")
                        buf += c
                    idx = buf.index(b"\r\n\r\n")
                    head = buf[:idx]
                    rest = buf[idx + 4:]
                    clen = 0
                    for h in head.split(b"\r\n")[1:]:
                        if h.lower().startswith(b"content-length:"):
                            clen = int(h.split(b":", 1)[1].strip())
                    while len(rest) < clen:
                        c = s.recv(4096)
                        if not c:
                            raise RuntimeError("eof body")
                        rest += c
                    if b"200 OK" not in head:
                        local_err += 1
                    else:
                        local_ok += 1
                except Exception:
                    local_err += 1
        with lock:
            errs[0] += local_err
            done[0] += local_ok

    t0 = time.perf_counter()
    threads = []
    chunk = (conns + 7) // 8
    for k in range(8):
        part = socks[k*chunk:(k+1)*chunk]
        th = threading.Thread(target=worker, args=(part,))
        th.start()
        threads.append(th)
    for th in threads:
        th.join()
    elapsed = time.perf_counter() - t0
    nprocs, nthreads, rss_kib, hwm_kib = tree_rss_hwm_kib(proc.pid)

    for s in socks:
        try:
            s.close()
        except OSError:
            pass
    proc.terminate()
    try:
        proc.wait(timeout=3.0)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()

    rps = done[0] / elapsed if elapsed > 0 else 0
    print(f"  {label:38s} | backend={backend:13s} | procs={nprocs} thr={nthreads} | ok={done[0]:5d} err={errs[0]} | {rps:8.0f} req/s | RSS={rss_kib/1024:6.2f} MiB | Peak={hwm_kib/1024:6.2f} MiB")
    assert errs[0] == 0, f"{label} had {errs[0]} errors!"

print("=== w=4, c=1000 Keep-Alive Benchmark: GET /health (15,000 reqs) ===")
bench("Prefork 4-proc (low-rss)", [prefork_bin, "0", "--workers", "4"], {"PROTEUS_GC_PROFILE": "low-rss"}, "/health", 1000, 15)
bench("M:N 4-thr + io_uring (low-rss)", [mn_bin], {"PROTEUS_GC_PROFILE": "low-rss", "PROTEUS_IO_BACKEND": "io_uring"}, "/health", 1000, 15)
bench("M:N 4-thr + epoll fb (low-rss)", [mn_bin], {"PROTEUS_GC_PROFILE": "low-rss", "PROTEUS_IO_BACKEND": "epoll"}, "/health", 1000, 15)

print("=== w=4, c=1000 Keep-Alive Benchmark: GET /json alloc (15,000 reqs) ===")
bench("Prefork 4-proc (server)", [prefork_bin, "0", "--workers", "4"], {"PROTEUS_GC_PROFILE": "server"}, "/json", 1000, 15)
bench("Prefork 4-proc (low-rss)", [prefork_bin, "0", "--workers", "4"], {"PROTEUS_GC_PROFILE": "low-rss"}, "/json", 1000, 15)
bench("M:N 4-thr + io_uring (low-rss)", [mn_bin], {"PROTEUS_GC_PROFILE": "low-rss", "PROTEUS_IO_BACKEND": "io_uring"}, "/json", 1000, 15)
bench("M:N 4-thr + epoll fb (low-rss)", [mn_bin], {"PROTEUS_GC_PROFILE": "low-rss", "PROTEUS_IO_BACKEND": "epoll"}, "/json", 1000, 15)
PY
