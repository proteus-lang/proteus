/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Public C99 header for LZ4 Block Format Compressor & Decompressor
 * Used by Dual-Mode (proteus contrib lz4) native arm (Issue #1305).
 */
#ifndef PROTEUS_CONTRIB_LZ4_BLOCK_H
#define PROTEUS_CONTRIB_LZ4_BLOCK_H

#include <stddef.h>
#include <stdint.h>

int compress_bound(int len);
int compress_block(const uint8_t *src, size_t len, uint8_t *dst, size_t cap);
int decompress_block(const uint8_t *src, size_t len, uint8_t *dst, size_t cap);

#endif /* PROTEUS_CONTRIB_LZ4_BLOCK_H */
