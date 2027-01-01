# Proteus Build Targets (compiler, stdlib, binaries)

# Content-preserving atomic file update under build/ (Issue #1430, CWE-377).
# Preserves destination mtime when generated content is byte-identical so
# unchanged .sbi / bundle / registry outputs do not cascade downstream rebuilds.
define UPDATE_FILE_IF_CHANGED
	@if cmp -s $(1) $(2) 2>/dev/null; then \
		rm -f $(1); \
	else \
		mv -f $(1) $(2); \
	fi
endef

compiler: build/compiler.scm

build/stdlib_bundle.scm.stamp: $(WASM_STDLIB_SRCS) $(GEN_STDLIB_BUNDLE_DEP)
	@mkdir -p build
	$(GEN_STDLIB_BUNDLE_CMD) -o build/stdlib_bundle.scm.tmp $(WASM_STDLIB_SRCS)
	$(call UPDATE_FILE_IF_CHANGED,build/stdlib_bundle.scm.tmp,build/stdlib_bundle.scm)
	@touch $@

build/stdlib_bundle.scm: build/stdlib_bundle.scm.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/wasm_preview_stdlib_bundle.scm: $(WASM_PREVIEW_STDLIB_SRCS) $(GEN_STDLIB_BUNDLE_DEP)
	@mkdir -p build
	$(GEN_STDLIB_BUNDLE_CMD) -o $@ $(WASM_PREVIEW_STDLIB_SRCS)

build/wasm_stdlib_macros.scm: $(WASM_STDLIB_SRCS) $(GEN_STDLIB_BUNDLE_DEP)
	@mkdir -p build
	$(GEN_STDLIB_BUNDLE_CMD) --macros-only -o $@ $(WASM_STDLIB_SRCS)

build/wasm_stdlib_macros_raw.scm: $(WASM_STDLIB_SRCS) $(GEN_STDLIB_BUNDLE_DEP)
	@mkdir -p build
	$(GEN_STDLIB_BUNDLE_CMD) --macros-raw -o $@ $(WASM_STDLIB_SRCS)

build/wasm_stdlib_input.scm: $(WASM_STDLIB_SRCS)
	@mkdir -p build
	@echo '(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints)' > $@
	@cat $(WASM_STDLIB_SRCS) >> $@

build/proteus_stdlib.wasm.o: build/wasm_stdlib_input.scm build/wasm_stdlib_macros_raw.scm bin/proteus
	@mkdir -p build
	@echo "=== [Wasm Stdlib] Building build/proteus_stdlib.wasm.o (zero-toolchain native Wasm32) ==="
	PATH=/nonexistent ./bin/proteus build --target=wasm-js-obj --module-mode --nostdlib -o $@ $<

build/proteus_stdlib_wasm_obj.scm: build/proteus_stdlib.wasm.o $(GEN_STDLIB_BUNDLE_DEP)
	@mkdir -p build
	$(GEN_STDLIB_BUNDLE_CMD) --embed-binary $< -o $@ --symbol '*proteus-stdlib-wasm-obj-b64*'

wasm-stdlib: build/proteus_stdlib.wasm.o build/wasm_stdlib_macros_raw.scm

build/compiler.scm: $(PASSES) | $(LINT_SEXPR_DEP)
	@if [ "$(BOOTSTRAP_PURE)" != "1" ]; then $(LINT_SEXPR_CMD) $(PASSES); fi
	cat $(PASSES) > $@

build/compiler_passes.scm: $(PASSES_LIB) | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) $(PASSES_LIB)
	cat $^ > $@

build/compiler_passes_expanded.scm: build/compiler_passes.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@if [ "$(USE_NATIVE_BOOT)" = "1" ]; then \
		./$(PROTEUS_BOOT) --expand-dsl build/compiler_passes.scm -o $@; \
	else \
		cp build/compiler_passes.scm $@; \
	fi

docs_nanopass: build/compiler_passes.scm src/frontends/c99/c_lang.scm
	@mkdir -p build docs
	cat build/compiler_passes.scm src/frontends/c99/c_lang.scm scripts/generate_nanopass_docs.scm > build/generate_docs_runner.scm
	@$(RUN_SCHEME) build/generate_docs_runner.scm > docs/spec_nanopass.md
	@echo "Generated docs/spec_nanopass.md"

generate_spec_lir: src/lir/lir_op_meta.scm src/lir/lir_semantics.scm scripts/generate_spec_lir.scm docs/spec_lir.md | $(LINT_SEXPR_DEP)
	@mkdir -p build docs
	@$(LINT_SEXPR_CMD) src/lir/lir_op_meta.scm src/lir/lir_semantics.scm scripts/generate_spec_lir.scm
	cat src/lir/lir_op_meta.scm src/lir/lir_semantics.scm scripts/generate_spec_lir.scm > build/generate_spec_lir_runner.scm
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

define LINK_O_TO_BIN
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; } && [ -x "$(PROTEUS_BOOT)" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --ld $(1) -o $(2); \
	else \
		$(LD) $(LDFLAGS) $(1) -o $(2); \
	fi
endef

# --- Standalone AOT Concurrency Assembly Emitter: build/emit_concurrency_asm (Issue #1416) ---
CONCURRENCY_ASM_EMIT_SRCS = src/runtime/concurrency/asm_emit_common.scm \
                            src/runtime/concurrency/futex_asm.scm \
                            src/runtime/concurrency/thread_asm.scm \
                            src/runtime/concurrency/io_uring_asm.scm \
                            src/runtime/concurrency/context_asm.scm \
                            src/runtime/concurrency/context_aarch64_asm.scm \
                            scripts/emit_concurrency_asm.scm

build/emit_concurrency_asm_input.scm: lib/core/stdlib_macros.scm $(CONCURRENCY_ASM_EMIT_SRCS)
	@mkdir -p build
	@echo "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat $^ >> $@

build/emit_concurrency_asm.s: build/emit_concurrency_asm_input.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Concurrency Assembly Emitter (build/emit_concurrency_asm) ==="
	$(call COMPILE_SCM_TO_S,build/emit_concurrency_asm_input.scm,$@)

build/emit_concurrency_asm.o: build/emit_concurrency_asm.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/emit_concurrency_asm: build/emit_concurrency_asm.o build/proteus_kernel_stdlib_gc.o
	$(call LINK_O_TO_BIN,$^,$@)

build/context.s: build/emit_concurrency_asm
	@mkdir -p build
	./build/emit_concurrency_asm context $@

build/context.o: build/context.s
	@mkdir -p build
	$(call ASSEMBLE_S_TO_O,build/context.s,build/context.o)

build/context_aarch64.s: build/emit_concurrency_asm
	@mkdir -p build
	./build/emit_concurrency_asm context_aarch64 $@

build/context_aarch64.o: build/context_aarch64.s
	@mkdir -p build
	$(CROSS_AS_AARCH64) -march=armv8.1-a build/context_aarch64.s -o build/context_aarch64.o

build/thread.s: build/emit_concurrency_asm
	@mkdir -p build
	./build/emit_concurrency_asm thread $@

build/thread.o: build/thread.s
	@mkdir -p build
	$(call ASSEMBLE_S_TO_O,build/thread.s,build/thread.o)

build/futex.s: build/emit_concurrency_asm
	@mkdir -p build
	./build/emit_concurrency_asm futex $@

build/futex.o: build/futex.s
	@mkdir -p build
	$(call ASSEMBLE_S_TO_O,build/futex.s,build/futex.o)

build/io_uring.s: build/emit_concurrency_asm
	@mkdir -p build
	./build/emit_concurrency_asm io_uring $@

build/io_uring.o: build/io_uring.s
	@mkdir -p build
	$(call ASSEMBLE_S_TO_O,build/io_uring.s,build/io_uring.o)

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
	@if [ -x "build/proteus-modular" ]; then \
		cd $(ROOT_DIR) && env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=aarch64 < build/stdlib_aarch64_input.scm > build/proteus_stdlib_aarch64.s; \
	else \
		cd $(ROOT_DIR) && $(RUN_SCHEME) build/compiler.scm --target=aarch64 < build/stdlib_aarch64_input.scm > build/proteus_stdlib_aarch64.s; \
	fi

build/proteus_stdlib_aarch64.o: build/proteus_stdlib_aarch64.s
	$(CROSS_AS_AARCH64) -march=armv8.1-a $< -o $@

build/proteus_compiler.s: build/compiler.scm src/driver/entries/compiler_entry.scm $(COMPILER_BASE) $(FRONTEND_PASSES) $(LIR_PASSES) $(BACKEND_PASSES) src/driver/driver.scm
	@mkdir -p build
	@echo "=== Compiling Compiler Module (src/driver/entries/compiler_entry.scm) ==="
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/compiler_input.scm
	@cat src/driver/entries/compiler_entry.scm >> build/compiler_input.scm
	$(call COMPILE_SCM_TO_S,build/compiler_input.scm,$@)

build/proteus_compiler.o: build/proteus_compiler.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/proteus-fast: build/proteus_kernel_stdlib.o build/proteus_compiler.o
	@mkdir -p build
	@echo "=== Statically Linking Split Objects (proteus_kernel_stdlib.o + proteus_compiler.o) ==="
	$(call LINK_O_TO_BIN,$^,$@)

test_split_link: build/proteus-fast build/proteus_stdlib.o build/proteus_kernel_stdlib_gc.o build/proteus_stdlib_gc.o build/meta/compiler_env.sbi
	@echo "=== Verifying 2-Split Statically Linked Compiler Binary (build/proteus-fast) ==="
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_split_input.scm
	@cat lib/core/stdlib_macros.scm >> build/test_split_input.scm
	@echo '(display "Hello from split-linked Proteus!\n") (display (+ 123 456)) (newline)' >> build/test_split_input.scm
	./build/proteus-fast build/test_split_input.scm > build/test_split.s
	$(call ASSEMBLE_S_TO_O,build/test_split.s,build/test_split.o)
	$(call LINK_O_TO_BIN,build/test_split.o build/proteus_stdlib.o,build/test_split)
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
	$(call ASSEMBLE_S_TO_O,build/test_split_lib_a.s,build/test_split_lib_a.o)
	./build/proteus-modular build/test_split_lib_b_in.scm > build/test_split_lib_b.s
	$(call ASSEMBLE_S_TO_O,build/test_split_lib_b.s,build/test_split_lib_b.o)
	./build/proteus-modular build/test_split_app_in.scm > build/test_split_app.s
	$(call ASSEMBLE_S_TO_O,build/test_split_app.s,build/test_split_app.o)
	$(call LINK_O_TO_BIN,build/test_split_app.o build/test_split_lib_b.o build/test_split_lib_a.o build/proteus_kernel_stdlib_gc.o,build/test_split_lib_app)
	@echo '(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > build/test_split_mono_in.scm
	@echo '(define (split-a-add x y) (+ x y)) (define (split-a-scale x k) (* x k)) (define (split-b-compute x y) (split-a-scale (split-a-add x y) 3)) (display "SPLIT-OK:") (display (split-b-compute 19 23)) (newline)' >> build/test_split_mono_in.scm
	./build/proteus-modular build/test_split_mono_in.scm > build/test_split_mono.s
	$(call ASSEMBLE_S_TO_O,build/test_split_mono.s,build/test_split_mono.o)
	$(call LINK_O_TO_BIN,build/test_split_mono.o build/proteus_stdlib_gc.o,build/test_split_mono_app)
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
build/meta/compiler_env.sbi.stamp: src/core/module_header.scm
	@mkdir -p build/meta
	@cp $< build/meta/compiler_env.sbi.tmp
	$(call UPDATE_FILE_IF_CHANGED,build/meta/compiler_env.sbi.tmp,build/meta/compiler_env.sbi)
	@touch $@

build/meta/compiler_env.sbi: build/meta/compiler_env.sbi.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/compiler_base_core_in.scm: $(COMPILER_BASE_CORE) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name compiler_base_core) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(COMPILER_BASE_CORE) >> $@

