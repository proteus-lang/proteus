# Proteus Build Targets (compiler, stdlib, binaries)


compiler: build/compiler.scm

build/compiler.scm: $(PASSES) | $(LINT_SEXPR_DEP)
	@if [ "$(BOOTSTRAP_PURE)" != "1" ]; then $(LINT_SEXPR_CMD) $(PASSES); fi
	cat $(PASSES) > $@

build/compiler_passes.scm: $(PASSES_LIB) | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) $(PASSES_LIB)
	cat $^ > $@

docs_nanopass: build/compiler_passes.scm src/frontends/c99/c_lang.scm
	@mkdir -p build docs
	cat build/compiler_passes.scm src/frontends/c99/c_lang.scm scripts/generate_nanopass_docs.scm > build/generate_docs_runner.scm
	@$(RUN_SCHEME) build/generate_docs_runner.scm > docs/spec_nanopass.md
	@echo "Generated docs/spec_nanopass.md"

generate_spec_lir: src/lir/lir_semantics.scm scripts/generate_spec_lir.scm docs/spec_lir.md | $(LINT_SEXPR_DEP)
	@mkdir -p build docs
	@$(LINT_SEXPR_CMD) src/lir/lir_semantics.scm scripts/generate_spec_lir.scm
	cat src/lir/lir_semantics.scm scripts/generate_spec_lir.scm > build/generate_spec_lir_runner.scm
	@$(RUN_SCHEME) build/generate_spec_lir_runner.scm > docs/spec_lir.md.tmp
	mv docs/spec_lir.md.tmp docs/spec_lir.md
	@echo "Generated docs/spec_lir.md"

