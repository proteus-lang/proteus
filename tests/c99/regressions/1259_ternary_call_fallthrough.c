/* Minimal regression for Issue #1259: nested/chained ternary with function calls */
#include <stdio.h>
#include <stdint.h>

static uint32_t fn_a(uint32_t x, uint32_t y) {
    return (uint32_t)((x * 1103515245U) + (y ^ 0x3C3CU));
}

static uint32_t fn_b(uint32_t x, uint32_t y) {
    return (uint32_t)((x ^ 0xC3C3U) + (y * 2654435761U));
}

static uint32_t eval_chain(uint32_t c, uint32_t a, uint32_t b) {
    uint32_t r1 = ((c & 1U) != 0U) ? fn_a(a, b) : fn_b(b, a);
    uint32_t r2 = ((c & 2U) != 0U)
        ? (((c & 4U) != 0U) ? fn_b(r1, a) : fn_a(r1, b))
        : fn_a(b, r1);
    uint32_t r3 = ((r1 ^ r2) & 1U) ? r1 : r2;
    return (uint32_t)(r1 ^ r2 ^ r3);
}

int main(void) {
    uint32_t h = 0U;
    for (uint32_t i = 0U; i < 16U; i++) {
        h = (h * 131U) ^ eval_chain(i, 100U + i, 200U + (i * 3U));
    }
    printf("ternary=%u\n", h);
    return (int)(h & 127U);
}
