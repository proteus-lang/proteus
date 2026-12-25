/* Proteus Built-in <stdatomic.h> (Phase G2: C11 Atomics lowered to __atomic_*) */
#ifndef _PROTEUS_STDATOMIC_H
#define _PROTEUS_STDATOMIC_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

typedef enum memory_order {
  memory_order_relaxed = __ATOMIC_RELAXED,
  memory_order_consume = __ATOMIC_CONSUME,
  memory_order_acquire = __ATOMIC_ACQUIRE,
  memory_order_release = __ATOMIC_RELEASE,
  memory_order_acq_rel = __ATOMIC_ACQ_REL,
  memory_order_seq_cst = __ATOMIC_SEQ_CST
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
#define atomic_thread_fence(order) __atomic_thread_fence(order)
#define atomic_signal_fence(order) __atomic_signal_fence(order)

#define atomic_load_explicit(obj, order) __atomic_load_n((obj), (order))
#define atomic_load(obj) atomic_load_explicit((obj), memory_order_seq_cst)
#define atomic_store_explicit(obj, val, order) __atomic_store_n((obj), (val), (order))
#define atomic_store(obj, val) atomic_store_explicit((obj), (val), memory_order_seq_cst)

#define atomic_exchange_explicit(obj, val, order) __atomic_exchange_n((obj), (val), (order))
#define atomic_exchange(obj, val) atomic_exchange_explicit((obj), (val), memory_order_seq_cst)

#define atomic_compare_exchange_strong_explicit(obj, expected, desired, succ, fail) \
  __atomic_compare_exchange_n((obj), (expected), (desired), 0, (succ), (fail))
#define atomic_compare_exchange_strong(obj, expected, desired) \
  atomic_compare_exchange_strong_explicit((obj), (expected), (desired), memory_order_seq_cst, memory_order_seq_cst)
#define atomic_compare_exchange_weak_explicit(obj, expected, desired, succ, fail) \
  __atomic_compare_exchange_n((obj), (expected), (desired), 1, (succ), (fail))
#define atomic_compare_exchange_weak(obj, expected, desired) \
  atomic_compare_exchange_weak_explicit((obj), (expected), (desired), memory_order_seq_cst, memory_order_seq_cst)

#define atomic_fetch_add_explicit(obj, arg, order) __atomic_fetch_add((obj), (arg), (order))
#define atomic_fetch_add(obj, arg) atomic_fetch_add_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_fetch_sub_explicit(obj, arg, order) __atomic_fetch_sub((obj), (arg), (order))
#define atomic_fetch_sub(obj, arg) atomic_fetch_sub_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_fetch_or_explicit(obj, arg, order) __atomic_fetch_or((obj), (arg), (order))
#define atomic_fetch_or(obj, arg) atomic_fetch_or_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_fetch_and_explicit(obj, arg, order) __atomic_fetch_and((obj), (arg), (order))
#define atomic_fetch_and(obj, arg) atomic_fetch_and_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_fetch_xor_explicit(obj, arg, order) __atomic_fetch_xor((obj), (arg), (order))
#define atomic_fetch_xor(obj, arg) atomic_fetch_xor_explicit((obj), (arg), memory_order_seq_cst)

#define atomic_flag_test_and_set_explicit(obj, order) \
  (__atomic_exchange_n(&((obj)->__val), 1, (order)) != 0)
#define atomic_flag_test_and_set(obj) \
  atomic_flag_test_and_set_explicit((obj), memory_order_seq_cst)
#define atomic_flag_clear_explicit(obj, order) \
  __atomic_store_n(&((obj)->__val), 0, (order))
#define atomic_flag_clear(obj) \
  atomic_flag_clear_explicit((obj), memory_order_seq_cst)

#endif /* _PROTEUS_STDATOMIC_H */