define ASSEMBLE_S_TO_O
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; } && [ -x "$(PROTEUS_BOOT)" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --as --64 $(1) -o $(2); \
	else \
		$(AS) $(ASFLAGS) $(1) -o $(2); \
	fi
endef

build/context.o: src/runtime/concurrency/context.s
	@mkdir -p build
	$(call ASSEMBLE_S_TO_O,src/runtime/concurrency/context.s,build/context.o)

build/context_aarch64.o: src/runtime/concurrency/context_aarch64.s
	@mkdir -p build
	$(CROSS_AS_AARCH64) -march=armv8.1-a src/runtime/concurrency/context_aarch64.s -o build/context_aarch64.o

build/thread.o: src/runtime/concurrency/thread.s
	@mkdir -p build
	$(call ASSEMBLE_S_TO_O,src/runtime/concurrency/thread.s,build/thread.o)

build/futex.o: src/runtime/concurrency/futex.s
	@mkdir -p build
	$(call ASSEMBLE_S_TO_O,src/runtime/concurrency/futex.s,build/futex.o)

build/io_uring.o: src/runtime/concurrency/io_uring.s
	@mkdir -p build
	$(call ASSEMBLE_S_TO_O,src/runtime/concurrency/io_uring.s,build/io_uring.o)

# --- SCM to x86_64 Assembly Compilation Macro ---
# Prioritizes:
# 1. Verified seed binary bin/proteus-boot (fastest & most stable host)
# 2. Fully self-hosted modular binary build/proteus-modular
# 3. Intermediate split binary build/proteus-fast
# 4. Bootstrap stages (stage2 -> stage1)
# 5. External host Scheme (gosh -> python/ilisp)
define COMPILE_SCM_TO_S
	@if [ -n "$(STAGE1_COMPILE_CMD)" ]; then \
		$(STAGE1_COMPILE_CMD) < $(1) > $(2); \
	elif [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) < $(1) > $(2); \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular < $(1) > $(2); \
	elif [ -x "build/proteus-fast" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-fast < $(1) > $(2); \
	elif [ -x "build/scheme-stage2" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/scheme-stage2 < $(1) > $(2); \
	elif [ -x "build/scheme-stage1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/scheme-stage1 < $(1) > $(2); \
	else \
		$(RUN_SCHEME) build/compiler.scm < $(1) > $(2); \
	fi
endef

build/stdlib_input.scm: src/driver/entries/stdlib_entry.scm $(PROTEUS_STD_LIBS)
	@mkdir -p build
	@echo "(!gc none) (!module #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat src/driver/entries/stdlib_entry.scm >> $@

# --- Modular 2-Split Static Linking Targets (Issue #607) ---
build/proteus_stdlib.s: build/stdlib_input.scm
	@mkdir -p build
	@echo "=== Compiling Standard Library Module (src/driver/entries/stdlib_entry.scm) ==="
	$(call COMPILE_SCM_TO_S,build/stdlib_input.scm,$@)

build/proteus_stdlib.o: build/proteus_stdlib.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/stdlib_gc_input.scm: src/driver/entries/stdlib_gc_entry.scm $(PROTEUS_STD_LIBS)
	@mkdir -p build
	@echo "(!module #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat src/driver/entries/stdlib_gc_entry.scm >> $@

build/proteus_stdlib_gc.s: build/stdlib_gc_input.scm
	@mkdir -p build
	@echo "=== Compiling GC-Enabled Standard Library Module (src/driver/entries/stdlib_gc_entry.scm) ==="
	$(call COMPILE_SCM_TO_S,build/stdlib_gc_input.scm,$@)

build/proteus_stdlib_gc.o: build/proteus_stdlib_gc.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

# --- Minimal Kernel Standard Library Targets for Compilers & Bootstrap (Issue #1182) ---
build/stdlib_kernel_input.scm: src/driver/entries/stdlib_kernel_entry.scm $(PROTEUS_KERNEL_LIBS)
	@mkdir -p build
	@echo "(!gc none) (!module #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat src/driver/entries/stdlib_kernel_entry.scm >> $@

build/proteus_kernel_stdlib.s: build/stdlib_kernel_input.scm
	@mkdir -p build
	@echo "=== Compiling Minimal Kernel Standard Library Module (src/driver/entries/stdlib_kernel_entry.scm) ==="
	$(call COMPILE_SCM_TO_S,build/stdlib_kernel_input.scm,$@)

build/proteus_kernel_stdlib.o: build/proteus_kernel_stdlib.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/stdlib_kernel_gc_input.scm: src/driver/entries/stdlib_kernel_gc_entry.scm $(PROTEUS_KERNEL_LIBS)
	@mkdir -p build
	@echo "(!module #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat src/driver/entries/stdlib_kernel_gc_entry.scm >> $@

build/proteus_kernel_stdlib_gc.s: build/stdlib_kernel_gc_input.scm
	@mkdir -p build
	@echo "=== Compiling GC-Enabled Minimal Kernel Standard Library Module (src/driver/entries/stdlib_kernel_gc_entry.scm) ==="
	$(call COMPILE_SCM_TO_S,build/stdlib_kernel_gc_input.scm,$@)

build/proteus_kernel_stdlib_gc.o: build/proteus_kernel_stdlib_gc.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/proteus_stdlib_aarch64.s: src/driver/entries/stdlib_entry.scm $(PROTEUS_STD_LIBS) | build/compiler.scm
	@mkdir -p build
	@echo "=== Compiling AArch64 Standard Library Module (src/driver/entries/stdlib_entry.scm) ==="
	@echo "(!gc none) (!module #t) (!disable-pass pass-synapse-inject-safepoints)" > build/stdlib_aarch64_input.scm
	@cat src/driver/entries/stdlib_entry.scm >> build/stdlib_aarch64_input.scm
	cd $(ROOT_DIR) && $(RUN_SCHEME) build/compiler.scm --target=aarch64 < build/stdlib_aarch64_input.scm > build/proteus_stdlib_aarch64.s

build/proteus_stdlib_aarch64.o: build/proteus_stdlib_aarch64.s
	$(CROSS_AS_AARCH64) -march=armv8.1-a $< -o $@

build/proteus_compiler.s: build/compiler.scm src/driver/entries/compiler_entry.scm $(COMPILER_BASE) $(FRONTEND_PASSES) $(LIR_PASSES) $(BACKEND_PASSES) src/driver/driver.scm
	@mkdir -p build
	@echo "=== Compiling Compiler Module (src/driver/entries/compiler_entry.scm) ==="
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/compiler_input.scm
	@cat src/driver/entries/compiler_entry.scm >> build/compiler_input.scm
	$(call COMPILE_SCM_TO_S,build/compiler_input.scm,$@)

build/proteus_compiler.o: build/proteus_compiler.s
	$(AS) $(ASFLAGS) $< -o $@

build/proteus-fast: build/proteus_kernel_stdlib.o build/proteus_compiler.o
	@mkdir -p build
	@echo "=== Statically Linking Split Objects (proteus_kernel_stdlib.o + proteus_compiler.o) ==="
	$(LD) $(LDFLAGS) $^ -o $@

test_split_link: build/proteus-fast build/proteus_stdlib.o build/proteus_kernel_stdlib_gc.o build/proteus_stdlib_gc.o build/meta/compiler_env.sbi
	@echo "=== Verifying 2-Split Statically Linked Compiler Binary (build/proteus-fast) ==="
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_split_input.scm
	@cat lib/core/stdlib_macros.scm >> build/test_split_input.scm
	@echo '(display "Hello from split-linked Proteus!\n") (display (+ 123 456)) (newline)' >> build/test_split_input.scm
	./build/proteus-fast build/test_split_input.scm > build/test_split.s
	$(AS) $(ASFLAGS) build/test_split.s -o build/test_split.o
	$(LD) $(LDFLAGS) build/test_split.o build/proteus_stdlib.o -o build/test_split
	@echo "Executing compiled test binary:"
	@res=$$(./build/test_split | tr -d '\r\n'); \
	echo "Output: $$res"; \
	test "$$res" = "Hello from split-linked Proteus!579"
	@echo "SUCCESS: 2-split static linking verification PASSED!"
	@echo "=== Verifying Minimal-Kernel + Per-Library .o/.sbi Split Linking (#1150 / #1182) ==="
	@echo '(%declare-extern-identifiers split-a-add split-a-scale)' > build/test_split_lib_a.sbi
	@echo '(%declare-extern-identifiers split-b-compute)' > build/test_split_lib_b.sbi
	@echo '(!gc hybrid) (!module-name test_split_lib_a) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > build/test_split_lib_a_in.scm
	@echo '(define (split-a-add x y) (+ x y)) (define (split-a-scale x k) (* x k))' >> build/test_split_lib_a_in.scm
	@echo '(!gc hybrid) (!module-name test_split_lib_b) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi") (!import-sbi "build/test_split_lib_a.sbi")' > build/test_split_lib_b_in.scm
	@echo '(define (split-b-compute x y) (split-a-scale (split-a-add x y) 3))' >> build/test_split_lib_b_in.scm
	@echo '(!gc hybrid) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi") (!import-sbi "build/test_split_lib_a.sbi") (!import-sbi "build/test_split_lib_b.sbi")' > build/test_split_app_in.scm
	@echo '(display "SPLIT-OK:") (display (split-b-compute 19 23)) (newline)' >> build/test_split_app_in.scm
	./build/proteus-modular build/test_split_lib_a_in.scm > build/test_split_lib_a.s
	$(AS) $(ASFLAGS) build/test_split_lib_a.s -o build/test_split_lib_a.o
	./build/proteus-modular build/test_split_lib_b_in.scm > build/test_split_lib_b.s
	$(AS) $(ASFLAGS) build/test_split_lib_b.s -o build/test_split_lib_b.o
	./build/proteus-modular build/test_split_app_in.scm > build/test_split_app.s
	$(AS) $(ASFLAGS) build/test_split_app.s -o build/test_split_app.o
	$(LD) $(LDFLAGS) build/test_split_app.o build/test_split_lib_b.o build/test_split_lib_a.o build/proteus_kernel_stdlib_gc.o -o build/test_split_lib_app
	@echo '(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > build/test_split_mono_in.scm
	@echo '(define (split-a-add x y) (+ x y)) (define (split-a-scale x k) (* x k)) (define (split-b-compute x y) (split-a-scale (split-a-add x y) 3)) (display "SPLIT-OK:") (display (split-b-compute 19 23)) (newline)' >> build/test_split_mono_in.scm
	./build/proteus-modular build/test_split_mono_in.scm > build/test_split_mono.s
	$(AS) $(ASFLAGS) build/test_split_mono.s -o build/test_split_mono.o
	$(LD) $(LDFLAGS) build/test_split_mono.o build/proteus_stdlib_gc.o -o build/test_split_mono_app
	@r_split=$$(./build/test_split_lib_app | tr -d '\r\n'); \
	r_mono=$$(./build/test_split_mono_app | tr -d '\r\n'); \
	sz_split=$$(wc -c < build/test_split_lib_app | tr -d ' '); \
	sz_mono=$$(wc -c < build/test_split_mono_app | tr -d ' '); \
	echo "Split output=$$r_split ($$sz_split B), Mono output=$$r_mono ($$sz_mono B)"; \
	test "$$r_split" = "SPLIT-OK:126"; \
	test "$$r_split" = "$$r_mono"; \
	test "$$sz_split" -lt "$$sz_mono"
	@echo "SUCCESS: Minimal-kernel + per-library .o/.sbi split linking verification PASSED!"

# --- Modular Separate Compilation & Incremental Build (Issue #608 & Issue #778) ---
# Issue #951: The compiler itself is single-threaded (no task spawning / scheduler use),
# so safepoint injection is disabled for every compiler module (mfence-only polls are pure overhead).
# Revisit this if the compiler is ever parallelized with synapse tasks.
build/meta/compiler_env.sbi: src/core/module_header.scm
	@mkdir -p build/meta
	cp $< $@

build/compiler_base_core_in.scm: $(COMPILER_BASE_CORE) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name compiler_base_core) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(COMPILER_BASE_CORE) >> $@

build/compiler_base_core.s: build/compiler_base_core_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Compiler Base Core Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_base_core_in.scm,$@)

build/compiler_base_core.o: build/compiler_base_core.s
	$(AS) $(ASFLAGS) $< -o $@

build/compiler_base_proof_in.scm: $(COMPILER_BASE_PROOF) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name compiler_base_proof) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(COMPILER_BASE_PROOF) >> $@

build/compiler_base_proof.s: build/compiler_base_proof_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Compiler Base Proof & Axiom Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_base_proof_in.scm,$@)

