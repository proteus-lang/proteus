.DEFAULT_GOAL := all

.PHONY: all test test_fast verify_pages emit_c_windows_cases check_scheme_no_diff test_x86_peephole_cfg_failclosed test_scheme_shards test_scheme_shard_1 test_scheme_shard_2 test_scheme_shard_3 test_scheme_shard_4 test_scheme_shard_5 test_c99_e2e_shells test_sh_c99_gnu_ext test_sh_c99_struct_union_layout test_sh_c99_pointers_and_escape test_sh_c99_funcptr_and_switch_cfg test_sh_c99_stdarg test_sh_c99_setjmp_longjmp test_sh_c99_bounds_sanitizer test_sh_c99_floating_point test_sh_sse2_xmm_abi test_sh_c99_e2e test_sh_c99_pch_opt test_sh_elf_static_linker test_aot test_jit test_c test_c_backend_multi_os_osal test_aarch64 test_aarch64_elf_e2e test_aarch64_env test_aarch64_qemu test_freestanding bootstrap bootstrap_modular bootstrap_quick quick bootstrap_diagnose test_bootstrap_diagnostics bootstrap_verify clean distclean run_42 run_c_42 core compiler test_nanopass test_passes test_verifier test_lir_verifier test_lir_frame_verifier test_pass_manager test_pass_manager_cache_invalidation test_profiler test_dataflow test_scope test_runtime test_annotator test_lvn test_rtyper test_contify test_alias_escape test_lir test_lir_suite test_backend test_hierarchical stage1 stage2 stage3 bootstrap_stage1 bootstrap_stage2 bootstrap_stage3 jit bin run_jit bench bench_baseline bench_verify demo \
        test_delimcc test_tracer test_jit_tracer test_auto_instrument test_jit_annotations test_optimizer test_jit_optimizer test_jit_buffer test_guard_elimination test_bridge test_examples test_exceptions test_values test_call_cc test_eqv test_syntax_rules test_let_syntax test_ports test_record test_promise test_case_lambda test_stdlib test_base_procedures test_srfi1 test_srfi_133 test_srfi_151 test_srfi_143 test_srfi_144 test_srfi_159 test_srfi_160 test_yellow_docket_macros test_srfi_115 test_srfi_180 test_srfi_214 test_srfi_101 test_srfi_135 test_gc_ephemeron test_hashtable test_letrec_star test_file_port test_string_to_number test_max_min test_format test_sort test_printer test_char test_r7rs_cond_expand test_r7rs_include_ci test_r7rs_bytevector_ports test_r7rs_time test_srfi_141_division test_srfi_111_boxes test_srfi_145_assume test_srfi_64 test_srfi_78 test_srfi_194 test_srfi_252 test_srfi_35 test_srfi_88 test_srfi_89 test_srfi_139 test_srfi_166 test_srfi_178 test_srfi_179 test_srfi_188 test_srfi_190 test_srfi_196 test_srfi_209 test_srfi_210 test_srfi_212 test_srfi_213 test_srfi_216 test_srfi_217 test_srfi_222 test_srfi_223 test_srfi_224 test_srfi_225 test_srfi_228 test_srfi_extended test_proteus_property test_bignum test_ieee754 test_gc_growth test_gc_profile test_gc_hybrid test_gc_stress test_gc_stats \
        test_split_link test_incremental test_differential_elf test_builtin_as test_builtin_ld test_builtin_strip_ar test_onestep_compile lint_sexpr test_lint_sexpr lint_dockerfile test_lint_dockerfile ci_preflight verify_module_headers test_verify_module_headers verify_md_links test_verify_md_links test_opt_o2 test_opt_o3 test_opt_o4 test_opt_o5 test_reader_eof test_arena test_atomic test_queue test_channel test_boundary test_epoch test_context_switch test_context_switch_aarch64 test_scheduler test_multithread_scheduler test_links_monitors test_task_mailbox test_let_it_crash test_supervisor test_futex test_registry test_crash_logger test_io_uring test_concurrency_osal test_preemption test_eval_adapter test_concurrency_harness test_concurrency_ci test_concurrency_stress test_asm_emit_parity test_pass_split_planes test_pass_check_affine test_pass_fbip test_pass_inline_hotpath test_pass_inject_safepoints test_synapse_dual_plane_e2e test_nanopass_source_span test_diagnostic_reporter test_eval_in_language test_stage_dict test_psds_provenance test_eval_in_stage test_single_source_oracle test_bta_lattice test_speculative_trap_demotion test_csp_boundary_validator test_specialization_widening test_nanopass_stagepoly_lang test_stage_poly_lower test_grammar_conformance_assertion test_stage_oracle test_residual_contification test_freeze_graph_rodata test_dataplane_tag_stripping test_futamura_projection test_case_a_compositional_eval test_case_b_meta_tracing_jit_eval test_case_c_offline_futamura_cogen test_quadruple_futamura_oracle test_futamura_triad_security test_compile_and_go_interp test_residual_anf_to_lir test_self_hosting_fixed_point test_typed_lir test_braun_ssa_arbitrary_cfg test_loop_unswitch_bce test_lir_overflow_and_unsigned test_sysv_abi_calls test_elf_sections_and_reloc test_gc_sections_tree_shaking test_fuzz_lir test_ir_mutation_dast_smoke test_lir_interpreter test_lir_semantics test_pass_vm_tv test_self_sast test_lir_dialect_separation test_parallel_move_resolver test_value_representation test_scope_and_binding test_inline_asm test_ir_serialization test_polyglot_dispatch test_backend_opcode_conformance test_backend_common_shared test_c_ubsan_diff test_aarch64_b3 test_aarch64_parity test_backend_4way_diff test_backend_5way_diff test_typed_mir_wasm_c_diff test_scheme_backend_s0 test_scheme_backend_s1 test_scheme_backend_s15 test_c_derived_sld_factory test_polyglot_f1_f2 test_polyglot_f4_opt_and_shadow test_dual_mode_sld test_scheme_backend_s2 test_scheme_backend_s3 test_workbench_frame test_workbench_tagging test_workbench_cogen \
        test_workbench_dwarf test_guest_dwarf_unwind_e2e test_workbench_cti_ql_e2e test_gen_lib_registry test_gen_stdlib_bundle test_proteus_workbench_libs test_mini_rules_e2e test_ai_repair_protocol test_proteus_guide test_cogen_verify_oracle test_cogen_oracle_fuzz_shrink test_cogen_rodata_and_cache_perf test_cogen_dslc_multi_target_export test_cogen_heterogeneous_gpu test_cogen_dsl_security_policy test_cogen_peg_loop_mem test_cogen_fixpoint test_regalloc_global_box_spill test_c_lib_ffi_e2e test_shared_lib_packaging test_self_hosted_elf_shared_linker test_self_hosted_macho_pe_dll test_export_bindings_e2e test_export_attestation test_native_obj_export_mode2 test_wasm_unified_zero_clang test_wasm_via_c_e2e test_wasm_via_c_runtime_e2e test_proteus_vm_wasm_e2e wasm-vm test_proteus_net_vm_wasm_e2e wasm-net-vm test_proteus_compiler_wasm_e2e wasm-compiler wasm-stdlib test_proteus_codegen_preview_wasm_e2e wasm-codegen-preview test_proteus_cc_wasm_e2e wasm-cc test_wasm_native_e2e test_wasm_js_e2e test_wasm_linker_gc_sections_e2e test_wasm_pipeline_parity_e2e test_wasm_e2e verify_wasm_stubs_parity test_playground_r7rs_wasm test_playground_site_e2e verify_public_claims sync_public_claims \
        generate_peg_meta_parser test_peg_meta_parser_freshness test_peg test_peg_runtime test_peg_compiler test_peg_self_hosting test_peg_emit_scheme test_peg_self_hosting_aot test_peg_cpython_e2e test_peg_grammars test_python_prep test_c99_peg_grammar test_c99_lexer test_c99_preprocessor test_c99_parser test_c99_parse_sema_standalone test_c99_gnu_ext test_c99_int_lowering test_c99_struct_union_layout test_c99_pointers_and_escape test_c99_funcptr_and_switch_cfg test_c99_stdarg test_c99_setjmp_longjmp test_c99_bounds_sanitizer test_c99_lir_vm_checked test_c99_floating_point test_sse2_xmm_abi test_fuzz_xmm_float test_c99_e2e test_c99_pco_e2e test_c99_dwarf_debug test_c99_gcc_abi_audit test_c99_stdlib_headers test_c99_gauche_g1_compat test_c99_gauche_g2_features test_c99_gauche_g3_regressions test_gauche_core_check test_gauche_cross_bootstrap_ddc test_c99_boehm_gc_compat test_gauche_boehm_gc test_c99_fpic_shared test_gauche_fpic_ext probe_cpython_p0 test_c99_lua_idioms test_c99_pch_opt test_c_ddc_unit test_c_ddc test_elf_static_linker test_emi_csmith_diff prefetch_third_party test_post_pass_checkers test_ir_verify_v2_bridge test_hir_verify_v3 test_c99_sema_sast_v3 test_axiom_audit test_axiom_trace_refinement test_sysv_abi_fuzz test_sh_sysv_abi_fuzz compile_musl compile_lua test_lua_e2e profile_lua proteus-cc test_proteus_cc_native test_c99_large_tu_budget test_cpython_tu_budget test_c99_tls_le test_c99_tls_pic test_c99_computed_goto test_cpython_p3 test_cpython_p4 test_cpython_official_smoke test_cpython_official_core test_cpython_official_full test_bisect_cpython_self test_compiler_emit_perf_and_determinism test_compile_peak_rss_and_spec_budget test_proteus_boot_phase1_opt test_proteus_boot_phase2_opt \
        bootstrap_pure bootstrap_pure_elf bootstrap_pure_tools test_pure_bootstrap \
        bootstrap_verify_modular bootstrap_verify_monolithic generate_spec_lir test_self_sast self_sast test_proof_dsl proof_check stage0_gate verify_compiler_kernel_boundary verify_kernel_boundary test_kernel_abi_and_jit_intrinsics test_interp_profiles test_numeric_tower_pbt test_reader_printer_pbt test_synapse_state_pbt test_nanopass_pbt test_pbt_smoke fuzz_pbt_deep test_self_dast_smoke test_ir_verify_fast test_ir_verify_parallel fuzz_self_dast_deep cng test_r7rs_traceability test_verify_r7rs_traceability test_run_r7rs_jit_cng test_r7rs_jit_cng test_r7rs_vm_cng test_r7rs_aot test_r7rs_define_macro_loader verify_symtab_collisions test_symbol_hash_collision test_interpreter_resource_limits test_interpreter_stdout_exit test_interpreter_cli_common test_interpreter_gauche_compat_cli test_interpreter_output_modes test_ucng_cache test_bench_drivers test_library_search_path test_quality_gates_parallel test_rebuild_cascades test_proteus_build_orchestrator install bootstrap_with_proteus_vm bootstrap_with_proteus_jit bootstrap_with_proteus_no_jit bootstrap_with_proteus_cng

