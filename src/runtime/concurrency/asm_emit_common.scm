;;; =======================================================================
;;; Proteus Synapse Concurrency: Pure-Scheme Structured Assembly Emitter DSL
;;; Issue #1416 — Eliminates handwritten .s files under src/
;;;
;;; Provides a tiny, zero-dependency, Self-SAST-clean S-expression DSL for
;;; emitting x86-64 (.intel_syntax noprefix) and AArch64 (AAPCS64) assembly
;;; consumed by Proteus Pass 144a (--as --64), GNU as, and aarch64-linux-gnu-as.
;;;
;;; Conforms strictly to the Proteus self-hosting Scheme subset:
;;;   - Binary +, -, * only (2 arguments)
;;;   - Zero mutable set! (boxed cons + set-car!)
;;;   - Zero first-class car / cdr; zero dotted variadics
;;; =======================================================================

(define (make-asm-buf)
  (cons '() '()))

(define (asm-line! buf line)
  (set-car! buf (cons line (car buf))))

(define (asm-write-buf! buf port)
  (let loop ((lines (reverse (car buf))))
    (if (not (null? lines))
        (begin
          (display (car lines) port)
          (newline port)
          (loop (cdr lines))))))

(define (asm-join-comma items)
  (cond
    ((null? items) "")
    ((null? (cdr items)) (car items))
    (else
     (let loop ((xs (cdr items)) (acc (car items)))
       (if (null? xs)
           acc
           (loop (cdr xs) (string-append acc (string-append ", " (car xs)))))))))

(define (asm-fmt-atom x)
  (cond
    ((string? x) x)
    ((symbol? x) (symbol->string x))
    ((number? x) (number->string x))
    (else (error "asm-emit: unsupported operand atom" x))))

