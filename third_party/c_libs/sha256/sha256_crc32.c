/*
 * SPDX-License-Identifier: MIT
 * Pure C99 FIPS 180-4 SHA-256 & IEEE 802.3 CRC32 (freestanding)
 * Part of Proteus Route 1 C-derived .sld library factory pilot (Issue #1290).
 */
#include <stddef.h>
#include <stdint.h>

static uint32_t rotr32(uint32_t x, uint32_t n) {
    return (x >> n) | (x << (32u - n));
}

static uint32_t read_be32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) |
           ((uint32_t)p[1] << 16) |
           ((uint32_t)p[2] << 8)  |
           ((uint32_t)p[3]);
}

static void write_be32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)((v >> 24) & 0xffu);
    p[1] = (uint8_t)((v >> 16) & 0xffu);
    p[2] = (uint8_t)((v >> 8)  & 0xffu);
    p[3] = (uint8_t)(v & 0xffu);
}

static void write_be64(uint8_t *p, uint64_t v) {
    p[0] = (uint8_t)((v >> 56) & 0xffu);
    p[1] = (uint8_t)((v >> 48) & 0xffu);
    p[2] = (uint8_t)((v >> 40) & 0xffu);
    p[3] = (uint8_t)((v >> 32) & 0xffu);
    p[4] = (uint8_t)((v >> 24) & 0xffu);
    p[5] = (uint8_t)((v >> 16) & 0xffu);
    p[6] = (uint8_t)((v >> 8)  & 0xffu);
    p[7] = (uint8_t)(v & 0xffu);
}

static const uint32_t SHA256_K[64] = {
    0x428a2f98u, 0x71374491u, 0xb5c0fbcfu, 0xe9b5dba5u,
    0x3956c25bu, 0x59f111f1u, 0x923f82a4u, 0xab1c5ed5u,
    0xd807aa98u, 0x12835b01u, 0x243185beu, 0x550c7dc3u,
    0x72be5d74u, 0x80deb1feu, 0x9bdc06a7u, 0xc19bf174u,
    0xe49b69c1u, 0xefbe4786u, 0x0fc19dc6u, 0x240ca1ccu,
    0x2de92c6fu, 0x4a7484aau, 0x5cb0a9dcu, 0x76f988dau,
    0x983e5152u, 0xa831c66du, 0xb00327c8u, 0xbf597fc7u,
    0xc6e00bf3u, 0xd5a79147u, 0x06ca6351u, 0x14292967u,
    0x27b70a85u, 0x2e1b2138u, 0x4d2c6dfcu, 0x53380d13u,
    0x650a7354u, 0x766a0abbu, 0x81c2c92eu, 0x92722c85u,
    0xa2bfe8a1u, 0xa81a664bu, 0xc24b8b70u, 0xc76c51a3u,
    0xd192e819u, 0xd6990624u, 0xf40e3585u, 0x106aa070u,
    0x19a4c116u, 0x1e376c08u, 0x2748774cu, 0x34b0bcb5u,
    0x391c0cb3u, 0x4ed8aa4au, 0x5b9cca4fu, 0x682e6ff3u,
    0x748f82eeu, 0x78a5636fu, 0x84c87814u, 0x8cc70208u,
    0x90befffau, 0xa4506cebu, 0xbef9a3f7u, 0xc67178f2u
};

static void sha256_transform(uint32_t state[8], const uint8_t block[64]) {
    uint32_t w[64];
    uint32_t i;
    for (i = 0; i < 16; i++) {
        w[i] = read_be32(block + (size_t)(i * 4u));
    }
    for (i = 16; i < 64; i++) {
        uint32_t s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3);
        uint32_t s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10);
        w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }

    uint32_t a = state[0];
    uint32_t b = state[1];
    uint32_t c = state[2];
    uint32_t d = state[3];
    uint32_t e = state[4];
    uint32_t f = state[5];
    uint32_t g = state[6];
    uint32_t h = state[7];

    for (i = 0; i < 64; i++) {
        uint32_t s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25);
        uint32_t ch = (e & f) ^ ((~e) & g);
        uint32_t temp1 = h + s1 + ch + SHA256_K[i] + w[i];
        uint32_t s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22);
        uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
        uint32_t temp2 = s0 + maj;

        h = g;
        g = f;
        f = e;
        e = d + temp1;
        d = c;
        c = b;
        b = a;
        a = temp1 + temp2;
    }

    state[0] += a;
    state[1] += b;
    state[2] += c;
    state[3] += d;
    state[4] += e;
    state[5] += f;
    state[6] += g;
    state[7] += h;
}

uint32_t crc32(const uint8_t *data, size_t len) {
    uint32_t crc = 0xffffffffu;
    size_t i;
    if (data == NULL && len > 0) {
        return 0u;
    }
    for (i = 0; i < len; i++) {
        uint32_t b = (uint32_t)data[i];
        uint32_t j;
        crc ^= b;
        for (j = 0; j < 8; j++) {
            uint32_t mask = (uint32_t)(-(int32_t)(crc & 1u));
            crc = (crc >> 1) ^ (0xedb88320u & mask);
        }
    }
    return crc ^ 0xffffffffu;
}

int digest(const uint8_t *data, size_t len, uint8_t *out, size_t cap) {
    uint32_t state[8];
    uint8_t tail[128];
    size_t offset = 0;
    size_t rem;
    size_t pad_len;
    size_t i;
    uint64_t bit_len;

    if (out == NULL || cap < 32) {
        return -1;
    }
    if (data == NULL && len > 0) {
        return -1;
    }

    state[0] = 0x6a09e667u;
    state[1] = 0xbb67ae85u;
    state[2] = 0x3c6ef372u;
    state[3] = 0xa54ff53au;
    state[4] = 0x510e527fu;
    state[5] = 0x9b05688cu;
    state[6] = 0x1f83d9abu;
    state[7] = 0x5be0cd19u;

    while (len - offset >= 64) {
        sha256_transform(state, data + offset);
        offset += 64;
    }

    rem = len - offset;
    for (i = 0; i < 128; i++) {
        tail[i] = 0;
    }
    for (i = 0; i < rem; i++) {
        tail[i] = data[offset + i];
    }
    tail[rem] = 0x80u;
    pad_len = (rem < 56) ? 64 : 128;
    bit_len = (uint64_t)len * 8u;
    write_be64(tail + pad_len - 8, bit_len);

    sha256_transform(state, tail);
    if (pad_len == 128) {
        sha256_transform(state, tail + 64);
    }

    for (i = 0; i < 8; i++) {
        write_be32(out + (i * 4u), state[i]);
    }
    return 32;
}

int digest_hex(const uint8_t *data, size_t len, uint8_t *out, size_t cap) {
    static const uint8_t HEX[16] = "0123456789abcdef";
    uint8_t raw[32];
    size_t i;
    if (out == NULL || cap < 64) {
        return -1;
    }
    if (digest(data, len, raw, 32) != 32) {
        return -1;
    }
    for (i = 0; i < 32; i++) {
        out[i * 2u] = HEX[(raw[i] >> 4) & 0x0fu];
        out[i * 2u + 1u] = HEX[raw[i] & 0x0fu];
    }
    return 64;
}
