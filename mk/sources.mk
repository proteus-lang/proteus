# Proteus Source Lists (auto-included by Makefile)


PROTEUS_RUNTIME_LIBS = src/runtime/gc.scm src/runtime/io.scm src/runtime/printer.scm src/runtime/entry.scm

# Layer 0: Minimal kernel standard library required by the Scheme/C99 compilers,
# 3-stage self-hosting bootstrap, and standalone AOT tools (Issue #1182).
PROTEUS_KERNEL_LIBS = lib/core/posix.scm lib/core/list.scm lib/core/predicates.scm lib/core/bignum.scm lib/core/math.scm \
                      lib/core/char.scm lib/core/string.scm lib/core/port.scm lib/core/keyword.scm lib/core/opt_params.scm lib/core/printer.scm lib/core/reader.scm \
                      lib/core/equality.scm lib/core/bytevector.scm lib/core/vector.scm lib/core/exception.scm \
                      lib/core/bitwise.scm lib/core/continuation.scm lib/core/kernel_abi.scm

# Layer 1: Extended R7RS/SRFI standard libraries not referenced by the compiler core (Issue #1182).
PROTEUS_STD_EXTRA_LIBS = lib/core/promise.scm lib/core/values.scm lib/core/ieee754.scm lib/core/parameter.scm \
                         lib/core/hashtable.scm lib/core/comparator.scm lib/core/format.scm lib/core/sort.scm \
                         lib/core/box.scm lib/core/ephemeron.scm lib/core/test.scm lib/core/check.scm \
                         lib/core/gc.scm lib/core/eval.scm

PROTEUS_STD_LIBS = $(PROTEUS_KERNEL_LIBS) $(PROTEUS_STD_EXTRA_LIBS) $(PROTEUS_RUNTIME_LIBS)

PROTEUS_LARGE_LIBS = lib/core/set.scm lib/core/stream.scm lib/core/generator.scm lib/core/list-queue.scm lib/core/lseq.scm lib/core/charset.scm lib/core/mapping.scm lib/core/ilist.scm lib/core/ideque.scm lib/core/rlist.scm lib/core/text.scm lib/core/fixnum.scm lib/core/flonum.scm lib/core/show.scm lib/core/show_color.scm lib/core/show_columnar.scm lib/core/show_unicode.scm lib/core/homovector.scm lib/core/maybe.scm lib/core/json.scm lib/core/regex.scm lib/core/flexvector.scm lib/core/socket.scm lib/core/posix_srfi170.scm lib/core/process.scm lib/core/bytestring.scm lib/core/bytevector_r6rs.scm lib/core/time_srfi19.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm lib/core/green_thread.scm

PROTEUS_NET_LIBS = lib/proteus/net/tcp_impl.scm lib/proteus/net/http_impl.scm

PROTEUS_WORKBENCH_LIBS = lib/proteus/workbench/stage_impl.scm lib/proteus/workbench/frame_impl.scm lib/proteus/workbench/workbench_impl.scm

# Interpreter modular build source groups (Issue #1184)
INTERP_STD_CORE_LIBS = lib/core/posix.scm lib/core/list.scm lib/core/predicates.scm lib/core/math.scm \
                       lib/core/char.scm lib/core/string.scm lib/core/port.scm lib/core/keyword.scm lib/core/opt_params.scm lib/core/printer.scm \
                       lib/core/reader.scm lib/core/equality.scm lib/core/bytevector.scm lib/core/vector.scm \
                       lib/core/bignum.scm lib/core/bitwise.scm lib/core/kernel_abi.scm lib/core/ieee754.scm \
                       lib/core/promise.scm lib/core/exception.scm lib/core/values.scm lib/core/continuation.scm \
                       lib/core/parameter.scm lib/core/hashtable.scm lib/core/comparator.scm lib/core/format.scm \
                       lib/core/sort.scm lib/core/box.scm lib/core/ephemeron.scm lib/core/test.scm \
                       lib/core/gc.scm lib/core/eval.scm

