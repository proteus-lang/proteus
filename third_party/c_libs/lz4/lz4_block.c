/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Pure C99 LZ4 Block Format Compressor & Decompressor (freestanding)
 * Part of Proteus Route 1 C-derived .sld library factory pilot (Issue #1290).
 */
#include <stddef.h>
#include <stdint.h>

#define LZ4_HASH_SIZE 1024u
#define LZ4_MIN_MATCH 4u
#define LZ4_MAX_DIST  65535u
#define LZ4_MAX_INPUT 0x7e000000

static uint32_t load_u32_le(const uint8_t *p) {
    return ((uint32_t)p[0]) |
           ((uint32_t)p[1] << 8) |
           ((uint32_t)p[2] << 16) |
           ((uint32_t)p[3] << 24);
}

static uint32_t lz4_hash4(uint32_t v) {
    return (v * 2654435761u) >> 22; /* 10-bit hash -> [0, 1023] */
}

static int emit_len_ext(uint8_t *dst, size_t cap, size_t *out_pos, size_t extra) {
    while (extra >= 255u) {
        if (*out_pos >= cap) {
            return -1;
        }
        dst[(*out_pos)++] = 255u;
        extra -= 255u;
    }
    if (*out_pos >= cap) {
        return -1;
    }
    dst[(*out_pos)++] = (uint8_t)extra;
    return 0;
}

static int emit_literals(const uint8_t *src, size_t lit_start, size_t lit_len,
                         uint8_t *dst, size_t cap, size_t *out_pos) {
    size_t tok_pos;
    size_t i;
    if (*out_pos >= cap) {
        return -1;
    }
    tok_pos = (*out_pos)++;
    if (lit_len >= 15u) {
        dst[tok_pos] = 0xf0u;
        if (emit_len_ext(dst, cap, out_pos, lit_len - 15u) != 0) {
            return -1;
        }
    } else {
        dst[tok_pos] = (uint8_t)(lit_len << 4);
    }
    if (lit_len > cap - *out_pos) {
        return -1;
    }
    for (i = 0; i < lit_len; i++) {
        dst[*out_pos + i] = src[lit_start + i];
    }
    *out_pos += lit_len;
    return 0;
}

int compress_bound(int len) {
    if (len < 0 || len > LZ4_MAX_INPUT) {
        return -1;
    }
    return len + (len / 255) + 16;
}

int compress_block(const uint8_t *src, size_t len, uint8_t *dst, size_t cap) {
    uint32_t ht[LZ4_HASH_SIZE];
    size_t i;
    size_t pos = 0;
    size_t anchor = 0;
    size_t out_pos = 0;

    if (len == 0) {
        return 0;
    }
    if (src == NULL || dst == NULL) {
        return -1;
    }
    if (len > (size_t)LZ4_MAX_INPUT) {
        return -1;
    }

    for (i = 0; i < LZ4_HASH_SIZE; i++) {
        ht[i] = 0u;
    }

    if (len >= 12u) {
        size_t match_limit = len - 5u;
        while (pos <= len - LZ4_MIN_MATCH) {
            if (pos > match_limit) {
                break;
            }
            uint32_t seq = load_u32_le(src + pos);
            uint32_t h = lz4_hash4(seq) & (LZ4_HASH_SIZE - 1u);
            uint32_t prev = ht[h];
            ht[h] = (uint32_t)(pos + 1u);

            if (prev != 0u) {
                size_t cand = (size_t)(prev - 1u);
                size_t dist = pos - cand;
                if (dist > 0u && dist <= LZ4_MAX_DIST && load_u32_le(src + cand) == seq) {
                    size_t match_len = LZ4_MIN_MATCH;
                    size_t lit_len = pos - anchor;
                    size_t tok_pos;
                    size_t ml_code;

                    while (pos + match_len < match_limit &&
                           src[cand + match_len] == src[pos + match_len]) {
                        match_len++;
                    }

                    if (out_pos >= cap) {
                        return -1;
                    }
                    tok_pos = out_pos++;
                    ml_code = match_len - LZ4_MIN_MATCH;
                    dst[tok_pos] = (uint8_t)(((lit_len >= 15u ? 15u : lit_len) << 4) |
                                             (ml_code >= 15u ? 15u : ml_code));
                    if (lit_len >= 15u) {
                        if (emit_len_ext(dst, cap, &out_pos, lit_len - 15u) != 0) {
                            return -1;
                        }
                    }
                    if (lit_len > cap - out_pos) {
                        return -1;
                    }
                    for (i = 0; i < lit_len; i++) {
                        dst[out_pos + i] = src[anchor + i];
                    }
                    out_pos += lit_len;

                    if (cap - out_pos < 2u) {
                        return -1;
                    }
                    dst[out_pos++] = (uint8_t)(dist & 0xffu);
                    dst[out_pos++] = (uint8_t)((dist >> 8) & 0xffu);

                    if (ml_code >= 15u) {
                        if (emit_len_ext(dst, cap, &out_pos, ml_code - 15u) != 0) {
                            return -1;
                        }
                    }

                    pos += match_len;
                    anchor = pos;
                    continue;
                }
            }
            pos++;
        }
    }

    if (emit_literals(src, anchor, len - anchor, dst, cap, &out_pos) != 0) {
        return -1;
    }
    if (out_pos > (size_t)LZ4_MAX_INPUT) {
        return -1;
    }
    return (int)out_pos;
}

int decompress_block(const uint8_t *src, size_t len, uint8_t *dst, size_t cap) {
    size_t in_pos = 0;
    size_t out_pos = 0;

    if (len == 0) {
        return 0;
    }
    if (src == NULL || dst == NULL) {
        return -1;
    }

    while (in_pos < len) {
        uint8_t token = src[in_pos++];
        size_t lit_len = (size_t)(token >> 4);
        size_t match_len;
        size_t offset;
        size_t i;

        if (lit_len == 15u) {
            uint8_t s;
            do {
                if (in_pos >= len) {
                    return -1;
                }
                s = src[in_pos++];
                if (lit_len > len - in_pos && s == 255u) {
                    return -1;
                }
                lit_len += (size_t)s;
            } while (s == 255u);
        }

        if (lit_len > len - in_pos || lit_len > cap - out_pos) {
            return -1;
        }
        for (i = 0; i < lit_len; i++) {
            dst[out_pos + i] = src[in_pos + i];
        }
        in_pos += lit_len;
        out_pos += lit_len;

        if (in_pos >= len) {
            break;
        }

        if (len - in_pos < 2u) {
            return -1;
        }
        offset = (size_t)src[in_pos] | ((size_t)src[in_pos + 1u] << 8);
        in_pos += 2u;
        if (offset == 0u || offset > out_pos) {
            return -1;
        }

        match_len = (size_t)(token & 0x0fu) + LZ4_MIN_MATCH;
        if ((token & 0x0fu) == 15u) {
            uint8_t s;
            do {
                if (in_pos >= len) {
                    return -1;
                }
                s = src[in_pos++];
                if (match_len > cap - out_pos) {
                    return -1;
                }
                match_len += (size_t)s;
            } while (s == 255u);
        }

        if (match_len > cap - out_pos) {
            return -1;
        }
        /* Byte-by-byte copy supports overlapping RLE matches per LZ4 spec */
        for (i = 0; i < match_len; i++) {
            dst[out_pos + i] = dst[out_pos - offset + i];
        }
        out_pos += match_len;
    }

    if (out_pos > (size_t)LZ4_MAX_INPUT) {
        return -1;
    }
    return (int)out_pos;
}
