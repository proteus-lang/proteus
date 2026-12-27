/*
 * SPDX-License-Identifier: MIT
 * Test vectors for json_scan.c (RFC 8259 + CWE-674 depth limit)
 */
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

struct JsonStats {
    int32_t valid;
    int32_t max_depth;
    int32_t object_keys;
    int32_t array_items;
    int32_t string_count;
    int32_t number_count;
};

int validate(const uint8_t *src, size_t len);
int inspect(const uint8_t *src, size_t len, struct JsonStats *out);
int64_t find_int(const uint8_t *src, size_t len, const char *key, int64_t fallback);
int find_string(const uint8_t *src, size_t len, const char *key, uint8_t *out, size_t cap);

int main(void) {
    static const char *DOC =
        "{\"name\":\"proteus\",\"ver\":1290,\"neg\":-42,\"tags\":[\"r7rs\",\"c99\"],\"meta\":{\"pi\":3.14e0,\"ok\":true}}";
    struct JsonStats st;
    uint8_t sbuf[64];
    uint8_t deep[132];
    int64_t ver;
    int64_t neg;
    int64_t miss;
    int slen;
    int fails = 0;
    size_t i;

    if (inspect((const uint8_t *)DOC, strlen(DOC), &st) != 1 || st.valid != 1) {
        fprintf(stderr, "FAIL inspect valid doc\n");
        fails++;
    }
    if (st.max_depth != 2 || st.object_keys != 7 || st.array_items != 2 ||
        st.string_count != 10 || st.number_count != 3) {
        fprintf(stderr, "FAIL stats mismatch: d=%d k=%d a=%d s=%d n=%d\n",
                st.max_depth, st.object_keys, st.array_items,
                st.string_count, st.number_count);
        fails++;
    }

    ver = find_int((const uint8_t *)DOC, strlen(DOC), "ver", -1);
    neg = find_int((const uint8_t *)DOC, strlen(DOC), "neg", 0);
    miss = find_int((const uint8_t *)DOC, strlen(DOC), "missing", 99);
    if (ver != 1290 || neg != -42 || miss != 99) {
        fprintf(stderr, "FAIL find_int: ver=%lld neg=%lld miss=%lld\n",
                (long long)ver, (long long)neg, (long long)miss);
        fails++;
    }

    slen = find_string((const uint8_t *)DOC, strlen(DOC), "name", sbuf, sizeof(sbuf) - 1);
    if (slen != 7 || memcmp(sbuf, "proteus", 7) != 0) {
        fprintf(stderr, "FAIL find_string: slen=%d\n", slen);
        fails++;
    }
    sbuf[7] = '\0';

    if (find_string((const uint8_t *)DOC, strlen(DOC), "name", sbuf, 3) != -2) {
        fprintf(stderr, "FAIL find_string tiny cap\n");
        fails++;
    }
    if (validate((const uint8_t *)"[1,]", 4) != 0 ||
        validate((const uint8_t *)"01", 2) != 0 ||
        validate((const uint8_t *)"\"a\x01b\"", 5) != 0 ||
        validate((const uint8_t *)"{\"a\":1,}", 8) != 0) {
        fprintf(stderr, "FAIL invalid json accepted\n");
        fails++;
    }

    /* CWE-674: depth 65 must return -2 */
    for (i = 0; i < 65; i++) {
        deep[i] = '[';
        deep[65 + i] = ']';
    }
    if (validate(deep, 130) != -2) {
        fprintf(stderr, "FAIL depth 65 must return -2\n");
        fails++;
    }

    if (fails != 0) {
        return 1;
    }
    printf("valid=%d depth=%d keys=%d arr=%d str=%d num=%d ver=%lld neg=%lld name=%s deep=%d\n",
           st.valid, st.max_depth, st.object_keys, st.array_items,
           st.string_count, st.number_count,
           (long long)ver, (long long)neg, (const char *)sbuf,
           validate(deep, 130));
    return 0;
}
