package main

/*
#cgo CFLAGS: -I.
#cgo LDFLAGS: -L. -ldiscount
#include "libdiscount.h"
*/
import "C"

import (
	"fmt"
	"os"
	"sync"
	"unsafe"
)

func mustEq(label string, got, want int64) {
	if got != want {
		fmt.Fprintf(os.Stderr, "FAIL [%s]: got %d, want %d\n", label, got, want)
		os.Exit(1)
	}
}

func main() {
	ctx := C.discount_ctx_create(65536, 1000)
	if ctx == nil {
		fmt.Fprintln(os.Stderr, "FAIL: discount_ctx_create returned nil")
		os.Exit(1)
	}
	defer C.discount_ctx_destroy(ctx)

	mustEq("tier2", int64(C.discount_eval_discount(ctx, 2, 1000)), 800)
	mustEq("tier1", int64(C.discount_eval_discount(ctx, 1, 1000)), 900)
	mustEq("null-ctx", int64(C.discount_eval_discount(nil, 2, 1000)), C.PROTEUS_ERR_INVALID_ARG)

	payload := []byte("proteus-go")
	var expected int64
	for _, b := range payload {
		expected += int64(b)
	}
	ptr := (*C.uint8_t)(unsafe.Pointer(&payload[0]))
	mustEq("checksum", int64(C.discount_checksum_bytes(ctx, ptr, C.size_t(len(payload)))), expected)

	var out [32]byte
	var outLen C.size_t
	rc := C.discount_echo_bytes(ctx, ptr, C.size_t(len(payload)), (*C.uint8_t)(unsafe.Pointer(&out[0])), 32, &outLen)
	mustEq("echo-rc", int64(rc), 0)
	mustEq("echo-len", int64(outLen), int64(len(payload)))

	// 8 concurrent goroutines, each with its own proteus_ctx_t
	var wg sync.WaitGroup
	errCh := make(chan string, 8)
	for g := 0; g < 8; g++ {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			wctx := C.discount_ctx_create(65536, 1000)
			if wctx == nil {
				errCh <- fmt.Sprintf("goroutine %d: nil ctx", id)
				return
			}
			defer C.discount_ctx_destroy(wctx)
			for i := 0; i < 50; i++ {
				if v := int64(C.discount_eval_discount(wctx, 2, 100)); v != 80 {
					errCh <- fmt.Sprintf("goroutine %d: got %d", id, v)
					return
				}
				C.discount_ctx_reset(wctx)
			}
		}(g)
	}
	wg.Wait()
	close(errCh)
	for msg := range errCh {
		fmt.Fprintf(os.Stderr, "FAIL: %s\n", msg)
		os.Exit(1)
	}

	fmt.Println("PASS: Go cgo FFI (scalar, bytes-slice, bytes-out, boundaries, 8-goroutine)")
}