.DELETE_ON_ERROR:

AS ?= as
LD ?= ld
OBJCOPY ?= objcopy
STRIP ?= strip
ASFLAGS ?= --64
LDFLAGS ?= -m elf_x86_64 -static --gc-sections
CC ?= gcc

# Issue #952: Split debug symbols (.symtab / .strtab) into <bin>.debug and strip release binary.
# Preserves allocatable runtime sections (proteus_symtab_sec, proteus_globals_sec) and attaches .gnu_debuglink.
define STRIP_WITH_DEBUG
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; } && [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --strip --strip-all $(1); \
	elif [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; } && [ -x "$(PROTEUS_BOOT)" ] && env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --strip --strip-all $(1) 2>/dev/null; then \
		true; \
	elif [ "$(BOOTSTRAP_PURE)" != "1" ] && command -v $(OBJCOPY) >/dev/null 2>&1 && command -v $(STRIP) >/dev/null 2>&1 && command -v readelf >/dev/null 2>&1 && readelf -S $(1) 2>/dev/null | grep -q "\.symtab"; then \
		rm -f $(1).debug && \
		$(OBJCOPY) --only-keep-debug $(1) $(1).debug && \
		$(STRIP) --strip-all $(1) && \
		(cd $(dir $(1)) && $(OBJCOPY) --add-gnu-debuglink=$(notdir $(1)).debug $(notdir $(1))); \
	fi
endef
CFLAGS = -Wall -Wextra -O0 -g
CFLAGS_JIT = -no-pie -Wall -O2

# Pure self-hosting toolchain toggle (Issue #995)
BOOTSTRAP_PURE ?= 0
BOOTSTRAP_IN_MEMORY ?= 0
BOOTSTRAP_HOST_TOOLS ?= 0
USE_BUILTIN_TOOLS ?= $(if $(filter 1,$(BOOTSTRAP_HOST_TOOLS)),0,1)

# Installation prefix & static embedding / library profile toggle (Issues #1148 / #1184)
PREFIX ?= /usr/local
DESTDIR ?=
PROTEUS_STATIC_EMBED ?= 0
PROTEUS_LIB_PROFILE ?= standard
ifeq ($(PROTEUS_STATIC_EMBED),1)
PROTEUS_LIB_PROFILE := full
endif
ifeq ($(filter minimal standard full wasm-minimal wasm-compiler,$(PROTEUS_LIB_PROFILE)),)
$(error Invalid PROTEUS_LIB_PROFILE='$(PROTEUS_LIB_PROFILE)' (expected minimal, standard, full, wasm-minimal, or wasm-compiler))
endif
ifeq ($(PROTEUS_LIB_PROFILE),full)
PROTEUS_STATIC_EMBED := 1
endif
export PROTEUS_STATIC_EMBED
export PROTEUS_LIB_PROFILE

# AArch64 Cross-Toolchain & QEMU Emulation
CROSS_AS_AARCH64 ?= aarch64-linux-gnu-as
CROSS_LD_AARCH64 ?= aarch64-linux-gnu-ld
CROSS_CC_AARCH64 ?= aarch64-linux-gnu-gcc
QEMU_AARCH64 ?= $(shell command -v qemu-aarch64 2>/dev/null || command -v qemu-aarch64-static 2>/dev/null)

# Windows x64 Cross-Toolchain (MinGW-w64) & Wine Emulation (Issue #694)
CROSS_CC_WIN64 ?= x86_64-w64-mingw32-gcc
CROSS_AS_WIN64 ?= x86_64-w64-mingw32-as
CROSS_LD_WIN64 ?= x86_64-w64-mingw32-ld
WINE64 ?= $(shell command -v wine64 2>/dev/null || command -v wine 2>/dev/null || if [ -x /usr/lib/wine/wine64 ]; then echo /usr/lib/wine/wine64; fi)

%.o: %.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

ROOT_DIR = $(CURDIR)
PYTHON = $(shell if [ -x $(ROOT_DIR)/.venv/bin/python ]; then echo $(ROOT_DIR)/.venv/bin/python; else echo python3; fi)
ILISP = $(PYTHON) -m ilisp
PROTEUS_BOOT ?= bin/proteus-boot
GOSH_BIN = $(shell command -v gosh 2>/dev/null)
USE_GOSH ?= $(if $(GOSH_BIN),1,0)
VERIFY_GOSH_COMPAT ?= 0
ifeq ($(USE_GOSH),1)
RUN_SCHEME = $(GOSH_BIN) -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I $(CURDIR) -I $(ROOT_DIR)
else
RUN_SCHEME = PYTHONPATH=$(ROOT_DIR) $(ILISP)
endif
HOST_OS ?= $(shell uname -s)
HOST_ARCH ?= $(shell uname -m)
ifeq ($(HOST_OS)-$(HOST_ARCH),Linux-x86_64)
HOST_NATIVE_X86_64 ?= 1
else
HOST_NATIVE_X86_64 ?= 0
endif
export PROTEUS_GC_PROFILE ?= compiler

# --- 処理系エンジンの決定 (Linux x86-64 上で PROTEUS_BOOT または PROTEUS_MODULAR があれば優先、それ以外では RUN_SCHEME を使用) ---
ifeq ($(HOST_NATIVE_X86_64),1)
ifeq ($(shell test -x $(PROTEUS_BOOT) && echo yes),yes)
    PROTEUS_COMPILER ?= env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) <
    COMPILER_DEP = $(PROTEUS_BOOT)
    USE_NATIVE_BOOT = 1
