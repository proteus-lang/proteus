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

;; Compiler Base Core
(include "src/core/helpers.scm")
(include "src/core/diagnostic.scm")
(include "src/core/primitives.scm")
(include "src/lir/lir_semantics.scm")
(include "src/lir/lir_inline_asm.scm")
(include "src/core/nanopass_meta.scm")
(include "src/core/nanopass.scm")
(include "src/core/verifier.scm")
(include "src/core/sast.scm")

;; Compiler Base Proof & Axiom
(include "lib/proteus/axiom/diff_logic.scm")
(include "lib/proteus/axiom/tactics.scm")
(include "src/axiom/equiv/obs_spec.scm")
(include "src/axiom/equiv/normalize.scm")
(include "src/axiom/equiv/lrat_checker.scm")
(include "src/axiom/equiv/bv_search.scm")
(include "src/axiom/equiv/bv_solver.scm")
(include "src/axiom/equiv/symexec.scm")
(include "src/axiom/equiv/simulation.scm")
(include "src/axiom/equiv/security_check.scm")
(include "src/axiom/equiv/kernel.scm")
(include "src/axiom/equiv/audit.scm")
(include "src/axiom/equiv/patch_apply.scm")
(include "src/axiom/typed_lir.scm")
(include "src/axiom/proof_verifier.scm")
(include "src/core/pass_manager.scm")

;; Compiler Base Runtime & SBI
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

;; Frontend Desugar Passes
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
(include "lib/proteus/synapse/passes/pass_helpers.scm")
(include "lib/proteus/synapse/passes/pass_split_planes.scm")
(include "lib/proteus/synapse/passes/pass_check_affine.scm")
(include "lib/proteus/synapse/passes/pass_fbip.scm")
(include "lib/proteus/synapse/passes/pass_inject_safepoints.scm")

;; Frontend Optimization Passes
(include "src/frontends/scheme/048_inline.scm")
(include "src/frontends/scheme/049_loop_fusion.scm")
(include "src/frontends/scheme/050_cp0.scm")
(include "src/frontends/scheme/060_lvn.scm")
(include "src/frontends/scheme/070_anf.scm")
(include "src/frontends/scheme/072_r7rs_frontend_ssot.scm")
(include "src/frontends/scheme/080a_absint_types.scm")
(include "src/frontends/scheme/080b_cfa_monomorph.scm")
(include "src/frontends/scheme/080_annotator.scm")
(include "src/frontends/scheme/090a_rtyper_unbox.scm")
(include "src/frontends/scheme/090b_tail_unroll.scm")
(include "src/frontends/scheme/090_rtyper.scm")
(include "src/frontends/scheme/100_contify.scm")
(include "src/frontends/scheme/110_closure_convert.scm")
(include "src/frontends/scheme/120a_escape_analysis.scm")
(include "src/frontends/scheme/120b_stack_promotion.scm")
(include "src/frontends/scheme/120c_uniqueness_region.scm")
(include "src/frontends/scheme/120_alias_escape.scm")
(include "src/frontends/scheme/121_sra.scm")
(include "src/frontends/scheme/122_fbip_reuse.scm")

;; LIR Core Passes
(include "src/lir/lir_lang.scm")
(include "src/lir/lir_verifier.scm")
(include "src/lir/lir_parallel_move.scm")
(include "src/lir/123_lir_closures.scm")
(include "src/lir/124_lir_call_abi.scm")
(include "src/lir/125_lir_continuation.scm")
(include "src/lir/126_lir_control.scm")
(include "src/lir/127_lir_runtime.scm")
(include "src/lir/128a_branch_fusion.scm")
(include "src/lir/128b_hot_cold_split.scm")
(include "src/lir/128_lir_branch_fusion.scm")
(include "src/lir/129_lir_primitives.scm")
(include "src/lir/130_lir.scm")
(include "src/lir/131_lower_managed_dialect.scm")
(include "src/lir/131_lir_safepoint.scm")

;; LIR SSA Passes
(include "src/lir/132a_braun_ssa_core.scm")
(include "src/lir/132b_c99_mem2reg.scm")
(include "src/lir/132b2_c99_sra.scm")
(include "src/lir/132c_mir_ssa_opts.scm")
(include "src/lir/132c0_mir_egraph.scm")
(include "src/lir/132c1_mir_sccp.scm")
(include "src/lir/132c2_mir_gvn.scm")
(include "src/lir/132c3_mir_licm.scm")
(include "src/lir/132c4_mir_loop_unswitch_bce.scm")
(include "src/lir/132c5_mir_loop_unroll.scm")
(include "src/lir/132c6_mir_adce.scm")
(include "src/lir/132c7_mir_slp_vec.scm")
(include "src/lir/132c8_mir_inline.scm")
(include "src/lir/132_lir_braun_ssa.scm")
(include "src/lir/133a_lir_window_dse.scm")