build/compiler_base_proof.o: build/compiler_base_proof.s
	$(AS) $(ASFLAGS) $< -o $@

build/compiler_base_runtime_in.scm: $(COMPILER_BASE_RUNTIME) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name compiler_base_runtime) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(COMPILER_BASE_RUNTIME) >> $@

build/compiler_base_runtime.s: build/compiler_base_runtime_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Compiler Base Runtime & SBI Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_base_runtime_in.scm,$@)

build/compiler_base_runtime.o: build/compiler_base_runtime.s
	$(AS) $(ASFLAGS) $< -o $@

build/frontend_desugar_passes_in.scm: $(FRONTEND_DESUGAR_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name frontend_desugar_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(FRONTEND_DESUGAR_PASSES) >> $@

build/frontend_desugar_passes.s: build/frontend_desugar_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Frontend Desugar Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/frontend_desugar_passes_in.scm,$@)

build/frontend_desugar_passes.o: build/frontend_desugar_passes.s
	$(AS) $(ASFLAGS) $< -o $@

build/frontend_opt_passes_in.scm: $(FRONTEND_OPT_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name frontend_opt_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(FRONTEND_OPT_PASSES) >> $@

build/frontend_opt_passes.s: build/frontend_opt_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Frontend Optimization & Closure Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/frontend_opt_passes_in.scm,$@)

