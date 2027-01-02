;;; =======================================================================
;;; Proteus Declarative Build Manifest (SSOT for build/proteus-build)
;;; Issue #1419 — mirrors mk/sources.mk, mk/bootstrap.mk, and mk/build.mk.
;;; Verified for 0 drift via: build/proteus-build check-manifest
;;; =======================================================================

(proteus-build-manifest
  (version 1)
  (stdlib-groups
    (proteus-kernel-libs
      ("lib/core/posix.scm"
       "lib/core/list.scm"
       "lib/core/predicates.scm"
       "lib/core/bignum.scm"
       "lib/core/math.scm"
       "lib/core/char.scm"
       "lib/core/string.scm"
       "lib/core/port.scm"
       "lib/core/keyword.scm"
       "lib/core/opt_params.scm"
       "lib/core/printer.scm"
       "lib/core/reader.scm"
       "lib/core/equality.scm"
       "lib/core/bytevector.scm"
       "lib/core/vector.scm"
       "lib/core/exception.scm"
       "lib/core/bitwise.scm"
       "lib/core/continuation.scm"
       "lib/core/kernel_abi.scm"))
    (proteus-std-extra-libs
      ("lib/core/promise.scm"
       "lib/core/values.scm"
       "lib/core/ieee754.scm"
       "lib/core/parameter.scm"
       "lib/core/hashtable.scm"
       "lib/core/comparator.scm"
       "lib/core/format.scm"
       "lib/core/sort.scm"
       "lib/core/box.scm"
       "lib/core/ephemeron.scm"
       "lib/core/test.scm"
       "lib/core/check.scm"
       "lib/core/gc.scm"
       "lib/core/eval.scm"))
    (proteus-runtime-libs
      ("src/runtime/gc.scm"
       "src/runtime/io.scm"
       "src/runtime/printer.scm"
       "src/runtime/entry.scm"))
    (wasm-stdlib-srcs
      ("lib/core/posix.scm"
       "lib/core/list.scm"
       "lib/core/predicates.scm"
       "lib/core/bignum.scm"
       "lib/core/math.scm"
       "lib/core/char.scm"
       "lib/core/string.scm"
       "lib/core/port.scm"
       "lib/core/keyword.scm"
       "lib/core/opt_params.scm"
       "lib/core/printer.scm"
       "lib/core/reader.scm"
       "lib/core/equality.scm"
       "lib/core/bytevector.scm"
       "lib/core/vector.scm"
       "lib/core/exception.scm"
       "lib/core/bitwise.scm"
       "lib/core/kernel_abi.scm"
       "lib/core/wasm_continuation.scm"
       "lib/core/values.scm"
       "lib/core/promise.scm"
       "lib/core/parameter.scm"
       "lib/core/wasm_stdlib_shims.scm"))
    (peg-sources
      ("src/peg/runtime.scm"
       "src/peg/compiler/ast.scm"
       "src/peg/compiler/optimizer.scm"
       "src/peg/compiler/parser.scm"
       "src/peg/compiler/codegen.scm"
       "src/peg/compiler/emit_scheme.scm"
       "src/peg/compiler/generated_meta_parser.scm"
       "src/peg/peg.scm"))
    (c99-parse-sema-sources
      ("src/peg/runtime.scm"
       "src/peg/compiler/ast.scm"
       "src/peg/compiler/optimizer.scm"
       "src/peg/compiler/parser.scm"
       "src/peg/compiler/codegen.scm"
       "src/peg/compiler/emit_scheme.scm"
       "src/peg/compiler/generated_meta_parser.scm"
       "src/peg/peg.scm"
       "src/frontends/c99/c_lang.scm"
       "src/frontends/c99/float_ieee754.scm"
       "src/frontends/c99/type_layout.scm"
       "src/frontends/c99/parser.scm"
       "src/frontends/c99/generated_c99_parser.scm"
       "src/frontends/c99/lexer.scm"
       "src/frontends/c99/preprocessor.scm"
       "src/frontends/c99/sema.scm"))
    (c99-lower-sources
      ("lib/core/c_runtime_builtins.scm"
       "src/runtime/c99_fast_rt.scm"
       "src/frontends/c99/c99_lower_mir.scm"
       "src/frontends/c99/c99_lower_abi.scm"
       "src/frontends/c99/c99_lower_inline_asm.scm"
       "src/frontends/c99/lower_to_lir.scm")))

  ;; Topological .init_array link order (mirrors MODULAR_MODULES in mk/bootstrap.mk)
  (modular-modules
    (module compiler_base_core
      (mk-var "COMPILER_BASE_CORE")
      (header "(!gc none) (!module-name compiler_base_core) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/core/helpers.scm"
         "src/core/diagnostic.scm"
         "src/core/primitives.scm"
         "src/lir/lir_program_accessors.scm"
         "src/lir/lir_inline_asm.scm"
         "src/lir/lir_op_meta.scm"
         "src/lir/lir_semantics.scm"
         "src/core/nanopass_meta.scm"
         "src/core/nanopass_meta_extra.scm"
         "src/core/nanopass.scm"
         "src/core/verifier.scm"
         "src/core/sast.scm"
         "src/core/sast_rule_engine.scm"
         "src/core/sast_c99_rules.scm"
         "src/core/sast_boundary_rules.scm"
         "src/core/sast_mir_taint_rules.scm"
         "src/core/sast_hygiene_rules.scm")))
    (module compiler_base_proof
      (mk-var "COMPILER_BASE_PROOF")
      (header "(!gc none) (!module-name compiler_base_proof) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("lib/proteus/axiom/diff_logic.scm"
         "lib/proteus/axiom/tactics.scm"
         "src/axiom/equiv/obs_spec.scm"
         "src/axiom/equiv/normalize.scm"
         "src/axiom/equiv/lrat_checker.scm"
         "src/axiom/equiv/bv_search.scm"
         "src/axiom/equiv/bv_solver.scm"
         "src/axiom/equiv/symexec.scm"
         "src/axiom/equiv/simulation.scm"
         "src/axiom/equiv/security_check.scm"
         "src/axiom/equiv/kernel.scm"
         "src/axiom/equiv/audit.scm"
         "src/axiom/equiv/patch_apply.scm"
         "src/axiom/typed_lir.scm"
         "src/axiom/proof_verifier.scm"
         "src/axiom/semantics_dsl.scm"
         "src/axiom/cert_export.scm"
         "src/core/pass_manager.scm")))
    (module compiler_base_eval
      (mk-var "COMPILER_BASE_EVAL")
      (header "(!gc none) (!module-name compiler_base_eval) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/core/dataflow.scm"
         "src/core/binding.scm"
         "src/core/scope.scm"
         "src/core/eval_in_language.scm"
         "src/core/value_repr.scm"
         "src/workbench/frame.scm"
         "src/workbench/value_tagging.scm"
         "src/workbench/nan_boxing.scm"
         "src/workbench/cogen.scm"
         "src/workbench/cogen_meta_gen.scm")))
    (module compiler_base_runtime
      (mk-var "COMPILER_BASE_RUNTIME")
      (header "(!gc none) (!module-name compiler_base_runtime) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/core/calling_convention.scm"
         "src/core/sbi.scm"
         "build/stdlib_bundle.scm"
         "src/core/stdlib_shaker.scm")))
    (module frontend_expand_passes
      (mk-var "FRONTEND_EXPAND_PASSES")
      (header "(!gc none) (!module-name frontend_expand_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/frontends/scheme/frontend_lang.scm"
         "src/frontends/scheme/010_library.scm"
         "src/frontends/scheme/011_polyglot_ffi.scm"
         "src/frontends/scheme/015_dsl_expander.scm"
         "src/frontends/scheme/020_macro_expander.scm"
         "src/frontends/scheme/025_top_level.scm"
         "src/frontends/scheme/026_desugar_constructors.scm"
         "src/frontends/scheme/027_desugar_conditionals.scm"
         "src/frontends/scheme/028_desugar_bindings.scm")))
    (module frontend_desugar_passes
      (mk-var "FRONTEND_DESUGAR_PASSES")
      (header "(!gc none) (!module-name frontend_desugar_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/frontends/scheme/029_desugar_dynamic.scm"
         "src/frontends/scheme/029b_desugar_boxing.scm"
         "src/frontends/scheme/030_desugar.scm"
         "src/frontends/scheme/040_analysis.scm"
         "lib/proteus/synapse/passes/pass_helpers.scm"
         "lib/proteus/synapse/passes/pass_split_planes.scm"
         "lib/proteus/synapse/passes/pass_check_affine.scm"
         "lib/proteus/synapse/passes/pass_fbip.scm"
         "lib/proteus/synapse/passes/pass_inject_safepoints.scm")))
    (module frontend_opt_passes
      (mk-var "FRONTEND_OPT_PASSES")
      (header "(!gc none) (!module-name frontend_opt_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/frontends/scheme/048_inline.scm"
         "src/frontends/scheme/049_loop_fusion.scm"
         "src/frontends/scheme/050_cp0.scm"
         "src/frontends/scheme/050b_cp0_picopass_rules.scm"
         "src/frontends/scheme/060_lvn.scm"
         "src/frontends/scheme/070_anf.scm"
         "src/frontends/scheme/072_r7rs_frontend_ssot.scm"
         "src/frontends/scheme/080a_absint_types.scm"
         "src/frontends/scheme/080b_cfa_monomorph.scm"
         "src/frontends/scheme/080_annotator.scm"
         "src/frontends/scheme/090a_rtyper_unbox.scm"
         "src/frontends/scheme/090b_tail_unroll.scm"
         "src/frontends/scheme/090_rtyper.scm"
         "src/frontends/scheme/100_contify.scm"
         "src/frontends/scheme/110_closure_convert.scm"
         "src/frontends/scheme/120a_escape_analysis.scm"
         "src/frontends/scheme/120b_stack_promotion.scm"
         "src/frontends/scheme/120c_uniqueness_region.scm"
         "src/frontends/scheme/120_alias_escape.scm"
         "src/frontends/scheme/121_sra.scm"
         "src/frontends/scheme/122_fbip_reuse.scm")))
    (module lir_passes
      (mk-var "LIR_CORE_PASSES")
      (header "(!gc none) (!module-name lir_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/lir/lir_lang.scm"
         "src/lir/lir_verifier.scm"
         "src/lir/lir_parallel_move.scm"
         "src/lir/123_lir_closures.scm"
         "src/lir/124_lir_call_abi.scm"
         "src/lir/124b_lir_foreign_call.scm"
         "src/lir/125_lir_continuation.scm"
         "src/lir/126_lir_control.scm"
         "src/lir/127_lir_runtime.scm"
         "src/lir/128a_branch_fusion.scm"
         "src/lir/128b_hot_cold_split.scm"
         "src/lir/128_lir_branch_fusion.scm"
         "src/lir/129_lir_primitives.scm"
         "src/lir/130_lir.scm"
         "src/lir/131_lower_managed_dialect.scm"
         "src/lir/131_lir_safepoint.scm")))
    (module lir_ssa_passes
      (mk-var "LIR_SSA_PASSES")
      (header "(!gc none) (!module-name lir_ssa_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/lir/132a_braun_ssa_core.scm"
         "src/lir/132b_c99_mem2reg.scm"
         "src/lir/132b2_c99_sra.scm"
         "src/lir/132c_mir_ssa_opts.scm"
         "src/lir/132c0_mir_egraph.scm"
         "src/lir/132c1_mir_sccp.scm"
         "src/lir/132c2_mir_gvn.scm"
         "src/lir/132c3_mir_licm.scm"
         "src/lir/132c4_mir_loop_unswitch_bce.scm"
         "src/lir/132c5_mir_loop_unroll.scm"
         "src/lir/132c6_mir_adce.scm"
         "src/lir/132c7_mir_slp_vec.scm"
         "src/lir/132c8_mir_inline.scm"
         "src/lir/132_lir_braun_ssa.scm"
         "src/lir/133a_lir_window_dse.scm")))
    (module lir_peep_passes
      (mk-var "LIR_PEEP_PASSES")
      (header "(!gc none) (!module-name lir_peep_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/lir/133b_lir_liveness_forward.scm"
         "src/lir/133c1_regalloc_liveness.scm"
         "src/lir/133c2_regalloc_global_callfree.scm"
         "src/lir/133c2_regalloc_coloring.scm"
         "src/lir/133c3_regalloc_folds.scm"
         "src/lir/133c_lir_regalloc.scm")))
    (module lir_c99_opt_passes
      (mk-var "LIR_C99_OPT_PASSES")
      (header "(!gc none) (!module-name lir_c99_opt_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/lir/133d1_c99_inliner.scm"
         "src/lir/133d2_c99_local_addr_fold.scm"
         "src/lir/133d3_c99_diamond_join.scm"
         "src/lir/133d4_c99_pco.scm"
         "src/lir/133d5_c99_ebb_cse.scm"
         "src/lir/133d6_c99_entry_dedup.scm"
         "src/lir/133d7_polyglot_inline.scm"
         "src/lir/133d_lir_c99_opt.scm"
         "src/lir/133_lir_peephole.scm"
         "src/lir/134_lir_frame_finalize.scm"
         "src/lir/135_lir_dce.scm")))
    (module backend_x86_codegen
      (mk-var "BACKEND_X86_CODEGEN_PASSES")
      (header "(!gc none) (!module-name backend_x86_codegen) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/backends/common/backend_lang.scm"
         "src/backends/common/backend_driver.scm"
         "src/backends/common/data_and_stubs.scm"
         "src/backends/x86_64/140a_x86_isel.scm"
         "src/backends/x86_64/140f_x86_native_ext.scm"
         "src/backends/x86_64/140c_x86_layout.scm"
         "src/backends/x86_64/140d_x86_emit.scm"
         "src/backends/x86_64/140e_x86_runtime_stubs.scm"
         "src/backends/x86_64/140_backend_x86_64.scm"
         "src/backends/x86_64/141_backend_x86_gc.scm"
         "src/backends/x86_64/142_backend_x86_freestanding.scm")))
    (module backend_x86_peephole
      (mk-var "BACKEND_X86_PEEPHOLE_PASSES")
      (header "(!gc none) (!module-name backend_x86_peephole) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/backends/x86_64/143d_x86_cfg_liveness.scm"
         "src/backends/x86_64/143a_x86_peephole_rules.scm"
         "src/backends/x86_64/143b_x86_peephole_cf.scm"
         "src/backends/x86_64/143c1_x86_peephole_addr_cmp.scm"
         "src/backends/x86_64/143c2_x86_peephole_spill_fwd.scm"
         "src/backends/x86_64/143c3_x86_peephole_callee_saved.scm"
         "src/backends/x86_64/143c4_x86_peephole_mov_zext.scm"
         "src/backends/x86_64/143c5_x86_peephole_shift_fold.scm"
         "src/backends/x86_64/143c_x86_peephole_reg_mem.scm"
         "src/backends/x86_64/143e_x86_sched.scm"
         "src/backends/x86_64/143_backend_x86_peephole.scm")))
    (module backend_x86_elf
      (mk-var "BACKEND_X86_ELF_PASSES")
      (header "(!gc none) (!module-name backend_x86_elf) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/backends/common/elf64_builder.scm"
         "src/backends/common/elf64_strip.scm"
         "src/backends/common/ar_archive.scm"
         "src/backends/common/elf64_shared_linker.scm"
         "src/backends/common/dwarf4_builder.scm"
         "src/backends/common/native_obj_export.scm"
         "src/backends/x86_64/144a_x86_assembler.scm"
         "src/backends/x86_64/144_backend_x86_elf.scm")))
    (module backend_aarch64_c
      (mk-var "BACKEND_AARCH64_C_PASSES")
      (header "(!gc none) (!module-name backend_aarch64_c) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/backends/aarch64/150a_aarch64_isel.scm"
         "src/backends/aarch64/150d_aarch64_native_ext.scm"
         "src/backends/aarch64/150b_aarch64_emit.scm"
         "src/backends/aarch64/150c_aarch64_runtime_stubs.scm"
         "src/backends/aarch64/153_backend_aarch64_peephole.scm"
         "src/backends/aarch64/150_backend_aarch64.scm"
         "src/backends/aarch64/154a_aarch64_assembler.scm"
         "src/backends/aarch64/154_backend_aarch64_elf.scm"
         "src/backends/c/160a_c_runtime_header.scm"
         "src/backends/c/160b_c_isel.scm"
         "src/backends/c/160d_c_native_ext.scm"
         "src/backends/c/160c_c_export.scm"
         "src/backends/c/160_backend_c.scm")))
    (module backend_wasm
      (mk-var "BACKEND_WASM_PASSES")
      (header "(!gc none) (!module-name backend_wasm) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/backends/common/export_abi.scm"
         "src/backends/common/wasm_linker.scm"
         "src/backends/wasm/170a_wasm_stackifier.scm"
         "src/backends/wasm/170b_wasm_isel.scm"
         "src/backends/wasm/170_backend_wasm.scm"
         "src/backends/wasm/170c_wasm_wat.scm"
         "src/backends/wasm/170e_wasm_cps.scm"
         "src/backends/wasm/170d_wasm_pipeline.scm")))
    (module backend_multi_tools
      (mk-var "BACKEND_MULTI_TOOLS_PASSES")
      (header "(!gc none) (!module-name backend_multi_tools) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/backends/scheme/180a_scheme_runtime.scm"
         "src/backends/scheme/180b_scheme_isel.scm"
         "src/backends/scheme/180_backend_scheme.scm"
         "src/backends/scheme/180c_scheme_high.scm"
         "src/backends/scheme/180d_scheme_lib.scm"
         "src/backends/scheme/180e_scheme_lib_c_facade.scm"
         "src/backends/rust/190_backend_rust.scm"
         "src/backends/go/191_backend_go.scm"
         "src/backends/wasm/192_backend_wasm_component.scm"
         "src/lir/gpu_kernel_ir.scm"
         "src/backends/gpu/195_backend_ptx.scm"
         "src/backends/gpu/196_backend_wgsl.scm"
         "src/workbench/cogen_gpu.scm"
         "src/peg/runtime.scm"
         "src/peg/compiler/ast.scm"
         "src/peg/compiler/optimizer.scm"
         "src/peg/compiler/parser.scm"
         "src/peg/compiler/codegen.scm"
         "src/peg/compiler/emit_scheme.scm"
         "src/peg/compiler/generated_meta_parser.scm"
         "src/peg/peg.scm"
         "src/workbench/cogen_peg.scm"
         "src/backends/common/export_bindings.scm"
         "src/backends/common/export_attestation.scm"
         "src/backends/common/macho64_dylib_builder.scm"
         "src/backends/common/pe64_dll_builder.scm"
         "src/core/verify/verify_text.scm"
         "src/core/verify/analyze_diff.scm"
         "src/core/verify/peephole_exhaustive_verifier.scm")))
    (module compiler_driver
      (mk-var #f)
      (header "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi \"build/meta/compiler_env.sbi\")")
      (sources
        ("src/driver/driver.scm"))))

  ;; LPT parallel scheduling order (mirrors MODULAR_MODULES_SCHED in mk/bootstrap.mk)
  (modular-schedule
    (backend_x86_peephole
     compiler_base_core
     compiler_base_eval
     backend_x86_codegen
     backend_x86_elf
     lir_passes
     lir_c99_opt_passes
     backend_aarch64_c
     frontend_desugar_passes
     backend_multi_tools
     lir_ssa_passes
     frontend_expand_passes
     backend_wasm
     compiler_base_proof
     frontend_opt_passes
     compiler_base_runtime
     lir_peep_passes
     compiler_driver))

  ;; Standalone AOT tools
  (aot-tools
    (tool gen_stdlib_bundle
      (mode kernel-gc)
      (output "build/gen_stdlib_bundle")
      (header "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)")
      (sources
        ("lib/core/stdlib_macros.scm"
         "scripts/gen_stdlib_bundle_core.scm"
         "scripts/gen_stdlib_bundle.scm")))
    (tool lint_sexpr
      (mode kernel-gc)
      (output "build/lint_sexpr")
      (header "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)")
      (sources
        ("lib/core/stdlib_macros.scm"
         "scripts/lint_sexpr_core.scm"
         "scripts/lint_sexpr.scm")))
    (tool verify_module_headers
      (mode kernel-gc)
      (output "build/verify_module_headers")
      (header "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)")
      (sources
        ("lib/core/stdlib_macros.scm"
         "scripts/verify_module_headers_core.scm"
         "scripts/verify_module_headers.scm")))
    (tool embed_c99_grammar
      (mode target-elf)
      (output "build/embed_c99_grammar")
      (header "(import (scheme base) (scheme file) (scheme write) (scheme process-context))")
      (sources
        ("scripts/embed_c99_grammar.scm")))
    (tool verify_r7rs_traceability
      (mode target-elf)
      (output "build/verify_r7rs_traceability")
      (header #f)
      (sources
        ("scripts/verify_r7rs_traceability_core.scm"
         "scripts/verify_r7rs_traceability.scm")))
    (tool verify_markdown_links
      (mode target-elf)
      (output "build/verify_markdown_links")
      (header #f)
      (sources
        ("scripts/verify_markdown_links_core.scm"
         "scripts/verify_markdown_links.scm")))
    (tool verify_public_claims
      (mode target-elf)
      (output "build/verify_public_claims")
      (header "(import (scheme base) (scheme file) (scheme write) (scheme process-context) (proteus process))")
      (sources
        ("lib/core/json.scm"
         "scripts/verify_sha256_core.scm"
         "scripts/verify_public_claims_core.scm"
         "scripts/verify_public_claims.scm")))
    (tool verify_pages_site
      (mode target-elf)
      (output "build/verify_pages_site")
      (header "(import (scheme base) (scheme file) (scheme write) (scheme process-context) (srfi 170) (proteus process))")
      (sources
        ("lib/core/json.scm"
         "scripts/verify_sha256_core.scm"
         "scripts/gen_playground_r7rs_samples_core.scm"
         "scripts/verify_pages_site_core.scm"
         "scripts/verify_pages_site.scm")))
    (tool verify_wasm_stubs_parity
      (mode target-elf)
      (output "build/verify_wasm_stubs_parity")
      (header #f)
      (sources
        ("scripts/verify_wasm_stubs_parity_core.scm"
         "scripts/verify_wasm_stubs_parity.scm")))
    (tool proteus-build
      (mode target-elf)
      (output "build/proteus-build")
      (header "(import (scheme base) (scheme file) (scheme write) (scheme read) (scheme char) (scheme process-context) (srfi 170) (proteus process))")
      (sources
        ("scripts/verify_sha256_core.scm"
         "scripts/proteus_build_core.scm"
         "scripts/proteus_build.scm")))))
