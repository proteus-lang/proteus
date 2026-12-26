/* Minimal regression for Issue #1259: 13-case jump-table switch with 8 live args */
#include <stdio.h>
#include <stdint.h>

static uint32_t leaf(uint32_t x, uint32_t y) {
    return (uint32_t)((x * 1664525U) + (y ^ 0x5A5AU));
}

static uint32_t dispatch13(uint32_t sel, uint32_t a0, uint32_t a1, uint32_t a2,
                           uint32_t a3, uint32_t a4, uint32_t a5, uint32_t a6) {
    uint32_t acc = a0 ^ a6;
    switch (sel % 13U) {
        case 0U:  acc += leaf(a0, a4) + 1U;  break;
        case 1U:  acc ^= leaf(a1, a5) + 2U;  break;
        case 2U:  acc += leaf(a2, a6) + 3U;  break;
        case 3U:  acc ^= leaf(a3, a0) + 4U;  break;
        case 4U:  acc += leaf(a4, a1) + 5U;  break;
        case 5U:  acc ^= leaf(a5, a2) + 6U;  break;
        case 6U:  acc += leaf(a6, a3) + 7U;  break;
        case 7U:  acc ^= leaf(a0, a5) + 8U;  break;
        case 8U:  acc += leaf(a1, a6) + 9U;  break;
        case 9U:  acc ^= leaf(a2, a4) + 10U; break;
        case 10U: acc += leaf(a3, a5) + 11U; break;
        case 11U: acc ^= leaf(a4, a6) + 12U; break;
        case 12U: acc += leaf(a5, a0) + 13U; break;
        default:  acc ^= a0 + a6;            break;
    }
    /* Arguments a4, a5, a6 (including stack-passed args) remain live post-switch */
    return (uint32_t)(acc ^ a4 ^ (a5 << 1) ^ a6);
}

int main(void) {
    uint32_t h = 0U;
    for (uint32_t i = 0U; i < 26U; i++) {
        h = (h * 33U) ^ dispatch13(i, 11U + i, 23U + i, 37U + i, 41U + i, 53U + i, 67U + i, 79U + i);
    }
    printf("switch13=%u\n", h);
    return (int)(h & 127U);
}
