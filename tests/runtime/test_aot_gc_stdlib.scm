;;; =======================================================================
;;; Proteus Issue #1115 Test: GC-Enabled AOT Stdlib (build/proteus_stdlib_gc.o)
;;; Compiled with --target=elf (default GC enabled), auto-linking proteus_stdlib_gc.o
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (scheme hash-table)
        (scheme json)
        (prefix (scheme list) lst:))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: ")
        (display msg)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline)
        (exit 1))))

;; Force >20 MB transient allocation across multiple minor/major GC cycles
;; while preserving live hash-table & JSON structures.
(define (churn-garbage iters acc)
  (if (<= iters 0)
      acc
      (let ((tmp (list 1 2 3 4 5 6 7 8)))
        (churn-garbage (- iters 1) (+ acc (car tmp))))))

(define (run-tests)
  ;; Verify port parameters work across separate user + stdlib_gc objects
  (let ((out-buf (open-output-string))
        (old (current-output-port)))
    (current-output-port out-buf)
    (write-string "gc-ok")
    (current-output-port old)
    (assert-eq "current-output-port redirect across stdlib_gc.o"
               "gc-ok"
               (get-output-string out-buf)))

  ;; Verify baked + renamed stdlib library + non-baked .sld library work together
  (let ((ht (make-hash-table)))
    (hash-table-set! ht "port" 8080)
    (let ((parsed (string->json (json->string (list (cons 'port (hash-table-ref ht "port")))))))
      (assert-eq "json+hashtable cross-obj" 8080 (cdr (assq 'port parsed)))
      (assert-eq "renamed baked list proc" 10 (lst:first '(10 20 30)))
      (let ((res (churn-garbage 200000 0)))
        (assert-eq "churn sum after GC cycles" 200000 res)
        (assert-eq "live hashtable survived GC" 8080 (hash-table-ref ht "port"))))))

(run-tests)

(display "PASS\n")
(flush-output-port)
