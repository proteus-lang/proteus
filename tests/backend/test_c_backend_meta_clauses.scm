;;; =======================================================================
;;; Proteus Portable C Backend: Meta-Clauses & UB-Safe Emission Suite (#1274)
;;; Covers:
;;;   1. Zero meta output when weak-fns/weak-data/aliases/top-asm are absent
;;;   2. weak-fns emits non-static __attribute__((weak)) (PROTEUS_WEAK)
;;;   3. weak-data emits non-static PROTEUS_WEAK for both bytes and bss
;;;   4. aliases emits #if defined(__GNUC__) || defined(__clang__) & alias attrs
;;;   5. top-asm strictly escapes ", \, \n, \r, \t, control bytes (CWE-116)
;;;   6. Exception safety restores all 4 C backend state cells (CWE-703/755)
;;;   7. UB-safe emission for %shl/%shr/%sar/%idiv/%load/%store/%unbox-fixnum
;;; =======================================================================

(define *cmb-passed* (cons 0 '()))
(define *cmb-failed* (cons 0 '()))

(define (cmb-check name pred)
  (if pred
      (begin
        (set-car! *cmb-passed* (+ (car *cmb-passed*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set-car! *cmb-failed* (+ (car *cmb-failed*) 1))
        (display "  [FAIL] ") (display name) (newline))))

(define (cmb-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

(define (cmb-capture-c thunk)
  (let ((lines (cons '() '()))
        (prev (car *emit-line-sink*)))
    (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
    (let ((res (guard (ex (else
                           (set-emit-line-sink! prev)
                           (raise ex)))
                 (thunk))))
      (set-emit-line-sink! prev)
      (let join ((xs (reverse (car lines))) (acc ""))
        (if (null? xs)
            acc
            (join (cdr xs) (string-append acc (car xs) "\n")))))))

(display "=======================================================") (newline)
(display " Starting Portable C Meta-Clause & UB-Safety Suite (#1274)") (newline)
(display "=======================================================") (newline)

;; Test 1: Pure program with no meta clauses
(let* ((prog '(%lir-program
               (%lir-functions
                (%lir-function plain_fn (lang c99) (body (%mov %ret 42) (%return))))
               (%lir-main (frame-size 0) (body (%mov %ret 0) (%return)))))
       (c-out (cmb-capture-c (lambda () (emit-c prog 'c-tu)))))
  (cmb-check "1.1 plain_fn emitted as static"
             (cmb-str-contains? c-out "static void proteus_c99_fn_plain_fn(void)"))
  (cmb-check "1.2 no __attribute__((alias emitted when absent"
             (not (cmb-str-contains? c-out "__attribute__((alias")))
  (cmb-check "1.3 no __asm__( emitted when top-asm absent"
             (not (cmb-str-contains? c-out "__asm__(")))
  (cmb-check "1.4 no PROTEUS_WEAK on plain_fn"
             (not (cmb-str-contains? c-out "void proteus_c99_fn_plain_fn(void) PROTEUS_WEAK"))))

;; Test 2, 3, 4, 5: All meta clauses active
(let* ((prog (list '%lir-program
                   '(strings ())
                   '(data ((bytes g_weak_buf 8 1 2 3 4)
                           (bss g_weak_bss 8 16)
                           (bytes g_strong_buf 8 5 6)))
                   '(weak-fns (my_weak_fn))
                   '(weak-data (g_weak_buf g_weak_bss))
                   '(aliases ((fn_alias_strong my_strong_fn #f)
                              (fn_alias_weak my_weak_fn #t)
                              (data_alias_weak g_strong_buf #t)))
                   (list 'top-asm (list (string-append ".globl m\"\\x\n\t\r" (string (integer->char 1)))))
                   '(%lir-functions
                     (%lir-function my_weak_fn (lang c99) (body (%mov %ret 7) (%return)))
                     (%lir-function my_strong_fn (lang c99) (body (%mov %ret 11) (%return))))
                   '(%lir-main (frame-size 0) (body (%mov %ret 0) (%return)))))
       (c-out (cmb-capture-c (lambda () (emit-c prog 'c-tu)))))
  (cmb-check "2.1 weak-fn forward decl is non-static PROTEUS_WEAK"
             (cmb-str-contains? c-out "void proteus_c99_fn_my_weak_fn(void) PROTEUS_WEAK PROTEUS_UNUSED;"))
  (cmb-check "2.2 weak-fn is never declared static"
             (not (cmb-str-contains? c-out "static void proteus_c99_fn_my_weak_fn(void)")))
  (cmb-check "2.3 strong fn stays static"
             (cmb-str-contains? c-out "static void proteus_c99_fn_my_strong_fn(void);"))
  (cmb-check "3.1 weak bytes data is non-static PROTEUS_WEAK"
             (cmb-str-contains? c-out "uint8_t proteus_data_g_weak_buf[4] PROTEUS_WEAK PROTEUS_UNUSED"))
  (cmb-check "3.2 weak bytes data is never static"
             (not (cmb-str-contains? c-out "static uint8_t proteus_data_g_weak_buf")))
  (cmb-check "3.3 weak bss data is non-static PROTEUS_WEAK"
             (cmb-str-contains? c-out "uint8_t proteus_data_g_weak_bss[16] PROTEUS_WEAK PROTEUS_UNUSED"))
  (cmb-check "3.4 strong bytes data stays static"
             (cmb-str-contains? c-out "static uint8_t proteus_data_g_strong_buf[2] PROTEUS_UNUSED"))
  (cmb-check "4.1 aliases guarded by __GNUC__ || __clang__"
             (cmb-str-contains? c-out "#if defined(__GNUC__) || defined(__clang__)"))
  (cmb-check "4.2 strong function alias emitted"
             (cmb-str-contains? c-out "void proteus_c99_fn_fn_alias_strong(void) __attribute__((alias(\"proteus_c99_fn_my_strong_fn\"))) PROTEUS_UNUSED;"))
  (cmb-check "4.3 weak function alias emitted"
             (cmb-str-contains? c-out "void proteus_c99_fn_fn_alias_weak(void) __attribute__((weak, alias(\"proteus_c99_fn_my_weak_fn\"))) PROTEUS_UNUSED;"))
  (cmb-check "4.4 weak data alias emitted"
             (cmb-str-contains? c-out "extern uint8_t proteus_data_data_alias_weak[] __attribute__((weak, alias(\"proteus_data_g_strong_buf\"))) PROTEUS_UNUSED;"))
  (cmb-check "5.1 top-asm escapes quotes, backslash, newline, tab, cr, control byte (CWE-116)"
             (cmb-str-contains? c-out "__asm__(\".globl m\\\"\\\\x\\n\\t\\r\\001\");")))

;; Test 6: Exception safety restores all 4 state cells (raise inside emit sink)
(set-car! *c-backend-c-tu* #f)
(set-car! *c-backend-c99-fn-syms* '(orig_fn))
(set-car! *c-backend-weak-fns* '(orig_wf))
(set-car! *c-backend-weak-data* '(orig_wd))
(let ((prev-sink (car *emit-line-sink*))
      (cnt-box (cons 0 '())))
  (set-emit-line-sink! (lambda (s)
                         (set-car! cnt-box (+ (car cnt-box) 1))
                         (if (> (car cnt-box) 5) (raise 'sink-boom))))
  (let ((caught
         (guard (ex (else ex))
           (emit-c '(%lir-program
                     (weak-fns (tmp_wf))
                     (weak-data (tmp_wd))
                     (%lir-functions
                      (%lir-function ok_fn (lang c99) (body (%mov %ret 1) (%return))))
                     (%lir-main (frame-size 0) (body (%return))))
                   'c-tu)
           'no-error)))
    (set-emit-line-sink! prev-sink)
    (cmb-check "6.1 sink exception propagates out of emit-c" (eq? caught 'sink-boom))
    (cmb-check "6.2 *c-backend-c-tu* restored" (not (car *c-backend-c-tu*)))
    (cmb-check "6.3 *c-backend-c99-fn-syms* restored" (equal? '(orig_fn) (car *c-backend-c99-fn-syms*)))
    (cmb-check "6.4 *c-backend-weak-fns* restored" (equal? '(orig_wf) (car *c-backend-weak-fns*)))
    (cmb-check "6.5 *c-backend-weak-data* restored" (equal? '(orig_wd) (car *c-backend-weak-data*)))))

;; Test 7: UB-safe instruction emission
(let* ((prog '(%lir-program
               (%lir-functions
                (%lir-function ub_fn (lang c99)
                  (body
                   (%shl %ret 70)
                   (%shr %ret 66)
                   (%sar %ret 65)
                   (%idiv %arg0)
                   (%load %arg1 %sp -8)
                   (%store %sp -16 %arg1)
                   (%unbox-fixnum %arg2 %ret)
                   (%return))))
               (%lir-main (frame-size 0) (body (%return)))))
       (c-out (cmb-capture-c (lambda () (emit-c prog 'c-tu)))))
  (cmb-check "7.1 constant %shl masked modulo 64" (cmb-str-contains? c-out "<< 6;"))
  (cmb-check "7.2 constant %shr masked modulo 64" (cmb-str-contains? c-out ">> 2;"))
  (cmb-check "7.3 %sar uses proteus_sar_u64 with masked shift" (cmb-str-contains? c-out "proteus_sar_u64((uint64_t)(reg_ret), (unsigned int)(1))"))
  (cmb-check "7.4 %idiv uses proteus_idiv_i64/proteus_irem_i64" (and (cmb-str-contains? c-out "proteus_idiv_i64") (cmb-str-contains? c-out "proteus_irem_i64")))
  (cmb-check "7.5 %load uses proteus_load_u64" (cmb-str-contains? c-out "proteus_load_u64("))
  (cmb-check "7.6 %store uses proteus_store_u64" (cmb-str-contains? c-out "proteus_store_u64("))
  (cmb-check "7.7 %unbox-fixnum uses proteus_sar_u64" (cmb-str-contains? c-out "proteus_sar_u64((uint64_t)(reg_ret), 2U)")))

(newline)
(display "=======================================================") (newline)
(display " Portable C Meta-Clause & UB-Safety Summary: ")
(display (car *cmb-passed*)) (display "/")
(display (+ (car *cmb-passed*) (car *cmb-failed*)))
(display " passed.") (newline)
(display "=======================================================") (newline)
(if (> (car *cmb-failed*) 0)
    (error "Portable C meta-clause test suite failed" (car *cmb-failed*)))
