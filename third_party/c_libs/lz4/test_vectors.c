/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Test vectors for lz4_block.c
 */
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int compress_bound(int len);
int compress_block(const uint8_t *src, size_t len, uint8_t *dst, size_t cap);
int decompress_block(const uint8_t *src, size_t len, uint8_t *dst, size_t cap);

static int roundtrip(const char *label, const uint8_t *in, size_t len, int *out_clen) {
    uint8_t cbuf[1024];
    uint8_t dbuf[1024];
    int bound = compress_bound((int)len);
    int clen;
    int dlen;
    size_t i;

    if (bound < 0 || bound > (int)sizeof(cbuf)) {
        fprintf(stderr, "FAIL %s: bad bound %d\n", label, bound);
        return 1;
    }
    clen = compress_block(in, len, cbuf, sizeof(cbuf));
    if (clen < 0) {
        fprintf(stderr, "FAIL %s: compress failed\n", label);
        return 1;
    }
    dlen = decompress_block(cbuf, (size_t)clen, dbuf, sizeof(dbuf));
    if (dlen != (int)len) {
        fprintf(stderr, "FAIL %s: len mismatch expected=%zu actual=%d\n", label, len, dlen);
        return 1;
    }
    for (i = 0; i < len; i++) {
        if (dbuf[i] != in[i]) {
            fprintf(stderr, "FAIL %s: byte mismatch at %zu\n", label, i);
            return 1;
        }
    }
    if (out_clen != NULL) {
        *out_clen = clen;
    }
    return 0;
}

int main(void) {
    static const char *SHORT_S = "hello";
    static const char *MIXED_S =
        "proteus-lz4-test-vector:proteus-lz4-test-vector:"
        "{\"key\":\"value\",\"nums\":[1,2,3,4,5]};"
        "{\"key\":\"value\",\"nums\":[1,2,3,4,5]};";
    uint8_t rep[128];
    uint8_t prng[64];
    uint8_t bad[4];
    uint8_t small[4];
    uint32_t seed = 0x12345678u;
    int c_rep = 0;
    int c_mix = 0;
    int fails = 0;
    size_t i;

    for (i = 0; i < sizeof(rep); i++) {
        rep[i] = (uint8_t)'A';
    }
    for (i = 0; i < sizeof(prng); i++) {
        seed = seed * 1664525u + 1013904223u;
        prng[i] = (uint8_t)((seed >> 16) & 0xffu);
    }

    fails += roundtrip("empty", (const uint8_t *)"", 0, NULL);
    fails += roundtrip("short", (const uint8_t *)SHORT_S, strlen(SHORT_S), NULL);
    fails += roundtrip("rep128", rep, sizeof(rep), &c_rep);
    fails += roundtrip("mixed", (const uint8_t *)MIXED_S, strlen(MIXED_S), &c_mix);
    fails += roundtrip("prng64", prng, sizeof(prng), NULL);

    if (c_rep >= (int)sizeof(rep)) {
        fprintf(stderr, "FAIL rep128 did not compress: %d\n", c_rep);
        fails++;
    }
    /* Negative checks: bound overflow, tiny cap, offset=0 corrupt stream, truncated */
    if (compress_bound(-1) != -1) {
        fprintf(stderr, "FAIL bound(-1)\n");
        fails++;
    }
    if (compress_block(rep, sizeof(rep), small, sizeof(small)) != -1) {
        fprintf(stderr, "FAIL tiny dst cap\n");
        fails++;
    }
    bad[0] = 0x10u; /* 1 literal */
    bad[1] = 'x';
    bad[2] = 0x00u; /* offset 0 -> invalid */
    bad[3] = 0x00u;
    if (decompress_block(bad, 4, small, sizeof(small)) != -1) {
        fprintf(stderr, "FAIL offset=0 must fail\n");
        fails++;
    }
    if (decompress_block(bad, 3, small, sizeof(small)) != -1) {
        fprintf(stderr, "FAIL truncated stream must fail\n");
        fails++;
    }

    if (fails != 0) {
        return 1;
    }
    printf("bound128=%d rep128_clen=%d mixed_len=%zu mixed_clen=%d\n",
           compress_bound(128), c_rep, strlen(MIXED_S), c_mix);
    return 0;
}
