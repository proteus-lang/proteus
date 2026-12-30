/* Auto-generated C99 ABI header by Proteus (--target=c-lib/shared, Issue #1138) */
#ifndef PROTEUS_MOD_DISCOUNT_H
#define PROTEUS_MOD_DISCOUNT_H

#include <stddef.h>
#include <stdint.h>

#ifndef PROTEUS_API
#  if defined(_WIN32) || defined(__CYGWIN__)
#    ifdef PROTEUS_BUILD_DLL
#      define PROTEUS_API __declspec(dllexport)
#    else
#      define PROTEUS_API __declspec(dllimport)
#    endif
#  elif defined(__GNUC__) || defined(__clang__)
#    define PROTEUS_API __attribute__((visibility("default")))
#  else
#    define PROTEUS_API
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

enum {
    PROTEUS_OK = 0,
    PROTEUS_ERR_INVALID_ARG = -1,
    PROTEUS_ERR_BOUNDS = -2,
    PROTEUS_ERR_FUEL_EXHAUSTED = -3,
    PROTEUS_ERR_ARENA_OOM = -4,
    PROTEUS_ERR_BUFFER_TOO_SMALL = -5
};

typedef struct proteus_ctx proteus_ctx_t;

PROTEUS_API size_t discount_ctx_sizeof(void);
PROTEUS_API proteus_ctx_t *discount_ctx_create(size_t arena_bytes, uint64_t fuel_limit);
PROTEUS_API proteus_ctx_t *discount_ctx_init_static(void *buf, size_t cap, uint64_t fuel_limit);
PROTEUS_API void discount_ctx_reset(proteus_ctx_t *ctx);
PROTEUS_API void discount_ctx_destroy(proteus_ctx_t *ctx);
PROTEUS_API int32_t discount_ctx_last_error(const proteus_ctx_t *ctx);
PROTEUS_API void *discount_wasm_alloc(size_t n);
PROTEUS_API void discount_wasm_reset(void);

PROTEUS_API int64_t discount_eval_discount(proteus_ctx_t *ctx, int64_t tier, int64_t amount);
PROTEUS_API int64_t discount_checksum_bytes(proteus_ctx_t *ctx, const uint8_t *payload_ptr, size_t payload_len);
PROTEUS_API int32_t discount_echo_bytes(proteus_ctx_t *ctx, const uint8_t *payload_ptr, size_t payload_len, uint8_t *out_ptr, size_t out_cap, size_t *out_len);

#ifdef __cplusplus
}
#endif

#endif /* PROTEUS_MOD_DISCOUNT_H */

