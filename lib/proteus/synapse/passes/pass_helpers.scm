;;; =======================================================================
;;; Synapse Concurrency Library: Shared Pass String Helpers
;;; Path: lib/proteus/synapse/passes/pass_helpers.scm
;;; =======================================================================

(define (%str-starts-with? prefix str)
  (let ((plen (string-length prefix))
        (slen (string-length str)))
    (if (> plen slen)
        #f
        (let loop ((i 0))
          (if (< i plen)
              (if (char=? (string-ref prefix i) (string-ref str i))
                  (loop (+ i 1))
                  #f)
              #t)))))

(define (%str-ends-with? suffix str)
  (let ((suflen (string-length suffix))
        (slen (string-length str)))
    (if (> suflen slen)
        #f
        (let ((offset (- slen suflen)))
          (let loop ((i 0))
            (if (< i suflen)
                (if (char=? (string-ref suffix i) (string-ref str (+ offset i)))
                    (loop (+ i 1))
                    #f)
                #t))))))

;; Shared linear-type predicates (canonical SSOT for split_planes & check_affine, #1139)
(define (linear-type? ty)
  (memq ty '(channel
             spsc-channel
             bounded-channel
             linear
             linear-resource
             channel-pair)))

(define (linear-constructor-op? op)
  (memq op '(make-channel
             make-spsc-channel
             make-bounded-channel
             make-channel-internal
             make-channel-pair
             channel-pair)))
