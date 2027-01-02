# Proteus C99 Frontend, musl, Lua, SysV ABI & Sanitizers Tests


generate_c99_parser: build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm scripts/generate_c99_parser.scm $(ROOT_DIR)/src/peg/grammars/c99.peg | $(LINT_SEXPR_DEP)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm scripts/generate_c99_parser.scm > build/gen_c99_parser_runner.scm
	@$(RUN_SCHEME) build/gen_c99_parser_runner.scm
	@$(LINT_SEXPR_CMD) src/frontends/c99/generated_c99_parser.scm

test_c99_generated_parser_freshness: build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm scripts/generate_c99_parser.scm $(ROOT_DIR)/src/peg/grammars/c99.peg src/frontends/c99/generated_c99_parser.scm
	@mkdir -p build
	cp src/frontends/c99/generated_c99_parser.scm build/generated_c99_parser.bak.scm
	cat build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm scripts/generate_c99_parser.scm > build/gen_c99_parser_runner.scm
	@$(RUN_SCHEME) build/gen_c99_parser_runner.scm
	diff -u build/generated_c99_parser.bak.scm src/frontends/c99/generated_c99_parser.scm && rm -f build/generated_c99_parser.bak.scm
	@echo "[PASS] src/frontends/c99/generated_c99_parser.scm is deterministically up-to-date."

test_c99_peg_grammar: build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/generated_c99_parser.scm test_c99_generated_parser_freshness
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/generated_c99_parser.scm tests/c99/test_c99_peg_grammar.scm > build/test_c99_peg_grammar_runner.scm
	@$(RUN_SCHEME) build/test_c99_peg_grammar_runner.scm

test_c99_lexer: build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/generated_c99_parser.scm src/frontends/c99/lexer.scm
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/generated_c99_parser.scm src/frontends/c99/lexer.scm tests/c99/test_c99_lexer.scm > build/test_c99_lexer_runner.scm
	@$(RUN_SCHEME) build/test_c99_lexer_runner.scm

test_c99_preprocessor: build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/generated_c99_parser.scm src/frontends/c99/lexer.scm src/frontends/c99/preprocessor.scm
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/generated_c99_parser.scm src/frontends/c99/lexer.scm src/frontends/c99/preprocessor.scm tests/c99/test_c99_preprocessor.scm > build/test_c99_preprocessor_runner.scm
	@$(RUN_SCHEME) build/test_c99_preprocessor_runner.scm

test_c99_parser: build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/generated_c99_parser.scm src/frontends/c99/lexer.scm src/frontends/c99/preprocessor.scm
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/generated_c99_parser.scm src/frontends/c99/lexer.scm src/frontends/c99/preprocessor.scm tests/c99/test_c99_parser.scm > build/test_c99_parser_runner.scm
	@$(RUN_SCHEME) build/test_c99_parser_runner.scm

test_c99_parse_sema_standalone: build/compiler_passes.scm $(PASS_COMMON) $(C99_PARSE_SEMA_SOURCES) bin/proteus-cc build/proteus-compiler.wasm build/proteus-cc.wasm tests/c99/test_c99_parse_sema_standalone.scm tests/c99/test_c99_parse_sema_standalone.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,$(C99_PARSE_SEMA_SOURCES) tests/c99/test_c99_parse_sema_standalone.scm)
	cat build/compiler_passes.scm $(PASS_COMMON) $(C99_PARSE_SEMA_SOURCES) tests/c99/test_c99_parse_sema_standalone.scm > build/test_c99_parse_sema_standalone_runner.scm
	@$(RUN_SCHEME) build/test_c99_parse_sema_standalone_runner.scm
	@bash tests/c99/test_c99_parse_sema_standalone.sh

test_c99_int_lowering: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES)
	@mkdir -p build
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) tests/c99/test_c99_int_lowering.scm > build/test_c99_int_lowering_runner.scm
	@$(RUN_SCHEME) build/test_c99_int_lowering_runner.scm

test_c99_struct_union_layout: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_struct_union_layout.scm tests/c99/test_c99_struct_union_layout.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/type_layout.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm tests/c99/test_c99_struct_union_layout.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_struct_union_layout.scm > build/test_c99_struct_union_layout_runner.scm
	@$(RUN_SCHEME) build/test_c99_struct_union_layout_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_struct_union_layout.sh

