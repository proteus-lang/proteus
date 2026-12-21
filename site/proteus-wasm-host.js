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

  function proteus_host_io(op, arg0, arg1, arg2) {
    if (typeof onIo === "function") {
      return onIo(op | 0, arg0 | 0, arg1 | 0, arg2 | 0) | 0;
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

  function reset(nextStdin = undefined) {
    if (nextStdin !== undefined) {
      stdinBytes = encodeStdin(nextStdin);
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
    reset,
  };
}