;; Format a structured DSL operand into x86-64 Intel or AArch64 assembly syntax.
(define (asm-fmt-op op)
  (cond
    ((not (pair? op)) (asm-fmt-atom op))
    (else
     (let ((tag (car op))
           (args (cdr op)))
       (cond
         ;; x86-64 memory: (mem expr) -> "[expr]"
         ((eq? tag 'mem)
          (string-append "[" (string-append (asm-fmt-expr args) "]")))
         ;; x86-64 sized memory: (mem-sz qword expr...) -> "qword ptr [expr]"
         ((eq? tag 'mem-sz)
          (string-append (asm-fmt-atom (car args))
                         (string-append " ptr [" (string-append (asm-fmt-expr (cdr args)) "]"))))
         ;; x86-64 fs-segment memory: (mem-fs off) -> "fs:[off]"
         ((eq? tag 'mem-fs)
          (string-append "fs:[" (string-append (asm-fmt-expr args) "]")))
         ;; x86-64 sized fs-segment memory: (mem-fs-sz qword off) -> "qword ptr fs:[off]"
         ((eq? tag 'mem-fs-sz)
          (string-append (asm-fmt-atom (car args))
                         (string-append " ptr fs:[" (string-append (asm-fmt-expr (cdr args)) "]"))))
         ;; AArch64 immediate: (imm 16) -> "#16"
         ((eq? tag 'imm)
          (string-append "#" (asm-fmt-atom (car args))))
         ;; AArch64 address: (amem base), (amem base off), (amem base reg shift)
         ((eq? tag 'amem)
          (string-append "[" (string-append (asm-fmt-arm64-parts args) "]")))
         ;; AArch64 pre-indexed: (amem-pre base off) -> "[base, off]!"
         ((eq? tag 'amem-pre)
          (string-append "[" (string-append (asm-fmt-arm64-parts args) "]!")))
         ;; AArch64 post-indexed: (amem-post base off) -> "[base], off"
         ((eq? tag 'amem-post)
          (string-append "[" (string-append (asm-fmt-atom (car args))
                                            (string-append "], " (asm-fmt-op (cadr args))))))
         ;; AArch64 literal pool / relocation modifier: (lo12 sym) -> ":lo12:sym"
         ((eq? tag 'lo12)
          (string-append ":lo12:" (asm-fmt-atom (car args))))
         ((eq? tag 'expr)
          (asm-fmt-expr args))
         (else
          (error "asm-emit: unknown operand form" op)))))))

(define (asm-fmt-arm64-parts args)
  (let loop ((xs args) (acc ""))
    (if (null? xs)
        acc
        (let ((part (asm-fmt-op (car xs))))
          (loop (cdr xs)
                (if (string=? acc "")
                    part
                    (string-append acc (string-append ", " part))))))))

(define (asm-fmt-expr parts)
  (let loop ((xs parts) (acc ""))
    (if (null? xs)
        acc
        (let ((p (asm-fmt-atom (car xs))))
          (loop (cdr xs)
                (if (string=? acc "")
                    p
                    (string-append acc (string-append " " p))))))))

(define (asm-fmt-ops ops)
  (let loop ((xs ops) (acc '()))
    (if (null? xs)
        (asm-join-comma (reverse acc))
        (loop (cdr xs) (cons (asm-fmt-op (car xs)) acc)))))

;; Emit a single structured assembly directive or instruction form.
(define (asm-emit-form! buf form)
  (let ((head (car form))
        (args (cdr form)))
    (cond
      ((eq? head 'intel-syntax)
       (asm-line! buf "    .intel_syntax noprefix"))
      ((eq? head 'text)
       (asm-line! buf "    .text"))
      ((eq? head 'data)
       (asm-line! buf "    .data"))
      ((eq? head 'bss)
       (asm-line! buf "    .bss"))
      ((eq? head 'section)
       (asm-line! buf (string-append "    .section " (asm-fmt-ops args))))
      ((eq? head 'equ)
       (asm-line! buf
                  (string-append ".equ "
                                 (string-append (asm-fmt-atom (car args))
                                                (string-append ", " (asm-fmt-atom (cadr args)))))))
      ((eq? head 'globl)
       (asm-line! buf (string-append "    .globl " (asm-fmt-atom (car args)))))
      ((eq? head 'weak)
       (asm-line! buf (string-append "    .weak " (asm-fmt-atom (car args)))))
      ((eq? head 'type)
       (asm-line! buf
                  (string-append "    .type "
                                 (string-append (asm-fmt-atom (car args))
                                                (string-append ", " (asm-fmt-atom (cadr args)))))))
      ((eq? head 'align)
       (asm-line! buf (string-append "    .align " (asm-fmt-atom (car args)))))
      ((eq? head 'p2align)
       (asm-line! buf (string-append "    .p2align " (asm-fmt-atom (car args)))))
      ((eq? head 'quad)
       (asm-line! buf (string-append "    .quad " (asm-fmt-atom (car args)))))
      ((eq? head 'long)
       (asm-line! buf (string-append "    .long " (asm-fmt-atom (car args)))))
      ((eq? head 'word)
       (asm-line! buf (string-append "    .word " (asm-fmt-atom (car args)))))
      ((eq? head 'byte)
       (asm-line! buf (string-append "    .byte " (asm-fmt-atom (car args)))))
      ((eq? head 'zero)
       (asm-line! buf (string-append "    .zero " (asm-fmt-atom (car args)))))
      ((eq? head 'space)
       (asm-line! buf (string-append "    .space " (asm-fmt-atom (car args)))))
      ((eq? head 'asciz)
       (asm-line! buf (string-append "    .asciz " (asm-fmt-atom (car args)))))
      ((eq? head 'label)
       (asm-line! buf (string-append (asm-fmt-atom (car args)) ":")))
      ((eq? head 'comment)
       (asm-line! buf (asm-fmt-atom (car args))))
      ((eq? head 'blank)
       (asm-line! buf ""))
      ((eq? head 'fn-dual)
       (let ((s1 (asm-fmt-atom (car args)))
             (s2 (asm-fmt-atom (cadr args))))
         (asm-line! buf (string-append "    .globl " s1))
         (asm-line! buf (string-append "    .globl " s2))
         (asm-line! buf (string-append "    .type " (string-append s1 ", @function")))
         (asm-line! buf "    .p2align 4")
         (asm-line! buf (string-append s1 ":"))
         (asm-line! buf (string-append s2 ":"))))
      ((eq? head 'fn-dual-arm64)
       (let ((s1 (asm-fmt-atom (car args)))
             (s2 (asm-fmt-atom (cadr args))))
         (asm-line! buf (string-append "    .globl " s1))
         (asm-line! buf (string-append "    .globl " s2))
         (asm-line! buf (string-append "    .type " (string-append s1 ", %function")))
         (asm-line! buf "    .p2align 4")
         (asm-line! buf (string-append s1 ":"))
         (asm-line! buf (string-append s2 ":"))))
      ((eq? head 'lock-cmpxchg)
       (asm-line! buf (string-append "    lock cmpxchg " (asm-fmt-ops args))))
      ((eq? head 'lock-xadd)
       (asm-line! buf (string-append "    lock xadd " (asm-fmt-ops args))))
      ((eq? head 'lock-add)
       (asm-line! buf (string-append "    lock add " (asm-fmt-ops args))))
      ((eq? head 'lock-sub)
       (asm-line! buf (string-append "    lock sub " (asm-fmt-ops args))))
      ((eq? head 'lock-inc)
       (asm-line! buf (string-append "    lock inc " (asm-fmt-ops args))))
      ((eq? head 'lock-dec)
       (asm-line! buf (string-append "    lock dec " (asm-fmt-ops args))))
      ((eq? head 'rep-movsq)
       (asm-line! buf "    rep movsq"))
      ((eq? head 'rep-stosq)
       (asm-line! buf "    rep stosq"))
      ((eq? head 'rep-movsb)
       (asm-line! buf "    rep movsb"))
      ((eq? head 'raw)
       (asm-line! buf (asm-fmt-atom (car args))))
      (else
       (if (null? args)
           (asm-line! buf (string-append "    " (symbol->string head)))
           (asm-line! buf
                      (string-append "    "
                                     (string-append (symbol->string head)
                                                    (string-append " " (asm-fmt-ops args))))))))))

(define (asm-emit-block! buf forms)
  (let loop ((xs forms))
    (if (not (null? xs))
        (begin
          (asm-emit-form! buf (car xs))
          (loop (cdr xs))))))