test_c99_pointers_and_escape: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_pointers_and_escape.scm tests/c99/test_c99_pointers_and_escape.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm tests/c99/test_c99_pointers_and_escape.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_pointers_and_escape.scm > build/test_c99_pointers_and_escape_runner.scm
	@$(RUN_SCHEME) build/test_c99_pointers_and_escape_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_pointers_and_escape.sh

test_c99_funcptr_and_switch_cfg: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_funcptr_and_switch_cfg.scm tests/c99/test_c99_funcptr_and_switch_cfg.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm src/lir/lir_lang.scm src/lir/lir_verifier.scm src/lir/lir_parallel_move.scm src/lir/132a_braun_ssa_core.scm src/lir/132b_c99_mem2reg.scm src/lir/132c_mir_ssa_opts.scm src/lir/132_lir_braun_ssa.scm src/lir/133a_lir_window_dse.scm src/lir/133b_lir_liveness_forward.scm src/lir/133c_lir_regalloc.scm src/lir/133d_lir_c99_opt.scm src/lir/133_lir_peephole.scm src/backends/x86_64/140a_x86_isel.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/140d_x86_emit.scm src/backends/x86_64/140e_x86_runtime_stubs.scm src/backends/x86_64/140_backend_x86_64.scm src/backends/x86_64/144a_x86_assembler.scm $(BACKEND_AARCH64_PASSES) $(BACKEND_C_PASSES) src/vm/lir_interpreter.scm tests/c99/test_c99_funcptr_and_switch_cfg.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_funcptr_and_switch_cfg.scm > build/test_c99_funcptr_and_switch_cfg_runner.scm
	@$(RUN_SCHEME) build/test_c99_funcptr_and_switch_cfg_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_funcptr_and_switch_cfg.sh

test_c99_stdarg: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_stdarg.scm tests/c99/test_c99_stdarg.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/c_lang.scm src/frontends/c99/preprocessor.scm src/frontends/c99/parser.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm src/core/calling_convention.scm $(BACKEND_C_PASSES) src/vm/lir_interpreter.scm src/driver/c_driver.scm tests/c99/test_c99_stdarg.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_stdarg.scm > build/test_c99_stdarg_runner.scm
	@$(RUN_SCHEME) build/test_c99_stdarg_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_stdarg.sh

test_c99_setjmp_longjmp: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_setjmp_longjmp.scm tests/c99/test_c99_setjmp_longjmp.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,lib/core/c_runtime_builtins.scm src/frontends/c99/preprocessor.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm src/lir/lir_parallel_move.scm src/lir/132a_braun_ssa_core.scm src/lir/132b_c99_mem2reg.scm src/lir/132c_mir_ssa_opts.scm src/lir/132_lir_braun_ssa.scm src/backends/x86_64/140a_x86_isel.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/140d_x86_emit.scm src/backends/x86_64/140e_x86_runtime_stubs.scm src/backends/x86_64/140_backend_x86_64.scm $(BACKEND_C_PASSES) src/vm/lir_interpreter.scm src/driver/c_driver.scm tests/c99/test_c99_setjmp_longjmp.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_setjmp_longjmp.scm > build/test_c99_setjmp_longjmp_runner.scm
	@$(RUN_SCHEME) build/test_c99_setjmp_longjmp_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_setjmp_longjmp.sh

test_c99_bounds_sanitizer: bin/proteus-cc build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_bounds_sanitizer.scm tests/c99/test_c99_bounds_sanitizer.sh scripts/third_party_cache.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,lib/core/c_runtime_builtins.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm src/backends/x86_64/140a_x86_isel.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/140d_x86_emit.scm src/backends/x86_64/140e_x86_runtime_stubs.scm src/backends/x86_64/140_backend_x86_64.scm $(BACKEND_C_PASSES) src/vm/lir_interpreter.scm src/driver/c_driver.scm tests/c99/test_c99_bounds_sanitizer.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_bounds_sanitizer.scm > build/test_c99_bounds_sanitizer_runner.scm
	@$(RUN_SCHEME) build/test_c99_bounds_sanitizer_runner.scm
	@env -u PROTEUS_GC_PROFILE USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_bounds_sanitizer.sh

