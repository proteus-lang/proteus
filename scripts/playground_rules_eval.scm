;;; =======================================================================
;;; Proteus Browser Playground: Standalone mini_rules PEG DSL Evaluator
;;; Path: scripts/playground_rules_eval.scm
;;; Matches examples/dsl/mini_rules/rules.peg grammar verbatim.
;;; Compiled via: ./bin/proteus build --target=wasm-js --emit-wat ...
;;; Conforms to scripts/lint_sexpr.scm (binary +/*, no 1st-class car/cdr).
;;;
;;; Input protocol (stdin):
;;;   Line 1: <status> <latency> <port> <is_external>
;;;   Rest:   rule expression matching rules.peg
;;; =======================================================================

;; state vector:
;;   0: buf (string)
;;   1: len (int)
;;   2: pos (int)
;;   3: status (int)
;;   4: latency (int)
;;   5: port (int)
;;   6: is_external (int)
;;   7: err (0 | 1)
;;   8: err-msg (string)

(define (re-read-stdin max-cap)
  (let ((buf (make-string max-cap)))
    (let loop ((i 0))
      (if (>= i max-cap)
          (cons buf i)
          (let ((ch (read-char)))
            (if (eof-object? ch)
                (cons buf i)
                (begin
                  (string-set! buf i ch)
                  (loop (+ i 1)))))))))

(define (re-str=? a b)
  (let ((la (string-length a))
        (lb (string-length b)))
    (if (not (= la lb))
        #f
        (let loop ((i 0))
          (cond
            ((>= i la) #t)
            ((not (= (char->integer (string-ref a i))
                     (char->integer (string-ref b i)))) #f)
            (else (loop (+ i 1))))))))

(define (re-substr s start end)
  (let* ((len (- end start))
         (out (make-string len)))
    (let loop ((i 0))
      (if (>= i len) out
          (begin
            (string-set! out i (string-ref s (+ start i)))
            (loop (+ i 1)))))))

(define (re-peek st)
  (let ((pos (vector-ref st 2))
        (len (vector-ref st 1)))
    (if (>= pos len) -1
        (char->integer (string-ref (vector-ref st 0) pos)))))

(define (re-peek2 st)
  (let ((pos (+ (vector-ref st 2) 1))
        (len (vector-ref st 1)))
    (if (>= pos len) -1
        (char->integer (string-ref (vector-ref st 0) pos)))))

(define (re-get st)
  (let ((c (re-peek st)))
    (if (>= c 0) (vector-set! st 2 (+ (vector-ref st 2) 1)))
    c))

(define (re-err! st msg)
  (if (= (vector-ref st 7) 0)
      (begin
        (vector-set! st 7 1)
        (vector-set! st 8 msg)))
  0)

(define (re-ws st)
  (let loop ()
    (let ((c (re-peek st)))
      (if (or (= c 32) (= c 9) (= c 10) (= c 13))
          (begin (re-get st) (loop))))))

(define (re-digit? c) (and (>= c 48) (<= c 57)))
(define (re-ident-start? c)
  (or (and (>= c 65) (<= c 90))
      (and (>= c 97) (<= c 122))
      (= c 95)))
(define (re-ident-char? c)
  (or (re-ident-start? c) (re-digit? c)))

(define (re-read-int st)
  (re-ws st)
  (let* ((neg? (= (re-peek st) 45)))
    (if neg? (re-get st))
    (if (not (re-digit? (re-peek st)))
        (re-err! st "expected integer argument")
        (let loop ((acc 0))
          (let ((c (re-peek st)))
            (if (re-digit? c)
                (begin (re-get st) (loop (+ (* acc 10) (- c 48))))
                (if neg? (- 0 acc) acc)))))))

(define (re-parse-bench-header! st)
  (let ((len (vector-ref st 1))
        (buf (vector-ref st 0)))
    (if (and (>= len 9)
             (= (char->integer (string-ref buf 0)) 35)   ; #
             (= (char->integer (string-ref buf 1)) 33)   ; !
             (= (char->integer (string-ref buf 2)) 98)   ; b
             (= (char->integer (string-ref buf 3)) 101)  ; e
             (= (char->integer (string-ref buf 4)) 110)  ; n
             (= (char->integer (string-ref buf 5)) 99)   ; c
             (= (char->integer (string-ref buf 6)) 104)  ; h
             (= (char->integer (string-ref buf 7)) 61))  ; =
        (begin
          (vector-set! st 2 8)
          (let loop ((acc 0))
            (let ((c (re-peek st)))
              (if (and (>= c 0) (re-digit? c))
                  (begin
                    (re-get st)
                    (loop (if (< acc 1000000) (+ (* acc 10) (- c 48)) acc)))
                  (begin
                    (if (= c 10) (re-get st))
                    (cond
                      ((< acc 1) 1)
                      ((> acc 20000) 20000)
                      (else acc)))))))
        1)))

(define (re-parse-primary st)
  (re-ws st)
  (let ((c (re-peek st)))
    (cond
      ((= c 40) ; '('
       (re-get st)
       (let ((v (re-parse-ternary st)))
         (re-ws st)
         (if (= (re-peek st) 41)
             (begin (re-get st) v)
             (re-err! st "missing closing ')'"))))
      ((re-digit? c)
       (let loop ((acc 0))
         (let ((d (re-peek st)))
           (if (re-digit? d)
               (begin (re-get st) (loop (+ (* acc 10) (- d 48))))
               acc))))
      ((re-ident-start? c)
       (let ((start (vector-ref st 2)))
         (let loop ()
           (if (re-ident-char? (re-peek st))
               (begin (re-get st) (loop))))
         (let ((name (re-substr (vector-ref st 0) start (vector-ref st 2))))
           (cond
             ((re-str=? name "status")      (vector-ref st 3))
             ((re-str=? name "latency")     (vector-ref st 4))
             ((re-str=? name "port")        (vector-ref st 5))
             ((re-str=? name "is_external") (vector-ref st 6))
             (else (re-err! st "unknown field identifier"))))))
      (else (re-err! st "expected primary expression")))))

(define (re-parse-unary st)
  (re-ws st)
  (let ((c (re-peek st)))
    (cond
      ((= c 33) ; '!'
       (re-get st)
       (let ((v (re-parse-unary st)))
         (if (= v 0) 1 0)))
      ((= c 45) ; '-'
       (re-get st)
       (- 0 (re-parse-unary st)))
      (else (re-parse-primary st)))))

(define (re-parse-cmp st)
  (let ((lhs (re-parse-unary st)))
    (re-ws st)
    (let ((c1 (re-peek st))
          (c2 (re-peek2 st)))
      (cond
        ((and (= c1 61) (= c2 61)) ; ==
         (re-get st) (re-get st)
         (let ((rhs (re-parse-unary st))) (if (= lhs rhs) 1 0)))
        ((and (= c1 33) (= c2 61)) ; !=
         (re-get st) (re-get st)
         (let ((rhs (re-parse-unary st))) (if (not (= lhs rhs)) 1 0)))
        ((and (= c1 60) (= c2 61)) ; <=
         (re-get st) (re-get st)
         (let ((rhs (re-parse-unary st))) (if (<= lhs rhs) 1 0)))
        ((and (= c1 62) (= c2 61)) ; >=
         (re-get st) (re-get st)
         (let ((rhs (re-parse-unary st))) (if (>= lhs rhs) 1 0)))
        ((= c1 60) ; <
         (re-get st)
         (let ((rhs (re-parse-unary st))) (if (< lhs rhs) 1 0)))
        ((= c1 62) ; >
         (re-get st)
         (let ((rhs (re-parse-unary st))) (if (> lhs rhs) 1 0)))
        (else lhs)))))

(define (re-parse-and st)
  (let loop ((acc (re-parse-cmp st)))
    (re-ws st)
    (if (and (= (re-peek st) 38) (= (re-peek2 st) 38))
        (begin
          (re-get st) (re-get st)
          (let ((rhs (re-parse-cmp st)))
            (loop (if (and (not (= acc 0)) (not (= rhs 0))) 1 0))))
        acc)))

(define (re-parse-or st)
  (let loop ((acc (re-parse-and st)))
    (re-ws st)
    (if (and (= (re-peek st) 124) (= (re-peek2 st) 124))
        (begin
          (re-get st) (re-get st)
          (let ((rhs (re-parse-and st)))
            (loop (if (or (not (= acc 0)) (not (= rhs 0))) 1 0))))
        acc)))

(define (re-parse-ternary st)
  (let ((cond-v (re-parse-or st)))
    (re-ws st)
    (if (= (re-peek st) 63) ; '?'
        (begin
          (re-get st)
          (let ((t-val (re-parse-ternary st)))
            (re-ws st)
            (if (= (re-peek st) 58) ; ':'
                (begin
                  (re-get st)
                  (let ((f-val (re-parse-ternary st)))
                    (if (not (= cond-v 0)) t-val f-val)))
                (re-err! st "missing ':' in ternary expression"))))
        cond-v)))

(define (re-write-nat n)
  (if (>= n 10) (re-write-nat (quotient n 10)))
  (write-char (integer->char (+ 48 (modulo n 10)))))

(define (re-write-int n)
  (if (< n 0)
      (begin (write-char #\-) (re-write-nat (- 0 n)))
      (re-write-nat n)))

(let* ((inp (re-read-stdin 2048))
       (st (make-vector 9 0)))
  (vector-set! st 0 (car inp))
  (vector-set! st 1 (cdr inp))
  (vector-set! st 2 0)
  (vector-set! st 7 0)
  (vector-set! st 8 "")
  (let ((iters (re-parse-bench-header! st)))
    (vector-set! st 3 (re-read-int st))
    (vector-set! st 4 (re-read-int st))
    (vector-set! st 5 (re-read-int st))
    (vector-set! st 6 (re-read-int st))
    (let ((rule-start (vector-ref st 2)))
      (let bloop ((i 0) (last 0))
        (cond
          ((= (vector-ref st 7) 1)
           (write-string "Error: ")
           (write-string (vector-ref st 8))
           (flush-output-port)
           -1)
          ((>= i iters)
           (re-write-int last)
           (flush-output-port)
           last)
          (else
           (vector-set! st 2 rule-start)
           (let ((res (re-parse-ternary st)))
             (if (= i 0)
                 (begin
                   (re-ws st)
                   (if (and (= (vector-ref st 7) 0) (< (vector-ref st 2) (vector-ref st 1)))
                       (re-err! st "unexpected trailing token"))))
             (bloop (+ i 1) res))))))))
