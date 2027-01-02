# Proteus Compiler, Nanopass, LIR, Backend, Axiom, PEG & Workbench Tests


LINT_SEXPR_AUTO_LIBS = $(sort \
	$(wildcard lib/core/*.scm) \
	$(wildcard lib/proteus/contrib/*.sld) \
	$(wildcard lib/srfi/*.sld) \
	$(wildcard lib/srfi/*.scm) \
	$(wildcard lib/srfi/*/*.sld) \
	$(wildcard lib/scheme/*.sld) \
	$(wildcard lib/scheme/*/*.sld) \
	$(wildcard tests/srfi/*.scm))

lint_sexpr: $(LINT_SEXPR_DEP) build/stdlib_bundle.scm
	@$(LINT_SEXPR_CMD) $(sort $(PASSES) src/workbench/scheme_interp.scm tests/workbench/test_scheme_subset_interp.scm tests/workbench/test_case_a_compositional_eval.scm src/jit/case_b_eval.scm tests/workbench/test_case_b_meta_tracing_jit_eval.scm tests/workbench/test_case_c_offline_futamura_cogen.scm tests/workbench/test_quadruple_futamura_oracle.scm tests/workbench/test_third_futamura_cogen_synthesis.scm tests/workbench/test_futamura_triad_security.scm src/driver/compile_and_go.scm src/driver/ucng_cache.scm src/driver/cng_aot_stubs.scm src/driver/cli_common.scm src/driver/vm_main.scm src/driver/guide.scm src/driver/jit.scm src/driver/interpreter_pure_large_libs.scm src/driver/interpreter_large_libs.scm scripts/playground_rules_eval.scm tests/compiler/test_compile_and_go_interp.scm $(PROTEUS_STD_LIBS) src/driver/entries/stdlib_kernel_entry.scm src/driver/entries/stdlib_kernel_gc_entry.scm $(PROTEUS_LARGE_LIBS) $(PROTEUS_NET_LIBS) lib/proteus/net/tcp.sld lib/proteus/net/http.sld $(PROTEUS_WORKBENCH_LIBS) lib/proteus/workbench/stage.sld lib/proteus/workbench/frame.sld lib/proteus/workbench.sld scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm tests/compiler/test_gen_stdlib_bundle.scm scripts/verify_sha256_core.scm tests/compiler/test_verify_sha256_and_verifiers.scm scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm tests/compiler/test_verify_markdown_links.scm scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm scripts/proteus_build_core.scm scripts/proteus_build.scm tests/compiler/test_proteus_build_orchestrator.scm scripts/gen_interp_sbi.scm tests/compiler/test_gen_lib_registry.scm tests/workbench/test_proteus_workbench_libs.scm tests/workbench/test_cogen_stream_cps_lowering.scm tests/workbench/test_cogen_r7rs_production_bridge.scm tests/workbench/test_scheme_frontend_cogen_parity.scm tests/workbench/test_cogen_psds_bta_and_tiers.scm tests/workbench/test_cogen_oracle_fuzz_shrink.scm tests/workbench/test_cogen_rodata_and_cache_perf.scm tests/workbench/test_cogen_dslc_multi_target_export.scm examples/dsl/mini_rules/rules_interp.scm examples/dsl/cti_ql/cti_ql_interp.scm tests/workbench/test_cogen_heterogeneous_gpu.scm examples/dsl/tensor_kernel/tensor_interp.scm tests/workbench/test_cogen_dsl_security_policy.scm tests/workbench/test_cogen_peg_loop_mem.scm tests/fixtures/cogen_minic/minic_interp.scm examples/export/discount_rules.scm examples/synapse/embedded_data_plane_dsl.scm tests/runtime/test_library_search_path.scm $(C99_FRONTEND_SOURCES) $(PYTHON_FRONTEND_PREP_SOURCES) tests/python/test_peg_token_runtime.scm tests/python/test_py312_tokenizer.scm tests/python/test_py312_ast_and_legb.scm src/driver/entries/c_driver_entry.scm src/core/c_driver_module_header.scm $(PEG_SOURCES) src/frontends/c99/generated_c99_parser.scm scripts/generate_peg_meta_parser.scm scripts/generate_spec_lir.scm scripts/embed_c99_grammar.scm scripts/verify_concurrency_regression.scm scripts/gen_ubfree_c99.scm scripts/gen_sysv_abi_tests.scm scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm tests/compiler/test_lint_sexpr.scm scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm tests/compiler/test_verify_module_headers.scm scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm tests/r7rs/test_verify_r7rs_traceability.scm tests/r7rs/run_r7rs_jit_cng_core.scm tests/r7rs/run_r7rs_jit_cng.scm tests/r7rs/test_run_r7rs_jit_cng.scm benchmarks/stats_regression.scm benchmarks/verify_regression.scm tests/compiler/test_verify_regression.scm benchmarks/bench_common.scm benchmarks/benchmark_stage2_vs_proteus.scm benchmarks/run_bench_multi_scheme.scm benchmarks/benchmark_proteus.scm benchmarks/benchmark_c_vs_x86.scm scripts/profile_lua_build.scm tools/differential_test_proteus.scm tests/c99/c99_test_helpers.scm tests/c99/verify_sse2_disasm.scm tests/c99/report_lua_perf.scm tests/compiler/test_bench_drivers.scm lib/proteus/process.sld tests/runtime/test_process_capture.scm lib/proteus/axiom/proof.sld tests/axiom/test_proof_dsl.scm tests/axiom/test_define_verified_refinement.scm tests/axiom/test_define_semantics_ssot.scm tests/axiom/test_with_reuse_fbip_dsl.scm lib/proteus/axiom/verified_stdlib.scm tests/axiom/test_axiom_tactics_and_dogfood.scm tests/axiom/test_proof_equiv_v2.scm tests/axiom/test_proof_compiler_contracts.scm tests/lir/test_lir_semantics.scm tests/lir/test_lir_op_meta_dce.scm tests/lir/test_dce_rewrite_rules_soundness.scm tests/lir/test_pass_vm_tv.scm tests/lir/test_ir_verify_v2_bridge.scm tests/lir/test_ir_mutation_dast.scm tests/compiler/test_regalloc_global_box_spill.scm tests/compiler/test_self_sast.scm src/peg/fuzzer.scm tests/compiler/test_self_dast.scm tests/compiler/test_nanopass_pbt.scm tests/runtime/test_numeric_tower_pbt.scm tests/r7rs/test_reader_printer_pbt.scm tests/concurrency/test_synapse_state_pbt.scm tests/compiler/test_sast_dast_advanced.scm tests/peg/test_peg_self_hosting.scm tests/peg/test_peg_emit_scheme.scm tests/workbench/test_futamura_projection.scm tests/passes/common.scm tests/runtime/test_numeric_tower.scm tests/backend/test_aarch64_qemu_smoke.scm tests/backend/test_backend_4way_diff_emit.scm tests/backend/test_program_facts_and_dep_graph.scm tests/backend/test_x86_peephole_cfg_failclosed.scm tests/runtime/test_gc_ephemeron.scm lib/proteus/property.sld lib/proteus/property/shrinker.sld tests/r7rs/test_file_port.scm tests/r7rs/test_string_to_number.scm tests/r7rs/test_max_min.scm tests/r7rs/test_printer.scm src/runtime/concurrency/arena.scm lib/proteus/synapse/arena.sld $(ROOT_DIR)/tests/concurrency/test_arena.scm src/runtime/concurrency/atomic.scm lib/proteus/synapse/atomic.sld $(ROOT_DIR)/tests/concurrency/test_atomic.scm src/runtime/concurrency/queue.scm lib/proteus/synapse/queue.sld $(ROOT_DIR)/tests/concurrency/test_queue.scm src/runtime/concurrency/channel.scm lib/proteus/synapse/channel.sld $(ROOT_DIR)/tests/concurrency/test_channel.scm src/runtime/concurrency/boundary.scm lib/proteus/synapse/boundary.sld $(ROOT_DIR)/tests/concurrency/test_boundary.scm src/runtime/concurrency/epoch.scm lib/proteus/synapse/epoch.sld $(ROOT_DIR)/tests/concurrency/test_epoch.scm src/runtime/concurrency/context.scm lib/proteus/synapse/context.sld $(ROOT_DIR)/tests/concurrency/test_context_switch.scm $(ROOT_DIR)/tests/concurrency/test_context_switch_aarch64.scm src/runtime/concurrency/deque.scm lib/proteus/synapse/deque.sld src/runtime/concurrency/futex.scm lib/proteus/synapse/futex.sld $(ROOT_DIR)/tests/concurrency/test_futex.scm src/runtime/concurrency/registry.scm lib/proteus/synapse/registry.sld $(ROOT_DIR)/tests/concurrency/test_registry.scm src/runtime/concurrency/crash_logger.scm lib/proteus/synapse/crash_logger.sld $(ROOT_DIR)/tests/concurrency/test_crash_logger.scm src/runtime/concurrency/io_uring.scm lib/proteus/synapse/io_uring.sld $(ROOT_DIR)/tests/concurrency/test_io_uring.scm src/runtime/concurrency/io_kqueue.scm lib/proteus/synapse/io_kqueue.sld src/runtime/concurrency/osal.scm lib/proteus/synapse/osal.sld $(ROOT_DIR)/tests/concurrency/test_concurrency_osal.scm src/runtime/concurrency/scheduler.scm lib/proteus/synapse/scheduler.sld $(ROOT_DIR)/tests/concurrency/test_scheduler.scm src/runtime/concurrency/preempt.scm lib/proteus/synapse/preempt.sld $(ROOT_DIR)/tests/concurrency/test_preemption.scm src/runtime/concurrency/eval_adapter.scm lib/proteus/synapse/eval_adapter.sld $(ROOT_DIR)/tests/concurrency/test_eval_adapter.scm $(ROOT_DIR)/tests/concurrency/concurrency_harness.scm lib/proteus/synapse/passes/pass_helpers.scm lib/proteus/synapse/passes/pass_split_planes.scm lib/proteus/synapse/passes/split_planes.sld $(ROOT_DIR)/tests/concurrency/test_pass_split_planes.scm lib/proteus/synapse/passes/pass_check_affine.scm lib/proteus/synapse/passes/check_affine.sld $(ROOT_DIR)/tests/concurrency/test_pass_check_affine.scm lib/proteus/synapse/passes/pass_fbip.scm lib/proteus/synapse/passes/fbip.sld $(ROOT_DIR)/tests/concurrency/test_pass_fbip.scm lib/proteus/synapse/passes/pass_inline_hotpath.scm lib/proteus/synapse/passes/inline_hotpath.sld $(ROOT_DIR)/tests/concurrency/test_pass_inline_hotpath.scm lib/proteus/synapse/passes/pass_inject_safepoints.scm lib/proteus/synapse/passes/inject_safepoints.sld $(ROOT_DIR)/tests/concurrency/test_pass_inject_safepoints.scm $(ROOT_DIR)/benchmarks/concurrency/bench_microtasks.scm $(ROOT_DIR)/benchmarks/concurrency/bench_latency_under_gc.scm src/axiom/equiv/prefilter.scm src/core/module_header.scm src/driver/c_driver.scm src/vm/lir_interpreter.scm tests/c99/fuzz_xmm_float_gen.scm tests/compiler/test_0cfa_devirt_monomorph.scm tests/compiler/test_analyze_diff.scm tests/axiom/test_axiom_bv_solver.scm tests/axiom/test_axiom_equiv_of_meets.scm tests/axiom/test_axiom_hash_consing_dag.scm tests/axiom/test_axiom_kernel.scm tests/axiom/test_axiom_rewrite_lemmas.scm tests/axiom/test_pass_hybrid_tv.scm tests/axiom/test_axiom_smtlib2_export.scm tests/axiom/test_axiom_superopt_loop.scm tests/axiom/test_axiom_prefilter.scm tests/axiom/test_axiom_security_check.scm tests/axiom/test_axiom_simulation.scm tests/axiom/test_axiom_superopt_pipeline.scm tests/axiom/test_cert_export_and_tcb_ratchet.scm scripts/verify_tcb_ratchet.scm tests/axiom/test_pco_o4_o5_superopt_e2e.scm tests/axiom/test_axiom_typed_lir.scm tests/c99/test_c99_bounds_sanitizer.scm tests/c99/test_c99_e2e_hello.scm tests/c99/test_c99_floating_point.scm tests/c99/test_c99_funcptr_and_switch_cfg.scm tests/c99/test_c99_gnu_ext.scm tests/c99/test_c99_gauche_g1_compat.scm tests/c99/test_c99_gauche_g2_features.scm tests/c99/test_c99_lir_vm_checked.scm tests/c99/test_c99_lua_idioms.scm tests/c99/test_c99_pch_and_opt.scm tests/c99/test_c99_pointers_and_escape.scm tests/c99/test_c99_setjmp_longjmp.scm tests/c99/test_c99_stdarg.scm tests/c99/test_c99_struct_union_layout.scm tests/c99/test_c_ddc_determinism.scm tests/backend/test_elf_static_linker.scm tests/compiler/test_general_inliner_fixpoint.scm tests/compiler/test_hot_cold_block_splitting.scm tests/workbench/test_mix_equation_property.scm tests/lir/test_parallel_move_resolver.scm tests/lir/test_lir_frame_verifier.scm tests/lir/test_peephole_exhaustive.scm tests/c99/test_sse2_xmm_abi.scm tests/compiler/test_verify_text.scm tests/c99/test_emi_and_csmith_diff.scm tests/compiler/test_post_pass_checkers.scm tests/compiler/test_hir_verify_v3.scm tests/axiom/test_axiom_audit.scm tests/axiom/test_ai_repair_protocol.scm tests/axiom/test_axiom_trace_refinement.scm src/driver/wasm_compiler_stubs.scm src/driver/wasm_compiler_main.scm src/driver/wasm_codegen_preview_stubs.scm src/driver/wasm_codegen_preview_main.scm src/driver/wasm_cc_stubs.scm src/driver/wasm_cc_main.scm src/driver/vm_wasm_main.scm src/driver/net_wasm_main.scm tests/r7rs/test_r7rs_features_srfi.scm $(LINT_SEXPR_AUTO_LIBS))

test_lint_sexpr: $(LINT_SEXPR_DEP) $(RUN_PROTEUS_VM_DEP)
	@$(RUN_PROTEUS_VM) -l scripts/lint_sexpr_core.scm tests/compiler/test_lint_sexpr.scm
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x build/lint_sexpr ]; then \
		./build/lint_sexpr --help >/dev/null; \
		./build/lint_sexpr -q scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm; \
		if ./build/lint_sexpr build/__nonexistent_lint_1109__.scm >/dev/null 2>&1; then \
			echo "FAIL: build/lint_sexpr should fail on missing file" >&2; exit 1; \
		fi; \
	fi

verify_module_headers: $(VERIFY_MODULE_HEADERS_DEP) build/meta/module_manifest.scm build/c99_grammar_embedded.scm build/stdlib_bundle.scm
	@$(VERIFY_MODULE_HEADERS_CMD) build/meta/module_manifest.scm

test_verify_module_headers: $(VERIFY_MODULE_HEADERS_DEP) $(RUN_PROTEUS_VM_DEP)
	@mkdir -p build/tmp_vmh_test_1310
	@$(RUN_PROTEUS_VM) -l scripts/verify_module_headers_core.scm tests/compiler/test_verify_module_headers.scm
	@if [ "$(VERIFY_GOSH_COMPAT)" = "1" ] && [ "$(USE_GOSH)" = "1" ] && [ "$(RUN_PROTEUS_VM)" != "$(RUN_SCHEME)" ]; then \
		$(RUN_SCHEME) -l scripts/verify_module_headers_core.scm tests/compiler/test_verify_module_headers.scm >/dev/null; \
	fi
	@rm -rf build/tmp_vmh_test_1310
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x build/verify_module_headers ]; then \
		./build/verify_module_headers --help >/dev/null; \
		if ./build/verify_module_headers build/__nonexistent_vmh_1310__.scm >/dev/null 2>&1; then \
			echo "FAIL: build/verify_module_headers should fail on missing manifest" >&2; exit 1; \
		fi; \
		if ./build/verify_module_headers "../outside.scm" >/dev/null 2>&1; then \
			echo "FAIL: build/verify_module_headers should reject path traversal (CWE-22)" >&2; exit 1; \
		fi; \
	fi

verify_md_links: $(VERIFY_MD_LINKS_DEP)
	@$(VERIFY_MD_LINKS_CMD) --check

lint_dockerfile:
	@bash scripts/lint_dockerfile.sh

test_lint_dockerfile:
	@bash tests/compiler/test_lint_dockerfile.sh

test_verify_md_links: $(VERIFY_MD_LINKS_DEP) $(RUN_PROTEUS_VM_DEP)
	@rm -rf build/tmp_vml_test_1413
	@mkdir -p build/tmp_vml_test_1413/t1/docs build/tmp_vml_test_1413/t2/docs build/tmp_vml_test_1413/t3/docs build/tmp_vml_test_1413/t4/docs build/tmp_vml_test_1413/t5/.agents build/tmp_vml_test_1413/t6/docs build/tmp_vml_test_1413/t7/docs/issues/closed/0001-0499 build/tmp_vml_test_1413/t8/docs
	@$(RUN_PROTEUS_VM) -l scripts/verify_markdown_links_core.scm tests/compiler/test_verify_markdown_links.scm
	@if [ "$(VERIFY_GOSH_COMPAT)" = "1" ] && [ "$(USE_GOSH)" = "1" ] && [ "$(RUN_PROTEUS_VM)" != "$(RUN_SCHEME)" ]; then \
		$(RUN_SCHEME) -l scripts/verify_markdown_links_core.scm tests/compiler/test_verify_markdown_links.scm >/dev/null; \
	fi
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x build/verify_markdown_links ]; then \
		./build/verify_markdown_links --help >/dev/null; \
		rm -rf build/tmp_vml_test_1413/git_rt && mkdir -p build/tmp_vml_test_1413/git_rt/docs; \
		git -C build/tmp_vml_test_1413/git_rt init -q; \
		git -C build/tmp_vml_test_1413/git_rt config user.email "ci@proteus.local"; \
		git -C build/tmp_vml_test_1413/git_rt config user.name "Proteus CI"; \
		printf '[untracked](draft.md)\n' > build/tmp_vml_test_1413/git_rt/docs/index.md; \
		printf '# Draft\n' > build/tmp_vml_test_1413/git_rt/docs/draft.md; \
		git -C build/tmp_vml_test_1413/git_rt add docs/index.md; \
		rt_out="$$( ./build/verify_markdown_links --root build/tmp_vml_test_1413/git_rt --check --require-tracked 2>&1 )" && { echo "FAIL: AOT --require-tracked should fail on untracked link target" >&2; exit 1; } || true; \
		printf '%s\n' "$$rt_out" | grep -q 'MD-GIT-001' || { echo "FAIL: expected MD-GIT-001 in output: $$rt_out" >&2; exit 1; }; \
		git -C build/tmp_vml_test_1413/git_rt add docs/draft.md; \
		./build/verify_markdown_links --root build/tmp_vml_test_1413/git_rt --check --require-tracked >/dev/null; \
	fi
	@rm -rf build/tmp_vml_test_1413

PREFLIGHT_REF ?= HEAD
ci_preflight:
	@echo "=== [CI Preflight] Clean git archive ($(PREFLIGHT_REF)) + Zero-Gauche reproduction ==="
	@set -eu; \
	TMP_PF="$$(mktemp -d "$${TMPDIR:-/tmp}/proteus_ci_preflight.XXXXXX")"; \
	cleanup_pf() { rm -rf "$$TMP_PF"; }; \
	trap cleanup_pf EXIT INT TERM; \
	mkdir -p "$$TMP_PF/repo" "$$TMP_PF/nogosh_bin"; \
	git archive "$(PREFLIGHT_REF)" | tar -x -C "$$TMP_PF/repo"; \
	for d in /usr/local/sbin /usr/local/bin /usr/sbin /usr/bin /sbin /bin; do \
		[ -d "$$d" ] || continue; \
		for f in "$$d"/*; do \
			[ -e "$$f" ] || continue; \
			b="$${f##*/}"; \
			[ "$$b" = "gosh" ] && continue; \
			[ -e "$$TMP_PF/nogosh_bin/$$b" ] || ln -s "$$f" "$$TMP_PF/nogosh_bin/$$b" 2>/dev/null || true; \
		done; \
	done; \
	( cd "$$TMP_PF/repo" && \
	  export PATH="$$TMP_PF/nogosh_bin" && \
	  ! command -v gosh >/dev/null 2>&1 && \
	  USE_GOSH=0 bash .githooks/pre-commit && \
	  USE_GOSH=0 make -j4 test_verify_md_links test_verify_r7rs_traceability test_verify_regression ); \
	echo "[PASS] ci_preflight passed for $(PREFLIGHT_REF) (clean Zero-Gauche environment)."

# --- AOT Nanopass Tests ---
test_nanopass: build/compiler_passes.scm
	@mkdir -p build
	cat build/compiler_passes.scm tests/compiler/test_nanopass_framework.scm > build/test_nanopass_runner.scm
	@$(RUN_SCHEME) build/test_nanopass_runner.scm
	cat build/compiler_passes.scm tests/compiler/test_nanopass_tracer.scm > build/test_nanopass_tracer_runner.scm
	@$(RUN_SCHEME) build/test_nanopass_tracer_runner.scm

build/test_all_passes_only.scm: $(NANOPASS_TESTS)
	@mkdir -p build
	cat $(NANOPASS_TESTS) > $@
	@echo "(assert-report)" >> $@

test_passes_core: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_passes.scm > build/test_passes_runner.scm
	@$(RUN_SCHEME) build/test_passes_runner.scm

test_passes: test_all_passes test_passes_core

test_all_passes: build/compiler_passes.scm $(PASS_COMMON)
	@echo "=== Running 1:1 Nanopass Unit Tests (Batch Runner for $(words $(NANOPASS_TESTS)) Passes) ==="
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) $(NANOPASS_TESTS) > build/test_all_passes_batch_runner.scm
	@echo "(assert-report)" >> build/test_all_passes_batch_runner.scm
	@$(RUN_SCHEME) build/test_all_passes_batch_runner.scm
	@echo "SUCCESS: All $(words $(NANOPASS_TESTS)) 1:1 Nanopass Unit Tests PASSED!"