test_c99_lir_vm_checked: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_lir_vm_checked.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/vm/lir_interpreter.scm src/driver/c_driver.scm src/core/c_driver_module_header.scm tests/c99/test_c99_lir_vm_checked.scm)
	@printf ';; Host Gauche compatibility shim for process-exec (Issue #943)\n(cond-expand\n  (gauche\n   (define (process-exec argv)\n     (let ((p (run-process argv :wait #t)))\n       (sys-wait-exit-status (process-exit-status p)))))\n  (else))\n' > build/test_c99_lir_vm_checked_runner.scm
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_lir_vm_checked.scm >> build/test_c99_lir_vm_checked_runner.scm
	@$(RUN_SCHEME) build/test_c99_lir_vm_checked_runner.scm

test_c99_floating_point: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_floating_point.scm tests/c99/test_c99_floating_point.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/float_ieee754.scm src/frontends/c99/lexer.scm src/frontends/c99/type_layout.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm src/lir/lir_lang.scm src/lir/lir_verifier.scm src/lir/lir_parallel_move.scm src/lir/lir_inline_asm.scm src/core/nanopass_meta.scm src/backends/x86_64/140a_x86_isel.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/140d_x86_emit.scm src/backends/x86_64/140e_x86_runtime_stubs.scm src/backends/x86_64/140_backend_x86_64.scm src/backends/x86_64/144a_x86_assembler.scm $(BACKEND_AARCH64_PASSES) $(BACKEND_C_PASSES) src/vm/lir_interpreter.scm tests/c99/test_c99_floating_point.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_floating_point.scm > build/test_c99_floating_point_runner.scm
	@$(RUN_SCHEME) build/test_c99_floating_point_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_floating_point.sh

test_sse2_xmm_abi: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_sse2_xmm_abi.scm tests/c99/test_sse2_xmm_abi.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/preprocessor.scm src/frontends/c99/type_layout.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm src/backends/x86_64/140a_x86_isel.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/140d_x86_emit.scm src/backends/x86_64/140e_x86_runtime_stubs.scm src/backends/x86_64/140_backend_x86_64.scm src/backends/x86_64/144a_x86_assembler.scm $(BACKEND_C_PASSES) src/vm/lir_interpreter.scm src/driver/c_driver.scm tests/c99/test_sse2_xmm_abi.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_sse2_xmm_abi.scm > build/test_sse2_xmm_abi_runner.scm
	@$(RUN_SCHEME) build/test_sse2_xmm_abi_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_sse2_xmm_abi.sh

test_fuzz_xmm_float: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/fuzz_xmm_float_gen.scm tests/c99/test_fuzz_xmm_float.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/backends/x86_64/140a_x86_isel.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/140d_x86_emit.scm src/backends/x86_64/140e_x86_runtime_stubs.scm src/backends/x86_64/140_backend_x86_64.scm src/backends/x86_64/144a_x86_assembler.scm $(BACKEND_C_PASSES) src/vm/lir_interpreter.scm tests/c99/fuzz_xmm_float_gen.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/fuzz_xmm_float_gen.scm > build/fuzz_xmm_float_runner.scm
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_fuzz_xmm_float.sh

build/c_driver_runner.scm: build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/driver/c_driver.scm
	@printf ';; Host Gauche compatibility shim for process-exec & CLOCK_MONOTONIC (Issue #932/#945)\n(cond-expand\n  (gauche\n   (use scheme.time)\n   (define %%host-current-jiffy current-jiffy)\n   (define %%host-jiffies-per-second jiffies-per-second)\n   (define (process-exec argv)\n     (let ((p (run-process argv :wait #t)))\n       (sys-wait-exit-status (process-exit-status p)))))\n  (else))\n' > $@
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm >> $@
	@printf '\n(cond-expand\n  (gauche\n   (define (sys-clock-gettime-monotonic)\n     (let* ((j (%%host-current-jiffy))\n            (jps (%%host-jiffies-per-second))\n            (sec (quotient j jps))\n            (rem (modulo j jps))\n            (ns (quotient (* rem 1000000000) jps)))\n       (cons sec ns))))\n  (else))\n' >> $@
	@printf '\n(exit (c-driver-cli-main (cdr (command-line))))\n' >> $@

