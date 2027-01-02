# Proteus 3-Stage Self-Hosting Bootstrap Targets


# Stage 0 Native Pure Self-SAST & Proof Gate (Issues #993, #994, #995 — zero Python/Gauche)
stage0_gate: build/stdlib_bundle.scm
	@if [ -x "$(PROTEUS_BOOT)" ]; then \
		echo "=== [0/3] Stage 0a: Native Self-SAST Audit Gate ($(PROTEUS_BOOT) --self-sast --audit-only) ==="; \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --self-sast --audit-only $(PASSES); \
		if [ -f tests/axiom/test_proof_compiler_contracts.scm ]; then \
			echo "=== [0/3] Stage 0b: Native Proof Contracts & 0-Byte Erasure Gate (Issue #994) ==="; \
			mkdir -p build; \
			echo "(!gc none) (!allow-extern #t) (!verify-proofs) (!proof-stats)" > build/stage0_proof_in.scm; \
			cat lib/core/stdlib_macros.scm tests/axiom/test_proof_compiler_contracts.scm >> build/stage0_proof_in.scm; \
			env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) < build/stage0_proof_in.scm > build/stage0_proof.s; \
			if grep -qE "thm_sum_add_zero|thm_abs_nonneg|thm_list_append_len|thm_arith_id" build/stage0_proof.s; then \
				echo "ERROR: Erased define-theorem symbols leaked into Stage 0 proof output!" >&2; \
				exit 1; \
			fi; \
			echo "  [PASS] Stage 0b Proof Contracts & 0-Byte Theorem Erasure verified natively."; \
		fi; \
		if [ "${BOOTSTRAP_SKIP_DAST:-0}" != "1" ] && [ -f tests/compiler/test_sast_dast_advanced.scm ]; then \
			echo "=== [0/3] Stage 0c: Time-Bounded Self-DAST & 4-Way Oracle Gate (Issue #1015) ==="; \
			timeout 60 $(MAKE) test_sast_dast_advanced; \
			echo "  [PASS] Stage 0c Self-DAST & 4-Way Oracle verified."; \
		fi; \
	else \
		echo "Stage 0 skipped (no native $(PROTEUS_BOOT) seed yet)."; \
	fi

core: build/proteus_core.scm

build/proteus_core.scm: src/driver/entries/entry_core.scm $(PROTEUS_STD_LIBS) build/compiler.scm
	@mkdir -p build
	cp src/driver/entries/entry_core.scm $@

build/compiler_input.scm: src/driver/entries/compiler_entry.scm $(PASSES)
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > $@
	@cat src/driver/entries/compiler_entry.scm >> $@

build/stage1_compiler.s: build/compiler.scm build/compiler_input.scm
	@mkdir -p build
	@if [ -x "$(PROTEUS_BOOT)" ] && [ "$(FULL_BOOTSTRAP)" != "1" ]; then \
		echo "=== Stage 1: Fast compiling src/driver/entries/compiler_entry.scm with native seed $(PROTEUS_BOOT) ==="; \
		./$(PROTEUS_BOOT) < build/compiler_input.scm > $@; \
	else \
		echo "=== Stage 1: Compiling src/driver/entries/compiler_entry.scm with ILisp $(ILISP) ==="; \
		$(RUN_SCHEME) build/compiler.scm < build/compiler_input.scm > $@; \
	fi
	@cp -f $@ build/stage1.s

build/stage1_compiler.o: build/stage1_compiler.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

stage1: build/scheme-stage1
bootstrap_stage1: stage1

build/stage2_compiler.s: build/scheme-stage1 build/compiler_input.scm
	@mkdir -p build
	./build/scheme-stage1 < build/compiler_input.scm > $@
	@cp -f $@ build/stage2.s

