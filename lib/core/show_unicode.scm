;;; =======================================================================
;;; Proteus Standard Library: SRFI 159 / (scheme show unicode)
;;; Conforms to R7RS-large Tangerine Edition & SRFI 159 (2 unicode identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §6.13 Combinator Formatting: Unicode Terminal Width

(define (%show-unicode-cp-width cp ambig-wide?)
  (cond
    ;; Control chars, DEL
    ((or (< cp 32) (= cp 127) (and (>= cp #x0080) (<= cp #x009F))) 0)
    ;; Zero-width & combining marks
    ((or (and (>= cp #x0300) (<= cp #x036F))
         (and (>= cp #x0483) (<= cp #x0489))
         (and (>= cp #x0591) (<= cp #x05BD))
         (and (>= cp #x064B) (<= cp #x065F))
         (and (>= cp #x1AB0) (<= cp #x1AFF))
         (and (>= cp #x1DC0) (<= cp #x1DFF))
         (and (>= cp #x200B) (<= cp #x200F))
         (and (>= cp #x202A) (<= cp #x202E))
         (and (>= cp #x20D0) (<= cp #x20FF))
         (and (>= cp #xFE00) (<= cp #xFE0F))
         (and (>= cp #xFE20) (<= cp #xFE2F))
         (= cp #xFEFF))
     0)
    ;; East Asian Wide & Fullwidth (Hangul Jamo, CJK, Hiragana/Katakana, Fullwidth, Emoji)
    ((or (and (>= cp #x1100) (<= cp #x115F))
         (= cp #x2329)
         (= cp #x232A)
         (and (>= cp #x2E80) (<= cp #x303E))
         (and (>= cp #x3040) (<= cp #xA4CF))
         (and (>= cp #xAC00) (<= cp #xD7A3))
         (and (>= cp #xF900) (<= cp #xFAFF))
         (and (>= cp #xFE10) (<= cp #xFE19))
         (and (>= cp #xFE30) (<= cp #xFE6F))
         (and (>= cp #xFF01) (<= cp #xFF60))
         (and (>= cp #xFFE0) (<= cp #xFFE6))
         (and (>= cp #x1F300) (<= cp #x1FAFF))
         (and (>= cp #x20000) (<= cp #x3FFFD)))
     2)
    ;; Basic ambiguous ranges when ambiguous-is-wide? is enabled
    ((and ambig-wide?
          (or (and (>= cp #x0391) (<= cp #x03C9))
              (and (>= cp #x2010) (<= cp #x2027))
              (and (>= cp #x2150) (<= cp #x26FF))))
     2)
    (else 1)))

(define (unicode-terminal-width str . opts)
  (if (not (string? str))
      (error "unicode-terminal-width: expected string" str))
  (let* ((start (if (pair? opts) (car opts) 0))
         (rest1 (if (pair? opts) (cdr opts) '()))
         (end-char (if (pair? rest1) (car rest1) #f))
         (rest2 (if (pair? rest1) (cdr rest1) '()))
         (ambig? (if (pair? rest2) (car rest2) #f))
         (blen (string-length str)))
    (let loop ((i 0) (cp-idx 0) (acc 0))
      (if (>= i blen)
          acc
          (let* ((dec (%utf8-decode-at str i blen))
                 (cp (car dec))
                 (nxt (cdr dec)))
            (if (and end-char (>= cp-idx end-char))
                acc
                (loop nxt
                      (+ cp-idx 1)
                      (if (>= cp-idx start)
                          (+ acc (%show-unicode-cp-width cp ambig?))
                          acc))))))))

(define (as-unicode . fmts)
  (fn (ambiguous-is-wide?)
    (let ((wfn (lambda (s) (unicode-terminal-width s 0 #f ambiguous-is-wide?))))
      (with ((string-width wfn))
        (each-in-list fmts)))))