test_extern_symbols: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_extern_symbols.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_power_assert: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_power_assert.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_traceback: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_traceback.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_140: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_140_backend_x86_64.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_143: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_143_backend_x86_peephole.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_x86_peephole_cfg_failclosed: build/compiler_passes.scm $(PASS_COMMON) tests/backend/test_x86_peephole_cfg_failclosed.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/backends/x86_64/143d_x86_cfg_liveness.scm src/backends/x86_64/143a_x86_peephole_rules.scm src/backends/x86_64/143b_x86_peephole_cf.scm src/backends/x86_64/143c_x86_peephole_reg_mem.scm src/backends/x86_64/143_backend_x86_peephole.scm tests/backend/test_x86_peephole_cfg_failclosed.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/backend/test_x86_peephole_cfg_failclosed.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_144a: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_144a_x86_assembler.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_elf64: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_elf64_builder.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_144: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_144_backend_x86_elf.scm > build/runner_$@.scm
	@$(RUN_SCHEME) build/runner_$@.scm

test_check_scheme_no_diff: compiler tests/compiler/test_check_scheme_no_diff.sh tests/runners/check_scheme_no_diff.sh
	@chmod +x tests/compiler/test_check_scheme_no_diff.sh
	@bash tests/compiler/test_check_scheme_no_diff.sh

test_in_memory_pipeline_unit: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_in_memory_pipeline.scm > build/runner_test_in_memory_pipeline.scm
	@$(RUN_SCHEME) build/runner_test_in_memory_pipeline.scm

test_in_memory_pipeline_sh: build/proteus_stdlib.o tests/compiler/test_in_memory_pipeline.sh
	@bash tests/compiler/test_in_memory_pipeline.sh

test_in_memory_pipeline: test_in_memory_pipeline_unit test_in_memory_pipeline_sh

test_library: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_library.scm > build/test_library_runner.scm
	@$(RUN_SCHEME) build/test_library_runner.scm
	$(AS) $(ASFLAGS) build/test_library.s -o build/test_library.o
	$(LD) $(LDFLAGS) build/test_library.o -o build/test_library
	@echo "=== Executing compiled library x86-64 binary ==="
	@res=$$(./build/test_library); echo "Output: $$res"; test "$$res" = "260"
	@echo "SUCCESS: library x86-64 output 260 matches expected!"
	$(CC) $(CFLAGS_JIT) -o build/test_library_c build/test_library.c
	@echo "=== Executing compiled library Portable C binary ==="
	@res_c=$$(./build/test_library_c); echo "Output: $$res_c"; test "$$res_c" = "260"
	@echo "SUCCESS: library C output 260 matches expected!"

test_concurrency: test_multithread_scheduler test_let_it_crash test_supervisor test_scheduler test_links_monitors test_task_mailbox test_preemption test_concurrency_osal test_concurrency_harness

test_lvn: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_lvn.scm > build/test_lvn_runner.scm
	@$(RUN_SCHEME) build/test_lvn_runner.scm

test_annotator: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_annotator.scm > build/test_annotator_runner.scm
	@$(RUN_SCHEME) build/test_annotator_runner.scm

test_rtyper: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_rtyper.scm > build/test_rtyper_runner.scm
	@$(RUN_SCHEME) build/test_rtyper_runner.scm

test_stackmap: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_stackmap.scm > build/test_stackmap_runner.scm
	@$(RUN_SCHEME) build/test_stackmap_runner.scm

test_contify: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_contify.scm > build/test_contify_runner.scm
	@$(RUN_SCHEME) build/test_contify_runner.scm

test_alias_escape: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_alias_escape.scm > build/test_alias_escape_runner.scm
	@$(RUN_SCHEME) build/test_alias_escape_runner.scm

test_toplevel: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_toplevel_direct_call.scm > build/test_toplevel_runner.scm
	@$(RUN_SCHEME) build/test_toplevel_runner.scm

test_loop_reg: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_loop_register_allocation.scm > build/test_loop_reg_runner.scm
	@$(RUN_SCHEME) build/test_loop_reg_runner.scm
	$(AS) $(ASFLAGS) build/test_loop_reg.s -o build/test_loop_reg.o
	$(LD) $(LDFLAGS) build/test_loop_reg.o -o build/test_loop_reg
	@echo "=== Executing compiled loop_sum binary (1,000,000 iters) ==="
	@res=$$(./build/test_loop_reg); echo "Output: $$res"; test "$$res" = "499999500000"
	@echo "SUCCESS: loop_sum output 499999500000 matches expected exactly!"

test_branch_fusion: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_branch_fusion.scm > build/test_branch_fusion_runner.scm
	@$(RUN_SCHEME) build/test_branch_fusion_runner.scm
	$(AS) $(ASFLAGS) build/test_predicates_fusion.s -o build/test_predicates_fusion.o
	$(LD) $(LDFLAGS) build/test_predicates_fusion.o -o build/test_predicates_fusion
	@echo "=== Executing compiled predicates fusion binary ==="
	@res=$$(./build/test_predicates_fusion); echo "Output: $$res"; test "$$res" = "255"
	@echo "SUCCESS: branch fusion predicates output 255 (1+2+4+8+16+32+64+128) matches expected!"

test_inplace_shuffle: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_inplace_shuffle.scm > build/test_inplace_shuffle_runner.scm
	@$(RUN_SCHEME) build/test_inplace_shuffle_runner.scm
	$(AS) $(ASFLAGS) build/test_inplace_shuffle.s -o build/test_inplace_shuffle.o
	$(LD) $(LDFLAGS) build/test_inplace_shuffle.o -o build/test_inplace_shuffle
	@echo "=== Executing compiled inplace shuffle loop_sum binary ==="
	@res=$$(./build/test_inplace_shuffle); echo "Output: $$res"; test "$$res" = "499999500000"
	@echo "SUCCESS: inplace shuffle loop_sum output 499999500000 matches expected exactly!"
	$(AS) $(ASFLAGS) build/test_swap_loop.s -o build/test_swap_loop.o
	$(LD) $(LDFLAGS) build/test_swap_loop.o -o build/test_swap_loop
	@echo "=== Executing compiled swap_loop binary ==="
	@res=$$(./build/test_swap_loop); echo "Output: $$res"; test "$$res" = "10"
	@echo "SUCCESS: swap_loop output 10 (swap 10 20 -> 20 10 -> returns b=10) matches expected exactly!"
	$(AS) $(ASFLAGS) build/test_countdown.s -o build/test_countdown.o
	$(LD) $(LDFLAGS) build/test_countdown.o -o build/test_countdown
	@echo "=== Executing compiled countdown binary ==="
	@res=$$(./build/test_countdown); echo "Output: $$res"; test "$$res" = "5050"
	@echo "SUCCESS: countdown sum(1..100) output 5050 matches expected exactly!"

test_lir: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_lir.scm > build/test_lir_runner.scm
	@$(RUN_SCHEME) build/test_lir_runner.scm

test_differential_elf: build/proteus-modular build/proteus_stdlib_gc.o
	@bash tests/backend/test_differential_elf.sh

test_builtin_as: build/proteus-modular build/proteus_stdlib.o
	@bash tests/backend/test_builtin_as.sh

test_builtin_ld: build/scheme-stage1 build/proteus_stdlib.o
	@bash tests/backend/test_builtin_ld.sh

test_builtin_strip_ar: build/proteus-modular
	@bash tests/compiler/test_builtin_strip_ar.sh

test_elf_static_linker: build/compiler_passes.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/backend/test_elf_static_linker.scm tests/backend/test_elf_static_linker.sh
	@mkdir -p build/test_elf_static_linker
	$(call LINT_SEXPR_CHECK,src/backends/common/elf64_builder.scm src/backends/x86_64/144_backend_x86_elf.scm src/driver/driver.scm src/driver/c_driver.scm tests/backend/test_elf_static_linker.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/backend/test_elf_static_linker.scm > build/test_elf_static_linker_runner.scm
	@$(RUN_SCHEME) build/test_elf_static_linker_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/backend/test_elf_static_linker.sh

test_onestep_compile: build/scheme-stage1 build/proteus_stdlib.o build/proteus_stdlib_gc.o
	@bash tests/compiler/test_onestep_compile.sh

# --- Minimal DWARF Debug Info Verification (Issue #619) ---
test-debug test_dwarf_debug: build/proteus-modular build/proteus_stdlib_gc.o
	@bash tests/backend/test_dwarf_debug.sh

test_hierarchical: test_lir_suite test_backend
	@echo "=== All Hierarchical LIR Tests Passed ==="

test_aarch64: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/backend/test_backend_aarch64.scm > build/test_aarch64_runner.scm
	@$(RUN_SCHEME) build/test_aarch64_runner.scm

test_aarch64_elf_e2e: bin/proteus compiler build/proteus-modular
	@echo "=== Running AArch64 Built-in Assembler & Direct ELF64 E2E Test (Issue #1143) ==="
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/backend/test_aarch64_elf_e2e.sh

test_aarch64_env:
	@CROSS_AS_AARCH64="$(CROSS_AS_AARCH64)" \
	 CROSS_LD_AARCH64="$(CROSS_LD_AARCH64)" \
	 CROSS_CC_AARCH64="$(CROSS_CC_AARCH64)" \
	 QEMU_AARCH64="$(QEMU_AARCH64)" \
	 bash scripts/test_aarch64_env.sh

test_aarch64_qemu: compiler build/proteus_stdlib_aarch64.o test_context_switch_aarch64
	@CROSS_AS_AARCH64="$(CROSS_AS_AARCH64)" \
	 CROSS_LD_AARCH64="$(CROSS_LD_AARCH64)" \
	 QEMU_AARCH64="$(QEMU_AARCH64)" \
	 bash scripts/test_aarch64_qemu_regression.sh

test-aarch64-qemu: test_aarch64_qemu

test_wine_env:
	@CROSS_CC_WIN64="$(CROSS_CC_WIN64)" \
	 CROSS_AS_WIN64="$(CROSS_AS_WIN64)" \
	 CROSS_LD_WIN64="$(CROSS_LD_WIN64)" \
	 WINE64="$(WINE64)" \
	 bash scripts/test_wine_env.sh

test-wine-env: test_wine_env

test_verifier: build/compiler_passes.scm test_lir_verifier
	@mkdir -p build
	cat build/compiler_passes.scm tests/compiler/test_verifier.scm > build/test_verifier_runner.scm
	@$(RUN_SCHEME) build/test_verifier_runner.scm

test_lir_verifier: build/compiler_passes.scm
	@mkdir -p build
	cat build/compiler_passes.scm tests/lir/test_lir_verifier.scm > build/test_lir_verifier_runner.scm
	@$(RUN_SCHEME) build/test_lir_verifier_runner.scm

test_lir_frame_verifier: build/compiler_passes.scm tests/lir/test_lir_frame_verifier.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/lir/lir_lang.scm src/lir/134_lir_frame_finalize.scm src/lir/133_lir_peephole.scm src/lir/lir_verifier.scm tests/lir/test_lir_frame_verifier.scm)
	@cat build/compiler_passes.scm tests/lir/test_lir_frame_verifier.scm > build/test_lir_frame_verifier_runner.scm
	@$(RUN_SCHEME) build/test_lir_frame_verifier_runner.scm

test_pass_manager: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_pass_manager.scm > build/test_pass_manager_runner.scm
	@$(RUN_SCHEME) build/test_pass_manager_runner.scm

test_pass_manager_cache_invalidation: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_pass_manager_cache_invalidation.scm > build/test_pass_manager_cache_invalidation_runner.scm
	@$(RUN_SCHEME) build/test_pass_manager_cache_invalidation_runner.scm

test_profiler: build/compiler.scm
	@bash tests/compiler/test_pass_profiler.sh

test_dataflow: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_dataflow.scm > build/test_dataflow_runner.scm
	@$(RUN_SCHEME) build/test_dataflow_runner.scm

test_scope: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_scope.scm > build/test_scope_runner.scm
	@$(RUN_SCHEME) build/test_scope_runner.scm

test_scope_and_binding: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_scope_and_binding.scm > build/test_scope_and_binding_runner.scm
	@$(RUN_SCHEME) build/test_scope_and_binding_runner.scm

test_include_source_loc: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_include_source_loc.scm > build/test_include_source_loc_runner.scm
	@$(RUN_SCHEME) build/test_include_source_loc_runner.scm

test_nanopass_source_span: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_nanopass_source_span.scm > build/test_nanopass_source_span_runner.scm
	@$(RUN_SCHEME) build/test_nanopass_source_span_runner.scm

test_diagnostic_reporter: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_diagnostic_reporter.scm > build/test_diagnostic_reporter_runner.scm
	@$(RUN_SCHEME) build/test_diagnostic_reporter_runner.scm

test_eval_in_language: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_eval_in_language.scm > build/test_eval_in_language_runner.scm
	@$(RUN_SCHEME) build/test_eval_in_language_runner.scm

test_stage_dict: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_stage_dict.scm > build/test_stage_dict_runner.scm
	@$(RUN_SCHEME) build/test_stage_dict_runner.scm

