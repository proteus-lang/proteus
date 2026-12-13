;;; =======================================================================
;;; Emit Windows C99 Backend Test Cases (Issue #1105)
;;; Emits standalone C99 test sources into build/windows_c99_cases/ so that
;;; native Windows CI runners can compile and execute them directly with GCC.
;;; =======================================================================

(define *windows-c99-out-dir* "build/windows_c99_cases")

(define (emit-windows-case filename expr)
  (let* ((c-file (string-append *windows-c99-out-dir* "/" filename))
         (core (desugar-all expr))
         (opt (cp0-optimize core))
         (anf (anf-all opt))
         (clos (closure-convert anf))
         (lir (generate-lir clos)))
    (with-output-to-file c-file
      (lambda ()
        (emit-c lir 'none)))
    (display (string-append "  [EMIT] " c-file "\n"))))

(emit-windows-case "01_arith.c"
                   '(let ((a 100) (b 23)) (- (+ a b) 3)))

(emit-windows-case "02_bool_true.c"
                   '(if (< 10 20) #t #f))

(emit-windows-case "03_bool_false.c"
                   '(if (> 10 20) #t #f))

(emit-windows-case "04_pairs.c"
                   '(car (cdr (cons 1 (cons 2 (cons 3 '()))))))

(emit-windows-case "05_closures.c"
                   '((lambda (f x) (f (f x))) (lambda (n) (* n 2)) 5))

(emit-windows-case "06_factorial.c"
                   '(letrec ((fact (lambda (n)
                                     (if (<= n 1) 1 (* n (fact (- n 1)))))))
                      (fact 6)))

(emit-windows-case "07_string_ref.c"
                   '(let ((s "Windows")) (string-ref s 0)))

(emit-windows-case "08_write_string.c"
                   '(begin (write-string "Hello_Windows_Proteus\n") 999))

(emit-windows-case "09_gc_alloc.c"
                   '(letrec ((build-list
                              (lambda (n acc)
                                (if (<= n 0)
                                    (car acc)
                                    (build-list (- n 1) (cons n acc))))))
                      (build-list 10000 '())))