build/compiler_base_core.s: build/compiler_base_core_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Compiler Base Core Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_base_core_in.scm,$@)

build/compiler_base_core.o: build/compiler_base_core.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/compiler_base_proof_in.scm: $(COMPILER_BASE_PROOF) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name compiler_base_proof) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(COMPILER_BASE_PROOF) >> $@

build/compiler_base_proof.s: build/compiler_base_proof_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Compiler Base Proof & Axiom Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_base_proof_in.scm,$@)

build/compiler_base_proof.o: build/compiler_base_proof.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/compiler_base_eval_in.scm: $(COMPILER_BASE_EVAL) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name compiler_base_eval) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(COMPILER_BASE_EVAL) >> $@

build/compiler_base_eval.s: build/compiler_base_eval_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Compiler Base Eval & Workbench Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_base_eval_in.scm,$@)

build/compiler_base_eval.o: build/compiler_base_eval.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/compiler_base_runtime_in.scm: $(COMPILER_BASE_RUNTIME) build/meta/compiler_env.sbi build/stdlib_bundle.scm
	@mkdir -p build
	@echo '(!gc none) (!module-name compiler_base_runtime) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(COMPILER_BASE_RUNTIME) >> $@

build/compiler_base_runtime.s: build/compiler_base_runtime_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Compiler Base Runtime & SBI Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_base_runtime_in.scm,$@)

build/compiler_base_runtime.o: build/compiler_base_runtime.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/frontend_expand_passes_in.scm: $(FRONTEND_EXPAND_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name frontend_expand_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(FRONTEND_EXPAND_PASSES) >> $@

build/frontend_expand_passes.s: build/frontend_expand_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Frontend Expand Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/frontend_expand_passes_in.scm,$@)

build/frontend_expand_passes.o: build/frontend_expand_passes.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/frontend_desugar_passes_in.scm: $(FRONTEND_DESUGAR_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name frontend_desugar_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(FRONTEND_DESUGAR_PASSES) >> $@

build/frontend_desugar_passes.s: build/frontend_desugar_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Frontend Desugar Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/frontend_desugar_passes_in.scm,$@)

build/frontend_desugar_passes.o: build/frontend_desugar_passes.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/frontend_opt_passes_in.scm: $(FRONTEND_OPT_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name frontend_opt_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(FRONTEND_OPT_PASSES) >> $@

build/frontend_opt_passes.s: build/frontend_opt_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Frontend Optimization & Closure Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/frontend_opt_passes_in.scm,$@)

build/frontend_opt_passes.o: build/frontend_opt_passes.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/lir_passes_in.scm: $(LIR_CORE_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name lir_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(LIR_CORE_PASSES) >> $@

build/lir_passes.s: build/lir_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling LIR Core Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/lir_passes_in.scm,$@)

build/lir_passes.o: build/lir_passes.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/lir_ssa_passes_in.scm: $(LIR_SSA_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name lir_ssa_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(LIR_SSA_PASSES) >> $@

build/lir_ssa_passes.s: build/lir_ssa_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling LIR SSA & Window/DSE Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/lir_ssa_passes_in.scm,$@)

build/lir_ssa_passes.o: build/lir_ssa_passes.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/lir_peep_passes_in.scm: $(LIR_PEEP_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name lir_peep_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(LIR_PEEP_PASSES) >> $@

build/lir_peep_passes.s: build/lir_peep_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling LIR Peephole & Regalloc Passes Module ==="
	$(call COMPILE_SCM_TO_S,build/lir_peep_passes_in.scm,$@)

build/lir_peep_passes.o: build/lir_peep_passes.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/lir_c99_opt_passes_in.scm: $(LIR_C99_OPT_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name lir_c99_opt_passes) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(LIR_C99_OPT_PASSES) >> $@

build/lir_c99_opt_passes.s: build/lir_c99_opt_passes_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling LIR C99 Opt & Peephole Facade Module ==="
	$(call COMPILE_SCM_TO_S,build/lir_c99_opt_passes_in.scm,$@)

build/lir_c99_opt_passes.o: build/lir_c99_opt_passes.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/backend_x86_codegen_in.scm: $(BACKEND_X86_CODEGEN_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_x86_codegen) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_X86_CODEGEN_PASSES) >> $@

build/backend_x86_codegen.s: build/backend_x86_codegen_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend x86-64 Codegen Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_x86_codegen_in.scm,$@)

build/backend_x86_codegen.o: build/backend_x86_codegen.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/backend_x86_peephole_in.scm: $(BACKEND_X86_PEEPHOLE_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_x86_peephole) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_X86_PEEPHOLE_PASSES) >> $@

build/backend_x86_peephole.s: build/backend_x86_peephole_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend x86-64 Peephole Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_x86_peephole_in.scm,$@)

build/backend_x86_peephole.o: build/backend_x86_peephole.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/backend_x86_elf_in.scm: $(BACKEND_X86_ELF_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_x86_elf) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_X86_ELF_PASSES) >> $@

build/backend_x86_elf.s: build/backend_x86_elf_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend x86-64 ELF Assembler Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_x86_elf_in.scm,$@)

build/backend_x86_elf.o: build/backend_x86_elf.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/backend_aarch64_c_in.scm: $(BACKEND_AARCH64_C_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_aarch64_c) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_AARCH64_C_PASSES) >> $@