PROTEUS_CC_NATIVE_DEP = $(if $(filter 1,$(HOST_NATIVE_X86_64)),bin/proteus-cc,)

test_c99_e2e_unit: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_e2e_hello.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/driver/c_driver.scm tests/c99/test_c99_e2e_hello.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_e2e_hello.scm > build/test_c99_e2e_runner.scm
	@$(RUN_SCHEME) build/test_c99_e2e_runner.scm

test_c99_e2e_sh: $(PROTEUS_CC_NATIVE_DEP) build/c_driver_runner.scm tests/c99/test_c99_e2e_hello.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_e2e_hello.sh

test_c99_e2e: test_c99_e2e_unit test_c99_e2e_sh

test_c99_pco_e2e: bin/proteus-cc tests/c99/test_c99_pco_e2e.sh
	@mkdir -p build
	@chmod +x tests/c99/test_c99_pco_e2e.sh
	@bash tests/c99/test_c99_pco_e2e.sh

test_c99_dwarf_debug: bin/proteus-cc tests/c99/test_c99_dwarf_debug.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_c99_dwarf_debug.sh

test_c99_gcc_abi_audit: bin/proteus-cc tests/c99/test_c99_gcc_abi_audit.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_c99_gcc_abi_audit.sh

test_c99_gnu_ext: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_gnu_ext.scm tests/c99/test_c99_gnu_ext.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/preprocessor.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_inline_asm.scm src/frontends/c99/lower_to_lir.scm tests/c99/test_c99_gnu_ext.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_gnu_ext.scm > build/test_c99_gnu_ext_runner.scm
	@$(RUN_SCHEME) build/test_c99_gnu_ext_runner.scm
	@chmod +x tests/c99/test_c99_gnu_ext.sh
	@bash tests/c99/test_c99_gnu_ext.sh

test_c99_stdlib_headers: build/c_driver_runner.scm tests/c99/test_c99_stdlib_headers.sh
	@mkdir -p build
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_stdlib_headers.sh

test_c99_gauche_g1_compat: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm bin/proteus-cc tests/c99/test_c99_gauche_g1_compat.scm tests/c99/test_c99_gauche_g1_compat.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/float_ieee754.scm src/frontends/c99/parser.scm src/frontends/c99/lexer.scm src/frontends/c99/sema.scm src/driver/c_driver.scm tests/c99/test_c99_gauche_g1_compat.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_gauche_g1_compat.scm > build/test_c99_gauche_g1_compat_runner.scm
	@$(RUN_SCHEME) build/test_c99_gauche_g1_compat_runner.scm
	@chmod +x tests/c99/test_c99_gauche_g1_compat.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_gauche_g1_compat.sh

test_c99_gauche_g2_features: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm bin/proteus-cc tests/c99/test_c99_gauche_g2_features.scm tests/c99/test_c99_gauche_g2_features.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/preprocessor.scm src/frontends/c99/parser.scm src/frontends/c99/type_layout.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/lower_to_lir.scm src/lir/lir_lang.scm tests/c99/test_c99_gauche_g2_features.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_gauche_g2_features.scm > build/test_c99_gauche_g2_features_runner.scm
	@$(RUN_SCHEME) build/test_c99_gauche_g2_features_runner.scm
	@chmod +x tests/c99/test_c99_gauche_g2_features.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_gauche_g2_features.sh

test_c99_gauche_g3_regressions: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm bin/proteus-cc tests/c99/test_c99_gauche_g3_regressions.scm tests/c99/test_c99_gauche_g3_regressions.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/lower_to_lir.scm src/vm/lir_interpreter.scm src/lir/132b_c99_mem2reg.scm src/lir/133a_lir_window_dse.scm src/lir/133d_lir_c99_opt.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/143_backend_x86_peephole.scm tests/c99/test_c99_gauche_g3_regressions.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_gauche_g3_regressions.scm > build/test_c99_gauche_g3_regressions_runner.scm
	@$(RUN_SCHEME) build/test_c99_gauche_g3_regressions_runner.scm
	@chmod +x tests/c99/test_c99_gauche_g3_regressions.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_gauche_g3_regressions.sh

