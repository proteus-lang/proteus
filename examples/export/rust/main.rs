use std::ffi::c_void;
use std::ptr;
use std::thread;

#[link(name = "discount")]
extern "C" {
    fn discount_ctx_create(arena_bytes: usize, fuel_limit: u64) -> *mut c_void;
    fn discount_ctx_reset(ctx: *mut c_void);
    fn discount_ctx_destroy(ctx: *mut c_void);
    fn discount_eval_discount(ctx: *mut c_void, tier: i64, amount: i64) -> i64;
    fn discount_checksum_bytes(ctx: *mut c_void, payload_ptr: *const u8, payload_len: usize) -> i64;
    fn discount_echo_bytes(
        ctx: *mut c_void,
        payload_ptr: *const u8,
        payload_len: usize,
        out_ptr: *mut u8,
        out_cap: usize,
        out_len: *mut usize,
    ) -> i32;
}

fn main() {
    unsafe {
        let ctx = discount_ctx_create(65536, 1000);
        assert!(!ctx.is_null(), "ctx_create failed");
        assert_eq!(discount_eval_discount(ctx, 2, 1000), 800);
        assert_eq!(discount_eval_discount(ctx, 1, 1000), 900);
        assert_eq!(discount_eval_discount(ptr::null_mut(), 2, 1000), -1);

        let payload = b"proteus-rust";
        let expected: i64 = payload.iter().map(|&b| b as i64).sum();
        assert_eq!(discount_checksum_bytes(ctx, payload.as_ptr(), payload.len()), expected);

        let mut out = [0u8; 32];
        let mut out_len: usize = 0;
        let rc = discount_echo_bytes(
            ctx,
            payload.as_ptr(),
            payload.len(),
            out.as_mut_ptr(),
            out.len(),
            &mut out_len,
        );
        assert_eq!(rc, 0);
        assert_eq!(&out[..out_len], payload);

        let mut small = [0u8; 4];
        assert_eq!(
            discount_echo_bytes(ctx, payload.as_ptr(), payload.len(), small.as_mut_ptr(), small.len(), &mut out_len),
            -5
        );
        discount_ctx_destroy(ctx);
    }

    let handles: Vec<_> = (0..8)
        .map(|tid| {
            thread::spawn(move || unsafe {
                let wctx = discount_ctx_create(65536, 1000);
                assert!(!wctx.is_null());
                let data = format!("rust-{}", tid);
                let expected: i64 = data.bytes().map(|b| b as i64).sum();
                for _ in 0..50 {
                    assert_eq!(discount_eval_discount(wctx, 2, 100), 80);
                    assert_eq!(discount_checksum_bytes(wctx, data.as_ptr(), data.len()), expected);
                    discount_ctx_reset(wctx);
                }
                discount_ctx_destroy(wctx);
            })
        })
        .collect();

    for h in handles {
        h.join().expect("thread panicked");
    }

    println!("PASS: Rust extern \"C\" FFI (scalar, bytes-slice, bytes-out, boundaries, 8-thread)");
}