build/backend_aarch64_c.s: build/backend_aarch64_c_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend AArch64 & Portable C Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_aarch64_c_in.scm,$@)

build/backend_aarch64_c.o: build/backend_aarch64_c.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/backend_wasm_in.scm: $(BACKEND_WASM_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_wasm) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_WASM_PASSES) >> $@

build/backend_wasm.s: build/backend_wasm_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend WebAssembly Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_wasm_in.scm,$@)

build/backend_wasm.o: build/backend_wasm.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/backend_multi_tools_in.scm: $(BACKEND_MULTI_TOOLS_PASSES) build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!module-name backend_multi_tools) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat $(BACKEND_MULTI_TOOLS_PASSES) >> $@

build/backend_multi_tools.s: build/backend_multi_tools_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Backend Scheme/Rust & Verification Tools Module ==="
	$(call COMPILE_SCM_TO_S,build/backend_multi_tools_in.scm,$@)

build/backend_multi_tools.o: build/backend_multi_tools.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/compiler_driver_in.scm: src/driver/driver.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo '(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi")' > $@
	@cat src/driver/driver.scm >> $@

build/compiler_driver.s: build/compiler_driver_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== Compiling Driver Module ==="
	$(call COMPILE_SCM_TO_S,build/compiler_driver_in.scm,$@)

build/compiler_driver.o: build/compiler_driver.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

MODULAR_COMPILER_OBJS = build/proteus_kernel_stdlib.o \
                        build/compiler_base_core.o \
                        build/compiler_base_proof.o \
                        build/compiler_base_eval.o \
                        build/compiler_base_runtime.o \
                        build/frontend_expand_passes.o \
                        build/frontend_desugar_passes.o \
                        build/frontend_opt_passes.o \
                        build/lir_passes.o \
                        build/lir_ssa_passes.o \
                        build/lir_peep_passes.o \
                        build/lir_c99_opt_passes.o \
                        build/backend_x86_codegen.o \
                        build/backend_x86_peephole.o \
                        build/backend_x86_elf.o \
                        build/backend_aarch64_c.o \
                        build/backend_wasm.o \
                        build/backend_multi_tools.o \
                        build/compiler_driver.o

build/proteus-modular: $(MODULAR_COMPILER_OBJS)
	@mkdir -p build bin
	@echo "=== Statically Linking Modular Proteus Binary ($@) ==="
	$(call LINK_O_TO_BIN,$(MODULAR_COMPILER_OBJS),$@)
	cp -f $@ bin/proteus-modular
	$(call STRIP_WITH_DEBUG,bin/proteus-modular)

# --- Native AOT C99 Compiler Driver Binary: bin/proteus-cc (Issue #932) ---
build/embed_c99_grammar_input.scm: scripts/embed_c99_grammar.scm
	@mkdir -p build
	@printf '%s\n' '(import (scheme base) (scheme file) (scheme write) (scheme process-context))' > $@
	@cat $< >> $@

build/embed_c99_grammar: build/embed_c99_grammar_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT C99 Grammar Embedder (build/embed_c99_grammar) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/embed_c99_grammar" >&2; exit 1; \
	fi

build/c99_grammar_embedded.scm.stamp: $(ROOT_DIR)/src/peg/grammars/c99.peg $(EMBED_C99_GRAMMAR_DEP)
	@mkdir -p build
	$(EMBED_C99_GRAMMAR_CMD) --input $< --output build/c99_grammar_embedded.scm
	@touch $@

build/c99_grammar_embedded.scm: build/c99_grammar_embedded.scm.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/meta/c_driver_env.sbi.stamp: src/core/module_header.scm src/core/c_driver_module_header.scm | $(LINT_SEXPR_DEP)
	@mkdir -p build/meta
	@$(LINT_SEXPR_CMD) src/core/module_header.scm src/core/c_driver_module_header.scm
	@cat $^ > build/meta/c_driver_env.sbi.tmp
	$(call UPDATE_FILE_IF_CHANGED,build/meta/c_driver_env.sbi.tmp,build/meta/c_driver_env.sbi)
	@touch $@

build/meta/c_driver_env.sbi: build/meta/c_driver_env.sbi.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/c99_vm_in.scm: src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm
	@echo '(!gc none) (!module-name c99_vm) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm >> $@

build/c99_vm.s: build/c99_vm_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Reference LIR VM Module (c99_vm) ==="
	$(call COMPILE_SCM_TO_S,build/c99_vm_in.scm,$@)

build/c99_vm.o: build/c99_vm.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/c99_parse_sema_in.scm: $(C99_PARSE_SEMA_SOURCES) build/c99_grammar_embedded.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) $(C99_PARSE_SEMA_SOURCES)
	@echo '(!gc none) (!module-name c99_parse_sema) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat $(C99_PARSE_SEMA_SOURCES) build/c99_grammar_embedded.scm >> $@

build/c99_parse_sema.s: build/c99_parse_sema_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Parse/Sema & Embedded PEG Module (c99_parse_sema) ==="
	$(call COMPILE_SCM_TO_S,build/c99_parse_sema_in.scm,$@)

build/c99_parse_sema.o: build/c99_parse_sema.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/c99_lower_in.scm: $(C99_LOWER_SOURCES) build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) $(C99_LOWER_SOURCES)
	@echo '(!gc none) (!module-name c99_lower) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat $(C99_LOWER_SOURCES) >> $@

build/c99_lower.s: build/c99_lower_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Lowering & Builtins Module (c99_lower) ==="
	$(call COMPILE_SCM_TO_S,build/c99_lower_in.scm,$@)

build/c99_lower.o: build/c99_lower.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/c99_driver_in.scm: src/driver/c_driver.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/driver/c_driver.scm
	@echo '(!gc none) (!module-name c99_driver) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/driver/c_driver.scm >> $@

build/c99_driver.s: build/c99_driver_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Driver Module (c99_driver) ==="
	$(call COMPILE_SCM_TO_S,build/c99_driver_in.scm,$@)

build/c99_driver.o: build/c99_driver.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/c_driver_entry_in.scm: src/driver/entries/c_driver_entry.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/driver/entries/c_driver_entry.scm
	@echo '(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/driver/entries/c_driver_entry.scm >> $@

build/c_driver_entry.s: build/c_driver_entry_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling C99 Driver Entrypoint (c_driver_entry) ==="
	$(call COMPILE_SCM_TO_S,build/c_driver_entry_in.scm,$@)

build/c_driver_entry.o: build/c_driver_entry.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

C_DRIVER_OBJS = build/proteus_kernel_stdlib.o \
                build/compiler_base_core.o \
                build/compiler_base_proof.o \
                build/compiler_base_eval.o \
                build/compiler_base_runtime.o \
                build/frontend_expand_passes.o \
                build/frontend_desugar_passes.o \
                build/frontend_opt_passes.o \
                build/lir_passes.o \
                build/lir_ssa_passes.o \
                build/lir_peep_passes.o \
                build/lir_c99_opt_passes.o \
                build/backend_x86_codegen.o \
                build/backend_x86_peephole.o \
                build/backend_x86_elf.o \
                build/backend_aarch64_c.o \
                build/backend_wasm.o \
                build/backend_multi_tools.o \
                build/c99_vm.o \
                build/c99_parse_sema.o \
                build/c99_lower.o \
                build/c99_driver.o \
                build/c_driver_entry.o

# --- GC-Enabled bin/proteus-cc Modules (Issue #1278) ---
PROTEUS_CC_GC ?= 1

build/gc_c99_vm_in.scm: src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm
	@echo '(!gc hybrid) (!module-name gc_c99_vm) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/vm/lir_interpreter.scm src/axiom/equiv/prefilter.scm >> $@

build/gc_c99_vm.s: build/gc_c99_vm_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling GC-Enabled C99 Reference LIR VM Module (gc_c99_vm) ==="
	$(call COMPILE_SCM_TO_S,build/gc_c99_vm_in.scm,$@)

build/gc_c99_vm.o: build/gc_c99_vm.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/gc_c99_parse_sema_in.scm: $(C99_PARSE_SEMA_SOURCES) build/c99_grammar_embedded.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) $(C99_PARSE_SEMA_SOURCES)
	@echo '(!gc hybrid) (!module-name gc_c99_parse_sema) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat $(C99_PARSE_SEMA_SOURCES) build/c99_grammar_embedded.scm >> $@

build/gc_c99_parse_sema.s: build/gc_c99_parse_sema_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling GC-Enabled C99 Parse/Sema & Embedded PEG Module (gc_c99_parse_sema) ==="
	$(call COMPILE_SCM_TO_S,build/gc_c99_parse_sema_in.scm,$@)