test_psds_provenance: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_psds_provenance.scm > build/test_psds_provenance_runner.scm
	@$(RUN_SCHEME) build/test_psds_provenance_runner.scm

test_eval_in_stage: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_eval_in_stage.scm > build/test_eval_in_stage_runner.scm
	@$(RUN_SCHEME) build/test_eval_in_stage_runner.scm

test_single_source_oracle: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_single_source_oracle.scm > build/test_single_source_oracle_runner.scm
	@$(RUN_SCHEME) build/test_single_source_oracle_runner.scm

test_bta_lattice: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_bta_lattice.scm > build/test_bta_lattice_runner.scm
	@$(RUN_SCHEME) build/test_bta_lattice_runner.scm

test_speculative_trap_demotion: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_speculative_trap_demotion.scm > build/test_speculative_trap_demotion_runner.scm
	@$(RUN_SCHEME) build/test_speculative_trap_demotion_runner.scm

test_csp_boundary_validator: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_csp_boundary_validator.scm > build/test_csp_boundary_validator_runner.scm
	@$(RUN_SCHEME) build/test_csp_boundary_validator_runner.scm

test_specialization_widening: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_specialization_widening.scm > build/test_specialization_widening_runner.scm
	@$(RUN_SCHEME) build/test_specialization_widening_runner.scm

test_nanopass_stagepoly_lang: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_nanopass_stagepoly_lang.scm > build/test_nanopass_stagepoly_lang_runner.scm
	@$(RUN_SCHEME) build/test_nanopass_stagepoly_lang_runner.scm

test_stage_poly_lower: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_stage_poly_lower.scm > build/test_stage_poly_lower_runner.scm
	@$(RUN_SCHEME) build/test_stage_poly_lower_runner.scm

test_grammar_conformance_assertion: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_grammar_conformance_assertion.scm > build/test_grammar_conformance_assertion_runner.scm
	@$(RUN_SCHEME) build/test_grammar_conformance_assertion_runner.scm

test_stage_oracle: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_stage_oracle.scm > build/test_stage_oracle_runner.scm
	@$(RUN_SCHEME) build/test_stage_oracle_runner.scm

build/test_self_dast_smoke_bin: $(COMPILER_DEP) build/meta/c_driver_env.sbi $(filter-out build/gc_c_driver_entry.o,$(C_DRIVER_GC_OBJS)) $(PASS_COMMON) lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm | $(LINT_SEXPR_DEP)
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm)
	@echo '(!gc cc) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > build/test_self_dast_entry_in.scm
	@cat $(PASS_COMMON) lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm >> build/test_self_dast_entry_in.scm
	$(call COMPILE_SCM_TO_S,build/test_self_dast_entry_in.scm,build/test_self_dast_entry.s)
	$(AS) $(ASFLAGS) build/test_self_dast_entry.s -o build/test_self_dast_entry.o
	$(LD) $(LDFLAGS) $(filter-out build/gc_c_driver_entry.o,$(C_DRIVER_GC_OBJS)) build/test_self_dast_entry.o -o $@
	@chmod +x $@

test_self_dast_smoke: $(if $(filter 1,$(HOST_NATIVE_X86_64)),build/test_self_dast_smoke_bin,build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm)
ifeq ($(HOST_NATIVE_X86_64),1)
	@./build/test_self_dast_smoke_bin
else
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm > build/test_self_dast_runner.scm
	@$(RUN_SCHEME) build/test_self_dast_runner.scm
endif

fuzz_self_dast_deep: $(if $(filter 1,$(HOST_NATIVE_X86_64)),build/test_self_dast_smoke_bin,build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm)
ifeq ($(HOST_NATIVE_X86_64),1)
	@PROTEUS_DAST_DEEP=1 ./build/test_self_dast_smoke_bin
else
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/compiler/test_self_dast.scm > build/test_self_dast_runner.scm
	@PROTEUS_DAST_DEEP=1 $(RUN_SCHEME) build/test_self_dast_runner.scm
endif

test_nanopass_pbt: build/compiler_passes.scm src/vm/lir_interpreter.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm tests/compiler/test_nanopass_pbt.scm bin/proteus-cng
	@mkdir -p build
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm tests/compiler/test_nanopass_pbt.scm > build/test_nanopass_pbt_runner.scm
	@$(RUN_SCHEME) build/test_nanopass_pbt_runner.scm
	@./bin/proteus-cng -e '(import (scheme base) (scheme write)) (let ((cases (list (cons (quote (+ 10 32)) 42) (cons (quote (let ((x 10)) (let ((x (+ x 5))) (* x 2)))) 30) (cons (quote (letrec ((f (lambda (n) (if (<= n 0) 0 (+ n (f (- n 1))))))) (f 6))) 21) (cons (quote ((lambda (x y) (+ (* x 2) y)) 7 8)) 22)))) (for-each (lambda (c) (let ((got (eval (car c) (interaction-environment)))) (if (not (equal? got (cdr c))) (begin (display "FAIL cng leg3: ") (write c) (display " got=") (write got) (newline) (exit 1))))) cases) (display " [PASS] nanopass 3rd-leg proteus-cng parity (4/4 incl. letrec/closure)\n"))'

test_residual_contification: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_residual_contification.scm > build/test_residual_contification_runner.scm
	@$(RUN_SCHEME) build/test_residual_contification_runner.scm

test_freeze_graph_rodata: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_freeze_graph_rodata.scm > build/test_freeze_graph_rodata_runner.scm
	@$(RUN_SCHEME) build/test_freeze_graph_rodata_runner.scm

test_dataplane_tag_stripping: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_dataplane_tag_stripping.scm > build/test_dataplane_tag_stripping_runner.scm
	@$(RUN_SCHEME) build/test_dataplane_tag_stripping_runner.scm

test_futamura_projection: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build build/test_emit_scm
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_futamura_projection.scm > build/test_futamura_projection_runner.scm
	@$(RUN_SCHEME) build/test_futamura_projection_runner.scm

test_case_a_compositional_eval: build/compiler_passes.scm src/vm/lir_interpreter.scm src/workbench/scheme_interp.scm $(PASS_COMMON)
	@rm -rf build/tmp_case_a_*
	@mkdir -p build build/tmp_case_a_sbi_cache
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/workbench/scheme_interp.scm $(PASS_COMMON) tests/workbench/test_case_a_compositional_eval.scm > build/test_case_a_compositional_eval_runner.scm
	@$(RUN_SCHEME) build/test_case_a_compositional_eval_runner.scm
	@rm -rf build/tmp_case_a_*

test_case_b_meta_tracing_jit_eval: build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON) tests/workbench/test_case_b_meta_tracing_jit_eval.scm > build/test_case_b_meta_tracing_jit_eval_runner.scm
	@$(RUN_SCHEME) build/test_case_b_meta_tracing_jit_eval_runner.scm

test_case_c_offline_futamura_cogen: build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON) bin/proteus-cogen build/proteus_stdlib_gc.o
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON) tests/workbench/test_case_c_offline_futamura_cogen.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm
	@echo "--- E2E Direct Cogen Self-Regeneration Cycle (--cogen -> Deterministic ELF64 Scheme Compiler CLI) ---"
	@cp $(ROOT_DIR)/src/peg/grammars/scheme_s_expr.peg build/tests/$@/scheme_s_expr.peg
	@./bin/proteus-cogen --interpreter src/workbench/scheme_interp.scm --grammar build/tests/$@/scheme_s_expr.peg --output build/tests/$@/scheme_cogen_cli_1 --runtime-model tagging
	@./bin/proteus-cogen --interpreter src/workbench/scheme_interp.scm --grammar build/tests/$@/scheme_s_expr.peg --output build/tests/$@/scheme_cogen_cli_2 --runtime-model tagging
	@readelf -h build/tests/$@/scheme_cogen_cli_1 | grep -q "ELF64"
	@cmp -s build/tests/$@/scheme_cogen_cli_1 build/tests/$@/scheme_cogen_cli_2 || { echo "FAIL: scheme_cogen_cli is not deterministic"; exit 1; }
	@./build/tests/$@/scheme_cogen_cli_1 --help > /dev/null
	@printf "(let ((a (+ 10 5))) (* a 2))\n" > build/tests/$@/in1.scm
	@printf "(let* ((a 7) (b (+ a 8)) (c (* b 2))) (- c a))\n" > build/tests/$@/in2.scm
	@./build/tests/$@/scheme_cogen_cli_1 build/tests/$@/in1.scm -o build/tests/$@/out1_a.bin
	@./build/tests/$@/scheme_cogen_cli_2 build/tests/$@/in1.scm -o build/tests/$@/out1_b.bin
	@cmp -s build/tests/$@/out1_a.bin build/tests/$@/out1_b.bin || { echo "FAIL: in1 guest ELF not deterministic"; exit 1; }
	@out=$$(build/tests/$@/out1_a.bin); test "$$out" = "30" || { echo "FAIL: in1 output=$$out expected=30"; exit 1; }
	@./build/tests/$@/scheme_cogen_cli_1 build/tests/$@/in2.scm -o build/tests/$@/out2.bin
	@out2=$$(build/tests/$@/out2.bin); test "$$out2" = "23" || { echo "FAIL: in2 output=$$out2 expected=23"; exit 1; }
	@rm -rf build/tests/$@

test_quadruple_futamura_oracle: build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON) tests/workbench/test_quadruple_futamura_oracle.scm > build/test_quadruple_futamura_oracle_runner.scm
	@$(RUN_SCHEME) build/test_quadruple_futamura_oracle_runner.scm

test_third_futamura_cogen_synthesis: build/compiler_passes.scm src/workbench/scheme_interp.scm $(PASS_COMMON) tests/workbench/test_third_futamura_cogen_synthesis.scm
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm src/workbench/scheme_interp.scm $(PASS_COMMON) tests/workbench/test_third_futamura_cogen_synthesis.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm

test_futamura_triad_security: build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON) tests/workbench/test_futamura_triad_security.scm > build/test_futamura_triad_security_runner.scm
	@$(RUN_SCHEME) build/test_futamura_triad_security_runner.scm

test_compile_and_go_interp: lib/core/bytevector.scm build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/driver/compile_and_go.scm $(PASS_COMMON)
	@mkdir -p build
	cat lib/core/bytevector.scm build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/driver/compile_and_go.scm $(PASS_COMMON) tests/compiler/test_compile_and_go_interp.scm > build/test_compile_and_go_interp_runner.scm
	@$(RUN_SCHEME) build/test_compile_and_go_interp_runner.scm

test_cng_preload_env_parity: jit cng vm tests/compiler/test_cng_preload_env_parity.sh
	@chmod +x tests/compiler/test_cng_preload_env_parity.sh
	@bash tests/compiler/test_cng_preload_env_parity.sh

test_workbench_frame: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_workbench_frame.scm > build/test_workbench_frame_runner.scm
	@$(RUN_SCHEME) build/test_workbench_frame_runner.scm

test_workbench_tagging: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_workbench_tagging.scm > build/test_workbench_tagging_runner.scm
	@$(RUN_SCHEME) build/test_workbench_tagging_runner.scm

test_scheme_subset_interp: build/compiler_passes.scm src/workbench/scheme_interp.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm src/workbench/scheme_interp.scm $(PASS_COMMON) tests/workbench/test_scheme_subset_interp.scm > build/test_scheme_subset_interp_runner.scm
	@$(RUN_SCHEME) build/test_scheme_subset_interp_runner.scm

test_workbench_cogen: build/compiler.scm build/compiler_passes.scm $(PASS_COMMON) build/proteus_stdlib_gc.o
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_workbench_cogen.scm > build/test_workbench_cogen_runner.scm
	@$(RUN_SCHEME) build/test_workbench_cogen_runner.scm
	@echo "--- E2E Standalone ELF64 CLI Generation Verification (proteus-cogen) ---"
	./bin/proteus-cogen --interpreter build/test_sample_interp.scm --grammar build/test_sample_grammar.peg --output build/test_calc_compiler_cli --runtime-model tagging
	readelf -h build/test_calc_compiler_cli | grep -q "ELF64"
	./build/test_calc_compiler_cli --help > /dev/null
	./build/test_calc_compiler_cli build/sample_input.expr -o build/sample_output.bin
	@out1=$$(./build/sample_output.bin); test "$$out1" = "42" || { echo "FAIL: sample_output.bin=$$out1"; exit 1; }
	@out1s=$$(./build/test_calc_compiler_cli build/sample_input.expr --target=eval --stream-cps); \
	out1n=$$(./build/test_calc_compiler_cli build/sample_input.expr --target=eval --no-stream-cps); \
	test "$$out1s" = "$$out1n" || { echo "FAIL: stream-cps=$$out1s vs no-stream-cps=$$out1n"; exit 1; }
	@echo "--- E2E Direct Cogen Compiler Option Verification (build/compiler.scm --cogen) ---"
	@$(RUN_SCHEME) build/compiler.scm -- --cogen --interpreter=build/test_sample_interp.scm --grammar=build/test_sample_grammar.peg -o build/test_compiler_opt_cli --runtime-model=nanbox
	readelf -h build/test_compiler_opt_cli | grep -q "ELF64"
	./build/test_compiler_opt_cli --help > /dev/null
	./build/test_compiler_opt_cli build/sample_input.expr -o build/sample_output2.bin
	@out2=$$(./build/sample_output2.bin); test "$$out2" = "42" || { echo "FAIL: sample_output2.bin=$$out2"; exit 1; }

test_cogen_stream_cps_lowering: build/compiler_passes.scm src/peg/runtime.scm $(PASS_COMMON) tests/workbench/test_cogen_stream_cps_lowering.scm
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm src/peg/runtime.scm $(PASS_COMMON) tests/workbench/test_cogen_stream_cps_lowering.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm

test_cogen_r7rs_production_bridge: build/compiler_passes.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm src/vm/lir_interpreter.scm build/proteus_stdlib_gc.o bin/proteus bin/proteus-vm $(PASS_COMMON) tests/workbench/test_cogen_r7rs_production_bridge.scm tests/workbench/test_cogen_r7rs_production_bridge.sh
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm src/workbench/scheme_interp.scm src/jit/case_b_eval.scm $(PASS_COMMON) tests/workbench/test_cogen_r7rs_production_bridge.scm > build/tests/$@/runner.scm
	@chmod +x tests/workbench/test_cogen_r7rs_production_bridge.sh
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/workbench/test_cogen_r7rs_production_bridge.sh

test_scheme_frontend_cogen_parity: build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_scheme_frontend_cogen_parity.scm tests/workbench/test_scheme_frontend_cogen_parity.sh
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_scheme_frontend_cogen_parity.scm > build/tests/$@/runner.scm
	@chmod +x tests/workbench/test_scheme_frontend_cogen_parity.sh
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/workbench/test_scheme_frontend_cogen_parity.sh

test_cogen_psds_bta_and_tiers: build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_psds_bta_and_tiers.scm bin/proteus bin/proteus-cogen
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_psds_bta_and_tiers.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm
	@echo "--- E2E Generated <dsl>c --cng-opt=fast|opt Parity & CWE-20 (#1363) ---"
	@printf '(define (eval-rule x) x)\n' > build/tests/$@/interp.scm
	@printf 'entry = expr\nexpr = num\n' > build/tests/$@/gram.peg
	@printf '1 ? (20 + 22) : (99 * 99)\n' > build/tests/$@/sample.expr
	@./bin/proteus-cogen --interpreter build/tests/$@/interp.scm --grammar build/tests/$@/gram.peg --output build/tests/$@/dslc --runtime-model tagging >/dev/null
	@v_fast=$$(build/tests/$@/dslc build/tests/$@/sample.expr --target=eval --cng-opt=fast); \
	v_opt=$$(build/tests/$@/dslc build/tests/$@/sample.expr --target=eval --cng-opt=opt); \
	test "$$v_fast" = "42" && test "$$v_opt" = "42" || { echo "FAIL: fast=$$v_fast opt=$$v_opt"; exit 1; }
	@build/tests/$@/dslc build/tests/$@/sample.expr --target=scheme --cng-opt=fast -o build/tests/$@/out_fast.scm
	@build/tests/$@/dslc build/tests/$@/sample.expr --target=scheme --cng-opt=opt -o build/tests/$@/out_opt.scm
	@sz_fast=$$(stat -c%s build/tests/$@/out_fast.scm); sz_opt=$$(stat -c%s build/tests/$@/out_opt.scm); \
	echo "  [PASS] residual scheme size: fast=$${sz_fast} B vs opt=$${sz_opt} B"; \
	test "$$sz_opt" -lt "$$sz_fast" || { echo "FAIL: expected opt < fast size"; exit 1; }
	@if build/tests/$@/dslc build/tests/$@/sample.expr --target=eval --cng-opt=invalid >/dev/null 2>build/tests/$@/bad1.err; then \
		echo "FAIL: dslc accepted --cng-opt=invalid"; exit 1; fi
	@grep -q "COGEN-INVALID-OPT" build/tests/$@/bad1.err
	@if ./bin/proteus build --cogen --interpreter=build/tests/$@/interp.scm --grammar=build/tests/$@/gram.peg --cng-opt=invalid -o build/tests/$@/bad.bin >/dev/null 2>build/tests/$@/bad2.err; then \
		echo "FAIL: proteus accepted --cng-opt=invalid"; exit 1; fi
	@grep -q "COGEN-INVALID-OPT" build/tests/$@/bad2.err
	@echo "PASS: test_cogen_psds_bta_and_tiers"
	@echo "--- E2E Direct Cogen Multi-Target (ELF / C99 / Scheme / Eval) & Dual-Span Error Diagnostics ---"
	printf "let a = 10 + 5; a * 2\n" > build/sample_infix.dsl
	./build/test_calc_compiler_cli build/sample_infix.dsl -o build/sample_infix_out.bin
	@out3=$$(./build/sample_infix_out.bin); test "$$out3" = "30" || { echo "FAIL: infix ELF=$$out3"; exit 1; }
	./build/test_calc_compiler_cli build/sample_infix.dsl --target=c -o build/sample_infix_out.c
	$(CC) -O2 build/sample_infix_out.c -o build/sample_infix_c_bin
	@out4=$$(./build/sample_infix_c_bin); test "$$out4" = "30" || { echo "FAIL: infix C99=$$out4"; exit 1; }
	./build/test_calc_compiler_cli build/sample_infix.dsl --target=scheme -o build/sample_infix_out.scm
	@if grep -qE "eval-dispatch|stage-now|stage-later|assq" build/sample_infix_out.scm; then echo "FAIL: Tower Collapse incomplete"; exit 1; fi
	@out5=$$(./build/test_calc_compiler_cli build/sample_infix.dsl --target=eval); test "$$out5" = "30" || { echo "FAIL: infix eval=$$out5"; exit 1; }
	printf "let a = ;\n" > build/sample_bad.dsl
	@if err_out=$$(./build/test_calc_compiler_cli build/sample_bad.dsl --diag-format=sexpr 2>&1 >/dev/null); then \
		echo "FAIL: malformed guest input should exit non-zero"; exit 1; \
	else \
		echo "$$err_out" | grep -q "(dual-span" || { echo "FAIL: missing (dual-span in error: $$err_out"; exit 1; }; \
	fi
	@rm -f build/sample_infix.dsl build/sample_infix_out.bin build/sample_infix_out.c build/sample_infix_c_bin build/sample_infix_out.scm build/sample_bad.dsl
	@echo "[PASS] All Direct Cogen tests, Zero-Gauche ELF64 CLI generation, multi-target execution, and dual-span diagnostics passed."

