/*
 * SPDX-License-Identifier: MIT
 * Pure C99 RFC 8259 Strict JSON Validator, Stats Inspector & Key Lookup
 * Part of Proteus Route 1 C-derived .sld library factory pilot (Issue #1290).
 */
#include <stddef.h>
#include <stdint.h>

#define JSON_MAX_DEPTH 64

struct JsonStats {
    int32_t valid;
    int32_t max_depth;
    int32_t object_keys;
    int32_t array_items;
    int32_t string_count;
    int32_t number_count;
};

struct JsonParser {
    const uint8_t *src;
    size_t len;
    size_t pos;
    int32_t depth;
    int32_t err; /* 0=ok, 1=syntax, 2=depth exceeded (CWE-674) */
    struct JsonStats stats;
};

static int is_ws(uint8_t c) {
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
}

static int is_digit(uint8_t c) {
    return c >= '0' && c <= '9';
}

static int is_hex(uint8_t c) {
    return (c >= '0' && c <= '9') ||
           (c >= 'a' && c <= 'f') ||
           (c >= 'A' && c <= 'F');
}

static void skip_ws(struct JsonParser *p) {
    while (p->pos < p->len && is_ws(p->src[p->pos])) {
        p->pos++;
    }
}

static int parse_literal(struct JsonParser *p, const char *lit, size_t lit_len) {
    size_t i;
    if (p->len - p->pos < lit_len) {
        p->err = 1;
        return 0;
    }
    for (i = 0; i < lit_len; i++) {
        if (p->src[p->pos + i] != (uint8_t)lit[i]) {
            p->err = 1;
            return 0;
        }
    }
    p->pos += lit_len;
    return 1;
}

static int parse_string(struct JsonParser *p, size_t *out_start, size_t *out_end) {
    size_t start;
    if (p->pos >= p->len || p->src[p->pos] != '"') {
        p->err = 1;
        return 0;
    }
    p->pos++;
    start = p->pos;
    while (p->pos < p->len) {
        uint8_t c = p->src[p->pos++];
        if (c == '"') {
            if (out_start != NULL) {
                *out_start = start;
            }
            if (out_end != NULL) {
                *out_end = p->pos - 1u;
            }
            p->stats.string_count++;
            return 1;
        }
        if (c < 0x20u) {
            p->err = 1;
            return 0;
        }
        if (c == '\\') {
            uint8_t e;
            if (p->pos >= p->len) {
                p->err = 1;
                return 0;
            }
            e = p->src[p->pos++];
            if (e == '"' || e == '\\' || e == '/' || e == 'b' ||
                e == 'f' || e == 'n' || e == 'r' || e == 't') {
                continue;
            }
            if (e == 'u') {
                size_t k;
                if (p->len - p->pos < 4u) {
                    p->err = 1;
                    return 0;
                }
                for (k = 0; k < 4u; k++) {
                    if (!is_hex(p->src[p->pos + k])) {
                        p->err = 1;
                        return 0;
                    }
                }
                p->pos += 4u;
                continue;
            }
            p->err = 1;
            return 0;
        }
    }
    p->err = 1;
    return 0;
}

static int parse_number(struct JsonParser *p) {
    if (p->pos < p->len && p->src[p->pos] == '-') {
        p->pos++;
    }
    if (p->pos >= p->len) {
        p->err = 1;
        return 0;
    }
    if (p->src[p->pos] == '0') {
        p->pos++;
    } else if (p->src[p->pos] >= '1' && p->src[p->pos] <= '9') {
        p->pos++;
        while (p->pos < p->len && is_digit(p->src[p->pos])) {
            p->pos++;
        }
    } else {
        p->err = 1;
        return 0;
    }
    if (p->pos < p->len && p->src[p->pos] == '.') {
        p->pos++;
        if (p->pos >= p->len || !is_digit(p->src[p->pos])) {
            p->err = 1;
            return 0;
        }
        while (p->pos < p->len && is_digit(p->src[p->pos])) {
            p->pos++;
        }
    }
    if (p->pos < p->len && (p->src[p->pos] == 'e' || p->src[p->pos] == 'E')) {
        p->pos++;
        if (p->pos < p->len && (p->src[p->pos] == '+' || p->src[p->pos] == '-')) {
            p->pos++;
        }
        if (p->pos >= p->len || !is_digit(p->src[p->pos])) {
            p->err = 1;
            return 0;
        }
        while (p->pos < p->len && is_digit(p->src[p->pos])) {
            p->pos++;
        }
    }
    p->stats.number_count++;
    return 1;
}

static int parse_value(struct JsonParser *p);

