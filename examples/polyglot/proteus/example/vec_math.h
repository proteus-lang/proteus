#ifndef PROTEUS_EXAMPLE_VEC_MATH_H
#define PROTEUS_EXAMPLE_VEC_MATH_H

#include <stdint.h>

enum VecMode {
    VEC_MODE_ADD = 1,
    VEC_MODE_SUB = 2,
    VEC_MODE_SCALE = 3
};

/* 16-byte SSE aggregate (SysV AMD64: SSE, SSE) */
struct Vec2 {
    double x;
    double y;
};

/* 32-byte INTEGER aggregate (SysV AMD64: MEMORY / sret) */
struct Vec4 {
    int64_t a;
    int64_t b;
    int64_t c;
    int64_t d;
};

struct OpaqueCtx {
    int32_t id;
};

int32_t vm_add_i32(int32_t a, int32_t b);
int32_t vm_is_positive(int32_t x);
uint64_t vm_add_u64(uint64_t a, uint64_t b);
float vm_scale_f32(float x, float k);
double vm_dot2(struct Vec2 a, struct Vec2 b);
struct Vec2 vm_vec2_add(struct Vec2 a, struct Vec2 b);
struct Vec4 vm_vec4_make(int64_t a, int64_t b, int64_t c, int64_t d);
int64_t vm_vec4_sum(struct Vec4 v);
int32_t vm_sum_bytes(const uint8_t *buf, int32_t len);
int32_t vm_str_len(const char *s);
int32_t vm_ctx_id(struct OpaqueCtx *ctx);

#endif