else ifeq ($(shell test -x build/proteus-modular && echo yes),yes)
    PROTEUS_COMPILER ?= env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular <
    COMPILER_DEP = build/proteus-modular
    USE_NATIVE_BOOT = 1
else
    PROTEUS_COMPILER ?= $(RUN_SCHEME) build/compiler.scm <
    COMPILER_DEP =
    USE_NATIVE_BOOT = 0
endif
else
    PROTEUS_COMPILER ?= $(RUN_SCHEME) build/compiler.scm <
    COMPILER_DEP =
    USE_NATIVE_BOOT = 0
endif

# Opt-in strict compiler-binary rebuild propagation (Issue #1430).
# Default 0 treats compiler binaries as order-only prerequisites on GC/C99 modules
# and standalone AOT helper/verifier tools so single-file edits and git checkouts
# do not trigger full 19-module or 7-tool rebuild cascades. Set STRICT_COMPILER_DEP=1
# after ABI/GC-layout-breaking compiler changes to force full recompilation.
STRICT_COMPILER_DEP ?= 0
COMPILER_DEP_PIPE := $(if $(filter 1,$(STRICT_COMPILER_DEP)),,|)

# --- スクリプト実行エンジンの決定 (Linux x86-64 では bin/proteus -> bin/proteus-vm を優先し、暗黙の gosh フォールバックを廃止; Issue #1415) ---
ifeq ($(HOST_NATIVE_X86_64),1)
ifeq ($(shell test -x bin/proteus && echo yes),yes)
    RUN_PROTEUS_SCRIPT = ./bin/proteus
    RUN_PROTEUS_SCRIPT_DEP =