static int parse_array(struct JsonParser *p) {
    p->pos++; /* '[' */
    p->depth++;
    if (p->depth > JSON_MAX_DEPTH) {
        p->err = 2;
        return 0;
    }
    if (p->depth > p->stats.max_depth) {
        p->stats.max_depth = p->depth;
    }
    skip_ws(p);
    if (p->pos < p->len && p->src[p->pos] == ']') {
        p->pos++;
        p->depth--;
        return 1;
    }
    for (;;) {
        if (!parse_value(p)) {
            return 0;
        }
        p->stats.array_items++;
        skip_ws(p);
        if (p->pos >= p->len) {
            p->err = 1;
            return 0;
        }
        if (p->src[p->pos] == ']') {
            p->pos++;
            p->depth--;
            return 1;
        }
        if (p->src[p->pos] != ',') {
            p->err = 1;
            return 0;
        }
        p->pos++;
        skip_ws(p);
    }
}

static int parse_object(struct JsonParser *p) {
    p->pos++; /* '{' */
    p->depth++;
    if (p->depth > JSON_MAX_DEPTH) {
        p->err = 2;
        return 0;
    }
    if (p->depth > p->stats.max_depth) {
        p->stats.max_depth = p->depth;
    }
    skip_ws(p);
    if (p->pos < p->len && p->src[p->pos] == '}') {
        p->pos++;
        p->depth--;
        return 1;
    }
    for (;;) {
        skip_ws(p);
        if (!parse_string(p, NULL, NULL)) {
            return 0;
        }
        p->stats.object_keys++;
        skip_ws(p);
        if (p->pos >= p->len || p->src[p->pos] != ':') {
            p->err = 1;
            return 0;
        }
        p->pos++;
        if (!parse_value(p)) {
            return 0;
        }
        skip_ws(p);
        if (p->pos >= p->len) {
            p->err = 1;
            return 0;
        }
        if (p->src[p->pos] == '}') {
            p->pos++;
            p->depth--;
            return 1;
        }
        if (p->src[p->pos] != ',') {
            p->err = 1;
            return 0;
        }
        p->pos++;
    }
}

static int parse_value(struct JsonParser *p) {
    uint8_t c;
    skip_ws(p);
    if (p->pos >= p->len) {
        p->err = 1;
        return 0;
    }
    c = p->src[p->pos];
    if (c == '{') {
        return parse_object(p);
    }
    if (c == '[') {
        return parse_array(p);
    }
    if (c == '"') {
        return parse_string(p, NULL, NULL);
    }
    if (c == 't') {
        return parse_literal(p, "true", 4);
    }
    if (c == 'f') {
        return parse_literal(p, "false", 5);
    }
    if (c == 'n') {
        return parse_literal(p, "null", 4);
    }
    if (c == '-' || is_digit(c)) {
        return parse_number(p);
    }
    p->err = 1;
    return 0;
}

static void init_parser(struct JsonParser *p, const uint8_t *src, size_t len) {
    p->src = src;
    p->len = len;
    p->pos = 0;
    p->depth = 0;
    p->err = 0;
    p->stats.valid = 0;
    p->stats.max_depth = 0;
    p->stats.object_keys = 0;
    p->stats.array_items = 0;
    p->stats.string_count = 0;
    p->stats.number_count = 0;
}

static int key_matches(const uint8_t *src, size_t start, size_t end, const char *key) {
    size_t i = start;
    size_t j = 0;
    while (i < end && key[j] != '\0') {
        if (src[i] != (uint8_t)key[j]) {
            return 0;
        }
        i++;
        j++;
    }
    return (i == end && key[j] == '\0') ? 1 : 0;
}

static int parse_i64_slice(const uint8_t *src, size_t start, size_t end, int64_t *out) {
    size_t i = start;
    int neg = 0;
    uint64_t acc = 0;
    uint64_t limit;

    if (i >= end) {
        return 0;
    }
    if (src[i] == '-') {
        neg = 1;
        i++;
        if (i >= end) {
            return 0;
        }
    }
    limit = neg ? ((uint64_t)9223372036854775807u + 1u) : (uint64_t)9223372036854775807u;
    for (; i < end; i++) {
        uint8_t c = src[i];
        uint64_t d;
        if (!is_digit(c)) {
            return 0;
        }
        d = (uint64_t)(c - '0');
        if (acc > (limit - d) / 10u) {
            return 0;
        }
        acc = acc * 10u + d;
    }
    if (neg) {
        if (acc == ((uint64_t)9223372036854775807u + 1u)) {
            *out = (-9223372036854775807LL - 1LL);
        } else {
            *out = -(int64_t)acc;
        }
    } else {
        *out = (int64_t)acc;
    }
    return 1;
}

