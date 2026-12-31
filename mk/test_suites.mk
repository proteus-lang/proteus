# Proteus Aggregated Test Suites, Shards & Parallel Execution


test_lir_suite: build/compiler.scm
	@bash tests/runners/test_lir.sh

test_backend: build/compiler.scm
	@bash tests/runners/test_backend.sh

test_c_windows: build/compiler_passes.scm $(PASS_COMMON)
	@echo "=== Running Proteus C99 Backend Windows (MinGW-w64 / Wine64) Tests ==="
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/backend/test_c_backend_windows.scm > build/test_c_windows_runner.scm
	@$(RUN_SCHEME) build/test_c_windows_runner.scm
	@rm -f build/test_c_windows_runner.scm
	@echo "SUCCESS: Proteus C99 Backend Windows Tests PASSED!"

emit_c_windows_cases: build/compiler_passes.scm $(PASS_COMMON)
	@echo "=== Emitting Proteus C99 Backend Windows Test Cases ==="
	@mkdir -p build/windows_c99_cases
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/backend/emit_c_backend_windows_cases.scm > build/emit_c_windows_runner.scm
	@$(RUN_SCHEME) build/emit_c_windows_runner.scm
	@rm -f build/emit_c_windows_runner.scm

test_c_clang: build/compiler_passes.scm $(PASS_COMMON)
	@echo "=== Running Proteus C99 Backend Clang (macOS / Linux) Tests ==="
	@mkdir -p build
	@cat build/compiler_passes.scm $(PASS_COMMON) tests/backend/test_c_backend_clang.scm > build/test_c_clang_runner.scm
	@$(RUN_SCHEME) build/test_c_clang_runner.scm
	@rm -f build/test_c_clang_runner.scm
	@echo "SUCCESS: Proteus C99 Backend Clang Tests PASSED!"

test_c_macos: test_c_clang

test_c: compiler
	./tests/runners/test_c.sh

# --- Comprehensive Test Suite ---
test_aot: core compiler test_passes test_annotator test_rtyper test_lir
	PROTEUS_TEST_SKIP_UNIT=1 ./tests/runners/test.sh

check_scheme_no_diff: compiler
	@RUN_SCHEME="$(RUN_SCHEME)" PROTEUS_PASSES="$(PASSES)" bash tests/runners/check_scheme_no_diff.sh

SKIP_STATIC_GATES ?= 0

TEST_MEM_PER_JOB_MB ?= 512
TEST_JOBS ?= $(shell cpu=$$(nproc 2>/dev/null || echo 4); mem_kb=$$(awk '/^MemAvailable:/ {print $$2; exit}' /proc/meminfo 2>/dev/null || echo 0); if [ "$${mem_kb:-0}" -gt 0 ]; then mj=$$(( mem_kb / ($(TEST_MEM_PER_JOB_MB) * 1024) )); [ "$$mj" -lt 1 ] && mj=1; [ "$$mj" -lt "$$cpu" ] && echo "$$mj" || echo "$$cpu"; else echo "$$cpu"; fi)
TEST_JFLAG = $(if $(filter -j% --jobserver%,$(MAKEFLAGS)),,-j$(TEST_JOBS))

TEST_FAST_PREBUILD = $(if $(filter 1,$(HOST_NATIVE_X86_64)),bin/proteus-cc,) build/compiler_passes.scm build/c_driver_runner.scm build/proteus_stdlib.o build/stdlib_bundle.scm build/meta/module_manifest.scm build/c99_grammar_embedded.scm build/test_all_passes_only.scm compiler
TEST_FAST_STATIC_GATES = verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers test_verify_module_headers test_r7rs_traceability verify_wasm_stubs_parity
TEST_FAST_CORE_TARGETS = test_fast_c99_units test_fast_scheme_units check_scheme_no_diff test_c99_pch_opt_sh test_c99_e2e_sh test_in_memory_pipeline_sh test_runtime

test_fast_c99_units: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_pch_and_opt.scm tests/c99/test_c99_e2e_hello.scm tests/c99/test_c99_int_lowering.scm
	@mkdir -p build
	@$(RUN_SCHEME) scripts/run_scheme_shard.scm --name Fast-C99-Units --jobs 3 \
		--prelude build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) \
		          $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm \
		--tests tests/c99/test_c99_pch_and_opt.scm \
		        tests/c99/test_c99_e2e_hello.scm \
		        tests/c99/test_c99_int_lowering.scm

