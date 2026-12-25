// Service Worker bridge for Proteus Browser Playground virtual HTTP preview (Issue #1239).
// Intercepts only scope-relative `__virtual-http__/*` requests and relays them to the active
// Playground window via MessageChannel. Enforces strict response sanitization, CSP, and 64 KiB cap.

const VIRTUAL_PREFIX = "__virtual-http__/";
const RPC_TIMEOUT_MS = 15000;
const MAX_BODY_BYTES = 65536;
const VIRTUAL_CSP = "default-src 'none'; style-src 'unsafe-inline'; img-src data:; sandbox";
const FORBIDDEN_HEADERS = new Set([
  "set-cookie",
  "clear-site-data",
  "service-worker-allowed",
  "content-security-policy",
  "content-security-policy-report-only",
  "x-frame-options",
]);

function extractVirtualPath(urlStr, scopeStr) {
  if (typeof urlStr !== "string" || typeof scopeStr !== "string") {
    return null;
  }
  const base = scopeStr.endsWith("/") ? scopeStr : `${scopeStr}/`;
  const prefix = `${base}${VIRTUAL_PREFIX}`;
  if (!urlStr.startsWith(prefix)) {
    return null;
  }
  const tail = urlStr.slice(prefix.length);
  return tail.startsWith("/") ? tail : `/${tail}`;
}

function sanitizeVirtualHeaders(rawHeaders, originStr) {
  const safe = new Headers();
  if (Array.isArray(rawHeaders)) {
    for (let i = 0; i < rawHeaders.length; i += 1) {
      const h = rawHeaders[i];
      if (!h || typeof h.name !== "string") continue;
      const lower = h.name.trim().toLowerCase();
      if (!lower || FORBIDDEN_HEADERS.has(lower)) continue;
      const val = typeof h.value === "string" ? h.value : String(h.value || "");
      if (lower === "location") {
        // Reject cross-origin or script-scheme redirects (CWE-601 / CWE-79)
        const trimmed = val.trim();
        if (!trimmed || /^(javascript|data|vbscript):/i.test(trimmed)) continue;
        try {
          const parsed = new URL(trimmed, originStr || "http://127.0.0.1");
          if (originStr && parsed.origin !== originStr) continue;
        } catch (_err) {
          continue;
        }
      }
      if (lower === "content-length") continue;
      safe.set(lower, val);
    }
  }
  safe.set("content-security-policy", VIRTUAL_CSP);
  safe.set("x-content-type-options", "nosniff");
  safe.set("referrer-policy", "no-referrer");
  return safe;
}

function normalizeBodyBytes(body) {
  let bytes;
  if (body instanceof Uint8Array) {
    bytes = body;
  } else if (body instanceof ArrayBuffer) {
    bytes = new Uint8Array(body);
  } else if (typeof body === "string") {
    bytes = new TextEncoder().encode(body);
  } else {
    bytes = new Uint8Array(0);
  }
  if (bytes.byteLength > MAX_BODY_BYTES) {
    return bytes.subarray(0, MAX_BODY_BYTES);
  }
  return bytes;
}

function buildSafeVirtualResponse(payload, originStr) {
  const rawStatus = payload && Number.isInteger(payload.status) ? payload.status : 502;
  const status = rawStatus >= 100 && rawStatus <= 599 ? rawStatus : 502;
  const headers = sanitizeVirtualHeaders(payload ? payload.headers : [], originStr);
  if (!headers.has("content-type")) {
    headers.set("content-type", "text/plain; charset=utf-8");
  }
  const body = status === 204 || status === 304 ? null : normalizeBodyBytes(payload ? payload.bodyBytes : null);
  return new Response(body, { status, headers });
}

function errorResponse(status, text, originStr) {
  return buildSafeVirtualResponse(
    {
      status,
      headers: [{ name: "content-type", value: "text/plain; charset=utf-8" }],
      bodyBytes: text,
    },
    originStr
  );
}

async function forwardVirtualRequest(request, virtualPath) {
  const originStr = (() => {
    try {
      return new URL(self.registration.scope).origin;
    } catch (_err) {
      return "";
    }
  })();
  const clients = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
  const target = clients.find((c) => typeof c.url === "string" && c.url.includes("playground.html")) || clients[0];
  if (!target) {
    return errorResponse(503, "No active Playground window for virtual HTTP server.", originStr);
  }
  const method = request.method || "GET";
  const reqBody = method === "GET" || method === "HEAD" ? "" : await request.text();
  return new Promise((resolve) => {
    const channel = new MessageChannel();
    let settled = false;
    const timer = setTimeout(() => {
      if (settled) return;
      settled = true;
      resolve(errorResponse(504, "Virtual HTTP server timed out.", originStr));
    }, RPC_TIMEOUT_MS);

    channel.port1.onmessage = (ev) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      const data = ev.data || {};
      if (data.error) {
        resolve(errorResponse(502, String(data.error), originStr));
      } else {
        resolve(buildSafeVirtualResponse(data, originStr));
      }
    };

    target.postMessage(
      {
        type: "virtual-http-request",
        method,
        path: virtualPath,
        body: reqBody.slice(0, MAX_BODY_BYTES),
      },
      [channel.port2]
    );
  });
}

if (typeof self !== "undefined" && typeof self.addEventListener === "function") {
  self.addEventListener("install", (event) => {
    event.waitUntil(self.skipWaiting());
  });

  self.addEventListener("activate", (event) => {
    event.waitUntil(self.clients.claim());
  });

  self.addEventListener("fetch", (event) => {
    const scope = self.registration && self.registration.scope ? self.registration.scope : "";
    const virtualPath = extractVirtualPath(event.request.url, scope);
    if (virtualPath === null) {
      return;
    }
    event.respondWith(forwardVirtualRequest(event.request, virtualPath));
  });
}
