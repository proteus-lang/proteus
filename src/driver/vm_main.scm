;;; =======================================================================
;;; Proteus Standalone AOT Fast Bytecode VM Driver: bin/proteus-vm
;;; Conforms to DSN-33-43 §9.3, Phase I5-2 & Issue #1014
;;; Pure Proteus R7RS Scheme (No JIT/Compiler-Pass Payload -> Tiny Fast CLI)
;;; =======================================================================

(define (%vm-read-all-from-port p)
  (let loop ((acc '()))
    (let ((form (read p)))
      (if (eof-object? form)
          (reverse acc)
          (loop (cons form acc))))))

(define (%vm-eval-forms-incremental forms glob-env fuel verify-only?)
  (let ((flat (%vm-flatten-top-begins forms)))
    (if (not verify-only?)
        (begin
          (%eval-set-foreign-apply-hook!
           (lambda (proc args)
             (if (vm-closure? proc)
                 (vm-apply-closure proc args glob-env (cons fuel '()))
                 (error "proteus-vm: not a procedure" proc))))
          (%eval-set-foreign-export-arg-hook!
           (lambda (proc val)
             (%vm-export-arg-for-proc proc val glob-env (cons fuel '()))))
          (%eval-set-library-finalize-hook! vm-bind-env-closures!)
          (let ((lcache (ubc-get-lib-cache-dir)))
            (if lcache
                (%eval-set-library-cache-hooks! (ubc-make-lib-cache-hooks lcache fuel))
                (%eval-set-library-cache-hooks! #f)))
          (%eval-set-library-body-eval-hook!
           (lambda (lib-forms lib-env)
             (let loop ((fs (%vm-flatten-top-begins lib-forms)) (last-v (if #f #f)))
               (if (null? fs)
                   last-v
                   (let ((f (car fs)))
                     (if (%vm-uses-dynamic-macro? f lib-env)
                         (loop (cdr fs) (%eval-core f '() lib-env))
                         (let ((c (guard (cex (else (list '%vm-lib-fallback cex)))
                                    (list '%vm-lib-compiled (vm-compile-form f lib-env)))))
                           (let ((v (if (eq? (car c) '%vm-lib-compiled)
                                        (vm-run (cadr c) lib-env fuel)
                                        (%eval-core f '() lib-env))))
                             (loop (cdr fs) v)))))))))))
    (let ((res
           (guard (ex (else
                       (%eval-set-library-cache-hooks! #f)
                       (%eval-set-library-finalize-hook! #f)
                       (%eval-set-library-body-eval-hook! #f)
                       (%eval-set-foreign-export-arg-hook! #f)
(%eval-set-foreign-apply-hook! #f)
                       (raise ex)))
             (let loop ((fs flat) (last-res (if #f #f)))
               (if (null? fs)
                   last-res
                   (let ((f (car fs)))
                     (if (and (pair? f) (eq? (car f) 'begin))
                         (let ((sub (%vm-flatten-top-begins (cdr f))))
                           (loop (append sub (cdr fs)) last-res))
                         (if verify-only?
                             (let ((proto (vm-compile-form f glob-env)))
                               (loop (cdr fs) 'VERIFIED))
                             (if (%vm-uses-dynamic-macro? f glob-env)
                                 (loop (cdr fs) (eval f glob-env))
                                 (let ((compiled (guard (ex (else (list '%vm-compile-fallback ex)))
                                                   (list '%vm-compiled (vm-compile-form f glob-env)))))
                                   (let ((v (if (eq? (car compiled) '%vm-compiled)
                                                (vm-run (cadr compiled) glob-env fuel)
                                                (eval f glob-env))))
                                     (loop (cdr fs) v))))))))))))
      (%eval-set-library-cache-hooks! #f)
      (%eval-set-library-finalize-hook! #f)
      (%eval-set-library-body-eval-hook! #f)
      (%eval-set-foreign-export-arg-hook! #f)
(%eval-set-foreign-apply-hook! #f)
      res)))

(define (vm-main)
  (let* ((parsed (cli-parse-interpreter-args (command-line) 'vm 'vm))
         (mode (cli-opts-input-mode parsed))
         (target (cli-opts-target parsed))
         (print-result? (cli-opts-print-result? parsed))
         (show-stats? (cli-opts-show-stats? parsed))
         (fuel-opt (cli-opts-fuel-limit parsed))
         (fuel (if (eq? fuel-opt 'default) *vm-default-fuel* fuel-opt))
         (verify-only? (cli-opts-verify-only? parsed))
         (max-stack (cli-opts-max-stack parsed))
         (emit-ubc (cli-opts-emit-ubc parsed))
         (load-ubc (cli-opts-load-ubc parsed)))
    (cond
      ((eq? mode 'help)
       (cli-print-vm-help))
      ((eq? mode 'version)
       (cli-print-version "Proteus Bytecode VM 2.0 (x86-64)"))
      ((eq? mode 'error)
       (cli-stderr-line target)
       (exit 1))
      (else
       (if max-stack
           (vm-set-max-stack-size! max-stack))
       (cli-apply-runtime-env! parsed)
       (ubc-set-lib-cache-dir!
        (if (cli-opts-no-lib-cache? parsed)
            #f
            (cli-opts-lib-cache-dir parsed)))
       (let* ((action-forms
               (cli-collect-action-forms (cli-opts-actions parsed) %vm-read-all-from-port "proteus-vm"))
              (main-forms
               (cond
                 ((eq? mode 'actions) '())
                 ((eq? mode 'file)
                  (let ((p (open-input-file target)))
                    (if (not p)
                        (begin
                          (cli-stderr-line (string-append "proteus-vm: failed to open file: " target))
                          (exit 1)))
                    (let ((fs (%vm-read-all-from-port p)))
                      (close-input-port p)
                      fs)))
                 (load-ubc '())
                 (else
                  (%vm-read-all-from-port (current-input-port)))))
              (forms (append action-forms main-forms))
              (glob-env (%vm-make-global-env)))
         (cond
           (emit-ubc
            (if (null? forms)
                (begin
                  (cli-stderr-line "proteus-vm: --emit-ubc requires non-empty input forms")
                  (exit 1)))
            (%vm-emit-ubc! forms emit-ubc glob-env)
            (if show-stats?
                (let ((ep (current-error-port)))
                  (display " [VM Stats] emitted ubc cache\n" ep)
                  (flush-output-port ep)))
            0)
           (load-ubc
            (let* ((ubc-entries
                    (guard (ex (else
                                (cli-stderr-line "proteus-vm: .ubc verification failed (CWE-502/CWE-829)")
                                (exit 1)))
                      (%vm-load-ubc-entries load-ubc)))
                   (res (if (null? forms)
                            (%vm-exec-ubc-entries! ubc-entries glob-env fuel verify-only?)
                            (begin
                              (%vm-exec-ubc-entries! ubc-entries glob-env fuel verify-only?)
                              (%vm-eval-forms-incremental forms glob-env fuel verify-only?)))))
              (if print-result?
                  (begin
                    (write res)
                    (newline)))
              (if show-stats?
                  (let ((ep (current-error-port)))
                    (display " [VM Stats] mode=bytecode-ubc\n" ep)
                    (flush-output-port ep)))
              (flush-output-port)
              0))
           ((null? forms)
            (if show-stats?
                (cli-stderr-line "proteus-vm: No input expressions provided."))
            0)
           (else
            (let ((res (%vm-eval-forms-incremental forms glob-env fuel verify-only?)))
              (if print-result?
                  (begin
                    (write res)
                    (newline)))
              (if show-stats?
                  (let ((ep (current-error-port)))
                    (display " [VM Stats] mode=bytecode\n" ep)
                    (flush-output-port ep)))
              (flush-output-port)
              0))))))))

(vm-main)