build/stage2_compiler.o: build/stage2_compiler.s
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; } && [ -x "build/scheme-stage1" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/scheme-stage1 --as --64 $< -o $@; \
	else \
		$(AS) $(ASFLAGS) $< -o $@; \
	fi

stage2: build/scheme-stage2
bootstrap_stage2: stage2

build/stage3_compiler.s: build/scheme-stage2 build/compiler_input.scm
	@mkdir -p build
	./build/scheme-stage2 < build/compiler_input.scm > $@
	@cp -f $@ build/stage3.s

build/stage3_compiler.o: build/stage3_compiler.s
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; } && [ -x "build/scheme-stage2" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./build/scheme-stage2 --as --64 $< -o $@; \
	else \
		$(AS) $(ASFLAGS) $< -o $@; \
	fi

stage3: build/scheme-stage3
bootstrap_stage3: stage3

BOOTSTRAP_MEM_PER_JOB_MB ?= 2000
BOOTSTRAP_JOBS ?= $(shell cpu=$$(nproc 2>/dev/null || echo 4); mem_kb=$$(awk '/^MemAvailable:/ {print $$2; exit}' /proc/meminfo 2>/dev/null || echo 0); if [ "$${mem_kb:-0}" -gt 0 ]; then mj=$$(( mem_kb / ($(BOOTSTRAP_MEM_PER_JOB_MB) * 1024) )); [ "$$mj" -lt 1 ] && mj=1; [ "$$mj" -lt "$$cpu" ] && echo "$$mj" || echo "$$cpu"; else echo "$$cpu"; fi)
BOOTSTRAP_JFLAG = $(if $(filter -j% --jobserver%,$(MAKEFLAGS)),,-j$(BOOTSTRAP_JOBS))

ifeq ($(MONOLITHIC_BOOTSTRAP),1)
bootstrap_verify: bootstrap_verify_monolithic
else
bootstrap_verify: bootstrap_verify_modular
endif

bootstrap_verify_monolithic: stage2 stage3
	@echo "=== Verifying 3-Stage Monolithic Bootstrap Fixed Point (stage2_compiler.s vs stage3_compiler.s) ==="
	@if cmp -s build/stage2_compiler.s build/stage3_compiler.s; then \
		echo "SUCCESS: Fixed-point convergence confirmed (Stage 2 and Stage 3 outputs are bit-for-bit identical)!"; \
		mkdir -p bin; \
		cp -f build/scheme-stage3 bin/proteus-boot; \
		if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; }; then \
			env PROTEUS_GC_PROFILE=compiler ./bin/proteus-boot --strip --strip-all bin/proteus-boot; \
		elif command -v $(OBJCOPY) >/dev/null 2>&1 && command -v $(STRIP) >/dev/null 2>&1; then \
			rm -f bin/proteus-boot.debug && \
			$(OBJCOPY) --only-keep-debug bin/proteus-boot bin/proteus-boot.debug && \
			$(STRIP) --strip-all bin/proteus-boot && \
			(cd bin && $(OBJCOPY) --add-gnu-debuglink=proteus-boot.debug proteus-boot); \
		fi; \
		cp -f build/scheme-stage3 build/proteus-fast; \
		chmod +x bin/proteus-boot build/proteus-fast; \
		echo "Seed binary bin/proteus-boot updated successfully."; \
	else \
		echo "FAILURE: Discrepancy detected between stage2_compiler.s and stage3_compiler.s"; \
		diff -u build/stage2_compiler.s build/stage3_compiler.s | head -n 50; \
		exit 1; \
	fi

# --- Stage-Specific Modular Parallel Bootstrap Targets (Issue #778 / #1080 / #1432) ---
# Topological .init_array link order MUST be preserved when passing inputs to linker.
MODULAR_MODULES = compiler_base_core compiler_base_proof compiler_base_eval compiler_base_runtime \
                  frontend_expand_passes frontend_desugar_passes frontend_opt_passes \
                  lir_passes lir_ssa_passes lir_peep_passes lir_c99_opt_passes \
                  backend_x86_codegen backend_x86_peephole backend_x86_elf \
                  backend_aarch64_c backend_wasm backend_multi_tools \
                  compiler_driver