test_gauche_core_check: bin/proteus-cc tests/c99/test_gauche_core_check.sh
	@mkdir -p build
	@chmod +x tests/c99/test_gauche_core_check.sh
	@bash tests/c99/test_gauche_core_check.sh

test_gauche_cross_bootstrap_ddc: build/c_driver_runner.scm tests/c99/test_gauche_cross_bootstrap_ddc.sh
	@mkdir -p build
	@chmod +x tests/c99/test_gauche_cross_bootstrap_ddc.sh
	@bash tests/c99/test_gauche_cross_bootstrap_ddc.sh

test_c99_boehm_gc_compat: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm bin/proteus-cc tests/c99/test_c99_boehm_gc_compat.scm tests/c99/test_c99_boehm_gc_compat.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/frontends/c99/parser.scm src/frontends/c99/lexer.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/c99_lower_mir.scm src/backends/x86_64/140c_x86_layout.scm tests/c99/test_c99_boehm_gc_compat.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_boehm_gc_compat.scm > build/test_c99_boehm_gc_compat_runner.scm
	@$(RUN_SCHEME) build/test_c99_boehm_gc_compat_runner.scm
	@chmod +x tests/c99/test_c99_boehm_gc_compat.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_boehm_gc_compat.sh

test_gauche_boehm_gc: bin/proteus-cc tests/c99/test_gauche_boehm_gc.sh
	@mkdir -p build
	@chmod +x tests/c99/test_gauche_boehm_gc.sh
	@bash tests/c99/test_gauche_boehm_gc.sh

test_c99_fpic_shared: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm bin/proteus-cc tests/c99/test_c99_fpic_shared.scm tests/c99/test_c99_fpic_shared.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/backends/x86_64/140a_x86_isel.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/144a_x86_assembler.scm src/driver/c_driver.scm src/core/c_driver_module_header.scm tests/c99/test_c99_fpic_shared.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_fpic_shared.scm > build/test_c99_fpic_shared_runner.scm
	@$(RUN_SCHEME) build/test_c99_fpic_shared_runner.scm
	@chmod +x tests/c99/test_c99_fpic_shared.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_fpic_shared.sh

test_gauche_fpic_ext: bin/proteus-cc tests/c99/test_gauche_fpic_ext.sh
	@mkdir -p build
	@chmod +x tests/c99/test_gauche_fpic_ext.sh
	@bash tests/c99/test_gauche_fpic_ext.sh

probe_cpython_p0: bin/proteus-cc tests/c99/test_cpython_p0_probe.sh
	@mkdir -p build
	@chmod +x tests/c99/test_cpython_p0_probe.sh
	@bash tests/c99/test_cpython_p0_probe.sh

test_c99_lua_idioms: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_lua_idioms.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/driver/c_driver.scm tests/c99/test_c99_lua_idioms.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_lua_idioms.scm > build/test_c99_lua_idioms_runner.scm
	@$(RUN_SCHEME) build/test_c99_lua_idioms_runner.scm

test_c99_pch_opt_unit: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_pch_and_opt.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/core/sbi.scm src/core/pass_manager.scm src/lir/128_lir_branch_fusion.scm src/lir/lir_parallel_move.scm src/lir/132a_braun_ssa_core.scm src/lir/132b_c99_mem2reg.scm src/lir/132c_mir_ssa_opts.scm src/lir/132_lir_braun_ssa.scm src/lir/133a_lir_window_dse.scm src/lir/133b_lir_liveness_forward.scm src/lir/133c_lir_regalloc.scm src/lir/133d_lir_c99_opt.scm src/lir/133_lir_peephole.scm src/frontends/c99/type_layout.scm src/frontends/c99/preprocessor.scm src/frontends/c99/parser.scm src/frontends/c99/sema.scm src/driver/c_driver.scm tests/c99/test_c99_pch_and_opt.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_pch_and_opt.scm > build/test_c99_pch_opt_runner.scm
	@$(RUN_SCHEME) build/test_c99_pch_opt_runner.scm

test_c99_pch_opt_sh: $(PROTEUS_CC_NATIVE_DEP) build/c_driver_runner.scm tests/c99/test_c99_pch_and_opt.sh
	@chmod +x tests/c99/test_c99_pch_and_opt.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_pch_and_opt.sh

