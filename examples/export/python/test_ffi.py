#!/usr/bin/env python3
"""Python ctypes FFI roundtrip, boundary-error, and multithreaded test (#1138)."""

from __future__ import annotations

import ctypes
import sys
from concurrent.futures import ThreadPoolExecutor


def load_lib(so_path: str) -> ctypes.CDLL:
    lib = ctypes.CDLL(so_path)
    lib.discount_ctx_create.argtypes = [ctypes.c_size_t, ctypes.c_uint64]
    lib.discount_ctx_create.restype = ctypes.c_void_p
    lib.discount_ctx_reset.argtypes = [ctypes.c_void_p]
    lib.discount_ctx_reset.restype = None
    lib.discount_ctx_destroy.argtypes = [ctypes.c_void_p]
    lib.discount_ctx_destroy.restype = None
    lib.discount_ctx_last_error.argtypes = [ctypes.c_void_p]
    lib.discount_ctx_last_error.restype = ctypes.c_int32

    lib.discount_eval_discount.argtypes = [ctypes.c_void_p, ctypes.c_int64, ctypes.c_int64]
    lib.discount_eval_discount.restype = ctypes.c_int64

    lib.discount_checksum_bytes.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t]
    lib.discount_checksum_bytes.restype = ctypes.c_int64

    lib.discount_echo_bytes.argtypes = [
        ctypes.c_void_p,
        ctypes.c_void_p,
        ctypes.c_size_t,
        ctypes.c_void_p,
        ctypes.c_size_t,
        ctypes.POINTER(ctypes.c_size_t),
    ]
    lib.discount_echo_bytes.restype = ctypes.c_int32
    return lib


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: test_ffi.py <path-to-libdiscount.so>", file=sys.stderr)
        return 2
    lib = load_lib(sys.argv[1])

    ctx = lib.discount_ctx_create(65536, 100)
    assert ctx, "ctx_create failed"
    try:
        # 1. Scalar roundtrip
        assert lib.discount_eval_discount(ctx, 2, 1000) == 800
        assert lib.discount_eval_discount(ctx, 1, 1000) == 900
        assert lib.discount_eval_discount(ctx, 0, 1000) == 1000

        # 2. bytes-slice roundtrip
        payload = b"proteus-ffi"
        expected_sum = sum(payload)
        assert lib.discount_checksum_bytes(ctx, payload, len(payload)) == expected_sum

        # 3. bytes-out roundtrip
        out_buf = ctypes.create_string_buffer(64)
        out_len = ctypes.c_size_t(0)
        rc = lib.discount_echo_bytes(ctx, payload, len(payload), out_buf, 64, ctypes.byref(out_len))
        assert rc == 0 and out_len.value == len(payload)
        assert out_buf.raw[: out_len.value] == payload

        # 4. Negative boundary checks (no host crash!)
        assert lib.discount_eval_discount(None, 2, 1000) == -1
        assert lib.discount_checksum_bytes(ctx, None, 8) == -1
        small_buf = ctypes.create_string_buffer(4)
        rc_small = lib.discount_echo_bytes(ctx, payload, len(payload), small_buf, 4, ctypes.byref(out_len))
        assert rc_small == -5, f"expected -5 (BUFFER_TOO_SMALL), got {rc_small}"

        # 5. Fuel exhaustion & reset
        fctx = lib.discount_ctx_create(65536, 2)
        try:
            assert lib.discount_eval_discount(fctx, 1, 100) == 90
            assert lib.discount_eval_discount(fctx, 2, 100) == 80
            assert lib.discount_eval_discount(fctx, 2, 100) == -3
            lib.discount_ctx_reset(fctx)
            assert lib.discount_eval_discount(fctx, 2, 100) == 80
        finally:
            lib.discount_ctx_destroy(fctx)

        # 6. Multi-threaded parallel stress (per-thread ctx, lock-free)
        def worker(tid: int) -> int:
            wctx = lib.discount_ctx_create(65536, 1000)
            assert wctx
            try:
                total = 0
                data = f"worker-{tid}".encode("ascii")
                s = sum(data)
                for _ in range(50):
                    total += lib.discount_eval_discount(wctx, 2, 100)
                    assert lib.discount_checksum_bytes(wctx, data, len(data)) == s
                    lib.discount_ctx_reset(wctx)
                return total
            finally:
                lib.discount_ctx_destroy(wctx)

        with ThreadPoolExecutor(max_workers=8) as ex:
            results = list(ex.map(worker, range(8)))
        assert all(r == 80 * 50 for r in results)
    finally:
        lib.discount_ctx_destroy(ctx)

    print("PASS: Python ctypes FFI (scalar, bytes-slice, bytes-out, boundaries, fuel, 8-thread)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
