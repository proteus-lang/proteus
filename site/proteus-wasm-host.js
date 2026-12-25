// Zero-dependency browser & Node.js ES Module host shim for Proteus --target=wasm-js (Issue #1188).
// Implements the `env.*` virtual I/O import contract with strict linear memory bounds checks
// (CWE-125/787) and output byte caps (CWE-400). No dynamic code evaluation, HTML injection, or Node-only APIs.

const textDecoder = new TextDecoder("utf-8", { fatal: false });
const textEncoder = new TextEncoder();

function encodeStdin(stdin) {
  if (stdin instanceof Uint8Array) {
    return new Uint8Array(stdin);
  }
  if (typeof stdin === "string") {
    return textEncoder.encode(stdin);
  }
  return new Uint8Array(0);
}

function nowNsBigInt() {
  if (typeof globalThis.performance !== "undefined" && typeof globalThis.performance.now === "function") {
    const ms = globalThis.performance.now();
    return BigInt(Math.max(0, Math.round(ms * 1e6)));
  }
  return BigInt(Date.now()) * 1000000n;
}

export function createProteusHost({
  memory = null,
  stdin = "",
  onStdout = null,
  onStderr = null,
  maxOutputBytes = 1024 * 1024,
  onIo = null,
  virtualNet = null,
} = {}) {
  let activeMemory = memory;
  let stdinBytes = encodeStdin(stdin);
  let stdinPos = 0;
  let stdoutChunks = [];
  let stderrChunks = [];
  let stdoutBytes = 0;
  let stderrBytes = 0;
  let outputCap = Number.isInteger(maxOutputBytes) && maxOutputBytes >= 0 ? maxOutputBytes : 1024 * 1024;
  let clockOriginNs = nowNsBigInt();

  function validRange(ptr, len) {
    if (!activeMemory || !(activeMemory.buffer instanceof ArrayBuffer)) {
      return false;
    }
    if (!Number.isInteger(ptr) || !Number.isInteger(len)) {
      return false;
    }
    if (ptr < 0 || len < 0) {
      return false;
    }
    const byteLen = activeMemory.buffer.byteLength;
    if (ptr > byteLen || len > byteLen - ptr) {
      return false;
    }
    return true;
  }

  function proteus_host_write(fd, ptr, len) {
    const f = fd | 0;
    const p = ptr | 0;
    const n = len | 0;
    if (f !== 1 && f !== 2) {
      return -1;
    }
    if (!validRange(p, n)) {
      return -1;
    }
    if (n === 0) {
      return 0;
    }
    const isStdout = f === 1;
    const used = isStdout ? stdoutBytes : stderrBytes;
    if (n > outputCap - used) {
      return -1;
    }
    const slice = new Uint8Array(activeMemory.buffer, p, n);
    const text = textDecoder.decode(slice);
    if (isStdout) {
      stdoutChunks.push(text);
      stdoutBytes += n;
      if (typeof onStdout === "function") {
        onStdout(text);
      }
    } else {
      stderrChunks.push(text);
      stderrBytes += n;
      if (typeof onStderr === "function") {
        onStderr(text);
      }
    }
    return n;
  }

  function proteus_host_read(fd, ptr, len) {
    const f = fd | 0;
    const p = ptr | 0;
    const n = len | 0;
    if (f !== 0) {
      return -1;
    }
    if (!validRange(p, n)) {
      return -1;
    }
    if (n === 0 || stdinPos >= stdinBytes.length) {
      return 0;
    }
    const avail = stdinBytes.length - stdinPos;
    const count = n < avail ? n : avail;
    const view = new Uint8Array(activeMemory.buffer, p, count);
    view.set(stdinBytes.subarray(stdinPos, stdinPos + count));
    stdinPos += count;
    return count;
  }

  function proteus_host_clock_ns() {
    const now = nowNsBigInt();
    return now >= clockOriginNs ? now - clockOriginNs : 0n;
  }

  function concatUint8(chunks) {
    let total = 0;
    for (let i = 0; i < chunks.length; i += 1) {
      total += chunks[i].byteLength;
    }
    const out = new Uint8Array(total);
    let off = 0;
    for (let i = 0; i < chunks.length; i += 1) {
      out.set(chunks[i], off);
      off += chunks[i].byteLength;
    }
    return out;
  }

  function encodeRequestBytes(req) {
    if (req instanceof Uint8Array) {
      return new Uint8Array(req);
    }
    if (typeof req === "string") {
      return textEncoder.encode(req);
    }
    if (req && typeof req === "object") {
      if (req.bytes instanceof Uint8Array) {
        return new Uint8Array(req.bytes);
      }
      if (typeof req.raw === "string") {
        return textEncoder.encode(req.raw);
      }
    }
    return new Uint8Array(0);
  }

  let fallbackRngState = 0x9e3779b9;

  function fillRandomBytes(ptr, len) {
    if (!validRange(ptr, len)) {
      return -14; // -EFAULT
    }
    const n = Math.min(len, 4096);
    const out = new Uint8Array(activeMemory.buffer, ptr, n);
    if (typeof globalThis.crypto !== "undefined" && typeof globalThis.crypto.getRandomValues === "function") {
      globalThis.crypto.getRandomValues(out);
    } else {
      for (let i = 0; i < n; i += 1) {
        let x = fallbackRngState | 0;
        x ^= x << 13;
        x ^= x >>> 17;
        x ^= x << 5;
        fallbackRngState = x;
        out[i] = x & 0xff;
      }
    }
    return n;
  }

  // Opt-in in-memory virtual loopback socket layer (Issue #1238).
  // Activated only when `virtualNet` is passed; preserves 4-import contract and CWE-125/400/787 checks.
  function createVirtualNet(cfg) {
    const maxFds = Number.isInteger(cfg.maxFds) && cfg.maxFds > 0 ? Math.min(cfg.maxFds, 256) : 64;
    const maxBufBytes = Number.isInteger(cfg.maxBufBytes) && cfg.maxBufBytes > 0 ? Math.min(cfg.maxBufBytes, 1024 * 1024) : 65536;
    const maxRequests = Number.isInteger(cfg.maxRequests) && cfg.maxRequests > 0 ? Math.min(cfg.maxRequests, 64) : 16;
    const FD_BASE = 1000;
    const fds = new Map();
    const listeningPorts = new Map();
    const queue = [];
    const exchanges = [];
    let nextFd = FD_BASE;
    let nextExId = 1;

    const rawReqs = Array.isArray(cfg.requests) ? cfg.requests : [];
    const reqCap = Math.min(rawReqs.length, maxRequests);
    for (let i = 0; i < reqCap; i += 1) {
      const encoded = encodeRequestBytes(rawReqs[i]);
      const clamped = encoded.byteLength > maxBufBytes ? encoded.subarray(0, maxBufBytes) : encoded;
      queue.push(clamped);
    }

    function allocFd(sock) {
      if (fds.size >= maxFds) {
        return -24; // -EMFILE
      }
      for (let tries = 0; tries < maxFds * 2; tries += 1) {
        const fd = nextFd;
        nextFd = nextFd >= FD_BASE + maxFds * 4 ? FD_BASE : nextFd + 1;
        if (!fds.has(fd)) {
          sock.fd = fd;
          fds.set(fd, sock);
          return fd;
        }
      }
      return -24;
    }

    function parsePort(addrPtr, addrLen) {
      if (!validRange(addrPtr, addrLen) || addrLen < 4) {
        return -14; // -EFAULT
      }
      const dv = new DataView(activeMemory.buffer, addrPtr, addrLen);
      const port = dv.getUint16(2, false);
      return port > 0 ? port : 8080;
    }

    function writeSockAddrIn(addrPtr, lenPtr, port) {
      if (addrPtr !== 0) {
        if (!validRange(addrPtr, 16)) {
          return -14;
        }
        const b = new Uint8Array(activeMemory.buffer, addrPtr, 16);
        b.fill(0);
        b[0] = 2; // AF_INET (LE u16)
        b[1] = 0;
        b[2] = (port >> 8) & 0xff;
        b[3] = port & 0xff;
        b[4] = 127;
        b[5] = 0;
        b[6] = 0;
        b[7] = 1;
      }
      if (lenPtr !== 0) {
        if (!validRange(lenPtr, 4)) {
          return -14;
        }
        new DataView(activeMemory.buffer).setUint32(lenPtr, 16, true);
      }
      return 0;
    }

    function handleIo(op, a0, a1, a2) {
      // 318: getrandom(buf, len, flags)
      if (op === 318) {
        return fillRandomBytes(a0, a1);
      }
      // 41: socket(domain, type, proto)
      if (op === 41) {
        return allocFd({
          kind: "socket",
          port: 0,
          listening: false,
          rxBuf: new Uint8Array(0),
          rxPos: 0,
          txChunks: [],
          txBytes: 0,
          peerFd: 0,
          shutRd: false,
          shutWr: false,
          exchange: null,
        });
      }
      const sock = fds.get(a0);
      if (!sock) {
        return -9; // -EBADF
      }
      // 49: bind(fd, addr, addrlen)
      if (op === 49) {
        const port = parsePort(a1, a2);
        if (port < 0) return port;
        sock.port = port;
        return 0;
      }
      // 50: listen(fd, backlog)
      if (op === 50) {
        sock.listening = true;
        const p = sock.port > 0 ? sock.port : 8080;
        sock.port = p;
        listeningPorts.set(p, sock.fd);
        return 0;
      }
      // 51: getsockname(fd, addr, lenPtr)
      if (op === 51) {
        return writeSockAddrIn(a1, a2, sock.port > 0 ? sock.port : 8080);
      }
      // 43: accept(fd, addr, lenPtr)
      if (op === 43) {
        if (!sock.listening) {
          return -22; // -EINVAL
        }
        if (queue.length === 0) {
          return -125; // -ECANCELED (clean stop when queue is drained)
        }
        const reqBytes = queue.shift();
        const exchange = {
          id: nextExId,
          requestBytes: reqBytes,
          responseChunks: [],
        };
        nextExId += 1;
        exchanges.push(exchange);
        const peerFd = allocFd({
          kind: "peer",
          port: sock.port,
          listening: false,
          rxBuf: reqBytes,
          rxPos: 0,
          txChunks: exchange.responseChunks,
          txBytes: 0,
          peerFd: 0,
          shutRd: false,
          shutWr: false,
          exchange,
        });
        if (peerFd < 0) {
          return peerFd;
        }
        const wrc = writeSockAddrIn(a1, a2, 40000 + (peerFd - FD_BASE));
        if (wrc < 0) {
          fds.delete(peerFd);
          return wrc;
        }
        return peerFd;
      }
      // 42: connect(fd, addr, addrlen)
      if (op === 42) {
        const port = parsePort(a1, a2);
        if (port < 0) return port;
        if (!listeningPorts.has(port)) {
          return -111; // -ECONNREFUSED
        }
        sock.port = port;
        return 0;
      }
      // 45: recvfrom(fd, buf, len)
      if (op === 45) {
        if (!validRange(a1, a2)) {
          return -14;
        }
        if (sock.shutRd || a2 === 0 || sock.rxPos >= sock.rxBuf.byteLength) {
          return 0;
        }
        const avail = sock.rxBuf.byteLength - sock.rxPos;
        const n = a2 < avail ? a2 : avail;
        new Uint8Array(activeMemory.buffer, a1, n).set(sock.rxBuf.subarray(sock.rxPos, sock.rxPos + n));
        sock.rxPos += n;
        return n;
      }
      // 44: sendto(fd, buf, len)
      if (op === 44) {
        if (!validRange(a1, a2)) {
          return -14;
        }
        if (sock.shutWr) {
          return -32; // -EPIPE
        }
        if (a2 === 0) {
          return 0;
        }
        if (sock.txBytes + a2 > maxBufBytes) {
          return -12; // -ENOMEM (CWE-400)
        }
        const copy = new Uint8Array(a2);
        copy.set(new Uint8Array(activeMemory.buffer, a1, a2));
        sock.txChunks.push(copy);
        sock.txBytes += a2;
        return a2;
      }
      // 48: shutdown(fd, how)
      if (op === 48) {
        if (a1 === 0 || a1 === 2) sock.shutRd = true;
        if (a1 === 1 || a1 === 2) sock.shutWr = true;
        return 0;
      }
      // 3: close(fd)
      if (op === 3) {
        if (sock.listening && listeningPorts.get(sock.port) === sock.fd) {
          listeningPorts.delete(sock.port);
        }
        fds.delete(sock.fd);
        return 0;
      }
      return -38; // -ENOSYS
    }

    function getExchanges() {
      return exchanges.map((ex) => ({
        id: ex.id,
        requestBytes: new Uint8Array(ex.requestBytes),
        responseBytes: concatUint8(ex.responseChunks),
      }));
    }

    return { handleIo, getExchanges };
  }

  let vnet = virtualNet && typeof virtualNet === "object" ? createVirtualNet(virtualNet) : null;

  function proteus_host_io(op, arg0, arg1, arg2) {
    const code = op | 0;
    if (vnet) {
      return vnet.handleIo(code, arg0 | 0, arg1 | 0, arg2 | 0) | 0;
    }
    // 318: getrandom(buf, len, flags) — safe CSPRNG entropy for (srfi 27) even without virtualNet (Issue #1234)
    if (code === 318) {
      return fillRandomBytes(arg0 | 0, arg1 | 0) | 0;
    }
    if (typeof onIo === "function") {
      return onIo(code, arg0 | 0, arg1 | 0, arg2 | 0) | 0;
    }
    return -1;
  }

  const imports = {
    env: {
      proteus_host_write,
      proteus_host_read,
      proteus_host_clock_ns,
      proteus_host_io,
    },
  };

  function setMemory(mem) {
    activeMemory = mem;
  }

  function getStdout() {
    return stdoutChunks.join("");
  }

  function getStderr() {
    return stderrChunks.join("");
  }

  function getVirtualNetExchanges() {
    return vnet ? vnet.getExchanges() : [];
  }

  function reset(nextStdin = undefined, nextVirtualNet = undefined) {
    if (nextStdin !== undefined) {
      stdinBytes = encodeStdin(nextStdin);
    }
    if (nextVirtualNet !== undefined) {
      vnet = nextVirtualNet && typeof nextVirtualNet === "object" ? createVirtualNet(nextVirtualNet) : null;
    }
    stdinPos = 0;
    stdoutChunks = [];
    stderrChunks = [];
    stdoutBytes = 0;
    stderrBytes = 0;
    clockOriginNs = nowNsBigInt();
  }

  return {
    imports,
    setMemory,
    getStdout,
    getStderr,
    getVirtualNetExchanges,
    reset,
  };
}