test_fast_scheme_units: build/compiler_passes.scm $(PASS_COMMON) build/test_all_passes_only.scm tests/compiler/test_passes.scm tests/compiler/test_in_memory_pipeline.scm
	@mkdir -p build
	@$(RUN_SCHEME) scripts/run_scheme_shard.scm --name Fast-Scheme-Units --jobs 3 \
		--prelude build/compiler_passes.scm $(PASS_COMMON) \
		--tests build/test_all_passes_only.scm \
		        tests/compiler/test_passes.scm \
		        tests/compiler/test_in_memory_pipeline.scm

test_fast:
	@echo "=== [test_fast Phase 1/2] Parallel shared artifact prebuild (TEST_JOBS=$(TEST_JOBS), flag='$(TEST_JFLAG)') ==="
	@$(MAKE) --no-print-directory $(TEST_JFLAG) $(TEST_FAST_PREBUILD)
ifeq ($(SKIP_STATIC_GATES),1)
	@echo "=== [test_fast Phase 2/2] Parallel core regression (SKIP_STATIC_GATES=1; pre-commit covers static gates) ==="
	@$(MAKE) --no-print-directory $(TEST_JFLAG) SKIP_PER_TEST_LINT=1 $(TEST_FAST_CORE_TARGETS)
else
	@echo "=== [test_fast Phase 2/2] Parallel static gates + core regression (TEST_JOBS=$(TEST_JOBS), flag='$(TEST_JFLAG)') ==="
	@$(MAKE) --no-print-directory $(TEST_JFLAG) SKIP_PER_TEST_LINT=1 $(TEST_FAST_CORE_TARGETS) $(TEST_FAST_STATIC_GATES)
endif
	@echo "[PASS] make test_fast completed successfully."

test_scheme_shard_1: build/compiler_passes.scm $(PASS_COMMON) test_all_passes
	@mkdir -p build
	@$(RUN_SCHEME) scripts/run_scheme_shard.scm --name S1-BaseA \
		--prelude build/compiler_passes.scm $(PASS_COMMON) \
		--tests tests/compiler/test_passes.scm \
		        tests/compiler/test_pass_manager.scm \
		        tests/compiler/test_pass_manager_cache_invalidation.scm \
		        tests/compiler/test_nanopass_source_span.scm \
		        tests/compiler/test_diagnostic_reporter.scm \
		        tests/compiler/test_dataflow.scm \
		        tests/compiler/test_scope.scm

test_scheme_shard_2: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	@$(RUN_SCHEME) scripts/run_scheme_shard.scm --name S2-BaseB \
		--prelude build/compiler_passes.scm $(PASS_COMMON) \
		--tests tests/compiler/test_scope_and_binding.scm \
		        tests/compiler/test_include_source_loc.scm \
		        tests/passes/test_annotator.scm \
		        tests/passes/test_rtyper.scm \
		        tests/passes/test_lir.scm \
		        tests/c99/test_sysv_abi_calls.scm \
		        tests/backend/test_elf_sections_and_reloc.scm \
		        tests/compiler/test_self_sast.scm \
		        tests/compiler/test_general_inliner_fixpoint.scm \
		        tests/compiler/test_0cfa_devirt_monomorph.scm \
		        tests/backend/test_backend_aarch64.scm

test_scheme_shard_3: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm
	@mkdir -p build
	@$(RUN_SCHEME) scripts/run_scheme_shard.scm --name S3-LIR-C99 \
		--prelude build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) \
		          $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm lib/core/random.scm src/peg/fuzzer.scm lib/core/shrink.scm \
		--tests tests/lir/test_lir_semantics.scm \
		        tests/lir/test_lir_dialect_separation.scm \
		        tests/compiler/test_hot_cold_block_splitting.scm \
		        tests/compiler/test_value_representation.scm \
		        tests/lir/test_inline_asm.scm \
		        tests/compiler/test_ir_serialization.scm \
		        tests/c99/test_c99_lexer.scm \
		        tests/c99/test_c99_preprocessor.scm \
		        tests/c99/test_c99_parser.scm \
		        tests/c99/test_c99_int_lowering.scm \
		        tests/lir/test_pass_vm_tv.scm \
		        tests/axiom/test_proof_dsl.scm \
		        tests/c99/test_c99_lir_vm_checked.scm \
		        tests/c99/test_c99_lua_idioms.scm \
		        tests/c99/test_c_ddc_determinism.scm \
		        tests/compiler/test_self_dast.scm