test_gen_stdlib_bundle: $(GEN_STDLIB_BUNDLE_DEP) $(RUN_PROTEUS_VM_DEP) | $(LINT_SEXPR_DEP)
	@mkdir -p build/tmp_gsb_test_1412
	@$(LINT_SEXPR_CMD) scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm tests/compiler/test_gen_stdlib_bundle.scm
	@$(RUN_PROTEUS_VM) -l scripts/gen_stdlib_bundle_core.scm tests/compiler/test_gen_stdlib_bundle.scm
	@if [ "$(VERIFY_GOSH_COMPAT)" = "1" ] && [ "$(USE_GOSH)" = "1" ] && [ "$(RUN_PROTEUS_VM)" != "$(RUN_SCHEME)" ]; then \
		$(RUN_SCHEME) -l scripts/gen_stdlib_bundle_core.scm tests/compiler/test_gen_stdlib_bundle.scm >/dev/null; \
	fi
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x build/gen_stdlib_bundle ]; then \
		./build/gen_stdlib_bundle --help >/dev/null; \
		if ./build/gen_stdlib_bundle -o build/tmp_gsb_test_1412/out.scm build/__nonexistent_gsb_1412__.scm >/dev/null 2>&1; then \
			echo "FAIL: build/gen_stdlib_bundle should fail on missing source" >&2; exit 1; \
		fi; \
		if ./build/gen_stdlib_bundle -o "../outside_1412.scm" scripts/gen_stdlib_bundle.scm >/dev/null 2>&1; then \
			echo "FAIL: build/gen_stdlib_bundle should reject path traversal (CWE-22)" >&2; exit 1; \
		fi; \
		if ./build/gen_stdlib_bundle -o build/tmp_gsb_test_1412/out.scm --embed-binary scripts/gen_stdlib_bundle.scm --symbol 'bad)(sym' >/dev/null 2>&1; then \
			echo "FAIL: build/gen_stdlib_bundle should reject unsafe --symbol (CWE-94)" >&2; exit 1; \
		fi; \
	fi
	@rm -rf build/tmp_gsb_test_1412
	@echo "[PASS] test_gen_stdlib_bundle passed (unit tests + lint + gosh fallback + AOT security checks)."

test_gen_lib_registry: build/gen_proteus_net_registry.scm build/gen_proteus_net_keep.scm build/gen_proteus_workbench_registry.scm build/gen_proteus_workbench_keep.scm $(RUN_PROTEUS_VM_DEP) | $(LINT_SEXPR_DEP)
	@echo "=== Running SSOT .sld Library Registry Generator & Keep-List Tests (Issues #1147 / #1149 / #1151) ==="
	@$(LINT_SEXPR_CMD) scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm tests/compiler/test_gen_stdlib_bundle.scm scripts/verify_sha256_core.scm tests/compiler/test_verify_sha256_and_verifiers.scm scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm tests/compiler/test_verify_markdown_links.scm scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm scripts/proteus_build_core.scm scripts/proteus_build.scm tests/compiler/test_proteus_build_orchestrator.scm scripts/gen_interp_sbi.scm tests/compiler/test_gen_lib_registry.scm build/gen_proteus_net_registry.scm build/gen_proteus_net_keep.scm build/gen_proteus_workbench_registry.scm build/gen_proteus_workbench_keep.scm
	@$(RUN_PROTEUS_VM) -l scripts/gen_lib_registry_core.scm tests/compiler/test_gen_lib_registry.scm
	@echo "[PASS] test_gen_lib_registry passed (unit tests + lint + net/workbench keep-fn SSOT parity)."

test_kernel_abi_and_jit_intrinsics: bin/proteus bin/proteus-cng bin/proteus-vm build/proteus-modular
	@echo "=== Running Kernel ABI & Static JIT Hint Verifier Unit Suite (#1151) ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/compiler/test_kernel_abi_and_jit_intrinsics.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Running Kernel ABI & Forged Hint E2E Suite (#1151) ==="
	$(PYTHON) tests/compiler/test_kernel_abi_e2e.py
	@echo "PASS: test_kernel_abi_and_jit_intrinsics"