# Wasm32 Minimal Bytecode VM Sources (Issue #1194, #1234, PROTEUS_LIB_PROFILE=wasm-minimal)
WASM_VM_PURE_LARGE_LIBS = lib/core/flonum.scm lib/core/show.scm lib/core/show_color.scm lib/core/show_columnar.scm \
                          lib/core/show_unicode.scm lib/core/homovector.scm lib/core/charset.scm lib/core/json.scm \
                          lib/core/regex.scm lib/core/text.scm lib/core/flexvector.scm lib/core/bytestring.scm \
                          lib/core/bytevector_r6rs.scm lib/core/random.scm lib/core/random_gen.scm \
                          lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm

INTERP_LARGE_LIBS = $(WASM_VM_PURE_LARGE_LIBS) \
                    lib/core/socket.scm lib/core/posix_srfi170.scm lib/core/process.scm \
                    lib/core/time_srfi19.scm lib/core/green_thread.scm

# Wasm32 Canonical Stdlib Sources for Definition-Level Tree-Shaking (Issue #1197 / SSOT)
WASM_STDLIB_SRCS = $(filter-out lib/core/continuation.scm,$(PROTEUS_KERNEL_LIBS)) \
                   lib/core/wasm_continuation.scm \
                   lib/core/values.scm \
                   lib/core/promise.scm \
                   lib/core/parameter.scm \
                   lib/core/wasm_stdlib_shims.scm

# Curated pure-R7RS subset for browser codegen preview (Issue #1420; fits < 7.5 MiB budget)
WASM_PREVIEW_STDLIB_SRCS = lib/core/list.scm \
                           lib/core/predicates.scm \
                           lib/core/equality.scm \
                           lib/core/char.scm \
                           lib/core/vector.scm \
                           lib/core/bytevector.scm \
                           lib/core/values.scm \
                           lib/core/promise.scm \
                           lib/core/parameter.scm \
                           lib/core/bitwise.scm \
                           lib/core/math.scm \
                           lib/core/string.scm

WASM_VM_STD_LIBS = $(INTERP_STD_CORE_LIBS)
WASM_VM_SRCS = $(WASM_VM_STD_LIBS) \
               $(WASM_VM_PURE_LARGE_LIBS) \
               src/vm/bytecode_isa.scm \
               src/vm/bytecode_compiler.scm \
               src/vm/bytecode_vm.scm \
               src/driver/interpreter_pure_large_libs.scm \
               src/driver/vm_wasm_main.scm

# Wasm32 Virtual-Loopback Net VM Sources (Issue #1238, delayed-load proteus-net-vm.wasm)
WASM_NET_VM_SRCS = $(WASM_VM_STD_LIBS) \
                   lib/core/bytestring.scm \
                   lib/core/json.scm \
                   lib/core/time_srfi19.scm \
                   lib/core/random.scm \
                   lib/core/random_gen.scm \
                   lib/core/socket.scm \
                   lib/proteus/net/tcp_impl.scm \
                   lib/proteus/net/http_impl.scm \
                   src/vm/bytecode_isa.scm \
                   src/vm/bytecode_compiler.scm \
                   src/vm/bytecode_vm.scm \
                   src/driver/net_wasm_main.scm

# Wasm32 Slim Compiler + Direct Cogen Sources (Issue #1195 / #1201, PROTEUS_LIB_PROFILE=wasm-compiler)
# Derived declaratively below from canonical PASSES_LIB groups via $(filter-out ...),
# relying on --wasm-ld --gc-sections to strip unreachable code/data/globals.

COMPILER_BASE_CORE = src/core/helpers.scm \
                     src/core/diagnostic.scm \
                     src/core/primitives.scm \
                     src/lir/lir_program_accessors.scm \
                     src/lir/lir_inline_asm.scm \
                     src/lir/lir_op_meta.scm \
                     src/lir/lir_semantics.scm \
                     src/core/nanopass_meta.scm \
                     src/core/nanopass_meta_extra.scm \
                     src/core/nanopass.scm \
                     src/core/verifier.scm \
                     src/core/sast.scm \
                     src/core/sast_rule_engine.scm \
                     src/core/sast_c99_rules.scm \
                     src/core/sast_boundary_rules.scm \
                     src/core/sast_mir_taint_rules.scm \
                     src/core/sast_hygiene_rules.scm