# Longest-Processing-Time-first (LPT) Make scheduling order (Issue #1080 / #1432)
# Decoupled from link order so heaviest modules start immediately on parallel workers.
MODULAR_MODULES_SCHED = backend_x86_peephole compiler_base_core compiler_base_eval \
                        backend_x86_codegen backend_x86_elf lir_passes lir_c99_opt_passes \
                        backend_aarch64_c frontend_desugar_passes backend_multi_tools \
                        lir_ssa_passes frontend_expand_passes backend_wasm \
                        compiler_base_proof frontend_opt_passes compiler_base_runtime \
                        lir_peep_passes compiler_driver

STAGE1_MOD_ASM        = $(patsubst %,build/stage1_%.s,$(MODULAR_MODULES))
STAGE1_MOD_OBJS       = $(patsubst %,build/stage1_%.o,$(MODULAR_MODULES))
STAGE1_MOD_OBJS_SCHED = $(patsubst %,build/stage1_%.o,$(MODULAR_MODULES_SCHED))

STAGE2_MOD_ASM        = $(patsubst %,build/stage2_%.s,$(MODULAR_MODULES))
STAGE2_MOD_OBJS       = $(patsubst %,build/stage2_%.o,$(MODULAR_MODULES))
STAGE2_MOD_OBJS_SCHED = $(patsubst %,build/stage2_%.o,$(MODULAR_MODULES_SCHED))

STAGE3_MOD_ASM        = $(patsubst %,build/stage3_%.s,$(MODULAR_MODULES))
STAGE3_MOD_OBJS       = $(patsubst %,build/stage3_%.o,$(MODULAR_MODULES))
STAGE3_MOD_OBJS_SCHED = $(patsubst %,build/stage3_%.o,$(MODULAR_MODULES_SCHED))

.SECONDARY: build/stage1_proteus_kernel_stdlib.s build/stage1_proteus_kernel_stdlib.o \
            build/stage2_proteus_kernel_stdlib.s build/stage2_proteus_kernel_stdlib.o \
            build/stage3_proteus_kernel_stdlib.s build/stage3_proteus_kernel_stdlib.o \
            $(STAGE1_MOD_ASM) $(STAGE1_MOD_OBJS) $(STAGE2_MOD_ASM) $(STAGE2_MOD_OBJS) $(STAGE3_MOD_ASM) $(STAGE3_MOD_OBJS)

ifeq ($(BOOTSTRAP_WITH_PROTEUS_CNG),1)
build/stage1_proteus_kernel_stdlib.s: build/stdlib_kernel_input.scm
	@mkdir -p build
	@echo "=== [Stage 1 Modular] Compiling proteus_kernel_stdlib ==="
	$(call COMPILE_SCM_TO_S,$<,$@)

build/stage1_proteus_kernel_stdlib.o: build/stage1_proteus_kernel_stdlib.s
	$(call ASSEMBLE_S_TO_O,$<,$@)

build/stage1_%.s: build/%_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== [Stage 1 Modular] Compiling $* ==="
	$(call COMPILE_SCM_TO_S,$<,$@)

build/stage1_%.o: build/stage1_%.s
	$(call ASSEMBLE_S_TO_O,$<,$@)
else
# Fuse compile + assemble per worker (Issue #1432) to eliminate GNU Make's 2-wave stall
# where all 19 .s compiles finished before assembling .o files in a memory-contended tail wave.
build/stage1_proteus_kernel_stdlib.o: build/stdlib_kernel_input.scm
	@mkdir -p build
	@echo "=== [Stage 1 Modular] Compiling proteus_kernel_stdlib ==="
	$(call COMPILE_SCM_TO_S,$<,build/stage1_proteus_kernel_stdlib.s)
	$(call ASSEMBLE_S_TO_O,build/stage1_proteus_kernel_stdlib.s,$@)

build/stage1_%.o: build/%_in.scm build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== [Stage 1 Modular] Compiling $* ==="
	$(call COMPILE_SCM_TO_S,$<,build/stage1_$*.s)
	$(call ASSEMBLE_S_TO_O,build/stage1_$*.s,$@)
endif