test_scheme_shard_4: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm
	@mkdir -p build build/test_elf_static_linker
	@$(RUN_SCHEME) scripts/run_scheme_shard.scm --name S4-C99-E2E \
		--prelude build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) \
		          $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm \
		--tests tests/c99/test_c99_gnu_ext.scm \
		        tests/c99/test_c99_struct_union_layout.scm \
		        tests/c99/test_c99_pointers_and_escape.scm \
		        tests/c99/test_c99_funcptr_and_switch_cfg.scm \
		        tests/c99/test_c99_stdarg.scm \
		        tests/c99/test_c99_setjmp_longjmp.scm \
		        tests/c99/test_c99_bounds_sanitizer.scm \
		        tests/c99/test_c99_floating_point.scm \
		        tests/c99/test_sse2_xmm_abi.scm \
		        tests/c99/test_c99_e2e_hello.scm \
		        tests/c99/test_c99_pch_and_opt.scm \
		        tests/backend/test_elf_static_linker.scm

test_scheme_shard_5: build/compiler_passes.scm $(PASS_COMMON) \
                     lib/proteus/synapse/passes/pass_helpers.scm \
                     lib/proteus/synapse/passes/pass_split_planes.scm \
                     lib/proteus/synapse/passes/pass_check_affine.scm \
                     lib/proteus/synapse/passes/pass_fbip.scm \
                     lib/proteus/synapse/passes/pass_inline_hotpath.scm \
                     lib/proteus/synapse/passes/pass_inject_safepoints.scm
	@mkdir -p build
	@$(RUN_SCHEME) scripts/run_scheme_shard.scm --name S5-Concurrency \
		--prelude build/compiler_passes.scm $(PASS_COMMON) \
		          lib/proteus/synapse/passes/pass_helpers.scm \
		          lib/proteus/synapse/passes/pass_split_planes.scm \
		          lib/proteus/synapse/passes/pass_check_affine.scm \
		          lib/proteus/synapse/passes/pass_fbip.scm \
		          lib/proteus/synapse/passes/pass_inline_hotpath.scm \
		          lib/proteus/synapse/passes/pass_inject_safepoints.scm \
		--tests $(ROOT_DIR)/tests/concurrency/test_pass_split_planes.scm \
		        $(ROOT_DIR)/tests/concurrency/test_pass_check_affine.scm \
		        $(ROOT_DIR)/tests/concurrency/test_pass_fbip.scm \
		        $(ROOT_DIR)/tests/concurrency/test_pass_inline_hotpath.scm \
		        $(ROOT_DIR)/tests/concurrency/test_pass_inject_safepoints.scm

test_scheme_shards: test_scheme_shard_1 test_scheme_shard_2 test_scheme_shard_3 test_scheme_shard_4 test_scheme_shard_5

test_sh_c99_gnu_ext: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_gnu_ext.sh

test_sh_c99_struct_union_layout: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_struct_union_layout.sh

test_sh_c99_pointers_and_escape: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_pointers_and_escape.sh

test_sh_c99_funcptr_and_switch_cfg: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_funcptr_and_switch_cfg.sh

test_sh_c99_stdarg: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_stdarg.sh

test_sh_c99_setjmp_longjmp: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_setjmp_longjmp.sh

test_sh_c99_bounds_sanitizer: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_bounds_sanitizer.sh

test_sh_c99_floating_point: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_floating_point.sh

test_sh_sse2_xmm_abi: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_sse2_xmm_abi.sh

test_sh_c99_e2e: $(if $(filter 1,$(HOST_NATIVE_X86_64)),bin/proteus-cc,) test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_e2e_hello.sh

test_sh_c99_pch_opt: $(if $(filter 1,$(HOST_NATIVE_X86_64)),bin/proteus-cc,) test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_pch_and_opt.sh