test_c99_pch_opt: test_c99_pch_opt_unit test_c99_pch_opt_sh

test_c_ddc_unit: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c_ddc_determinism.scm
	@mkdir -p build/test_c_ddc/dir_a/out1 build/test_c_ddc/dir_a/out2 build/test_c_ddc/dir_b
	$(call LINT_SEXPR_CHECK,src/backends/x86_64/144a_x86_assembler.scm src/backends/common/elf64_builder.scm src/frontends/c99/preprocessor.scm src/driver/c_driver.scm tests/c99/test_c_ddc_determinism.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c_ddc_determinism.scm > build/test_c_ddc_determinism_runner.scm
	@$(RUN_SCHEME) build/test_c_ddc_determinism_runner.scm

test_c_ddc: test_c_ddc_unit build/c_driver_runner.scm tests/c99/test_c_ddc_determinism.sh
	@mkdir -p build
	@chmod +x tests/c99/test_c_ddc_determinism.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c_ddc_determinism.sh

compile_musl: build/c_driver_runner.scm tests/c99/test_compile_musl.sh
	@mkdir -p build
	@chmod +x tests/c99/test_compile_musl.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_compile_musl.sh

compile_lua: build/c_driver_runner.scm tests/c99/test_compile_musl.sh tests/c99/test_compile_lua.sh
	@mkdir -p build
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_compile_lua.sh

test_lua_e2e: build/c_driver_runner.scm tests/c99/test_compile_lua.sh tests/c99/test_lua_selfhost_e2e.sh
	@mkdir -p build
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_lua_selfhost_e2e.sh

prefetch_third_party: scripts/third_party_cache.sh
	@bash scripts/third_party_cache.sh prefetch

test_emi_csmith_diff: bin/proteus-cc build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_emi_and_csmith_diff.scm tests/c99/test_csmith_emi_diff.sh scripts/gen_ubfree_c99.scm
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/vm/lir_interpreter.scm tests/c99/test_emi_and_csmith_diff.scm scripts/gen_ubfree_c99.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_emi_and_csmith_diff.scm > build/test_emi_and_csmith_diff_runner.scm
	@$(RUN_SCHEME) build/test_emi_and_csmith_diff_runner.scm
	@env -u PROTEUS_GC_PROFILE USE_GOSH="$(USE_GOSH)" bash tests/c99/test_csmith_emi_diff.sh

test_proteus_cc_native: bin/proteus-cc build/c_driver_runner.scm tests/c99/test_proteus_cc_native.sh
	@mkdir -p build
	@chmod +x tests/c99/test_proteus_cc_native.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_proteus_cc_native.sh

test_sysv_abi_fuzz: build/c_driver_runner.scm scripts/gen_sysv_abi_tests.scm tests/c99/test_sysv_abi_fuzz.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_sysv_abi_fuzz.sh

test_c99_c11_core: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm build/c_driver_runner.scm tests/c99/test_c99_c11_core.scm tests/c99/test_c99_c11_core.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,src/driver/c_driver.scm src/frontends/c99/preprocessor.scm src/frontends/c99/lexer.scm src/frontends/c99/c_lang.scm src/frontends/c99/parser.scm src/frontends/c99/type_layout.scm src/frontends/c99/sema.scm src/frontends/c99/c99_lower_mir.scm src/frontends/c99/c99_lower_abi.scm src/frontends/c99/lower_to_lir.scm src/backends/common/data_and_stubs.scm src/backends/common/elf64_builder.scm src/backends/x86_64/140c_x86_layout.scm src/backends/x86_64/144a_x86_assembler.scm tests/c99/test_c99_c11_core.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_c11_core.scm > build/test_c99_c11_core_runner.scm
	@$(RUN_SCHEME) build/test_c99_c11_core_runner.scm
	@chmod +x tests/c99/test_c99_c11_core.sh
	@USE_GOSH="$(USE_GOSH)" bash tests/c99/test_c99_c11_core.sh

test_c99_c11_p2: bin/proteus-cc build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_c11_p2.scm tests/c99/test_c99_c11_p2.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,tests/c99/test_c99_c11_p2.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_c11_p2.scm > build/test_c99_c11_p2_runner.scm
	@$(RUN_SCHEME) build/test_c99_c11_p2_runner.scm
	@chmod +x tests/c99/test_c99_c11_p2.sh
	@bash tests/c99/test_c99_c11_p2.sh

test_c99_tls_le: bin/proteus-cc build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_tls_le.scm tests/c99/test_c99_tls_le.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,tests/c99/test_c99_tls_le.scm)
	cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_tls_le.scm > build/test_c99_tls_le_runner.scm
	@$(RUN_SCHEME) build/test_c99_tls_le_runner.scm
	@chmod +x tests/c99/test_c99_tls_le.sh
	@bash tests/c99/test_c99_tls_le.sh

