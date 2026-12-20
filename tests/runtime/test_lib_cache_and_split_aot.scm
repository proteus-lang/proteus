;;; =======================================================================
;;; Proteus Per-Library .ubc/.ucng Cache Smoke Test (Issue #1150)
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (proteus net tcp)
        (proteus net http))

(let ((resp (http-text 200 "hello-1150")))
  (display (utf8->string (vector-ref resp 2)))
  (newline))
