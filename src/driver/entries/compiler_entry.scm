;;; =======================================================================
;;; Proteus Compiler Entry Point: compiler_entry.scm
;;; Conforms to DSN-33 Architecture Specification & Issue #606
;;; Loads all compiler infrastructure, frontend, LIR, and backend passes via R7RS include
;;; =======================================================================

;; I/O Compatibility Macros (expanding to stdlib runtime ports)
(define-syntax newline
  (syntax-rules ()
    ((newline) (port-newline *stdout-port*))
    ((newline p) (port-newline p))))

(define-syntax display
  (syntax-rules ()
    ((display val) (port-display val *stdout-port*))
    ((display val p) (port-display val p))))

(define-syntax write
  (syntax-rules ()
    ((write val) (port-write val *stdout-port*))
    ((write val p) (port-write val p))))

(define-syntax read
  (syntax-rules ()
    ((read) (port-read *stdin-port*))
    ((read p) (port-read p))))

(define-syntax read-u8
  (syntax-rules ()
    ((read-u8) (port-read-u8 *stdin-port*))
    ((read-u8 p) (port-read-u8 p))))

(define-syntax write-u8
  (syntax-rules ()
    ((write-u8 b) (port-write-u8 b *stdout-port*))
    ((write-u8 b p) (port-write-u8 b p))))

(define-syntax string->number
  (syntax-rules ()
    ((string->number s) (string->number-core s 10 #f))
    ((string->number s r) (string->number-core s r #t))))

(define-syntax write-bytevector
  (syntax-rules ()
    ((write-bytevector bv)
     (let ((b bv))
       (port-write-bytevector-range b *stdout-port* 0 (bytevector-length b))))
    ((write-bytevector bv p)
     (let ((b bv))
       (port-write-bytevector-range b p 0 (bytevector-length b))))
    ((write-bytevector bv p start)
     (let ((b bv))
       (port-write-bytevector-range b p start (bytevector-length b))))
    ((write-bytevector bv p start end)
     (port-write-bytevector-range bv p start end))))

;; Compiler Base Infrastructure
(include "src/core/helpers.scm")
(include "src/core/diagnostic.scm")
(include "src/core/primitives.scm")
(include "src/core/nanopass_meta.scm")
(include "src/core/nanopass.scm")
(include "src/core/verifier.scm")
(include "src/core/pass_manager.scm")
(include "src/core/dataflow.scm")
(include "src/core/binding.scm")
(include "src/core/scope.scm")
(include "src/core/eval_in_language.scm")
(include "src/core/value_repr.scm")
(include "src/workbench/frame.scm")
(include "src/workbench/value_tagging.scm")
(include "src/workbench/nan_boxing.scm")
(include "src/workbench/cogen.scm")
(include "src/core/calling_convention.scm")
(include "src/core/sbi.scm")

;; Frontend Passes
(include "src/frontends/scheme/frontend_lang.scm")
(include "src/frontends/scheme/010_library.scm")
(include "src/frontends/scheme/015_dsl_expander.scm")
(include "src/frontends/scheme/020_macro_expander.scm")
(include "src/frontends/scheme/025_top_level.scm")
(include "src/frontends/scheme/026_desugar_constructors.scm")
(include "src/frontends/scheme/027_desugar_conditionals.scm")
(include "src/frontends/scheme/028_desugar_bindings.scm")
(include "src/frontends/scheme/029_desugar_dynamic.scm")
(include "src/frontends/scheme/030_desugar.scm")
(include "src/frontends/scheme/040_analysis.scm")
(include "lib/proteus/synapse/passes/pass_inject_safepoints.scm")
(include "src/frontends/scheme/050_cp0.scm")
(include "src/frontends/scheme/060_lvn.scm")
(include "src/frontends/scheme/070_anf.scm")
(include "src/frontends/scheme/080_annotator.scm")
(include "src/frontends/scheme/090_rtyper.scm")
(include "src/frontends/scheme/100_contify.scm")
(include "src/frontends/scheme/110_closure_convert.scm")
(include "src/frontends/scheme/120_alias_escape.scm")

;; LIR Passes
(include "src/lir/lir_lang.scm")
(include "src/lir/lir_verifier.scm")
(include "src/lir/lir_parallel_move.scm")
(include "src/lir/123_lir_closures.scm")
(include "src/lir/124_lir_call_abi.scm")
(include "src/lir/125_lir_continuation.scm")
(include "src/lir/126_lir_control.scm")
(include "src/lir/127_lir_runtime.scm")
(include "src/lir/128_lir_branch_fusion.scm")
(include "src/lir/129_lir_primitives.scm")
(include "src/lir/130_lir.scm")
(include "src/lir/131_lower_managed_dialect.scm")
(include "src/lir/131_lir_safepoint.scm")
(include "src/lir/132_lir_braun_ssa.scm")
(include "src/lir/133_lir_peephole.scm")

;; Backend Passes
(include "src/backends/common/backend_lang.scm")
(include "src/backends/x86_64/140a_x86_isel.scm")
(include "src/backends/x86_64/140c_x86_layout.scm")
(include "src/backends/x86_64/140d_x86_emit.scm")
(include "src/backends/x86_64/140e_x86_runtime_stubs.scm")
(include "src/backends/x86_64/140_backend_x86_64.scm")
(include "src/backends/x86_64/141_backend_x86_gc.scm")
(include "src/backends/x86_64/142_backend_x86_freestanding.scm")
(include "src/backends/x86_64/143_backend_x86_peephole.scm")
(include "src/backends/common/elf64_builder.scm")
(include "src/backends/x86_64/144a_x86_assembler.scm")
(include "src/backends/x86_64/144_backend_x86_elf.scm")
(include "src/backends/aarch64/150_backend_aarch64.scm")
(include "src/backends/c/160_backend_c.scm")

;; Driver & CLI
(include "src/driver/driver.scm")