build/frontend_opt_passes.o: build/frontend_opt_passes.s
	$(AS) $(ASFLAGS) $< -o $@

build/lir_passes_in.scm: $(LIR_CORE_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name lir_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(LIR_CORE_PASSES) >> $@

build/lir_passes.s: build/lir_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling LIR Core Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/lir_passes_in.scm,$@)

build/lir_passes.o: build/lir_passes.s
	$(AS) $(ASFLAGS) $< -o $@

build/lir_ssa_passes_in.scm: $(LIR_SSA_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name lir_ssa_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(LIR_SSA_PASSES) >> $@

build/lir_ssa_passes.s: build/lir_ssa_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling LIR SSA & Window/DSE Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/lir_ssa_passes_in.scm,$@)

build/lir_ssa_passes.o: build/lir_ssa_passes.s
	$(AS) $(ASFLAGS) $< -o $@

build/lir_peep_passes_in.scm: $(LIR_PEEP_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name lir_peep_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(LIR_PEEP_PASSES) >> $@

build/lir_peep_passes.s: build/lir_peep_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling LIR Peephole & Regalloc Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/lir_peep_passes_in.scm,$@)

build/lir_peep_passes.o: build/lir_peep_passes.s
	$(AS) $(ASFLAGS) $< -o $@

build/lir_c99_opt_passes_in.scm: $(LIR_C99_OPT_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name lir_c99_opt_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(LIR_C99_OPT_PASSES) >> $@

build/lir_c99_opt_passes.s: build/lir_c99_opt_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling LIR C99 Opt & Peephole Facade Module ==="
	$(call COMPILE_SCM_TO_S,build/lir_c99_opt_passes_in.scm,$@)

build/lir_c99_opt_passes.o: build/lir_c99_opt_passes.s
	$(AS) $(ASFLAGS) $< -o $@

build/backend_x86_codegen_in.scm: $(BACKEND_X86_CODEGEN_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_x86_codegen) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_X86_CODEGEN_PASSES) >> $@

build/backend_x86_codegen.s: build/backend_x86_codegen_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend x86-64 Codegen Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_x86_codegen_in.scm,$@)

build/backend_x86_codegen.o: build/backend_x86_codegen.s
	$(AS) $(ASFLAGS) $< -o $@

build/backend_x86_peephole_in.scm: $(BACKEND_X86_PEEPHOLE_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_x86_peephole) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_X86_PEEPHOLE_PASSES) >> $@

build/backend_x86_peephole.s: build/backend_x86_peephole_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend x86-64 Peephole Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_x86_peephole_in.scm,$@)

build/backend_x86_peephole.o: build/backend_x86_peephole.s
	$(AS) $(ASFLAGS) $< -o $@

build/backend_x86_elf_in.scm: $(BACKEND_X86_ELF_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_x86_elf) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_X86_ELF_PASSES) >> $@

build/backend_x86_elf.s: build/backend_x86_elf_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend x86-64 ELF Assembler Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_x86_elf_in.scm,$@)

build/backend_x86_elf.o: build/backend_x86_elf.s
	$(AS) $(ASFLAGS) $< -o $@

build/backend_multi_tools_in.scm: $(BACKEND_MULTI_TOOLS_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_multi_tools) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_MULTI_TOOLS_PASSES) >> $@

