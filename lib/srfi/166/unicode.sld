;;; =======================================================================
;;; SRFI Standard Library: (srfi 166 unicode)
;;; Re-exports SRFI 159 unicode
;;; =======================================================================

(define-library (srfi 166 unicode)
  (export
    as-unicode
    unicode-terminal-width)
  (import (srfi 159 unicode))
  (begin))
