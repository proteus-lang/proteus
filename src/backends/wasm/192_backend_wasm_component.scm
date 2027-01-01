;;; =======================================================================
;;; Proteus Backend: Wasm Component Model (Preview 2 / WIT) Exporter
;;; Path: src/backends/wasm/192_backend_wasm_component.scm
;;; Conforms to DSN-33-14 & Issue #1336.
;;;
;;; Generates:
;;;   1. Deterministic .wit interface definition from export_abi.scm SSOT
;;;   2. Built-in WIT syntax/structure self-verifier (zero external tools)
;;;   3. SAST-WASM-001-IMPORT-LEAK 0-import core Wasm32 verifier (+ memory &
;;;      cabi_realloc export check)
;;;   4. Built-in pure-Scheme Component Model binary envelope encoder
;;;      (\x00asm\x0d\x00\x01\x00 wrapping core module section 0x01 + WIT
;;;      custom section)
;;;
;;; Kept strictly in BACKEND_MULTI_TOOLS_PASSES (+0 B on Wasm budgets).
;;; Proteus self-hosting Scheme subset: binary +/*, no first-class car/cdr.
;;; =======================================================================

(define *wc-max-name-len* 64)
(define *wc-max-core-size* 67108864) ;; 64 MiB CWE-400 upper bound

(define *wc-wit-keywords*
  '("use" "type" "resource" "func" "record" "enum" "flags" "variant"
    "union" "option" "result" "list" "tuple" "string" "bool"
    "u8" "u16" "u32" "u64" "s8" "s16" "s32" "s64" "f32" "f64" "char"
    "interface" "world" "package" "import" "export" "include"
    "with" "as" "from" "static" "own" "borrow" "future" "stream"
    "error-context"))

;;; -----------------------------------------------------------------------
;;; 1. Pure-Scheme String, Bytevector & LEB128 Helpers
;;; -----------------------------------------------------------------------

(define (%wc-char->str c)
  (let ((s (make-string 1)))
    (string-set! s 0 c)
    s))

(define (%wc-str-in-list? s xs)
  (let loop ((rs xs))
    (cond
      ((null? rs) #f)
      ((string=? s (car rs)) #t)
      (else (loop (cdr rs))))))

(define (%wc-join-strings sep xs)
  (cond
    ((null? xs) "")
    ((null? (cdr xs)) (car xs))
    (else
     (let loop ((rs (cdr xs)) (acc (car xs)))
       (if (null? rs)
           acc
           (loop (cdr rs) (string-append acc sep (car rs))))))))

(define (%wc-string->bv s)
  (let* ((len (string-length s))
         (out (make-bytevector len 0)))
    (let loop ((i 0))
      (if (>= i len)
          out
          (begin
            (bytevector-u8-set! out i (modulo (char->integer (string-ref s i)) 256))
            (loop (+ i 1)))))))

(define (%wc-bv->string bv start len)
  (let ((s (make-string len)))
    (let loop ((i 0))
      (if (>= i len)
          s
          (begin
            (string-set! s i (integer->char (bytevector-u8-ref bv (+ start i))))
            (loop (+ i 1)))))))

(define (%wc-bv-slice bv start len)
  (let ((out (make-bytevector len 0)))
    (let loop ((i 0))
      (if (>= i len)
          out
          (begin
            (bytevector-u8-set! out i (bytevector-u8-ref bv (+ start i)))
            (loop (+ i 1)))))))

(define (%wc-bv-copy-into! dst dst-off src src-off len)
  (let loop ((i 0))
    (if (>= i len)
        dst
        (begin
          (bytevector-u8-set! dst (+ dst-off i) (bytevector-u8-ref src (+ src-off i)))
          (loop (+ i 1))))))

(define (%wc-bv-concat bvs)
  (let ((total (let sum ((rs bvs) (acc 0))
                 (if (null? rs)
                     acc
                     (sum (cdr rs) (+ acc (bytevector-length (car rs))))))))
    (let ((out (make-bytevector total 0)))
      (let copy ((rs bvs) (pos 0))
        (if (null? rs)
            out
            (let* ((bv (car rs))
                   (n (bytevector-length bv)))
              (%wc-bv-copy-into! out pos bv 0 n)
              (copy (cdr rs) (+ pos n))))))))

(define (%wc-bytes->bv xs)
  (let* ((n (length xs))
         (out (make-bytevector n 0)))
    (let loop ((rs xs) (i 0))
      (if (null? rs)
          out
          (begin
            (bytevector-u8-set! out i (car rs))
            (loop (cdr rs) (+ i 1)))))))

(define (%wc-encode-uleb128 n)
  (if (<= n 0)
      (%wc-bytes->bv '(0))
      (let loop ((v n) (acc '()))
        (let ((low (modulo v 128))
              (rest (quotient v 128)))
          (if (= rest 0)
              (%wc-bytes->bv (reverse (cons low acc)))
              (loop rest (cons (+ low 128) acc)))))))

(define (%wc-read-uleb128 bv pos end)
  (let loop ((i pos) (mult 1) (val 0) (steps 0))
    (if (or (>= i end) (>= steps 5))
        (list 'err)
        (let* ((b (bytevector-u8-ref bv i))
               (low (remainder b 128))
               (nval (+ val (* low mult))))
          (if (< b 128)
              (list 'ok nval (+ i 1))
              (loop (+ i 1) (* mult 128) nval (+ steps 1)))))))

(define (%wc-read-name bv pos end)
  (let ((lr (%wc-read-uleb128 bv pos end)))
    (if (eq? (car lr) 'err)
        lr
        (let* ((nlen (cadr lr))
               (start (caddr lr))
               (after (+ start nlen)))
          (if (> after end)
              (list 'err)
              (list 'ok (%wc-bv->string bv start nlen) after))))))

(define (%wc-is-lower-alpha? c)
  (and (char>=? c #\a) (char<=? c #\z)))

(define (%wc-is-upper-alpha? c)
  (and (char>=? c #\A) (char<=? c #\Z)))

(define (%wc-is-digit? c)
  (and (char>=? c #\0) (char<=? c #\9)))

(define (%wc-to-lower c)
  (if (%wc-is-upper-alpha? c)
      (integer->char (+ (char->integer c) 32))
      c))

(define (%wc-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((let eq ((j 0))
               (if (= j nlen)
                   #t
                   (and (char=? (string-ref hay (+ i j)) (string-ref needle j))
                        (eq (+ j 1)))))
             #t)
            (else (loop (+ i 1))))))))

(define (%wc-str-index-char s ch start)
  (let ((len (string-length s)))
    (let loop ((i start))
      (cond
        ((>= i len) #f)
        ((char=? (string-ref s i) ch) i)
        (else (loop (+ i 1)))))))

(define (%wc-all-digits? s)
  (let ((len (string-length s)))
    (and (> len 0)
         (let loop ((i 0))
           (if (>= i len)
               #t
               (and (%wc-is-digit? (string-ref s i))
                    (loop (+ i 1))))))))

;;; -----------------------------------------------------------------------
;;; 2. CWE-20 / CWE-22 / CWE-94 Validators & WIT Kebab-Case Normalization
;;; -----------------------------------------------------------------------

(define (%wc-valid-kebab-segment? s)
  (let ((len (string-length s)))
    (and (> len 0)
         (<= len *wc-max-name-len*)
         (%wc-is-lower-alpha? (string-ref s 0))
         (not (char=? (string-ref s (- len 1)) #\-))
         (let loop ((i 0) (prev-dash? #f))
           (if (>= i len)
               #t
               (let ((c (string-ref s i)))
                 (cond
                   ((or (%wc-is-lower-alpha? c) (%wc-is-digit? c))
                    (loop (+ i 1) #f))
                   ((and (char=? c #\-) (not prev-dash?))
                    (loop (+ i 1) #t))
                   (else #f))))))))

(define (%wc-valid-semver? s)
  (let ((d1 (%wc-str-index-char s #\. 0)))
    (if (not d1)
        #f
        (let ((d2 (%wc-str-index-char s #\. (+ d1 1))))
          (if (not d2)
              #f
              (let ((d3 (%wc-str-index-char s #\. (+ d2 1))))
                (and (not d3)
                     (%wc-all-digits? (substring s 0 d1))
                     (%wc-all-digits? (substring s (+ d1 1) d2))
                     (%wc-all-digits? (substring s (+ d2 1) (string-length s))))))))))

(define (wasm-component-valid-package? pkg)
  (if (not (string? pkg))
      #f
      (let ((len (string-length pkg)))
        (and (> len 0)
             (<= len 160)
             (not (%wc-str-contains? pkg ".."))
             (let loop ((i 0))
               (if (>= i len)
                   #t
                   (let ((c (string-ref pkg i)))
                     (if (or (%wc-is-lower-alpha? c)
                             (%wc-is-digit? c)
                             (char=? c #\-)
                             (char=? c #\:)
                             (char=? c #\@)
                             (char=? c #\.))
                         (loop (+ i 1))
                         #f))))
             (let ((colon (%wc-str-index-char pkg #\: 0)))
               (if (or (not colon) (%wc-str-index-char pkg #\: (+ colon 1)))
                   #f
                   (let* ((ns (substring pkg 0 colon))
                          (rest (substring pkg (+ colon 1) len))
                          (at (%wc-str-index-char rest #\@ 0)))
                     (if at
                         (if (%wc-str-index-char rest #\@ (+ at 1))
                             #f
                             (let ((name (substring rest 0 at))
                                   (ver (substring rest (+ at 1) (string-length rest))))
                               (and (%wc-valid-kebab-segment? ns)
                                    (%wc-valid-kebab-segment? name)
                                    (%wc-valid-semver? ver))))
                         (and (%wc-valid-kebab-segment? ns)
                              (%wc-valid-kebab-segment? rest))))))))))

(define (wasm-component-kebab-ident s)
  (let* ((raw (cond ((symbol? s) (symbol->raw-name s))
                    ((string? s) s)
                    (else "")))
         (len (string-length raw))
         (collapsed
          (let loop ((i 0) (acc "") (prev-dash? #t))
            (if (>= i len)
                acc
                (let ((c (%wc-to-lower (string-ref raw i))))
                  (cond
                    ((or (%wc-is-lower-alpha? c) (%wc-is-digit? c))
                     (loop (+ i 1) (string-append acc (%wc-char->str c)) #f))
                    ((or (char=? c #\_) (char=? c #\-))
                     (if prev-dash?
                         (loop (+ i 1) acc #t)
                         (loop (+ i 1) (string-append acc "-") #t)))
                    (else
                     (if prev-dash?
                         (loop (+ i 1) acc #t)
                         (loop (+ i 1) (string-append acc "-") #t)))))))))
    (let* ((trimmed
            (let ((n (string-length collapsed)))
              (if (and (> n 0) (char=? (string-ref collapsed (- n 1)) #\-))
                  (substring collapsed 0 (- n 1))
                  collapsed)))
           (non-empty (if (= (string-length trimmed) 0) "item" trimmed))
           (alpha-start (if (%wc-is-lower-alpha? (string-ref non-empty 0))
                            non-empty
                            (string-append "p-" non-empty))))
      (if (%wc-str-in-list? alpha-start *wc-wit-keywords*)
          (string-append "x-" alpha-start)
          alpha-start))))

(define (wasm-component-default-package mod-name)
  (string-append "proteus:" (wasm-component-kebab-ident mod-name) "@0.1.0"))

(define (wasm-component-validate-specs! mod-name wit-pkg specs)
  (cond
    ((not (export-abi-valid-raw-ident? mod-name))
     (list 'err (string-append "proteus: error: invalid module identifier for --target=wasm-component (CWE-20): "
                               (if (string? mod-name) mod-name "<invalid>"))))
    ((not (wasm-component-valid-package? wit-pkg))
     (list 'err (string-append "proteus: error: invalid --wit-package (CWE-20/CWE-94): "
                               (if (string? wit-pkg) wit-pkg "<invalid>"))))
    ((not (pair? specs))
     (list 'err "proteus: error: --target=wasm-component requires at least one (define-export ...) declaration"))
    (else
     (let loop ((xs specs) (seen-fns '()))
       (if (null? xs)
           (list 'ok)
           (let* ((sp (car xs))
                  (fn-sym (car sp))
                  (params (cadr sp)))
             (cond
               ((not (export-abi-valid-raw-ident? fn-sym))
                (list 'err (string-append "proteus: error: invalid export function name for WIT (CWE-20): "
                                          (if (symbol? fn-sym) (symbol->raw-name fn-sym) "<invalid>"))))
               (else
                (let ((kfn (wasm-component-kebab-ident fn-sym)))
                  (if (%wc-str-in-list? kfn seen-fns)
                      (list 'err (string-append "proteus: error: WIT function name collision after kebab-case normalization: " kfn))
                      (let ploop ((ps params) (seen-ps '()))
                        (if (null? ps)
                            (loop (cdr xs) (cons kfn seen-fns))
                            (let* ((p (car ps))
                                   (pname (car p))
                                   (kp (wasm-component-kebab-ident pname)))
                              (cond
                                ((not (export-abi-valid-raw-ident? pname))
                                 (list 'err (string-append "proteus: error: invalid parameter name for WIT (CWE-20): "
                                                           (if (symbol? pname) (symbol->raw-name pname) "<invalid>"))))
                                ((%wc-str-in-list? kp seen-ps)
                                 (list 'err (string-append "proteus: error: WIT parameter collision after kebab-case normalization: "
                                                           kfn "." kp)))
                                (else
                                 (ploop (cdr ps) (cons kp seen-ps)))))))))))))))))

;;; -----------------------------------------------------------------------
;;; 3. WIT Emitter (Export ABI SSOT -> Deterministic WIT)
;;; -----------------------------------------------------------------------

(define (%wc-abi-type->wit ty)
  (cond
    ((eq? ty 'i64) "s64")
    ((eq? ty 'i32) "s32")
    ((eq? ty 'f64) "f64")
    ((eq? ty 'bool) "bool")
    ((or (eq? ty 'bytes) (eq? ty 'bytes-slice) (eq? ty 'bytes-out)) "list<u8>")
    ((eq? ty 'string) "string")
    ((eq? ty 'status-i32) "result<list<u8>, export-error>")
    (else "s64")))

(define (%wc-spec-has-bytes-out? params)
  (let loop ((ps params))
    (cond
      ((null? ps) #f)
      ((eq? (cadar ps) 'bytes-out) #t)
      (else (loop (cdr ps))))))

(define (%wc-emit-fn-sig sp)
  (let* ((fn-sym (car sp))
         (params (cadr sp))
         (rt (caddr sp))
         (kfn (wasm-component-kebab-ident fn-sym))
         (has-out? (%wc-spec-has-bytes-out? params))
         (in-params
          (let loop ((ps params) (acc '()))
            (if (null? ps)
                (reverse acc)
                (let* ((p (car ps))
                       (pname (car p))
                       (pty (cadr p)))
                  (if (eq? pty 'bytes-out)
                      (loop (cdr ps) acc)
                      (loop (cdr ps)
                            (cons (string-append (wasm-component-kebab-ident pname)
                                                 ": "
                                                 (%wc-abi-type->wit pty))
                                  acc)))))))
         (ret-wit (cond
                    ((or has-out? (eq? rt 'status-i32))
                     "result<list<u8>, export-error>")
                    ((eq? rt 'bytes)
                     "result<list<u8>, export-error>")
                    (else
                     (string-append "result<" (%wc-abi-type->wit rt) ", export-error>")))))
    (string-append "  " kfn ": func(" (%wc-join-strings ", " in-params) ") -> " ret-wit ";\n")))

(define (emit-wasm-component-wit-string mod-name wit-pkg specs)
  (let* ((iface (wasm-component-kebab-ident mod-name))
         (world (string-append iface "-world"))
         (fn-lines
          (let loop ((xs specs) (acc ""))
            (if (null? xs)
                acc
                (loop (cdr xs) (string-append acc (%wc-emit-fn-sig (car xs))))))))
    (string-append
     "package " wit-pkg ";\n\n"
     "interface " iface " {\n"
     "  enum export-error {\n"
     "    fuel-exhausted,\n"
     "    invalid-arg,\n"
     "    internal-error,\n"
     "  }\n\n"
     fn-lines
     "}\n\n"
     "world " world " {\n"
     "  export " iface ";\n"
     "}\n")))

;;; -----------------------------------------------------------------------
;;; 4. Built-in WIT Syntax & Structure Self-Verifier
;;; -----------------------------------------------------------------------

(define (%wc-balanced-delims? s)
  (let ((len (string-length s)))
    (let loop ((i 0) (braces 0) (parens 0) (angles 0))
      (if (>= i len)
          (and (= braces 0) (= parens 0) (= angles 0))
          (let ((c (string-ref s i)))
            (cond
              ((char=? c #\{) (loop (+ i 1) (+ braces 1) parens angles))
              ((char=? c #\})
               (if (<= braces 0) #f (loop (+ i 1) (- braces 1) parens angles)))
              ((char=? c #\() (loop (+ i 1) braces (+ parens 1) angles))
              ((char=? c #\))
               (if (<= parens 0) #f (loop (+ i 1) braces (- parens 1) angles)))
              ((char=? c #\<) (loop (+ i 1) braces parens (+ angles 1)))
              ((char=? c #\>)
               (if (and (> i 0) (char=? (string-ref s (- i 1)) #\-))
                   (loop (+ i 1) braces parens angles)
                   (if (<= angles 0) #f (loop (+ i 1) braces parens (- angles 1)))))
              (else (loop (+ i 1) braces parens angles))))))))

(define (%wc-extract-wit-fn-names s)
  ;; Extracts "<name>" from lines matching "  <name>: func("
  (let ((len (string-length s)))
    (let line-loop ((pos 0) (acc '()))
      (if (>= pos len)
          (reverse acc)
          (let* ((nl (%wc-str-index-char s #\newline pos))
                 (end (if nl nl len))
                 (line (substring s pos end))
                 (next-pos (if nl (+ nl 1) len)))
            (if (and (>= (string-length line) 8)
                     (char=? (string-ref line 0) #\space)
                     (char=? (string-ref line 1) #\space)
                     (%wc-str-contains? line ": func("))
                (let ((col (%wc-str-index-char line #\: 2)))
                  (if col
                      (line-loop next-pos (cons (substring line 2 col) acc))
                      (line-loop next-pos acc)))
                (line-loop next-pos acc)))))))

(define (wasm-component-verify-wit wit-str)
  (cond
    ((not (string? wit-str))
     (cons #f "WIT verifier: input is not a string"))
    ((not (%wc-balanced-delims? wit-str))
     (cons #f "WIT verifier: unbalanced delimiters ({}, (), or <>)"))
    ((not (%wc-str-contains? wit-str "package "))
     (cons #f "WIT verifier: missing 'package' header"))
    ((not (%wc-str-contains? wit-str "interface "))
     (cons #f "WIT verifier: missing 'interface' block"))
    ((not (%wc-str-contains? wit-str "world "))
     (cons #f "WIT verifier: missing 'world' block"))
    ((not (%wc-str-contains? wit-str "export "))
     (cons #f "WIT verifier: missing 'export' declaration in world"))
    ((or (%wc-str-contains? wit-str ";\n;")
         (%wc-str-contains? wit-str (%wc-char->str (integer->char 0))))
     (cons #f "WIT verifier: invalid control character or empty statement"))
    (else
     (let ((fns (%wc-extract-wit-fn-names wit-str)))
       (if (null? fns)
           (cons #f "WIT verifier: interface declares zero functions")
           (let dup-loop ((xs fns) (seen '()))
             (cond
               ((null? xs) (cons #t '()))
               ((%wc-str-in-list? (car xs) seen)
                (cons #f (string-append "WIT verifier: duplicate function declaration: " (car xs))))
               (else
                (dup-loop (cdr xs) (cons (car xs) seen))))))))))

;;; -----------------------------------------------------------------------
;;; 5. Core Wasm32 0-Import Verifier (SAST-WASM-001-IMPORT-LEAK)
;;; -----------------------------------------------------------------------

(define (%wc-is-core-wasm32? bv)
  (and (bytevector? bv)
       (>= (bytevector-length bv) 8)
       (= (bytevector-u8-ref bv 0) 0)
       (= (bytevector-u8-ref bv 1) 97)
       (= (bytevector-u8-ref bv 2) 115)
       (= (bytevector-u8-ref bv 3) 109)
       (= (bytevector-u8-ref bv 4) 1)
       (= (bytevector-u8-ref bv 5) 0)
       (= (bytevector-u8-ref bv 6) 0)
       (= (bytevector-u8-ref bv 7) 0)))

(define (%wc-parse-export-names bv start end)
  (let ((cr (%wc-read-uleb128 bv start end)))
    (if (eq? (car cr) 'err)
        '()
        (let loop ((rem (cadr cr)) (pos (caddr cr)) (acc '()))
          (if (or (<= rem 0) (>= pos end))
              acc
              (let ((nmr (%wc-read-name bv pos end)))
                (if (or (eq? (car nmr) 'err) (>= (caddr nmr) end))
                    acc
                    (let* ((after-kind (+ (caddr nmr) 1))
                           (ir (%wc-read-uleb128 bv after-kind end)))
                      (if (eq? (car ir) 'err)
                          acc
                          (loop (- rem 1) (caddr ir) (cons (cadr nmr) acc)))))))))))

(define (wasm-component-verify-zero-imports core-bv)
  (cond
    ((not (%wc-is-core-wasm32? core-bv))
     (cons #f "SAST-WASM-001-IMPORT-LEAK: invalid core Wasm32 magic/version header"))
    ((> (bytevector-length core-bv) *wc-max-core-size*)
     (cons #f "CWE-400: core Wasm32 module exceeds 64 MiB limit"))
    (else
     (let ((len (bytevector-length core-bv)))
       (let loop ((pos 8) (exports '()) (import-err #f))
         (cond
           (import-err (cons #f import-err))
           ((>= pos len)
            (cond
              ((not (%wc-str-in-list? "memory" exports))
               (cons #f "WASM-COMPONENT-001: core module missing required 'memory' export"))
              ((not (%wc-str-in-list? "cabi_realloc" exports))
               (cons #f "WASM-COMPONENT-002: core module missing required 'cabi_realloc' export"))
              (else (cons #t exports))))
           (else
            (let* ((sec-id (bytevector-u8-ref core-bv pos))
                   (sr (%wc-read-uleb128 core-bv (+ pos 1) len)))
              (if (eq? (car sr) 'err)
                  (cons #f "SAST-WASM-001-IMPORT-LEAK: malformed Wasm32 section length")
                  (let* ((sec-size (cadr sr))
                         (sec-start (caddr sr))
                         (sec-end (+ sec-start sec-size)))
                    (if (> sec-end len)
                        (cons #f "SAST-WASM-001-IMPORT-LEAK: truncated Wasm32 section")
                        (cond
                          ((= sec-id 2) ;; Import section
                           (let ((cr (%wc-read-uleb128 core-bv sec-start sec-end)))
                             (if (or (eq? (car cr) 'err) (> (cadr cr) 0))
                                 (loop sec-end exports
                                       (string-append "SAST-WASM-001-IMPORT-LEAK: core Wasm32 module contains forbidden host imports (count="
                                                      (if (eq? (car cr) 'err) "invalid" (number->string (cadr cr)))
                                                      ")"))
                                 (loop sec-end exports #f))))
                          ((= sec-id 7) ;; Export section
                           (loop sec-end (%wc-parse-export-names core-bv sec-start sec-end) #f))
                          (else
                           (loop sec-end exports #f))))))))))))))

;;; -----------------------------------------------------------------------
;;; 6. Built-in Pure-Scheme Component Model Binary Envelope Encoder
;;; -----------------------------------------------------------------------
;;; Format:
;;;   Header:  \x00asm\x0d\x00\x01\x00  (Component Model v1, layer 0x0d)
;;;   Sec 0x01 (Core Module): uleb128(len(core-bv)) || core-bv
;;;   Sec 0x00 (Custom):      "proteus-wit" || utf8(wit-str)

(define (%wc-make-custom-section name payload-bv)
  (let* ((name-bv (%wc-string->bv name))
         (name-len-bv (%wc-encode-uleb128 (bytevector-length name-bv)))
         (body (%wc-bv-concat (list name-len-bv name-bv payload-bv))))
    (%wc-bv-concat (list (%wc-bytes->bv '(0))
                         (%wc-encode-uleb128 (bytevector-length body))
                         body))))

(define (wasm-component-encode-binary core-bv wit-str)
  (let ((imp-check (wasm-component-verify-zero-imports core-bv)))
    (if (not (car imp-check))
        imp-check
        (let ((wit-check (wasm-component-verify-wit wit-str)))
          (if (not (car wit-check))
              wit-check
              (let* ((header (%wc-bytes->bv '(#x00 #x61 #x73 #x6D #x0D #x00 #x01 #x00)))
                     (core-sec (%wc-bv-concat
                                (list (%wc-bytes->bv '(1))
                                      (%wc-encode-uleb128 (bytevector-length core-bv))
                                      core-bv)))
                     (wit-sec (%wc-make-custom-section "proteus-wit" (%wc-string->bv wit-str))))
                (cons #t (%wc-bv-concat (list header core-sec wit-sec)))))))))

(define (wasm-component-is-binary? bv)
  (and (bytevector? bv)
       (>= (bytevector-length bv) 8)
       (= (bytevector-u8-ref bv 0) #x00)
       (= (bytevector-u8-ref bv 1) #x61)
       (= (bytevector-u8-ref bv 2) #x73)
       (= (bytevector-u8-ref bv 3) #x6D)
       (= (bytevector-u8-ref bv 4) #x0D)
       (= (bytevector-u8-ref bv 5) #x00)
       (= (bytevector-u8-ref bv 6) #x01)
       (= (bytevector-u8-ref bv 7) #x00)))

(define (wasm-component-extract-core-module comp-bv)
  (if (not (wasm-component-is-binary? comp-bv))
      #f
      (let ((len (bytevector-length comp-bv)))
        (let loop ((pos 8))
          (if (>= pos len)
              #f
              (let* ((sec-id (bytevector-u8-ref comp-bv pos))
                     (sr (%wc-read-uleb128 comp-bv (+ pos 1) len)))
                (if (eq? (car sr) 'err)
                    #f
                    (let* ((sec-size (cadr sr))
                           (sec-start (caddr sr))
                           (sec-end (+ sec-start sec-size)))
                      (if (> sec-end len)
                          #f
                          (if (= sec-id 1)
                              (%wc-bv-slice comp-bv sec-start sec-size)
                              (loop sec-end)))))))))))
