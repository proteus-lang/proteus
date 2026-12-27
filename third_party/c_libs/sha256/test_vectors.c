/*
 * SPDX-License-Identifier: MIT
 * Test vectors for sha256_crc32.c (FIPS 180-4 / IEEE 802.3)
 */
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

uint32_t crc32(const uint8_t *data, size_t len);
int digest(const uint8_t *data, size_t len, uint8_t *out, size_t cap);
int digest_hex(const uint8_t *data, size_t len, uint8_t *out, size_t cap);

static int check_hex(const char *label, const uint8_t *data, size_t len, const char *expected) {
    uint8_t hex[65];
    int n = digest_hex(data, len, hex, 64);
    if (n != 64) {
        fprintf(stderr, "FAIL %s: digest_hex returned %d\n", label, n);
        return 1;
    }
    hex[64] = '\0';
    if (strcmp((const char *)hex, expected) != 0) {
        fprintf(stderr, "FAIL %s: expected=%s actual=%s\n", label, expected, (const char *)hex);
        return 1;
    }
    return 0;
}

int main(void) {
    static const char *V1 = "";
    static const char *V2 = "abc";
    static const char *V3 = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq";
    static const char *V4 = "123456789";
    uint8_t thousand[1000];
    uint8_t binvec[6];
    uint8_t small[16];
    uint8_t hex[65];
    uint32_t c;
    int fails = 0;
    size_t i;

    for (i = 0; i < 1000; i++) {
        thousand[i] = (uint8_t)'a';
    }
    binvec[0] = 0x00u;
    binvec[1] = 0xffu;
    binvec[2] = 0x01u;
    binvec[3] = 0x80u;
    binvec[4] = 0x00u;
    binvec[5] = 0x7fu;

    fails += check_hex("empty", (const uint8_t *)V1, 0,
                       "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
    fails += check_hex("abc", (const uint8_t *)V2, 3,
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
    fails += check_hex("multi-block", (const uint8_t *)V3, strlen(V3),
                       "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1");
    fails += check_hex("1000xa", thousand, 1000,
                       "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3");

    c = crc32((const uint8_t *)V4, 9);
    if (c != 0xcbf43926u) {
        fprintf(stderr, "FAIL crc32: expected=cbf43926 actual=%08x\n", c);
        fails++;
    }

    if (digest((const uint8_t *)V2, 3, small, 16) != -1) {
        fprintf(stderr, "FAIL cap-check digest\n");
        fails++;
    }
    if (digest_hex((const uint8_t *)V2, 3, small, 16) != -1) {
        fprintf(stderr, "FAIL cap-check digest_hex\n");
        fails++;
    }
    if (digest_hex(binvec, 6, hex, 64) != 64) {
        fprintf(stderr, "FAIL binvec\n");
        fails++;
    }
    hex[64] = '\0';

    if (fails != 0) {
        return 1;
    }
    printf("crc32=%u sha256_abc=ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad sha256_bin=%s\n",
           c, (const char *)hex);
    return 0;
}