test_c99_tls_pic: bin/proteus-cc tests/c99/test_c99_tls_pic.sh
	@mkdir -p build
	@chmod +x tests/c99/test_c99_tls_pic.sh
	@bash tests/c99/test_c99_tls_pic.sh

test_c99_computed_goto: bin/proteus-cc tests/c99/test_c99_computed_goto.sh
	@mkdir -p build
	@chmod +x tests/c99/test_c99_computed_goto.sh
	@bash tests/c99/test_c99_computed_goto.sh

test_cpython_p3: bin/proteus-cc tests/c99/test_cpython_p3_build.sh
	@mkdir -p build
	@chmod +x tests/c99/test_cpython_p3_build.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_cpython_p3_build.sh

test_cpython_p4: bin/proteus-cc tests/c99/test_cpython_p4_ext_and_bench.sh
	@mkdir -p build
	@chmod +x tests/c99/test_cpython_p4_ext_and_bench.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_cpython_p4_ext_and_bench.sh

test_cpython_official_smoke: bin/proteus-cc tests/c99/test_cpython_official_core.sh
	@mkdir -p build
	@chmod +x tests/c99/test_cpython_official_core.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_cpython_official_core.sh --mode=smoke

test_cpython_official_core: bin/proteus-cc tests/c99/test_cpython_official_core.sh
	@mkdir -p build
	@chmod +x tests/c99/test_cpython_official_core.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_cpython_official_core.sh --mode=core

test_cpython_official_full: bin/proteus-cc tests/c99/test_cpython_official_full.sh
	@mkdir -p build
	@chmod +x tests/c99/test_cpython_official_full.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_cpython_official_full.sh --resume

test_bisect_cpython_self: scripts/bisect_cpython_objects.sh
	@mkdir -p build
	@chmod +x scripts/bisect_cpython_objects.sh
	@bash scripts/bisect_cpython_objects.sh --self-test

test_c99_large_tu_budget: bin/proteus-cc tests/c99/test_c99_large_tu_budget.sh
	@mkdir -p build
	@chmod +x tests/c99/test_c99_large_tu_budget.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_c99_large_tu_budget.sh

test_cpython_tu_budget: bin/proteus-cc tests/c99/test_c99_large_tu_budget.sh
	@mkdir -p build
	@chmod +x tests/c99/test_c99_large_tu_budget.sh
	@env -u PROTEUS_GC_PROFILE bash tests/c99/test_c99_large_tu_budget.sh --cpython-only

test_c99_stage_poly_ctfe_and_cogen: build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm bin/proteus-cc bin/proteus-boot tests/c99/test_c99_stage_poly_ctfe_and_cogen.scm tests/c99/test_c99_stage_poly_ctfe_and_cogen.sh
	@mkdir -p build
	$(call LINT_SEXPR_CHECK,$(C99_FRONTEND_SOURCES) tests/c99/test_c99_stage_poly_ctfe_and_cogen.scm)
	@cat build/compiler_passes.scm src/vm/lir_interpreter.scm $(PASS_COMMON) $(C99_FRONTEND_SOURCES) src/driver/c_driver.scm tests/c99/test_c99_stage_poly_ctfe_and_cogen.scm > build/test_c99_stage_poly_ctfe_and_cogen_runner.scm
	@chmod +x tests/c99/test_c99_stage_poly_ctfe_and_cogen.sh
	@RUN_SCHEME="$(RUN_SCHEME)" bash tests/c99/test_c99_stage_poly_ctfe_and_cogen.sh