build/backend_multi_tools.s: build/backend_multi_tools_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend AArch64/C & Verification Tools Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_multi_tools_in.scm,$@)

build/backend_multi_tools.o: build/backend_multi_tools.s
	$(AS) $(ASFLAGS) $< -o $@

build/compiler_driver_in.scm: src/driver/driver.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat src/driver/driver.scm >> $@

build/compiler_driver.s: build/compiler_driver_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Driver Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_driver_in.scm,$@)

build/compiler_driver.o: build/compiler_driver.s
	$(AS) $(ASFLAGS) $< -o $@

MODULAR_COMPILER_OBJS = build/proteus_kernel_stdlib.o \
                        build/compiler_base_core.o \
                        build/compiler_base_proof.o \
                        build/compiler_base_runtime.o \
                        build/frontend_desugar_passes.o \
                        build/frontend_opt_passes.o \
                        build/lir_passes.o \
                        build/lir_ssa_passes.o \
                        build/lir_peep_passes.o \
                        build/lir_c99_opt_passes.o \
                        build/backend_x86_codegen.o \
                        build/backend_x86_peephole.o \
                        build/backend_x86_elf.o \
                        build/backend_multi_tools.o \
                        build/compiler_driver.o

build/proteus-modular: $(MODULAR_COMPILER_OBJS)
	@mkdir -p build bin
	@echo "=== Statically Linking Modular Proteus Binary ($@) ==="
	$(LD) $(LDFLAGS) $(MODULAR_COMPILER_OBJS) -o $@
	cp -f $@ bin/proteus-modular
	$(call STRIP_WITH_DEBUG,bin/proteus-modular)

# --- Native AOT C99 Compiler Driver Binary: bin/proteus-cc (Issue #932) ---
build/c99_grammar_embedded.scm: $(ROOT_DIR)/src/peg/grammars/c99.peg scripts/embed_c99_grammar.scm
	@mkdir -p build
	$(RUN_PROTEUS_SCRIPT) scripts/embed_c99_grammar.scm --input $< --output $@

build/meta/c_driver_env.sbi: src/core/module_header.scm src/core/c_driver_module_header.scm | $(LINT_SEXPR_DEP)
	@mkdir -p build/meta
	@$(LINT_SEXPR_CMD) src/core/module_header.scm src/core/c_driver_module_header.scm
	cat $^ > $@

build/c99_vm_in.scm: src/vm/lir_interpreter.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/vm/lir_interpreter.scm
	@echo '(!gc none) (!module-name c99_vm) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/vm/lir_interpreter.scm >> $@

build/c99_vm.s: build/c99_vm_in.scm $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Reference LIR VM Module (c99_vm) ==="
	$(call COMPILE_SCM_TO_S,build/c99_vm_in.scm,$@)

build/c99_vm.o: build/c99_vm.s
	$(AS) $(ASFLAGS) $< -o $@

build/c99_frontend_in.scm: $(C99_FRONTEND_SOURCES) build/c99_grammar_embedded.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) $(C99_FRONTEND_SOURCES)
	@echo '(!gc none) (!module-name c99_frontend) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat $(C99_FRONTEND_SOURCES) build/c99_grammar_embedded.scm >> $@

build/c99_frontend.s: build/c99_frontend_in.scm $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Frontend & Embedded PEG Module (c99_frontend) ==="
	$(call COMPILE_SCM_TO_S,build/c99_frontend_in.scm,$@)

build/c99_frontend.o: build/c99_frontend.s
	$(AS) $(ASFLAGS) $< -o $@

build/c99_driver_in.scm: src/driver/c_driver.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/driver/c_driver.scm
	@echo '(!gc none) (!module-name c99_driver) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/driver/c_driver.scm >> $@

build/c99_driver.s: build/c99_driver_in.scm $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Driver Module (c99_driver) ==="
	$(call COMPILE_SCM_TO_S,build/c99_driver_in.scm,$@)

build/c99_driver.o: build/c99_driver.s
	$(AS) $(ASFLAGS) $< -o $@

build/c_driver_entry_in.scm: src/driver/entries/c_driver_entry.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/driver/entries/c_driver_entry.scm
	@echo '(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/driver/entries/c_driver_entry.scm >> $@

build/c_driver_entry.s: build/c_driver_entry_in.scm $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Driver Entrypoint (c_driver_entry) ==="
	$(call COMPILE_SCM_TO_S,build/c_driver_entry_in.scm,$@)

build/c_driver_entry.o: build/c_driver_entry.s
	$(AS) $(ASFLAGS) $< -o $@

