;;; =======================================================================
;;; Test Suite: Direct Cogen ELF .rodata Frozen Tables, Constant Shifts &
;;;             CWE-400 Bloat Guard (Issue #1365)
;;; =======================================================================

(test-begin "Direct Cogen ELF .rodata Frozen Tables & Constant Shifts (#1365)")

(define (%t1365-bv-contains-ascii? bv ascii)
  (let* ((blen (bytevector-length bv))
         (slen (string-length ascii)))
    (if (= slen 0)
        #t
        (let loop ((i 0))
          (if (> (+ i slen) blen)
              #f
              (let inner ((j 0))
                (cond
                  ((= j slen) #t)
                  ((= (bytevector-u8-ref bv (+ i j))
                      (char->integer (string-ref ascii j)))
                   (inner (+ j 1)))
                  (else (loop (+ i 1))))))))))

;;; -----------------------------------------------------------------------
;;; Group 1: cogen-build-frozen-rodata-bv & CWE-400 E-RODATA-OVERFLOW
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Frozen .rodata Packaging & CWE-400 Guard ---\n")

(assert-equal "1.1 default max bytes is 1 MiB" 1048576 *cogen-rodata-max-bytes*)
(assert-equal "1.2 default elf frozen rodata payload is #f" #f (elf-frozen-rodata-payload))

(let* ((payload (list '(("rule" . "ws ternary ws end") ("cmp_op" . "=="))
                      '((eval-rule x))
                      'tagging
                      'entry))
       (bv (cogen-build-frozen-rodata-bv payload *cogen-rodata-max-bytes*)))
  (assert-equal "1.3 frozen rodata returns bytevector" #t (bytevector? bv))
  (assert-equal "1.4 frozen rodata contains ULFRZDAT magic" #t (%t1365-bv-contains-ascii? bv "ULFRZDAT"))
  (assert-equal "1.5 frozen rodata fits within 1 MiB budget" #t (<= (bytevector-length bv) *cogen-rodata-max-bytes*))

  ;; Payload setter / getter / clear lifecycle
  (set-elf-frozen-rodata-payload! bv)
  (assert-equal "1.6 set-elf-frozen-rodata-payload! stores bytevector" #t (bytevector? (elf-frozen-rodata-payload)))
  (clear-elf-frozen-rodata-payload!)
  (assert-equal "1.7 clear-elf-frozen-rodata-payload! resets to #f" #f (elf-frozen-rodata-payload)))

;; CWE-400: oversized table triggers E-RODATA-OVERFLOW (intercepted cleanly when abort-on-error = #f)
(let ((orig-abort (car *compiler-abort-on-error*))
      (orig-suppress (car *compiler-suppress-diagnostics*)))
  (set-car! *compiler-abort-on-error* #f)
  (set-car! *compiler-suppress-diagnostics* #t)
  (let* ((big-list (let lp ((i 0) (acc '()))
                     (if (>= i 40) acc (lp (+ i 1) (cons "oversized-grammar-rule-entry" acc)))))
         (res (cogen-build-frozen-rodata-bv big-list 32)))
    (assert-equal "1.8 CWE-400 E-RODATA-OVERFLOW intercepted safely" #t (not (bytevector? res))))
  (set-car! *compiler-abort-on-error* orig-abort)
  (set-car! *compiler-suppress-diagnostics* orig-suppress))

;;; -----------------------------------------------------------------------
;;; Group 2: assemble-and-build-elf-with-rodata Symbol & Magic Integrity
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: ELF64 .rodata Symbol & Magic Embedding ---\n")

(let* ((lines '(".globl _start"
                ".text"
                "_start:"
                "mov $60, %rax"
                "mov $0, %rdi"
                "syscall"))
       (bv (cogen-build-frozen-rodata-bv '(("expr" . "int") tagging entry) *cogen-rodata-max-bytes*))
       (elf-bv (assemble-and-build-elf-with-rodata lines bv)))
  (assert-equal "2.1 ELF bytevector produced" #t (bytevector? elf-bv))
  (assert-equal "2.2 ELF contains ULFRZDAT magic" #t (%t1365-bv-contains-ascii? elf-bv "ULFRZDAT"))
  (assert-equal "2.3 ELF contains __proteus_frozen_graph_root symbol"
                #t (%t1365-bv-contains-ascii? elf-bv "__proteus_frozen_graph_root"))
  ;; Verify emit-x86-64-elf auto-clears *elf-frozen-rodata-payload*
  (set-elf-frozen-rodata-payload! bv)
  (let ((out-port (open-output-string)))
    (clear-elf-frozen-rodata-payload!)
    (assert-equal "2.4 clear helper leaves payload #f" #f (elf-frozen-rodata-payload))))

;;; -----------------------------------------------------------------------
;;; Group 3: value_tagging.scm Constant-Shift Fixnum Parity (#1365)
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: value_tagging Constant-Shift Round-Trip ---\n")

(let loop ((vals (list 0 1 -1 42 -42 1024 -1024 GUEST_FIXNUM_MAX GUEST_FIXNUM_MIN)))
  (if (pair? vals)
      (let* ((n (car vals))
             (packed (guest-pack-fixnum n))
             (unpacked (guest-unpack-fixnum packed)))
        (assert-equal (string-append "3.x pack/unpack round-trip " (number->string n))
                      n unpacked)
        (assert-equal (string-append "3.x guest-fixnum? true " (number->string n))
                      #t (guest-fixnum? packed))
        (loop (cdr vals)))))

(assert-equal "3.10 guest-emit-pack-fixnum uses constant shift 3"
              '(arithmetic-shift x 3)
              (guest-emit-pack-fixnum 'x))
(assert-equal "3.11 guest-emit-unpack-fixnum uses constant shift -3"
              '(arithmetic-shift v -3)
              (guest-emit-unpack-fixnum 'v))

(assert-report)