build/gc_c99_parse_sema.o: build/gc_c99_parse_sema.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/gc_c99_lower_in.scm: $(C99_LOWER_SOURCES) build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) $(C99_LOWER_SOURCES)
	@echo '(!gc hybrid) (!module-name gc_c99_lower) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat $(C99_LOWER_SOURCES) >> $@

build/gc_c99_lower.s: build/gc_c99_lower_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling GC-Enabled C99 Lowering & Builtins Module (gc_c99_lower) ==="
	$(call COMPILE_SCM_TO_S,build/gc_c99_lower_in.scm,$@)

build/gc_c99_lower.o: build/gc_c99_lower.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/gc_c99_driver_in.scm: src/driver/c_driver.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/driver/c_driver.scm
	@echo '(!gc hybrid) (!module-name gc_c99_driver) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/driver/c_driver.scm >> $@

build/gc_c99_driver.s: build/gc_c99_driver_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling GC-Enabled C99 Driver Module (gc_c99_driver) ==="
	$(call COMPILE_SCM_TO_S,build/gc_c99_driver_in.scm,$@)

build/gc_c99_driver.o: build/gc_c99_driver.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/gc_c_driver_entry_in.scm: src/driver/entries/c_driver_entry.scm build/meta/c_driver_env.sbi | $(LINT_SEXPR_DEP)
	@mkdir -p build
	@$(LINT_SEXPR_CMD) src/driver/entries/c_driver_entry.scm
	@echo '(!gc cc) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/c_driver_env.sbi")' > $@
	@cat src/driver/entries/c_driver_entry.scm >> $@

build/gc_c_driver_entry.s: build/gc_c_driver_entry_in.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling GC-Enabled C99 Driver Entrypoint (gc_c_driver_entry) ==="
	$(call COMPILE_SCM_TO_S,build/gc_c_driver_entry_in.scm,$@)

build/gc_c_driver_entry.o: build/gc_c_driver_entry.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

# 17 parallel GC-enabled compiler pass modules (shared by bin/proteus & bin/proteus-cc)
GC_COMPILER_PASS_OBJS = build/gc_compiler_base_core.o build/gc_compiler_base_proof.o build/gc_compiler_base_eval.o build/gc_compiler_base_runtime.o \
                        build/gc_frontend_expand_passes.o build/gc_frontend_desugar_passes.o build/gc_frontend_opt_passes.o \
                        build/gc_lir_passes.o build/gc_lir_ssa_passes.o build/gc_lir_peep_passes.o build/gc_lir_c99_opt_passes.o \
                        build/gc_backend_x86_codegen.o build/gc_backend_x86_peephole.o build/gc_backend_x86_elf.o \
                        build/gc_backend_aarch64_c.o build/gc_backend_wasm.o build/gc_backend_multi_tools.o

C_DRIVER_GC_OBJS = build/proteus_kernel_stdlib_gc.o \
                   $(GC_COMPILER_PASS_OBJS) \
                   build/gc_c99_vm.o \
                   build/gc_c99_parse_sema.o \
                   build/gc_c99_lower.o \
                   build/gc_c99_driver.o \
                   build/gc_c_driver_entry.o

bin/proteus-cc: $(if $(filter 1,$(PROTEUS_CC_GC)),$(C_DRIVER_GC_OBJS),$(C_DRIVER_OBJS))
	@mkdir -p bin build
	@echo "=== Statically Linking Native AOT C99 Compiler Driver ($@, PROTEUS_CC_GC=$(PROTEUS_CC_GC)) ==="
	$(call LINK_O_TO_BIN,$^,$@)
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
_UPDATE_LIB_PROFILE := $(shell mkdir -p build; cur=$$(cat build/proteus_lib_profile.mode 2>/dev/null || true); if [ "$$cur" != "$(PROTEUS_LIB_PROFILE)" ]; then printf '%s' "$(PROTEUS_LIB_PROFILE)" > build/proteus_lib_profile.mode; fi)

build/gen_proteus_large_keep.scm.stamp: build/proteus_lib_profile.mode src/driver/proteus_large_keep_template.scm
	@mkdir -p build
	@if [ "$(PROTEUS_LIB_PROFILE)" = "minimal" ]; then \
		printf '(define *proteus-large-static-embedded* #f)\n(define (proteus-large-static-keep-list) (quote ()))\n' > build/gen_proteus_large_keep.scm.tmp; \
	else \
		cp src/driver/proteus_large_keep_template.scm build/gen_proteus_large_keep.scm.tmp; \
	fi
	$(call UPDATE_FILE_IF_CHANGED,build/gen_proteus_large_keep.scm.tmp,build/gen_proteus_large_keep.scm)
	@touch $@

build/gen_proteus_large_keep.scm: build/gen_proteus_large_keep.scm.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/gen_proteus_net_registry.scm.stamp: $(PROTEUS_NET_SLDS) $(GEN_LIB_REGISTRY_DEP)
	@mkdir -p build
	$(GEN_LIB_REGISTRY_CMD) --mode=registry --output build/gen_proteus_net_registry.scm $(PROTEUS_NET_SLDS)
	@touch $@

build/gen_proteus_net_registry.scm: build/gen_proteus_net_registry.scm.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/gen_proteus_net_keep.scm.stamp: $(PROTEUS_NET_SLDS) $(GEN_LIB_REGISTRY_DEP) build/proteus_static_embed.mode
	@mkdir -p build
	$(GEN_LIB_REGISTRY_CMD) --mode=keep-fn --fn-name proteus-net-static-keep-list --flag-name '*proteus-net-static-embedded*' $(if $(filter 1,$(PROTEUS_STATIC_EMBED)),,--empty) --output build/gen_proteus_net_keep.scm $(PROTEUS_NET_SLDS)
	@touch $@

build/gen_proteus_net_keep.scm: build/gen_proteus_net_keep.scm.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/gen_proteus_workbench_registry.scm.stamp: $(PROTEUS_WORKBENCH_SLDS) $(GEN_LIB_REGISTRY_DEP)
	@mkdir -p build
	$(GEN_LIB_REGISTRY_CMD) --mode=registry --output build/gen_proteus_workbench_registry.scm $(PROTEUS_WORKBENCH_SLDS)
	@touch $@

build/gen_proteus_workbench_registry.scm: build/gen_proteus_workbench_registry.scm.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/gen_proteus_workbench_keep.scm.stamp: $(PROTEUS_WORKBENCH_SLDS) $(GEN_LIB_REGISTRY_DEP) build/proteus_static_embed.mode
	@mkdir -p build
	$(GEN_LIB_REGISTRY_CMD) --mode=keep-fn --fn-name proteus-workbench-static-keep-list --flag-name '*proteus-workbench-static-embedded*' $(if $(filter 1,$(PROTEUS_STATIC_EMBED)),,--empty) --output build/gen_proteus_workbench_keep.scm $(PROTEUS_WORKBENCH_SLDS)
	@touch $@

build/gen_proteus_workbench_keep.scm: build/gen_proteus_workbench_keep.scm.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

# --- Modular GC-Enabled Interpreter Build & Library Profiles (Issue #1184) ---
#   PROTEUS_LIB_PROFILE = minimal  : R7RS-small core + eval/gc/kernel_abi only
#   PROTEUS_LIB_PROFILE = standard : + INTERP_LARGE_LIBS (Net & Workbench external .sld)
#   PROTEUS_LIB_PROFILE = full     : + PROTEUS_NET_LIBS + PROTEUS_WORKBENCH_LIBS
INTERP_LARGE_GC_OBJ = $(if $(filter minimal,$(PROTEUS_LIB_PROFILE)),,build/interp_large_gc.o)
INTERP_NET_WB_GC_OBJ = $(if $(filter full,$(PROTEUS_LIB_PROFILE)),build/interp_net_wb_gc.o,)
INTERP_LARGE_SBI_DEP = $(if $(filter minimal,$(PROTEUS_LIB_PROFILE)),,build/meta/interp_large_env.sbi)
INTERP_NET_WB_SBI_DEP = $(if $(filter full,$(PROTEUS_LIB_PROFILE)),build/meta/interp_net_wb_env.sbi,)
INTERP_VM_BASE_SRCS = build/gen_proteus_large_keep.scm build/gen_proteus_net_keep.scm build/gen_proteus_workbench_keep.scm \
                      src/vm/bytecode_isa.scm src/vm/bytecode_compiler.scm src/vm/bytecode_vm.scm \
                      src/vm/ubc_cache.scm src/driver/cli_common.scm
INTERP_JIT_DRIVER_SRCS = src/vm/lir_interpreter.scm src/driver/cng_aot_stubs.scm \
                         src/driver/compile_and_go.scm src/driver/ucng_cache.scm \
                         src/driver/guide.scm src/driver/jit.scm

