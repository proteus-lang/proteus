/* Proteus Built-in <alloca.h> (Phase G2: lowered to __builtin_alloca) */
#ifndef _PROTEUS_ALLOCA_H
#define _PROTEUS_ALLOCA_H

#include <stddef.h>

extern void *__builtin_alloca(size_t size);
#undef alloca
#define alloca(size) __builtin_alloca(size)

#endif /* _PROTEUS_ALLOCA_H */