else ifeq ($(USE_NATIVE_BOOT),1)
ifneq ($(FULL_BOOTSTRAP),1)
    RUN_PROTEUS_SCRIPT = ./bin/proteus-vm
    RUN_PROTEUS_SCRIPT_DEP = bin/proteus-vm
else
    RUN_PROTEUS_SCRIPT = $(RUN_SCHEME)
    RUN_PROTEUS_SCRIPT_DEP =
endif
else
    RUN_PROTEUS_SCRIPT = $(RUN_SCHEME)
    RUN_PROTEUS_SCRIPT_DEP =
endif
else
    RUN_PROTEUS_SCRIPT = $(RUN_SCHEME)
    RUN_PROTEUS_SCRIPT_DEP =
endif

# --- 短命スクリプト/単体テスト向け VM ランナー (Issue #1438: bin/proteus-vm -> bin/proteus -> RUN_SCHEME) ---
RUN_PROTEUS_VM = $(RUN_SCHEME)
RUN_PROTEUS_VM_DEP =
ifeq ($(HOST_NATIVE_X86_64),1)
ifneq ($(FULL_BOOTSTRAP),1)
ifneq ($(wildcard bin/proteus-vm),)
    RUN_PROTEUS_VM = ./bin/proteus-vm
    RUN_PROTEUS_VM_DEP =