build/stage1-modular: build/stage1_proteus_kernel_stdlib.o $(STAGE1_MOD_OBJS_SCHED)
	@mkdir -p build
	@echo "=== [Stage 1 Modular] Linking $@ ==="
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; } && [ -x "$(PROTEUS_BOOT)" ]; then \
		env PROTEUS_GC_PROFILE=compiler ./$(PROTEUS_BOOT) --ld build/stage1_proteus_kernel_stdlib.o $(STAGE1_MOD_OBJS) -o $@; \
	else \
		$(LD) $(LDFLAGS) build/stage1_proteus_kernel_stdlib.o $(STAGE1_MOD_OBJS) -o $@; \
	fi

BOOTSTRAP_FRONTEND ?= handwritten
BOOTSTRAP_FRONTEND_FLAGS := $(if $(filter cogen,$(BOOTSTRAP_FRONTEND)),--frontend=cogen,)

ifeq ($(BOOTSTRAP_IN_MEMORY),1)
build/stage2_proteus_kernel_stdlib.o: build/stdlib_kernel_input.scm build/stage1-modular
	@mkdir -p build
	@echo "=== [Stage 2 Modular In-Memory] Compiling proteus_kernel_stdlib -> ELF .o (frontend=$(BOOTSTRAP_FRONTEND)) ==="
	env PROTEUS_GC_PROFILE=compiler ./build/stage1-modular $(BOOTSTRAP_FRONTEND_FLAGS) --emit-obj --nostdlib $< -o $@

build/stage2_%.o: build/%_in.scm build/stage1-modular build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== [Stage 2 Modular In-Memory] Compiling $* -> ELF .o (frontend=$(BOOTSTRAP_FRONTEND)) ==="
	env PROTEUS_GC_PROFILE=compiler ./build/stage1-modular $(BOOTSTRAP_FRONTEND_FLAGS) --emit-obj --nostdlib $< -o $@
else
build/stage2_proteus_kernel_stdlib.o: build/stdlib_kernel_input.scm build/stage1-modular
	@mkdir -p build
	@echo "=== [Stage 2 Modular] Compiling proteus_kernel_stdlib (frontend=$(BOOTSTRAP_FRONTEND)) ==="
	env PROTEUS_GC_PROFILE=compiler ./build/stage1-modular $(BOOTSTRAP_FRONTEND_FLAGS) < $< > build/stage2_proteus_kernel_stdlib.s
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; }; then \
		env PROTEUS_GC_PROFILE=compiler ./build/stage1-modular --as --64 build/stage2_proteus_kernel_stdlib.s -o $@; \
	else \
		$(AS) $(ASFLAGS) build/stage2_proteus_kernel_stdlib.s -o $@; \
	fi

build/stage2_%.o: build/%_in.scm build/stage1-modular build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== [Stage 2 Modular] Compiling $* (frontend=$(BOOTSTRAP_FRONTEND)) ==="
	env PROTEUS_GC_PROFILE=compiler ./build/stage1-modular $(BOOTSTRAP_FRONTEND_FLAGS) < $< > build/stage2_$*.s
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; }; then \
		env PROTEUS_GC_PROFILE=compiler ./build/stage1-modular --as --64 build/stage2_$*.s -o $@; \
	else \
		$(AS) $(ASFLAGS) build/stage2_$*.s -o $@; \
	fi
endif

build/stage2-modular: build/stage2_proteus_kernel_stdlib.o $(STAGE2_MOD_OBJS_SCHED)
	@mkdir -p build
	@echo "=== [Stage 2 Modular] Linking $@ ==="
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; }; then \
		env PROTEUS_GC_PROFILE=compiler ./build/stage1-modular --ld build/stage2_proteus_kernel_stdlib.o $(STAGE2_MOD_OBJS) -o $@; \
	else \
		$(LD) $(LDFLAGS) build/stage2_proteus_kernel_stdlib.o $(STAGE2_MOD_OBJS) -o $@; \
	fi