COMPILER_BASE_PROOF = lib/proteus/axiom/diff_logic.scm \
                      lib/proteus/axiom/tactics.scm \
                      src/axiom/equiv/obs_spec.scm \
                      src/axiom/equiv/normalize.scm \
                      src/axiom/equiv/lrat_checker.scm \
                      src/axiom/equiv/bv_search.scm \
                      src/axiom/equiv/bv_solver.scm \
                      src/axiom/equiv/symexec.scm \
                      src/axiom/equiv/simulation.scm \
                      src/axiom/equiv/security_check.scm \
                      src/axiom/equiv/kernel.scm \
                      src/axiom/equiv/audit.scm \
                      src/axiom/equiv/patch_apply.scm \
                      src/axiom/typed_lir.scm \
                      src/axiom/proof_verifier.scm \
                      src/axiom/semantics_dsl.scm \
                      src/axiom/cert_export.scm \
                      src/axiom/smtlib2_export.scm \
                      src/core/pass_manager.scm \
                      src/axiom/equiv/hybrid_tv.scm \
                      src/axiom/superopt_loop.scm

COMPILER_BASE_EVAL = src/core/dataflow.scm \
                     src/core/binding.scm \
                     src/core/scope.scm \
                     src/core/eval_in_language.scm \
                     src/core/value_repr.scm \
                     src/workbench/frame.scm \
                     src/workbench/value_tagging.scm \
                     src/workbench/nan_boxing.scm \
                     src/workbench/cogen.scm \
                     src/workbench/cogen_meta_gen.scm

COMPILER_BASE_RUNTIME = src/core/calling_convention.scm \
                        src/core/sbi.scm \
                        build/stdlib_bundle.scm \
                        src/core/stdlib_shaker.scm

COMPILER_BASE = $(COMPILER_BASE_CORE) $(COMPILER_BASE_PROOF) $(COMPILER_BASE_EVAL) $(COMPILER_BASE_RUNTIME)

FRONTEND_EXPAND_PASSES = src/frontends/scheme/frontend_lang.scm \
                         src/frontends/scheme/010_library.scm \
                         src/frontends/scheme/011_polyglot_ffi.scm \
                         src/frontends/scheme/015_dsl_expander.scm \
                         src/frontends/scheme/020_macro_expander.scm \
                         src/frontends/scheme/025_top_level.scm \
                         src/frontends/scheme/026_desugar_constructors.scm \
                         src/frontends/scheme/027_desugar_conditionals.scm \
                         src/frontends/scheme/028_desugar_bindings.scm

FRONTEND_DESUGAR_PASSES = src/frontends/scheme/029_desugar_dynamic.scm \
                          src/frontends/scheme/029b_desugar_boxing.scm \
                          src/frontends/scheme/030_desugar.scm \
                          src/frontends/scheme/040_analysis.scm \
                          lib/proteus/synapse/passes/pass_helpers.scm \
                          lib/proteus/synapse/passes/pass_split_planes.scm \
                          lib/proteus/synapse/passes/pass_check_affine.scm \
                          lib/proteus/synapse/passes/pass_fbip.scm \
                          lib/proteus/synapse/passes/pass_inject_safepoints.scm

FRONTEND_OPT_PASSES = src/frontends/scheme/048_inline.scm \
                      src/frontends/scheme/049_loop_fusion.scm \
                      src/frontends/scheme/050_cp0.scm \
                      src/frontends/scheme/050b_cp0_picopass_rules.scm \
                      src/frontends/scheme/060_lvn.scm \
                      src/frontends/scheme/070_anf.scm \
                      src/frontends/scheme/072_r7rs_frontend_ssot.scm \
                      src/frontends/scheme/080a_absint_types.scm \
                      src/frontends/scheme/080b_cfa_monomorph.scm \
                      src/frontends/scheme/080_annotator.scm \
                      src/frontends/scheme/090a_rtyper_unbox.scm \
                      src/frontends/scheme/090b_tail_unroll.scm \
                      src/frontends/scheme/090_rtyper.scm \
                      src/frontends/scheme/100_contify.scm \
                      src/frontends/scheme/110_closure_convert.scm \
                      src/frontends/scheme/120a_escape_analysis.scm \
                      src/frontends/scheme/120b_stack_promotion.scm \
                      src/frontends/scheme/120c_uniqueness_region.scm \
                      src/frontends/scheme/120_alias_escape.scm \
                      src/frontends/scheme/121_sra.scm \
                      src/frontends/scheme/122_fbip_reuse.scm