;; LIR Peephole & Regalloc Passes
(include "src/lir/133b_lir_liveness_forward.scm")
(include "src/lir/133c1_regalloc_liveness.scm")
(include "src/lir/133c2_regalloc_global_callfree.scm")
(include "src/lir/133c2_regalloc_coloring.scm")
(include "src/lir/133c3_regalloc_folds.scm")
(include "src/lir/133c_lir_regalloc.scm")

;; LIR C99 Opt & Peephole Facade Passes
(include "src/lir/133d1_c99_inliner.scm")
(include "src/lir/133d2_c99_local_addr_fold.scm")
(include "src/lir/133d3_c99_diamond_join.scm")
(include "src/lir/133d4_c99_pco.scm")
(include "src/lir/133d5_c99_ebb_cse.scm")
(include "src/lir/133d6_c99_entry_dedup.scm")
(include "src/lir/133d7_polyglot_inline.scm")
(include "src/lir/133d_lir_c99_opt.scm")
(include "src/lir/133_lir_peephole.scm")

;; Backend x86-64 Codegen Passes
(include "src/backends/common/backend_lang.scm")
(include "src/backends/common/backend_driver.scm")
(include "src/backends/common/data_and_stubs.scm")
(include "src/backends/x86_64/140a_x86_isel.scm")
(include "src/backends/x86_64/140c_x86_layout.scm")
(include "src/backends/x86_64/140d_x86_emit.scm")
(include "src/backends/x86_64/140e_x86_runtime_stubs.scm")
(include "src/backends/x86_64/140_backend_x86_64.scm")
(include "src/backends/x86_64/141_backend_x86_gc.scm")
(include "src/backends/x86_64/142_backend_x86_freestanding.scm")

;; Backend x86-64 Peephole & DAG Scheduler Passes
(include "src/backends/x86_64/143d_x86_cfg_liveness.scm")
(include "src/backends/x86_64/143a_x86_peephole_rules.scm")
(include "src/backends/x86_64/143b_x86_peephole_cf.scm")
(include "src/backends/x86_64/143c1_x86_peephole_addr_cmp.scm")
(include "src/backends/x86_64/143c2_x86_peephole_spill_fwd.scm")
(include "src/backends/x86_64/143c3_x86_peephole_callee_saved.scm")
(include "src/backends/x86_64/143c4_x86_peephole_mov_zext.scm")
(include "src/backends/x86_64/143c5_x86_peephole_shift_fold.scm")
(include "src/backends/x86_64/143c_x86_peephole_reg_mem.scm")
(include "src/backends/x86_64/143e_x86_sched.scm")
(include "src/backends/x86_64/143_backend_x86_peephole.scm")

;; Backend x86-64 ELF Assembler Passes
(include "src/backends/common/elf64_builder.scm")
(include "src/backends/common/dwarf4_builder.scm")
(include "src/backends/x86_64/144a_x86_assembler.scm")
(include "src/backends/x86_64/144_backend_x86_elf.scm")

;; Backend AArch64/C & Verification Tools Passes
(include "src/backends/aarch64/150a_aarch64_isel.scm")
(include "src/backends/aarch64/150b_aarch64_emit.scm")
(include "src/backends/aarch64/150c_aarch64_runtime_stubs.scm")
(include "src/backends/aarch64/153_backend_aarch64_peephole.scm")
(include "src/backends/aarch64/150_backend_aarch64.scm")
(include "src/backends/aarch64/154a_aarch64_assembler.scm")
(include "src/backends/aarch64/154_backend_aarch64_elf.scm")
(include "src/backends/common/export_abi.scm")
(include "src/backends/common/native_obj_export.scm")
(include "src/backends/common/export_bindings.scm")
(include "src/backends/common/export_attestation.scm")
(include "src/backends/common/wasm_linker.scm")
(include "src/backends/c/160a_c_runtime_header.scm")
(include "src/backends/c/160b_c_isel.scm")
(include "src/backends/c/160c_c_export.scm")
(include "src/backends/c/160_backend_c.scm")
(include "src/backends/wasm/170a_wasm_stackifier.scm")
(include "src/backends/wasm/170b_wasm_isel.scm")
(include "src/backends/wasm/170_backend_wasm.scm")
(include "src/backends/wasm/170c_wasm_wat.scm")
(include "src/core/verify/verify_text.scm")
(include "src/core/verify/analyze_diff.scm")
(include "src/core/verify/peephole_exhaustive_verifier.scm")

;; Driver & CLI
(include "src/driver/driver.scm")