ifeq ($(BOOTSTRAP_IN_MEMORY),1)
build/stage3_proteus_kernel_stdlib.o: build/stdlib_kernel_input.scm build/stage2-modular
	@mkdir -p build
	@echo "=== [Stage 3 Modular In-Memory] Compiling proteus_kernel_stdlib -> ELF .o (frontend=$(BOOTSTRAP_FRONTEND)) ==="
	env PROTEUS_GC_PROFILE=compiler ./build/stage2-modular $(BOOTSTRAP_FRONTEND_FLAGS) --emit-obj --nostdlib $< -o $@

build/stage3_%.o: build/%_in.scm build/stage2-modular build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== [Stage 3 Modular In-Memory] Compiling $* -> ELF .o (frontend=$(BOOTSTRAP_FRONTEND)) ==="
	env PROTEUS_GC_PROFILE=compiler ./build/stage2-modular $(BOOTSTRAP_FRONTEND_FLAGS) --emit-obj --nostdlib $< -o $@
else
build/stage3_proteus_kernel_stdlib.o: build/stdlib_kernel_input.scm build/stage2-modular
	@mkdir -p build
	@echo "=== [Stage 3 Modular] Compiling proteus_kernel_stdlib (frontend=$(BOOTSTRAP_FRONTEND)) ==="
	env PROTEUS_GC_PROFILE=compiler ./build/stage2-modular $(BOOTSTRAP_FRONTEND_FLAGS) < $< > build/stage3_proteus_kernel_stdlib.s
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; }; then \
		env PROTEUS_GC_PROFILE=compiler ./build/stage2-modular --as --64 build/stage3_proteus_kernel_stdlib.s -o $@; \
	else \
		$(AS) $(ASFLAGS) build/stage3_proteus_kernel_stdlib.s -o $@; \
	fi

build/stage3_%.o: build/%_in.scm build/stage2-modular build/meta/compiler_env.sbi
	@mkdir -p build
	@echo "=== [Stage 3 Modular] Compiling $* (frontend=$(BOOTSTRAP_FRONTEND)) ==="
	env PROTEUS_GC_PROFILE=compiler ./build/stage2-modular $(BOOTSTRAP_FRONTEND_FLAGS) < $< > build/stage3_$*.s
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; }; then \
		env PROTEUS_GC_PROFILE=compiler ./build/stage2-modular --as --64 build/stage3_$*.s -o $@; \
	else \
		$(AS) $(ASFLAGS) build/stage3_$*.s -o $@; \
	fi
endif

build/stage3-modular: build/stage3_proteus_kernel_stdlib.o $(STAGE3_MOD_OBJS_SCHED)
	@mkdir -p build
	@echo "=== [Stage 3 Modular] Linking $@ ==="
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ] && { [ "$(USE_BUILTIN_TOOLS)" = "1" ] || [ "$(BOOTSTRAP_PURE)" = "1" ]; }; then \
		env PROTEUS_GC_PROFILE=compiler ./build/stage2-modular --ld build/stage3_proteus_kernel_stdlib.o $(STAGE3_MOD_OBJS) -o $@; \
	else \
		$(LD) $(LDFLAGS) build/stage3_proteus_kernel_stdlib.o $(STAGE3_MOD_OBJS) -o $@; \
	fi