C_DRIVER_OBJS = build/proteus_kernel_stdlib.o \
                build/compiler_base_core.o \
                build/compiler_base_proof.o \
                build/compiler_base_runtime.o \
                build/frontend_desugar_passes.o \
                build/frontend_opt_passes.o \
                build/lir_passes.o \
                build/lir_ssa_passes.o \
                build/lir_peep_passes.o \
                build/lir_c99_opt_passes.o \
                build/backend_x86_codegen.o \
                build/backend_x86_peephole.o \
                build/backend_x86_elf.o \
                build/backend_multi_tools.o \
                build/c99_vm.o \
                build/c99_frontend.o \
                build/c99_driver.o \
                build/c_driver_entry.o

bin/proteus-cc: $(C_DRIVER_OBJS)
	@mkdir -p bin build
	@echo "=== Statically Linking Native AOT C99 Compiler Driver ($@) ==="
	$(LD) $(LDFLAGS) $^ -o $@
	$(call STRIP_WITH_DEBUG,$@)
	@chmod +x $@

proteus-cc: bin/proteus-cc


# --- SSOT .sld Built-in Library Registry Generation (Issues #1147 / #1149 / #1151) ---
PROTEUS_NET_SLDS = lib/proteus/net/tcp.sld lib/proteus/net/http.sld
PROTEUS_WORKBENCH_SLDS = lib/proteus/workbench/stage.sld lib/proteus/workbench/frame.sld lib/proteus/workbench.sld
PROTEUS_NET_STATIC_SRCS = $(if $(filter 1,$(PROTEUS_STATIC_EMBED)),$(PROTEUS_NET_LIBS),)
PROTEUS_NET_STATIC_REG = $(if $(filter 1,$(PROTEUS_STATIC_EMBED)),build/gen_proteus_net_registry.scm,)
PROTEUS_WORKBENCH_STATIC_SRCS = $(if $(filter 1,$(PROTEUS_STATIC_EMBED)),$(PROTEUS_WORKBENCH_LIBS),)
PROTEUS_WORKBENCH_STATIC_REG = $(if $(filter 1,$(PROTEUS_STATIC_EMBED)),build/gen_proteus_workbench_registry.scm,)

_UPDATE_EMBED_MODE := $(shell mkdir -p build; cur=$$(cat build/proteus_static_embed.mode 2>/dev/null || true); if [ "$$cur" != "$(PROTEUS_STATIC_EMBED)" ]; then printf '%s' "$(PROTEUS_STATIC_EMBED)" > build/proteus_static_embed.mode; fi)

build/gen_proteus_net_registry.scm: $(PROTEUS_NET_SLDS) $(PROTEUS_NET_LIBS) scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
	@mkdir -p build
	$(RUN_PROTEUS_SCRIPT) -l scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm --mode=registry --output $@ $(PROTEUS_NET_SLDS)

build/gen_proteus_net_keep.scm: $(PROTEUS_NET_SLDS) $(PROTEUS_NET_LIBS) scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm build/proteus_static_embed.mode
	@mkdir -p build
	$(RUN_PROTEUS_SCRIPT) -l scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm --mode=keep-fn --fn-name proteus-net-static-keep-list --flag-name '*proteus-net-static-embedded*' $(if $(filter 1,$(PROTEUS_STATIC_EMBED)),,--empty) --output $@ $(PROTEUS_NET_SLDS)

build/gen_proteus_workbench_registry.scm: $(PROTEUS_WORKBENCH_SLDS) $(PROTEUS_WORKBENCH_LIBS) scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
	@mkdir -p build
	$(RUN_PROTEUS_SCRIPT) -l scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm --mode=registry --output $@ $(PROTEUS_WORKBENCH_SLDS)

build/gen_proteus_workbench_keep.scm: $(PROTEUS_WORKBENCH_SLDS) $(PROTEUS_WORKBENCH_LIBS) scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm build/proteus_static_embed.mode
	@mkdir -p build
	$(RUN_PROTEUS_SCRIPT) -l scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm --mode=keep-fn --fn-name proteus-workbench-static-keep-list --flag-name '*proteus-workbench-static-embedded*' $(if $(filter 1,$(PROTEUS_STATIC_EMBED)),,--empty) --output $@ $(PROTEUS_WORKBENCH_SLDS)

