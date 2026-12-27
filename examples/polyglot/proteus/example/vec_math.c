#include "vec_math.h"

int32_t vm_add_i32(int32_t a, int32_t b) {
    return a + b;
}

int32_t vm_is_positive(int32_t x) {
    return x > 0 ? 1 : 0;
}

uint64_t vm_add_u64(uint64_t a, uint64_t b) {
    return a + b;
}

float vm_scale_f32(float x, float k) {
    return x * k;
}

double vm_dot2(struct Vec2 a, struct Vec2 b) {
    return a.x * b.x + a.y * b.y;
}

struct Vec2 vm_vec2_add(struct Vec2 a, struct Vec2 b) {
    struct Vec2 out;
    out.x = a.x + b.x;
    out.y = a.y + b.y;
    return out;
}

struct Vec4 vm_vec4_make(int64_t a, int64_t b, int64_t c, int64_t d) {
    struct Vec4 out;
    out.a = a;
    out.b = b;
    out.c = c;
    out.d = d;
    return out;
}

int64_t vm_vec4_sum(struct Vec4 v) {
    return v.a + v.b + v.c + v.d;
}

int32_t vm_sum_bytes(const uint8_t *buf, int32_t len) {
    int32_t i;
    int32_t acc = 0;
    if (!buf || len <= 0) {
        return 0;
    }
    for (i = 0; i < len; i++) {
        acc += (int32_t)buf[i];
    }
    return acc;
}

int32_t vm_str_len(const char *s) {
    int32_t n = 0;
    if (!s) {
        return 0;
    }
    while (s[n] != '\0') {
        n++;
    }
    return n;
}

int32_t vm_ctx_id(struct OpaqueCtx *ctx) {
    return ctx ? ctx->id : -1;
}
