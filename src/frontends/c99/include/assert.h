/* Proteus C99 Built-in <assert.h> (ISO C99 §7.2) */
#undef assert

#ifdef NDEBUG
#define assert(expr) ((void)0)
#else
#ifndef _PROTEUS_ASSERT_DECLARED
#define _PROTEUS_ASSERT_DECLARED
extern void abort(void);
#endif
#define assert(expr) ((expr) ? (void)0 : abort())
#endif

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
#ifndef static_assert
#define static_assert _Static_assert
#endif
#endif