# --- Unified Native Runtime Binary: bin/proteus & bin/proteus-cng alias (#1028) ---
build/proteus_jit_combined.scm: lib/core/posix.scm lib/core/list.scm lib/core/predicates.scm lib/core/math.scm lib/core/char.scm lib/core/string.scm lib/core/port.scm lib/core/printer.scm lib/core/reader.scm lib/core/equality.scm lib/core/bytevector.scm lib/core/vector.scm lib/core/bignum.scm lib/core/bitwise.scm lib/core/kernel_abi.scm lib/core/ieee754.scm lib/core/flonum.scm lib/core/show.scm lib/core/show_color.scm lib/core/show_columnar.scm lib/core/show_unicode.scm lib/core/homovector.scm lib/core/promise.scm lib/core/exception.scm lib/core/values.scm lib/core/continuation.scm lib/core/parameter.scm lib/core/hashtable.scm lib/core/comparator.scm lib/core/format.scm lib/core/sort.scm lib/core/box.scm lib/core/ephemeron.scm lib/core/test.scm lib/core/charset.scm lib/core/json.scm lib/core/regex.scm lib/core/text.scm lib/core/flexvector.scm lib/core/socket.scm lib/core/posix_srfi170.scm lib/core/process.scm lib/core/bytestring.scm lib/core/bytevector_r6rs.scm lib/core/time_srfi19.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm lib/core/green_thread.scm $(PROTEUS_NET_STATIC_SRCS) $(PROTEUS_WORKBENCH_STATIC_SRCS) lib/core/gc.scm lib/core/eval.scm src/driver/interpreter_large_libs.scm $(PROTEUS_NET_STATIC_REG) build/gen_proteus_net_keep.scm $(PROTEUS_WORKBENCH_STATIC_REG) build/gen_proteus_workbench_keep.scm src/vm/bytecode_isa.scm src/vm/bytecode_compiler.scm src/vm/bytecode_vm.scm src/vm/ubc_cache.scm src/driver/cli_common.scm build/compiler_passes.scm src/vm/lir_interpreter.scm src/driver/cng_aot_stubs.scm src/driver/compile_and_go.scm src/driver/ucng_cache.scm src/driver/jit.scm
	@mkdir -p build
	cat $^ > $@

build/proteus_jit.s: build/proteus_jit_combined.scm build/compiler.scm
	@mkdir -p build
	@if [ -x build/proteus-modular ]; then \
		echo "=== Compiling unified proteus_jit using build/proteus-modular ==="; \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular < build/proteus_jit_combined.scm > $@; \
	elif [ -x build/scheme-stage2 ]; then \
		echo "=== Compiling unified proteus_jit using Stage 2 compiler ==="; \
		env PROTEUS_GC_PROFILE=compiler ./build/scheme-stage2 < build/proteus_jit_combined.scm > $@; \
	elif [ -x "$(PROTEUS_BOOT)" ]; then \
		echo "=== Compiling unified proteus_jit using native seed $(PROTEUS_BOOT) ==="; \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) < build/proteus_jit_combined.scm > $@; \
	else \
		echo "=== Compiling unified proteus_jit with ILisp $(ILISP) ==="; \
		$(RUN_SCHEME) build/compiler.scm < $< > $@; \
	fi

build/proteus_jit.o: build/proteus_jit.s
	$(AS) $(ASFLAGS) $< -o $@

bin/proteus: build/proteus_jit.o
	@mkdir -p bin
	$(LD) $(LDFLAGS) -o $@ $<
	@echo "Successfully compiled unified native runtime binary: $@"

jit: bin/proteus

# --- Compile-and-Go Alias Symlink: bin/proteus-cng -> bin/proteus (Issues #1013 / #1023 / #1028) ---
bin/proteus-cng: bin/proteus
	@mkdir -p bin
	ln -sf proteus $@
	@echo "Linked unified native runtime alias: $@ -> proteus"

cng: bin/proteus-cng

# --- Standalone AOT Fast Bytecode VM Binary: bin/proteus-vm (Issue #1014 / DSN-33-43 Phase I5-2) ---
build/proteus_vm_combined.scm: lib/core/posix.scm lib/core/list.scm lib/core/predicates.scm lib/core/math.scm lib/core/char.scm lib/core/string.scm lib/core/port.scm lib/core/printer.scm lib/core/reader.scm lib/core/equality.scm lib/core/bytevector.scm lib/core/vector.scm lib/core/bignum.scm lib/core/bitwise.scm lib/core/kernel_abi.scm lib/core/ieee754.scm lib/core/flonum.scm lib/core/show.scm lib/core/show_color.scm lib/core/show_columnar.scm lib/core/show_unicode.scm lib/core/homovector.scm lib/core/promise.scm lib/core/exception.scm lib/core/values.scm lib/core/continuation.scm lib/core/parameter.scm lib/core/hashtable.scm lib/core/comparator.scm lib/core/format.scm lib/core/sort.scm lib/core/box.scm lib/core/ephemeron.scm lib/core/test.scm lib/core/charset.scm lib/core/json.scm lib/core/regex.scm lib/core/text.scm lib/core/flexvector.scm lib/core/socket.scm lib/core/posix_srfi170.scm lib/core/process.scm lib/core/bytestring.scm lib/core/bytevector_r6rs.scm lib/core/time_srfi19.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm lib/core/green_thread.scm $(PROTEUS_NET_STATIC_SRCS) $(PROTEUS_WORKBENCH_STATIC_SRCS) lib/core/gc.scm lib/core/eval.scm src/driver/interpreter_large_libs.scm $(PROTEUS_NET_STATIC_REG) build/gen_proteus_net_keep.scm $(PROTEUS_WORKBENCH_STATIC_REG) build/gen_proteus_workbench_keep.scm src/vm/bytecode_isa.scm src/vm/bytecode_compiler.scm src/vm/bytecode_vm.scm src/vm/ubc_cache.scm src/driver/cli_common.scm src/driver/vm_main.scm
	@mkdir -p build
	cat $^ > $@