test_sh_elf_static_linker: test_scheme_shard_4
	@USE_GOSH="$(USE_GOSH)" bash tests/backend/test_elf_static_linker.sh

test_sh_sysv_abi_fuzz: test_scheme_shard_4 scripts/gen_sysv_abi_tests.scm tests/c99/test_sysv_abi_fuzz.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_sysv_abi_fuzz.sh

test_c99_e2e_shells: test_sh_c99_gnu_ext test_sh_c99_struct_union_layout test_sh_c99_pointers_and_escape test_sh_c99_funcptr_and_switch_cfg test_sh_c99_stdarg test_sh_c99_setjmp_longjmp test_sh_c99_bounds_sanitizer test_sh_c99_floating_point test_sh_sse2_xmm_abi test_sh_c99_e2e test_sh_c99_pch_opt test_sh_elf_static_linker test_sh_sysv_abi_fuzz

verify_pages: $(VERIFY_PAGES_SITE_DEP)
	@$(VERIFY_PAGES_SITE_CMD)

TEST_PREBUILD_TARGETS = verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers test_verify_module_headers test_r7rs_traceability verify_wasm_stubs_parity build/compiler_passes.scm build/proteus_stdlib.o build/proteus_stdlib_gc.o build/c_driver_runner.scm compiler core
TEST_PARALLEL_TARGETS = test_cli_diagnostics test_reader_eof test_peg test_fuzz_xmm_float test_c99_stdlib_headers test_scheme_shards test_c99_e2e_shells test_parallel_move_resolver test_profiler test_runtime test_arena test_atomic test_queue test_channel test_boundary test_epoch test_context_switch test_scheduler test_multithread_scheduler test_links_monitors test_task_mailbox test_let_it_crash test_supervisor test_futex test_registry test_crash_logger test_io_uring test_concurrency_osal test_preemption test_eval_adapter test_concurrency_harness test_fuzz_lir test_lir_interpreter test_axiom_trace_refinement test_exceptions test_values test_call_cc test_eqv test_syntax_rules test_ports test_record test_promise test_case_lambda test_stdlib test_base_procedures test_srfi1 test_srfi_133 test_srfi_151 test_srfi_143 test_srfi_144 test_srfi_159 test_srfi_160 test_yellow_docket_macros test_srfi_115 test_srfi_180 test_srfi_214 test_srfi_101 test_srfi_135 test_gc_ephemeron test_hashtable test_letrec_star test_file_port test_string_to_number test_max_min test_format test_sort test_printer test_char test_srfi_64 test_srfi_194 test_srfi_252 test_proteus_property test_mix_equation_property test_pbt_smoke test_bignum test_ieee754 test_process_context test_gc_growth test_gc_profile test_gc_hybrid test_gc_stress test_gc_stats test_jit test_c test_aot test_in_memory_pipeline $(SRFI_EXTENDED_TESTS)

test_pbt_smoke: test_numeric_tower_pbt test_reader_printer_pbt test_synapse_state_pbt test_nanopass_pbt
	@echo "[PASS] test_pbt_smoke completed (numeric tower, reader/printer, synapse, nanopass/LIR)."

fuzz_pbt_deep:
	@echo "=== [fuzz_pbt_deep (#1180)] Running Deep PBT Exploration (PROTEUS_PBT_DEEP=1) ==="
	@PROTEUS_PBT_DEEP=1 $(MAKE) --no-print-directory test_numeric_tower_pbt test_reader_printer_pbt test_synapse_state_pbt test_nanopass_pbt
	@echo "[PASS] fuzz_pbt_deep completed."

test:
	@echo "=== [proteus test Phase 1/2] Prebuilding shared artifacts & static gates (TEST_JOBS=$(TEST_JOBS), flag='$(TEST_JFLAG)') ==="
	@$(MAKE) --no-print-directory $(TEST_JFLAG) $(TEST_PREBUILD_TARGETS)
	@echo "=== [proteus test Phase 2/2] Running parallel test suites (TEST_JOBS=$(TEST_JOBS), flag='$(TEST_JFLAG)') ==="
	@$(MAKE) --no-print-directory $(TEST_JFLAG) SKIP_PER_TEST_LINT=1 $(TEST_PARALLEL_TARGETS)