test_proteus_workbench_libs: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running (proteus workbench) Unit Suite (#1134) Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/workbench/test_proteus_workbench_libs.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF (proteus workbench) Unit Suite (#1134) ==="
	./build/proteus-modular --target=elf -o build/test_proteus_workbench_libs_aot tests/workbench/test_proteus_workbench_libs.scm
	@out=$$(timeout 15 ./build/test_proteus_workbench_libs_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_proteus_workbench_libs_aot -> $$out"; exit 1; }
	@rm -f build/test_proteus_workbench_libs_aot
	@if [ "$(PROTEUS_STATIC_EMBED)" != "1" ]; then \
		echo "=== Verifying Workbench Zero-Embed & Hot-Reload Without Rebuild (#1151) ==="; \
		cnt_jit=$$(nm bin/proteus | grep -cE "wb_make_evaluator|wb_specialize|stage_verify_tower_collapse" || true); \
		cnt_vm=$$(nm bin/proteus-vm | grep -cE "wb_make_evaluator|wb_specialize|stage_verify_tower_collapse" || true); \
		test "$$cnt_jit" = "0" || { echo "FAIL: bin/proteus still embeds $$cnt_jit workbench symbols"; exit 1; }; \
		test "$$cnt_vm" = "0" || { echo "FAIL: bin/proteus-vm still embeds $$cnt_vm workbench symbols"; exit 1; }; \
		echo "  [PASS] nm zero-embed: bin/proteus=0, bin/proteus-vm=0"; \
		TMP_WB=$$(mktemp -d /tmp/proteus_wb_hotreload_1151.XXXXXX); \
		trap 'rm -rf "$$TMP_WB"' EXIT; \
		mkdir -p "$$TMP_WB/proteus/workbench"; \
		cp lib/proteus/workbench.sld "$$TMP_WB/proteus/"; \
		cp lib/proteus/workbench/* "$$TMP_WB/proteus/workbench/"; \
		sed -i 's/evaluator context:/evaluator-hr-1151 context:/g' "$$TMP_WB/proteus/workbench/workbench_impl.scm"; \
		for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
			out=$$(PROTEUS_LIB_PATH="$$TMP_WB" $$cmd -e '(import (scheme base) (scheme write) (proteus workbench)) (display (wb-format-diagnostic-human (quote E1) (quote error) (wb-make-dual-span "g.dsl" 1 1 "i.scm" 2 2) "boom"))'); \
			echo "$$out" | grep -q "evaluator-hr-1151 context:" || { echo "FAIL: workbench hot-reload $$cmd -> $$out"; rm -rf "$$TMP_WB"; exit 1; }; \
			echo "  [PASS] hot-reload $$cmd -> evaluator-hr-1151"; \
		done; \
		rm -rf "$$TMP_WB"; \
	fi
	@echo "PASS: test_proteus_workbench_libs (5 modes + AOT ELF + zero-embed + hot-reload)"

test_mini_rules_e2e: bin/proteus bin/proteus-cng bin/proteus-vm bin/proteus-cc compiler build/proteus_stdlib_gc.o
	@echo "=== Running mini_rules E2E & Unified CLI Suite (#1135) ==="
	@bash tests/workbench/test_mini_rules_e2e.sh

test_ai_repair_protocol: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_ai_repair_protocol.scm
	@mkdir -p "build/tests/$@"
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_ai_repair_protocol.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_levels_and_diagnostics: bin/proteus bin/proteus-cc tests/axiom/test_axiom_levels_and_diagnostics.sh
	@echo "=== Running Axiom Staged Levels & Diagnostic CLI Suite (#1348) ==="
	@bash tests/axiom/test_axiom_levels_and_diagnostics.sh

test_proteus_axiom_equiv_lib: bin/proteus bin/proteus-vm lib/proteus/axiom/equiv.sld lib/proteus/axiom/equiv_api.scm tests/axiom/test_proteus_axiom_equiv_lib.scm tests/axiom/test_proteus_axiom_equiv_lib.sh
	@echo "=== Running (proteus axiom equiv) 4-Mode R7RS Library Suite (#1356) ==="
	@bash tests/axiom/test_proteus_axiom_equiv_lib.sh

test_tiered_jit_prefilter_regression: bin/proteus tests/jit/test_tiered_jit_prefilter_regression.sh
	@echo "=== Running Tier-1 JIT Prefilter & r12 Rewind Regression (#1442) ==="
	@bash tests/jit/test_tiered_jit_prefilter_regression.sh

test_proteus_guide: bin/proteus tests/compiler/test_proteus_guide.sh
	@echo "=== Running proteus guide CLI E2E Suite (#1187) ==="
	@bash tests/compiler/test_proteus_guide.sh

test_cogen_verify_oracle: bin/proteus compiler build/proteus-modular build/proteus_stdlib_gc.o
	@echo "=== Running Cogen --verify-oracle & verify superopt Suite (#1137) ==="
	@bash tests/workbench/test_cogen_verify_oracle.sh

test_cogen_oracle_fuzz_shrink: build/compiler_passes.scm $(PASS_COMMON) lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/workbench/test_cogen_oracle_fuzz_shrink.scm tests/workbench/test_cogen_oracle_fuzz_shrink.sh bin/proteus
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm $(PASS_COMMON) lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm tests/workbench/test_cogen_oracle_fuzz_shrink.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm
	@bash tests/workbench/test_cogen_oracle_fuzz_shrink.sh

test_cogen_rodata_and_cache_perf: build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_rodata_and_cache_perf.scm tests/workbench/test_cogen_rodata_and_cache_perf.sh bin/proteus-cogen bin/proteus-boot bin/proteus-cng
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_rodata_and_cache_perf.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/workbench/test_cogen_rodata_and_cache_perf.sh

test_cogen_dslc_multi_target_export: build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_dslc_multi_target_export.scm tests/workbench/test_cogen_dslc_multi_target_export.sh bin/proteus bin/proteus-cogen bin/proteus-vm
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_dslc_multi_target_export.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm
	@bash tests/workbench/test_cogen_dslc_multi_target_export.sh

test_cogen_heterogeneous_gpu: build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_heterogeneous_gpu.scm tests/workbench/test_cogen_heterogeneous_gpu.sh bin/proteus bin/proteus-cogen bin/proteus-vm
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_heterogeneous_gpu.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm
	@bash tests/workbench/test_cogen_heterogeneous_gpu.sh

test_cogen_dsl_security_policy: build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_dsl_security_policy.scm tests/workbench/test_cogen_dsl_security_policy.sh bin/proteus bin/proteus-cogen
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_dsl_security_policy.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm
	@bash tests/workbench/test_cogen_dsl_security_policy.sh

test_cogen_peg_loop_mem: build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_peg_loop_mem.scm tests/workbench/test_cogen_peg_loop_mem.sh bin/proteus bin/proteus-cogen
	@mkdir -p build/tests/$@
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_cogen_peg_loop_mem.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm
	@chmod +x tests/workbench/test_cogen_peg_loop_mem.sh
	@bash tests/workbench/test_cogen_peg_loop_mem.sh

test_cogen_fixpoint: bin/proteus-boot bin/proteus-vm bin/proteus bin/proteus-cogen build/proteus_stdlib_gc.o tests/workbench/test_quadruple_futamura_oracle.scm tests/workbench/test_case_c_offline_futamura_cogen.scm tests/workbench/test_cogen_fixpoint.sh tests/workbench/test_cogen_second_lang_fixpoint.sh tests/fixtures/cogen_minic/minic.peg tests/fixtures/cogen_minic/minic_interp.scm
	@chmod +x tests/workbench/test_cogen_fixpoint.sh tests/workbench/test_cogen_second_lang_fixpoint.sh
	@bash tests/workbench/test_cogen_fixpoint.sh

test_regalloc_global_box_spill: bin/proteus-boot tests/compiler/test_regalloc_global_box_spill.scm
	@mkdir -p build/tests/$@
	@./bin/proteus-boot --target=elf tests/compiler/test_regalloc_global_box_spill.scm -o build/tests/$@/runner.elf >/dev/null
	@./build/tests/$@/runner.elf
	@rm -rf build/tests/$@

test_c_lib_ffi_e2e: bin/proteus compiler build/proteus-modular
	@echo "=== Running C ABI Library Export & Python/Go/Rust FFI Suite (#1138) ==="
	@bash tests/backend/test_c_lib_ffi_e2e.sh

test_shared_lib_packaging: bin/proteus compiler build/proteus-modular
	@echo "=== Running Cross-OS Shared Library (.so/.dylib/.dll) & CMake/pkg-config Suite (#1326) ==="
	@bash tests/backend/test_shared_lib_packaging.sh

test_self_hosted_elf_shared_linker: bin/proteus bin/proteus-cc
	@echo "=== Running Self-Hosted ELF64 Shared Library Linker Suite (#1417) ==="
	@bash tests/backend/test_self_hosted_elf_shared_linker.sh

test_self_hosted_macho_pe_dll: bin/proteus bin/proteus-cc
	@echo "=== Running Self-Hosted Mach-O .dylib & PE32+ .dll Builder Suite (#1417) ==="
	@bash tests/backend/test_self_hosted_macho_pe_dll.sh

test_export_bindings_e2e: bin/proteus compiler build/proteus-modular
	@echo "=== Running Multi-Language Typed Bindings Generator Suite (#1327) ==="
	@bash tests/backend/test_export_bindings_e2e.sh

test_export_attestation: bin/proteus compiler build/proteus-modular
	@echo "=== Running Proof-Carrying ABI Attestation Manifest Suite (#1328) ==="
	@bash tests/backend/test_export_attestation.sh

test_wasm_component_export: bin/proteus bin/proteus-vm compiler build/proteus-modular
	@echo "=== Running Wasm Component Model (WIT) Export Suite (#1336) ==="
	@bash tests/backend/test_wasm_component_export.sh

test_export_diff_oracle: bin/proteus bin/proteus-vm compiler build/proteus-modular
	@echo "=== Running 5-Way Export-Layer Cross-Backend Differential Oracle (#1337) ==="
	@bash tests/backend/test_export_diff_oracle.sh

test_factory_showcase: bin/proteus bin/proteus-vm compiler build/proteus-modular
	@echo "=== Running Direct Cogen x Export Factory 1-Command Showcase (#1338) ==="
	@bash examples/factory_showcase/ship_factory.sh

test_rust_lib_export: bin/proteus compiler build/proteus-modular
	@echo "=== Running Proof-Carrying Safe Rust Export Suite (#1333) ==="
	@bash tests/backend/test_rust_lib_export.sh

test_native_obj_export_mode2: bin/proteus compiler build/proteus-modular
	@echo "=== Running Mode 2 Native --target=obj Export & Shared Runtime Suite (#1325) ==="
	@bash tests/backend/test_native_obj_export_mode2.sh

test_wasm_via_c_e2e: bin/proteus compiler build/proteus-modular
	@echo "=== Running Wasm32 / Browser / WASI Export Suite (--target=wasm-via-c, #1140) ==="
	@bash tests/backend/test_wasm_via_c_e2e.sh

test_wasm_via_c_runtime_e2e: bin/proteus compiler build/proteus-modular
	@echo "=== Running Wasm32 Runtime Foundation Suite (--target=wasm-js-via-c, #1193) ==="
	@bash tests/backend/test_wasm_via_c_runtime_e2e.sh

test_proteus_vm_wasm_e2e: wasm-vm tests/backend/test_proteus_vm_wasm_e2e.sh
	@echo "=== Running Real proteus-vm.wasm E2E Suite (wasm-minimal, #1194) ==="
	@bash tests/backend/test_proteus_vm_wasm_e2e.sh

test_proteus_net_vm_wasm_e2e: wasm-net-vm tests/backend/test_proteus_net_vm_wasm_e2e.sh
	@echo "=== Running Real proteus-net-vm.wasm Virtual-Loopback E2E Suite (#1238) ==="
	@bash tests/backend/test_proteus_net_vm_wasm_e2e.sh

test_proteus_compiler_wasm_e2e: wasm-compiler tests/backend/test_proteus_compiler_wasm_e2e.sh
	@echo "=== Running Real proteus-compiler.wasm E2E Suite (wasm-compiler, #1195) ==="
	@bash tests/backend/test_proteus_compiler_wasm_e2e.sh

test_proteus_codegen_preview_wasm_e2e: wasm-codegen-preview tests/backend/test_proteus_codegen_preview_wasm_e2e.sh
	@echo "=== Running Real proteus-codegen-preview.wasm E2E Suite (#1236) ==="
	@bash tests/backend/test_proteus_codegen_preview_wasm_e2e.sh

test_proteus_cc_wasm_e2e: wasm-cc wasm-codegen-preview tests/backend/test_proteus_cc_wasm_e2e.sh
	@echo "=== Running Real proteus-cc.wasm C99 + LIR VM E2E Suite (#1237) ==="
	@bash tests/backend/test_proteus_cc_wasm_e2e.sh

test_wasm_native_e2e: bin/proteus compiler build/proteus-modular
	@echo "=== Running Native Wasm32 Backend & Embedded DSL Package Suite (--target=wasm, #1141) ==="
	@bash tests/backend/test_wasm_native_e2e.sh

test_wasm_js_e2e: bin/proteus compiler build/proteus-modular
	@echo "=== Running Wasm32 Host-Abstracted (--target=wasm-js), WAT Preview & JS Host Suite (#1188) ==="
	@bash tests/backend/test_wasm_js_e2e.sh

test_wasm_linker_gc_sections_e2e: bin/proteus compiler build/proteus-modular wasm-stdlib tests/backend/test_wasm_linker_gc_sections_e2e.sh
	@echo "=== Running Precompiled stdlib.wasm.o & Pure-Scheme Wasm Linker --gc-sections E2E Suite (#1198) ==="
	@bash tests/backend/test_wasm_linker_gc_sections_e2e.sh

test_wasm_pipeline_parity_e2e: bin/proteus compiler build/proteus-modular wasm-stdlib wasm-compiler tests/backend/test_wasm_pipeline_parity_e2e.sh
	@echo "=== Running Unified Wasm32 Compile Pipeline Parity & Contract Suite (#1199) ==="
	@bash tests/backend/test_wasm_pipeline_parity_e2e.sh

test_playground_r7rs_wasm: wasm-vm wasm-compiler tests/backend/test_playground_r7rs_wasm.sh
	@echo "=== Running Playground R7RS Conformance Wasm Suite (Issue #1245) ==="
	@bash tests/backend/test_playground_r7rs_wasm.sh

test_playground_site_e2e: bin/proteus $(VERIFY_PAGES_SITE_DEP) tests/backend/test_playground_site_e2e.sh
	@echo "=== Running Browser Playground UI, Assets & CSP Suite (#1189) ==="
	@bash tests/backend/test_playground_site_e2e.sh

verify_wasm_stubs_parity: $(VERIFY_WASM_STUBS_PARITY_DEP)
	@$(VERIFY_WASM_STUBS_PARITY_CMD)

test_wasm_unified_zero_clang: bin/proteus compiler build/proteus-modular tests/backend/test_wasm_unified_zero_clang.sh
	@echo "=== Running Unified Native Wasm Zero-Clang E2E Suite (#1418) ==="
	@bash tests/backend/test_wasm_unified_zero_clang.sh

test_wasm_e2e: verify_wasm_stubs_parity test_wasm_unified_zero_clang test_wasm_via_c_runtime_e2e test_proteus_vm_wasm_e2e test_proteus_net_vm_wasm_e2e test_proteus_compiler_wasm_e2e test_proteus_codegen_preview_wasm_e2e test_proteus_cc_wasm_e2e test_wasm_linker_gc_sections_e2e test_wasm_pipeline_parity_e2e test_playground_r7rs_wasm test_playground_site_e2e
	@echo "[PASS] test_wasm_e2e completed (stubs parity + 9 Wasm E2E suites + Playground E2E)."

verify_public_claims: $(VERIFY_PUBLIC_CLAIMS_DEP)
	@$(VERIFY_PUBLIC_CLAIMS_CMD) --check

test_verify_sha256_and_verifiers: $(RUN_PROTEUS_CNG_DEP) scripts/verify_wasm_stubs_parity_core.scm scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/verify_public_claims_core.scm scripts/verify_pages_site_core.scm tests/compiler/test_verify_sha256_and_verifiers.scm
	@$(RUN_PROTEUS_CNG) -l scripts/verify_wasm_stubs_parity_core.scm -l scripts/verify_sha256_core.scm -l scripts/gen_playground_r7rs_samples_core.scm -l scripts/verify_public_claims_core.scm -l scripts/verify_pages_site_core.scm tests/compiler/test_verify_sha256_and_verifiers.scm
	@if [ "$(VERIFY_GOSH_COMPAT)" = "1" ] && [ "$(USE_GOSH)" = "1" ] && [ "$(RUN_PROTEUS_CNG)" != "$(RUN_SCHEME)" ]; then \
		$(RUN_SCHEME) -l scripts/verify_wasm_stubs_parity_core.scm -l scripts/verify_sha256_core.scm -l scripts/gen_playground_r7rs_samples_core.scm -l scripts/verify_public_claims_core.scm -l scripts/verify_pages_site_core.scm tests/compiler/test_verify_sha256_and_verifiers.scm >/dev/null; \
	fi

sync_public_claims: $(VERIFY_PUBLIC_CLAIMS_DEP)
	@$(VERIFY_PUBLIC_CLAIMS_CMD) --sync

test_workbench_dwarf: build/compiler.scm build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_workbench_dwarf.scm > build/test_workbench_dwarf_runner.scm
	@$(RUN_SCHEME) build/test_workbench_dwarf_runner.scm
	@echo "--- readelf --debug-dump=decodedline Verification ---"
	readelf --debug-dump=decodedline build/test_dwarf_guest.elf | grep "sample_rule.cti" > /dev/null
	@echo "[PASS] readelf decodedline verified: sample_rule.cti line mappings successfully bound in DWARF .debug_line"

test_guest_dwarf_unwind_e2e: bin/proteus compiler build/proteus-modular
	@echo "=== Running Guest Dual Source Span DWARF & Stack Unwind E2E Test (Issue #1142) ==="
	@bash tests/workbench/test_guest_dwarf_unwind_e2e.sh

test_workbench_cti_ql_e2e: build/compiler.scm build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_workbench_cti_ql_e2e.scm > build/test_workbench_cti_ql_e2e_runner.scm
	@$(RUN_SCHEME) build/test_workbench_cti_ql_e2e_runner.scm
	@echo "--- CTI-QL E2E readelf DWARF Line Table Verification ---"
	readelf --debug-dump=decodedline build/test_cti_detector.elf | grep "sample_rule.cti" > /dev/null
	@echo "[PASS] readelf decodedline verified: sample_rule.cti line mappings successfully bound in CTI-QL ELF"

generate_peg_meta_parser: $(PEG_SOURCES) scripts/generate_peg_meta_parser.scm $(ROOT_DIR)/src/peg/grammars/peg_meta.peg | $(LINT_SEXPR_DEP)
	@mkdir -p build
	cat $(PEG_SOURCES) scripts/generate_peg_meta_parser.scm > build/gen_peg_meta_parser_runner.scm
	@$(RUN_PROTEUS_SCRIPT) build/gen_peg_meta_parser_runner.scm
	@$(LINT_SEXPR_CMD) src/peg/compiler/generated_meta_parser.scm

test_peg_meta_parser_freshness: $(PEG_SOURCES) scripts/generate_peg_meta_parser.scm $(ROOT_DIR)/src/peg/grammars/peg_meta.peg src/peg/compiler/generated_meta_parser.scm | $(LINT_SEXPR_DEP)
	@mkdir -p build
	cp src/peg/compiler/generated_meta_parser.scm build/generated_meta_parser.bak.scm
	cat $(PEG_SOURCES) scripts/generate_peg_meta_parser.scm > build/gen_peg_meta_parser_runner.scm
	@$(RUN_PROTEUS_SCRIPT) build/gen_peg_meta_parser_runner.scm
	diff -u build/generated_meta_parser.bak.scm src/peg/compiler/generated_meta_parser.scm && rm -f build/generated_meta_parser.bak.scm
	@$(LINT_SEXPR_CMD) src/peg/compiler/generated_meta_parser.scm
	@if grep -qE 'peg:(seq|alt|star|plus|opt|and|not|gather|rule)|rule-cells|\(set! ' src/peg/compiler/generated_meta_parser.scm; then \
		echo "[FAIL] Forbidden CPS combinator or local set! found in src/peg/compiler/generated_meta_parser.scm" >&2; exit 1; \
	fi
	@echo "[PASS] src/peg/compiler/generated_meta_parser.scm is deterministically up-to-date (Stage 1 == Stage 2)."

test_peg: test_peg_meta_parser_freshness test_peg_runtime test_peg_compiler test_peg_self_hosting test_peg_emit_scheme test_peg_self_hosting_aot test_peg_cpython_e2e test_peg_grammars test_c99_peg_grammar
	@echo "[PASS] All Pure Scheme PEG Parser Generator tests passed successfully."

test_peg_runtime: $(PASS_COMMON) $(PEG_SOURCES)
	@mkdir -p build
	cat $(PASS_COMMON) src/peg/runtime.scm tests/peg/test_peg_runtime.scm > build/test_peg_runtime_runner.scm
	@$(RUN_SCHEME) build/test_peg_runtime_runner.scm

test_peg_compiler: $(PASS_COMMON) $(PEG_SOURCES)
	@mkdir -p build
	cat $(PASS_COMMON) $(PEG_SOURCES) tests/peg/test_peg_compiler.scm > build/test_peg_compiler_runner.scm
	@$(RUN_SCHEME) build/test_peg_compiler_runner.scm

test_peg_self_hosting: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/peg/test_peg_self_hosting.scm > build/test_peg_self_hosting_runner.scm
	@$(RUN_SCHEME) build/test_peg_self_hosting_runner.scm

test_peg_emit_scheme: $(PASS_COMMON) $(PEG_SOURCES)
	@mkdir -p build build/test_emit_scm
	cat $(PASS_COMMON) $(PEG_SOURCES) tests/peg/test_peg_emit_scheme.scm > build/test_peg_emit_scheme_runner.scm
	@$(RUN_SCHEME) build/test_peg_emit_scheme_runner.scm

test_peg_self_hosting_aot: $(COMPILER_DEP) build/proteus_stdlib.o test_peg_self_hosting test_peg_emit_scheme tests/peg/test_peg_self_hosting_aot.sh | $(LINT_SEXPR_DEP)
	@PROTEUS_COMPILER_CMD="$(PROTEUS_COMPILER)" AS="$(AS)" ASFLAGS="$(ASFLAGS)" LD="$(LD)" LDFLAGS="$(LDFLAGS)" bash tests/peg/test_peg_self_hosting_aot.sh

test_peg_cpython_e2e: $(PASS_COMMON) $(PEG_SOURCES)
	@mkdir -p build
	cat $(PASS_COMMON) $(PEG_SOURCES) tests/peg/test_peg_cpython_e2e.scm > build/test_peg_cpython_e2e_runner.scm
	@$(RUN_SCHEME) build/test_peg_cpython_e2e_runner.scm

test_peg_grammars: $(PASS_COMMON) $(PEG_SOURCES)
	@mkdir -p build
	cat $(PASS_COMMON) $(PEG_SOURCES) tests/peg/test_peg_grammars.scm > build/test_peg_grammars_runner.scm
	@$(RUN_SCHEME) build/test_peg_grammars_runner.scm

# --- Python 3.12 Frontend Preparation Tests (Issue #1461 / Phase Py0) ---
test_python_prep: $(PASS_COMMON) src/core/binding.scm $(PYTHON_FRONTEND_PREP_SOURCES) \
                  tests/python/test_peg_token_runtime.scm \
                  tests/python/test_py312_tokenizer.scm \
                  tests/python/test_py312_ast_and_legb.scm \
                  tests/python/test_py312_cpython_tokenize_diff.sh
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x bin/proteus-vm ]; then \
		./bin/proteus-vm -l $(PASS_COMMON) -l src/peg/token_runtime.scm tests/python/test_peg_token_runtime.scm; \
		./bin/proteus-vm -l $(PASS_COMMON) -l src/peg/token_runtime.scm -l src/frontends/python/tokenizer.scm tests/python/test_py312_tokenizer.scm; \
		./bin/proteus-vm -l $(PASS_COMMON) -l src/core/binding.scm \
			-l src/peg/token_runtime.scm -l src/frontends/python/py_lang.scm \
			-l src/frontends/python/tokenizer.scm -l src/frontends/python/scope_legb.scm \
			-l src/frontends/python/frontend_prep.scm tests/python/test_py312_ast_and_legb.scm; \
		bash tests/python/test_py312_cpython_tokenize_diff.sh; \
	else \
		mkdir -p build; \
		cat $(PASS_COMMON) src/peg/token_runtime.scm tests/python/test_peg_token_runtime.scm > build/test_peg_token_runtime_runner.scm; \
		$(RUN_SCHEME) build/test_peg_token_runtime_runner.scm; \
		cat $(PASS_COMMON) src/peg/token_runtime.scm src/frontends/python/tokenizer.scm tests/python/test_py312_tokenizer.scm > build/test_py312_tokenizer_runner.scm; \
		$(RUN_SCHEME) build/test_py312_tokenizer_runner.scm; \
		cat $(PASS_COMMON) src/core/binding.scm $(PYTHON_FRONTEND_PREP_SOURCES) tests/python/test_py312_ast_and_legb.scm > build/test_py312_ast_and_legb_runner.scm; \
		$(RUN_SCHEME) build/test_py312_ast_and_legb_runner.scm; \
		bash tests/python/test_py312_cpython_tokenize_diff.sh; \
	fi
	@echo "[PASS] Python 3.12 frontend preparation suite passed."

test_residual_anf_to_lir: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/workbench/test_residual_anf_to_lir.scm > build/test_residual_anf_to_lir_runner.scm
	@$(RUN_SCHEME) build/test_residual_anf_to_lir_runner.scm

test_self_hosting_fixed_point: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_self_hosting_fixed_point.scm > build/test_self_hosting_fixed_point_runner.scm
	@$(RUN_SCHEME) build/test_self_hosting_fixed_point_runner.scm

test_typed_lir: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_typed_lir.scm > build/test_typed_lir_runner.scm
	@$(RUN_SCHEME) build/test_typed_lir_runner.scm

test_braun_ssa_arbitrary_cfg: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p "build/tests/$@"
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_braun_ssa_arbitrary_cfg.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_loop_unswitch_bce: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p "build/tests/$@"
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_loop_unswitch_bce.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_loop_fusion: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_loop_fusion.scm > build/test_loop_fusion_runner.scm
	@$(RUN_SCHEME) build/test_loop_fusion_runner.scm

test_lir_overflow_and_unsigned: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_lir_overflow_and_unsigned.scm > build/test_lir_overflow_and_unsigned_runner.scm
	@$(RUN_SCHEME) build/test_lir_overflow_and_unsigned_runner.scm

test_sysv_abi_calls: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/c99/test_sysv_abi_calls.scm > build/test_sysv_abi_calls_runner.scm
	@$(RUN_SCHEME) build/test_sysv_abi_calls_runner.scm

test_elf_sections_and_reloc: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) tests/backend/test_elf_sections_and_reloc.scm > build/test_elf_sections_and_reloc_runner.scm
	@$(RUN_SCHEME) build/test_elf_sections_and_reloc_runner.scm
	@chmod +x build/test_linked_multi_obj && ./build/test_linked_multi_obj || [ $$? -eq 42 ]
	@chmod +x build/test_dyn_secs_exec && ./build/test_dyn_secs_exec || [ $$? -eq 42 ]
	@ld -m elf_x86_64 -static --gc-sections build/test_dyn_secs.o -o build/test_dyn_secs_gnu && \
	  (./build/test_dyn_secs_gnu || [ $$? -eq 42 ]) && \
	  ! nm build/test_dyn_secs_gnu | grep -q ' dead_fn$$'
	@echo "  [PASS] Executable multi-object & dynamic-section GC link run verified (exit code: 42)"

test_gc_sections_tree_shaking: build/proteus-modular build/proteus_kernel_stdlib_gc.o
	@bash tests/backend/test_gc_sections_tree_shaking.sh

test_fuzz_lir: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p "build/tests/$@"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" bash tests/lir/test_fuzz_lir.sh

test_opt_o2: build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_opt_o2_egraph_sra_1cfa.scm bin/proteus-cc tests/c99/test_c99_sra_e2e.sh
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/lir/132b2_c99_sra.scm src/lir/132c0_mir_egraph.scm src/lir/132c8_mir_inline.scm tests/lir/test_opt_o2_egraph_sra_1cfa.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_opt_o2_egraph_sra_1cfa.scm > "build/tests/$@/runner.scm"
	@$(RUN_SCHEME) "build/tests/$@/runner.scm"
	@bash tests/c99/test_c99_sra_e2e.sh

test_opt_o3: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/compiler/test_opt_o3_uniqueness_fbip_region.scm build/proteus-modular build/proteus_stdlib_gc.o tests/runtime/test_opt_o3_fbip_region_e2e.sh
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/frontends/scheme/120c_uniqueness_region.scm src/frontends/scheme/122_fbip_reuse.scm tests/compiler/test_opt_o3_uniqueness_fbip_region.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/compiler/test_opt_o3_uniqueness_fbip_region.scm > "build/tests/$@/runner.scm"
	@$(RUN_SCHEME) "build/tests/$@/runner.scm"
	@PROTEUS_COMPILER_CMD="$(ROOT_DIR)/build/proteus-modular" bash tests/runtime/test_opt_o3_fbip_region_e2e.sh

test_opt_o4: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_opt_o4_unroll_slp.scm bin/proteus-cc tests/c99/test_c99_opt_o4_unroll_slp_e2e.sh
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/lir/132c5_mir_loop_unroll.scm src/lir/132c7_mir_slp_vec.scm tests/lir/test_opt_o4_unroll_slp.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_opt_o4_unroll_slp.scm > "build/tests/$@/runner.scm"
	@$(RUN_SCHEME) "build/tests/$@/runner.scm"
	@bash tests/c99/test_c99_opt_o4_unroll_slp_e2e.sh

test_opt_o5: build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_opt_o5_coloring_sched_peephole.scm bin/proteus-cc tests/c99/test_c99_opt_o5_e2e.sh
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/lir/133c2_regalloc_coloring.scm src/lir/133c_lir_regalloc.scm src/backends/x86_64/143e_x86_sched.scm src/backends/x86_64/143a_x86_peephole_rules.scm src/backends/x86_64/143_backend_x86_peephole.scm src/backends/aarch64/153_backend_aarch64_peephole.scm src/core/verify/peephole_exhaustive_verifier.scm tests/lir/test_opt_o5_coloring_sched_peephole.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_opt_o5_coloring_sched_peephole.scm > "build/tests/$@/runner.scm"
	@$(RUN_SCHEME) "build/tests/$@/runner.scm"
	@bash tests/c99/test_c99_opt_o5_e2e.sh

test_ir_mutation_dast_smoke: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_ir_mutation_dast.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,tests/lir/test_ir_mutation_dast.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_ir_mutation_dast.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"
	@$(AS) --64 "build/tests/$@/native_check.s" -o "build/tests/$@/native_check.o"
	@$(LD) -m elf_x86_64 -static "build/tests/$@/native_check.o" -o "build/tests/$@/native_check"
	@$(CC) -std=c99 -O2 -Wall -Wextra -Werror -pedantic "build/tests/$@/native_check.c" -o "build/tests/$@/native_check_c"
	@exp="$$(cat "build/tests/$@/expected.txt")"; \
	got_x86="$$(PROTEUS_PRINT_RESULT=1 "build/tests/$@/native_check")"; \
	got_c="$$(PROTEUS_PRINT_RESULT=1 "build/tests/$@/native_check_c")"; \
	echo "  [TRIPLE-LIR] vm=$$exp x86-64=$$got_x86 c99=$$got_c"; \
	test "$$exp" = "$$got_x86" && test "$$exp" = "$$got_c"
	@$(AS) --64 "build/tests/$@/mir_ssa_check.s" -o "build/tests/$@/mir_ssa_check.o"
	@$(LD) -m elf_x86_64 -static "build/tests/$@/mir_ssa_check.o" -o "build/tests/$@/mir_ssa_check"
	@$(CC) -std=c99 -O2 -Wall -Wextra -Werror -pedantic "build/tests/$@/mir_ssa_check.c" -o "build/tests/$@/mir_ssa_check_c"
	@exp_m="$$(cat "build/tests/$@/mir_ssa_expected.txt")"; \
	got_mx86="$$(PROTEUS_PRINT_RESULT=1 "build/tests/$@/mir_ssa_check")"; \
	got_mc="$$(PROTEUS_PRINT_RESULT=1 "build/tests/$@/mir_ssa_check_c")"; \
	echo "  [TRIPLE-MIR] vm=$$exp_m x86-64=$$got_mx86 c99=$$got_mc"; \
	test "$$exp_m" = "$$got_mx86" && test "$$exp_m" = "$$got_mc"
	@echo "  [PASS] Structure-aware LIR + MIR SSA mutation DAST triple oracle (<lir-vm> == x86-64 == C99) matched."

test_lir_interpreter: src/lir/lir_op_meta.scm src/lir/lir_semantics.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_lir_interpreter.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/lir/lir_op_meta.scm src/lir/lir_semantics.scm src/vm/lir_interpreter.scm tests/lir/test_lir_interpreter.scm)
	@echo '(define *static-constants* (cons '\''() '\''()))' > build/test_lir_interpreter_runner.scm
	cat src/lir/lir_op_meta.scm src/lir/lir_semantics.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_lir_interpreter.scm >> build/test_lir_interpreter_runner.scm
	@$(RUN_SCHEME) build/test_lir_interpreter_runner.scm

test_lir_semantics: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_lir_semantics.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/lir/lir_op_meta.scm src/lir/lir_semantics.scm tests/lir/test_lir_semantics.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_lir_semantics.scm > build/test_lir_semantics_runner.scm
	@$(RUN_SCHEME) build/test_lir_semantics_runner.scm

test_lir_op_meta_dce: build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_lir_op_meta_dce.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/lir/lir_op_meta.scm src/lir/lir_semantics.scm tests/lir/test_lir_op_meta_dce.scm)
	cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_lir_op_meta_dce.scm > build/test_lir_op_meta_dce_runner.scm
	@$(RUN_SCHEME) build/test_lir_op_meta_dce_runner.scm

test_program_facts_and_dep_graph: build/compiler_passes.scm $(PASS_COMMON) tests/backend/test_program_facts_and_dep_graph.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/backends/common/backend_driver.scm src/backends/scheme/180_backend_scheme.scm src/backends/scheme/180a_scheme_runtime.scm tests/backend/test_program_facts_and_dep_graph.scm)
	cat build/compiler_passes.scm $(PASS_COMMON) tests/backend/test_program_facts_and_dep_graph.scm > build/test_program_facts_and_dep_graph_runner.scm
	@$(RUN_SCHEME) build/test_program_facts_and_dep_graph_runner.scm

test_pass_vm_tv: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) tests/lir/test_pass_vm_tv.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/core/pass_manager.scm tests/lir/test_pass_vm_tv.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) tests/lir/test_pass_vm_tv.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_self_sast: build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_self_sast.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/core/sast.scm src/core/sast_rule_engine.scm src/core/sast_c99_rules.scm src/core/sast_boundary_rules.scm src/core/sast_mir_taint_rules.scm src/core/sast_hygiene_rules.scm src/core/diagnostic.scm src/core/nanopass_meta.scm src/core/nanopass.scm tests/compiler/test_self_sast.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_self_sast.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_sast_dast_advanced: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm lib/core/random.scm src/peg/fuzzer.scm tests/compiler/test_sast_dast_advanced.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/core/sast.scm src/core/sast_mir_taint_rules.scm src/core/dataflow.scm src/core/diagnostic.scm $(BACKEND_C_PASSES) lib/core/random.scm src/peg/fuzzer.scm tests/compiler/test_sast_dast_advanced.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm lib/core/random.scm src/peg/fuzzer.scm tests/compiler/test_sast_dast_advanced.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_post_pass_checkers: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/compiler/test_post_pass_checkers.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/lir/lir_verifier.scm tests/compiler/test_post_pass_checkers.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/compiler/test_post_pass_checkers.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_ir_verify_v2_bridge: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/lir/test_ir_verify_v2_bridge.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/lir/lir_verifier.scm src/core/pass_manager.scm src/core/verify/peephole_exhaustive_verifier.scm src/lir/133_lir_peephole.scm src/lir/133b_lir_liveness_forward.scm src/lir/133d_lir_c99_opt.scm src/backends/x86_64/143_backend_x86_peephole.scm src/backends/x86_64/143c_x86_peephole_reg_mem.scm tests/lir/test_ir_verify_v2_bridge.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/lir/test_ir_verify_v2_bridge.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_hir_verify_v3: build/compiler_passes.scm lib/core/box.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm tests/compiler/test_hir_verify_v3.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/core/verifier.scm src/core/pass_manager.scm tests/compiler/test_hir_verify_v3.scm)
	@cat build/compiler_passes.scm lib/core/box.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm tests/compiler/test_hir_verify_v3.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_c99_sema_sast_v3: bin/proteus-cc tests/c99/test_c99_sema_sast_v3.sh
	@PROTEUS_CC="./bin/proteus-cc" RUN_SCHEME="$(RUN_SCHEME)" bash tests/c99/test_c99_sema_sast_v3.sh

test_c99_sast_pack: bin/proteus-cc tests/c99/test_c99_security_sast_pack.sh
	@PROTEUS_CC="./bin/proteus-cc" bash tests/c99/test_c99_security_sast_pack.sh

test_sast_boundary_pack: build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_sast_boundary_pack.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/core/sast_boundary_rules.scm tests/compiler/test_sast_boundary_pack.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_sast_boundary_pack.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

self_sast: build/compiler_passes.scm $(PASS_COMMON) $(PASSES)
	@mkdir -p "build/tests/$@"
	@echo "=== Running Self-SAST Gate over Proteus Compiler Sources ==="
	@cp build/compiler_passes.scm "build/tests/$@/runner.scm"
	@printf '(reset-diagnostic-state!)\n(sast-reset-violations!)\n(enable-self-sast!)\n' >> "build/tests/$@/runner.scm"
	@for f in $(PASSES); do \
		printf '(sast-audit-scheme-file "%s")\n' "$$f" >> "build/tests/$@/runner.scm"; \
	done
	@printf '(let ((n (sast-violation-count)))\n  (display "Self-SAST compiler audit complete: ") (display n) (display " violation(s).") (newline)\n  (when (> n 0) (exit 1)))\n' >> "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_proof_dsl: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) tests/axiom/test_proof_dsl.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,lib/proteus/axiom/diff_logic.scm lib/proteus/axiom/tactics.scm src/axiom/proof_verifier.scm tests/axiom/test_proof_dsl.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) $(PASS_COMMON) tests/axiom/test_proof_dsl.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_define_verified_refinement: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) tests/axiom/test_define_verified_refinement.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,lib/proteus/axiom/diff_logic.scm lib/proteus/axiom/tactics.scm src/axiom/proof_verifier.scm src/frontends/scheme/015_dsl_expander.scm tests/axiom/test_define_verified_refinement.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) $(PASS_COMMON) tests/axiom/test_define_verified_refinement.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_define_semantics_ssot: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) tests/axiom/test_define_semantics_ssot.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/semantics_dsl.scm src/frontends/scheme/015_dsl_expander.scm tests/axiom/test_define_semantics_ssot.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) $(PASS_COMMON) tests/axiom/test_define_semantics_ssot.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_with_reuse_fbip_dsl: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) tests/axiom/test_with_reuse_fbip_dsl.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/proof_verifier.scm src/frontends/scheme/015_dsl_expander.scm tests/axiom/test_with_reuse_fbip_dsl.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) $(PASS_COMMON) tests/axiom/test_with_reuse_fbip_dsl.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_tactics_and_dogfood: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) lib/proteus/axiom/verified_stdlib.scm tests/axiom/test_axiom_tactics_and_dogfood.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,lib/proteus/axiom/diff_logic.scm lib/proteus/axiom/tactics.scm lib/proteus/axiom/verified_stdlib.scm src/axiom/proof_verifier.scm tests/axiom/test_axiom_tactics_and_dogfood.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) $(PASS_COMMON) tests/axiom/test_axiom_tactics_and_dogfood.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_proof_equiv_v2: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_proof_equiv_v2.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/obs_spec.scm src/axiom/equiv/kernel.scm src/axiom/proof_verifier.scm src/lir/lir_semantics.scm src/core/dataflow.scm tests/axiom/test_proof_equiv_v2.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_proof_equiv_v2.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_kernel: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_kernel.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/obs_spec.scm src/axiom/equiv/normalize.scm src/axiom/equiv/lrat_checker.scm src/axiom/equiv/bv_search.scm src/axiom/equiv/bv_solver.scm src/axiom/equiv/symexec.scm src/axiom/equiv/simulation.scm src/axiom/equiv/security_check.scm src/axiom/equiv/kernel.scm src/axiom/proof_verifier.scm src/lir/lir_semantics.scm tests/axiom/test_axiom_kernel.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_kernel.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_simulation: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_simulation.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/obs_spec.scm src/axiom/equiv/normalize.scm src/axiom/equiv/lrat_checker.scm src/axiom/equiv/bv_search.scm src/axiom/equiv/bv_solver.scm src/axiom/equiv/symexec.scm src/axiom/equiv/simulation.scm src/axiom/equiv/security_check.scm src/axiom/equiv/kernel.scm src/axiom/proof_verifier.scm src/lir/lir_semantics.scm tests/axiom/test_axiom_simulation.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_simulation.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_bv_solver: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_bv_solver.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/obs_spec.scm src/axiom/equiv/normalize.scm src/axiom/equiv/lrat_checker.scm src/axiom/equiv/bv_search.scm src/axiom/equiv/bv_solver.scm src/axiom/equiv/symexec.scm src/axiom/equiv/simulation.scm src/axiom/equiv/security_check.scm src/axiom/equiv/kernel.scm src/axiom/proof_verifier.scm src/lir/lir_semantics.scm tests/axiom/test_axiom_bv_solver.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_bv_solver.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_hash_consing_dag: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_hash_consing_dag.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/normalize.scm src/axiom/equiv/symexec.scm tests/axiom/test_axiom_hash_consing_dag.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_hash_consing_dag.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_rewrite_lemmas: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_rewrite_lemmas.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/normalize.scm src/axiom/equiv/bv_solver.scm src/axiom/equiv/audit.scm src/axiom/equiv/simulation.scm src/axiom/equiv/kernel.scm src/axiom/proof_verifier.scm tests/axiom/test_axiom_rewrite_lemmas.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_rewrite_lemmas.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_pass_hybrid_tv_unit: build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_pass_hybrid_tv.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/hybrid_tv.scm src/axiom/equiv/prefilter.scm src/core/pass_manager.scm src/driver/driver.scm src/driver/c_driver.scm tests/axiom/test_pass_hybrid_tv.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_pass_hybrid_tv.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_pass_hybrid_tv: test_pass_hybrid_tv_unit
	@chmod +x tests/axiom/test_pass_hybrid_tv.sh
	@bash tests/axiom/test_pass_hybrid_tv.sh

test_axiom_smtlib2_export_unit: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_smtlib2_export.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/smtlib2_export.scm src/driver/driver.scm src/driver/jit.scm tests/axiom/test_axiom_smtlib2_export.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_smtlib2_export.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_smtlib2_export: test_axiom_smtlib2_export_unit
	@chmod +x tests/axiom/test_axiom_smtlib2_export.sh
	@bash tests/axiom/test_axiom_smtlib2_export.sh

test_axiom_superopt_loop_unit: build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_axiom_superopt_loop.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/superopt_loop.scm src/axiom/equiv/patch_apply.scm src/axiom/equiv/prefilter.scm src/driver/driver.scm src/driver/jit.scm tests/axiom/test_axiom_superopt_loop.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_axiom_superopt_loop.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_superopt_loop: test_axiom_superopt_loop_unit
	@chmod +x tests/axiom/test_axiom_superopt_loop.sh
	@bash tests/axiom/test_axiom_superopt_loop.sh

test_axiom_security_check: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_security_check.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/obs_spec.scm src/axiom/equiv/normalize.scm src/axiom/equiv/lrat_checker.scm src/axiom/equiv/bv_search.scm src/axiom/equiv/bv_solver.scm src/axiom/equiv/symexec.scm src/axiom/equiv/simulation.scm src/axiom/equiv/security_check.scm src/axiom/equiv/kernel.scm src/axiom/proof_verifier.scm src/lir/lir_semantics.scm tests/axiom/test_axiom_security_check.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_security_check.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_prefilter: build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_axiom_prefilter.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/prefilter.scm src/vm/lir_interpreter.scm tests/axiom/test_axiom_prefilter.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_axiom_prefilter.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_superopt_pipeline: build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_axiom_superopt_pipeline.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/patch_apply.scm src/axiom/equiv/prefilter.scm src/axiom/equiv/kernel.scm src/axiom/proof_verifier.scm src/lir/133_lir_peephole.scm src/driver/driver.scm src/driver/c_driver.scm tests/axiom/test_axiom_superopt_pipeline.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_axiom_superopt_pipeline.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_pco_o4_o5_superopt_e2e: build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_pco_o4_o5_superopt_e2e.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/lir/132c7_mir_slp_vec.scm src/core/verify/peephole_exhaustive_verifier.scm src/axiom/equiv/patch_apply.scm tests/axiom/test_pco_o4_o5_superopt_e2e.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm $(PASS_COMMON) tests/axiom/test_pco_o4_o5_superopt_e2e.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

.PHONY: verify_all_peephole_rules_axiom
verify_all_peephole_rules_axiom: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p "build/tests/$@"
	@cat build/compiler_passes.scm $(PASS_COMMON) > "build/tests/$@/runner.scm"
	@printf '%s\n' '(let ((res (verify-all-registered-peephole-rules-axiom))) (if (and (pair? res) (eq? (car res) (quote ok))) (begin (display "[PASS] verify_all_peephole_rules_axiom: ") (write (cadr res)) (newline)) (begin (display "[FAIL] verify_all_peephole_rules_axiom: ") (write res) (newline) (exit 1))))' >> "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_cert_export_and_tcb_ratchet: build/compiler_passes.scm scripts/verify_tcb_ratchet.scm $(PASS_COMMON) tests/axiom/test_cert_export_and_tcb_ratchet.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/cert_export.scm scripts/verify_tcb_ratchet.scm tests/axiom/test_cert_export_and_tcb_ratchet.scm)
	@cat build/compiler_passes.scm scripts/verify_tcb_ratchet.scm $(PASS_COMMON) tests/axiom/test_cert_export_and_tcb_ratchet.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

.PHONY: verify_tcb_ratchet
verify_tcb_ratchet: scripts/verify_tcb_ratchet.scm
	@mkdir -p "build/tests/$@"
	@cat scripts/verify_tcb_ratchet.scm > "build/tests/$@/runner.scm"
	@printf '%s\n' '(let ((res (tcb-ratchet-verify-all))) (if (and (pair? res) (eq? (car res) (quote ok))) (begin (display "[PASS] verify_tcb_ratchet: total=") (display (cadr res)) (display "/") (display (caddr res)) (display " lines, 0 forbidden symbols\n")) (begin (display "[FAIL] verify_tcb_ratchet: ") (write res) (newline) (exit 1))))' >> "build/tests/$@/runner.scm"
	@$(RUN_PROTEUS_VM) "build/tests/$@/runner.scm"

test_axiom_typed_lir: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_typed_lir.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/typed_lir.scm src/axiom/equiv/kernel.scm src/lir/lir_verifier.scm src/frontends/scheme/120_alias_escape.scm src/axiom/proof_verifier.scm src/lir/132c_mir_ssa_opts.scm src/lir/133d_lir_c99_opt.scm tests/axiom/test_axiom_typed_lir.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_typed_lir.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_equiv_of_meets: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_equiv_of_meets.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/normalize.scm src/axiom/equiv/lrat_checker.scm src/axiom/equiv/bv_search.scm src/axiom/equiv/bv_solver.scm src/axiom/equiv/kernel.scm src/axiom/typed_lir.scm src/core/dataflow.scm src/axiom/proof_verifier.scm tests/axiom/test_axiom_equiv_of_meets.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_equiv_of_meets.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_audit: build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_audit.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/audit.scm src/axiom/equiv/simulation.scm src/axiom/equiv/kernel.scm src/axiom/proof_verifier.scm src/driver/driver.scm tests/axiom/test_axiom_audit.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/axiom/test_axiom_audit.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_axiom_trace_refinement: build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/runtime/deopt.scm src/workbench/scheme_interp.scm $(PASS_COMMON) tests/axiom/test_axiom_trace_refinement.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/axiom/equiv/obs_spec.scm src/axiom/equiv/symexec.scm src/axiom/equiv/simulation.scm src/axiom/equiv/kernel.scm src/lir/lir_semantics.scm src/jit/runtime/deopt.scm src/workbench/scheme_interp.scm tests/axiom/test_axiom_trace_refinement.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm src/jit/runtime/deopt.scm src/workbench/scheme_interp.scm $(PASS_COMMON) tests/axiom/test_axiom_trace_refinement.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_verify_text: build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_verify_text.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/core/verify/verify_text.scm src/backends/common/elf64_builder.scm src/backends/x86_64/144_backend_x86_elf.scm src/driver/driver.scm src/axiom/proof_verifier.scm tests/compiler/test_verify_text.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_verify_text.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_analyze_diff: build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_analyze_diff.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/core/verify/verify_text.scm src/core/verify/analyze_diff.scm src/driver/driver.scm src/core/module_header.scm tests/compiler/test_analyze_diff.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_analyze_diff.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_lir_picopass_synthesis: build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_lir_picopass_synthesis.scm
	@mkdir -p build/tests/$@
	$(call LINT_SEXPR_CHECK,src/core/nanopass_meta_extra.scm src/core/nanopass.scm src/frontends/scheme/015_dsl_expander.scm src/lir/128a_branch_fusion.scm src/lir/132c_mir_ssa_opts.scm src/lir/133a_lir_window_dse.scm src/lir/133d2_c99_local_addr_fold.scm src/backends/x86_64/143c5_x86_peephole_shift_fold.scm src/backends/aarch64/153_backend_aarch64_peephole.scm src/core/verify/peephole_exhaustive_verifier.scm tests/passes/test_lir_picopass_synthesis.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/passes/test_lir_picopass_synthesis.scm > build/tests/$@/runner.scm
	@$(RUN_SCHEME) build/tests/$@/runner.scm

test_peephole_exhaustive: build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_peephole_exhaustive.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/lir/lir_semantics.scm src/lir/133_lir_peephole.scm src/backends/x86_64/143_backend_x86_peephole.scm src/core/verify/peephole_exhaustive_verifier.scm src/core/module_header.scm tests/lir/test_peephole_exhaustive.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_peephole_exhaustive.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_dce_rewrite_rules_soundness: build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_dce_rewrite_rules_soundness.scm
	@mkdir -p "build/tests/$@"
	$(call LINT_SEXPR_CHECK,src/lir/135_lir_dce.scm src/lir/133a_lir_window_dse.scm src/lir/133_lir_peephole.scm src/core/verify/peephole_exhaustive_verifier.scm tests/lir/test_dce_rewrite_rules_soundness.scm)
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/lir/test_dce_rewrite_rules_soundness.scm > "build/tests/$@/runner.scm"
	@PROTEUS_TEST_BUILD_DIR="build/tests/$@" $(RUN_SCHEME) "build/tests/$@/runner.scm"

test_mix_equation_property: build/compiler_passes.scm lib/core/box.scm lib/core/test.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm $(PASS_COMMON) tests/workbench/test_mix_equation_property.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/core/eval_in_language.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm tests/workbench/test_mix_equation_property.scm)
	cat build/compiler_passes.scm lib/core/box.scm lib/core/test.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm $(PASS_COMMON) tests/workbench/test_mix_equation_property.scm > build/test_mix_equation_property_runner.scm
	@$(RUN_SCHEME) build/test_mix_equation_property_runner.scm

proof_check: $(COMPILER_DEP) build/proteus_stdlib.o tests/axiom/test_proof_compiler_contracts.scm
	@mkdir -p "build/tests/$@"
	@echo "=== Running Native Proof Contract & 0-Byte Theorem Erasure Verification (Issue #994) ==="
	$(call LINT_SEXPR_CHECK,tests/axiom/test_proof_compiler_contracts.scm)
	@echo "(!gc none) (!allow-extern #t) (!verify-proofs) (!proof-stats)" > "build/tests/$@/proof_contracts_input.scm"
	@cat lib/core/stdlib_macros.scm tests/axiom/test_proof_compiler_contracts.scm >> "build/tests/$@/proof_contracts_input.scm"
	$(PROTEUS_COMPILER) "build/tests/$@/proof_contracts_input.scm" > "build/tests/$@/proof_contracts.s" 2> "build/tests/$@/proof_stats.log"
	@cat "build/tests/$@/proof_stats.log" >&2
	@if ! grep -qE "pco-bce=[1-9][0-9]*" "build/tests/$@/proof_stats.log"; then \
		echo "ERROR: Expected non-zero pco-bce in [proof-stats] (Issue #1311)!" && exit 1; \
	fi
	@if ! grep -qE "pco-fuel=[1-9][0-9]*" "build/tests/$@/proof_stats.log"; then \
		echo "ERROR: Expected non-zero pco-fuel in [proof-stats] (Issue #1311)!" && exit 1; \
	fi
	@if grep -qE "thm_sum_add_zero|thm_abs_nonneg|thm_list_append_len|thm_arith_id" "build/tests/$@/proof_contracts.s"; then \
		echo "ERROR: Erased define-theorem symbols leaked into assembly output!" && exit 1; \
	fi
	@echo "[PASS] Confirmed 0-byte theorem erasure in compiled assembly output."
	$(AS) $(ASFLAGS) "build/tests/$@/proof_contracts.s" -o "build/tests/$@/proof_contracts.o"
	$(LD) $(LDFLAGS) "build/tests/$@/proof_contracts.o" build/proteus_stdlib.o -o "build/tests/$@/proof_contracts"
	@res="$$("./build/tests/$@/proof_contracts")"; echo "Output: $$res"; test "$$res" = "PROOF_CONTRACTS_OK"
	@echo "[PASS] Native proof contracts & BCE executable passed!"

# --- Parallel IR Verification & Axiom Gate (#1314) ---
IR_VERIFY_PREBUILD_TARGETS = build/compiler_passes.scm build/c99_grammar_embedded.scm build/proteus_stdlib.o bin/proteus bin/proteus-boot bin/proteus-cc lint_sexpr
IR_VERIFY_CORE_18_TARGETS = test_self_sast self_sast test_self_dast_smoke test_ir_mutation_dast_smoke test_pass_vm_tv test_peephole_exhaustive proof_check test_post_pass_checkers test_ir_verify_fast test_axiom_kernel test_axiom_simulation test_axiom_security_check test_axiom_typed_lir test_axiom_bv_solver test_axiom_rewrite_lemmas test_pass_hybrid_tv_unit test_axiom_smtlib2_export_unit test_axiom_superopt_loop_unit test_axiom_audit test_axiom_equiv_of_meets test_axiom_trace_refinement test_axiom_superopt_pipeline
IR_VERIFY_PARALLEL_TARGETS = $(IR_VERIFY_CORE_18_TARGETS) test_ir_verify_v2_bridge test_hir_verify_v3 test_c99_sema_sast_v3 test_sast_boundary_pack

test_ir_verify_parallel:
	@echo "=== [test_ir_verify_parallel Phase 1/2] Prebuilding read-only artifacts & batch lint ==="
	@$(MAKE) --no-print-directory $(IR_VERIFY_PREBUILD_TARGETS)
	@$(MAKE) --no-print-directory build/test_self_dast_smoke_bin
	@echo "=== [test_ir_verify_parallel Phase 2/2] Running $(words $(IR_VERIFY_PARALLEL_TARGETS)) IR/Axiom gates in parallel (TEST_JOBS=$(TEST_JOBS)) ==="
	@$(MAKE) --no-print-directory -j$(TEST_JOBS) SKIP_PER_TEST_LINT=1 $(IR_VERIFY_PARALLEL_TARGETS)
	@echo "[PASS] test_ir_verify_parallel completed successfully."

test_lir_dialect_separation: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_lir_dialect_separation.scm > build/test_lir_dialect_separation_runner.scm
	@$(RUN_SCHEME) build/test_lir_dialect_separation_runner.scm

test_parallel_move_resolver: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_parallel_move_resolver.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/lir/lir_parallel_move.scm src/lir/lir_verifier.scm src/lir/125_lir_continuation.scm src/lir/132a_braun_ssa_core.scm src/lir/132b_c99_mem2reg.scm src/lir/132c_mir_ssa_opts.scm src/lir/132_lir_braun_ssa.scm tests/lir/test_parallel_move_resolver.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_parallel_move_resolver.scm > build/test_parallel_move_resolver_runner.scm
	@$(RUN_SCHEME) build/test_parallel_move_resolver_runner.scm

test_hot_cold_block_splitting: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/compiler/test_hot_cold_block_splitting.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/lir/128_lir_branch_fusion.scm src/lir/130_lir.scm src/lir/133a_lir_window_dse.scm src/lir/133b_lir_liveness_forward.scm src/lir/133c_lir_regalloc.scm src/lir/133d_lir_c99_opt.scm src/lir/133_lir_peephole.scm src/backends/x86_64/140a_x86_isel.scm src/backends/x86_64/140c_x86_layout.scm tests/compiler/test_hot_cold_block_splitting.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/compiler/test_hot_cold_block_splitting.scm > build/test_hot_cold_block_splitting_runner.scm
	@$(RUN_SCHEME) build/test_hot_cold_block_splitting_runner.scm

test_general_inliner_fixpoint: build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_general_inliner_fixpoint.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/scheme/050_cp0.scm src/frontends/scheme/060_lvn.scm src/frontends/scheme/frontend_lang.scm src/core/pass_manager.scm tests/compiler/test_general_inliner_fixpoint.scm)
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_general_inliner_fixpoint.scm > build/test_general_inliner_fixpoint_runner.scm
	@$(RUN_SCHEME) build/test_general_inliner_fixpoint_runner.scm

test_0cfa_devirt_monomorph: build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_0cfa_devirt_monomorph.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/scheme/080_annotator.scm src/frontends/scheme/090_rtyper.scm src/frontends/scheme/110_closure_convert.scm src/core/module_header.scm tests/compiler/test_0cfa_devirt_monomorph.scm)
	cat build/compiler_passes.scm $(PASS_COMMON) tests/compiler/test_0cfa_devirt_monomorph.scm > build/test_0cfa_devirt_monomorph_runner.scm
	@$(RUN_SCHEME) build/test_0cfa_devirt_monomorph_runner.scm

test_value_representation: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/compiler/test_value_representation.scm > build/test_value_representation_runner.scm
	@$(RUN_SCHEME) build/test_value_representation_runner.scm

test_inline_asm: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/lir/test_inline_asm.scm > build/test_inline_asm_runner.scm
	@$(RUN_SCHEME) build/test_inline_asm_runner.scm

test_ir_serialization: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON)
	@mkdir -p build
	@rm -rf build/tmp_sbi_*
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) tests/compiler/test_ir_serialization.scm > build/test_ir_serialization_runner.scm
	@$(RUN_SCHEME) build/test_ir_serialization_runner.scm
	@rm -rf build/tmp_sbi_*

test_polyglot_dispatch: build/compiler_passes.scm tests/compiler/test_polyglot_dispatch.scm
	@mkdir -p build
	cat build/compiler_passes.scm tests/compiler/test_polyglot_dispatch.scm > build/test_polyglot_dispatch_runner.scm
	@$(RUN_SCHEME) build/test_polyglot_dispatch_runner.scm

test_backend_opcode_conformance: build/compiler_passes.scm tests/backend/test_backend_opcode_conformance.scm $(VERIFY_BACKEND_OPCODE_CONFORMANCE_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) tests/backend/test_backend_opcode_conformance.scm
	cat build/compiler_passes.scm tests/backend/test_backend_opcode_conformance.scm > build/test_backend_opcode_conformance_runner.scm
	@$(RUN_SCHEME) build/test_backend_opcode_conformance_runner.scm
	@$(VERIFY_BACKEND_OPCODE_CONFORMANCE_CMD)
	@$(VERIFY_BACKEND_OPCODE_CONFORMANCE_CMD) --self-test

test_backend_common_shared: build/compiler_passes.scm tests/backend/test_backend_common_shared.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/backends/common/backend_driver.scm src/backends/common/data_and_stubs.scm tests/backend/test_backend_common_shared.scm)
	cat build/compiler_passes.scm tests/backend/test_backend_common_shared.scm > build/test_backend_common_shared_runner.scm
	@$(RUN_SCHEME) build/test_backend_common_shared_runner.scm

test_c_ubsan_diff: build/compiler_passes.scm tests/backend/test_c_backend_meta_clauses.scm tests/backend/test_c_backend_meta_and_ubsan.sh bin/proteus-boot bin/proteus-cc
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,$(BACKEND_C_PASSES) tests/backend/test_c_backend_meta_clauses.scm)
	cat build/compiler_passes.scm tests/backend/test_c_backend_meta_clauses.scm > build/test_c_backend_meta_clauses_runner.scm
	@$(RUN_SCHEME) build/test_c_backend_meta_clauses_runner.scm
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/backend/test_c_backend_meta_and_ubsan.sh

test_c_backend_multi_os_osal: bin/proteus-boot build/proteus_stdlib.o tests/backend/test_c_backend_multi_os_osal.sh
	@PROTEUS_BIN="./bin/proteus-boot" bash tests/backend/test_c_backend_multi_os_osal.sh

test_scheme_backend_s0: build/compiler_passes.scm tests/backend/test_scheme_backend_s0.scm tests/backend/test_scheme_backend_s0.sh bin/proteus-boot bin/proteus-cc bin/proteus-vm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,$(BACKEND_SCHEME_PASSES) tests/backend/test_scheme_backend_s0.scm)
	cat build/compiler_passes.scm tests/backend/test_scheme_backend_s0.scm > build/test_scheme_backend_s0_runner.scm
	@$(RUN_SCHEME) build/test_scheme_backend_s0_runner.scm
	@PROTEUS_AOT="./bin/proteus-boot" PROTEUS_CC="./bin/proteus-cc" PROTEUS_VM="./bin/proteus-vm" bash tests/backend/test_scheme_backend_s0.sh

test_scheme_backend_s1: build/compiler_passes.scm tests/backend/test_scheme_backend_s1.scm tests/backend/test_scheme_backend_s1.sh bin/proteus-boot bin/proteus-cc bin/proteus-vm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,$(BACKEND_SCHEME_PASSES) tests/backend/test_scheme_backend_s1.scm)
	cat build/compiler_passes.scm tests/backend/test_scheme_backend_s1.scm > build/test_scheme_backend_s1_runner.scm
	@$(RUN_SCHEME) build/test_scheme_backend_s1_runner.scm
	@RUN_SCHEME="$(RUN_SCHEME)" PROTEUS_AOT="./bin/proteus-boot" PROTEUS_CC="./bin/proteus-cc" PROTEUS_VM="./bin/proteus-vm" bash tests/backend/test_scheme_backend_s1.sh

test_scheme_backend_s2: tests/backend/test_scheme_backend_s2.sh bin/proteus bin/proteus-boot bin/proteus-cc bin/proteus-vm
	@PROTEUS_BIN="./bin/proteus" PROTEUS_AOT="./bin/proteus-boot" PROTEUS_CC="./bin/proteus-cc" PROTEUS_VM="./bin/proteus-vm" RUN_SCHEME="$(RUN_SCHEME)" bash tests/backend/test_scheme_backend_s2.sh

test_scheme_backend_s3: build/compiler_passes.scm tests/backend/test_scheme_backend_s3.scm tests/backend/test_scheme_backend_s3.sh bin/proteus-boot bin/proteus-cc bin/proteus-vm | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/backends/scheme/180c_scheme_high.scm tests/backend/test_scheme_backend_s3.scm
	cat build/compiler_passes.scm tests/backend/test_scheme_backend_s3.scm > build/test_scheme_backend_s3_runner.scm
	@$(RUN_SCHEME) build/test_scheme_backend_s3_runner.scm
	@PROTEUS_AOT="./bin/proteus-boot" PROTEUS_CC="./bin/proteus-cc" PROTEUS_VM="./bin/proteus-vm" bash tests/backend/test_scheme_backend_s3.sh

test_backend_dce_phase1: bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng tests/backend/test_backend_dce_phase1.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/lir/135_lir_dce.scm src/backends/scheme/180a_scheme_runtime.scm src/backends/scheme/180_backend_scheme.scm src/backends/scheme/180c_scheme_high.scm src/backends/scheme/180d_scheme_lib.scm
	@bash tests/backend/test_backend_dce_phase1.sh

test_backend_dce_phase2: bin/proteus-boot bin/proteus-cc tests/backend/test_backend_dce_phase2.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/backends/common/backend_driver.scm src/backends/c/160a_c_runtime_header.scm src/backends/c/160_backend_c.scm src/backends/x86_64/140_backend_x86_64.scm src/backends/x86_64/140e_x86_runtime_stubs.scm src/backends/aarch64/150_backend_aarch64.scm src/backends/aarch64/150b_aarch64_emit.scm src/backends/aarch64/150c_aarch64_runtime_stubs.scm
	@bash tests/backend/test_backend_dce_phase2.sh

test_backend_dce_phase3_slowpath: bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng tests/backend/test_backend_dce_phase3_slowpath.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/lir/135_lir_dce.scm
	@bash tests/backend/test_backend_dce_phase3_slowpath.sh

test_backend_dce_cfg_simplify: bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng bin/proteus tests/backend/test_backend_dce_cfg_simplify.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/lir/135_lir_dce.scm src/backends/scheme/180b_scheme_isel.scm src/backends/scheme/180c_scheme_high.scm
	@bash tests/backend/test_backend_dce_cfg_simplify.sh

test_backend_dce_memory_free: bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng tests/backend/test_backend_dce_memory_free.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/backends/scheme/180_backend_scheme.scm src/backends/scheme/180a_scheme_runtime.scm src/backends/scheme/180b_scheme_isel.scm src/backends/c/160_backend_c.scm src/backends/c/160a_c_runtime_header.scm src/backends/wasm/170_backend_wasm.scm
	@bash tests/backend/test_backend_dce_memory_free.sh

test_backend_dce_abi_state_trim: bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng tests/backend/test_backend_dce_abi_state_trim.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/backends/scheme/180_backend_scheme.scm src/backends/scheme/180a_scheme_runtime.scm src/backends/scheme/180b_scheme_isel.scm src/backends/scheme/180d_scheme_lib.scm src/backends/c/160_backend_c.scm src/backends/c/160a_c_runtime_header.scm
	@bash tests/backend/test_backend_dce_abi_state_trim.sh

test_backend_dce_helper_spec: bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng tests/backend/test_backend_dce_helper_spec.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/backends/scheme/180_backend_scheme.scm src/backends/scheme/180a_scheme_runtime.scm src/backends/scheme/180b_scheme_isel.scm src/backends/scheme/180c_scheme_high.scm src/backends/scheme/180d_scheme_lib.scm
	@bash tests/backend/test_backend_dce_helper_spec.sh

test_backend_dce_fixpoint: bin/proteus bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng tests/backend/test_backend_dce_fixpoint.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/lir/135_lir_dce.scm
	@bash tests/backend/test_backend_dce_fixpoint.sh

test_backend_dce_ratchet: bin/proteus-boot bin/proteus-cc bin/proteus-vm tests/backend/test_backend_dce_ratchet.sh
	@bash tests/backend/test_backend_dce_ratchet.sh
	@bash tests/backend/test_backend_dce_ratchet.sh --self-test

test_scheme_backend_s15: build/compiler_passes.scm tests/backend/test_scheme_backend_s15.scm tests/backend/test_scheme_backend_s15.sh bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) src/backends/scheme/180d_scheme_lib.scm tests/backend/test_scheme_backend_s15.scm
	cat build/compiler_passes.scm tests/backend/test_scheme_backend_s15.scm > build/test_scheme_backend_s15_runner.scm
	@$(RUN_SCHEME) build/test_scheme_backend_s15_runner.scm
	@PROTEUS_AOT="./bin/proteus-boot" PROTEUS_CC="./bin/proteus-cc" PROTEUS_VM="./bin/proteus-vm" PROTEUS_CNG="./bin/proteus-cng" LINT_BIN="./build/lint_sexpr" bash tests/backend/test_scheme_backend_s15.sh

test_c_derived_sld_factory: bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng scripts/gen_c_derived_sld.sh scripts/third_party_cache.sh tests/backend/test_c_derived_sld_factory.sh | $(LINT_SEXPR_DEP)
	@PROTEUS_OFFLINE=1 PROTEUS_AOT="./bin/proteus-boot" PROTEUS_CC="./bin/proteus-cc" PROTEUS_VM="./bin/proteus-vm" PROTEUS_CNG="./bin/proteus-cng" LINT_BIN="./build/lint_sexpr" bash tests/backend/test_c_derived_sld_factory.sh

test_polyglot_f1_f2: build/compiler_passes.scm bin/proteus-cc tests/backend/test_polyglot_f1_f2.scm tests/backend/test_polyglot_f1_f2.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) tests/backend/test_polyglot_f1_f2.scm examples/polyglot/proteus/example/vec_math.sld
	cat build/compiler_passes.scm tests/backend/test_polyglot_f1_f2.scm > build/test_polyglot_f1_f2_runner.scm
	@$(RUN_SCHEME) build/test_polyglot_f1_f2_runner.scm
	@PROTEUS_CC="./bin/proteus-cc" bash tests/backend/test_polyglot_f1_f2.sh

test_polyglot_f3_callbacks: bin/proteus-cc build/proteus-modular tests/backend/test_polyglot_f3_callbacks.sh
	@PROTEUS_CC="./bin/proteus-cc" PROTEUS_MODULAR="./build/proteus-modular" bash tests/backend/test_polyglot_f3_callbacks.sh

test_polyglot_f4_opt_and_shadow: bin/proteus-cc build/proteus-modular tests/c99/test_polyglot_f4_opt_and_shadow.sh
	@PROTEUS_CC="./bin/proteus-cc" bash tests/c99/test_polyglot_f4_opt_and_shadow.sh

test_ir_verify_fast: bin/proteus bin/proteus-boot bin/proteus-cc tests/compiler/test_ir_verify_fast.sh
	@PROTEUS_BIN="./bin/proteus" PROTEUS_BOOT="./bin/proteus-boot" PROTEUS_CC="./bin/proteus-cc" bash tests/compiler/test_ir_verify_fast.sh

test_dual_mode_sld: build/compiler_passes.scm bin/proteus-boot bin/proteus-cc bin/proteus-vm bin/proteus-cng tests/backend/test_dual_mode_sld.scm tests/backend/test_dual_mode_sld.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) tests/backend/test_dual_mode_sld.scm lib/proteus/contrib/sha256.sld lib/proteus/contrib/sha256/portable.sld lib/proteus/contrib/lz4.sld lib/proteus/contrib/lz4/portable.sld lib/proteus/contrib/json.sld lib/proteus/contrib/json/portable.sld
	cat build/compiler_passes.scm tests/backend/test_dual_mode_sld.scm > build/test_dual_mode_sld_runner.scm
	@$(RUN_SCHEME) build/test_dual_mode_sld_runner.scm
	@PROTEUS_CC="./bin/proteus-cc" PROTEUS_AOT="./bin/proteus-boot" PROTEUS_VM="./bin/proteus-vm" PROTEUS_CNG="./bin/proteus-cng" bash tests/backend/test_dual_mode_sld.sh

verify_symtab_collisions: $(VERIFY_SYMTAB_COLLISIONS_DEP)
	@$(VERIFY_SYMTAB_COLLISIONS_CMD) --self-test --allow-missing bin/proteus bin/proteus-cc bin/proteus-vm bin/proteus-cng

test_symbol_hash_collision: build/compiler_passes.scm $(VERIFY_SYMTAB_COLLISIONS_DEP) bin/proteus-boot bin/proteus-vm bin/proteus-cng bin/proteus-cc tests/compiler/test_symbol_hash_collision.scm tests/compiler/test_symbol_hash_collision.sh | $(LINT_SEXPR_DEP)
	@$(LINT_SEXPR_CMD) tests/compiler/test_symbol_hash_collision.scm
	cat build/compiler_passes.scm tests/compiler/test_symbol_hash_collision.scm > build/test_symbol_hash_collision_runner.scm
	@$(RUN_SCHEME) build/test_symbol_hash_collision_runner.scm
	@PROTEUS_AOT="./bin/proteus-boot" PROTEUS_VM="./bin/proteus-vm" PROTEUS_CNG="./bin/proteus-cng" PROTEUS_CC="./bin/proteus-cc" PROTEUS_FULL="./bin/proteus" bash tests/compiler/test_symbol_hash_collision.sh

test_aarch64_b3: build/compiler_passes.scm tests/backend/test_aarch64_b3_ir_c99_peephole.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,$(BACKEND_AARCH64_PASSES) src/backends/aarch64/154a_aarch64_assembler.scm tests/backend/test_aarch64_b3_ir_c99_peephole.scm)
	cat build/compiler_passes.scm tests/backend/test_aarch64_b3_ir_c99_peephole.scm > build/test_aarch64_b3_runner.scm
	@$(RUN_SCHEME) build/test_aarch64_b3_runner.scm

test_aarch64_parity: bin/proteus-cc build/compiler_passes.scm tests/backend/test_aarch64_parity.sh
	@PROTEUS_CC="./bin/proteus-cc" RUN_SCHEME="$(RUN_SCHEME)" bash tests/backend/test_aarch64_parity.sh

test_backend_5way_diff: test_backend_4way_diff

test_typed_mir_wasm_c_diff: build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/backend/test_typed_mir_wasm_c_diff.scm tests/backend/test_typed_mir_wasm_c_diff.sh bin/proteus-vm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,tests/backend/test_typed_mir_wasm_c_diff.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/backend/test_typed_mir_wasm_c_diff.scm > build/test_typed_mir_wasm_c_diff_runner.scm
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/backend/test_typed_mir_wasm_c_diff.sh

test_backend_4way_diff: build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/backend/test_backend_4way_diff_emit.scm tests/backend/test_backend_4way_diff.sh bin/proteus-vm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,tests/backend/test_backend_4way_diff_emit.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/backend/test_backend_4way_diff_emit.scm > build/test_backend_4way_diff_runner.scm
	@RUN_SCHEME="$(RUN_SCHEME)" PROTEUS_VM="./bin/proteus-vm" bash tests/backend/test_backend_4way_diff.sh
	@bash tests/backend/test_backend_4way_diff.sh --self-test

test_cli_diagnostics: $(PROTEUS_BOOT) build/proteus_stdlib_gc.o
	@bash tests/compiler/test_cli_diagnostics.sh

test_bitwise_shift_inline_perf: $(PROTEUS_BOOT) bin/proteus bin/proteus-vm bin/proteus-cng
	@bash tests/compiler/test_bitwise_shift_inline_perf.sh

test_freestanding: compiler
	@echo "=== Running Zero-libc Bare-Metal Freestanding Tests ==="
	@PYTHONPATH=$(ROOT_DIR) $(PYTHON) -m pytest $(ROOT_DIR)/tests/backend/test_bare_metal_proteus.py -v

test_freestanding_syscall: compiler
	@echo "=== Running Zero-libc Bare-Metal Freestanding Raw Syscall Test ==="
	@PYTHONPATH=$(ROOT_DIR) $(PYTHON) -m pytest $(ROOT_DIR)/tests/backend/test_bare_metal_proteus.py -k test_bare_metal_raw_syscall_suite -v

test_freestanding_gc: compiler
	@echo "=== Running Zero-libc Bare-Metal Freestanding Demand-Paged BSS GC Test ==="
	@PYTHONPATH=$(ROOT_DIR) $(PYTHON) -m pytest $(ROOT_DIR)/tests/backend/test_bare_metal_proteus.py -k test_bare_metal_freestanding_gc_suite -v

test_freestanding_e2e: compiler
	@echo "=== Running Zero-libc Bare-Metal Freestanding E2E Test Suite ==="
	@bash tests/backend/test_freestanding_e2e.sh

build/scheme-stage1: build/proteus_kernel_stdlib.o build/stage1_compiler.o
	$(LD) $(LDFLAGS) $^ -o $@

build/scheme-stage2: build/proteus_kernel_stdlib.o build/stage2_compiler.o
	$(LD) $(LDFLAGS) $^ -o $@

build/scheme-stage3: build/proteus_kernel_stdlib.o build/stage3_compiler.o
	$(LD) $(LDFLAGS) $^ -o $@

verify_compiler_kernel_boundary: build/proteus_kernel_stdlib.o build/proteus_kernel_stdlib_gc.o build/proteus-modular bin/proteus-cc
	@echo "=== Verifying Compiler Minimal Kernel Stdlib Boundary (Issue #1182) ==="
	@for obj in build/proteus_kernel_stdlib.o build/proteus_kernel_stdlib_gc.o; do \
		leaked=$$(nm --defined-only "$$obj" | awk '{print $$3}' | grep -E '^proteus_(fn|gvar)_(eval|_pcttest_begin|check_report|make_comparator|_pctformat|format|list_sort|make_ephemeron|box|make_promise|make_parameter_1|make_parameter_2|make_hash_table|gc_collect_excl|runtime_main|values_list)$$' || true); \
		if [ -n "$$leaked" ]; then \
			echo "ERROR: Layer 1 symbol leaked into $$obj:" >&2; \
			echo "$$leaked" >&2; \
			exit 1; \
		fi; \
	done
	@echo "[PASS] Compiler kernel stdlib boundary verified (0 Layer 1 symbols in kernel objects; proteus-modular & proteus-cc linked cleanly)."

verify_kernel_boundary: verify_compiler_kernel_boundary bin/proteus bin/proteus-vm
	@echo "=== Verifying Full Runtime Kernel Boundary & Zero-Embed DAG (Issue #1151) ==="
	@if grep -nE 'tcp-serve-|http-serve-|wb-make-evaluator|wb-specialize|stage-verify-tower-collapse|green-wait-fd-|socket-accept' $(PROTEUS_KERNEL_LIBS); then \
		echo "ERROR: Upward library reference leaked into PROTEUS_KERNEL_LIBS!" >&2; \
		exit 1; \
	fi
	@if [ "$(PROTEUS_STATIC_EMBED)" != "1" ]; then \
		for b in bin/proteus bin/proteus-vm; do \
			cnt=$$(nm "$$b" | grep -cE 'tcp_serve_|http_serve_|wb_make_evaluator|wb_specialize|stage_verify_tower_collapse|sha256_crc32|sha256_digest|lz4_compress_bound|lz4_compress_block|lz4_decompress_block|json_validate|json_inspect|json_find_int|json_find_string|json_JsonStats' || true); \
			if [ "$$cnt" != "0" ]; then \
				echo "ERROR: $$b embeds $$cnt external Net/Workbench/Contrib symbol(s) under PROTEUS_STATIC_EMBED=0!" >&2; \
				exit 1; \
			fi; \
		done; \
		echo "  [PASS] nm zero-embed: bin/proteus=0, bin/proteus-vm=0 (Net + Workbench + Contrib)"; \
	fi
	@echo "[PASS] Kernel boundary verified (0 upward refs in PROTEUS_KERNEL_LIBS)."

test_interp_profiles:
	@bash tests/compiler/test_interp_profiles.sh

test_incremental_library_build: build/proteus-modular build/proteus_stdlib_gc.o bin/proteus
	@bash tests/compiler/test_incremental_library_build.sh

test_quality_gates_parallel:
	@bash tests/compiler/test_quality_gates_parallel.sh

test_rebuild_cascades:
	@bash tests/compiler/test_rebuild_cascades.sh

test_proteus_build_orchestrator: build/proteus-build tests/compiler/test_proteus_build_orchestrator.scm tests/compiler/test_proteus_build_orchestrator.sh
	@bash tests/compiler/test_proteus_build_orchestrator.sh

test_compiler_emit_perf_and_determinism: build/compiler_passes.scm
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/compiler/test_compiler_emit_perf_and_determinism.sh

test_compile_peak_rss_and_spec_budget: build/compiler_passes.scm
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/compiler/test_compile_peak_rss_and_spec_budget.sh

test_proteus_boot_phase1_opt: tests/compiler/test_proteus_boot_phase1_opt.sh
	@bash tests/compiler/test_proteus_boot_phase1_opt.sh

test_proteus_boot_phase2_opt: build/proteus_kernel_stdlib.o tests/compiler/test_proteus_boot_phase2_opt.sh
	@bash tests/compiler/test_proteus_boot_phase2_opt.sh

verify_zero_gauche:
	@echo "=== Checking for unexpected Gauche references in compiler & runner sources ==="
	@if git grep -n "([g]auche" -- src/core/ src/backends/ src/runtime/ src/driver/ src/workbench/ src/peg/ tests/compiler/test_self_dast.scm build/*.scm 2>/dev/null; then \
		echo "ERROR: Unexpected Gauche branch found in compiler/runner sources!" && exit 1; \
	fi
	@if git grep -n "[g]osh" -- bin/proteus-cogen src/workbench/cogen.scm src/peg/ tests/peg/test_peg_self_hosting_aot.sh tests/workbench/test_cogen_fixpoint.sh tests/workbench/test_cogen_second_lang_fixpoint.sh tests/fixtures/cogen_minic/minic_interp.scm 2>/dev/null; then \
		echo "ERROR: Unexpected gosh reference found in Direct Cogen or PEG sources!" && exit 1; \
	fi
	@echo "[PASS] Zero Gauche dependency check passed."