else ifneq ($(wildcard bin/proteus),)
    RUN_PROTEUS_VM = ./bin/proteus
    RUN_PROTEUS_VM_DEP =
else ifeq ($(USE_NATIVE_BOOT),1)
    RUN_PROTEUS_VM = ./bin/proteus-vm
    RUN_PROTEUS_VM_DEP = bin/proteus-vm
endif
endif
endif

PROTEUS_TOOLS_MODE ?= auto
UCNG_TOOLS_CACHE ?= build/ucng_cache
RUN_CNG_TOOL = ./bin/proteus --mode=cng --cng-whole-module --ucng-cache $(UCNG_TOOLS_CACHE)
USE_CNG_TOOLS := 0
ifeq ($(HOST_NATIVE_X86_64),1)
ifneq ($(FULL_BOOTSTRAP),1)
ifeq ($(PROTEUS_TOOLS_MODE),cng)
    USE_CNG_TOOLS := 1
else ifeq ($(PROTEUS_TOOLS_MODE),auto)
ifneq ($(wildcard bin/proteus),)
    USE_CNG_TOOLS := 1
endif
endif
endif
endif

ifeq ($(USE_CNG_TOOLS),1)
    RUN_PROTEUS_CNG = $(RUN_CNG_TOOL)
    RUN_PROTEUS_CNG_DEP =