static int unescape_slice(const uint8_t *src, size_t start, size_t end,
                          uint8_t *out, size_t cap) {
    size_t i = start;
    size_t o = 0;
    while (i < end) {
        uint8_t c = src[i++];
        if (c == '\\') {
            uint8_t e;
            if (i >= end) {
                return -3;
            }
            e = src[i++];
            switch (e) {
                case '"':  c = '"'; break;
                case '\\': c = '\\'; break;
                case '/':  c = '/'; break;
                case 'b':  c = '\b'; break;
                case 'f':  c = '\f'; break;
                case 'n':  c = '\n'; break;
                case 'r':  c = '\r'; break;
                case 't':  c = '\t'; break;
                default:   return -3;
            }
        }
        if (o >= cap) {
            return -2;
        }
        out[o++] = c;
    }
    return (int)o;
}

int validate(const uint8_t *src, size_t len) {
    struct JsonParser p;
    if (src == NULL) {
        return 0;
    }
    init_parser(&p, src, len);
    if (!parse_value(&p)) {
        return (p.err == 2) ? -2 : 0;
    }
    skip_ws(&p);
    if (p.pos != p.len) {
        return 0;
    }
    return 1;
}

int inspect(const uint8_t *src, size_t len, struct JsonStats *out) {
    struct JsonParser p;
    if (src == NULL || out == NULL) {
        return -1;
    }
    init_parser(&p, src, len);
    if (parse_value(&p)) {
        skip_ws(&p);
        if (p.pos == p.len) {
            p.stats.valid = 1;
            *out = p.stats;
            return 1;
        }
        p.err = 1;
    }
    p.stats.valid = 0;
    *out = p.stats;
    return (p.err == 2) ? -2 : 0;
}

int64_t find_int(const uint8_t *src, size_t len, const char *key, int64_t fallback) {
    struct JsonParser p;
    if (src == NULL || key == NULL) {
        return fallback;
    }
    if (validate(src, len) != 1) {
        return fallback;
    }
    init_parser(&p, src, len);
    skip_ws(&p);
    if (p.pos >= p.len || p.src[p.pos] != '{') {
        return fallback;
    }
    p.pos++;
    skip_ws(&p);
    if (p.pos < p.len && p.src[p.pos] == '}') {
        return fallback;
    }
    for (;;) {
        size_t ks = 0, ke = 0;
        size_t vs, ve;
        int matched;
        skip_ws(&p);
        if (!parse_string(&p, &ks, &ke)) {
            return fallback;
        }
        matched = key_matches(src, ks, ke, key);
        skip_ws(&p);
        if (p.pos >= p.len || p.src[p.pos] != ':') {
            return fallback;
        }
        p.pos++;
        skip_ws(&p);
        vs = p.pos;
        if (!parse_value(&p)) {
            return fallback;
        }
        ve = p.pos;
        if (matched) {
            int64_t v = fallback;
            if (parse_i64_slice(src, vs, ve, &v)) {
                return v;
            }
            return fallback;
        }
        skip_ws(&p);
        if (p.pos >= p.len || p.src[p.pos] == '}') {
            return fallback;
        }
        if (p.src[p.pos] != ',') {
            return fallback;
        }
        p.pos++;
    }
}

int find_string(const uint8_t *src, size_t len, const char *key, uint8_t *out, size_t cap) {
    struct JsonParser p;
    if (src == NULL || key == NULL || out == NULL) {
        return -3;
    }
    if (validate(src, len) != 1) {
        return -3;
    }
    init_parser(&p, src, len);
    skip_ws(&p);
    if (p.pos >= p.len || p.src[p.pos] != '{') {
        return -1;
    }
    p.pos++;
    skip_ws(&p);
    if (p.pos < p.len && p.src[p.pos] == '}') {
        return -1;
    }
    for (;;) {
        size_t ks = 0, ke = 0;
        int matched;
        skip_ws(&p);
        if (!parse_string(&p, &ks, &ke)) {
            return -3;
        }
        matched = key_matches(src, ks, ke, key);
        skip_ws(&p);
        if (p.pos >= p.len || p.src[p.pos] != ':') {
            return -3;
        }
        p.pos++;
        skip_ws(&p);
        if (matched) {
            size_t vs = 0, ve = 0;
            if (p.pos >= p.len || p.src[p.pos] != '"') {
                return -1;
            }
            if (!parse_string(&p, &vs, &ve)) {
                return -3;
            }
            return unescape_slice(src, vs, ve, out, cap);
        }
        if (!parse_value(&p)) {
            return -3;
        }
        skip_ws(&p);
        if (p.pos >= p.len || p.src[p.pos] == '}') {
            return -1;
        }
        if (p.src[p.pos] != ',') {
            return -3;
        }
        p.pos++;
    }
}
