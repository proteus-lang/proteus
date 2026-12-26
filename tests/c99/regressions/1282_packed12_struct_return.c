/* Minimal regression for Issue #1282: 12-byte packed struct by-value return (%rax/%rdx) */
#include <stdio.h>
#include <stdint.h>

struct __attribute__((packed)) Pack12 {
    uintptr_t hi;
    unsigned int lo;
};

static struct Pack12 make_pack12(uintptr_t hi, unsigned int lo) {
    struct Pack12 p;
    p.hi = hi;
    p.lo = lo;
    return p;
}

static uint64_t fold_pack12(struct Pack12 p) {
    return (uint64_t)p.hi ^ ((uint64_t)p.lo * 0x9e3779b1ULL);
}

int main(void) {
    uint64_t h = 0x123456789ABCDEF0ULL;
    for (unsigned int i = 0U; i < 8U; i++) {
        struct Pack12 p = make_pack12((uintptr_t)(h ^ (uint64_t)i), 987654321U + i);
        if (p.lo != 987654321U + i) {
            return 1;
        }
        h ^= fold_pack12(p);
    }
    printf("pack12=%zu,%llu\n", sizeof(struct Pack12), (unsigned long long)h);
    return (int)(h & 127ULL);
}