FRONTEND_PASSES = $(FRONTEND_EXPAND_PASSES) $(FRONTEND_DESUGAR_PASSES) $(FRONTEND_OPT_PASSES)

LIR_CORE_PASSES = src/lir/lir_lang.scm \
                  src/lir/lir_verifier.scm \
                  src/lir/lir_parallel_move.scm \
                  src/lir/123_lir_closures.scm \
                  src/lir/124_lir_call_abi.scm \
                  src/lir/124b_lir_foreign_call.scm \
                  src/lir/125_lir_continuation.scm \
                  src/lir/126_lir_control.scm \
                  src/lir/127_lir_runtime.scm \
                  src/lir/128a_branch_fusion.scm \
                  src/lir/128b_hot_cold_split.scm \
                  src/lir/128_lir_branch_fusion.scm \
                  src/lir/129_lir_primitives.scm \
                  src/lir/130_lir.scm \
                  src/lir/131_lower_managed_dialect.scm \
                  src/lir/131_lir_safepoint.scm

LIR_SSA_PASSES = src/lir/132a_braun_ssa_core.scm \
                 src/lir/132b_c99_mem2reg.scm \
                 src/lir/132b2_c99_sra.scm \
                 src/lir/132c_mir_ssa_opts.scm \
                 src/lir/132c0_mir_egraph.scm \
                 src/lir/132c1_mir_sccp.scm \
                 src/lir/132c2_mir_gvn.scm \
                 src/lir/132c3_mir_licm.scm \
                 src/lir/132c4_mir_loop_unswitch_bce.scm \
                 src/lir/132c5_mir_loop_unroll.scm \
                 src/lir/132c6_mir_adce.scm \
                 src/lir/132c7_mir_slp_vec.scm \
                 src/lir/132c8_mir_inline.scm \
                 src/lir/132_lir_braun_ssa.scm \
                 src/lir/133a_lir_window_dse.scm

LIR_PEEP_PASSES = src/lir/133b_lir_liveness_forward.scm \
                  src/lir/133c1_regalloc_liveness.scm \
                  src/lir/133c2_regalloc_global_callfree.scm \
                  src/lir/133c2_regalloc_coloring.scm \
                  src/lir/133c3_regalloc_folds.scm \
                  src/lir/133c_lir_regalloc.scm

LIR_C99_OPT_PASSES = src/lir/133d1_c99_inliner.scm \
                     src/lir/133d2_c99_local_addr_fold.scm \
                     src/lir/133d3_c99_diamond_join.scm \
                     src/lir/133d4_c99_pco.scm \
                     src/lir/133d5_c99_ebb_cse.scm \
                     src/lir/133d6_c99_entry_dedup.scm \
                     src/lir/133d7_polyglot_inline.scm \
                     src/lir/133d_lir_c99_opt.scm \
                     src/lir/133_lir_peephole.scm \
                     src/lir/134_lir_frame_finalize.scm \
                     src/lir/135_lir_dce.scm

LIR_PASSES = $(LIR_CORE_PASSES) $(LIR_SSA_PASSES) $(LIR_PEEP_PASSES) $(LIR_C99_OPT_PASSES)

BACKEND_COMMON_SRCS = src/backends/common/backend_driver.scm \
                      src/backends/common/data_and_stubs.scm

BACKEND_X86_CODEGEN_PASSES = src/backends/common/backend_lang.scm \
                             $(BACKEND_COMMON_SRCS) \
                             src/backends/x86_64/140a_x86_isel.scm \
                             src/backends/x86_64/140f_x86_native_ext.scm \
                             src/backends/x86_64/140c_x86_layout.scm \
                             src/backends/x86_64/140d_x86_emit.scm \
                             src/backends/x86_64/140e_x86_runtime_stubs.scm \
                             src/backends/x86_64/140_backend_x86_64.scm \
                             src/backends/x86_64/141_backend_x86_gc.scm \
                             src/backends/x86_64/142_backend_x86_freestanding.scm