else
    RUN_PROTEUS_CNG = $(RUN_PROTEUS_SCRIPT)
    RUN_PROTEUS_CNG_DEP = $(RUN_PROTEUS_SCRIPT_DEP)
endif

ifeq ($(USE_CNG_TOOLS),1)
    LINT_SEXPR_DEP = scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm
    LINT_SEXPR_CMD = $(RUN_CNG_TOOL) -l scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm
    VERIFY_MODULE_HEADERS_DEP = scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm
    VERIFY_MODULE_HEADERS_CMD = $(RUN_CNG_TOOL) -l scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm
    VERIFY_R7RS_TRACEABILITY_DEP = scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm
    VERIFY_R7RS_TRACEABILITY_CMD = $(RUN_CNG_TOOL) -l scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm
    GEN_LIB_REGISTRY_DEP = scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
    GEN_LIB_REGISTRY_CMD = $(RUN_CNG_TOOL) -l scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
    GEN_STDLIB_BUNDLE_DEP = scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm
    GEN_STDLIB_BUNDLE_CMD = $(RUN_CNG_TOOL) -l scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm
    VERIFY_MD_LINKS_DEP = scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm
    VERIFY_MD_LINKS_CMD = $(RUN_CNG_TOOL) -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm
    VERIFY_PUBLIC_CLAIMS_DEP = lib/core/json.scm scripts/verify_sha256_core.scm scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm
    VERIFY_PUBLIC_CLAIMS_CMD = $(RUN_CNG_TOOL) -l lib/core/json.scm -l scripts/verify_sha256_core.scm -l scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm
    VERIFY_PAGES_SITE_DEP = lib/core/json.scm scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm
    VERIFY_PAGES_SITE_CMD = $(RUN_CNG_TOOL) -l lib/core/json.scm -l scripts/verify_sha256_core.scm -l scripts/gen_playground_r7rs_samples_core.scm -l scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm
    GEN_PLAYGROUND_R7RS_SAMPLES_DEP = scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm
    GEN_PLAYGROUND_R7RS_SAMPLES_CMD = $(RUN_CNG_TOOL) -l scripts/verify_sha256_core.scm -l scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm
    VERIFY_WASM_STUBS_PARITY_DEP = scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm
    VERIFY_WASM_STUBS_PARITY_CMD = $(RUN_CNG_TOOL) -l scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm
    VERIFY_BACKEND_OPCODE_CONFORMANCE_DEP = scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm
    VERIFY_BACKEND_OPCODE_CONFORMANCE_CMD = $(RUN_CNG_TOOL) -l scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm
    VERIFY_SYMTAB_COLLISIONS_DEP = scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm
    VERIFY_SYMTAB_COLLISIONS_CMD = $(RUN_CNG_TOOL) -l scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm
    GEN_INTERP_SBI_DEP = scripts/gen_interp_sbi.scm
    GEN_INTERP_SBI_CMD = $(RUN_CNG_TOOL) scripts/gen_interp_sbi.scm
    EMBED_C99_GRAMMAR_DEP = scripts/embed_c99_grammar.scm
    EMBED_C99_GRAMMAR_CMD = $(RUN_CNG_TOOL) scripts/embed_c99_grammar.scm