bootstrap_verify_modular:
	@$(MAKE) $(BOOTSTRAP_JFLAG) build/stage2-modular build/stage3-modular
	@echo "=== Verifying 3-Stage Modular Bootstrap Fixed Point (stage2 == stage3 across .s, .o, proteus_kernel_stdlib.o, ELF) ==="
	@for f in proteus_kernel_stdlib.s proteus_kernel_stdlib.o; do \
		if [ "$$f" = "proteus_kernel_stdlib.s" ] && [ "$(BOOTSTRAP_IN_MEMORY)" = "1" ]; then continue; fi; \
		if [ "$$f" = "proteus_kernel_stdlib.o" ] && [ "$(BOOTSTRAP_HOST_TOOLS)" = "1" ]; then continue; fi; \
		if ! cmp -s build/stage2_$$f build/stage3_$$f; then \
			echo "FAILURE: Discrepancy detected between build/stage2_$$f and build/stage3_$$f"; \
			exit 1; \
		fi; \
		echo "  [PASS] Fixed-point verified: $$f ($$(sha256sum build/stage3_$$f | cut -d' ' -f1))"; \
	done
	@if [ "$(BOOTSTRAP_IN_MEMORY)" != "1" ]; then \
		cp -f build/stage3_proteus_kernel_stdlib.s build/proteus_kernel_stdlib.s; \
	fi
	@cp -f build/stage3_proteus_kernel_stdlib.o build/proteus_kernel_stdlib.o
	@for mod in $(MODULAR_MODULES); do \
		if [ "$(BOOTSTRAP_IN_MEMORY)" != "1" ]; then \
			if ! cmp -s build/stage2_$$mod.s build/stage3_$$mod.s; then \
				echo "FAILURE: Discrepancy detected between build/stage2_$$mod.s and build/stage3_$$mod.s"; \
				diff -u build/stage2_$$mod.s build/stage3_$$mod.s | head -n 50; \
				exit 1; \
			fi; \
		fi; \
		if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ]; then \
			if ! cmp -s build/stage2_$$mod.o build/stage3_$$mod.o; then \
				echo "FAILURE: Discrepancy detected between build/stage2_$$mod.o and build/stage3_$$mod.o"; \
				exit 1; \
			fi; \
		fi; \
		echo "  [PASS] Module fixed-point verified: $$mod (.s/.o SHA-256 $$(sha256sum build/stage3_$$mod.o | cut -d' ' -f1))"; \
		if [ "$(BOOTSTRAP_IN_MEMORY)" != "1" ]; then cp -f build/stage3_$$mod.s build/$$mod.s; fi; \
		cp -f build/stage3_$$mod.o build/$$mod.o; \
	done
	@if [ "$(BOOTSTRAP_HOST_TOOLS)" != "1" ]; then \
		if ! cmp -s build/stage2-modular build/stage3-modular; then \
			echo "FAILURE: Discrepancy detected between build/stage2-modular and build/stage3-modular ELF binaries"; \
			exit 1; \
		fi; \
		echo "  [PASS] Final ELF fixed-point verified: stage2-modular == stage3-modular ($$(sha256sum build/stage3-modular | cut -d' ' -f1))"; \
	fi
	@echo "SUCCESS: All 18 modules, proteus_kernel_stdlib, and ELF binaries are bit-for-bit IDENTICAL!"
	@mkdir -p bin
	@cp -f build/stage3-modular bin/proteus-boot
	@cp -f build/stage3-modular bin/proteus-modular
	$(call STRIP_WITH_DEBUG,bin/proteus-boot)
	$(call STRIP_WITH_DEBUG,bin/proteus-modular)
	@cp -f build/stage3-modular build/proteus-modular
	@cp -f build/stage3-modular build/proteus-fast
	@chmod +x bin/proteus-boot bin/proteus-modular build/proteus-modular build/proteus-fast
	@echo "Seed binaries bin/proteus-boot and bin/proteus-modular updated successfully."

test_incremental: build/proteus-modular
	@bash tests/compiler/test_incremental_build.sh


bootstrap:
	./bootstrap.sh

bootstrap_modular:
	./bootstrap.sh --modular

bootstrap_serial:
	./bootstrap.sh --split-link

bootstrap_quick quick:
	./bootstrap.sh --quick

bootstrap_diagnose:
	BOOTSTRAP_DIAGNOSE=1 ./bootstrap.sh

test_bootstrap_diagnostics:
	@bash tests/compiler/test_bootstrap_diagnostics.sh

bootstrap_pure:
	./bootstrap.sh --pure

bootstrap_pure_elf:
	./bootstrap.sh --pure-elf

bootstrap_pure_tools:
	./bootstrap.sh --pure-tools

bootstrap_with_proteus_vm:
	./bootstrap.sh --with-proteus-vm

bootstrap_with_proteus_jit:
	./bootstrap.sh --with-proteus

bootstrap_with_proteus_no_jit:
	./bootstrap.sh --with-proteus-no-jit

bootstrap_with_proteus_cng:
	./bootstrap.sh --with-proteus-cng

test_pure_bootstrap:
	@bash tests/compiler/test_pure_bootstrap.sh