BACKEND_X86_PEEPHOLE_PASSES = src/backends/x86_64/143d_x86_cfg_liveness.scm \
                              src/backends/x86_64/143a_x86_peephole_rules.scm \
                              src/backends/x86_64/143b_x86_peephole_cf.scm \
                              src/backends/x86_64/143c1_x86_peephole_addr_cmp.scm \
                              src/backends/x86_64/143c2_x86_peephole_spill_fwd.scm \
                              src/backends/x86_64/143c3_x86_peephole_callee_saved.scm \
                              src/backends/x86_64/143c4_x86_peephole_mov_zext.scm \
                              src/backends/x86_64/143c5_x86_peephole_shift_fold.scm \
                              src/backends/x86_64/143c_x86_peephole_reg_mem.scm \
                              src/backends/x86_64/143e_x86_sched.scm \
                              src/backends/x86_64/143_backend_x86_peephole.scm

BACKEND_X86_ELF_PASSES = src/backends/common/elf64_builder.scm \
                         src/backends/common/elf64_strip.scm \
                         src/backends/common/ar_archive.scm \
                         src/backends/common/elf64_shared_linker.scm \
                         src/backends/common/dwarf4_builder.scm \
                         src/backends/common/native_obj_export.scm \
                         src/backends/x86_64/144a_x86_assembler.scm \
                         src/backends/x86_64/144_backend_x86_elf.scm

BACKEND_WASM_PASSES = src/backends/common/export_abi.scm \
                      src/backends/common/wasm_linker.scm \
                      src/backends/wasm/170a_wasm_stackifier.scm \
                      src/backends/wasm/170b_wasm_isel.scm \
                      src/backends/wasm/170_backend_wasm.scm \
                      src/backends/wasm/170c_wasm_wat.scm \
                      src/backends/wasm/170e_wasm_cps.scm \
                      src/backends/wasm/170d_wasm_pipeline.scm

BACKEND_AARCH64_PASSES = src/backends/aarch64/150a_aarch64_isel.scm \
                         src/backends/aarch64/150d_aarch64_native_ext.scm \
                         src/backends/aarch64/150b_aarch64_emit.scm \
                         src/backends/aarch64/150c_aarch64_runtime_stubs.scm \
                         src/backends/aarch64/153_backend_aarch64_peephole.scm \
                         src/backends/aarch64/150_backend_aarch64.scm

BACKEND_C_PASSES = src/backends/c/160a_c_runtime_header.scm \
                   src/backends/c/160b_c_isel.scm \
                   src/backends/c/160d_c_native_ext.scm \
                   src/backends/c/160c_c_export.scm \
                   src/backends/c/160_backend_c.scm

BACKEND_SCHEME_PASSES = src/backends/scheme/180a_scheme_runtime.scm \
                        src/backends/scheme/180b_scheme_isel.scm \
                        src/backends/scheme/180_backend_scheme.scm \
                        src/backends/scheme/180c_scheme_high.scm

# External R7RS-small .sld emitter kept out of BACKEND_SCHEME_PASSES so
# proteus-codegen-preview.wasm stays unaffected (+0 B) (Issue #1289).
BACKEND_SCHEME_LIB_PASSES = src/backends/scheme/180d_scheme_lib.scm \
                            src/backends/scheme/180e_scheme_lib_c_facade.scm

# Proof-Carrying Safe Rust crate exporter (--target=rust-lib, Issue #1333).
# Kept strictly in BACKEND_MULTI_TOOLS_PASSES (+0 B on Wasm budgets).
BACKEND_RUST_PASSES = src/backends/rust/190_backend_rust.scm

# Zero-cgo Pure Go package exporter (--target=go-lib, Issue #1334).
# Kept strictly in BACKEND_MULTI_TOOLS_PASSES (+0 B on Wasm budgets).
BACKEND_GO_PASSES = src/backends/go/191_backend_go.scm

# Wasm Component Model (WIT) exporter (--target=wasm-component, Issue #1336).
# Kept strictly in BACKEND_MULTI_TOOLS_PASSES (+0 B on Wasm budgets).
BACKEND_WASM_COMPONENT_PASSES = src/backends/wasm/192_backend_wasm_component.scm

