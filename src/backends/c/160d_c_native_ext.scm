;;; =======================================================================
;;; Proteus Portable C Backend: Native / C99 / Wasm-via-C Extensions
;;; Path: src/backends/c/160d_c_native_ext.scm
;;; Extracted from 160a_c_runtime_header.scm and 160b_c_isel.scm (Issue #1408)
;;; so browser proteus-codegen-preview.wasm stays well under its 7.5 MiB cap
;;; while CLI builds keep 100% identical behavior.
;;; =======================================================================

(define (%c-emit-wasm-exn-check!)
  (if (c-wasm-mode?)
      (cond
        ((pair? (car *c-fn-handlers*))
         (emit "    if (proteus_exn_active) goto __proteus_fn_exn_dispatch;"))
        ((car *c-in-scheme-entry*)
         (emit "    if (proteus_exn_active) return 0;"))
        (else
         (emit "    if (proteus_exn_active) return;")))))

(define (%c-emit-wasm-exn-dispatch! in-entry?)
  (let ((hs (car *c-fn-handlers*)))
    (if (pair? hs)
        (begin
          (if in-entry?
              (emit "    return reg_ret;")
              (emit "    return;"))
          (%c-emit-blob! "__proteus_fn_exn_dispatch:\n    if (proteus_handler_chain) {\n        char *_hsp = *(char **)((char *)proteus_handler_chain + 8);\n        uint64_t _hid = *(uint64_t *)((char *)proteus_handler_chain + 24);\n        if (_hsp == _fn_entry_sp) {")
          (for-each (lambda (h)
                      (let ((hid (car h))
                            (clbl (c-sanitize-label (cadr h))))
                        (emit (string-append "            if (_hid == " (number->string hid) "ULL) {"))
                        (%c-emit-blob! "                reg_sp = _hsp;\n                reg_arg0 = proteus_exn_val;\n                reg_ret = *(uint64_t *)((char *)proteus_handler_chain + 32);\n                proteus_handler_chain = *(void **)proteus_handler_chain;\n                reg_tmp0 = reg_ret;\n                proteus_exn_active = 0;")
                        (emit (string-append "                goto " clbl ";"))
                        (emit "            }")))
                    hs)
          (emit "        }")
          (emit "    }")
          (if in-entry?
              (emit "    return 0;")
              (emit "    return;"))))))



(define (%c-emit-wasm-runtime-units! units-box)
        (begin
          (%c-rt-unit! units-box #t '() '()
            (lambda ()
              (%c-emit-blob! "#include <stdint.h>\n#include <stddef.h>\n#include <stdarg.h>\n#if defined(__clang__)\n#define PROTEUS_UNUSED __attribute__((unused))\n#define PROTEUS_WEAK __attribute__((weak))\n#pragma clang diagnostic ignored \"-Wunused-label\"\n#pragma clang diagnostic ignored \"-Wunused-parameter\"\n#pragma clang diagnostic ignored \"-Wunused-variable\"\n#pragma clang diagnostic ignored \"-Wunused-function\"\n#elif defined(__GNUC__)\n#define PROTEUS_UNUSED __attribute__((unused))\n#define PROTEUS_WEAK __attribute__((weak))\n#else\n#define PROTEUS_UNUSED\n#define PROTEUS_WEAK\n#endif\n\n/* --- Freestanding Wasm32 Zero-Libc Primitives (Issue #1140) --- */\nstatic void *proteus_wasm_memcpy(void *dst, const void *src, size_t n) {\n    uint8_t *d = (uint8_t *)dst; const uint8_t *s = (const uint8_t *)src;\n    for (size_t i = 0; i < n; i++) d[i] = s[i];\n    return dst;\n}\nstatic void *proteus_wasm_memset(void *dst, int c, size_t n) {\n    uint8_t *d = (uint8_t *)dst; uint8_t v = (uint8_t)c;\n    for (size_t i = 0; i < n; i++) d[i] = v;\n    return dst;\n}\nstatic int proteus_wasm_memcmp(const void *a, const void *b, size_t n) {\n    const uint8_t *x = (const uint8_t *)a; const uint8_t *y = (const uint8_t *)b;\n    for (size_t i = 0; i < n; i++) { if (x[i] != y[i]) return (int)x[i] - (int)y[i]; }\n    return 0;\n}\nstatic size_t proteus_wasm_strlen(const char *s) {\n    size_t n = 0; if (s) { while (s[n]) n++; } return n;\n}\nstatic int proteus_wasm_strcmp(const char *a, const char *b) {\n    while (*a && (*a == *b)) { a++; b++; }\n    return (int)(uint8_t)*a - (int)(uint8_t)*b;\n}\n#define memcpy  proteus_wasm_memcpy\n#define memset  proteus_wasm_memset\n#define memcmp  proteus_wasm_memcmp\n#define strlen  proteus_wasm_strlen\n#define strcmp  proteus_wasm_strcmp\n#define PROTEUS_WASM_MAX_HEAP_BYTES (128U * 1024U * 1024U)\n#define PROTEUS_WASM_DEFAULT_SEMI_BYTES (4U * 1024U * 1024U)")))
          (%c-rt-unit! units-box #f
            '("proteus_wasm_mem_bytes" "proteus_wasm_range_ok" "proteus_platform_alloc_heap"
              "proteus_platform_free_heap" "proteus_get_monotonic_time"
              "proteus_osal_cpu_count" "proteus_osal_yield")
            '()
            (lambda ()
              (%c-emit-blob! "static uint64_t proteus_wasm_mem_bytes(void) {\n    return (uint64_t)__builtin_wasm_memory_size(0) * 65536ULL;\n}\nstatic int proteus_wasm_range_ok(uint64_t ptr, uint64_t len) {\n    uint64_t mem_sz = proteus_wasm_mem_bytes();\n    if (ptr > mem_sz || len > mem_sz - ptr) return 0;\n    return 1;\n}\nstatic inline PROTEUS_UNUSED void *proteus_platform_alloc_heap(size_t size) {\n    if (size == 0 || size > PROTEUS_WASM_MAX_HEAP_BYTES) return NULL;\n    size_t pages = (size + 65535U) / 65536U;\n    size_t cur = __builtin_wasm_memory_size(0);\n    uint64_t max_pages = (uint64_t)(PROTEUS_WASM_MAX_HEAP_BYTES / 65536U) + 256ULL;\n    if ((uint64_t)cur + (uint64_t)pages > max_pages) return NULL;\n    size_t prev = __builtin_wasm_memory_grow(0, pages);\n    if (prev == (size_t)-1) return NULL;\n    return (void *)(uintptr_t)(prev * 65536U);\n}\nstatic inline PROTEUS_UNUSED void proteus_platform_free_heap(void *ptr, size_t size) { (void)ptr; (void)size; }\nstatic inline PROTEUS_UNUSED void proteus_get_monotonic_time(void *ts) { (void)ts; }\nstatic inline PROTEUS_UNUSED unsigned int proteus_osal_cpu_count(void) { return 1; }\nstatic inline PROTEUS_UNUSED void proteus_osal_yield(void) {}")))
          (%c-rt-unit! units-box #t '() '()
            (lambda ()
              (%c-emit-blob! "static int proteus_exn_active PROTEUS_UNUSED = 0;\nstatic uint64_t proteus_exn_val PROTEUS_UNUSED = 0;")))
          (if (c-wasm-js-mode?)
              (%c-rt-unit! units-box #t '() '()
                (lambda ()
                  (%c-emit-blob! "\n/* --- :wasm-js Host Bridge Imports (Issue #1188 / #1193) --- */\n__attribute__((import_module(\"env\"), import_name(\"proteus_host_write\")))\nextern int32_t proteus_host_write(int32_t fd, int32_t ptr, int32_t len);\n__attribute__((import_module(\"env\"), import_name(\"proteus_host_read\")))\nextern int32_t proteus_host_read(int32_t fd, int32_t ptr, int32_t cap);\n__attribute__((import_module(\"env\"), import_name(\"proteus_host_clock_ns\")))\nextern int64_t proteus_host_clock_ns(void);\n__attribute__((import_module(\"env\"), import_name(\"proteus_host_io\")))\nextern int32_t proteus_host_io(int32_t op, int32_t a0, int32_t a1, int32_t a2);\nstatic uint8_t g_wasm_out_buf[512];\nstatic size_t g_wasm_out_len = 0;\nstatic int g_wasm_has_peek = 0;\nstatic uint8_t g_wasm_peek_byte = 0;\nstatic void proteus_wasm_flush_out(void) {\n    if (g_wasm_out_len > 0) {\n        (void)proteus_host_write(1, (int32_t)(uintptr_t)g_wasm_out_buf, (int32_t)g_wasm_out_len);\n        g_wasm_out_len = 0;\n    }\n}\nstatic void proteus_wasm_emit_byte(uint8_t b) {\n    g_wasm_out_buf[g_wasm_out_len++] = b;\n    if (g_wasm_out_len >= sizeof(g_wasm_out_buf) || b == '\\n') {\n        proteus_wasm_flush_out();\n    }\n}\nstatic int proteus_wasm_read_byte(void) {\n    if (g_wasm_has_peek) {\n        g_wasm_has_peek = 0;\n        return (int)g_wasm_peek_byte;\n    }\n    uint8_t tmp = 0;\n    int32_t n = proteus_host_read(0, (int32_t)(uintptr_t)&tmp, 1);\n    if (n <= 0) return -1;\n    return (int)tmp;\n}\nstatic int proteus_wasm_peek_byte(void) {\n    if (g_wasm_has_peek) return (int)g_wasm_peek_byte;\n    int b = proteus_wasm_read_byte();\n    if (b < 0) return -1;\n    g_wasm_peek_byte = (uint8_t)b;\n    g_wasm_has_peek = 1;\n    return b;")
                  (emit "}"))))
          (%c-rt-unit! units-box #f
            '("proteus_wasm_syscall" "proteus_wasm_vfs_open" "proteus_wasm_vfs_exists" "proteus_wasm_path_safe")
            '("proteus_wasm_mem_bytes" "proteus_wasm_range_ok")
            (lambda ()
              (%c-emit-blob! "/* --- Read-Only Embedded VFS (CWE-22 Guarded, fd >= 100) --- */\nstruct ProteusVfsEntry { const char *path; const uint8_t *data; size_t len; };\nstatic const uint8_t g_proteus_vfs_probe[] = \"proteus-vfs-ok\\n\";\nstatic const struct ProteusVfsEntry proteus_vfs_entries[] = {\n    { \"proteus/vfs-probe.txt\", g_proteus_vfs_probe, sizeof(g_proteus_vfs_probe) - 1 }\n};\n#define PROTEUS_VFS_COUNT (sizeof(proteus_vfs_entries) / sizeof(proteus_vfs_entries[0]))\nstruct ProteusVfsFd { int in_use; size_t idx; size_t pos; };\nstatic struct ProteusVfsFd g_wasm_vfs_fds[32];\nstatic int proteus_wasm_path_safe(const char *p, size_t max_len) {\n    if (!p) return 0;\n    uint64_t addr = (uint64_t)(uintptr_t)p;\n    uint64_t mem_sz = proteus_wasm_mem_bytes();\n    if (addr >= mem_sz) return 0;\n    size_t limit = max_len;\n    if ((uint64_t)limit > mem_sz - addr) limit = (size_t)(mem_sz - addr);\n    size_t i = 0;\n    int seg_dots = 0, seg_len = 0;\n    while (i < limit && p[i] != '\\0') {\n        char c = p[i];\n        if (c == '\\\\') return 0;\n        if (c == '/') {\n            if (seg_len == 2 && seg_dots == 2) return 0;\n            seg_dots = 0; seg_len = 0;\n        } else {\n            seg_len++;\n            if (c == '.') seg_dots++;\n        }\n        i++;\n    }\n    if (i == 0 || i >= limit) return 0;\n    if (seg_len == 2 && seg_dots == 2) return 0;\n    return 1;\n}\nstatic int64_t proteus_wasm_vfs_exists(const char *path) {\n    if (!proteus_wasm_path_safe(path, 512)) return -22LL;\n    while (*path == '/' || (path[0] == '.' && path[1] == '/')) {\n        path += (*path == '/') ? 1 : 2;\n    }\n    for (size_t i = 0; i < PROTEUS_VFS_COUNT; i++) {\n        if (strcmp(path, proteus_vfs_entries[i].path) == 0) return 0LL;\n    }\n    return -2LL;\n}\nstatic int64_t proteus_wasm_vfs_open(const char *path) {\n    if (!proteus_wasm_path_safe(path, 512)) return -22LL;\n    while (*path == '/' || (path[0] == '.' && path[1] == '/')) {\n        path += (*path == '/') ? 1 : 2;\n    }\n    for (size_t i = 0; i < PROTEUS_VFS_COUNT; i++) {\n        if (strcmp(path, proteus_vfs_entries[i].path) == 0) {\n            for (size_t s = 0; s < 32; s++) {\n                if (!g_wasm_vfs_fds[s].in_use) {\n                    g_wasm_vfs_fds[s].in_use = 1;\n                    g_wasm_vfs_fds[s].idx = i;\n                    g_wasm_vfs_fds[s].pos = 0;\n                    return (int64_t)(100U + s);\n                }\n            }\n            return -24LL;\n        }\n    }\n    return -2LL;\n}\nstatic uint64_t proteus_wasm_syscall(int64_t num, int64_t a0, int64_t a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5) PROTEUS_UNUSED;\nstatic uint64_t proteus_wasm_syscall(int64_t num, int64_t a0, int64_t a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5) {\n    (void)a3; (void)a4; (void)a5;\n    switch (num) {\n        case 0: { /* read */\n            if (a2 < 0 || !proteus_wasm_range_ok((uint64_t)a1, (uint64_t)a2)) return (uint64_t)(-14LL);\n            if (a0 >= 100 && a0 < 132) {\n                struct ProteusVfsFd *vf = &g_wasm_vfs_fds[a0 - 100];\n                if (!vf->in_use) return (uint64_t)(-9LL);\n                const struct ProteusVfsEntry *ent = &proteus_vfs_entries[vf->idx];\n                if (vf->pos >= ent->len) return 0ULL;\n                size_t rem = ent->len - vf->pos;\n                size_t n = ((uint64_t)a2 < (uint64_t)rem) ? (size_t)a2 : rem;\n                memcpy((void *)(uintptr_t)a1, ent->data + vf->pos, n);")
              (%c-emit-blob! "                vf->pos += n;\n                return (uint64_t)n;\n            }")
              (if (c-wasm-js-mode?)
                  (begin
                    (%c-emit-blob! "            if (a0 == 0) {\n                if (a2 == 0) return 0ULL;\n                if (g_wasm_has_peek) {\n                    *(uint8_t *)(uintptr_t)a1 = g_wasm_peek_byte;\n                    g_wasm_has_peek = 0;\n                    return 1ULL;\n                }\n                return (uint64_t)(int64_t)proteus_host_read(0, (int32_t)a1, (int32_t)a2);")
                    (emit "            }")))
              (%c-emit-blob! "            return (uint64_t)(-9LL);\n        }\n        case 1: { /* write */\n            if (a2 < 0 || !proteus_wasm_range_ok((uint64_t)a1, (uint64_t)a2)) return (uint64_t)(-14LL);")
              (if (c-wasm-js-mode?)
                  (begin
                    (%c-emit-blob! "            if (a0 == 1 || a0 == 2) {\n                if (a0 == 1) proteus_wasm_flush_out();\n                return (uint64_t)(int64_t)proteus_host_write((int32_t)a0, (int32_t)a1, (int32_t)a2);")
                    (emit "            }")))
              (emit "            return (uint64_t)(-9LL);")
              (emit "        }")
              (%c-emit-blob! "        case 2: /* open (read-only VFS, -EROFS on write/create flags) */\n            if ((a1 & 3) != 0 || (a1 & 64) != 0) return (uint64_t)(-30LL);\n            return (uint64_t)proteus_wasm_vfs_open((const char *)(uintptr_t)a0);\n        case 3: { /* close */")
              (%c-emit-blob! "            if (a0 >= 100 && a0 < 132) {\n                if (!g_wasm_vfs_fds[a0 - 100].in_use) return (uint64_t)(-9LL);\n                g_wasm_vfs_fds[a0 - 100].in_use = 0;\n                return 0ULL;\n            }\n            return 0ULL;\n        }\n        case 8: { /* lseek */")
              (%c-emit-blob! "            if (a0 >= 100 && a0 < 132) {\n                struct ProteusVfsFd *vf = &g_wasm_vfs_fds[a0 - 100];\n                if (!vf->in_use) return (uint64_t)(-9LL);\n                int64_t base = 0;\n                if (a2 == 0) base = 0;\n                else if (a2 == 1) base = (int64_t)vf->pos;\n                else if (a2 == 2) base = (int64_t)proteus_vfs_entries[vf->idx].len;\n                else return (uint64_t)(-22LL);\n                int64_t np = base + a1;\n                if (np < 0 || (uint64_t)np > (uint64_t)proteus_vfs_entries[vf->idx].len) return (uint64_t)(-22LL);\n                vf->pos = (size_t)np;\n                return (uint64_t)np;\n            }\n            return (uint64_t)(-29LL);\n        }")
              (%c-emit-blob! "        case 21: /* access (read-only VFS, -EROFS on W_OK) */\n            if ((a1 & 2) != 0) return (uint64_t)(-30LL);\n            return (uint64_t)proteus_wasm_vfs_exists((const char *)(uintptr_t)a0);\n        case 60: /* exit */")
              (emit "        case 231: /* exit_group */")
              (if (c-wasm-js-mode?)
                  (emit "            proteus_wasm_flush_out();"))
              (%c-emit-blob! "            if (a0 != 0) __builtin_trap();\n            return 0ULL;\n        case 228: { /* clock_gettime */\n            if (!proteus_wasm_range_ok((uint64_t)a1, 16ULL)) return (uint64_t)(-14LL);")
              (if (c-wasm-js-mode?)
                  (begin
                    (%c-emit-blob! "            uint64_t ns = (uint64_t)proteus_host_clock_ns();\n            int64_t *ts = (int64_t *)(uintptr_t)a1;\n            ts[0] = (int64_t)(ns / 1000000000ULL);\n            ts[1] = (int64_t)(ns % 1000000000ULL);")
                    (emit "            return 0ULL;"))
                  (emit "            return (uint64_t)(-38LL);"))
              (%c-emit-blob! "        }\n        case 257: /* openat (read-only VFS, -EROFS on write/create flags) */\n            if ((a2 & 3) != 0 || (a2 & 64) != 0) return (uint64_t)(-30LL);\n            return (uint64_t)proteus_wasm_vfs_open((const char *)(uintptr_t)a1);\n        default:\n            return (uint64_t)(-38LL); /* -ENOSYS */\n    }")
              (emit "}")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_io_open" "proteus_osal_io_read" "proteus_osal_io_write" "proteus_osal_io_close")
            '("proteus_wasm_syscall")
            (lambda ()
              (%c-emit-blob! "static int64_t proteus_osal_io_open(int64_t path, int64_t flags, int64_t mode) { return (int64_t)proteus_wasm_syscall(2, path, flags, mode, 0, 0, 0); }\nstatic int64_t proteus_osal_io_read(int64_t fd, int64_t buf, int64_t count) { return (int64_t)proteus_wasm_syscall(0, fd, buf, count, 0, 0, 0); }\nstatic int64_t proteus_osal_io_write(int64_t fd, int64_t buf, int64_t count) { return (int64_t)proteus_wasm_syscall(1, fd, buf, count, 0, 0, 0); }\nstatic int64_t proteus_osal_io_close(int64_t fd) { return (int64_t)proteus_wasm_syscall(3, fd, 0, 0, 0, 0, 0); }")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_clock_mono_ns")
            '("proteus_wasm_syscall")
            (lambda ()
              (%c-emit-blob! "static int64_t proteus_osal_clock_mono_ns(void) { int64_t ts[2] = {0, 0}; int64_t rc = (int64_t)proteus_wasm_syscall(228, 1, (int64_t)(uintptr_t)ts, 0, 0, 0, 0); if (rc < 0) return rc; return (int64_t)((uint64_t)ts[0] * 1000000000ULL + (uint64_t)ts[1]); }")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_net_socket" "proteus_osal_net_bind_listen" "proteus_osal_net_accept" "proteus_osal_net_connect")
            '()
            (lambda ()
              (%c-emit-blob! "static int64_t proteus_osal_net_socket(int64_t d, int64_t t, int64_t p) { (void)d; (void)t; (void)p; return -38LL; }\nstatic int64_t proteus_osal_net_bind_listen(int64_t f, int64_t ip, int64_t pt, int64_t bl) { (void)f; (void)ip; (void)pt; (void)bl; return -38LL; }\nstatic int64_t proteus_osal_net_accept(int64_t f, int64_t fl) { (void)f; (void)fl; return -38LL; }\nstatic int64_t proteus_osal_net_connect(int64_t f, int64_t ip, int64_t pt) { (void)f; (void)ip; (void)pt; return -38LL; }")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_poll_create" "proteus_osal_poll_ctl" "proteus_osal_poll_wait")
            '()
            (lambda ()
              (%c-emit-blob! "static int64_t proteus_osal_poll_create(int64_t fl) { (void)fl; return -38LL; }\nstatic int64_t proteus_osal_poll_ctl(int64_t pf, int64_t op, int64_t fd, int64_t ev) { (void)pf; (void)op; (void)fd; (void)ev; return -38LL; }\nstatic int64_t proteus_osal_poll_wait(int64_t pf, int64_t ob, int64_t mx, int64_t tm) { (void)pf; (void)ob; (void)mx; (void)tm; return -38LL; }")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_mmap" "proteus_osal_munmap")
            '()
            (lambda ()
              (%c-emit-blob! "static int64_t proteus_osal_mmap(int64_t len, int64_t prot) { (void)len; (void)prot; return -38LL; }\nstatic int64_t proteus_osal_munmap(int64_t addr, int64_t len) { (void)addr; (void)len; return -38LL; }"))))
)

(define (%c-emit-hardened-runtime-unit! units-box)
        (%c-rt-unit! units-box #t '() '()
          (lambda ()
            (%c-emit-blob! "/* Proteus Pass 160 Hardened C99 Guard Runtime (Issue #1015 / CWE-119/190/400) */\n#define PROTEUS_HARDENED_C99 1\nstatic uint64_t proteus_fuel = 10000000ULL;\nstatic inline PROTEUS_UNUSED void proteus_fuel_tick(void) {\n    if (proteus_fuel == 0ULL) {\n        fprintf(stderr, \"[PROTEUS HARDENED TRAP] fuel exhausted (CWE-400)\\n\");\n        abort();\n    }\n    proteus_fuel--;\n}\nstatic inline PROTEUS_UNUSED uint64_t proteus_bounds_check(uint64_t idx, uint64_t len) {\n    if (idx >= len) {\n        fprintf(stderr, \"[PROTEUS HARDENED TRAP] bounds check failed (idx=%llu len=%llu)\\n\", (unsigned long long)idx, (unsigned long long)len);\n        abort();\n    }\n    return idx;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_checked_add_i64(int64_t a, int64_t b) {\n    int64_t r = 0;\n    if (__builtin_add_overflow(a, b, &r)) { abort(); }\n    return r;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_checked_sub_i64(int64_t a, int64_t b) {\n    int64_t r = 0;\n    if (__builtin_sub_overflow(a, b, &r)) { abort(); }\n    return r;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_checked_mul_i64(int64_t a, int64_t b) {\n    int64_t r = 0;\n    if (__builtin_mul_overflow(a, b, &r)) { abort(); }\n    return r;\n}")
            (emit "")))
)

(define (%c-emit-osal-runtime-units! units-box)
  (begin
          ;; --- Typed %osal-* Multi-OS Runtime Units (Issue #1331 / DSN-38 Stage 3) ---
          (%c-rt-unit! units-box #f
            '("proteus_osal_io_open" "proteus_osal_io_read" "proteus_osal_io_write" "proteus_osal_io_close")
            '()
            (lambda ()
              (%c-emit-blob! "\n/* --- OSAL Unit 1/5: osal_io (Issue #1331) --- */\n#include <errno.h>\n#ifdef _WIN32\n#ifndef WIN32_LEAN_AND_MEAN\n#define WIN32_LEAN_AND_MEAN\n#endif\n#include <windows.h>\n#include <io.h>\n#include <fcntl.h>\n#define PROTEUS_WIN_SOCK_BASE 0x100000LL\n#define PROTEUS_WIN_POLL_BASE 0x200000LL\nstatic int (*g_proteus_win_sock_rw_hook)(int64_t, int, void *, size_t, int64_t *) PROTEUS_UNUSED = NULL;\nstatic int (*g_proteus_win_sock_close_hook)(int64_t, int64_t *) PROTEUS_UNUSED = NULL;\nstatic int (*g_proteus_win_poll_close_hook)(int64_t, int64_t *) PROTEUS_UNUSED = NULL;\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_io_open(int64_t path_ptr, int64_t flags, int64_t mode) {\n    const char *p = (const char *)(uintptr_t)path_ptr;\n    if (!p || p[0] == '\\0') return -22LL;\n    int hf = _O_BINARY;\n    int acc = (int)(flags & 3LL);\n    if (acc == 1) hf |= _O_WRONLY;\n    else if (acc == 2) hf |= _O_RDWR;\n    else hf |= _O_RDONLY;\n    if (flags & 64LL) hf |= _O_CREAT;\n    if (flags & 512LL) hf |= _O_TRUNC;\n    if (flags & 1024LL) hf |= _O_APPEND;\n    int fd = _open(p, hf, (int)(mode & 0777LL));\n    return (fd < 0) ? (int64_t)(-errno) : (int64_t)fd;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_io_read(int64_t fd, int64_t buf_ptr, int64_t count) {\n    if (count < 0) return -22LL;\n    if (count == 0) return 0LL;\n    void *buf = (void *)(uintptr_t)buf_ptr;\n    if (!buf) return -14LL;\n    if (fd >= PROTEUS_WIN_SOCK_BASE && fd < PROTEUS_WIN_POLL_BASE && g_proteus_win_sock_rw_hook) {\n        int64_t rv = 0;\n        if (g_proteus_win_sock_rw_hook(fd, 0, buf, (size_t)count, &rv)) return rv;\n    }\n    unsigned int n = ((uint64_t)count > 0x7FFFFFFFU) ? 0x7FFFFFFFU : (unsigned int)count;\n    int rv = _read((int)fd, buf, n);\n    return (rv < 0) ? (int64_t)(-errno) : (int64_t)rv;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_io_write(int64_t fd, int64_t buf_ptr, int64_t count) {\n    if (count < 0) return -22LL;\n    if (count == 0) return 0LL;\n    void *buf = (void *)(uintptr_t)buf_ptr;\n    if (!buf) return -14LL;\n    if (fd >= PROTEUS_WIN_SOCK_BASE && fd < PROTEUS_WIN_POLL_BASE && g_proteus_win_sock_rw_hook) {\n        int64_t rv = 0;\n        if (g_proteus_win_sock_rw_hook(fd, 1, buf, (size_t)count, &rv)) return rv;\n    }\n    unsigned int n = ((uint64_t)count > 0x7FFFFFFFU) ? 0x7FFFFFFFU : (unsigned int)count;\n    int rv = _write((int)fd, buf, n);\n    return (rv < 0) ? (int64_t)(-errno) : (int64_t)rv;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_io_close(int64_t fd) {\n    if (fd >= PROTEUS_WIN_POLL_BASE && g_proteus_win_poll_close_hook) {\n        int64_t rv = 0;\n        if (g_proteus_win_poll_close_hook(fd, &rv)) return rv;\n    }\n    if (fd >= PROTEUS_WIN_SOCK_BASE && fd < PROTEUS_WIN_POLL_BASE && g_proteus_win_sock_close_hook) {\n        int64_t rv = 0;\n        if (g_proteus_win_sock_close_hook(fd, &rv)) return rv;\n    }\n    int rv = _close((int)fd);\n    return (rv < 0) ? (int64_t)(-errno) : 0LL;\n}\n#else\n#include <fcntl.h>\n#include <unistd.h>\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_io_open(int64_t path_ptr, int64_t flags, int64_t mode) {\n    const char *p = (const char *)(uintptr_t)path_ptr;\n    if (!p || p[0] == '\\0') return -22LL;\n    int hf = 0;\n    int acc = (int)(flags & 3LL);\n    if (acc == 1) hf |= O_WRONLY;\n    else if (acc == 2) hf |= O_RDWR;\n    else hf |= O_RDONLY;\n    if (flags & 64LL) hf |= O_CREAT;\n    if (flags & 512LL) hf |= O_TRUNC;\n    if (flags & 1024LL) hf |= O_APPEND;\n    int fd = open(p, hf, (mode_t)(mode & 0777LL));\n    return (fd < 0) ? (int64_t)(-errno) : (int64_t)fd;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_io_read(int64_t fd, int64_t buf_ptr, int64_t count) {\n    if (count < 0) return -22LL;\n    if (count == 0) return 0LL;\n    void *buf = (void *)(uintptr_t)buf_ptr;\n    if (!buf) return -14LL;\n    ssize_t rv = read((int)fd, buf, (size_t)count);\n    return (rv < 0) ? (int64_t)(-errno) : (int64_t)rv;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_io_write(int64_t fd, int64_t buf_ptr, int64_t count) {\n    if (count < 0) return -22LL;\n    if (count == 0) return 0LL;\n    const void *buf = (const void *)(uintptr_t)buf_ptr;\n    if (!buf) return -14LL;\n    ssize_t rv = write((int)fd, buf, (size_t)count);\n    return (rv < 0) ? (int64_t)(-errno) : (int64_t)rv;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_io_close(int64_t fd) {\n    int rv = close((int)fd);\n    return (rv < 0) ? (int64_t)(-errno) : 0LL;\n}\n#endif")
              (emit "")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_clock_mono_ns")
            '()
            (lambda ()
              (%c-emit-blob! "\n/* --- OSAL Unit 2/5: osal_clock (Issue #1331) --- */\n#ifdef _WIN32\n#ifndef WIN32_LEAN_AND_MEAN\n#define WIN32_LEAN_AND_MEAN\n#endif\n#include <windows.h>\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_clock_mono_ns(void) {\n    LARGE_INTEGER freq, ctr;\n    if (!QueryPerformanceFrequency(&freq) || freq.QuadPart <= 0) return -5LL;\n    if (!QueryPerformanceCounter(&ctr) || ctr.QuadPart < 0) return -5LL;\n    uint64_t f = (uint64_t)freq.QuadPart;\n    uint64_t c = (uint64_t)ctr.QuadPart;\n    uint64_t sec = c / f;\n    uint64_t rem = c % f;\n    return (int64_t)(sec * 1000000000ULL + (rem * 1000000000ULL) / f);\n}\n#else\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_clock_mono_ns(void) {\n    struct timespec ts;\n    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return -5LL;\n    return (int64_t)((uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec);\n}\n#endif")
              (emit "")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_net_socket" "proteus_osal_net_bind_listen" "proteus_osal_net_accept" "proteus_osal_net_connect")
            '("proteus_osal_io_close")
            (lambda ()
              (%c-emit-blob! "\n/* --- OSAL Unit 3/5: osal_net (Issue #1331: POSIX / Winsock2) --- */\n#ifdef _WIN32\n#include <winsock2.h>\n#include <ws2tcpip.h>\n#define PROTEUS_WIN_MAX_SOCKS 1024\nstatic SOCKET g_proteus_win_socks[PROTEUS_WIN_MAX_SOCKS];\nstatic uint8_t g_proteus_win_sock_used[PROTEUS_WIN_MAX_SOCKS];\nstatic volatile LONG g_proteus_wsa_state = 0;\nstatic inline int64_t proteus_win_wsa_errno(int e) {\n    switch (e) {\n        case WSAEWOULDBLOCK:  return -11LL;\n        case WSAEINPROGRESS:  return -115LL;\n        case WSAEALREADY:     return -114LL;\n        case WSAECONNREFUSED: return -111LL;\n        case WSAECONNRESET:   return -104LL;\n        case WSAEINVAL:       return -22LL;\n        case WSAEADDRINUSE:   return -98LL;\n        case WSAEBADF:        return -9LL;\n        case WSAEMFILE:       return -24LL;\n        default:              return -5LL;\n    }\n}\nstatic int proteus_win_sock_lookup(int64_t h, SOCKET *out) {\n    if (h < PROTEUS_WIN_SOCK_BASE || h >= PROTEUS_WIN_SOCK_BASE + PROTEUS_WIN_MAX_SOCKS) return 0;\n    int idx = (int)(h - PROTEUS_WIN_SOCK_BASE);\n    if (!g_proteus_win_sock_used[idx]) return 0;\n    *out = g_proteus_win_socks[idx];\n    return 1;\n}\nstatic int proteus_win_sock_rw_impl(int64_t h, int is_write, void *buf, size_t len, int64_t *rv) {\n    SOCKET s;\n    if (!proteus_win_sock_lookup(h, &s)) return 0;\n    int n = (len > 0x7FFFFFFFU) ? 0x7FFFFFFF : (int)len;\n    int r = is_write ? send(s, (const char *)buf, n, 0) : recv(s, (char *)buf, n, 0);\n    *rv = (r == SOCKET_ERROR) ? proteus_win_wsa_errno(WSAGetLastError()) : (int64_t)r;\n    return 1;\n}\nstatic int proteus_win_sock_close_impl(int64_t h, int64_t *rv) {\n    SOCKET s;\n    if (!proteus_win_sock_lookup(h, &s)) return 0;\n    g_proteus_win_sock_used[h - PROTEUS_WIN_SOCK_BASE] = 0;\n    *rv = (closesocket(s) == SOCKET_ERROR) ? proteus_win_wsa_errno(WSAGetLastError()) : 0LL;\n    return 1;\n}\nstatic int proteus_win_net_init(void) {\n    for (;;) {\n        LONG st = InterlockedCompareExchange(&g_proteus_wsa_state, 0, 0);\n        if (st == 2) return 0;\n        if (st == -1) return -5;\n        if (InterlockedCompareExchange(&g_proteus_wsa_state, 1, 0) == 0) {\n            WSADATA wd;\n            if (WSAStartup(MAKEWORD(2, 2), &wd) != 0) {\n                InterlockedExchange(&g_proteus_wsa_state, -1);\n                return -5;\n            }\n            g_proteus_win_sock_rw_hook = proteus_win_sock_rw_impl;\n            g_proteus_win_sock_close_hook = proteus_win_sock_close_impl;\n            InterlockedExchange(&g_proteus_wsa_state, 2);\n            return 0;\n        }\n        Sleep(0);\n    }\n}\nstatic int64_t proteus_win_sock_alloc(SOCKET s) {\n    for (int i = 0; i < PROTEUS_WIN_MAX_SOCKS; i++) {\n        if (!g_proteus_win_sock_used[i]) {\n            g_proteus_win_sock_used[i] = 1;\n            g_proteus_win_socks[i] = s;\n            return PROTEUS_WIN_SOCK_BASE + (int64_t)i;\n        }\n    }\n    closesocket(s);\n    return -24LL;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_net_socket(int64_t domain, int64_t type, int64_t proto) {\n    if (proteus_win_net_init() != 0) return -5LL;\n    int af = (domain == 2LL) ? AF_INET : ((domain == 10LL) ? AF_INET6 : -1);\n    int base = (int)(type & 0xFFLL);\n    int st = (base == 1) ? SOCK_STREAM : ((base == 2) ? SOCK_DGRAM : -1);\n    if (af < 0 || st < 0) return -22LL;\n    SOCKET s = socket(af, st, (int)proto);\n    if (s == INVALID_SOCKET) return proteus_win_wsa_errno(WSAGetLastError());\n    if (type & 2048LL) { u_long nb = 1; ioctlsocket(s, FIONBIO, &nb); }\n    return proteus_win_sock_alloc(s);\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_net_bind_listen(int64_t fd, int64_t ip4, int64_t port, int64_t backlog) {\n    SOCKET s;\n    if (!proteus_win_sock_lookup(fd, &s)) return -9LL;\n    int reuse = 1;\n    (void)setsockopt(s, SOL_SOCKET, SO_REUSEADDR, (const char *)&reuse, (int)sizeof(reuse));\n    struct sockaddr_in sa;\n    memset(&sa, 0, sizeof(sa));\n    sa.sin_family = AF_INET;\n    sa.sin_addr.s_addr = htonl((u_long)(uint32_t)ip4);\n    sa.sin_port = htons((u_short)(uint16_t)port);\n    if (bind(s, (struct sockaddr *)&sa, (int)sizeof(sa)) == SOCKET_ERROR) return proteus_win_wsa_errno(WSAGetLastError());\n    if (listen(s, (backlog > 0) ? (int)backlog : 128) == SOCKET_ERROR) return proteus_win_wsa_errno(WSAGetLastError());\n    if (port != 0) return 0LL;\n    int slen = (int)sizeof(sa);\n    if (getsockname(s, (struct sockaddr *)&sa, &slen) == SOCKET_ERROR) return proteus_win_wsa_errno(WSAGetLastError());\n    return (int64_t)ntohs(sa.sin_port);\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_net_accept(int64_t fd, int64_t flags) {\n    SOCKET s;\n    if (!proteus_win_sock_lookup(fd, &s)) return -9LL;\n    SOCKET c = accept(s, NULL, NULL);\n    if (c == INVALID_SOCKET) return proteus_win_wsa_errno(WSAGetLastError());\n    if (flags & 2048LL) { u_long nb = 1; ioctlsocket(c, FIONBIO, &nb); }\n    return proteus_win_sock_alloc(c);\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_net_connect(int64_t fd, int64_t ip4, int64_t port) {\n    SOCKET s;\n    if (!proteus_win_sock_lookup(fd, &s)) return -9LL;\n    struct sockaddr_in sa;\n    memset(&sa, 0, sizeof(sa));\n    sa.sin_family = AF_INET;\n    sa.sin_addr.s_addr = htonl((u_long)(uint32_t)ip4);\n    sa.sin_port = htons((u_short)(uint16_t)port);\n    if (connect(s, (struct sockaddr *)&sa, (int)sizeof(sa)) == SOCKET_ERROR) return proteus_win_wsa_errno(WSAGetLastError());\n    return 0LL;\n}\n#else\n#include <fcntl.h>\n#include <unistd.h>\n#include <sys/socket.h>\n#include <netinet/in.h>\n#include <arpa/inet.h>\nstatic inline void proteus_osal_set_fd_flags(int fd, int64_t flags) {\n    if (flags & 2048LL) { int fl = fcntl(fd, F_GETFL, 0); if (fl >= 0) (void)fcntl(fd, F_SETFL, fl | O_NONBLOCK); }\n    if (flags & 524288LL) { int fdfl = fcntl(fd, F_GETFD, 0); if (fdfl >= 0) (void)fcntl(fd, F_SETFD, fdfl | FD_CLOEXEC); }\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_net_socket(int64_t domain, int64_t type, int64_t proto) {\n    int af = (domain == 2LL) ? AF_INET : ((domain == 10LL) ? AF_INET6 : -1);\n    int base = (int)(type & 0xFFLL);\n    int st = (base == 1) ? SOCK_STREAM : ((base == 2) ? SOCK_DGRAM : -1);\n    if (af < 0 || st < 0) return -22LL;\n    int fd = socket(af, st, (int)proto);\n    if (fd < 0) return (int64_t)(-errno);\n    proteus_osal_set_fd_flags(fd, type);\n    return (int64_t)fd;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_net_bind_listen(int64_t fd, int64_t ip4, int64_t port, int64_t backlog) {\n    int reuse = 1;\n    (void)setsockopt((int)fd, SOL_SOCKET, SO_REUSEADDR, &reuse, (socklen_t)sizeof(reuse));\n    struct sockaddr_in sa;\n    memset(&sa, 0, sizeof(sa));\n    sa.sin_family = AF_INET;\n    sa.sin_addr.s_addr = htonl((uint32_t)ip4);\n    sa.sin_port = htons((uint16_t)port);\n    if (bind((int)fd, (struct sockaddr *)&sa, (socklen_t)sizeof(sa)) != 0) return (int64_t)(-errno);\n    if (listen((int)fd, (backlog > 0) ? (int)backlog : 128) != 0) return (int64_t)(-errno);\n    if (port != 0) return 0LL;\n    socklen_t slen = (socklen_t)sizeof(sa);\n    if (getsockname((int)fd, (struct sockaddr *)&sa, &slen) != 0) return (int64_t)(-errno);\n    return (int64_t)ntohs(sa.sin_port);\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_net_accept(int64_t fd, int64_t flags) {\n    int c = accept((int)fd, NULL, NULL);\n    if (c < 0) return (int64_t)(-errno);\n    proteus_osal_set_fd_flags(c, flags);\n    return (int64_t)c;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_net_connect(int64_t fd, int64_t ip4, int64_t port) {\n    struct sockaddr_in sa;\n    memset(&sa, 0, sizeof(sa));\n    sa.sin_family = AF_INET;\n    sa.sin_addr.s_addr = htonl((uint32_t)ip4);\n    sa.sin_port = htons((uint16_t)port);\n    if (connect((int)fd, (struct sockaddr *)&sa, (socklen_t)sizeof(sa)) != 0) return (int64_t)(-errno);\n    return 0LL;\n}\n#endif")
              (emit "")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_poll_create" "proteus_osal_poll_ctl" "proteus_osal_poll_wait")
            '("proteus_osal_io_close" "proteus_osal_net_socket")
            (lambda ()
              (%c-emit-blob! "\n/* --- OSAL Unit 4/5: osal_poll (Issue #1331: epoll / kqueue / WSAPoll) --- */\n#define PROTEUS_OSAL_MAX_EVENTS 4096\n#define PROTEUS_OSAL_POLL_BATCH 64\n#if defined(_WIN32)\n#define PROTEUS_WIN_MAX_POLLS 64\n#define PROTEUS_WIN_MAX_POLL_FDS 4096\nstruct ProteusWinPollEntry { int64_t fd; uint64_t events; };\nstruct ProteusWinPoll { int in_use; int count; struct ProteusWinPollEntry entries[PROTEUS_WIN_MAX_POLL_FDS]; };\nstatic struct ProteusWinPoll g_proteus_win_polls[PROTEUS_WIN_MAX_POLLS];\nstatic int proteus_win_poll_close_impl(int64_t h, int64_t *rv) {\n    if (h < PROTEUS_WIN_POLL_BASE || h >= PROTEUS_WIN_POLL_BASE + PROTEUS_WIN_MAX_POLLS) return 0;\n    int idx = (int)(h - PROTEUS_WIN_POLL_BASE);\n    if (!g_proteus_win_polls[idx].in_use) { *rv = -9LL; return 1; }\n    g_proteus_win_polls[idx].in_use = 0;\n    g_proteus_win_polls[idx].count = 0;\n    *rv = 0LL;\n    return 1;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_create(int64_t flags) {\n    (void)flags;\n    if (proteus_win_net_init() != 0) return -5LL;\n    g_proteus_win_poll_close_hook = proteus_win_poll_close_impl;\n    for (int i = 0; i < PROTEUS_WIN_MAX_POLLS; i++) {\n        if (!g_proteus_win_polls[i].in_use) {\n            g_proteus_win_polls[i].in_use = 1;\n            g_proteus_win_polls[i].count = 0;\n            return PROTEUS_WIN_POLL_BASE + (int64_t)i;\n        }\n    }\n    return -24LL;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_ctl(int64_t pfd, int64_t op, int64_t fd, int64_t events) {\n    if (pfd < PROTEUS_WIN_POLL_BASE || pfd >= PROTEUS_WIN_POLL_BASE + PROTEUS_WIN_MAX_POLLS) return -9LL;\n    struct ProteusWinPoll *p = &g_proteus_win_polls[pfd - PROTEUS_WIN_POLL_BASE];\n    if (!p->in_use) return -9LL;\n    int found = -1;\n    for (int i = 0; i < p->count; i++) { if (p->entries[i].fd == fd) { found = i; break; } }\n    if (op == 1LL) {\n        if (found >= 0) return -17LL;\n        if (p->count >= PROTEUS_WIN_MAX_POLL_FDS) return -12LL;\n        p->entries[p->count].fd = fd;\n        p->entries[p->count].events = (uint64_t)events;\n        p->count++;\n        return 0LL;\n    } else if (op == 3LL) {\n        if (found < 0) return -2LL;\n        p->entries[found].events = (uint64_t)events;\n        return 0LL;\n    } else if (op == 2LL) {\n        if (found < 0) return -2LL;\n        p->count--;\n        if (found < p->count) p->entries[found] = p->entries[p->count];\n        return 0LL;\n    }\n    return -22LL;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_wait(int64_t pfd, int64_t out_ptr, int64_t max_events, int64_t timeout_ms) {\n    if (pfd < PROTEUS_WIN_POLL_BASE || pfd >= PROTEUS_WIN_POLL_BASE + PROTEUS_WIN_MAX_POLLS) return -9LL;\n    struct ProteusWinPoll *p = &g_proteus_win_polls[pfd - PROTEUS_WIN_POLL_BASE];\n    if (!p->in_use) return -9LL;\n    if (max_events <= 0) return 0LL;\n    if (max_events > PROTEUS_OSAL_MAX_EVENTS) max_events = PROTEUS_OSAL_MAX_EVENTS;\n    int cap = (max_events > PROTEUS_OSAL_POLL_BATCH) ? PROTEUS_OSAL_POLL_BATCH : (int)max_events;\n    int nfds = (p->count > PROTEUS_OSAL_POLL_BATCH) ? PROTEUS_OSAL_POLL_BATCH : p->count;\n    if (nfds == 0) {\n        if (timeout_ms > 0) Sleep((DWORD)timeout_ms);\n        return 0LL;\n    }\n    WSAPOLLFD pfds[PROTEUS_OSAL_POLL_BATCH];\n    int64_t handles[PROTEUS_OSAL_POLL_BATCH];\n    int used = 0;\n    for (int i = 0; i < p->count && used < nfds; i++) {\n        SOCKET s;\n        if (!proteus_win_sock_lookup(p->entries[i].fd, &s)) continue;\n        pfds[used].fd = s;\n        pfds[used].events = (SHORT)(((p->entries[i].events & 1ULL) ? POLLRDNORM : 0) | ((p->entries[i].events & 4ULL) ? POLLWRNORM : 0));\n        pfds[used].revents = 0;\n        handles[used] = p->entries[i].fd;\n        used++;\n    }\n    if (used == 0) { if (timeout_ms > 0) Sleep((DWORD)timeout_ms); return 0LL; }\n    int rc = WSAPoll(pfds, (ULONG)used, (INT)timeout_ms);\n    if (rc == SOCKET_ERROR) return proteus_win_wsa_errno(WSAGetLastError());\n    uint8_t *out = (uint8_t *)(uintptr_t)out_ptr;\n    int emitted = 0;\n    for (int i = 0; i < used && emitted < cap; i++) {\n        if (pfds[i].revents == 0) continue;\n        int64_t efd = handles[i];\n        uint64_t ev = 0ULL;\n        if (pfds[i].revents & (POLLRDNORM | POLLIN)) ev |= 1ULL;\n        if (pfds[i].revents & (POLLWRNORM | POLLOUT)) ev |= 4ULL;\n        if (pfds[i].revents & POLLERR) ev |= 8ULL;\n        if (pfds[i].revents & POLLHUP) ev |= 16ULL;\n        memcpy(out + (size_t)emitted * 16U, &efd, 8U);\n        memcpy(out + (size_t)emitted * 16U + 8U, &ev, 8U);\n        emitted++;\n    }\n    return (int64_t)emitted;\n}\n#elif defined(__APPLE__) || defined(__FreeBSD__) || defined(__OpenBSD__) || defined(__NetBSD__)\n#include <fcntl.h>\n#include <sys/types.h>\n#include <sys/event.h>\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_create(int64_t flags) {\n    (void)flags;\n    int kq = kqueue();\n    if (kq < 0) return (int64_t)(-errno);\n    (void)fcntl(kq, F_SETFD, FD_CLOEXEC);\n    return (int64_t)kq;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_ctl(int64_t pfd, int64_t op, int64_t fd, int64_t events) {\n    struct kevent ch[2];\n    int nch = 0;\n    if (op == 1LL || op == 3LL) {\n        if (events & 1LL) { EV_SET(&ch[nch], (uintptr_t)fd, EVFILT_READ, EV_ADD | EV_ENABLE, 0, 0, (void *)(intptr_t)fd); nch++; }\n        else if (op == 3LL) { EV_SET(&ch[nch], (uintptr_t)fd, EVFILT_READ, EV_DELETE, 0, 0, NULL); nch++; }\n        if (events & 4LL) { EV_SET(&ch[nch], (uintptr_t)fd, EVFILT_WRITE, EV_ADD | EV_ENABLE, 0, 0, (void *)(intptr_t)fd); nch++; }\n        else if (op == 3LL) { EV_SET(&ch[nch], (uintptr_t)fd, EVFILT_WRITE, EV_DELETE, 0, 0, NULL); nch++; }\n    } else if (op == 2LL) {\n        EV_SET(&ch[nch], (uintptr_t)fd, EVFILT_READ, EV_DELETE, 0, 0, NULL); nch++;\n        EV_SET(&ch[nch], (uintptr_t)fd, EVFILT_WRITE, EV_DELETE, 0, 0, NULL); nch++;\n    } else {\n        return -22LL;\n    }\n    if (nch == 0) return 0LL;\n    if (op == 2LL || op == 3LL) {\n        int ok = 0;\n        for (int i = 0; i < nch; i++) {\n            if (kevent((int)pfd, &ch[i], 1, NULL, 0, NULL) == 0) ok = 1;\n            else if (errno != ENOENT) return (int64_t)(-errno);\n        }\n        (void)ok;\n        return 0LL;\n    }\n    return (kevent((int)pfd, ch, nch, NULL, 0, NULL) < 0) ? (int64_t)(-errno) : 0LL;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_wait(int64_t pfd, int64_t out_ptr, int64_t max_events, int64_t timeout_ms) {\n    if (max_events <= 0) return 0LL;\n    if (max_events > PROTEUS_OSAL_MAX_EVENTS) max_events = PROTEUS_OSAL_MAX_EVENTS;\n    int cap = (max_events > PROTEUS_OSAL_POLL_BATCH) ? PROTEUS_OSAL_POLL_BATCH : (int)max_events;\n    struct kevent evs[PROTEUS_OSAL_POLL_BATCH];\n    struct timespec ts;\n    struct timespec *tsp = NULL;\n    if (timeout_ms >= 0) {\n        ts.tv_sec = (time_t)(timeout_ms / 1000LL);\n        ts.tv_nsec = (long)((timeout_ms % 1000LL) * 1000000LL);\n        tsp = &ts;\n    }\n    int n = kevent((int)pfd, NULL, 0, evs, cap, tsp);\n    if (n < 0) return (int64_t)(-errno);\n    uint8_t *out = (uint8_t *)(uintptr_t)out_ptr;\n    for (int i = 0; i < n; i++) {\n        int64_t efd = (int64_t)(uintptr_t)evs[i].ident;\n        uint64_t ev = 0ULL;\n        if (evs[i].filter == EVFILT_READ) ev |= 1ULL;\n        if (evs[i].filter == EVFILT_WRITE) ev |= 4ULL;\n        if (evs[i].flags & EV_ERROR) ev |= 8ULL;\n        if (evs[i].flags & EV_EOF) ev |= 16ULL;\n        memcpy(out + (size_t)i * 16U, &efd, 8U);\n        memcpy(out + (size_t)i * 16U + 8U, &ev, 8U);\n    }\n    return (int64_t)n;\n}\n#else\n#include <sys/epoll.h>\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_create(int64_t flags) {\n    (void)flags;\n    int ep = epoll_create1(EPOLL_CLOEXEC);\n    return (ep < 0) ? (int64_t)(-errno) : (int64_t)ep;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_ctl(int64_t pfd, int64_t op, int64_t fd, int64_t events) {\n    int eop = (op == 1LL) ? EPOLL_CTL_ADD : ((op == 2LL) ? EPOLL_CTL_DEL : ((op == 3LL) ? EPOLL_CTL_MOD : -1));\n    if (eop < 0) return -22LL;\n    struct epoll_event ev;\n    memset(&ev, 0, sizeof(ev));\n    uint32_t ee = 0U;\n    if (events & 1LL) ee |= EPOLLIN;\n    if (events & 4LL) ee |= EPOLLOUT;\n    ev.events = ee;\n    ev.data.fd = (int)fd;\n    int rc = epoll_ctl((int)pfd, eop, (int)fd, (eop == EPOLL_CTL_DEL) ? NULL : &ev);\n    return (rc < 0) ? (int64_t)(-errno) : 0LL;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_poll_wait(int64_t pfd, int64_t out_ptr, int64_t max_events, int64_t timeout_ms) {\n    if (max_events <= 0) return 0LL;\n    if (max_events > PROTEUS_OSAL_MAX_EVENTS) max_events = PROTEUS_OSAL_MAX_EVENTS;\n    int cap = (max_events > PROTEUS_OSAL_POLL_BATCH) ? PROTEUS_OSAL_POLL_BATCH : (int)max_events;\n    struct epoll_event evs[PROTEUS_OSAL_POLL_BATCH];\n    int n = epoll_wait((int)pfd, evs, cap, (int)timeout_ms);\n    if (n < 0) return (int64_t)(-errno);\n    uint8_t *out = (uint8_t *)(uintptr_t)out_ptr;\n    for (int i = 0; i < n; i++) {\n        int64_t efd = (int64_t)evs[i].data.fd;\n        uint64_t ev = 0ULL;\n        if (evs[i].events & EPOLLIN) ev |= 1ULL;\n        if (evs[i].events & EPOLLOUT) ev |= 4ULL;\n        if (evs[i].events & EPOLLERR) ev |= 8ULL;\n        if (evs[i].events & EPOLLHUP) ev |= 16ULL;\n        memcpy(out + (size_t)i * 16U, &efd, 8U);\n        memcpy(out + (size_t)i * 16U + 8U, &ev, 8U);\n    }\n    return (int64_t)n;\n}\n#endif")
              (emit "")))
          (%c-rt-unit! units-box #f
            '("proteus_osal_mmap" "proteus_osal_munmap")
            '()
            (lambda ()
              (%c-emit-blob! "\n/* --- OSAL Unit 5/5: osal_mmap (Issue #1331) --- */\n#ifdef _WIN32\n#ifndef WIN32_LEAN_AND_MEAN\n#define WIN32_LEAN_AND_MEAN\n#endif\n#include <windows.h>\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_mmap(int64_t len, int64_t prot) {\n    if (len <= 0) return -22LL;\n    DWORD p = PAGE_READWRITE;\n    if (prot == 1LL) p = PAGE_READONLY;\n    else if (prot == 5LL) p = PAGE_EXECUTE_READ;\n    void *ptr = VirtualAlloc(NULL, (size_t)len, MEM_COMMIT | MEM_RESERVE, p);\n    return ptr ? (int64_t)(uintptr_t)ptr : -12LL;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_munmap(int64_t addr, int64_t len) {\n    (void)len;\n    if (addr == 0) return -22LL;\n    return VirtualFree((void *)(uintptr_t)addr, 0, MEM_RELEASE) ? 0LL : -22LL;\n}\n#else\n#include <sys/mman.h>\n#ifndef MAP_ANONYMOUS\n#if defined(MAP_ANON)\n#define MAP_ANONYMOUS MAP_ANON\n#else\n#define MAP_ANONYMOUS 0x20\n#endif\n#endif\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_mmap(int64_t len, int64_t prot) {\n    if (len <= 0) return -22LL;\n    int hp = 0;\n    if (prot & 1LL) hp |= PROT_READ;\n    if (prot & 2LL) hp |= PROT_WRITE;\n    if (prot & 4LL) hp |= PROT_EXEC;\n    void *ptr = mmap(NULL, (size_t)len, hp, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);\n    return (ptr == MAP_FAILED) ? -12LL : (int64_t)(uintptr_t)ptr;\n}\nstatic inline PROTEUS_UNUSED int64_t proteus_osal_munmap(int64_t addr, int64_t len) {\n    if (addr == 0 || len <= 0) return -22LL;\n    return (munmap((void *)(uintptr_t)addr, (size_t)len) != 0) ? -22LL : 0LL;\n}\n#endif")
              (emit "")))
))

(define (%c-emit-bitop-runtime-units! units-box)
    (%c-rt-unit! units-box #f '("proteus_clz32") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_clz32(uint64_t x) {\n    uint32_t v = (uint32_t)x;\n    if (v == 0U) return 32ULL;\n    uint64_t n = 0ULL;\n    while ((v & 0x80000000U) == 0U) { n++; v <<= 1; }\n    return n;\n}")))
    (%c-rt-unit! units-box #f '("proteus_clz64") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_clz64(uint64_t v) {\n    if (v == 0ULL) return 64ULL;\n    uint64_t n = 0ULL;\n    while ((v & 0x8000000000000000ULL) == 0ULL) { n++; v <<= 1; }\n    return n;\n}")))
    (%c-rt-unit! units-box #f '("proteus_ctz32") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_ctz32(uint64_t x) {\n    uint32_t v = (uint32_t)x;\n    if (v == 0U) return 32ULL;\n    uint64_t n = 0ULL;\n    while ((v & 1U) == 0U) { n++; v >>= 1; }\n    return n;\n}")))
    (%c-rt-unit! units-box #f '("proteus_ctz64") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_ctz64(uint64_t v) {\n    if (v == 0ULL) return 64ULL;\n    uint64_t n = 0ULL;\n    while ((v & 1ULL) == 0ULL) { n++; v >>= 1; }\n    return n;\n}")))
    (%c-rt-unit! units-box #f '("proteus_popcnt32") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_popcnt32(uint64_t x) {\n    uint32_t v = (uint32_t)x; uint64_t n = 0ULL;\n    while (v != 0U) { v &= (v - 1U); n++; }\n    return n;\n}")))
    (%c-rt-unit! units-box #f '("proteus_popcnt64") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_popcnt64(uint64_t v) {\n    uint64_t n = 0ULL;\n    while (v != 0ULL) { v &= (v - 1ULL); n++; }\n    return n;\n}")))
    (%c-rt-unit! units-box #f '("proteus_bswap16") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_bswap16(uint64_t x) {\n    uint32_t v = (uint32_t)(x & 0xFFFFULL);\n    return (uint64_t)(((v >> 8) & 0xFFU) | ((v & 0xFFU) << 8));\n}")))
    (%c-rt-unit! units-box #f '("proteus_bswap32") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_bswap32(uint64_t x) {\n    uint32_t v = (uint32_t)x;\n    return (uint64_t)(((v & 0xFF000000U) >> 24) | ((v & 0x00FF0000U) >> 8) | ((v & 0x0000FF00U) << 8) | ((v & 0x000000FFU) << 24));\n}")))
    (%c-rt-unit! units-box #f '("proteus_bswap64") '()
      (lambda ()
        (%c-emit-blob! "static inline PROTEUS_UNUSED uint64_t proteus_bswap64(uint64_t v) {\n    return ((v & 0xFF00000000000000ULL) >> 56) | ((v & 0x00FF000000000000ULL) >> 40) | ((v & 0x0000FF0000000000ULL) >> 24) | ((v & 0x000000FF00000000ULL) >> 8) | ((v & 0x00000000FF000000ULL) << 8) | ((v & 0x0000000000FF0000ULL) << 24) | ((v & 0x000000000000FF00ULL) << 40) | ((v & 0x00000000000000FFULL) << 56);\n}")))
)

(define (c-inline-asm-join strs sep)
  (if (null? strs)
      ""
      (let loop ((xs (cdr strs)) (acc (car strs)))
        (if (null? xs)
            acc
            (loop (cdr xs) (string-append acc sep (car xs)))))))

(define (c-inline-asm-escape str)
  (let* ((len (string-length str))
         (extra
          (let cloop ((i 0) (n 0))
            (if (>= i len)
                n
                (let ((ch (string-ref str i)))
                  (cloop (+ i 1)
                         (if (or (char=? ch #\\) (char=? ch #\"))
                             (+ n 1)
                             n)))))))
    (if (= extra 0)
        str
        (let ((out (make-string (+ len extra))))
          (let wloop ((i 0) (j 0))
            (if (>= i len)
                out
                (let ((ch (string-ref str i)))
                  (if (or (char=? ch #\\) (char=? ch #\"))
                      (begin
                        (string-set! out j #\\)
                        (string-set! out (+ j 1) ch)
                        (wloop (+ i 1) (+ j 2)))
                      (begin
                        (string-set! out j ch)
                        (wloop (+ i 1) (+ j 1)))))))))))

(define (c-inline-asm-addr-expr opnd)
  (cond
    ((and (pair? opnd) (eq? (car opnd) '%stack))
     (string-append "(uint64_t)(uintptr_t)(reg_sp + (" (c-offset->str (cadr opnd)) "))"))
    ((and (pair? opnd) (eq? (car opnd) '%mem))
     (string-append "(uint64_t)(uintptr_t)(" (c-base-ptr-str (cadr opnd)) " + (" (c-offset->str (caddr opnd)) "))"))
    (else
     (string-append "(uint64_t)(" (c-operand->str opnd) ")"))))

(define (c-inline-asm-alloc-mem-ptrs out-plans in-plans init-used)
  (let loop-o ((os out-plans) (used init-used) (acc '()))
    (if (not (null? os))
        (let ((op (car os)))
          (if (eq? (list-ref op 4) 'mem)
              (let ((ptr (inline-asm-first-free-gpr used)))
                (if (not ptr)
                    (error "Exhausted GPRs allocating C inline-asm memory pointer:" op)
                    (loop-o (cdr os)
                            (cons ptr used)
                            (cons (list (list-ref op 0) ptr (list-ref op 2)) acc))))
              (loop-o (cdr os) used acc)))
        (let loop-i ((is in-plans) (used used) (acc acc))
          (if (null? is)
              (reverse acc)
              (let ((ip (car is)))
                (if (eq? (list-ref ip 3) 'mem)
                    (let ((ptr (inline-asm-first-free-gpr used)))
                      (if (not ptr)
                          (error "Exhausted GPRs allocating C inline-asm memory pointer:" ip)
                          (loop-i (cdr is)
                                  (cons ptr used)
                                  (cons (list (list-ref ip 0) ptr (list-ref ip 2)) acc))))
                    (loop-i (cdr is) used acc))))))))

(define (emit-c-inline-asm inst)
  (let* ((plan (inline-asm-allocate-plan inst))
         (template (car plan))
         (out-plans (cadr plan))
         (in-plans (caddr plan))
         (clobbers (cadddr plan))
         (volatile? (car (cddddr plan)))
         (used-regs (car (cdr (cddddr plan))))
         (mem-ptrs (c-inline-asm-alloc-mem-ptrs out-plans in-plans used-regs))
         (mem-ptr-map (map (lambda (e) (cons (car e) (cadr e))) mem-ptrs))
         (has-mem-opnd? (not (null? mem-ptrs)))
         (expanded (inline-asm-expand-template template out-plans in-plans 'c mem-ptr-map))
         (lines (inline-asm-split-lines expanded))
         (asm-body (if (null? lines)
                       "nop"
                       (c-inline-asm-join (map c-inline-asm-escape lines) "\\n\\t")))
         (asm-literal (string-append "\".intel_syntax noprefix\\n\\t" asm-body "\\n\\t.att_syntax prefix\\n\\t\""))
         ;; Build per-GPR descriptor list: (list reg written? init-expr-or-#f)
         ;; Collect all distinct carrier GPRs + mem-ptr GPRs
         (all-bound-regs
          (inline-asm-dedup-regs
           (append
            (let loop-o ((os out-plans) (acc '()))
              (if (null? os) (reverse acc)
                  (if (eq? (list-ref (car os) 4) 'reg)
                      (loop-o (cdr os) (cons (list-ref (car os) 5) acc))
                      (loop-o (cdr os) acc))))
            (append
             (let loop-i ((is in-plans) (acc '()))
               (if (null? is) (reverse acc)
                   (let ((k (list-ref (car is) 3))
                         (c (list-ref (car is) 4)))
                     (if (and (or (eq? k 'reg) (eq? k 'tied))
                              (inline-asm-normalize-reg-sym c))
                         (loop-i (cdr is) (cons c acc))
                         (loop-i (cdr is) acc)))))
             (map cadr mem-ptrs)))))
         (reg-specs
          (map
           (lambda (r)
             (let* ((out-match
                     (let loop ((os out-plans))
                       (cond
                         ((null? os) #f)
                         ((and (eq? (list-ref (car os) 4) 'reg)
                               (eq? (list-ref (car os) 5) r))
                          (car os))
                         (else (loop (cdr os))))))
                    (in-match
                     (let loop ((is in-plans))
                       (cond
                         ((null? is) #f)
                         ((and (or (eq? (list-ref (car is) 3) 'reg)
                                   (eq? (list-ref (car is) 3) 'tied))
                               (eq? (list-ref (car is) 4) r))
                          (car is))
                         (else (loop (cdr is))))))
                    (mem-match
                     (let loop ((ms mem-ptrs))
                       (cond
                         ((null? ms) #f)
                         ((eq? (cadr (car ms)) r) (car ms))
                         (else (loop (cdr ms))))))
                    (written? (or (and out-match #t) (memq r clobbers)))
                    (init-expr
                     (cond
                       (in-match (string-append "(uint64_t)(" (c-operand->str (list-ref in-match 2)) ")"))
                       ((and out-match (list-ref out-match 3))
                        (string-append "(uint64_t)(" (c-operand->str (list-ref out-match 2)) ")"))
                       (mem-match (c-inline-asm-addr-expr (caddr mem-match)))
                       (else #f))))
               (list r written? init-expr)))
           all-bound-regs)))
    (emit "    {")
    ;; Stage all initial expressions into C temporaries before pinning physical registers
    (let loop-init ((rs reg-specs) (i 0))
      (if (not (null? rs))
          (let ((init-expr (caddr (car rs))))
            (if init-expr
                (emit-pieces5 "        uint64_t __asm_init_" (number->string i) " = " init-expr ";"))
            (loop-init (cdr rs) (+ i 1)))))
    ;; Declare pinned physical register variables
    (let loop-decl ((rs reg-specs) (i 0))
      (if (not (null? rs))
          (let* ((r (car (car rs)))
                 (r-str (inline-asm-reg->sized-str r #f))
                 (init-expr (caddr (car rs))))
            (if init-expr
                (emit-pieces-list (list "        register uint64_t __asm_reg_" r-str " __asm__(\"" r-str "\") = __asm_init_" (number->string i) ";"))
                (emit-pieces5 "        register uint64_t __asm_reg_" r-str " __asm__(\"" r-str "\");"))
            (loop-decl (cdr rs) (+ i 1)))))
    ;; Build GCC output, input, and clobber operand lists
    (let* ((c-outputs
            (let loop ((rs reg-specs) (acc '()))
              (if (null? rs)
                  (reverse acc)
                  (let* ((spec (car rs))
                         (r (car spec))
                         (written? (cadr spec))
                         (init-expr (caddr spec))
                         (r-str (inline-asm-reg->sized-str r #f)))
                    (if written?
                        (loop (cdr rs)
                              (cons (string-append (if init-expr "\"+r\"" "\"=r\"") "(__asm_reg_" r-str ")") acc))
                        (loop (cdr rs) acc))))))
           (c-inputs
            (let loop ((rs reg-specs) (acc '()))
              (if (null? rs)
                  (reverse acc)
                  (let* ((spec (car rs))
                         (r (car spec))
                         (written? (cadr spec))
                         (r-str (inline-asm-reg->sized-str r #f)))
                    (if (not written?)
                        (loop (cdr rs)
                              (cons (string-append "\"r\"(__asm_reg_" r-str ")") acc))
                        (loop (cdr rs) acc))))))
           (raw-clobs
            (let loop ((cs clobbers) (has-mem? has-mem-opnd?) (acc '()))
              (if (null? cs)
                  (let ((with-mem (if (and has-mem? (not (member "\"memory\"" acc)))
                                      (cons "\"memory\"" acc)
                                      acc)))
                    (reverse with-mem))
                  (let ((c (car cs)))
                    (cond
                      ((eq? c 'cc)
                       (loop (cdr cs) has-mem?
                             (if (member "\"cc\"" acc) acc (cons "\"cc\"" acc))))
                      ((eq? c 'memory) (loop (cdr cs) #t acc))
                      ((memq c all-bound-regs) (loop (cdr cs) has-mem? acc))
                      (else
                       (let ((rc (string-append "\"" (inline-asm-reg->sized-str c #f) "\"")))
                         (loop (cdr cs) has-mem?
                               (if (member rc acc) acc (cons rc acc)))))))))))
      (emit (cond
              ((not (null? raw-clobs))
               (string-append "        __asm__ "
                              (if volatile? "volatile " "")
                              "(" asm-literal
                              " : " (c-inline-asm-join c-outputs ", ")
                              " : " (c-inline-asm-join c-inputs ", ")
                              " : " (c-inline-asm-join raw-clobs ", ")
                              ");"))
              ((not (null? c-inputs))
               (string-append "        __asm__ "
                              (if volatile? "volatile " "")
                              "(" asm-literal
                              " : " (c-inline-asm-join c-outputs ", ")
                              " : " (c-inline-asm-join c-inputs ", ")
                              ");"))
              ((not (null? c-outputs))
               (string-append "        __asm__ "
                              (if volatile? "volatile " "")
                              "(" asm-literal
                              " : " (c-inline-asm-join c-outputs ", ")
                              ");"))
              (else
               (string-append "        __asm__ "
                              (if volatile? "volatile " "")
                              "(" asm-literal ");")))))
    ;; Write back register outputs to LIR destinations
    (for-each
     (lambda (op)
       (if (eq? (list-ref op 4) 'reg)
           (let* ((dst (list-ref op 2))
                  (r-str (inline-asm-reg->sized-str (list-ref op 5) #f)))
             (emit-pieces5 "        " (c-operand->str dst) " = (int64_t)__asm_reg_" r-str ";"))))
     out-plans)
    (emit "    }")))


(define (c-emit-native-ext-inst inst)
  (let ((op (car inst)))
    (case op
      ((%indirect-br)
       ;; ISO C99 -pedantic compliant dispatch over positive label IDs (Issue #1260)
       (let ((val (cadr inst))
             (lbls (if (and (pair? (cddr inst)) (list? (caddr inst))) (caddr inst) '())))
         (emit-pieces3 "    switch ((uint64_t)(" (c-operand->str val) ")) {")
         (for-each
          (lambda (clbl)
            (emit-pieces5 "    case " (number->string (c-blockaddr-id clbl)) "ULL: goto " (c-sanitize-label clbl) ";"))
          lbls)
         (emit "    default: abort();")
         (emit "    }")))

      ((%osal-io-open %osal-io-read %osal-io-write %osal-io-close
        %osal-clock-mono-ns
        %osal-net-socket %osal-net-bind-listen %osal-net-accept %osal-net-connect
        %osal-poll-create %osal-poll-ctl %osal-poll-wait
        %osal-mmap %osal-munmap)
       (let* ((op (car inst))
              (has-si? (pair? (cdr inst)))
              (si (if has-si? (cadr inst) 0))
              (nargs (lir-osal-op-arity op))
              (cfn (case op
                     ((%osal-io-open)        "proteus_osal_io_open")
                     ((%osal-io-read)        "proteus_osal_io_read")
                     ((%osal-io-write)       "proteus_osal_io_write")
                     ((%osal-io-close)       "proteus_osal_io_close")
                     ((%osal-clock-mono-ns)  "proteus_osal_clock_mono_ns")
                     ((%osal-net-socket)     "proteus_osal_net_socket")
                     ((%osal-net-bind-listen) "proteus_osal_net_bind_listen")
                     ((%osal-net-accept)     "proteus_osal_net_accept")
                     ((%osal-net-connect)    "proteus_osal_net_connect")
                     ((%osal-poll-create)    "proteus_osal_poll_create")
                     ((%osal-poll-ctl)       "proteus_osal_poll_ctl")
                     ((%osal-poll-wait)      "proteus_osal_poll_wait")
                     ((%osal-mmap)           "proteus_osal_mmap")
                     (else                   "proteus_osal_munmap")))
              (reg-args '("reg_arg0" "reg_arg1" "reg_arg2" "reg_tmp0"))
              (arg-str
               (let lp ((k 0) (rs reg-args) (acc ""))
                 (if (>= k nargs)
                     acc
                     (let ((part (if has-si?
                                     (string-append "*(int64_t *)(reg_sp + (" (number->string (- si (* k 8))) "))")
                                     (string-append "(int64_t)" (car rs)))))
                       (lp (+ k 1) (cdr rs)
                           (if (= k 0) part (string-append acc ", " part))))))))
         (emit-pieces-list (list "    reg_ret = (uint64_t)" cfn "(" arg-str ");"))))

      ((%c-atomic-load)
       (let* ((mty (cadr inst))
              (dst (caddr inst))
              (ptr (cadddr inst))
              (cty (case mty ((u8) "uint8_t") ((u16) "uint16_t") ((u32) "uint32_t") (else "uint64_t"))))
         (emit-pieces-list (list "    " (c-reg->str dst) " = (uint64_t)__atomic_load_n((" cty " *)(uintptr_t)" (c-reg->str ptr) ", __ATOMIC_SEQ_CST);"))))

      ((%c-atomic-store)
       (let* ((mty (cadr inst))
              (ptr (caddr inst))
              (val (cadddr inst))
              (ord (list-ref inst 4))
              (cty (case mty ((u8) "uint8_t") ((u16) "uint16_t") ((u32) "uint32_t") (else "uint64_t"))))
         (emit-pieces-list (list "    __atomic_store_n((" cty " *)(uintptr_t)" (c-reg->str ptr) ", (" cty ")" (c-reg->str val) ", " (number->string ord) ");"))))

      ((%c-atomic-xchg)
       (let* ((mty (cadr inst))
              (dst (caddr inst))
              (ptr (cadddr inst))
              (val (list-ref inst 4))
              (cty (case mty ((u8) "uint8_t") ((u16) "uint16_t") ((u32) "uint32_t") (else "uint64_t"))))
         (emit-pieces-list (list "    " (c-reg->str dst) " = (uint64_t)__atomic_exchange_n((" cty " *)(uintptr_t)" (c-reg->str ptr) ", (" cty ")" (c-reg->str val) ", __ATOMIC_SEQ_CST);"))))

      ((%c-atomic-cmpxchg)
       (let* ((mty (cadr inst))
              (dst (caddr inst))
              (ptr (cadddr inst))
              (exp (list-ref inst 4))
              (des (list-ref inst 5))
              (cty (case mty ((u8) "uint8_t") ((u16) "uint16_t") ((u32) "uint32_t") (else "uint64_t"))))
         (emit-pieces-list (list "    " (c-reg->str dst) " = (uint64_t)__atomic_compare_exchange_n((" cty " *)(uintptr_t)" (c-reg->str ptr) ", (" cty " *)(uintptr_t)" (c-reg->str exp) ", (" cty ")" (c-reg->str des) ", 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST);"))))

      ((%c-atomic-fetch-op)
       (let* ((aop (cadr inst))
              (mty (caddr inst))
              (dst (cadddr inst))
              (ptr (list-ref inst 4))
              (val (list-ref inst 5))
              (fn (string-append "__atomic_fetch_" (symbol->string aop)))
              (cty (case mty ((u8) "uint8_t") ((u16) "uint16_t") ((u32) "uint32_t") (else "uint64_t"))))
         (emit-pieces-list (list "    " (c-reg->str dst) " = (uint64_t)" fn "((" cty " *)(uintptr_t)" (c-reg->str ptr) ", (" cty ")" (c-reg->str val) ", __ATOMIC_SEQ_CST);"))))

      ((%c-bitop)
       (let* ((opk (cadr inst))
              (dst (caddr inst))
              (src (cadddr inst))
              (fn (case opk
                    ((clz32) "proteus_clz32")
                    ((clz64) "proteus_clz64")
                    ((ctz32) "proteus_ctz32")
                    ((ctz64) "proteus_ctz64")
                    ((popcnt32) "proteus_popcnt32")
                    ((popcnt64) "proteus_popcnt64")
                    ((bswap16) "proteus_bswap16")
                    ((bswap32) "proteus_bswap32")
                    ((bswap64) "proteus_bswap64")
                    (else "proteus_clz64"))))
         (emit-pieces-list (list "    " (c-operand->str dst) " = " fn "((uint64_t)" (c-operand->str src) ");"))))

      ((%inline-asm)
       (emit-c-inline-asm inst))

      ;; --- 80-bit x87 Extended Precision long double (Issue #1386) ---
      ((%f80-from-f64)
       (emit-pieces5 "    proteus_f80_store((uint64_t)" (c-operand->str (cadr inst)) ", (long double)(double)" (c-operand->str (caddr inst)) ");"))

      ((%f80-to-f64)
       (emit-pieces5 "    " (c-operand->str (cadr inst)) " = (double)proteus_f80_load((uint64_t)" (c-operand->str (caddr inst)) ");"))

      ((%f80-from-f32)
       (emit-pieces5 "    proteus_f80_store((uint64_t)" (c-operand->str (cadr inst)) ", (long double)(float)(double)" (c-operand->str (caddr inst)) ");"))

      ((%f80-to-f32)
       (emit-pieces5 "    " (c-operand->str (cadr inst)) " = (double)(float)proteus_f80_load((uint64_t)" (c-operand->str (caddr inst)) ");"))

      ((%f80-from-i64)
       (emit-pieces5 "    proteus_f80_store((uint64_t)" (c-operand->str (cadr inst)) ", (long double)(int64_t)" (c-operand->str (caddr inst)) ");"))

      ((%f80-from-u64)
       (emit-pieces5 "    proteus_f80_store((uint64_t)" (c-operand->str (cadr inst)) ", (long double)(uint64_t)" (c-operand->str (caddr inst)) ");"))

      ((%f80-to-i64)
       (emit-pieces5 "    { long double _fv = proteus_f80_load((uint64_t)" (c-operand->str (caddr inst)) "); " (c-operand->str (cadr inst)) " = (_fv != _fv || _fv < -9223372036854775808.0L || _fv >= 9223372036854775808.0L) ? 0x8000000000000000ULL : (uint64_t)((int64_t)_fv); }"))

      ((%f80-to-u64)
       (emit-pieces5 "    { long double _fv = proteus_f80_load((uint64_t)" (c-operand->str (caddr inst)) "); " (c-operand->str (cadr inst)) " = (_fv != _fv || _fv <= -1.0L || _fv >= 18446744073709551616.0L) ? 0x8000000000000000ULL : ((_fv < 0.0L) ? 0ULL : (uint64_t)_fv); }"))

      ((%f80-add %f80-sub %f80-mul %f80-div)
       (let ((cop (case op ((%f80-add) "+") ((%f80-sub) "-") ((%f80-mul) "*") (else "/"))))
         (emit-pieces-list (list "    proteus_f80_store((uint64_t)" (c-operand->str (cadr inst)) ", proteus_f80_load((uint64_t)" (c-operand->str (caddr inst)) ") " cop " proteus_f80_load((uint64_t)" (c-operand->str (cadddr inst)) "));"))))

      ((%f80-neg)
       (emit-pieces5 "    proteus_f80_store((uint64_t)" (c-operand->str (cadr inst)) ", -proteus_f80_load((uint64_t)" (c-operand->str (caddr inst)) "));"))

      ((%f80-cmp)
       (let ((cop (case (cadr inst)
                    ((oeq) "==") ((une) "!=") ((olt) "<") ((ole) "<=") ((ogt) ">") (else ">="))))
         (emit-pieces-list (list "    " (c-operand->str (caddr inst)) " = (proteus_f80_load((uint64_t)" (c-operand->str (cadddr inst)) ") " cop " proteus_f80_load((uint64_t)" (c-operand->str (list-ref inst 4)) ")) ? 1ULL : 0ULL;"))))

      ((%f80-ret-load)
       (emit-pieces3 "    reg_f80_st[(reg_f80_sp++) & 3] = proteus_f80_load((uint64_t)" (c-operand->str (cadr inst)) ");"))

      ((%f80-ret-store)
       (emit-pieces3 "    proteus_f80_store((uint64_t)" (c-operand->str (cadr inst)) ", reg_f80_st[(--reg_f80_sp) & 3]);"))

      ;; --- 128-bit Packed Vector SIMD (UB-Safe ANSI C99 Scalar / proteus_v128_t, #1300/#1392) ---
      ((%vload-128)
       (let* ((dst (cadr inst))
              (base-str (c-base-ptr-str (caddr inst)))
              (off-str (c-offset->str (cadddr inst)))
              (dv? (eq? (c-vreg-mty dst) 'v128))
              (dlo (if dv? (string-append "&" (c-operand->str dst) ".lo") (string-append "&" (c-operand->str dst))))
              (dhi (if dv? (string-append "&" (c-operand->str dst) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx dst)) "]"))))
         (emit-pieces-list (list "    { const char *_vp = " base-str " + (" off-str "); memcpy(" dlo ", _vp, 8); memcpy(" dhi ", _vp + 8, 8); }"))))

      ((%vstore-128)
       (let* ((base-str (c-base-ptr-str (cadr inst)))
              (off-str (c-offset->str (caddr inst)))
              (src (cadddr inst))
              (sv? (eq? (c-vreg-mty src) 'v128))
              (slo (if sv? (string-append "&" (c-operand->str src) ".lo") (string-append "&" (c-operand->str src))))
              (shi (if sv? (string-append "&" (c-operand->str src) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx src)) "]"))))
         (emit-pieces-list (list "    { char *_vp = " base-str " + (" off-str "); memcpy(_vp, " slo ", 8); memcpy(_vp + 8, " shi ", 8); }"))))

      ((%vmov-128)
       (let* ((dst (cadr inst)) (src (caddr inst))
              (dv? (eq? (c-vreg-mty dst) 'v128))
              (sv? (eq? (c-vreg-mty src) 'v128)))
         (if (and dv? sv?)
             (emit-pieces5 "    " (c-operand->str dst) " = " (c-operand->str src) ";")
             (let ((dlo (if dv? (string-append "&" (c-operand->str dst) ".lo") (string-append "&" (c-operand->str dst))))
                   (dhi (if dv? (string-append "&" (c-operand->str dst) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx dst)) "]")))
                   (slo (if sv? (string-append "&" (c-operand->str src) ".lo") (string-append "&" (c-operand->str src))))
                   (shi (if sv? (string-append "&" (c-operand->str src) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx src)) "]"))))
               (emit-pieces-list (list "    { memcpy(" dlo ", " slo ", 8); memcpy(" dhi ", " shi ", 8); }"))))))

      ((%vadd-f64x2 %vsub-f64x2 %vmul-f64x2 %vdiv-f64x2)
       (let* ((dst (cadr inst)) (src (caddr inst))
              (dv? (eq? (c-vreg-mty dst) 'v128))
              (sv? (eq? (c-vreg-mty src) 'v128))
              (dlo (if dv? (string-append "&" (c-operand->str dst) ".lo") (string-append "&" (c-operand->str dst))))
              (dhi (if dv? (string-append "&" (c-operand->str dst) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx dst)) "]")))
              (slo (if sv? (string-append "&" (c-operand->str src) ".lo") (string-append "&" (c-operand->str src))))
              (shi (if sv? (string-append "&" (c-operand->str src) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx src)) "]")))
              (cop (case op ((%vadd-f64x2) "+=") ((%vsub-f64x2) "-=") ((%vmul-f64x2) "*=") (else "/="))))
         (emit-pieces-list (list "    { double _dl = 0.0, _dh = 0.0, _sl = 0.0, _sh = 0.0; memcpy(&_dl, " dlo ", 8); memcpy(&_dh, " dhi ", 8); memcpy(&_sl, " slo ", 8); memcpy(&_sh, " shi ", 8); _dl " cop " _sl; _dh " cop " _sh; memcpy(" dlo ", &_dl, 8); memcpy(" dhi ", &_dh, 8); }"))))

      ((%vadd-i32x4 %vsub-i32x4)
       (let* ((dst (cadr inst)) (src (caddr inst))
              (dv? (eq? (c-vreg-mty dst) 'v128))
              (sv? (eq? (c-vreg-mty src) 'v128))
              (dlo (if dv? (string-append "&" (c-operand->str dst) ".lo") (string-append "&" (c-operand->str dst))))
              (dhi (if dv? (string-append "&" (c-operand->str dst) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx dst)) "]")))
              (slo (if sv? (string-append "&" (c-operand->str src) ".lo") (string-append "&" (c-operand->str src))))
              (shi (if sv? (string-append "&" (c-operand->str src) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx src)) "]")))
              (cop (if (eq? op '%vsub-i32x4) "-=" "+=")))
         (emit-pieces-list (list "    { uint32_t _d[4], _s[4]; memcpy(&_d[0], " dlo ", 8); memcpy(&_d[2], " dhi ", 8); memcpy(&_s[0], " slo ", 8); memcpy(&_s[2], " shi ", 8); _d[0] " cop " _s[0]; _d[1] " cop " _s[1]; _d[2] " cop " _s[2]; _d[3] " cop " _s[3]; memcpy(" dlo ", &_d[0], 8); memcpy(" dhi ", &_d[2], 8); }"))))

      ((%vadd-i64x2 %vsub-i64x2 %vxor-128 %vand-128 %vor-128)
       (let* ((dst (cadr inst)) (src (caddr inst))
              (dv? (eq? (c-vreg-mty dst) 'v128))
              (sv? (eq? (c-vreg-mty src) 'v128))
              (dlo (if dv? (string-append "&" (c-operand->str dst) ".lo") (string-append "&" (c-operand->str dst))))
              (dhi (if dv? (string-append "&" (c-operand->str dst) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx dst)) "]")))
              (slo (if sv? (string-append "&" (c-operand->str src) ".lo") (string-append "&" (c-operand->str src))))
              (shi (if sv? (string-append "&" (c-operand->str src) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx src)) "]")))
              (cop (case op
                     ((%vadd-i64x2) "+=")
                     ((%vsub-i64x2) "-=")
                     ((%vxor-128) "^=")
                     ((%vand-128) "&=")
                     (else "|="))))
         (emit-pieces-list (list "    { uint64_t _dl = 0, _dh = 0, _sl = 0, _sh = 0; memcpy(&_dl, " dlo ", 8); memcpy(&_dh, " dhi ", 8); memcpy(&_sl, " slo ", 8); memcpy(&_sh, " shi ", 8); _dl " cop " _sl; _dh " cop " _sh; memcpy(" dlo ", &_dl, 8); memcpy(" dhi ", &_dh, 8); }"))))

      ((%vpack-f64x2)
       (let* ((dst (cadr inst)) (lo (caddr inst)) (hi (cadddr inst))
              (dv? (eq? (c-vreg-mty dst) 'v128))
              (dlo (if dv? (string-append "&" (c-operand->str dst) ".lo") (string-append "&" (c-operand->str dst))))
              (dhi (if dv? (string-append "&" (c-operand->str dst) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx dst)) "]"))))
         (emit-pieces-list (list "    { uint64_t _lo = 0, _hi = 0; memcpy(&_lo, &" (c-operand->str lo) ", 8); memcpy(&_hi, &" (c-operand->str hi) ", 8); memcpy(" dlo ", &_lo, 8); memcpy(" dhi ", &_hi, 8); }"))))

      ((%vextract-f64x2)
       (let* ((dst (cadr inst)) (src (caddr inst)) (lane (cadddr inst))
              (sv? (eq? (c-vreg-mty src) 'v128))
              (slo (if sv? (string-append "&" (c-operand->str src) ".lo") (string-append "&" (c-operand->str src))))
              (shi (if sv? (string-append "&" (c-operand->str src) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx src)) "]"))))
         (if (= lane 0)
             (emit-pieces5 "    memcpy(&" (c-operand->str dst) ", " slo ", 8);")
             (emit-pieces5 "    memcpy(&" (c-operand->str dst) ", " shi ", 8);"))))

      ((%vsplat-i32x4)
       (let* ((dst (cadr inst)) (src (caddr inst))
              (dv? (eq? (c-vreg-mty dst) 'v128))
              (dlo (if dv? (string-append "&" (c-operand->str dst) ".lo") (string-append "&" (c-operand->str dst))))
              (dhi (if dv? (string-append "&" (c-operand->str dst) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx dst)) "]"))))
         (emit-pieces-list (list "    { uint32_t _v = (uint32_t)(" (c-operand->str src) "); uint32_t _a[4] = { _v, _v, _v, _v }; memcpy(" dlo ", &_a[0], 8); memcpy(" dhi ", &_a[2], 8); }"))))

      ((%vsplat-i64x2)
       (let* ((dst (cadr inst)) (src (caddr inst))
              (dv? (eq? (c-vreg-mty dst) 'v128))
              (dlo (if dv? (string-append "&" (c-operand->str dst) ".lo") (string-append "&" (c-operand->str dst))))
              (dhi (if dv? (string-append "&" (c-operand->str dst) ".hi") (string-append "&reg_vhi[" (number->string (c-freg-idx dst)) "]"))))
         (emit-pieces-list (list "    { uint64_t _v = (uint64_t)(" (c-opnd-as-u64-str src) "); memcpy(" dlo ", &_v, 8); memcpy(" dhi ", &_v, 8); }"))))


      (else
       (error "Unknown native-ext LIR opcode in C backend:" inst)))))