build/proteus_vm.s: build/proteus_vm_combined.scm build/compiler.scm
	@mkdir -p build
	@if [ -x build/proteus-modular ]; then \
		echo "=== Compiling proteus_vm using build/proteus-modular ==="; \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular < build/proteus_vm_combined.scm > $@; \
	elif [ -x build/scheme-stage2 ]; then \
		echo "=== Compiling proteus_vm using Stage 2 compiler ==="; \
		env PROTEUS_GC_PROFILE=compiler ./build/scheme-stage2 < build/proteus_vm_combined.scm > $@; \
	elif [ -x "$(PROTEUS_BOOT)" ]; then \
		echo "=== Compiling proteus_vm using native seed $(PROTEUS_BOOT) ==="; \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) < build/proteus_vm_combined.scm > $@; \
	else \
		echo "=== Compiling proteus_vm with ILisp $(ILISP) ==="; \
		$(RUN_SCHEME) build/compiler.scm < $< > $@; \
	fi

build/proteus_vm.o: build/proteus_vm.s
	$(AS) $(ASFLAGS) $< -o $@

bin/proteus-vm: build/proteus_vm.o
	@mkdir -p bin
	$(LD) $(LDFLAGS) -o $@ $<
	@echo "Successfully compiled native standalone proteus-vm binary: $@"

vm: bin/proteus-vm

# --- Standalone AOT S-Expression Linter Binary: build/lint_sexpr (Issue #1109) ---
build/lint_sexpr_input.scm: lib/core/stdlib_macros.scm scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm
	@mkdir -p build
	@echo "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat $^ >> $@

build/lint_sexpr.s: build/lint_sexpr_input.scm $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT S-Expression Linter (build/lint_sexpr) ==="
	$(call COMPILE_SCM_TO_S,build/lint_sexpr_input.scm,$@)

build/lint_sexpr.o: build/lint_sexpr.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/lint_sexpr: build/lint_sexpr.o build/proteus_kernel_stdlib_gc.o
	$(LD) $(LDFLAGS) $^ -o $@

# --- Standalone AOT R7RS Traceability Verifier Binary: build/verify_r7rs_traceability (Issue #1110) ---
build/verify_r7rs_traceability_input.scm: scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm
	@mkdir -p build
	@cat $^ > $@

build/verify_r7rs_traceability: build/verify_r7rs_traceability_input.scm $(COMPILER_DEP) build/proteus_stdlib_gc.o
	@mkdir -p build
	@echo "=== Compiling AOT R7RS Traceability Verifier (build/verify_r7rs_traceability) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/verify_r7rs_traceability" >&2; exit 1; \
	fi

# --- Installation Target (Issue #1148) ---
install: bin/proteus bin/proteus-cng bin/proteus-vm
	@echo "=== Installing Proteus to $(DESTDIR)$(PREFIX) (PROTEUS_STATIC_EMBED=$(PROTEUS_STATIC_EMBED)) ==="
	install -d "$(DESTDIR)$(PREFIX)/bin"
	install -d "$(DESTDIR)$(PREFIX)/lib/proteus"
	install -m 755 bin/proteus "$(DESTDIR)$(PREFIX)/bin/proteus"
	ln -sf proteus "$(DESTDIR)$(PREFIX)/bin/proteus-cng"
	install -m 755 bin/proteus-vm "$(DESTDIR)$(PREFIX)/bin/proteus-vm"
	@if [ -x build/proteus-modular ]; then install -m 755 build/proteus-modular "$(DESTDIR)$(PREFIX)/bin/proteus-modular"; fi
	@if [ -x bin/proteus-cc ]; then install -m 755 bin/proteus-cc "$(DESTDIR)$(PREFIX)/bin/proteus-cc"; fi
	@cd lib && find . -type f \( -name '*.sld' -o -name '*.scm' \) | while read -r f; do \
		install -D -m 644 "$$f" "$(DESTDIR)$(PREFIX)/lib/proteus/$$f"; \
	done
	@echo "Installed Proteus binaries and libraries to $(DESTDIR)$(PREFIX)"