# Data-parallel GPU kernel dialect & PTX/WGSL emitters (Issue #1335) +
# Heterogeneous CPU+GPU dual specialization frontend (Issue #1367).
# Kept strictly in BACKEND_MULTI_TOOLS_PASSES (+0 B on Wasm budgets).
BACKEND_GPU_PASSES = src/lir/gpu_kernel_ir.scm \
                     src/backends/gpu/195_backend_ptx.scm \
                     src/backends/gpu/196_backend_wgsl.scm \
                     src/workbench/cogen_gpu.scm

# Pure Scheme PEG Parser Generator + Direct Cogen real PEG embedding (Issue #1455).
# Kept strictly in BACKEND_MULTI_TOOLS_PASSES (+0 B on Wasm preview/compiler budgets).
BACKEND_PEG_PASSES = $(PEG_SOURCES) \
                     src/workbench/cogen_peg.scm

BACKEND_AARCH64_C_PASSES = $(BACKEND_AARCH64_PASSES) \
                           src/backends/aarch64/154a_aarch64_assembler.scm \
                           src/backends/aarch64/154_backend_aarch64_elf.scm \
                           $(BACKEND_C_PASSES)

BACKEND_MULTI_TOOLS_PASSES = $(BACKEND_SCHEME_PASSES) \
                             $(BACKEND_SCHEME_LIB_PASSES) \
                             $(BACKEND_RUST_PASSES) \
                             $(BACKEND_GO_PASSES) \
                             $(BACKEND_WASM_COMPONENT_PASSES) \
                             $(BACKEND_GPU_PASSES) \
                             $(BACKEND_PEG_PASSES) \
                             src/backends/common/export_bindings.scm \
                             src/backends/common/export_attestation.scm \
                             src/backends/common/macho64_dylib_builder.scm \
                             src/backends/common/pe64_dll_builder.scm \
                             src/core/verify/verify_text.scm \
                             src/core/verify/analyze_diff.scm \
                             src/core/verify/peephole_exhaustive_verifier.scm

BACKEND_PASSES = $(BACKEND_X86_CODEGEN_PASSES) $(BACKEND_X86_PEEPHOLE_PASSES) $(BACKEND_X86_ELF_PASSES) $(BACKEND_AARCH64_C_PASSES) $(BACKEND_WASM_PASSES) $(BACKEND_MULTI_TOOLS_PASSES)

# Declarative Wasm32 slim compiler derivation (Issue #1201)
WASM_COMPILER_BASE_SRCS = $(filter-out src/lir/lir_semantics.scm src/core/nanopass_meta_extra.scm src/core/nanopass.scm src/core/verifier.scm src/core/sast.scm src/core/sast_rule_engine.scm src/core/sast_c99_rules.scm src/core/sast_boundary_rules.scm src/core/sast_mir_taint_rules.scm src/core/sast_hygiene_rules.scm,$(COMPILER_BASE_CORE)) \
                          $(filter-out src/core/dataflow.scm src/core/eval_in_language.scm src/workbench/cogen_meta_gen.scm build/stdlib_bundle.scm src/core/stdlib_shaker.scm,$(COMPILER_BASE_EVAL) $(COMPILER_BASE_RUNTIME))

WASM_COMPILER_FRONTEND_SRCS = $(filter-out src/frontends/scheme/011_polyglot_ffi.scm src/frontends/scheme/015_dsl_expander.scm src/frontends/scheme/030_desugar.scm lib/proteus/synapse/passes/%,$(FRONTEND_EXPAND_PASSES) $(FRONTEND_DESUGAR_PASSES)) \
                              src/frontends/scheme/050_cp0.scm \
                              src/frontends/scheme/060_lvn.scm \
                              src/frontends/scheme/070_anf.scm \
                              src/frontends/scheme/100_contify.scm \
                              src/frontends/scheme/110_closure_convert.scm

WASM_COMPILER_LIR_SRCS = $(filter-out src/lir/lir_verifier.scm src/lir/124b_lir_foreign_call.scm,$(LIR_CORE_PASSES))

