/*
 * SPDX-License-Identifier: MIT
 * Public C99 header for RFC 8259 Strict JSON Validator, Stats Inspector & Key Lookup
 * Used by Dual-Mode (proteus contrib json) native arm (Issue #1305).
 */
#ifndef PROTEUS_CONTRIB_JSON_SCAN_H
#define PROTEUS_CONTRIB_JSON_SCAN_H

#include <stddef.h>
#include <stdint.h>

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

#endif /* PROTEUS_CONTRIB_JSON_SCAN_H */
