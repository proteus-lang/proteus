/* Proteus Built-in <stdatomic.h> (Minimal C11 Atomics for Phase G1) */
#ifndef _PROTEUS_STDATOMIC_H
#define _PROTEUS_STDATOMIC_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

typedef enum memory_order {
  memory_order_relaxed = 0,
  memory_order_consume = 1,
  memory_order_acquire = 2,
  memory_order_release = 3,
  memory_order_acq_rel = 4,
  memory_order_seq_cst = 5
} memory_order;

typedef bool               atomic_bool;
typedef char               atomic_char;
typedef signed char        atomic_schar;
typedef unsigned char      atomic_uchar;
typedef short              atomic_short;
typedef unsigned short     atomic_ushort;
typedef int                atomic_int;
typedef unsigned int       atomic_uint;
typedef long               atomic_long;
typedef unsigned long      atomic_ulong;
typedef long long          atomic_llong;
typedef unsigned long long atomic_ullong;
typedef size_t             atomic_size_t;
typedef ptrdiff_t          atomic_ptrdiff_t;
typedef intptr_t           atomic_intptr_t;
typedef uintptr_t          atomic_uintptr_t;
typedef intmax_t           atomic_intmax_t;
typedef uintmax_t          atomic_uintmax_t;

typedef struct atomic_flag {
  unsigned char __val;
} atomic_flag;

#define ATOMIC_VAR_INIT(value) (value)
#define ATOMIC_FLAG_INIT { 0 }

#define atomic_init(obj, value) (*(obj) = (value))
#define atomic_thread_fence(order) ((void)(order))
#define atomic_signal_fence(order) ((void)(order))

#define atomic_load(obj) (*(obj))
#define atomic_load_explicit(obj, order) ((void)(order), *(obj))
#define atomic_store(obj, val) (*(obj) = (val))
#define atomic_store_explicit(obj, val, order) ((void)(order), (*(obj) = (val)))

extern int __proteus_atomic_exchange_i32(int *obj, int val, int order);
extern int __proteus_atomic_compare_exchange_i32(int *obj, int *expected, int desired, int succ, int fail);
extern int __proteus_atomic_fetch_add_i32(int *obj, int arg, int order);
extern int __proteus_atomic_fetch_sub_i32(int *obj, int arg, int order);
extern int __proteus_atomic_fetch_or_i32(int *obj, int arg, int order);
extern int __proteus_atomic_fetch_and_i32(int *obj, int arg, int order);
extern int __proteus_atomic_fetch_xor_i32(int *obj, int arg, int order);

#define atomic_exchange_explicit(obj, val, order) \
  __proteus_atomic_exchange_i32((int *)(obj), (int)(val), (int)(order))
#define atomic_exchange(obj, val) \
  atomic_exchange_explicit((obj), (val), memory_order_seq_cst)

#define atomic_compare_exchange_strong_explicit(obj, expected, desired, succ, fail) \
  __proteus_atomic_compare_exchange_i32((int *)(obj), (int *)(expected), (int)(desired), (int)(succ), (int)(fail))
#define atomic_compare_exchange_strong(obj, expected, desired) \
  atomic_compare_exchange_strong_explicit((obj), (expected), (desired), memory_order_seq_cst, memory_order_seq_cst)
#define atomic_compare_exchange_weak_explicit(obj, expected, desired, succ, fail) \
  atomic_compare_exchange_strong_explicit((obj), (expected), (desired), (succ), (fail))
#define atomic_compare_exchange_weak(obj, expected, desired) \
  atomic_compare_exchange_strong((obj), (expected), (desired))

#define atomic_fetch_add_explicit(obj, arg, order) \
  __proteus_atomic_fetch_add_i32((int *)(obj), (int)(arg), (int)(order))
#define atomic_fetch_add(obj, arg) \
  atomic_fetch_add_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_fetch_sub_explicit(obj, arg, order) \
  __proteus_atomic_fetch_sub_i32((int *)(obj), (int)(arg), (int)(order))
#define atomic_fetch_sub(obj, arg) \
  atomic_fetch_sub_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_fetch_or_explicit(obj, arg, order) \
  __proteus_atomic_fetch_or_i32((int *)(obj), (int)(arg), (int)(order))
#define atomic_fetch_or(obj, arg) \
  atomic_fetch_or_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_fetch_and_explicit(obj, arg, order) \
  __proteus_atomic_fetch_and_i32((int *)(obj), (int)(arg), (int)(order))
#define atomic_fetch_and(obj, arg) \
  atomic_fetch_and_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_fetch_xor_explicit(obj, arg, order) \
  __proteus_atomic_fetch_xor_i32((int *)(obj), (int)(arg), (int)(order))
#define atomic_fetch_xor(obj, arg) \
  atomic_fetch_xor_explicit((obj), (arg), memory_order_seq_cst)

bool atomic_flag_test_and_set(volatile atomic_flag *obj);
bool atomic_flag_test_and_set_explicit(volatile atomic_flag *obj, memory_order order);
void atomic_flag_clear(volatile atomic_flag *obj);
void atomic_flag_clear_explicit(volatile atomic_flag *obj, memory_order order);

#endif /* _PROTEUS_STDATOMIC_H */
