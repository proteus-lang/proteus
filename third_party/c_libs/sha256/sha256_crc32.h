/*
 * SPDX-License-Identifier: MIT
 * Public C99 header for FIPS 180-4 SHA-256 & IEEE 802.3 CRC32
 * Used by Dual-Mode (proteus contrib sha256) native arm (Issue #1292).
 */
#ifndef PROTEUS_CONTRIB_SHA256_CRC32_H
#define PROTEUS_CONTRIB_SHA256_CRC32_H

#include <stddef.h>
#include <stdint.h>

uint32_t crc32(const uint8_t *data, size_t len);
int digest(const uint8_t *data, size_t len, uint8_t *out, size_t cap);
int digest_hex(const uint8_t *data, size_t len, uint8_t *out, size_t cap);

#endif /* PROTEUS_CONTRIB_SHA256_CRC32_H */
