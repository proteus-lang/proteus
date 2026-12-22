;;; =======================================================================
;;; Proteus Browser Playground: Standalone Mini-Scheme Evaluator (.wasm)
;;; Path: scripts/playground_scheme_eval.scm
;;; Compiled via: ./bin/proteus build --target=wasm-js --emit-wat ...
;;; Pure LIR standalone subset (no proteus_stdlib.o, zero external deps).
;;; Conforms to scripts/lint_sexpr.scm (binary +/*, no 1st-class car/cdr).
;;;
;;; Input protocol (stdin):
;;;   Optional first line: #!fuel=<N>  (0 = unlimited, default 100000)
;;;   Remaining bytes: one or more Scheme expressions to evaluate.
;;;
;;; Output protocol (stdout):
;;;   User display/newline/write-char/write-string output, followed by
;;;   byte 0x1F (US) and the formatted final value (or error message).
;;; =======================================================================

;; ---- Value / AST Tags (stored in pair car or vector slot 0) ----
;; Tagged values: (cons tag payload)
;;   tag 0 = int      (payload = fixnum)
;;   tag 1 = sym      (payload = string)
;;   tag 2 = str      (payload = string)
;;   tag 3 = bool     (payload = #t | #f)
;;   tag 4 = char     (payload = fixnum code)
;;   tag 5 = pair     (payload = (cons head-val tail-val))
;;   tag 6 = nil      (payload = 0)
;;   tag 7 = closure  (payload = (vector params body env))
;;   tag 8 = prim     (payload = prim-id integer)
;;   tag 9 = void     (payload = 0)
;;   tag 10 = err     (payload = string)

;; ---- Global State (vector for O(1) mutation) ----
;; state[0] = input string
;; state[1] = input length
;; state[2] = read pos
;; state[3] = fuel limit (0 = unlimited)
;; state[4] = step count
;; state[5] = error flag (0 | 1)
;; state[6] = error message string
;; state[7] = root env frame

(define *pg-nil*  (cons 6 0))
(define *pg-void* (cons 9 0))
(define *pg-true* (cons 3 #t))
(define *pg-false* (cons 3 #f))

(define (pg-make-state buf len)
  (let ((st (make-vector 8 0)))
    (vector-set! st 0 buf)
    (vector-set! st 1 len)
    (vector-set! st 2 0)
    (vector-set! st 3 100000)
    (vector-set! st 4 0)
    (vector-set! st 5 0)
    (vector-set! st 6 "")
    (vector-set! st 7 '())
    st))

(define (pg-err! st msg)
  (if (= (vector-ref st 5) 0)
      (begin
        (vector-set! st 5 1)
        (vector-set! st 6 msg)))
  (cons 10 msg))

(define (pg-err? v)
  (and (pair? v) (integer? (car v)) (= (car v) 10)))

(define (pg-step! st)
  (let ((next (+ (vector-ref st 4) 1))
        (fuel (vector-ref st 3)))
    (vector-set! st 4 next)
    (if (and (> fuel 0) (> next fuel))
        (begin
          (pg-err! st "fuel limit exceeded")
          #f)
        #t)))

;; ---- String / List Helpers (zero stdlib dependency) ----
(define (pg-str=? a b)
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

(define (pg-substr s start end)
  (let* ((len (- end start))
         (out (make-string len)))
    (let loop ((i 0))
      (if (>= i len)
          out
          (begin
            (string-set! out i (string-ref s (+ start i)))
            (loop (+ i 1)))))))

(define (pg-rev xs)
  (let loop ((rs xs) (acc '()))
    (if (null? rs)
        acc
        (loop (cdr rs) (cons (car rs) acc)))))

(define (pg-len xs)
  (let loop ((rs xs) (n 0))
    (if (null? rs) n (loop (cdr rs) (+ n 1)))))

(define (pg-write-nat n)
  (if (>= n 10)
      (pg-write-nat (quotient n 10)))
  (write-char (integer->char (+ 48 (modulo n 10)))))

(define (pg-write-int n)
  (if (< n 0)
      (begin
        (write-char #\-)
        (pg-write-nat (- 0 n)))
      (pg-write-nat n)))

(define (pg-write-val v)
  (let ((tag (car v))
        (pay (cdr v)))
    (cond
      ((= tag 0) (pg-write-int pay))
      ((= tag 1) (write-string pay))
      ((= tag 2) (write-string pay))
      ((= tag 3) (write-string (if pay "#t" "#f")))
      ((= tag 4) (write-char (integer->char pay)))
      ((= tag 5)
       (write-char #\()
       (pg-write-val (car pay))
       (let loop ((rest (cdr pay)))
         (cond
           ((= (car rest) 6) (write-char #\)))
           ((= (car rest) 5)
            (write-char #\space)
            (pg-write-val (car (cdr rest)))
            (loop (cdr (cdr rest))))
           (else
            (write-string " . ")
            (pg-write-val rest)
            (write-char #\))))))
      ((= tag 6) (write-string "()"))
      ((= tag 7) (write-string "#<procedure>"))
      ((= tag 8) (write-string "#<primitive>"))
      ((= tag 9) #f)
      ((= tag 10)
       (write-string "Error: ")
       (write-string pay))
      (else (write-string "#<val>")))))

;; ---- Character Classes ----
(define (pg-ws? c)
  (or (= c 32) (= c 9) (= c 10) (= c 13)))

(define (pg-digit? c)
  (and (>= c 48) (<= c 57)))

(define (pg-delim? c)
  (or (pg-ws? c) (= c 40) (= c 41) (= c 59) (= c 34) (= c 39)))

;; ---- Stdin Reader (bounded CWE-400) ----
(define (pg-read-all-stdin max-cap)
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

(define (pg-peek st)
  (let ((pos (vector-ref st 2))
        (len (vector-ref st 1)))
    (if (>= pos len)
        -1
        (char->integer (string-ref (vector-ref st 0) pos)))))

(define (pg-get st)
  (let ((c (pg-peek st)))
    (if (>= c 0)
        (vector-set! st 2 (+ (vector-ref st 2) 1)))
    c))

(define (pg-skip-ws st)
  (let loop ()
    (let ((c (pg-peek st)))
      (cond
        ((and (>= c 0) (pg-ws? c))
         (pg-get st)
         (loop))
        ((= c 59) ; ';' comment
         (pg-get st)
         (let cloop ()
           (let ((cc (pg-get st)))
             (if (and (>= cc 0) (not (= cc 10)))
                 (cloop))))
         (loop))
        (else #f)))))

(define (pg-parse-fuel-header! st)
  (let ((len (vector-ref st 1))
        (buf (vector-ref st 0)))
    (if (and (>= len 8)
             (= (char->integer (string-ref buf 0)) 35)  ; #
             (= (char->integer (string-ref buf 1)) 33)  ; !
             (= (char->integer (string-ref buf 2)) 102) ; f
             (= (char->integer (string-ref buf 3)) 117) ; u
             (= (char->integer (string-ref buf 4)) 101) ; e
             (= (char->integer (string-ref buf 5)) 108) ; l
             (= (char->integer (string-ref buf 6)) 61)) ; =
        (begin
          (vector-set! st 2 7)
          (let loop ((acc 0))
            (let ((c (pg-peek st)))
              (if (and (>= c 0) (pg-digit? c))
                  (begin
                    (pg-get st)
                    (loop (+ (* acc 10) (- c 48))))
                  (begin
                    (vector-set! st 3 acc)
                    (if (= c 10) (pg-get st))))))))))

;; ---- S-Expression Parser ----
(define (pg-try-parse-int s)
  (let ((n (string-length s)))
    (if (= n 0)
        #f
        (let* ((neg? (and (> n 1) (= (char->integer (string-ref s 0)) 45)))
               (start (if neg? 1 0)))
          (let loop ((i start) (acc 0))
            (if (>= i n)
                (cons 0 (if neg? (- 0 acc) acc))
                (let ((c (char->integer (string-ref s i))))
                  (if (pg-digit? c)
                      (loop (+ i 1) (+ (* acc 10) (- c 48)))
                      #f))))))))

(define (pg-read-string st)
  (pg-get st) ; consume opening '"'
  (let ((buf (make-string 1024)))
    (let loop ((i 0))
      (let ((c (pg-get st)))
        (cond
          ((< c 0) (pg-err! st "unterminated string literal"))
          ((= c 34) (cons 2 (pg-substr buf 0 i)))
          ((= c 92)
           (let ((e (pg-get st)))
             (if (< e 0)
                 (pg-err! st "unterminated string escape")
                 (let ((ch (cond
                             ((= e 110) 10)
                             ((= e 116) 9)
                             ((= e 114) 13)
                             (else e))))
                   (if (< i 1024)
                       (begin
                         (string-set! buf i (integer->char ch))
                         (loop (+ i 1)))
                       (pg-err! st "string literal too long"))))))
          ((< i 1024)
           (string-set! buf i (integer->char c))
           (loop (+ i 1)))
          (else (pg-err! st "string literal too long")))))))

(define (pg-read-atom st)
  (let ((start (vector-ref st 2)))
    (let loop ()
      (let ((c (pg-peek st)))
        (if (and (>= c 0) (not (pg-delim? c)))
            (begin (pg-get st) (loop)))))
    (let* ((end (vector-ref st 2))
           (tok (pg-substr (vector-ref st 0) start end))
           (num (pg-try-parse-int tok)))
      (cond
        (num num)
        ((pg-str=? tok "#t") *pg-true*)
        ((pg-str=? tok "#f") *pg-false*)
        ((and (>= (string-length tok) 3)
              (= (char->integer (string-ref tok 0)) 35)
              (= (char->integer (string-ref tok 1)) 92))
         (let ((rest (pg-substr tok 2 (string-length tok))))
           (cond
             ((pg-str=? rest "newline") (cons 4 10))
             ((pg-str=? rest "space")   (cons 4 32))
             ((pg-str=? rest "tab")     (cons 4 9))
             (else (cons 4 (char->integer (string-ref rest 0)))))))
        (else (cons 1 tok))))))

(define (pg-list->val xs)
  (let loop ((rs (pg-rev xs)) (acc *pg-nil*))
    (if (null? rs)
        acc
        (loop (cdr rs) (cons 5 (cons (car rs) acc))))))

(define (pg-read-list st)
  (pg-get st) ; consume '('
  (let loop ((acc '()))
    (pg-skip-ws st)
    (let ((c (pg-peek st)))
      (cond
        ((< c 0) (pg-err! st "unterminated list"))
        ((= c 41) (pg-get st) (pg-list->val (pg-rev acc)))
        (else
         (let ((item (pg-read-expr st)))
           (if (pg-err? item)
               item
               (loop (cons item acc)))))))))

(define (pg-read-expr st)
  (pg-skip-ws st)
  (let ((c (pg-peek st)))
    (cond
      ((< c 0) #f)
      ((= c 40) (pg-read-list st))
      ((= c 41) (pg-err! st "unexpected ')'"))
      ((= c 34) (pg-read-string st))
      ((= c 39)
       (pg-get st)
       (let ((inner (pg-read-expr st)))
         (if (not inner)
             (pg-err! st "expected expression after quote")
             (if (pg-err? inner)
                 inner
                 (pg-list->val (list (cons 1 "quote") inner))))))
      (else (pg-read-atom st)))))

;; ---- Environment (linked list of mutable frames: ((name . val) ...)) ----
(define (pg-env-extend bindings parent)
  (cons bindings parent))

(define (pg-env-define! env name val)
  (let ((frame (car env)))
    (let loop ((xs frame))
      (cond
        ((null? xs)
         (set-car! env (cons (cons name val) frame)))
        ((pg-str=? (car (car xs)) name)
         (set-cdr! (car xs) val))
        (else (loop (cdr xs)))))))

(define (pg-env-lookup env name)
  (let loop ((e env))
    (if (null? e)
        #f
        (let floop ((xs (car e)))
          (cond
            ((null? xs) (loop (cdr e)))
            ((pg-str=? (car (car xs)) name) (car xs))
            (else (floop (cdr xs))))))))

;; ---- List-val helpers ----
(define (pg-val->list v)
  (let loop ((cur v) (acc '()))
    (cond
      ((= (car cur) 6) (pg-rev acc))
      ((= (car cur) 5) (loop (cdr (cdr cur)) (cons (car (cdr cur)) acc)))
      (else #f))))

(define (pg-val-equal? a b)
  (cond
    ((not (= (car a) (car b))) #f)
    ((= (car a) 0) (= (cdr a) (cdr b)))
    ((= (car a) 1) (pg-str=? (cdr a) (cdr b)))
    ((= (car a) 2) (pg-str=? (cdr a) (cdr b)))
    ((= (car a) 3) (eq? (cdr a) (cdr b)))
    ((= (car a) 4) (= (cdr a) (cdr b)))
    ((= (car a) 6) #t)
    ((= (car a) 5)
     (and (pg-val-equal? (car (cdr a)) (car (cdr b)))
          (pg-val-equal? (cdr (cdr a)) (cdr (cdr b)))))
    (else (eq? a b))))

(define (pg-truthy? v)
  (not (and (= (car v) 3) (not (cdr v)))))

;; ---- Builtin Primitives ----
(define (pg-apply-prim st id args)
  (cond
    ((= id 1) ; +
     (let loop ((xs args) (acc 0))
       (if (null? xs) (cons 0 acc)
           (if (= (car (car xs)) 0)
               (loop (cdr xs) (+ acc (cdr (car xs))))
               (pg-err! st "+ expects integers")))))
    ((= id 2) ; -
     (cond
       ((null? args) (pg-err! st "- expects at least 1 argument"))
       ((not (= (car (car args)) 0)) (pg-err! st "- expects integers"))
       ((null? (cdr args)) (cons 0 (- 0 (cdr (car args)))))
       (else
        (let loop ((xs (cdr args)) (acc (cdr (car args))))
          (if (null? xs) (cons 0 acc)
              (if (= (car (car xs)) 0)
                  (loop (cdr xs) (- acc (cdr (car xs))))
                  (pg-err! st "- expects integers")))))))
    ((= id 3) ; *
     (let loop ((xs args) (acc 1))
       (if (null? xs) (cons 0 acc)
           (if (= (car (car xs)) 0)
               (loop (cdr xs) (* acc (cdr (car xs))))
               (pg-err! st "* expects integers")))))
    ((= id 4) ; quotient / /
     (if (and (= (pg-len args) 2) (= (car (car args)) 0) (= (car (cadr args)) 0))
         (if (= (cdr (cadr args)) 0)
             (pg-err! st "division by zero")
             (cons 0 (quotient (cdr (car args)) (cdr (cadr args)))))
         (pg-err! st "quotient expects 2 integers")))
    ((= id 5) ; modulo
     (if (and (= (pg-len args) 2) (= (car (car args)) 0) (= (car (cadr args)) 0))
         (if (= (cdr (cadr args)) 0)
             (pg-err! st "modulo by zero")
             (cons 0 (modulo (cdr (car args)) (cdr (cadr args)))))
         (pg-err! st "modulo expects 2 integers")))
    ((= id 6) ; =
     (if (and (= (pg-len args) 2) (= (car (car args)) 0) (= (car (cadr args)) 0))
         (if (= (cdr (car args)) (cdr (cadr args))) *pg-true* *pg-false*)
         (pg-err! st "= expects 2 integers")))
    ((= id 7) ; <
     (if (and (= (pg-len args) 2) (= (car (car args)) 0) (= (car (cadr args)) 0))
         (if (< (cdr (car args)) (cdr (cadr args))) *pg-true* *pg-false*)
         (pg-err! st "< expects 2 integers")))
    ((= id 8) ; <=
     (if (and (= (pg-len args) 2) (= (car (car args)) 0) (= (car (cadr args)) 0))
         (if (<= (cdr (car args)) (cdr (cadr args))) *pg-true* *pg-false*)
         (pg-err! st "<= expects 2 integers")))
    ((= id 9) ; >
     (if (and (= (pg-len args) 2) (= (car (car args)) 0) (= (car (cadr args)) 0))
         (if (> (cdr (car args)) (cdr (cadr args))) *pg-true* *pg-false*)
         (pg-err! st "> expects 2 integers")))
    ((= id 10) ; >=
     (if (and (= (pg-len args) 2) (= (car (car args)) 0) (= (car (cadr args)) 0))
         (if (>= (cdr (car args)) (cdr (cadr args))) *pg-true* *pg-false*)
         (pg-err! st ">= expects 2 integers")))
    ((= id 11) ; not
     (if (= (pg-len args) 1)
         (if (pg-truthy? (car args)) *pg-false* *pg-true*)
         (pg-err! st "not expects 1 argument")))
    ((= id 12) ; eq?
     (if (= (pg-len args) 2)
         (if (pg-val-equal? (car args) (cadr args)) *pg-true* *pg-false*)
         (pg-err! st "eq? expects 2 arguments")))
    ((= id 13) ; equal?
     (if (= (pg-len args) 2)
         (if (pg-val-equal? (car args) (cadr args)) *pg-true* *pg-false*)
         (pg-err! st "equal? expects 2 arguments")))
    ((= id 14) ; cons
     (if (= (pg-len args) 2)
         (cons 5 (cons (car args) (cadr args)))
         (pg-err! st "cons expects 2 arguments")))
    ((= id 15) ; car
     (if (and (= (pg-len args) 1) (= (car (car args)) 5))
         (car (cdr (car args)))
         (pg-err! st "car expects a pair")))
    ((= id 16) ; cdr
     (if (and (= (pg-len args) 1) (= (car (car args)) 5))
         (cdr (cdr (car args)))
         (pg-err! st "cdr expects a pair")))
    ((= id 17) (pg-list->val args)) ; list
    ((= id 18) ; null?
     (if (= (pg-len args) 1)
         (if (= (car (car args)) 6) *pg-true* *pg-false*)
         (pg-err! st "null? expects 1 argument")))
    ((= id 19) ; pair?
     (if (= (pg-len args) 1)
         (if (= (car (car args)) 5) *pg-true* *pg-false*)
         (pg-err! st "pair? expects 1 argument")))
    ((= id 20) ; integer? / number?
     (if (= (pg-len args) 1)
         (if (= (car (car args)) 0) *pg-true* *pg-false*)
         (pg-err! st "integer? expects 1 argument")))
    ((= id 21) ; boolean?
     (if (= (pg-len args) 1)
         (if (= (car (car args)) 3) *pg-true* *pg-false*)
         (pg-err! st "boolean? expects 1 argument")))
    ((= id 22) ; string?
     (if (= (pg-len args) 1)
         (if (= (car (car args)) 2) *pg-true* *pg-false*)
         (pg-err! st "string? expects 1 argument")))
    ((= id 23) ; display
     (if (= (pg-len args) 1)
         (begin (pg-write-val (car args)) *pg-void*)
         (pg-err! st "display expects 1 argument")))
    ((= id 24) ; newline
     (write-char #\newline)
     (flush-output-port)
     *pg-void*)
    ((= id 25) ; write-char
     (if (and (= (pg-len args) 1) (= (car (car args)) 4))
         (begin (write-char (integer->char (cdr (car args)))) *pg-void*)
         (pg-err! st "write-char expects a char")))
    ((= id 26) ; write-string
     (if (and (= (pg-len args) 1) (= (car (car args)) 2))
         (begin (write-string (cdr (car args))) *pg-void*)
         (pg-err! st "write-string expects a string")))
    ((= id 27) ; zero?
     (if (and (= (pg-len args) 1) (= (car (car args)) 0))
         (if (= (cdr (car args)) 0) *pg-true* *pg-false*)
         (pg-err! st "zero? expects an integer")))
    ((= id 28) ; length
     (if (= (pg-len args) 1)
         (let ((xs (pg-val->list (car args))))
           (if xs
               (cons 0 (pg-len xs))
               (pg-err! st "length expects a proper list")))
         (pg-err! st "length expects 1 argument")))
    ((= id 29) ; append
     (let loop ((lists args) (acc '()))
       (if (null? lists)
           (pg-list->val (pg-rev acc))
           (let ((xs (pg-val->list (car lists))))
             (if (not xs)
                 (pg-err! st "append expects proper lists")
                 (let iloop ((es xs) (cur acc))
                   (if (null? es)
                       (loop (cdr lists) cur)
                       (iloop (cdr es) (cons (car es) cur)))))))))
    ((= id 30) ; reverse
     (if (= (pg-len args) 1)
         (let ((xs (pg-val->list (car args))))
           (if xs
               (pg-list->val (pg-rev xs))
               (pg-err! st "reverse expects a proper list")))
         (pg-err! st "reverse expects 1 argument")))
    ((= id 31) ; map
     (if (= (pg-len args) 2)
         (let ((fn (car args))
               (xs (pg-val->list (cadr args))))
           (if (not xs)
               (pg-err! st "map expects a proper list")
               (let loop ((rs xs) (acc '()))
                 (if (null? rs)
                     (pg-list->val (pg-rev acc))
                     (let ((v (pg-apply st fn (list (car rs)))))
                       (if (pg-err? v)
                           v
                           (loop (cdr rs) (cons v acc))))))))
         (pg-err! st "map expects 2 arguments")))
    ((= id 32) ; filter
     (if (= (pg-len args) 2)
         (let ((pred (car args))
               (xs (pg-val->list (cadr args))))
           (if (not xs)
               (pg-err! st "filter expects a proper list")
               (let loop ((rs xs) (acc '()))
                 (if (null? rs)
                     (pg-list->val (pg-rev acc))
                     (let ((v (pg-apply st pred (list (car rs)))))
                       (cond
                         ((pg-err? v) v)
                         ((pg-truthy? v) (loop (cdr rs) (cons (car rs) acc)))
                         (else (loop (cdr rs) acc))))))))
         (pg-err! st "filter expects 2 arguments")))
    ((= id 33) ; fold-left
     (if (= (pg-len args) 3)
         (let ((fn (car args))
               (init (cadr args))
               (xs (pg-val->list (car (cdr (cdr args))))))
           (if (not xs)
               (pg-err! st "fold-left expects a proper list")
               (let loop ((rs xs) (acc init))
                 (if (null? rs)
                     acc
                     (let ((v (pg-apply st fn (list acc (car rs)))))
                       (if (pg-err? v)
                           v
                           (loop (cdr rs) v)))))))
         (pg-err! st "fold-left expects 3 arguments")))
    ((= id 34) ; abs
     (if (and (= (pg-len args) 1) (= (car (car args)) 0))
         (let ((n (cdr (car args))))
           (cons 0 (if (< n 0) (- 0 n) n)))
         (pg-err! st "abs expects an integer")))
    ((= id 35) ; even?
     (if (and (= (pg-len args) 1) (= (car (car args)) 0))
         (if (= (modulo (cdr (car args)) 2) 0) *pg-true* *pg-false*)
         (pg-err! st "even? expects an integer")))
    ((= id 36) ; odd?
     (if (and (= (pg-len args) 1) (= (car (car args)) 0))
         (if (not (= (modulo (cdr (car args)) 2) 0)) *pg-true* *pg-false*)
         (pg-err! st "odd? expects an integer")))
    (else (pg-err! st "unknown primitive"))))

(define (pg-make-root-env)
  (let ((env (pg-env-extend '() '())))
    (pg-env-define! env "+" (cons 8 1))
    (pg-env-define! env "-" (cons 8 2))
    (pg-env-define! env "*" (cons 8 3))
    (pg-env-define! env "/" (cons 8 4))
    (pg-env-define! env "quotient" (cons 8 4))
    (pg-env-define! env "modulo" (cons 8 5))
    (pg-env-define! env "=" (cons 8 6))
    (pg-env-define! env "<" (cons 8 7))
    (pg-env-define! env "<=" (cons 8 8))
    (pg-env-define! env ">" (cons 8 9))
    (pg-env-define! env ">=" (cons 8 10))
    (pg-env-define! env "not" (cons 8 11))
    (pg-env-define! env "eq?" (cons 8 12))
    (pg-env-define! env "equal?" (cons 8 13))
    (pg-env-define! env "cons" (cons 8 14))
    (pg-env-define! env "car" (cons 8 15))
    (pg-env-define! env "cdr" (cons 8 16))
    (pg-env-define! env "list" (cons 8 17))
    (pg-env-define! env "null?" (cons 8 18))
    (pg-env-define! env "pair?" (cons 8 19))
    (pg-env-define! env "integer?" (cons 8 20))
    (pg-env-define! env "number?" (cons 8 20))
    (pg-env-define! env "boolean?" (cons 8 21))
    (pg-env-define! env "string?" (cons 8 22))
    (pg-env-define! env "display" (cons 8 23))
    (pg-env-define! env "newline" (cons 8 24))
    (pg-env-define! env "write-char" (cons 8 25))
    (pg-env-define! env "write-string" (cons 8 26))
    (pg-env-define! env "zero?" (cons 8 27))
    (pg-env-define! env "length" (cons 8 28))
    (pg-env-define! env "append" (cons 8 29))
    (pg-env-define! env "reverse" (cons 8 30))
    (pg-env-define! env "map" (cons 8 31))
    (pg-env-define! env "filter" (cons 8 32))
    (pg-env-define! env "fold-left" (cons 8 33))
    (pg-env-define! env "abs" (cons 8 34))
    (pg-env-define! env "even?" (cons 8 35))
    (pg-env-define! env "odd?" (cons 8 36))
    env))

;; ---- Evaluator ----
(define (pg-make-closure params body env)
  (let ((c (make-vector 3 0)))
    (vector-set! c 0 params)
    (vector-set! c 1 body)
    (vector-set! c 2 env)
    (cons 7 c)))

(define (pg-extract-param-names param-vals)
  (let loop ((xs param-vals) (acc '()))
    (if (null? xs)
        (pg-rev acc)
        (if (= (car (car xs)) 1)
            (loop (cdr xs) (cons (cdr (car xs)) acc))
            #f))))

(define (pg-eval-seq st forms env)
  (if (null? forms)
      *pg-void*
      (let loop ((xs forms))
        (let ((v (pg-eval st (car xs) env)))
          (if (or (pg-err? v) (null? (cdr xs)))
              v
              (loop (cdr xs)))))))

(define (pg-eval-args st forms env)
  (let loop ((xs forms) (acc '()))
    (if (null? xs)
        (pg-rev acc)
        (let ((v (pg-eval st (car xs) env)))
          (if (pg-err? v)
              v
              (loop (cdr xs) (cons v acc)))))))

(define (pg-apply st fn args)
  (if (not (pg-step! st))
      (cons 10 (vector-ref st 6))
      (cond
        ((= (car fn) 8)
         (pg-apply-prim st (cdr fn) args))
        ((= (car fn) 7)
         (let* ((cv (cdr fn))
                (params (vector-ref cv 0))
                (body (vector-ref cv 1))
                (cenv (vector-ref cv 2)))
           (if (not (= (pg-len params) (pg-len args)))
               (pg-err! st "arity mismatch in procedure call")
               (let ((frame (let bloop ((ps params) (as args) (acc '()))
                              (if (null? ps) acc
                                  (bloop (cdr ps) (cdr as)
                                         (cons (cons (car ps) (car as)) acc))))))
                 (pg-eval-seq st body (pg-env-extend frame cenv))))))
        (else (pg-err! st "attempt to call non-procedure")))))

(define (pg-eval-cond st clauses env)
  (if (null? clauses)
      *pg-void*
      (let ((cl (pg-val->list (car clauses))))
        (if (or (not cl) (null? cl))
            (pg-err! st "malformed cond clause")
            (let ((test-expr (car cl))
                  (body (cdr cl)))
              (if (and (= (car test-expr) 1) (pg-str=? (cdr test-expr) "else"))
                  (pg-eval-seq st body env)
                  (let ((tv (pg-eval st test-expr env)))
                    (cond
                      ((pg-err? tv) tv)
                      ((pg-truthy? tv) (if (null? body) tv (pg-eval-seq st body env)))
                      (else (pg-eval-cond st (cdr clauses) env))))))))))

(define (pg-eval-let st args env)
  (if (null? args)
      (pg-err! st "malformed let")
      (let* ((named? (= (car (car args)) 1))
             (loop-name (if named? (cdr (car args)) #f))
             (bind-form (if named? (if (pair? (cdr args)) (cadr args) #f) (car args)))
             (body (if named? (if (pair? (cdr args)) (cdr (cdr args)) '()) (cdr args)))
             (binds (if bind-form (pg-val->list bind-form) #f)))
        (if (not binds)
            (pg-err! st "malformed let bindings")
            (let loop ((bs binds) (names '()) (vals '()))
              (if (null? bs)
                  (let ((pnames (pg-rev names))
                        (pvals (pg-rev vals)))
                    (if named?
                        (let* ((new-env (pg-env-extend '() env))
                               (clos (pg-make-closure pnames body new-env)))
                          (pg-env-define! new-env loop-name clos)
                          (pg-apply st clos pvals))
                        (let ((frame (let bloop ((ns pnames) (vs pvals) (acc '()))
                                       (if (null? ns) acc
                                           (bloop (cdr ns) (cdr vs)
                                                  (cons (cons (car ns) (car vs)) acc))))))
                          (pg-eval-seq st body (pg-env-extend frame env)))))
                  (let ((b (pg-val->list (car bs))))
                    (if (or (not b) (not (= (pg-len b) 2)) (not (= (car (car b)) 1)))
                        (pg-err! st "malformed let binding pair")
                        (let ((v (pg-eval st (cadr b) env)))
                          (if (pg-err? v)
                              v
                              (loop (cdr bs)
                                    (cons (cdr (car b)) names)
                                    (cons v vals))))))))))))

(define (pg-eval-let* st args env)
  (if (null? args)
      (pg-err! st "malformed let*")
      (let ((binds (pg-val->list (car args)))
            (body (cdr args)))
        (if (not binds)
            (pg-err! st "malformed let* bindings")
            (let loop ((bs binds) (cur-env env))
              (if (null? bs)
                  (pg-eval-seq st body cur-env)
                  (let ((b (pg-val->list (car bs))))
                    (if (or (not b) (not (= (pg-len b) 2)) (not (= (car (car b)) 1)))
                        (pg-err! st "malformed let* binding pair")
                        (let ((v (pg-eval st (cadr b) cur-env)))
                          (if (pg-err? v)
                              v
                              (loop (cdr bs)
                                    (pg-env-extend (list (cons (cdr (car b)) v)) cur-env))))))))))))

(define (pg-eval st expr env)
  (if (not (pg-step! st))
      (cons 10 (vector-ref st 6))
      (let ((tag (car expr)))
        (cond
          ((or (= tag 0) (= tag 2) (= tag 3) (= tag 4) (= tag 6) (= tag 7) (= tag 8) (= tag 9) (= tag 10))
           expr)
          ((= tag 1)
           (let ((cell (pg-env-lookup env (cdr expr))))
             (if cell
                 (cdr cell)
                 (pg-err! st "unbound variable"))))
          ((= tag 5)
           (let ((lst (pg-val->list expr)))
             (if (or (not lst) (null? lst))
                 (pg-err! st "invalid application")
                 (let ((head (car lst))
                       (args (cdr lst)))
                   (if (= (car head) 1)
                       (let ((kw (cdr head)))
                         (cond
                           ((pg-str=? kw "quote")
                            (if (= (pg-len args) 1) (car args) (pg-err! st "quote expects 1 arg")))
                           ((pg-str=? kw "if")
                            (let ((n (pg-len args)))
                              (if (or (< n 2) (> n 3))
                                  (pg-err! st "if expects 2 or 3 args")
                                  (let ((tv (pg-eval st (car args) env)))
                                    (cond
                                      ((pg-err? tv) tv)
                                      ((pg-truthy? tv) (pg-eval st (cadr args) env))
                                      ((= n 3) (pg-eval st (car (cdr (cdr args))) env))
                                      (else *pg-void*))))))
                           ((pg-str=? kw "cond") (pg-eval-cond st args env))
                           ((pg-str=? kw "begin") (pg-eval-seq st args env))
                           ((pg-str=? kw "let") (pg-eval-let st args env))
                           ((pg-str=? kw "let*") (pg-eval-let* st args env))
                           ((pg-str=? kw "and")
                            (if (null? args)
                                *pg-true*
                                (let aloop ((xs args))
                                  (let ((v (pg-eval st (car xs) env)))
                                    (cond
                                      ((pg-err? v) v)
                                      ((not (pg-truthy? v)) *pg-false*)
                                      ((null? (cdr xs)) v)
                                      (else (aloop (cdr xs))))))))
                           ((pg-str=? kw "or")
                            (if (null? args)
                                *pg-false*
                                (let oloop ((xs args))
                                  (let ((v (pg-eval st (car xs) env)))
                                    (cond
                                      ((pg-err? v) v)
                                      ((pg-truthy? v) v)
                                      ((null? (cdr xs)) *pg-false*)
                                      (else (oloop (cdr xs))))))))
                           ((pg-str=? kw "lambda")
                            (if (< (pg-len args) 2)
                                (pg-err! st "lambda expects params and body")
                                (let ((pl (pg-val->list (car args))))
                                  (if (not pl)
                                      (pg-err! st "invalid lambda params")
                                      (let ((pnames (pg-extract-param-names pl)))
                                        (if (not pnames)
                                            (pg-err! st "lambda param must be symbol")
                                            (pg-make-closure pnames (cdr args) env)))))))
                           ((pg-str=? kw "define")
                            (if (< (pg-len args) 2)
                                (pg-err! st "define expects target and value")
                                (let ((target (car args)))
                                  (cond
                                    ((= (car target) 1)
                                     (let ((v (pg-eval st (cadr args) env)))
                                       (if (pg-err? v)
                                           v
                                           (begin (pg-env-define! env (cdr target) v) *pg-void*))))
                                    ((= (car target) 5)
                                     (let ((sig (pg-val->list target)))
                                       (if (or (not sig) (null? sig) (not (= (car (car sig)) 1)))
                                           (pg-err! st "invalid define signature")
                                           (let ((pnames (pg-extract-param-names (cdr sig))))
                                             (if (not pnames)
                                                 (pg-err! st "define param must be symbol")
                                                 (begin
                                                   (pg-env-define! env (cdr (car sig))
                                                                   (pg-make-closure pnames (cdr args) env))
                                                   *pg-void*))))))
                                    (else (pg-err! st "invalid define target"))))))
                           ((pg-str=? kw "set!")
                            (if (and (= (pg-len args) 2) (= (car (car args)) 1))
                                (let ((cell (pg-env-lookup env (cdr (car args)))))
                                  (if (not cell)
                                      (pg-err! st "set! unbound variable")
                                      (let ((v (pg-eval st (cadr args) env)))
                                        (if (pg-err? v)
                                            v
                                            (begin (set-cdr! cell v) *pg-void*)))))
                                (pg-err! st "invalid set!")))
                           (else
                            (let ((fn (pg-eval st head env)))
                              (if (pg-err? fn)
                                  fn
                                  (let ((ev-args (pg-eval-args st args env)))
                                    (if (pg-err? ev-args)
                                        ev-args
                                        (pg-apply st fn ev-args))))))))
                       (let ((fn (pg-eval st head env)))
                         (if (pg-err? fn)
                             fn
                             (let ((ev-args (pg-eval-args st args env)))
                               (if (pg-err? ev-args)
                                   ev-args
                                   (pg-apply st fn ev-args))))))))))
          (else (pg-err! st "invalid expression"))))))

;; ---- Main Entrypoint ----
(let* ((inp (pg-read-all-stdin 8192))
       (st (pg-make-state (car inp) (cdr inp)))
       (env (pg-make-root-env)))
  (pg-parse-fuel-header! st)
  (vector-set! st 7 env)
  (let loop ((last *pg-void*))
    (let ((expr (pg-read-expr st)))
      (cond
        ((not expr)
         (write-char (integer->char 31))
         (if (= (vector-ref st 5) 1)
             (begin
               (write-string "Error: ")
               (write-string (vector-ref st 6))
               (flush-output-port)
               -1)
             (begin
               (if (not (= (car last) 9))
                   (pg-write-val last))
               (flush-output-port)
               (if (= (car last) 0) (cdr last) 0))))
        ((pg-err? expr)
         (write-char (integer->char 31))
         (write-string "Error: ")
         (write-string (cdr expr))
         (flush-output-port)
         -1)
        (else
         (let ((v (pg-eval st expr env)))
           (if (pg-err? v)
               (begin
                 (write-char (integer->char 31))
                 (write-string "Error: ")
                 (write-string (cdr v))
                 (flush-output-port)
                 -1)
               (loop v))))))))