else ifeq ($(USE_NATIVE_BOOT),1)
ifneq ($(FULL_BOOTSTRAP),1)
    LINT_SEXPR_DEP = build/lint_sexpr
    LINT_SEXPR_CMD = ./build/lint_sexpr
    VERIFY_MODULE_HEADERS_DEP = build/verify_module_headers
    VERIFY_MODULE_HEADERS_CMD = ./build/verify_module_headers
    VERIFY_R7RS_TRACEABILITY_DEP = build/verify_r7rs_traceability
    VERIFY_R7RS_TRACEABILITY_CMD = ./build/verify_r7rs_traceability
    GEN_LIB_REGISTRY_DEP = build/gen_lib_registry
    GEN_LIB_REGISTRY_CMD = ./build/gen_lib_registry
    GEN_STDLIB_BUNDLE_DEP = build/gen_stdlib_bundle
    GEN_STDLIB_BUNDLE_CMD = ./build/gen_stdlib_bundle
    VERIFY_MD_LINKS_DEP = build/verify_markdown_links
    VERIFY_MD_LINKS_CMD = ./build/verify_markdown_links
    VERIFY_PUBLIC_CLAIMS_DEP = build/verify_public_claims
    VERIFY_PUBLIC_CLAIMS_CMD = ./build/verify_public_claims
    VERIFY_PAGES_SITE_DEP = build/verify_pages_site
    VERIFY_PAGES_SITE_CMD = ./build/verify_pages_site
    GEN_PLAYGROUND_R7RS_SAMPLES_DEP = build/gen_playground_r7rs_samples
    GEN_PLAYGROUND_R7RS_SAMPLES_CMD = ./build/gen_playground_r7rs_samples
    VERIFY_WASM_STUBS_PARITY_DEP = build/verify_wasm_stubs_parity
    VERIFY_WASM_STUBS_PARITY_CMD = ./build/verify_wasm_stubs_parity
    VERIFY_BACKEND_OPCODE_CONFORMANCE_DEP = build/verify_backend_opcode_conformance
    VERIFY_BACKEND_OPCODE_CONFORMANCE_CMD = ./build/verify_backend_opcode_conformance
    VERIFY_SYMTAB_COLLISIONS_DEP = build/verify_symtab_collisions
    VERIFY_SYMTAB_COLLISIONS_CMD = ./build/verify_symtab_collisions
    GEN_INTERP_SBI_DEP = build/gen_interp_sbi
    GEN_INTERP_SBI_CMD = ./build/gen_interp_sbi
    EMBED_C99_GRAMMAR_DEP = build/embed_c99_grammar
    EMBED_C99_GRAMMAR_CMD = ./build/embed_c99_grammar
else
    LINT_SEXPR_DEP = scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm
    LINT_SEXPR_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm
    VERIFY_MODULE_HEADERS_DEP = scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm
    VERIFY_MODULE_HEADERS_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm
    VERIFY_R7RS_TRACEABILITY_DEP = scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm
    VERIFY_R7RS_TRACEABILITY_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm
    GEN_LIB_REGISTRY_DEP = scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
    GEN_LIB_REGISTRY_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
    GEN_STDLIB_BUNDLE_DEP = scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm
    GEN_STDLIB_BUNDLE_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm
    VERIFY_MD_LINKS_DEP = scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm
    VERIFY_MD_LINKS_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm
    VERIFY_PUBLIC_CLAIMS_DEP = lib/core/json.scm scripts/verify_sha256_core.scm scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm
    VERIFY_PUBLIC_CLAIMS_CMD = $(RUN_PROTEUS_SCRIPT) -l lib/core/json.scm -l scripts/verify_sha256_core.scm -l scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm
    VERIFY_PAGES_SITE_DEP = lib/core/json.scm scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm
    VERIFY_PAGES_SITE_CMD = $(RUN_PROTEUS_SCRIPT) -l lib/core/json.scm -l scripts/verify_sha256_core.scm -l scripts/gen_playground_r7rs_samples_core.scm -l scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm
    GEN_PLAYGROUND_R7RS_SAMPLES_DEP = scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm
    GEN_PLAYGROUND_R7RS_SAMPLES_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_sha256_core.scm -l scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm
    VERIFY_WASM_STUBS_PARITY_DEP = scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm
    VERIFY_WASM_STUBS_PARITY_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm
    VERIFY_BACKEND_OPCODE_CONFORMANCE_DEP = scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm
    VERIFY_BACKEND_OPCODE_CONFORMANCE_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm
    VERIFY_SYMTAB_COLLISIONS_DEP = scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm
    VERIFY_SYMTAB_COLLISIONS_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm
    GEN_INTERP_SBI_DEP = scripts/gen_interp_sbi.scm
    GEN_INTERP_SBI_CMD = $(RUN_PROTEUS_SCRIPT) scripts/gen_interp_sbi.scm
    EMBED_C99_GRAMMAR_DEP = scripts/embed_c99_grammar.scm
    EMBED_C99_GRAMMAR_CMD = $(RUN_PROTEUS_SCRIPT) scripts/embed_c99_grammar.scm