WASM_COMPILER_SRCS = $(PROTEUS_KERNEL_LIBS) \
                     build/wasm_stdlib_macros.scm \
                     build/proteus_stdlib_wasm_obj.scm \
                     src/core/stdlib_shaker.scm \
                     src/driver/wasm_compiler_stubs.scm \
                     $(WASM_COMPILER_BASE_SRCS) \
                     $(WASM_COMPILER_FRONTEND_SRCS) \
                     $(WASM_COMPILER_LIR_SRCS) \
                     src/lir/135_lir_dce.scm \
                     $(BACKEND_COMMON_SRCS) \
                     $(BACKEND_WASM_PASSES) \
                     src/driver/wasm_compiler_main.scm

# Declarative Wasm32 Multi-Target Codegen Preview derivation (Issue #1236)
WASM_CODEGEN_PREVIEW_SRCS = $(PROTEUS_KERNEL_LIBS) \
                            build/wasm_stdlib_macros.scm \
                            build/wasm_preview_stdlib_bundle.scm \
                            src/core/stdlib_shaker.scm \
                            src/driver/wasm_codegen_preview_stubs.scm \
                            $(filter-out src/core/sbi.scm src/workbench/nan_boxing.scm src/workbench/value_tagging.scm,$(WASM_COMPILER_BASE_SRCS)) \
                            $(WASM_COMPILER_FRONTEND_SRCS) \
                            $(WASM_COMPILER_LIR_SRCS) \
                            src/lir/135_lir_dce.scm \
                            src/backends/common/export_abi.scm \
                            $(filter-out src/backends/x86_64/140f_x86_native_ext.scm,$(BACKEND_X86_CODEGEN_PASSES)) \
                            $(filter-out src/backends/aarch64/150d_aarch64_native_ext.scm src/backends/aarch64/153_backend_aarch64_peephole.scm,$(BACKEND_AARCH64_PASSES)) \
                            $(filter-out src/backends/c/160c_c_export.scm src/backends/c/160d_c_native_ext.scm,$(BACKEND_C_PASSES)) \
                            $(BACKEND_SCHEME_PASSES) \
                            $(filter-out src/backends/scheme/180e_scheme_lib_c_facade.scm,$(BACKEND_SCHEME_LIB_PASSES)) \
                            src/driver/wasm_codegen_preview_main.scm

# Declarative Wasm32 C99 Compiler & Checked LIR VM derivation (Issue #1237)
WASM_CC_SRCS = $(PROTEUS_KERNEL_LIBS) \
               src/core/helpers.scm \
               src/core/diagnostic.scm \
               src/core/primitives.scm \
               src/lir/lir_program_accessors.scm \
               src/lir/lir_inline_asm.scm \
               src/lir/lir_op_meta.scm \
               src/lir/lir_semantics.scm \
               src/lir/lir_parallel_move.scm \
               src/lir/132a_braun_ssa_core.scm \
               src/lir/132b_c99_mem2reg.scm \
               src/core/nanopass_meta.scm \
               src/core/nanopass_meta_extra.scm \
               src/core/binding.scm \
               src/core/scope.scm \
               src/core/calling_convention.scm \
               lib/proteus/axiom/diff_logic.scm \
               src/driver/wasm_cc_stubs.scm \
               $(PEG_SOURCES) \
               $(C99_FRONTEND_SOURCES) \
               src/vm/lir_interpreter.scm \
               src/driver/wasm_cc_main.scm

PASSES_LIB = $(COMPILER_BASE) $(FRONTEND_PASSES) $(LIR_PASSES) $(BACKEND_PASSES)

PASSES = $(PASSES_LIB) src/driver/driver.scm