build/meta/interp_stdlib_env.sbi.stamp: $(INTERP_STD_CORE_LIBS) $(GEN_INTERP_SBI_DEP)
	@mkdir -p build/meta
	$(GEN_INTERP_SBI_CMD) --output build/meta/interp_stdlib_env.sbi.tmp $(INTERP_STD_CORE_LIBS)
	$(call UPDATE_FILE_IF_CHANGED,build/meta/interp_stdlib_env.sbi.tmp,build/meta/interp_stdlib_env.sbi)
	@touch $@

build/meta/interp_stdlib_env.sbi: build/meta/interp_stdlib_env.sbi.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/meta/interp_large_env.sbi.stamp: $(INTERP_LARGE_LIBS) src/driver/interpreter_pure_large_libs.scm src/driver/interpreter_large_libs.scm $(GEN_INTERP_SBI_DEP)
	@mkdir -p build/meta
	$(GEN_INTERP_SBI_CMD) --output build/meta/interp_large_env.sbi.tmp $(INTERP_LARGE_LIBS) src/driver/interpreter_pure_large_libs.scm src/driver/interpreter_large_libs.scm
	$(call UPDATE_FILE_IF_CHANGED,build/meta/interp_large_env.sbi.tmp,build/meta/interp_large_env.sbi)
	@touch $@

build/meta/interp_large_env.sbi: build/meta/interp_large_env.sbi.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/meta/interp_net_wb_env.sbi.stamp: $(PROTEUS_NET_LIBS) $(PROTEUS_WORKBENCH_LIBS) build/gen_proteus_net_registry.scm build/gen_proteus_workbench_registry.scm $(GEN_INTERP_SBI_DEP)
	@mkdir -p build/meta
	$(GEN_INTERP_SBI_CMD) --output build/meta/interp_net_wb_env.sbi.tmp $(PROTEUS_NET_LIBS) $(PROTEUS_WORKBENCH_LIBS) build/gen_proteus_net_registry.scm build/gen_proteus_workbench_registry.scm
	$(call UPDATE_FILE_IF_CHANGED,build/meta/interp_net_wb_env.sbi.tmp,build/meta/interp_net_wb_env.sbi)
	@touch $@

build/meta/interp_net_wb_env.sbi: build/meta/interp_net_wb_env.sbi.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/meta/interp_vm_env.sbi.stamp: $(INTERP_VM_BASE_SRCS) $(GEN_INTERP_SBI_DEP)
	@mkdir -p build/meta
	$(GEN_INTERP_SBI_CMD) --output build/meta/interp_vm_env.sbi.tmp $(INTERP_VM_BASE_SRCS)
	$(call UPDATE_FILE_IF_CHANGED,build/meta/interp_vm_env.sbi.tmp,build/meta/interp_vm_env.sbi)
	@touch $@

build/meta/interp_vm_env.sbi: build/meta/interp_vm_env.sbi.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/meta/interp_jit_env.sbi.stamp: build/meta/compiler_env.sbi build/meta/interp_stdlib_env.sbi build/meta/interp_vm_env.sbi $(INTERP_LARGE_SBI_DEP) $(INTERP_NET_WB_SBI_DEP) build/proteus_lib_profile.mode
	@mkdir -p build/meta
	@cat build/meta/compiler_env.sbi build/meta/interp_stdlib_env.sbi build/meta/interp_vm_env.sbi $(INTERP_LARGE_SBI_DEP) $(INTERP_NET_WB_SBI_DEP) > build/meta/interp_jit_env.sbi.tmp
	$(call UPDATE_FILE_IF_CHANGED,build/meta/interp_jit_env.sbi.tmp,build/meta/interp_jit_env.sbi)
	@touch $@

build/meta/interp_jit_env.sbi: build/meta/interp_jit_env.sbi.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

build/meta/interp_vm_main_env.sbi.stamp: build/meta/compiler_env.sbi build/meta/interp_stdlib_env.sbi build/meta/interp_vm_env.sbi $(INTERP_LARGE_SBI_DEP) $(INTERP_NET_WB_SBI_DEP) build/proteus_lib_profile.mode
	@mkdir -p build/meta
	@cat build/meta/compiler_env.sbi build/meta/interp_stdlib_env.sbi build/meta/interp_vm_env.sbi $(INTERP_LARGE_SBI_DEP) $(INTERP_NET_WB_SBI_DEP) > build/meta/interp_vm_main_env.sbi.tmp
	$(call UPDATE_FILE_IF_CHANGED,build/meta/interp_vm_main_env.sbi.tmp,build/meta/interp_vm_main_env.sbi)
	@touch $@

build/meta/interp_vm_main_env.sbi: build/meta/interp_vm_main_env.sbi.stamp
	@if [ ! -f $@ ]; then rm -f $< && $(MAKE) --no-print-directory $<; fi