endif
else
    LINT_SEXPR_DEP = scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm
    LINT_SEXPR_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm
    VERIFY_MODULE_HEADERS_DEP = scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm
    VERIFY_MODULE_HEADERS_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm
    VERIFY_R7RS_TRACEABILITY_DEP = scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm
    VERIFY_R7RS_TRACEABILITY_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm
    GEN_LIB_REGISTRY_DEP = scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
    GEN_LIB_REGISTRY_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
    GEN_STDLIB_BUNDLE_DEP = scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm
    GEN_STDLIB_BUNDLE_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm
    VERIFY_MD_LINKS_DEP = scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm
    VERIFY_MD_LINKS_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm
    VERIFY_PUBLIC_CLAIMS_DEP = lib/core/json.scm scripts/verify_sha256_core.scm scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm
    VERIFY_PUBLIC_CLAIMS_CMD = $(RUN_PROTEUS_SCRIPT) -l lib/core/json.scm -l scripts/verify_sha256_core.scm -l scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm
    VERIFY_PAGES_SITE_DEP = lib/core/json.scm scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm
    VERIFY_PAGES_SITE_CMD = $(RUN_PROTEUS_SCRIPT) -l lib/core/json.scm -l scripts/verify_sha256_core.scm -l scripts/gen_playground_r7rs_samples_core.scm -l scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm
    GEN_PLAYGROUND_R7RS_SAMPLES_DEP = scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm
    GEN_PLAYGROUND_R7RS_SAMPLES_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_sha256_core.scm -l scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm
    VERIFY_WASM_STUBS_PARITY_DEP = scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm
    VERIFY_WASM_STUBS_PARITY_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm
    VERIFY_BACKEND_OPCODE_CONFORMANCE_DEP = scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm
    VERIFY_BACKEND_OPCODE_CONFORMANCE_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm
    VERIFY_SYMTAB_COLLISIONS_DEP = scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm
    VERIFY_SYMTAB_COLLISIONS_CMD = $(RUN_PROTEUS_SCRIPT) -l scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm
    GEN_INTERP_SBI_DEP = scripts/gen_interp_sbi.scm
    GEN_INTERP_SBI_CMD = $(RUN_PROTEUS_SCRIPT) scripts/gen_interp_sbi.scm
    EMBED_C99_GRAMMAR_DEP = scripts/embed_c99_grammar.scm
    EMBED_C99_GRAMMAR_CMD = $(RUN_PROTEUS_SCRIPT) scripts/embed_c99_grammar.scm
endif

all: test

SKIP_PER_TEST_LINT ?= 0
define LINT_SEXPR_CHECK
	@if [ "$(SKIP_PER_TEST_LINT)" != "1" ]; then \
		if [ "$(USE_CNG_TOOLS)" = "1" ]; then \
			$(LINT_SEXPR_CMD) $(1); \
		elif [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x build/lint_sexpr ]; then \
			./build/lint_sexpr $(1); \
		else \
			$(RUN_PROTEUS_SCRIPT) -l scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm $(1); \
		fi; \
	fi
endef


# --- Modular Make Includes ---
include mk/sources.mk
include mk/build.mk
include mk/bootstrap.mk
include mk/test_compiler.mk
include mk/test_c99.mk
include mk/test_runtime.mk
include mk/test_suites.mk
include mk/bench.mk


clean:
	rm -f tmp tmp_bin *.s *.o *.log
	@if [ -d build ]; then \
		find build -mindepth 1 ! -name 'scheme-stage*' ! -name 'stage*.s' ! -name 'stage*.o' -delete; \
	fi

distclean:
	rm -f tmp tmp_bin *.s *.o *.log
	rm -rf build bin
