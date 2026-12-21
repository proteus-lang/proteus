;;; =======================================================================
;;; Proteus AI Self-Description Guide CLI (`proteus guide`) (Issue #1187)
;;; Emits a compact, deterministic Markdown or S-expression guide for AI
;;; coding agents covering dialect extensions, self-hosting constraints,
;;; SLD libraries, standard commands, and Diagnostic Protocol v1.0.
;;; Pure R7RS/Proteus Scheme - conforms to scripts/lint_sexpr.scm.
;;; =======================================================================

(define *guide-schema-version* "1.0")

(define (%guide-parse-format s)
  (cond
    ((string=? s "md") 'md)
    ((string=? s "sexpr") 'sexpr)
    (else #f)))

(define (%guide-parse-topic s)
  (cond
    ((string=? s "all") 'all)
    ((string=? s "dialect") 'dialect)
    ((string=? s "selfhost") 'selfhost)
    ((string=? s "libs") 'libs)
    ((string=? s "commands") 'commands)
    ((string=? s "diagnostics") 'diagnostics)
    (else #f)))

(define (%guide-print-help)
  (display "Usage: proteus guide [OPTIONS]\n")
  (display "\n")
  (display "Emit a compact self-description guide for AI coding agents.\n")
  (display "\n")
  (display "Options:\n")
  (display "  --format=md|sexpr   Output format (default: md)\n")
  (display "  --topic=<topic>     Topic filter: all|dialect|selfhost|libs|commands|diagnostics\n")
  (display "  -h, --help          Show this help message and exit\n")
  (flush-output-port)
  0)

(define (%guide-error msg)
  (cli-stderr-line (string-append "proteus guide: error: " msg))
  #f)

;; Returns (format . topic) on success, 'help on -h/--help, or #f on error.
(define (%guide-parse-args args)
  (let loop ((xs args) (fmt 'md) (topic 'all))
    (if (null? xs)
        (cons fmt topic)
        (let ((a (car xs))
              (rest (cdr xs)))
          (cond
            ((or (string=? a "-h") (string=? a "--help"))
             'help)
            ((string=? a "--format")
             (if (null? rest)
                 (%guide-error "missing value for --format (expected md or sexpr)")
                 (let ((v (%guide-parse-format (car rest))))
                   (if v
                       (loop (cdr rest) v topic)
                       (%guide-error (string-append "invalid --format value: " (car rest)))))))
            ((cli-str-starts-with? a "--format=")
             (let* ((raw (substring a 9 (string-length a)))
                    (v (%guide-parse-format raw)))
               (if v
                   (loop rest v topic)
                   (%guide-error (string-append "invalid --format value: " raw)))))
            ((string=? a "--topic")
             (if (null? rest)
                 (%guide-error "missing value for --topic (expected all|dialect|libs|commands|diagnostics|selfhost)")
                 (let ((v (%guide-parse-topic (car rest))))
                   (if v
                       (loop (cdr rest) fmt v)
                       (%guide-error (string-append "invalid --topic value: " (car rest)))))))
            ((cli-str-starts-with? a "--topic=")
             (let* ((raw (substring a 8 (string-length a)))
                    (v (%guide-parse-topic raw)))
               (if v
                   (loop rest fmt v)
                   (%guide-error (string-append "invalid --topic value: " raw)))))
            (else
             (%guide-error (string-append "unknown option: " a))))))))

(define (%guide-section-md topic)
  (cond
    ((eq? topic 'dialect)
     (string-append
       "## Dialect & Extensions\n"
       "- R7RS-small core: 923/923 tests (numeric tower, call/cc, dynamic-wind, syntax-rules, records, ports, exceptions).\n"
       "- Extensions: `(define-export ...)` C ABI export, `(!target elf|c|wasm|aarch64)` directives, `(!gc hybrid|none)`.\n"
       "- Platforms: `(proteus workbench)`, `(proteus axiom proof)` proof/equiv kernel, `(proteus synapse ...)` concurrency, `(proteus property)` PBT.\n"
       "- Notes: AOT binaries are Zero-libc ELF64 on Linux x86-64/AArch64; use `--target=c` for portable C99 builds.\n"))
    ((eq? topic 'selfhost)
     (string-append
       "## Self-Hosting Constraints\n"
       "- Compiler/pass sources (`src/core/`, `src/frontends/scheme/`, `src/lir/`, `src/backends/`, `lib/proteus/synapse/passes/`) must pass `make lint_sexpr`.\n"
       "- Binary `+` and `*` only (2 args). Avoid first-class `car`/`cdr` values (wrap in `lambda`).\n"
       "- Avoid dotted variadic params where restricted; keep `case-lambda` arities minimal.\n"
       "- Zero Gauche dependency (`make verify_zero_gauche`). Keep C99-only opts gated (`make check_scheme_no_diff`).\n"
       "- Verify 3-stage fixed point (`stage2 == stage3`) with `./bootstrap.sh`.\n"))
    ((eq? topic 'libs)
     (string-append
       "## Built-in Libraries (168 .sld SSOT)\n"
       "- `scheme/*` (63): base, case-lambda, char, complex, cxr, eval, file, inexact, lazy, load, process-context, read, repl, r5rs, time, write, plus R7RS-large (list, vector, bitwise, fixnum, flonum, hash-table, regex, json, show, sort, text, maybe, flexvector, rlist, ephemeron, format).\n"
       "- `srfi/*` (70): 1, 2, 8, 26, 28, 31, 48, 61, 64, 69, 78, 95, 101, 111, 115, 124, 125, 132, 133, 135, 141, 143, 144, 145, 151, 159, 160, 180, 189, 194, 214, 252.\n"
       "- `proteus/*` (35): axiom/proof, net/{tcp,http}, process, property, property/shrinker, workbench{,/frame,/stage}, synapse/{arena,atomic,boundary,channel,context,crash_logger,deque,epoch,eval_adapter,futex,io_kqueue,io_uring,links,osal,panic,preempt,queue,registry,scheduler,supervisor,thread,passes/*}.\n"))
    ((eq? topic 'commands)
     (string-append
       "## Commands & Quality Gates\n"
       "- Run: `./bin/proteus run <file.scm> [args...]` (tiered JIT/VM/CNG; `--no-jit` for pure eval).\n"
       "- Build ELF: `./bin/proteus build <file.scm> -o <out>` (`--target=elf|c|wasm`).\n"
       "- Cogen + oracle: `./bin/proteus cogen <interp.scm> --grammar <g.peg> --input <src> --verify-oracle --diag-format=sexpr -o <out>`.\n"
       "- Verify: `./bin/proteus verify superopt <bundle.sexpr> --diag-format=sexpr` | `verify --audit-only <file.scm>`.\n"
       "- C99 / Export: `./bin/proteus cc [args...]` | `./bin/proteus export <file.scm>`.\n"
       "- Gates: `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff test_fast` + `./bootstrap.sh`.\n"))
    ((eq? topic 'diagnostics)
     (string-append
       "## Diagnostics (Protocol v1.0) & Exit Codes\n"
       "- Format: `--diag-format=sexpr` emits `(diagnostic (code ...) (cwe ...) (level ...) (location ...) (message ...) (notes ...) (help ...) [schema-version \"1.0\"] [phase ...] [dual-span ...] [ast-path ...] [counterexample ...] [fix-hint ...])`.\n"
       "- Typed `fix-hint` ops: `replace-span`, `insert-before`, `rewrite-call`, `remove-op`, `reject-candidate`, `inspect`.\n"
       "- `counterexample`: `(counterexample (inputs ((k . v) ...)) (expected ...) (actual ...) (repro-cmd \"...\"))`.\n"
       "- Exit codes: `0` ok | `1` syntax/type/compile error | `2` Axiom/oracle failure (counterexample) | `3` Self-SAST/CWE violation | `4` boundary/budget/bench gate failure.\n"
       "- Docs: `docs/spec_diagnostic_protocol.md`, `docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md`.\n"))
    (else "")))

(define (%guide-section-sexpr topic)
  (cond
    ((eq? topic 'dialect)
     '(dialect
        (r7rs-small "923/923")
        (features (numeric-tower call/cc dynamic-wind syntax-rules records ports exceptions))
        (extensions (define-export !target !gc))
        (platforms ((proteus workbench) (proteus axiom proof) (proteus synapse) (proteus property)))
        (targets (elf c wasm aarch64))))
    ((eq? topic 'selfhost)
     '(selfhost
        (lint "make lint_sexpr")
        (rules
          (binary-plus-star-only #t)
          (no-first-class-car-cdr #t)
          (avoid-dotted-variadics #t)
          (minimal-case-lambda-arities #t)
          (zero-gauche-deps #t)
          (gate-c99-opts "make check_scheme_no_diff"))
        (bootstrap "./bootstrap.sh (stage2 == stage3)")))
    ((eq? topic 'libs)
     '(libs
        (total-sld 168)
        (scheme (count 63)
                (core (base case-lambda char complex cxr eval file inexact lazy load process-context read repl r5rs time write))
                (large (list vector bitwise fixnum flonum hash-table regex json show sort text maybe flexvector rlist ephemeron format)))
        (srfi (count 70)
              (numbers (1 2 8 26 28 31 48 61 64 69 78 95 101 111 115 124 125 132 133 135 141 143 144 145 151 159 160 180 189 194 214 252)))
        (proteus (count 35)
                 (modules (axiom/proof net/tcp net/http process property property/shrinker workbench workbench/frame workbench/stage synapse synapse/passes)))))
    ((eq? topic 'commands)
     '(commands
        (run "./bin/proteus run <file.scm> [args...]")
        (build "./bin/proteus build <file.scm> -o <out>")
        (cogen "./bin/proteus cogen <interp.scm> --grammar <g.peg> --input <src> --verify-oracle --diag-format=sexpr -o <out>")
        (verify "./bin/proteus verify superopt <bundle.sexpr> --diag-format=sexpr")
        (audit "./bin/proteus verify --audit-only <file.scm>")
        (cc "./bin/proteus cc [args...]")
        (export "./bin/proteus export <file.scm>")
        (gates ("make verify_zero_gauche" "make lint_sexpr" "make test_lint_sexpr" "make test_r7rs_traceability" "make check_scheme_no_diff" "make test_fast" "./bootstrap.sh"))))
    ((eq? topic 'diagnostics)
     '(diagnostics
        (protocol-version "1.0")
        (flag "--diag-format=sexpr")
        (required-fields (code cwe level location message notes help))
        (optional-fields (schema-version phase dual-span ast-path counterexample fix-hint))
        (fix-hint-ops (replace-span insert-before rewrite-call remove-op reject-candidate inspect))
        (exit-codes ((0 ok) (1 compile-error) (2 axiom-or-oracle-failure) (3 security-or-cwe-violation) (4 budget-or-bench-gate-failure)))
        (docs ("docs/spec_diagnostic_protocol.md" "docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md"))))
    (else '(unknown))))

(define (%guide-topics-for topic)
  (if (eq? topic 'all)
      '(dialect selfhost libs commands diagnostics)
      (list topic)))

(define (%guide-render-markdown topic)
  (display (string-append "# Proteus AI Self-Description Guide (v" *guide-schema-version* ")\n"))
  (display "\n")
  (let loop ((ts (%guide-topics-for topic)))
    (if (null? ts)
        (begin
          (flush-output-port)
          0)
        (begin
          (display (%guide-section-md (car ts)))
          (if (not (null? (cdr ts)))
              (newline))
          (loop (cdr ts))))))

(define (%guide-render-sexpr topic)
  (let* ((ts (%guide-topics-for topic))
         (sections (map %guide-section-sexpr ts))
         (doc (list 'proteus-guide
                    (list 'schema-version *guide-schema-version*)
                    (list 'topic topic)
                    (cons 'sections sections))))
    (write doc)
    (newline)
    (flush-output-port)
    0))

(define (proteus-run-guide-cli args)
  (let ((parsed (%guide-parse-args args)))
    (cond
      ((eq? parsed 'help) (%guide-print-help))
      ((not parsed) 1)
      (else
       (let ((fmt (car parsed))
             (topic (cdr parsed)))
         (if (eq? fmt 'sexpr)
             (%guide-render-sexpr topic)
             (%guide-render-markdown topic)))))))