NANOPASS_TESTS = tests/passes/test_000_compiler_diagnostics.scm \
                 tests/passes/test_power_assert.scm \
                 tests/passes/test_traceback.scm \
                 tests/passes/test_010_library.scm \
                 tests/passes/test_015_dsl_expander.scm \
                 tests/passes/test_020_macro_expander.scm \
                 tests/passes/test_025_top_level.scm \
                 tests/passes/test_026_desugar_constructors.scm \
                 tests/passes/test_027_desugar_conditionals.scm \
                 tests/passes/test_028_desugar_bindings.scm \
                 tests/passes/test_029_desugar_dynamic.scm \
                 tests/passes/test_030_desugar.scm \
                 tests/passes/test_040_analysis.scm \
                 tests/passes/test_050_cp0.scm \
                 tests/passes/test_060_lvn.scm \
                 tests/passes/test_070_anf.scm \
                 tests/passes/test_080_annotator.scm \
                 tests/passes/test_090_rtyper.scm \
                 tests/passes/test_100_contify.scm \
                 tests/passes/test_110_closure_convert.scm \
                 tests/passes/test_120_alias_escape.scm \
                 tests/passes/test_123_lir_closures.scm \
                 tests/passes/test_124_lir_call_abi.scm \
                 tests/passes/test_125_lir_continuation.scm \
                 tests/passes/test_126_lir_control.scm \
                 tests/passes/test_127_lir_runtime.scm \
                 tests/passes/test_128_lir_branch_fusion.scm \
                 tests/passes/test_lir_picopass_synthesis.scm \
                 tests/passes/test_129_lir_primitives.scm \
                 tests/passes/test_130_lir.scm \
                 tests/passes/test_131_lir_safepoint.scm \
                 tests/passes/test_132_lir_braun_ssa.scm \
                 tests/passes/test_133_lir_peephole.scm \
                 tests/passes/test_140_backend_x86_64.scm \
                 tests/passes/test_141_backend_x86_gc.scm \
                 tests/passes/test_142_backend_x86_freestanding.scm \
                 tests/passes/test_143_backend_x86_peephole.scm \
                 tests/passes/test_150_backend_aarch64.scm \
                 tests/passes/test_160_backend_c.scm \
                 tests/passes/test_extern_symbols.scm

PASS_COMMON = tests/passes/common.scm


# --- Pure Scheme PEG Parser Generator Tests (Issue #894 / #948) ---
PEG_SOURCES = src/peg/runtime.scm src/peg/compiler/ast.scm src/peg/compiler/optimizer.scm src/peg/compiler/parser.scm src/peg/compiler/codegen.scm src/peg/compiler/emit_scheme.scm src/peg/compiler/generated_meta_parser.scm src/peg/peg.scm

# C99 Frontend 2-Layer Split (Issue #1270 / DSN-33-50 Phase F0-c):
#   1. C99_PARSE_SEMA_SOURCES: header/type/ABI extraction & semantic analysis (zero LIR lowering / VM deps)
#   2. C99_LOWER_SOURCES: runtime builtins, fast C runtime, MIR/ABI/inline-asm lowering & static data emission
# Note: $(PEG_SOURCES) moved to BACKEND_MULTI_TOOLS_PASSES (Issue #1455) so proteus-boot/proteus-cogen
# and proteus-cc share a single copy with zero duplication.
C99_PARSE_SEMA_SOURCES = src/frontends/c99/c_lang.scm \
                         src/frontends/c99/float_ieee754.scm \
                         src/frontends/c99/type_layout.scm \
                         src/frontends/c99/c99_stage_poly.scm \
                         src/frontends/c99/parser.scm \
                         src/frontends/c99/generated_c99_parser.scm \
                         src/frontends/c99/lexer.scm \
                         src/frontends/c99/preprocessor.scm \
                         src/frontends/c99/sema.scm

C99_LOWER_SOURCES = lib/core/c_runtime_builtins.scm \
                    src/runtime/c99_fast_rt.scm \
                    src/frontends/c99/c99_lower_mir.scm \
                    src/frontends/c99/c99_lower_abi.scm \
                    src/frontends/c99/c99_lower_inline_asm.scm \
                    src/frontends/c99/lower_to_lir.scm \
                    src/frontends/c99/c99_subset_cogen.scm

C99_FRONTEND_SOURCES = $(C99_PARSE_SEMA_SOURCES) $(C99_LOWER_SOURCES)

# Python 3.12 Frontend Preparation Foundation (Issue #1461 / DSN-33-11 §4.5, Phase Py0).
# Kept strictly out of PASSES_LIB / WASM_*_SRCS so proteus-boot, Scheme codegen, C99,
# and browser Wasm budgets remain 100% invariant (+0 B / 0 diff).
PEG_TOKEN_SOURCES = src/peg/token_runtime.scm
PYTHON_FRONTEND_PREP_SOURCES = $(PEG_TOKEN_SOURCES) \
                               src/frontends/python/py_lang.scm \
                               src/frontends/python/tokenizer.scm \
                               src/frontends/python/scope_legb.scm \
                               src/frontends/python/frontend_prep.scm