# Shared macro: compile GC-enabled interpreter module with build/proteus-modular.
# When STRICT_COMPILER_DEP=0 and build/proteus-modular already exists, omit it from
# prerequisites so GNU Make does not rebuild build/proteus-modular as a side effect
# of order-only checking during make jit / vm / proteus-cc (Issue #1430).
INTERP_COMPILER_DEP := $(if $(filter 1,$(STRICT_COMPILER_DEP)),$(if $(wildcard build/proteus-modular),build/proteus-modular,$(if $(COMPILER_DEP),$(COMPILER_DEP),build/compiler.scm)),$(if $(wildcard build/proteus-modular),,$(if $(COMPILER_DEP),$(COMPILER_DEP),build/compiler.scm)))
define COMPILE_INTERP_GC_S
	@if [ -x build/proteus-modular ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular $(3) < $(1) > $(2); \
	elif [ -x build/scheme-stage2 ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/scheme-stage2 $(3) < $(1) > $(2); \
	elif [ -x "$(PROTEUS_BOOT)" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) $(3) < $(1) > $(2); \
	else \
		$(RUN_SCHEME) build/compiler.scm $(3) < $(1) > $(2); \
	fi
endef

build/interp_stdlib_gc_in.scm: $(INTERP_STD_CORE_LIBS)
	@mkdir -p build
	@echo '(!gc hybrid) (!module-name interp_stdlib) (!emit-host-exports #t) (!disable-pass pass-synapse-inject-safepoints)' > $@
	@cat $(INTERP_STD_CORE_LIBS) >> $@

build/interp_stdlib_gc.s: build/interp_stdlib_gc_in.scm $(COMPILER_DEP_PIPE) $(INTERP_COMPILER_DEP)
	@echo "=== [Interp GC] Compiling interp_stdlib_gc ==="
	$(call COMPILE_INTERP_GC_S,$<,$@)

build/interp_stdlib_gc.o: build/interp_stdlib_gc.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/interp_large_gc_in.scm: $(INTERP_LARGE_LIBS) src/driver/interpreter_pure_large_libs.scm src/driver/interpreter_large_libs.scm lib/core/stdlib_macros.scm build/meta/compiler_env.sbi build/meta/interp_stdlib_env.sbi
	@mkdir -p build
	@echo '(!gc hybrid) (!module-name interp_large) (!emit-host-exports #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi") (!import-sbi "build/meta/interp_stdlib_env.sbi")' > $@
	@cat lib/core/stdlib_macros.scm $(INTERP_LARGE_LIBS) src/driver/interpreter_pure_large_libs.scm src/driver/interpreter_large_libs.scm >> $@

build/interp_large_gc.s: build/interp_large_gc_in.scm $(COMPILER_DEP_PIPE) $(INTERP_COMPILER_DEP)
	@echo "=== [Interp GC] Compiling interp_large_gc ==="
	$(call COMPILE_INTERP_GC_S,$<,$@)

build/interp_large_gc.o: build/interp_large_gc.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/interp_net_wb_gc_in.scm: $(PROTEUS_NET_LIBS) $(PROTEUS_WORKBENCH_LIBS) build/gen_proteus_net_registry.scm build/gen_proteus_workbench_registry.scm build/meta/compiler_env.sbi build/meta/interp_stdlib_env.sbi build/meta/interp_large_env.sbi
	@mkdir -p build
	@echo '(!gc hybrid) (!module-name interp_net_wb) (!emit-host-exports #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi") (!import-sbi "build/meta/interp_stdlib_env.sbi") (!import-sbi "build/meta/interp_large_env.sbi")' > $@
	@cat $(PROTEUS_NET_LIBS) $(PROTEUS_WORKBENCH_LIBS) build/gen_proteus_net_registry.scm build/gen_proteus_workbench_registry.scm >> $@

build/interp_net_wb_gc.s: build/interp_net_wb_gc_in.scm $(COMPILER_DEP_PIPE) $(INTERP_COMPILER_DEP)
	@echo "=== [Interp GC] Compiling interp_net_wb_gc ==="
	$(call COMPILE_INTERP_GC_S,$<,$@)

build/interp_net_wb_gc.o: build/interp_net_wb_gc.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/interp_vm_gc_in.scm: $(INTERP_VM_BASE_SRCS) build/meta/compiler_env.sbi build/meta/interp_stdlib_env.sbi $(INTERP_LARGE_SBI_DEP) $(INTERP_NET_WB_SBI_DEP) build/proteus_lib_profile.mode
	@mkdir -p build
	@echo '(!gc hybrid) (!module-name interp_vm) (!emit-host-exports #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi") (!import-sbi "build/meta/interp_stdlib_env.sbi")' > $@
	@if [ -n "$(INTERP_LARGE_SBI_DEP)" ]; then echo '(!import-sbi "build/meta/interp_large_env.sbi")' >> $@; fi
	@if [ -n "$(INTERP_NET_WB_SBI_DEP)" ]; then echo '(!import-sbi "build/meta/interp_net_wb_env.sbi")' >> $@; fi
	@cat $(INTERP_VM_BASE_SRCS) >> $@

build/interp_vm_gc.s: build/interp_vm_gc_in.scm $(COMPILER_DEP_PIPE) $(INTERP_COMPILER_DEP)
	@echo "=== [Interp GC] Compiling interp_vm_gc ==="
	$(call COMPILE_INTERP_GC_S,$<,$@)

build/interp_vm_gc.o: build/interp_vm_gc.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/interp_vm_main_gc_in.scm: src/driver/vm_main.scm build/meta/interp_vm_main_env.sbi
	@mkdir -p build
	@echo '(!gc hybrid) (!allow-extern #t) (!emit-host-exports #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/interp_vm_main_env.sbi")' > $@
	@cat src/driver/vm_main.scm >> $@

build/interp_vm_main_gc.s: build/interp_vm_main_gc_in.scm $(COMPILER_DEP_PIPE) $(INTERP_COMPILER_DEP)
	@echo "=== [Interp GC] Compiling interp_vm_main_gc ==="
	$(call COMPILE_INTERP_GC_S,$<,$@,--allow-extern)

build/interp_vm_main_gc.o: build/interp_vm_main_gc.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

# 13 parallel GC-enabled compiler pass modules for bin/proteus (defined above for bin/proteus-cc)

define DEFINE_GC_PASS_MOD
build/gc_$(1)_in.scm: $$($(2)) build/meta/compiler_env.sbi build/meta/interp_stdlib_env.sbi
	@mkdir -p build
	@echo '(!gc hybrid) (!module-name gc_$(1)) $(3) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/compiler_env.sbi") (!import-sbi "build/meta/interp_stdlib_env.sbi")' > $$@
	@cat $$($(2)) >> $$@

build/gc_$(1).s: build/gc_$(1)_in.scm $(COMPILER_DEP_PIPE) $(INTERP_COMPILER_DEP)
	@echo "=== [Interp GC] Compiling gc_$(1) ==="
	$$(call COMPILE_INTERP_GC_S,$$<,$$@)

build/gc_$(1).o: build/gc_$(1).s
	$$(call ASSEMBLE_S_TO_O,$$<,$$@)
endef

$(eval $(call DEFINE_GC_PASS_MOD,compiler_base_core,COMPILER_BASE_CORE,(!emit-host-exports #t)))
$(eval $(call DEFINE_GC_PASS_MOD,compiler_base_proof,COMPILER_BASE_PROOF))
$(eval $(call DEFINE_GC_PASS_MOD,compiler_base_eval,COMPILER_BASE_EVAL))
$(eval $(call DEFINE_GC_PASS_MOD,compiler_base_runtime,COMPILER_BASE_RUNTIME))
$(eval $(call DEFINE_GC_PASS_MOD,frontend_expand_passes,FRONTEND_EXPAND_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,frontend_desugar_passes,FRONTEND_DESUGAR_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,frontend_opt_passes,FRONTEND_OPT_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,lir_passes,LIR_CORE_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,lir_ssa_passes,LIR_SSA_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,lir_peep_passes,LIR_PEEP_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,lir_c99_opt_passes,LIR_C99_OPT_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,backend_x86_codegen,BACKEND_X86_CODEGEN_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,backend_x86_peephole,BACKEND_X86_PEEPHOLE_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,backend_x86_elf,BACKEND_X86_ELF_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,backend_aarch64_c,BACKEND_AARCH64_C_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,backend_wasm,BACKEND_WASM_PASSES))
$(eval $(call DEFINE_GC_PASS_MOD,backend_multi_tools,BACKEND_MULTI_TOOLS_PASSES))

build/interp_jit_driver_gc_in.scm: $(INTERP_JIT_DRIVER_SRCS) build/meta/interp_jit_env.sbi
	@mkdir -p build
	@echo '(!gc hybrid) (!allow-extern #t) (!emit-host-exports #t) (!disable-pass pass-synapse-inject-safepoints) (!import-sbi "build/meta/interp_jit_env.sbi")' > $@
	@cat $(INTERP_JIT_DRIVER_SRCS) >> $@

build/interp_jit_driver_gc.s: build/interp_jit_driver_gc_in.scm $(COMPILER_DEP_PIPE) $(INTERP_COMPILER_DEP)
	@echo "=== [Interp GC] Compiling interp_jit_driver_gc ==="
	$(call COMPILE_INTERP_GC_S,$<,$@,--allow-extern)

build/interp_jit_driver_gc.o: build/interp_jit_driver_gc.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

# --- Unified Native Runtime Binary: bin/proteus & bin/proteus-cng alias (#1028 / #1184) ---
bin/proteus: build/interp_stdlib_gc.o $(INTERP_LARGE_GC_OBJ) $(INTERP_NET_WB_GC_OBJ) build/interp_vm_gc.o $(GC_COMPILER_PASS_OBJS) build/interp_jit_driver_gc.o
	@mkdir -p bin
	$(call LINK_O_TO_BIN,$^,$@)
	@echo "Successfully linked modular unified native runtime binary (profile=$(PROTEUS_LIB_PROFILE)): $@"

jit: bin/proteus

# --- Compile-and-Go Alias Symlink: bin/proteus-cng -> bin/proteus (Issues #1013 / #1023 / #1028) ---
bin/proteus-cng: bin/proteus
	@mkdir -p bin
	ln -sf proteus $@
	@echo "Linked unified native runtime alias: $@ -> proteus"

cng: bin/proteus-cng

# --- Standalone AOT Fast Bytecode VM Binary: bin/proteus-vm (Issue #1014 / #1184) ---
bin/proteus-vm: build/interp_stdlib_gc.o $(INTERP_LARGE_GC_OBJ) $(INTERP_NET_WB_GC_OBJ) build/interp_vm_gc.o build/interp_vm_main_gc.o
	@mkdir -p bin
	$(call LINK_O_TO_BIN,$^,$@)
	@echo "Successfully linked modular standalone proteus-vm binary (profile=$(PROTEUS_LIB_PROFILE)): $@"

vm: bin/proteus-vm

# --- Standalone Wasm32 Bytecode VM (Issue #1194, PROTEUS_LIB_PROFILE=wasm-minimal) ---
build/proteus_vm_wasm_in.scm: $(WASM_VM_SRCS)
	@mkdir -p build
	@echo '(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints)' > $@
	@cat $(WASM_VM_SRCS) >> $@

build/proteus_vm.wasm.o: build/proteus_vm_wasm_in.scm bin/proteus
	@mkdir -p build
	@echo "=== [Wasm VM] Compiling build/proteus_vm.wasm.o (profile=wasm-minimal, zero-toolchain native Wasm32) ==="
	PATH=/nonexistent ./bin/proteus build --target=wasm-js-obj -o $@ $<

build/proteus-vm.wasm: build/proteus_vm.wasm.o bin/proteus
	@mkdir -p build
	@echo "=== [Wasm VM] Linking build/proteus-vm.wasm (--wasm-ld --gc-sections) ==="
	PATH=/nonexistent ./bin/proteus --wasm-ld --gc-sections $< -o $@

wasm-vm: build/proteus-vm.wasm

# --- Standalone Wasm32 Virtual-Loopback Net VM (Issue #1238, delayed-load proteus-net-vm.wasm) ---
build/proteus_net_vm_wasm_in.scm: $(WASM_NET_VM_SRCS)
	@mkdir -p build
	@echo '(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints)' > $@
	@cat $(WASM_NET_VM_SRCS) >> $@

build/proteus_net_vm.wasm.o: build/proteus_net_vm_wasm_in.scm bin/proteus
	@mkdir -p build
	@echo "=== [Wasm Net VM] Compiling build/proteus_net_vm.wasm.o (zero-toolchain native Wasm32) ==="
	PATH=/nonexistent ./bin/proteus build --target=wasm-js-obj -o $@ $<

build/proteus-net-vm.wasm: build/proteus_net_vm.wasm.o bin/proteus
	@mkdir -p build
	@echo "=== [Wasm Net VM] Linking build/proteus-net-vm.wasm (--wasm-ld --gc-sections) ==="
	PATH=/nonexistent ./bin/proteus --wasm-ld --gc-sections $< -o $@

wasm-net-vm: build/proteus-net-vm.wasm

# --- Standalone Wasm32 Slim Compiler + Direct Cogen (Issue #1195 / #1196 / #1198 / #1201, PROTEUS_LIB_PROFILE=wasm-compiler) ---
build/proteus_compiler_wasm_in.scm: $(WASM_COMPILER_SRCS) build/wasm_stdlib_macros.scm build/proteus_stdlib_wasm_obj.scm
	@mkdir -p build
	@echo '(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints)' > $@
	@cat $(WASM_COMPILER_SRCS) >> $@

build/proteus_compiler.wasm.o: build/proteus_compiler_wasm_in.scm bin/proteus
	@mkdir -p build
	@echo "=== [Wasm Compiler] Compiling build/proteus_compiler.wasm.o (profile=wasm-compiler, zero-toolchain native Wasm32) ==="
	PATH=/nonexistent ./bin/proteus build --target=wasm-js-obj -o $@ $<

build/proteus-compiler.wasm: build/proteus_compiler.wasm.o bin/proteus
	@mkdir -p build
	@echo "=== [Wasm Compiler] Linking build/proteus-compiler.wasm (--wasm-ld --gc-sections) ==="
	PATH=/nonexistent ./bin/proteus --wasm-ld --gc-sections $< -o $@

wasm-compiler: build/proteus-compiler.wasm

# --- Standalone Wasm32 Multi-Target Codegen Preview (Issue #1236, lazy-loaded proteus-codegen-preview.wasm) ---
build/proteus_codegen_preview_wasm_in.scm: $(WASM_CODEGEN_PREVIEW_SRCS) build/wasm_stdlib_macros.scm build/wasm_preview_stdlib_bundle.scm
	@mkdir -p build
	@echo '(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints)' > $@
	@cat $(WASM_CODEGEN_PREVIEW_SRCS) >> $@

build/proteus_codegen_preview.wasm.o: build/proteus_codegen_preview_wasm_in.scm bin/proteus
	@mkdir -p build
	@echo "=== [Wasm Codegen Preview] Compiling build/proteus_codegen_preview.wasm.o (zero-toolchain native Wasm32) ==="
	PATH=/nonexistent ./bin/proteus build --target=wasm-js-obj -o $@ $<

build/proteus-codegen-preview.wasm: build/proteus_codegen_preview.wasm.o bin/proteus
	@mkdir -p build
	@echo "=== [Wasm Codegen Preview] Linking build/proteus-codegen-preview.wasm (--wasm-ld --gc-sections) ==="
	PATH=/nonexistent ./bin/proteus --wasm-ld --gc-sections $< -o $@

wasm-codegen-preview: build/proteus-codegen-preview.wasm

# --- Standalone Wasm32 C99 Compiler & Checked LIR VM (Issue #1237, lazy-loaded proteus-cc.wasm) ---
build/proteus_cc_wasm_in.scm: $(WASM_CC_SRCS) build/c99_grammar_embedded.scm
	@mkdir -p build
	@echo '(!gc hybrid) (!disable-pass pass-synapse-inject-safepoints)' > $@
	@cat $(filter-out src/driver/wasm_cc_main.scm,$(WASM_CC_SRCS)) build/c99_grammar_embedded.scm src/driver/wasm_cc_main.scm >> $@

build/proteus_cc.wasm.o: build/proteus_cc_wasm_in.scm bin/proteus
	@mkdir -p build
	@echo "=== [Wasm C99] Compiling build/proteus_cc.wasm.o (zero-toolchain native Wasm32) ==="
	PATH=/nonexistent ./bin/proteus build --target=wasm-js-obj -o $@ $<

build/proteus-cc.wasm: build/proteus_cc.wasm.o bin/proteus
	@mkdir -p build
	@echo "=== [Wasm C99] Linking build/proteus-cc.wasm (--wasm-ld --gc-sections) ==="
	PATH=/nonexistent ./bin/proteus --wasm-ld --gc-sections $< -o $@

wasm-cc: build/proteus-cc.wasm

# --- Standalone AOT S-Expression Linter Binary: build/lint_sexpr (Issue #1109) ---
build/lint_sexpr_input.scm: lib/core/stdlib_macros.scm scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm
	@mkdir -p build
	@echo "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat $^ >> $@

build/lint_sexpr.s: build/lint_sexpr_input.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT S-Expression Linter (build/lint_sexpr) ==="
	$(call COMPILE_SCM_TO_S,build/lint_sexpr_input.scm,$@)

build/lint_sexpr.o: build/lint_sexpr.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/lint_sexpr: build/lint_sexpr.o build/proteus_kernel_stdlib_gc.o
	$(call LINK_O_TO_BIN,$^,$@)

# --- Standalone AOT Build Helper Binaries (Zero-Gauche Clean Build, Issue #1399) ---
build/gen_lib_registry_input.scm: lib/core/stdlib_macros.scm scripts/gen_lib_registry_core.scm scripts/gen_lib_registry.scm
	@mkdir -p build
	@echo "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat $^ >> $@

build/gen_lib_registry.s: build/gen_lib_registry_input.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Library Registry Generator (build/gen_lib_registry) ==="
	$(call COMPILE_SCM_TO_S,build/gen_lib_registry_input.scm,$@)

build/gen_lib_registry.o: build/gen_lib_registry.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/gen_lib_registry: build/gen_lib_registry.o build/proteus_kernel_stdlib_gc.o
	$(call LINK_O_TO_BIN,$^,$@)

# --- Standalone AOT Stdlib Bundle Generator Binary: build/gen_stdlib_bundle (Issue #1412) ---
build/gen_stdlib_bundle_input.scm: lib/core/stdlib_macros.scm scripts/gen_stdlib_bundle_core.scm scripts/gen_stdlib_bundle.scm
	@mkdir -p build
	@echo "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat $^ >> $@

build/gen_stdlib_bundle.s: build/gen_stdlib_bundle_input.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Stdlib Bundle Generator (build/gen_stdlib_bundle) ==="
	$(call COMPILE_SCM_TO_S,build/gen_stdlib_bundle_input.scm,$@)

build/gen_stdlib_bundle.o: build/gen_stdlib_bundle.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/gen_stdlib_bundle: build/gen_stdlib_bundle.o build/proteus_kernel_stdlib_gc.o
	$(call LINK_O_TO_BIN,$^,$@)

build/gen_interp_sbi_input.scm: lib/core/stdlib_macros.scm scripts/gen_interp_sbi.scm
	@mkdir -p build
	@echo "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat $^ >> $@

build/gen_interp_sbi.s: build/gen_interp_sbi_input.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Interpreter SBI Generator (build/gen_interp_sbi) ==="
	$(call COMPILE_SCM_TO_S,build/gen_interp_sbi_input.scm,$@)

build/gen_interp_sbi.o: build/gen_interp_sbi.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/gen_interp_sbi: build/gen_interp_sbi.o build/proteus_kernel_stdlib_gc.o
	$(call LINK_O_TO_BIN,$^,$@)

# --- Standalone AOT Static Module Header Export Checker Binary: build/verify_module_headers (Issue #1310) ---
build/verify_module_headers_input.scm: lib/core/stdlib_macros.scm scripts/verify_module_headers_core.scm scripts/verify_module_headers.scm
	@mkdir -p build
	@echo "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat $^ >> $@

build/verify_module_headers.s: build/verify_module_headers_input.scm $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Static Module Header Export Checker (build/verify_module_headers) ==="
	$(call COMPILE_SCM_TO_S,build/verify_module_headers_input.scm,$@)

build/verify_module_headers.o: build/verify_module_headers.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/verify_module_headers: build/verify_module_headers.o build/proteus_kernel_stdlib_gc.o
	$(call LINK_O_TO_BIN,$^,$@)

# Declarative module manifest generated directly from mk/sources.mk (Issue #1310)
build/meta/module_manifest.scm: mk/sources.mk mk/build.mk
	@mkdir -p build/meta
	@{ \
		echo '(module-manifest'; \
		echo '  (headers'; \
		echo '    ("src/core/module_header.scm" compiler)'; \
		echo '    ("src/core/c_driver_module_header.scm" c99))'; \
		printf '  (stdlib\n    ('; \
		for f in $(PROTEUS_KERNEL_LIBS) $(PROTEUS_RUNTIME_LIBS); do printf '"%s" ' "$$f"; done; \
		echo '))'; \
		echo '  (groups'; \
		echo '    (compiler'; \
		printf '      (module compiler_base_core ('; for f in $(COMPILER_BASE_CORE); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module compiler_base_proof ('; for f in $(COMPILER_BASE_PROOF); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module compiler_base_eval ('; for f in $(COMPILER_BASE_EVAL); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module compiler_base_runtime ('; for f in $(COMPILER_BASE_RUNTIME); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module frontend_expand_passes ('; for f in $(FRONTEND_EXPAND_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module frontend_desugar_passes ('; for f in $(FRONTEND_DESUGAR_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module frontend_opt_passes ('; for f in $(FRONTEND_OPT_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module lir_passes ('; for f in $(LIR_CORE_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module lir_ssa_passes ('; for f in $(LIR_SSA_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module lir_peep_passes ('; for f in $(LIR_PEEP_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module lir_c99_opt_passes ('; for f in $(LIR_C99_OPT_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module backend_x86_codegen ('; for f in $(BACKEND_X86_CODEGEN_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module backend_x86_peephole ('; for f in $(BACKEND_X86_PEEPHOLE_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module backend_x86_elf ('; for f in $(BACKEND_X86_ELF_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module backend_aarch64_c ('; for f in $(BACKEND_AARCH64_C_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module backend_wasm ('; for f in $(BACKEND_WASM_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module backend_multi_tools ('; for f in $(BACKEND_MULTI_TOOLS_PASSES); do printf '"%s" ' "$$f"; done; echo '))'; \
		echo '      (module compiler_driver ("src/driver/driver.scm")))'; \
		echo '    (c99'; \
		echo '      (module c99_vm ("src/vm/lir_interpreter.scm" "src/axiom/equiv/prefilter.scm"))'; \
		printf '      (module c99_parse_sema ('; for f in $(C99_PARSE_SEMA_SOURCES) build/c99_grammar_embedded.scm; do printf '"%s" ' "$$f"; done; echo '))'; \
		printf '      (module c99_lower ('; for f in $(C99_LOWER_SOURCES); do printf '"%s" ' "$$f"; done; echo '))'; \
		echo '      (module c99_driver ("src/driver/c_driver.scm"))'; \
		echo '      (module c_driver_entry ("src/driver/entries/c_driver_entry.scm")))))'; \
	} > $@

# --- Standalone AOT R7RS Traceability Verifier Binary: build/verify_r7rs_traceability (Issue #1110) ---
build/verify_r7rs_traceability_input.scm: scripts/verify_r7rs_traceability_core.scm scripts/verify_r7rs_traceability.scm
	@mkdir -p build
	@cat $^ > $@

build/verify_r7rs_traceability: build/verify_r7rs_traceability_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT R7RS Traceability Verifier (build/verify_r7rs_traceability) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/verify_r7rs_traceability" >&2; exit 1; \
	fi

# --- Standalone AOT Markdown Link Auditor: build/verify_markdown_links (Issue #1413) ---
build/verify_markdown_links_input.scm: scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm
	@mkdir -p build
	@cat $^ > $@

build/verify_markdown_links: build/verify_markdown_links_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Markdown Link Auditor (build/verify_markdown_links) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/verify_markdown_links" >&2; exit 1; \
	fi

# --- Standalone AOT Playground R7RS Sample Generator: build/gen_playground_r7rs_samples (Issue #1413) ---
build/gen_playground_r7rs_samples_input.scm: scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/gen_playground_r7rs_samples.scm
	@mkdir -p build
	@printf '%s\n' '(import (scheme base) (scheme file) (scheme write) (scheme process-context))' > $@
	@cat $^ >> $@

build/gen_playground_r7rs_samples: build/gen_playground_r7rs_samples_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Playground R7RS Sample Generator (build/gen_playground_r7rs_samples) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/gen_playground_r7rs_samples" >&2; exit 1; \
	fi

# --- Standalone AOT Public Claims Verifier: build/verify_public_claims (Issue #1413) ---
build/verify_public_claims_input.scm: lib/core/json.scm scripts/verify_sha256_core.scm scripts/verify_public_claims_core.scm scripts/verify_public_claims.scm
	@mkdir -p build
	@printf '%s\n' '(!disable-pass pass-synapse-inject-safepoints)' '(import (scheme base) (scheme file) (scheme write) (scheme process-context) (proteus process))' > $@
	@cat $^ >> $@

build/verify_public_claims: build/verify_public_claims_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Public Claims Verifier (build/verify_public_claims) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/verify_public_claims" >&2; exit 1; \
	fi

# --- Standalone AOT Pages Static Security Verifier: build/verify_pages_site (Issue #1413) ---
build/verify_pages_site_input.scm: lib/core/json.scm scripts/verify_sha256_core.scm scripts/gen_playground_r7rs_samples_core.scm scripts/verify_pages_site_core.scm scripts/verify_pages_site.scm
	@mkdir -p build
	@printf '%s\n' '(!disable-pass pass-synapse-inject-safepoints)' '(import (scheme base) (scheme file) (scheme write) (scheme process-context) (srfi 170) (proteus process))' > $@
	@cat $^ >> $@

build/verify_pages_site: build/verify_pages_site_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Pages Static Security Verifier (build/verify_pages_site) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/verify_pages_site" >&2; exit 1; \
	fi

# --- Standalone AOT Wasm Stubs Parity Verifier: build/verify_wasm_stubs_parity (Issue #1413) ---
build/verify_wasm_stubs_parity_input.scm: scripts/verify_wasm_stubs_parity_core.scm scripts/verify_wasm_stubs_parity.scm
	@mkdir -p build
	@printf '%s\n' '(!disable-pass pass-synapse-inject-safepoints)' > $@
	@cat $^ >> $@

build/verify_wasm_stubs_parity: build/verify_wasm_stubs_parity_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Wasm Stubs Parity Verifier (build/verify_wasm_stubs_parity) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/verify_wasm_stubs_parity" >&2; exit 1; \
	fi

# --- Standalone AOT Backend Opcode Conformance Verifier: build/verify_backend_opcode_conformance (Issue #1413) ---
build/verify_backend_opcode_conformance_input.scm: scripts/verify_backend_opcode_conformance_core.scm scripts/verify_backend_opcode_conformance.scm
	@mkdir -p build
	@cat $^ > $@

build/verify_backend_opcode_conformance: build/verify_backend_opcode_conformance_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Backend Opcode Conformance Verifier (build/verify_backend_opcode_conformance) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/verify_backend_opcode_conformance" >&2; exit 1; \
	fi

# --- Standalone AOT Symbol Hash Collision Auditor: build/verify_symtab_collisions (Issue #1413) ---
build/verify_symtab_collisions_input.scm: scripts/verify_symtab_collisions_core.scm scripts/verify_symtab_collisions.scm
	@mkdir -p build
	@cat $^ > $@

build/verify_symtab_collisions: build/verify_symtab_collisions_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Symbol Hash Collision Auditor (build/verify_symtab_collisions) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/verify_symtab_collisions" >&2; exit 1; \
	fi

# --- Standalone AOT Pure-Scheme Build Orchestrator: build/proteus-build (Issue #1419) ---
build/proteus-build_input.scm: scripts/verify_sha256_core.scm scripts/proteus_build_core.scm scripts/proteus_build.scm
	@mkdir -p build
	@printf '%s\n' '(import (scheme base) (scheme file) (scheme write) (scheme read) (scheme char) (scheme process-context) (srfi 170) (proteus process))' > $@
	@cat $^ >> $@

build/proteus-build: build/proteus-build_input.scm build/proteus_stdlib_gc.o $(COMPILER_DEP_PIPE) $(COMPILER_DEP)
	@mkdir -p build
	@echo "=== Compiling AOT Pure-Scheme Build Orchestrator (build/proteus-build) ==="
	@if [ "$(HOST_NATIVE_X86_64)" = "1" ] && [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --target=elf -o $@ $<; \
	elif [ -x "build/proteus-modular" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/proteus-modular --target=elf -o $@ $<; \
	else \
		echo "ERROR: native compiler binary required for build/proteus-build" >&2; exit 1; \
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
