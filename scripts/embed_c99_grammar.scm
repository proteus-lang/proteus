;;; =======================================================================
;;; Embed src/peg/grammars/c99.peg into a deterministic Proteus Scheme module
;;; Migrated from scripts/embed_c99_grammar.py (Issue #1106 / #932)
;;; =======================================================================

(define *max-input-chars* 5242880) ; 5 MiB CWE-400 limit

(define (fail-exit msg)
  (display "Error: " (current-error-port))
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 1))

;; CWE-22 path safety check: reject empty, NUL bytes, or '..' traversal components
(define (safe-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (let ((n (string-length path)))
         (let loop ((i 0))
           (cond
             ((>= i n) #t)
             ((= (char->integer (string-ref path i)) 0) #f)
             (else (loop (+ i 1))))))
       (let ((n (string-length path)))
         (let seg-loop ((i 0))
           (if (>= i n)
               #t
               (let ((slash
                      (let find-slash ((j i))
                        (cond
                          ((>= j n) j)
                          ((or (char=? (string-ref path j) #\/)
                               (char=? (string-ref path j) #\\)) j)
                          (else (find-slash (+ j 1)))))))
                 (let ((seg (substring path i slash)))
                   (if (string=? seg "..")
                       #f
                       (seg-loop (+ slash 1))))))))))

(define (%ecg-concat-rev-chunks rev-chunks)
  (let loop ((xs rev-chunks) (acc ""))
    (if (null? xs)
        acc
        (loop (cdr xs) (string-append (car xs) acc)))))

(define (read-file-bounded path max-chars)
  (if (not (file-exists? path))
      (fail-exit (string-append "Input file not found: " path)))
  (let ((p (open-input-file path)))
    (let loop ((chunks '()) (buf '()) (buf-len 0) (total 0))
      (let ((ch (read-char p)))
        (cond
          ((eof-object? ch)
           (close-input-port p)
           (let ((tail (list->string (reverse buf))))
             (%ecg-concat-rev-chunks (cons tail chunks))))
          ((>= total max-chars)
           (close-input-port p)
           (fail-exit (string-append "Input exceeds size limit (CWE-400): " path)))
          (else
           (let ((next-buf (cons ch buf))
                 (next-len (+ buf-len 1)))
             (if (>= next-len 4096)
                 (loop (cons (list->string (reverse next-buf)) chunks) '() 0 (+ total 1))
                 (loop chunks next-buf next-len (+ total 1))))))))))

(define (read-file-if-exists path max-chars)
  (if (not (file-exists? path))
      #f
      (read-file-bounded path max-chars)))

(define (escape-scheme-string text)
  (let ((n (string-length text)))
    (let loop ((i 0) (chunks '()) (buf '()) (buf-len 0))
      (if (>= i n)
          (let ((tail (list->string (reverse buf))))
            (%ecg-concat-rev-chunks (cons tail chunks)))
          (let* ((ch (string-ref text i))
                 (rev-added
                  (cond
                    ((char=? ch #\\) '(#\\ #\\))
                    ((char=? ch #\") '(#\" #\\))
                    ((char=? ch #\newline) '(#\n #\\))
                    ((char=? ch #\return) '(#\r #\\))
                    ((char=? ch #\tab) '(#\t #\\))
                    (else (list ch))))
                 (next-buf (append rev-added buf))
                 (next-len (+ buf-len (length rev-added))))
            (if (>= next-len 4096)
                (loop (+ i 1) (cons (list->string (reverse next-buf)) chunks) '() 0)
                (loop (+ i 1) chunks next-buf next-len)))))))

(define (parse-args raw-args)
  (let ((args (if (and (pair? raw-args) (string=? (car raw-args) "--"))
                  (cdr raw-args)
                  raw-args)))
    (let loop ((xs args)
               (in-path "src/peg/grammars/c99.peg")
               (out-path "build/c99_grammar_embedded.scm"))
      (if (null? xs)
          (list in-path out-path)
          (let ((a (car xs)))
            (cond
              ((or (string=? a "-h") (string=? a "--help"))
               (display "Usage: embed_c99_grammar.scm [--input PATH] [--output PATH]\n")
               (exit 0))
              ((string=? a "--input")
               (if (null? (cdr xs))
                   (fail-exit "--input requires a value")
                   (loop (cddr xs) (cadr xs) out-path)))
              ((string=? a "--output")
               (if (null? (cdr xs))
                   (fail-exit "--output requires a value")
                   (loop (cddr xs) in-path (cadr xs))))
              (else
               (fail-exit (string-append "Unknown argument: " a)))))))))

(define (main)
  (let* ((parsed (parse-args (cdr (command-line))))
         (input-path (car parsed))
         (output-path (cadr parsed)))
    (if (not (safe-path? input-path))
        (fail-exit (string-append "Unsafe input path (CWE-22): " input-path)))
    (if (not (safe-path? output-path))
        (fail-exit (string-append "Unsafe output path (CWE-22): " output-path)))
    (let* ((grammar-text (read-file-bounded input-path *max-input-chars*))
           (escaped (escape-scheme-string grammar-text))
           (content (string-append
                     ";;; Auto-generated by scripts/embed_c99_grammar.scm — DO NOT EDIT\n"
                     "(c99-register-embedded-grammar! \"" escaped "\")\n"))
           (existing (read-file-if-exists output-path *max-input-chars*)))
      (if (and existing (string=? existing content))
          (exit 0)
          (begin
            (if (file-exists? output-path)
                (delete-file output-path))
            (let ((out (open-output-file output-path)))
              (display content out)
              (close-output-port out))
            (exit 0))))))

(main)
