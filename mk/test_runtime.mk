# Proteus Runtime, Concurrency, R7RS, SRFI, GC, JIT & VM Tests


test_r7rs_traceability: $(VERIFY_R7RS_TRACEABILITY_DEP)
	@$(VERIFY_R7RS_TRACEABILITY_CMD)

test_verify_r7rs_traceability: $(VERIFY_R7RS_TRACEABILITY_DEP) $(RUN_PROTEUS_SCRIPT_DEP)
	@$(RUN_PROTEUS_SCRIPT) -l scripts/verify_r7rs_traceability_core.scm tests/r7rs/test_verify_r7rs_traceability.scm
	@if [ -x build/verify_r7rs_traceability ]; then \
		./build/verify_r7rs_traceability --help >/dev/null; \
		./build/verify_r7rs_traceability --root . >/dev/null; \
		if ./build/verify_r7rs_traceability --root build/__nonexistent_trace_1110__ >/dev/null 2>&1; then \
			echo "FAIL: build/verify_r7rs_traceability should fail on missing root" >&2; exit 1; \
		fi; \
	fi

test_runtime: $(COMPILER_DEP) build/proteus_stdlib.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_runtime_input.scm
	@cat lib/core/stdlib_macros.scm tests/runtime/test_scheme_runtime.scm >> build/test_runtime_input.scm
	$(PROTEUS_COMPILER) build/test_runtime_input.scm > build/test_runtime.s
	$(AS) $(ASFLAGS) build/test_runtime.s -o build/test_runtime.o
	$(LD) $(LDFLAGS) build/test_runtime.o build/proteus_stdlib.o -o build/test_runtime
	./build/test_runtime < /dev/null

test_arena: $(COMPILER_DEP) build/proteus_stdlib.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_arena_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_arena.scm >> build/test_arena_input.scm
	$(PROTEUS_COMPILER) build/test_arena_input.scm > build/test_arena.s
	$(AS) $(ASFLAGS) build/test_arena.s -o build/test_arena.o
	$(LD) $(LDFLAGS) build/test_arena.o build/proteus_stdlib.o -o build/test_arena
	./build/test_arena < /dev/null

test_atomic: $(COMPILER_DEP) build/proteus_stdlib.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_atomic_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_atomic.scm >> build/test_atomic_input.scm
	$(PROTEUS_COMPILER) build/test_atomic_input.scm > build/test_atomic.s
	$(AS) $(ASFLAGS) build/test_atomic.s -o build/test_atomic.o
	$(LD) $(LDFLAGS) build/test_atomic.o build/proteus_stdlib.o -o build/test_atomic
	./build/test_atomic < /dev/null

test_queue: $(COMPILER_DEP) build/proteus_stdlib.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_queue_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_queue.scm >> build/test_queue_input.scm
	$(PROTEUS_COMPILER) build/test_queue_input.scm > build/test_queue.s
	$(AS) $(ASFLAGS) build/test_queue.s -o build/test_queue.o
	$(LD) $(LDFLAGS) build/test_queue.o build/proteus_stdlib.o -o build/test_queue
	./build/test_queue < /dev/null

test_channel: $(COMPILER_DEP) build/proteus_stdlib.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_channel_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_channel.scm >> build/test_channel_input.scm
	$(PROTEUS_COMPILER) build/test_channel_input.scm > build/test_channel.s
	$(AS) $(ASFLAGS) build/test_channel.s -o build/test_channel.o
	$(LD) $(LDFLAGS) build/test_channel.o build/proteus_stdlib.o build/futex.o -o build/test_channel
	./build/test_channel < /dev/null

test_boundary: $(COMPILER_DEP) build/proteus_stdlib.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_boundary_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_boundary.scm >> build/test_boundary_input.scm
	$(PROTEUS_COMPILER) build/test_boundary_input.scm > build/test_boundary.s
	$(AS) $(ASFLAGS) build/test_boundary.s -o build/test_boundary.o
	$(LD) $(LDFLAGS) build/test_boundary.o build/proteus_stdlib.o -o build/test_boundary
	./build/test_boundary < /dev/null

test_epoch: $(COMPILER_DEP) build/proteus_stdlib.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_epoch_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_epoch.scm >> build/test_epoch_input.scm
	$(PROTEUS_COMPILER) build/test_epoch_input.scm > build/test_epoch.s
	$(AS) $(ASFLAGS) build/test_epoch.s -o build/test_epoch.o
	$(LD) $(LDFLAGS) build/test_epoch.o build/proteus_stdlib.o -o build/test_epoch
	./build/test_epoch < /dev/null

test_context_switch: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_context_switch_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_context_switch.scm >> build/test_context_switch_input.scm
	$(PROTEUS_COMPILER) build/test_context_switch_input.scm > build/test_context_switch.s
	$(AS) $(ASFLAGS) build/test_context_switch.s -o build/test_context_switch.o
	$(LD) $(LDFLAGS) build/test_context_switch.o build/proteus_stdlib.o build/context.o -o build/test_context_switch
	./build/test_context_switch < /dev/null

test_context_switch_aarch64: build/compiler.scm build/context_aarch64.o build/proteus_stdlib_aarch64.o
	@mkdir -p build
	@echo "=== Compiling AArch64 Native Context Switch Test Suite (#692) ==="
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_context_switch_aarch64_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_context_switch_aarch64.scm >> build/test_context_switch_aarch64_input.scm
	cd $(ROOT_DIR) && $(RUN_SCHEME) build/compiler.scm --target=aarch64 < build/test_context_switch_aarch64_input.scm > build/test_context_switch_aarch64.s
	$(CROSS_AS_AARCH64) -march=armv8.1-a build/test_context_switch_aarch64.s -o build/test_context_switch_aarch64.o
	$(CROSS_LD_AARCH64) -static build/test_context_switch_aarch64.o build/proteus_stdlib_aarch64.o build/context_aarch64.o -o build/test_context_switch_aarch64
	@echo "=== Running AArch64 Native Context Switch Test Suite under QEMU ==="
	$(QEMU_AARCH64) ./build/test_context_switch_aarch64

test_scheduler: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_scheduler_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_scheduler.scm >> build/test_scheduler_input.scm
	$(PROTEUS_COMPILER) build/test_scheduler_input.scm > build/test_scheduler.s
	$(AS) $(ASFLAGS) build/test_scheduler.s -o build/test_scheduler.o
	$(LD) $(LDFLAGS) build/test_scheduler.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_scheduler
	./build/test_scheduler < /dev/null

test_multithread_scheduler: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_multithread_scheduler_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_multithread_scheduler.scm >> build/test_multithread_scheduler_input.scm
	$(PROTEUS_COMPILER) build/test_multithread_scheduler_input.scm > build/test_multithread_scheduler.s
	$(AS) $(ASFLAGS) build/test_multithread_scheduler.s -o build/test_multithread_scheduler.o
	$(LD) $(LDFLAGS) build/test_multithread_scheduler.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_multithread_scheduler
	./build/test_multithread_scheduler < /dev/null

test_links_monitors: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_links_monitors_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_links_monitors.scm >> build/test_links_monitors_input.scm
	$(PROTEUS_COMPILER) build/test_links_monitors_input.scm > build/test_links_monitors.s
	$(AS) $(ASFLAGS) build/test_links_monitors.s -o build/test_links_monitors.o
	$(LD) $(LDFLAGS) build/test_links_monitors.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_links_monitors
	./build/test_links_monitors < /dev/null

test_task_mailbox: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_task_mailbox_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_task_mailbox.scm >> build/test_task_mailbox_input.scm
	$(PROTEUS_COMPILER) build/test_task_mailbox_input.scm > build/test_task_mailbox.s
	$(AS) $(ASFLAGS) build/test_task_mailbox.s -o build/test_task_mailbox.o
	$(LD) $(LDFLAGS) build/test_task_mailbox.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_task_mailbox
	./build/test_task_mailbox < /dev/null

test_let_it_crash: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_let_it_crash_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_let_it_crash.scm >> build/test_let_it_crash_input.scm
	$(PROTEUS_COMPILER) build/test_let_it_crash_input.scm > build/test_let_it_crash.s
	$(AS) $(ASFLAGS) build/test_let_it_crash.s -o build/test_let_it_crash.o
	$(LD) $(LDFLAGS) build/test_let_it_crash.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_let_it_crash
	./build/test_let_it_crash < /dev/null

test_supervisor: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_supervisor_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_supervisor.scm >> build/test_supervisor_input.scm
	$(PROTEUS_COMPILER) build/test_supervisor_input.scm > build/test_supervisor.s
	$(AS) $(ASFLAGS) build/test_supervisor.s -o build/test_supervisor.o
	$(LD) $(LDFLAGS) build/test_supervisor.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_supervisor
	./build/test_supervisor < /dev/null

test_futex: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_futex_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_futex.scm >> build/test_futex_input.scm
	$(PROTEUS_COMPILER) build/test_futex_input.scm > build/test_futex.s
	$(AS) $(ASFLAGS) build/test_futex.s -o build/test_futex.o
	$(LD) $(LDFLAGS) build/test_futex.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_futex
	./build/test_futex < /dev/null

test_registry: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_registry_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_registry.scm >> build/test_registry_input.scm
	$(PROTEUS_COMPILER) build/test_registry_input.scm > build/test_registry.s
	$(AS) $(ASFLAGS) build/test_registry.s -o build/test_registry.o
	$(LD) $(LDFLAGS) build/test_registry.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_registry
	./build/test_registry < /dev/null

test_crash_logger: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_crash_logger_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_crash_logger.scm >> build/test_crash_logger_input.scm
	$(PROTEUS_COMPILER) build/test_crash_logger_input.scm > build/test_crash_logger.s
	$(AS) $(ASFLAGS) build/test_crash_logger.s -o build/test_crash_logger.o
	$(LD) $(LDFLAGS) build/test_crash_logger.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_crash_logger
	./build/test_crash_logger < /dev/null

test_io_uring: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o build/io_uring.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_io_uring_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_io_uring.scm >> build/test_io_uring_input.scm
	$(PROTEUS_COMPILER) build/test_io_uring_input.scm > build/test_io_uring.s
	$(AS) $(ASFLAGS) build/test_io_uring.s -o build/test_io_uring.o
	$(LD) $(LDFLAGS) build/test_io_uring.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o build/io_uring.o -o build/test_io_uring
	./build/test_io_uring < /dev/null

test_concurrency_osal: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o build/io_uring.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_concurrency_osal_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_concurrency_osal.scm >> build/test_concurrency_osal_input.scm
	$(PROTEUS_COMPILER) build/test_concurrency_osal_input.scm > build/test_concurrency_osal.s
	$(AS) $(ASFLAGS) build/test_concurrency_osal.s -o build/test_concurrency_osal.o
	$(LD) $(LDFLAGS) build/test_concurrency_osal.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o build/io_uring.o -o build/test_concurrency_osal
	./build/test_concurrency_osal < /dev/null

test_preemption: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_preemption_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_preemption.scm >> build/test_preemption_input.scm
	$(PROTEUS_COMPILER) build/test_preemption_input.scm > build/test_preemption.s
	$(AS) $(ASFLAGS) build/test_preemption.s -o build/test_preemption.o
	$(LD) $(LDFLAGS) build/test_preemption.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_preemption
	./build/test_preemption < /dev/null

test_eval_adapter: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t)" > build/test_eval_adapter_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/test_eval_adapter.scm >> build/test_eval_adapter_input.scm
	$(PROTEUS_COMPILER) build/test_eval_adapter_input.scm > build/test_eval_adapter.s
	$(AS) $(ASFLAGS) build/test_eval_adapter.s -o build/test_eval_adapter.o
	$(LD) $(LDFLAGS) build/test_eval_adapter.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_eval_adapter
	./build/test_eval_adapter < /dev/null

test_concurrency_harness: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_concurrency_harness_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/tests/concurrency/concurrency_harness.scm >> build/test_concurrency_harness_input.scm
	$(PROTEUS_COMPILER) build/test_concurrency_harness_input.scm > build/test_concurrency_harness.s
	$(AS) $(ASFLAGS) build/test_concurrency_harness.s -o build/test_concurrency_harness.o
	$(LD) $(LDFLAGS) build/test_concurrency_harness.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_concurrency_harness
	./build/test_concurrency_harness < /dev/null

test_concurrency_ci: test_concurrency

test_asm_emit_parity: build/emit_concurrency_asm
	@bash tests/concurrency/test_asm_emit_parity.sh

test_concurrency_stress: test_concurrency
	@echo "=== [Stress Gate] Running 10-Iteration Multithreaded & Supervisor Concurrency Stress (#799) ==="
	@for i in $$(seq 1 10); do \
		echo "--- Stress Iteration $$i / 10 ---"; \
		./build/test_multithread_scheduler < /dev/null || exit 1; \
		./build/test_supervisor < /dev/null || exit 1; \
	done
	@echo "[PASS] 10-Iteration Concurrency Stress Testing Completed with 0 Failures (#799)"

test_pass_split_planes: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) $(ROOT_DIR)/tests/concurrency/test_pass_split_planes.scm > build/test_pass_split_planes_runner.scm
	@$(RUN_SCHEME) build/test_pass_split_planes_runner.scm

test_pass_check_affine: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) $(ROOT_DIR)/tests/concurrency/test_pass_check_affine.scm > build/test_pass_check_affine_runner.scm
	@$(RUN_SCHEME) build/test_pass_check_affine_runner.scm

test_pass_fbip: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) $(ROOT_DIR)/tests/concurrency/test_pass_fbip.scm > build/test_pass_fbip_runner.scm
	@$(RUN_SCHEME) build/test_pass_fbip_runner.scm

test_pass_inline_hotpath: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) lib/proteus/synapse/passes/pass_inline_hotpath.scm $(ROOT_DIR)/tests/concurrency/test_pass_inline_hotpath.scm > build/test_pass_inline_hotpath_runner.scm
	@$(RUN_SCHEME) build/test_pass_inline_hotpath_runner.scm

test_pass_inject_safepoints: build/compiler_passes.scm $(PASS_COMMON)
	@mkdir -p build
	cat build/compiler_passes.scm $(PASS_COMMON) lib/proteus/synapse/passes/pass_inline_hotpath.scm $(ROOT_DIR)/tests/concurrency/test_pass_inject_safepoints.scm > build/test_pass_inject_safepoints_runner.scm
	@$(RUN_SCHEME) build/test_pass_inject_safepoints_runner.scm

test_synapse_dual_plane_e2e: bin/proteus build/proteus-modular compiler build/proteus_stdlib_gc.o
	@bash tests/concurrency/test_synapse_dual_plane_e2e.sh




define RUN_AOT_STDLIB_TEST
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/$(1)_input.scm
	@cat lib/core/stdlib_macros.scm $(2) >> build/$(1)_input.scm
	$(PROTEUS_COMPILER) build/$(1)_input.scm > build/$(1).s
	$(AS) $(ASFLAGS) build/$(1).s -o build/$(1).o
	$(LD) $(LDFLAGS) build/$(1).o build/proteus_stdlib.o -o build/$(1)
	./build/$(1)
endef

test_exceptions: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_exn,tests/r7rs/test_exceptions.scm)

test_values: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_values,tests/r7rs/test_values.scm)

test_call_cc: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_call_cc,tests/r7rs/test_call_cc.scm)

test_eqv: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_eqv,tests/r7rs/test_eqv.scm)

test_syntax_rules: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_syntax_rules,tests/r7rs/test_syntax_rules.scm)

test_let_syntax: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_let_syntax.scm > build/test_let_syntax_input.scm
	$(PROTEUS_COMPILER) build/test_let_syntax_input.scm > build/test_let_syntax.s
	$(AS) $(ASFLAGS) build/test_let_syntax.s -o build/test_let_syntax.o
	$(LD) $(LDFLAGS) build/test_let_syntax.o -o build/test_let_syntax
	./build/test_let_syntax

test_ports: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_ports,tests/r7rs/test_ports.scm)

test_phase1_r7rs: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_phase1_r7rs.scm > build/test_phase1_r7rs_input.scm
	$(PROTEUS_COMPILER) build/test_phase1_r7rs_input.scm > build/test_phase1_r7rs.s
	$(AS) $(ASFLAGS) build/test_phase1_r7rs.s -o build/test_phase1_r7rs.o
	$(LD) $(LDFLAGS) build/test_phase1_r7rs.o -o build/test_phase1_r7rs
	./build/test_phase1_r7rs


test_reader_eof: $(COMPILER_DEP) build/proteus_stdlib.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_reader_eof_input.scm
	@cat lib/core/stdlib_macros.scm tests/r7rs/test_reader_eof.scm >> build/test_reader_eof_input.scm
	$(PROTEUS_COMPILER) build/test_reader_eof_input.scm > build/test_reader_eof.s
	$(AS) $(ASFLAGS) build/test_reader_eof.s -o build/test_reader_eof.o
	$(LD) $(LDFLAGS) build/test_reader_eof.o build/proteus_stdlib.o -o build/test_reader_eof
	./build/test_reader_eof < /dev/null

# Kept on PROTEUS_STD_LIBS: (!allow-extern #t) emits direct proteus_fn_* refs for exported define-library record accessors
test_record: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_record.scm > build/test_record_input.scm
	$(PROTEUS_COMPILER) build/test_record_input.scm > build/test_record.s
	$(AS) $(ASFLAGS) build/test_record.s -o build/test_record.o
	$(LD) $(LDFLAGS) build/test_record.o -o build/test_record
	./build/test_record

test_promise: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_promise,tests/r7rs/test_promise.scm)

test_case_lambda: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_case_lambda,tests/r7rs/test_case_lambda.scm)

test_stdlib: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_stdlib,tests/r7rs/test_stdlib_r7rs.scm)

test_base_procedures: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_base_procedures,tests/r7rs/test_base_procedures.scm)

test_srfi1: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_srfi1,tests/srfi/test_srfi1.scm)

test_srfi_133: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_srfi_133,lib/srfi/133.scm tests/srfi/test_srfi_133.scm)

test_srfi_151: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_srfi_151,tests/srfi/test_srfi_151.scm)

test_srfi_143: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_srfi_143,lib/core/fixnum.scm tests/srfi/test_srfi_143.scm)

test_srfi_144: $(COMPILER_DEP) build/proteus_stdlib.o build/proteus_stdlib_gc.o bin/proteus bin/proteus-cng bin/proteus-vm
	$(call RUN_AOT_STDLIB_TEST,test_srfi_144,lib/core/flonum.scm tests/srfi/test_srfi_144.scm)
	@echo "=== Running SRFI 144 / (scheme flonum) Import Suite (#1152) Across Interpreter Modes ==="
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_144_import.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 144 Import Suite (#1152) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_144_import_aot tests/srfi/test_srfi_144_import.scm
	@out=$$(timeout 15 ./build/test_srfi_144_import_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_144_import_aot -> $$out"; exit 1; }
	@echo "PASS: test_srfi_144 (AOT stdlib + 5 interpreter modes + AOT ELF)"

test_srfi_159: $(COMPILER_DEP) build/proteus_stdlib.o build/proteus_stdlib_gc.o bin/proteus bin/proteus-cng bin/proteus-vm
	$(call RUN_AOT_STDLIB_TEST,test_srfi_159,lib/core/show.scm lib/core/show_color.scm lib/core/show_columnar.scm lib/core/show_unicode.scm tests/srfi/test_srfi_159.scm)
	@echo "=== Running SRFI 159 / (scheme show) Import Suite (#1153) Across Interpreter Modes ==="
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_159_import.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 159 Import Suite (#1153) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_159_import_aot tests/srfi/test_srfi_159_import.scm
	@out=$$(timeout 15 ./build/test_srfi_159_import_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_159_import_aot -> $$out"; exit 1; }
	@echo "PASS: test_srfi_159 (AOT stdlib + 5 interpreter modes + AOT ELF)"

test_srfi_160: $(COMPILER_DEP) build/proteus_stdlib.o build/proteus_stdlib_gc.o bin/proteus bin/proteus-cng bin/proteus-vm
	$(call RUN_AOT_STDLIB_TEST,test_srfi_160,lib/core/homovector.scm tests/srfi/test_srfi_160.scm)
	@echo "=== Running SRFI 160 / (scheme vector @) Import Suite (#1154) Across Interpreter Modes ==="
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_160_import.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 160 Import Suite (#1154) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_160_import_aot tests/srfi/test_srfi_160_import.scm
	@out=$$(timeout 15 ./build/test_srfi_160_import_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_160_import_aot -> $$out"; exit 1; }
	@echo "PASS: test_srfi_160 (AOT stdlib + 5 interpreter modes + AOT ELF)"

test_yellow_docket_macros: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_yellow_docket_macros,tests/srfi/test_yellow_docket_macros.scm)

test_srfi_115: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_srfi_115,lib/core/regex.scm tests/srfi/test_srfi_115.scm)

# Kept on PROTEUS_STD_LIBS: (!allow-extern #t) emits direct proteus_fn_* refs for make-parameter bindings in lib/core/json.scm
test_srfi_180: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/json.scm tests/srfi/test_srfi_180.scm > build/test_srfi_180_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_180_input.scm > build/test_srfi_180.s
	$(AS) $(ASFLAGS) build/test_srfi_180.s -o build/test_srfi_180.o
	$(LD) $(LDFLAGS) build/test_srfi_180.o -o build/test_srfi_180
	./build/test_srfi_180

test_srfi_214: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_srfi_214,lib/core/flexvector.scm tests/srfi/test_srfi_214.scm)

test_srfi_189: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/maybe.scm tests/srfi/test_srfi_189.scm > build/test_srfi_189_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_189_input.scm > build/test_srfi_189.s
	$(AS) $(ASFLAGS) build/test_srfi_189.s -o build/test_srfi_189.o
	$(LD) $(LDFLAGS) build/test_srfi_189.o -o build/test_srfi_189
	./build/test_srfi_189

# Kept on PROTEUS_STD_LIBS: (!allow-extern #t) emits direct proteus_fn_* refs for procedure alias bindings (list->rlist/rlist->list)
test_srfi_101: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/rlist.scm tests/srfi/test_srfi_101.scm > build/test_srfi_101_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_101_input.scm > build/test_srfi_101.s
	$(AS) $(ASFLAGS) build/test_srfi_101.s -o build/test_srfi_101.o
	$(LD) $(LDFLAGS) build/test_srfi_101.o -o build/test_srfi_101
	./build/test_srfi_101

test_srfi_135: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_srfi_135,lib/core/text.scm tests/srfi/test_srfi_135.scm)

test_gc_ephemeron: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/runtime/test_gc_ephemeron.scm > build/test_gc_ephemeron_input.scm
	$(PROTEUS_COMPILER) build/test_gc_ephemeron_input.scm > build/test_gc_ephemeron.s
	$(AS) $(ASFLAGS) build/test_gc_ephemeron.s -o build/test_gc_ephemeron.o
	$(LD) $(LDFLAGS) build/test_gc_ephemeron.o -o build/test_gc_ephemeron
	./build/test_gc_ephemeron

test_hashtable: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_hashtable,tests/srfi/test_hashtable.scm)

test_letrec_star: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_letrec_star,tests/r7rs/test_letrec_star.scm)

# Kept on PROTEUS_STD_LIBS: proteus_stdlib.o does not initialize current-output-port parameter cells across separate objects
test_file_port: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_file_port.scm > build/test_file_port_input.scm
	$(PROTEUS_COMPILER) build/test_file_port_input.scm > build/test_file_port.s
	$(AS) $(ASFLAGS) build/test_file_port.s -o build/test_file_port.o
	$(LD) $(LDFLAGS) build/test_file_port.o -o build/test_file_port
	./build/test_file_port

test_string_to_number: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_string_to_number,tests/r7rs/test_string_to_number.scm)

# Kept on PROTEUS_STD_LIBS: (!allow-extern #t) emits direct proteus_fn_* refs for top-level procedure aliases (define my-max max)
test_max_min: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_max_min.scm > build/test_max_min_input.scm
	$(PROTEUS_COMPILER) build/test_max_min_input.scm > build/test_max_min.s
	$(AS) $(ASFLAGS) build/test_max_min.s -o build/test_max_min.o
	$(LD) $(LDFLAGS) build/test_max_min.o -o build/test_max_min
	./build/test_max_min

test_format: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_format,tests/srfi/test_format.scm)

test_sort: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_sort,tests/srfi/test_sort.scm)

test_bignum: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_bignum,tests/runtime/test_bignum.scm)

test_ieee754: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_ieee754,tests/runtime/test_ieee754.scm)

test_printer: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_printer,tests/r7rs/test_printer.scm)

test_char: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_char,tests/r7rs/test_char.scm)

test_process_context: $(COMPILER_DEP) build/proteus_stdlib.o
	$(call RUN_AOT_STDLIB_TEST,test_process_context,tests/runtime/test_process_context.scm)

test_eval_load_repl: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_eval_load_repl.scm > build/test_eval_load_repl_input.scm
	$(PROTEUS_COMPILER) build/test_eval_load_repl_input.scm > build/test_eval_load_repl.s
	$(AS) $(ASFLAGS) build/test_eval_load_repl.s -o build/test_eval_load_repl.o
	$(LD) $(LDFLAGS) build/test_eval_load_repl.o -o build/test_eval_load_repl
	./build/test_eval_load_repl

test_r7rs_cond_expand: $(COMPILER_DEP) bin/proteus bin/proteus-cng bin/proteus-vm build/proteus-modular
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_r7rs_cond_expand.scm > build/test_r7rs_cond_expand_input.scm
	$(PROTEUS_COMPILER) build/test_r7rs_cond_expand_input.scm > build/test_r7rs_cond_expand.s
	$(AS) $(ASFLAGS) build/test_r7rs_cond_expand.s -o build/test_r7rs_cond_expand.o
	$(LD) $(LDFLAGS) build/test_r7rs_cond_expand.o -o build/test_r7rs_cond_expand
	./build/test_r7rs_cond_expand
	@echo "=== Running SRFI 21 Feature Identifiers (#1217) across 6 interpreter modes + AOT ELF ==="
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-cng -X frozen-modules=off" "./bin/proteus-vm"; do \
		out=$$(timeout 15 $$cmd tests/r7rs/test_r7rs_features_srfi.scm 2>&1) || { echo "$$out"; echo "FAIL: $$cmd tests/r7rs/test_r7rs_features_srfi.scm"; exit 1; }; \
		echo "  [PASS] $$cmd -> $$(echo "$$out" | tail -n 1)"; \
	done
	./build/proteus-modular --target=elf -o build/test_r7rs_features_srfi_aot tests/r7rs/test_r7rs_features_srfi.scm
	@out=$$(timeout 15 ./build/test_r7rs_features_srfi_aot 2>&1) || { echo "$$out"; echo "FAIL: AOT test_r7rs_features_srfi_aot"; exit 1; }; \
	echo "  [PASS] AOT ELF -> $$(echo "$$out" | tail -n 1)"
	@./bin/proteus -F -srfi-88 -e '(cond-expand (srfi-88 (exit 1)) (else (if (memq (quote srfi-88) (features)) (exit 1) (exit 0))))'
	@echo "  [PASS] CLI dynamic negation -F -srfi-88"

test_r7rs_include_ci: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_r7rs_include_ci.scm > build/test_r7rs_include_ci_input.scm
	$(PROTEUS_COMPILER) build/test_r7rs_include_ci_input.scm > build/test_r7rs_include_ci.s
	$(AS) $(ASFLAGS) build/test_r7rs_include_ci.s -o build/test_r7rs_include_ci.o
	$(LD) $(LDFLAGS) build/test_r7rs_include_ci.o -o build/test_r7rs_include_ci
	./build/test_r7rs_include_ci

test_r7rs_bytevector_ports: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_r7rs_bytevector_ports.scm > build/test_r7rs_bytevector_ports_input.scm
	$(PROTEUS_COMPILER) build/test_r7rs_bytevector_ports_input.scm > build/test_r7rs_bytevector_ports.s
	$(AS) $(ASFLAGS) build/test_r7rs_bytevector_ports.s -o build/test_r7rs_bytevector_ports.o
	$(LD) $(LDFLAGS) build/test_r7rs_bytevector_ports.o -o build/test_r7rs_bytevector_ports
	./build/test_r7rs_bytevector_ports

test_r7rs_time: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/r7rs/test_r7rs_time.scm > build/test_r7rs_time_input.scm
	$(PROTEUS_COMPILER) build/test_r7rs_time_input.scm > build/test_r7rs_time.s
	$(AS) $(ASFLAGS) build/test_r7rs_time.s -o build/test_r7rs_time.o
	$(LD) $(LDFLAGS) build/test_r7rs_time.o -o build/test_r7rs_time
	./build/test_r7rs_time

test_srfi_141_division: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/srfi/test_srfi_141_division.scm > build/test_srfi_141_division_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_141_division_input.scm > build/test_srfi_141_division.s
	$(AS) $(ASFLAGS) build/test_srfi_141_division.s -o build/test_srfi_141_division.o
	$(LD) $(LDFLAGS) build/test_srfi_141_division.o -o build/test_srfi_141_division
	./build/test_srfi_141_division

test_srfi_111_boxes: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/srfi/test_srfi_111_boxes.scm > build/test_srfi_111_boxes_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_111_boxes_input.scm > build/test_srfi_111_boxes.s
	$(AS) $(ASFLAGS) build/test_srfi_111_boxes.s -o build/test_srfi_111_boxes.o
	$(LD) $(LDFLAGS) build/test_srfi_111_boxes.o -o build/test_srfi_111_boxes
	./build/test_srfi_111_boxes

test_srfi_145_assume: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/srfi/test_srfi_145_assume.scm > build/test_srfi_145_assume_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_145_assume_input.scm > build/test_srfi_145_assume.s
	$(AS) $(ASFLAGS) build/test_srfi_145_assume.s -o build/test_srfi_145_assume.o
	$(LD) $(LDFLAGS) build/test_srfi_145_assume.o -o build/test_srfi_145_assume
	./build/test_srfi_145_assume

test_srfi_64: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/srfi/test_srfi_64.scm > build/test_srfi_64_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_64_input.scm > build/test_srfi_64.s
	$(AS) $(ASFLAGS) build/test_srfi_64.s -o build/test_srfi_64.o
	$(LD) $(LDFLAGS) build/test_srfi_64.o -o build/test_srfi_64
	./build/test_srfi_64

test_srfi_78: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/srfi/test_srfi_78.scm > build/test_srfi_78_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_78_input.scm > build/test_srfi_78.s
	$(AS) $(ASFLAGS) build/test_srfi_78.s -o build/test_srfi_78.o
	$(LD) $(LDFLAGS) build/test_srfi_78.o -o build/test_srfi_78
	./build/test_srfi_78

# Kept on PROTEUS_STD_LIBS: (!allow-extern #t) emits direct proteus_fn_* refs for make-parameter bindings (test-runner-current / current-random-source)
test_srfi_194: $(COMPILER_DEP) build/proteus_stdlib_gc.o bin/proteus bin/proteus-cng bin/proteus-vm
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/random.scm lib/core/random_gen.scm tests/srfi/test_srfi_194.scm > build/test_srfi_194_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_194_input.scm > build/test_srfi_194.s
	$(AS) $(ASFLAGS) build/test_srfi_194.s -o build/test_srfi_194.o
	$(LD) $(LDFLAGS) build/test_srfi_194.o -o build/test_srfi_194
	./build/test_srfi_194
	@echo "=== Running SRFI 194 Import Suite (#1175) Across Interpreter Modes ==="
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_194_import.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 194 Import Suite (#1175) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_194_import_aot tests/srfi/test_srfi_194_import.scm
	@out=$$(timeout 15 ./build/test_srfi_194_import_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_194_import_aot -> $$out"; exit 1; }
	@echo "PASS: test_srfi_194 (AOT stdlib + 5 interpreter modes + AOT ELF)"

test_srfi_252: $(COMPILER_DEP) build/proteus_stdlib.o build/proteus_stdlib_gc.o bin/proteus bin/proteus-cng bin/proteus-vm
	@mkdir -p build
	@echo "=== Checking SRFI 252 Official 31 Exports Exact Match (#1178) ==="
	@actual=$$(sed 's/;.*//g' lib/srfi/252.sld | sed -n '/(export/,/)/p' | tr '()' '  ' | tr -s ' \t\n' '\n' | grep -v -E '^(export|)$$' | sort); \
	expected=$$(printf '%s\n' \
		boolean-generator bytevector-generator char-generator complex-generator \
		exact-complex-generator exact-integer-complex-generator exact-integer-generator \
		exact-number-generator exact-rational-generator exact-real-generator \
		inexact-complex-generator inexact-integer-generator inexact-number-generator \
		inexact-rational-generator inexact-real-generator integer-generator \
		list-generator-of number-generator pair-generator-of procedure-generator-of \
		property-test-runner rational-generator real-generator string-generator \
		symbol-generator test-property test-property-error test-property-error-type \
		test-property-expect-fail test-property-skip vector-generator-of | sort); \
	if [ "$$actual" != "$$expected" ]; then \
		echo "FAIL: lib/srfi/252.sld exports do not match official 31 symbols!"; \
		printf '%s\n' "$$expected" > build/.srfi252_exp; \
		printf '%s\n' "$$actual" > build/.srfi252_act; \
		diff -u build/.srfi252_exp build/.srfi252_act || true; \
		rm -f build/.srfi252_exp build/.srfi252_act; \
		exit 1; \
	fi
	@echo "  [PASS] lib/srfi/252.sld exports exact 31 official symbols"
	cat $(PROTEUS_STD_LIBS) lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm tests/srfi/test_srfi_252.scm > build/test_srfi_252_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_252_input.scm > build/test_srfi_252.s
	$(AS) $(ASFLAGS) build/test_srfi_252.s -o build/test_srfi_252.o
	$(LD) $(LDFLAGS) build/test_srfi_252.o -o build/test_srfi_252
	./build/test_srfi_252
	@echo "=== Running SRFI 252 / SRFI 64 Import Suite (#1177/#1178) Across Interpreter Modes ==="
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_252_import.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 252 Import Suite (#1177/#1178) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_252_import_aot tests/srfi/test_srfi_252_import.scm
	@out=$$(timeout 15 ./build/test_srfi_252_import_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_252_import_aot -> $$out"; exit 1; }
	@echo "PASS: test_srfi_252 (31-export check + AOT stdlib + 5 interpreter modes + AOT ELF)"

test_proteus_property: $(COMPILER_DEP) build/proteus_stdlib.o build/proteus_stdlib_gc.o bin/proteus bin/proteus-cng bin/proteus-vm
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm tests/srfi/test_proteus_property.scm > build/test_proteus_property_input.scm
	$(PROTEUS_COMPILER) build/test_proteus_property_input.scm > build/test_proteus_property.s
	$(AS) $(ASFLAGS) build/test_proteus_property.s -o build/test_proteus_property.o
	$(LD) $(LDFLAGS) build/test_proteus_property.o -o build/test_proteus_property
	./build/test_proteus_property
	@echo "=== Running (proteus property) Import Suite (#1179) Across Interpreter Modes ==="
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_proteus_property_import.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF (proteus property) Import Suite (#1179) ==="
	./build/proteus-modular --target=elf -o build/test_proteus_property_import_aot tests/srfi/test_proteus_property_import.scm
	@out=$$(timeout 15 ./build/test_proteus_property_import_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_proteus_property_import_aot -> $$out"; exit 1; }
	@echo "PASS: test_proteus_property (AOT stdlib + 5 interpreter modes + AOT ELF)"

# --- Issue #1180: Cross-Subsystem Property-Based Test Suites ---
test_numeric_tower_pbt: bin/proteus-cng tests/runtime/test_numeric_tower_pbt.scm
	@./bin/proteus-cng tests/runtime/test_numeric_tower_pbt.scm
	@./bin/proteus-cng -e '(let* ((deep? (pbt-deep-mode?)) (runs (pbt-env-runs (if deep? 200 50))) (seed (or (pbt-env-seed #f) (if deep? 118011 118011)))) (if deep? (begin (display "  [PBT] suite=ieee754_binary64 seed=") (display seed) (display " runs=") (display runs) (display " deep=true\n"))) (with-property-seed seed (lambda () (let ((sign-gen (choose-from (quote (0 1)))) (sub-frac-gen (exact-integer-range-generator 1 1048575)) (norm-exp-gen (exact-integer-range-generator 1 2046))) (if (not (test-property/shrink "ieee754-subnormal-roundtrip" (lambda (sgn frac) (let* ((u (ieee754-pack-double sgn 0 (fixnum->bignum frac))) (hx (ieee754-u64->hex-string u)) (u2 (hex-string->ieee754-u64 hx))) (and (ieee754-subnormal? u) (ieee754-finite? u) (not (ieee754-zero? u)) (bignum=? u u2) (call-with-values (lambda () (ieee754-unpack-double u)) (lambda (s e f kind) (and (= s sgn) (= e 0) (eq? kind (quote subnormal)) (= (bignum->fixnum f) frac))))))) (list sign-gen sub-frac-gen) runs)) (exit 1)) (if (not (test-property/shrink "ieee754-normal-str-roundtrip" (lambda (sgn bexp frac) (let* ((u (ieee754-pack-double sgn bexp (fixnum->bignum frac))) (ds (ieee754-u64->string u)) (u2 (string->ieee754-u64 ds))) (and (ieee754-finite? u) (not (ieee754-subnormal? u)) (bignum=? u u2)))) (list sign-gen norm-exp-gen sub-frac-gen) (if deep? 100 20))) (exit 1)) (if (not (and (ieee754-zero? (ieee754-pos-zero)) (ieee754-zero? (ieee754-neg-zero)) (ieee754-infinite? (ieee754-pos-inf)) (ieee754-infinite? (ieee754-neg-inf)) (ieee754-nan? (ieee754-pos-nan)) (ieee754-nan? (ieee754-neg-nan)) (ieee754-subnormal? (hex-string->ieee754-u64 "0000000000000001")) (ieee754-subnormal? (hex-string->ieee754-u64 "000fffffffffffff")) (not (ieee754-subnormal? (hex-string->ieee754-u64 "0010000000000000"))))) (exit 1)) (display " [PASS] ieee754 binary64 bit-level PBT\n")))))'

test_reader_printer_pbt: bin/proteus-cng tests/r7rs/test_reader_printer_pbt.scm
	@./bin/proteus-cng tests/r7rs/test_reader_printer_pbt.scm

build/test_synapse_state_pbt: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o lib/core/stdlib_macros.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm tests/concurrency/test_synapse_state_pbt.scm src/runtime/concurrency/queue.scm src/runtime/concurrency/deque.scm src/runtime/concurrency/channel.scm src/runtime/concurrency/scheduler.scm
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_synapse_state_pbt_input.scm
	@cat lib/core/stdlib_macros.scm lib/core/random.scm lib/core/random_gen.scm lib/core/property.scm lib/core/shrink.scm lib/core/property_ext.scm $(ROOT_DIR)/tests/concurrency/test_synapse_state_pbt.scm >> build/test_synapse_state_pbt_input.scm
	$(PROTEUS_COMPILER) build/test_synapse_state_pbt_input.scm > build/test_synapse_state_pbt.s
	$(AS) $(ASFLAGS) build/test_synapse_state_pbt.s -o build/test_synapse_state_pbt.o
	$(LD) $(LDFLAGS) build/test_synapse_state_pbt.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/test_synapse_state_pbt

test_synapse_state_pbt: build/test_synapse_state_pbt bin/proteus-vm
	@./build/test_synapse_state_pbt < /dev/null
	@./bin/proteus-vm -e '(import (scheme base) (scheme write) (srfi 18) (srfi 27) (srfi 194) (proteus property)) (define (draw-seq seed n) (with-property-seed seed (lambda () (let ((g (exact-integer-range-generator 0 10000))) (let loop ((i 0) (acc (list))) (if (< i n) (loop (+ i 1) (cons (g) acc)) (reverse acc))))))) (define expected-a (draw-seq 11801 16)) (define expected-b (draw-seq 11802 16)) (define res-a (cons #f (list))) (define res-b (cons #f (list))) (define t1 (make-thread (lambda () (set-car! res-a (draw-seq 11801 16))))) (define t2 (make-thread (lambda () (set-car! res-b (draw-seq 11802 16))))) (thread-start! t1) (thread-start! t2) (thread-join! t1) (thread-join! t2) (if (and (equal? (car res-a) expected-a) (equal? (car res-b) expected-b) (not (equal? expected-a expected-b))) (display " [PASS] SRFI 18 task-local current-random-source isolation\n") (begin (display " [FAIL] task-local RNG isolation mismatch\n") (exit 1)))'

test_comparator: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/srfi/test_comparator.scm > build/test_comparator_input.scm
	$(PROTEUS_COMPILER) build/test_comparator_input.scm > build/test_comparator.s
	$(AS) $(ASFLAGS) build/test_comparator.s -o build/test_comparator.o
	$(LD) $(LDFLAGS) build/test_comparator.o -o build/test_comparator
	./build/test_comparator

test_set: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/set.scm tests/srfi/test_set.scm > build/test_set_input.scm
	$(PROTEUS_COMPILER) build/test_set_input.scm > build/test_set.s
	$(AS) $(ASFLAGS) build/test_set.s -o build/test_set.o
	$(LD) $(LDFLAGS) build/test_set.o -o build/test_set
	./build/test_set

test_srfi_41_streams: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/stream.scm tests/srfi/test_srfi_41_streams.scm > build/test_srfi_41_streams_input.scm
	$(PROTEUS_COMPILER) build/test_srfi_41_streams_input.scm > build/test_srfi_41_streams.s
	$(AS) $(ASFLAGS) build/test_srfi_41_streams.s -o build/test_srfi_41_streams.o
	$(LD) $(LDFLAGS) build/test_srfi_41_streams.o -o build/test_srfi_41_streams
	./build/test_srfi_41_streams

test_generator: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/generator.scm tests/srfi/test_generator.scm > build/test_generator_input.scm
	$(PROTEUS_COMPILER) build/test_generator_input.scm > build/test_generator.s
	$(AS) $(ASFLAGS) build/test_generator.s -o build/test_generator.o
	$(LD) $(LDFLAGS) build/test_generator.o -o build/test_generator
	./build/test_generator

test_list_queue_lseq: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/generator.scm lib/core/list-queue.scm lib/core/lseq.scm tests/srfi/test_list_queue_lseq.scm > build/test_list_queue_lseq_input.scm
	$(PROTEUS_COMPILER) build/test_list_queue_lseq_input.scm > build/test_list_queue_lseq.s
	$(AS) $(ASFLAGS) build/test_list_queue_lseq.s -o build/test_list_queue_lseq.o
	$(LD) $(LDFLAGS) build/test_list_queue_lseq.o -o build/test_list_queue_lseq
	./build/test_list_queue_lseq

test_charset: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/charset.scm tests/srfi/test_charset.scm > build/test_charset_input.scm
	$(PROTEUS_COMPILER) build/test_charset_input.scm > build/test_charset.s
	$(AS) $(ASFLAGS) build/test_charset.s -o build/test_charset.o
	$(LD) $(LDFLAGS) build/test_charset.o -o build/test_charset
	./build/test_charset

test_mapping: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/mapping.scm tests/srfi/test_mapping.scm > build/test_mapping_input.scm
	$(PROTEUS_COMPILER) build/test_mapping_input.scm > build/test_mapping.s
	$(AS) $(ASFLAGS) build/test_mapping.s -o build/test_mapping.o
	$(LD) $(LDFLAGS) build/test_mapping.o -o build/test_mapping
	./build/test_mapping

test_ilist_ideque: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) lib/core/ilist.scm lib/core/ideque.scm tests/srfi/test_ilist_ideque.scm > build/test_ilist_ideque_input.scm
	$(PROTEUS_COMPILER) build/test_ilist_ideque_input.scm > build/test_ilist_ideque.s
	$(AS) $(ASFLAGS) build/test_ilist_ideque.s -o build/test_ilist_ideque.o
	$(LD) $(LDFLAGS) build/test_ilist_ideque.o -o build/test_ilist_ideque
	./build/test_ilist_ideque

test_gc_growth: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/runtime/test_gc_growth.scm > build/test_gc_growth_input.scm
	$(PROTEUS_COMPILER) build/test_gc_growth_input.scm > build/test_gc_growth.s
	$(AS) $(ASFLAGS) build/test_gc_growth.s -o build/test_gc_growth.o
	$(LD) $(LDFLAGS) build/test_gc_growth.o -o build/test_gc_growth
	./build/test_gc_growth

test_gc_profile: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/runtime/test_gc_profile.scm > build/test_gc_profile_input.scm
	$(PROTEUS_COMPILER) build/test_gc_profile_input.scm > build/test_gc_profile.s
	$(AS) $(ASFLAGS) build/test_gc_profile.s -o build/test_gc_profile.o
	$(LD) $(LDFLAGS) build/test_gc_profile.o -o build/test_gc_profile
	@echo "--- 1. Testing Default (Standard) Profile ---"
	env -u PROTEUS_GC_PROFILE ./build/test_gc_profile
	@echo "--- 2. Testing PROTEUS_GC_PROFILE=compiler ---"
	PROTEUS_GC_PROFILE=compiler ./build/test_gc_profile
	@echo "--- 2b. Testing PROTEUS_GC_PROFILE=compiler with PROTEUS_COMPILER_ARENA_MB=2048 & 1024 ---"
	PROTEUS_GC_PROFILE=compiler PROTEUS_COMPILER_ARENA_MB=2048 ./build/test_gc_profile
	PROTEUS_GC_PROFILE=compiler PROTEUS_COMPILER_ARENA_MB=1024 ./build/test_gc_profile
	@echo "--- 3. Testing PROTEUS_GC_PROFILE=server ---"
	PROTEUS_GC_PROFILE=server ./build/test_gc_profile

test_gc_hybrid: $(COMPILER_DEP)
	@mkdir -p build
	cat $(PROTEUS_STD_LIBS) tests/runtime/test_gc_hybrid.scm > build/test_gc_hybrid_input.scm
	$(PROTEUS_COMPILER) build/test_gc_hybrid_input.scm > build/test_gc_hybrid.s
	$(AS) $(ASFLAGS) build/test_gc_hybrid.s -o build/test_gc_hybrid.o
	$(LD) $(LDFLAGS) build/test_gc_hybrid.o -o build/test_gc_hybrid
	@echo "--- 1. Testing Hybrid Exact-Conservative Scanning (Standard) ---"
	./build/test_gc_hybrid
	@echo "--- 2. Testing Hybrid Scanning with DEBUG_GC=1 ---"
	DEBUG_GC=1 ./build/test_gc_hybrid

GC_STRESS_C_LIBS = lib/core/list.scm lib/core/predicates.scm lib/core/bignum.scm lib/core/math.scm \
                   lib/core/char.scm lib/core/string.scm lib/core/vector.scm \
                   lib/core/continuation.scm lib/core/exception.scm

test_gc_stress: $(COMPILER_DEP)
	@mkdir -p build
	@echo "--- 1. Testing Native x86-64 Backend with PROTEUS_GC_STRESS=1 ---"
	cat $(PROTEUS_STD_LIBS) tests/runtime/test_gc_stress.scm > build/test_gc_stress_input.scm
	$(PROTEUS_COMPILER) build/test_gc_stress_input.scm > build/test_gc_stress_native.s
	$(AS) $(ASFLAGS) build/test_gc_stress_native.s -o build/test_gc_stress_native.o
	$(LD) $(LDFLAGS) build/test_gc_stress_native.o -o build/test_gc_stress_native
	@out="$$(PROTEUS_GC_STRESS=1 ./build/test_gc_stress_native)"; printf '%s\n' "$$out"; \
	printf '%s\n' "$$out" | grep -q '\[RESULT\] gc-stress:' && ! printf '%s\n' "$$out" | grep -q '\[FAILED\]'
	@echo "--- 2. Testing Native x86-64 Backend with (!gc stress) Directive ---"
	echo '(!gc stress)' > build/test_gc_stress_directive_input.scm
	cat $(PROTEUS_STD_LIBS) tests/runtime/test_gc_stress.scm >> build/test_gc_stress_directive_input.scm
	$(PROTEUS_COMPILER) build/test_gc_stress_directive_input.scm > build/test_gc_stress_directive.s
	$(AS) $(ASFLAGS) build/test_gc_stress_directive.s -o build/test_gc_stress_directive.o
	$(LD) $(LDFLAGS) build/test_gc_stress_directive.o -o build/test_gc_stress_directive
	@out="$$(./build/test_gc_stress_directive)"; printf '%s\n' "$$out"; \
	printf '%s\n' "$$out" | grep -q '\[RESULT\] gc-stress:' && ! printf '%s\n' "$$out" | grep -q '\[FAILED\]'
	@echo "--- 3. Testing Portable C Backend with PROTEUS_GC_STRESS=1 ---"
	echo '(!target c)' > build/test_gc_stress_c_input.scm
	cat $(GC_STRESS_C_LIBS) tests/runtime/test_gc_stress.scm >> build/test_gc_stress_c_input.scm
	$(PROTEUS_COMPILER) build/test_gc_stress_c_input.scm > build/test_gc_stress_c.c
	$(CC) $(CFLAGS) build/test_gc_stress_c.c -o build/test_gc_stress_c
	@out="$$(PROTEUS_GC_STRESS=1 ./build/test_gc_stress_c)"; printf '%s\n' "$$out"; \
	printf '%s\n' "$$out" | grep -q '\[RESULT\] gc-stress:' && ! printf '%s\n' "$$out" | grep -q '\[FAILED\]'
	@echo "--- 4. Testing Portable C Backend with (!gc stress) Directive ---"
	echo '(!target c)' > build/test_gc_stress_c_directive_input.scm
	echo '(!gc stress)' >> build/test_gc_stress_c_directive_input.scm
	cat $(GC_STRESS_C_LIBS) tests/runtime/test_gc_stress.scm >> build/test_gc_stress_c_directive_input.scm
	$(PROTEUS_COMPILER) build/test_gc_stress_c_directive_input.scm > build/test_gc_stress_c_directive.c
	$(CC) $(CFLAGS) build/test_gc_stress_c_directive.c -o build/test_gc_stress_c_directive
	@out="$$(./build/test_gc_stress_c_directive)"; printf '%s\n' "$$out"; \
	printf '%s\n' "$$out" | grep -q '\[RESULT\] gc-stress:' && ! printf '%s\n' "$$out" | grep -q '\[FAILED\]'

# --- JIT Component Tests (94 Tests) ---
build/test_delimcc_runner.scm: src/jit/core/delimcc.scm $(PASS_COMMON) tests/jit/test_delimcc.scm
	@mkdir -p build
	cat $^ > $@

test_delimcc: build/test_delimcc_runner.scm
	@$(RUN_SCHEME) build/test_delimcc_runner.scm

build/test_tracer_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm $(PASS_COMMON) tests/jit/test_tracer.scm
	@mkdir -p build
	cat $^ > $@

test_tracer: build/test_tracer_runner.scm
	@$(RUN_SCHEME) build/test_tracer_runner.scm

build/test_jit_tracer_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/bridge/to_lir.scm $(PASS_COMMON) tests/jit/test_jit_tracer.scm
	@mkdir -p build
	cat $^ > $@

test_jit_tracer: build/test_jit_tracer_runner.scm
	@$(RUN_SCHEME) build/test_jit_tracer_runner.scm

build/test_auto_instrument_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/tracer/auto_instrument.scm $(PASS_COMMON) tests/jit/test_auto_instrument.scm
	@mkdir -p build
	cat $^ > $@

test_auto_instrument: build/test_auto_instrument_runner.scm
	@$(RUN_SCHEME) build/test_auto_instrument_runner.scm

build/test_jit_annotations_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/core/annotations.scm src/jit/tracer/auto_instrument.scm $(PASS_COMMON) tests/jit/test_jit_annotations.scm
	@mkdir -p build
	cat $^ > $@

test_jit_annotations: build/test_jit_annotations_runner.scm
	@$(RUN_SCHEME) build/test_jit_annotations_runner.scm

build/test_optimizer_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm $(PASS_COMMON) tests/jit/test_optimizer.scm
	@mkdir -p build
	cat $^ > $@

test_optimizer: build/test_optimizer_runner.scm
	@$(RUN_SCHEME) build/test_optimizer_runner.scm

build/test_jit_optimizer_runner.scm: src/jit/core/delimcc.scm src/jit/core/annotations.scm src/jit/tracer/tracer.scm src/jit/tracer/auto_instrument.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm $(PASS_COMMON) tests/jit/test_jit_optimizer.scm
	@mkdir -p build
	cat $^ > $@

test_jit_optimizer: build/test_jit_optimizer_runner.scm
	@$(RUN_SCHEME) build/test_jit_optimizer_runner.scm

build/test_jit_buffer_runner.scm: lib/core/bytevector.scm src/backends/common/elf64_builder.scm src/backends/common/dwarf4_builder.scm src/backends/x86_64/144a_x86_assembler.scm src/jit/core/delimcc.scm src/jit/core/annotations.scm src/jit/tracer/tracer.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/bridge/to_lir.scm $(PASS_COMMON) tests/jit/test_jit_buffer.scm
	@mkdir -p build
	cat $^ > $@

test_jit_buffer: build/test_jit_buffer_runner.scm
	@$(RUN_SCHEME) build/test_jit_buffer_runner.scm

build/test_bridge_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/bridge/to_lir.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm $(PASS_COMMON) tests/jit/test_bridge.scm
	@mkdir -p build
	cat $^ > $@

test_bridge: build/test_bridge_runner.scm
	@$(RUN_SCHEME) build/test_bridge_runner.scm

build/test_examples_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/bridge/to_lir.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm src/jit/examples/tiny_vm.scm src/jit/examples/scheme_eval.scm $(PASS_COMMON) tests/jit/test_examples.scm
	@mkdir -p build
	cat $^ > $@

test_examples: build/test_examples_runner.scm
	@$(RUN_SCHEME) build/test_examples_runner.scm

build/test_guard_elimination_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/bridge/to_lir.scm src/jit/runtime/deopt.scm src/jit/runtime/jit_buffer.scm $(PASS_COMMON) tests/jit/test_guard_elimination.scm
	@mkdir -p build
	cat $^ > $@

test_guard_elimination: build/test_guard_elimination_runner.scm
	@$(RUN_SCHEME) build/test_guard_elimination_runner.scm

test_jit: test_delimcc test_tracer test_jit_tracer test_auto_instrument test_jit_annotations test_optimizer test_jit_optimizer test_jit_buffer test_guard_elimination test_bridge test_examples

build/demo_runner.scm: src/jit/core/delimcc.scm src/jit/tracer/tracer.scm src/jit/optimizer/pe.scm src/jit/optimizer/virtuals.scm src/jit/bridge/to_lir.scm src/jit/runtime/jit_buffer.scm src/jit/examples/tiny_vm.scm src/jit/examples/scheme_eval.scm src/jit/examples/demo.scm
	@mkdir -p build
	cat $^ > $@

demo: build/demo_runner.scm
	@$(RUN_SCHEME) build/demo_runner.scm

test_bytecode_vm: bin/proteus-vm src/vm/bytecode_isa.scm tests/compiler/test_bytecode_vm.scm tests/compiler/test_bytecode_vm_verifier.scm
	@mkdir -p build
	@echo "=== [1/4] Static Bytecode Verifier Security Tests (CWE-125/787/829) ==="
	cat src/vm/bytecode_isa.scm tests/compiler/test_bytecode_vm_verifier.scm > build/test_bytecode_vm_verifier_runner.scm
	@$(RUN_SCHEME) build/test_bytecode_vm_verifier_runner.scm
	@echo "=== [2/4] Standalone bin/proteus-vm E2E R7RS Functional Suite ==="
	@res="$$(./bin/proteus-vm -p tests/compiler/test_bytecode_vm.scm)"; \
	echo "bin/proteus-vm result: $$res"; \
	test "$$res" = "PASS"
	@echo "=== [3/4] Fuel Limit Exhaustion Check (CWE-400) ==="
	@if ./bin/proteus-vm --fuel 200 -p -e "(let loop () (loop))" >/dev/null 2>&1; then \
		echo "ERROR: Expected --fuel 200 infinite loop to fail"; exit 1; \
	else \
		echo "PASS: Fuel limit cleanly halted infinite loop (CWE-400)"; \
	fi
	@echo "=== [4/4] Bounded VM Resource Limit Overrides & Fail-Closed Guards (#1068) ==="
	@if ./bin/proteus-vm --fuel -1 -p -e "(+ 1 1)" >/dev/null 2>&1; then echo "FAIL: --fuel -1 must fail closed"; exit 1; fi
	@if ./bin/proteus-vm --max-stack 0 -p -e "(+ 1 1)" >/dev/null 2>&1; then echo "FAIL: --max-stack 0 must fail closed"; exit 1; fi
	@if ./bin/proteus-vm --max-stack 99999999 -p -e "(+ 1 1)" >/dev/null 2>&1; then echo "FAIL: over-cap --max-stack must fail closed"; exit 1; fi
	@if PROTEUS_VM_MAX_STACK=bad ./bin/proteus-vm -p -e "(+ 1 1)" >/dev/null 2>&1; then echo "FAIL: invalid PROTEUS_VM_MAX_STACK must fail closed"; exit 1; fi
	@if ./bin/proteus-vm -p -e "(letrec ((f (lambda (n) (if (= n 0) 0 (+ 1 (f (- n 1))))))) (f 5000))" >/dev/null 2>&1; then \
		echo "FAIL: default VM stack/call-depth limit must halt depth 5000"; exit 1; \
	fi
	@res_cli="$$(./bin/proteus-vm --max-stack 65536 --fuel unlimited -p -e "(letrec ((f (lambda (n) (if (= n 0) 0 (+ 1 (f (- n 1))))))) (f 5000))")"; \
	test "$$res_cli" = "5000" || { echo "FAIL: --max-stack 65536 -> $$res_cli"; exit 1; }
	@res_env="$$(PROTEUS_VM_MAX_STACK=65536 PROTEUS_VM_FUEL=unlimited ./bin/proteus-vm -p -e "(letrec ((f (lambda (n) (if (= n 0) 0 (+ 1 (f (- n 1))))))) (f 5000))")"; \
	test "$$res_env" = "5000" || { echo "FAIL: PROTEUS_VM_MAX_STACK=65536 -> $$res_env"; exit 1; }
	@echo "  [PASS] VM bounded resource limit overrides & CWE-400 fail-closed checks passed"

test_interpreter_resource_limits: bin/proteus-vm bin/proteus bin/proteus-cng
	@echo "=== Testing Interpreter Resource Limits & Bootstrap Profiles (#1068) ==="
	@res_cng="$$(PROTEUS_GC_PROFILE=compiler PROTEUS_CNG_PROFILE=bootstrap ./bin/proteus-cng -p -e "(+ 20 22)")"; \
	test "$$res_cng" = "42" || { echo "FAIL: CNG bootstrap profile -> $$res_cng"; exit 1; }
	@if PROTEUS_CNG_PROFILE=invalid ./bin/proteus-cng -p -e "(+ 1 1)" >/dev/null 2>&1; then \
		echo "FAIL: invalid PROTEUS_CNG_PROFILE must fail closed"; exit 1; \
	fi
	@if PROTEUS_CNG_MAX_SLAB_BYTES=999999999999 ./bin/proteus-cng -p -e "(+ 1 1)" >/dev/null 2>&1; then \
		echo "FAIL: over-cap PROTEUS_CNG_MAX_SLAB_BYTES must fail closed"; exit 1; \
	fi
	@res_jit="$$(PROTEUS_GC_PROFILE=compiler PROTEUS_VM_MAX_STACK=65536 PROTEUS_VM_FUEL=unlimited ./bin/proteus --mode=tiered --tier1-threshold 999999 -p -e "(letrec ((f (lambda (n) (if (= n 0) 0 (+ 1 (f (- n 1))))))) (f 5000))")"; \
	test "$$res_jit" = "5000" || { echo "FAIL: proteus tiered deep recursion -> $$res_jit"; exit 1; }
	@echo "  [PASS] Interpreter resource limits & bootstrap profile checks passed"

test_interpreter_output_modes: bin/proteus-vm bin/proteus bin/proteus-cng
	@echo "=== Testing Silent Default, -p/--print-result & --stats/-v Stderr Across All 4 Modes (#1075) ==="
	@mkdir -p build/cli1075
	@printf '(define x 42)\n(+ x 1)\n' > build/cli1075/probe.scm
	@for cmd in "./bin/proteus-vm" "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus-cng"; do \
		$$cmd build/cli1075/probe.scm >build/cli1075/out.txt 2>build/cli1075/err.txt || { echo "FAIL: $$cmd default file"; exit 1; }; \
		test ! -s build/cli1075/out.txt && test ! -s build/cli1075/err.txt || { echo "FAIL: $$cmd default file not silent"; cat build/cli1075/out.txt build/cli1075/err.txt; exit 1; }; \
		$$cmd -e '(define x 42) (+ x 1)' >build/cli1075/out.txt 2>build/cli1075/err.txt || { echo "FAIL: $$cmd default -e"; exit 1; }; \
		test ! -s build/cli1075/out.txt && test ! -s build/cli1075/err.txt || { echo "FAIL: $$cmd default -e not silent"; exit 1; }; \
		rp=$$($$cmd -p build/cli1075/probe.scm 2>build/cli1075/err.txt); \
		test "$$rp" = "43" && test ! -s build/cli1075/err.txt || { echo "FAIL: $$cmd -p -> [$$rp]"; exit 1; }; \
		rpl=$$($$cmd --print-result -e '(define x 42) (+ x 1)' 2>build/cli1075/err.txt); \
		test "$$rpl" = "43" && test ! -s build/cli1075/err.txt || { echo "FAIL: $$cmd --print-result -> [$$rpl]"; exit 1; }; \
		$$cmd --stats build/cli1075/probe.scm >build/cli1075/out.txt 2>build/cli1075/err.txt || { echo "FAIL: $$cmd --stats"; exit 1; }; \
		test ! -s build/cli1075/out.txt || { echo "FAIL: $$cmd --stats polluted stdout"; cat build/cli1075/out.txt; exit 1; }; \
		grep -q "Stats" build/cli1075/err.txt || { echo "FAIL: $$cmd --stats missing stderr Stats"; cat build/cli1075/err.txt; exit 1; }; \
		$$cmd -v build/cli1075/probe.scm >build/cli1075/out.txt 2>build/cli1075/err.txt || { echo "FAIL: $$cmd -v"; exit 1; }; \
		test ! -s build/cli1075/out.txt && grep -q "Stats" build/cli1075/err.txt || { echo "FAIL: $$cmd -v bad stdio"; exit 1; }; \
		rps=$$($$cmd -p --stats build/cli1075/probe.scm 2>build/cli1075/err.txt); \
		test "$$rps" = "43" && grep -q "Stats" build/cli1075/err.txt || { echo "FAIL: $$cmd -p --stats -> [$$rps]"; exit 1; }; \
		$$cmd -q build/cli1075/probe.scm >build/cli1075/out.txt 2>build/cli1075/err.txt || { echo "FAIL: $$cmd -q"; exit 1; }; \
		test ! -s build/cli1075/out.txt && test ! -s build/cli1075/err.txt || { echo "FAIL: $$cmd -q must be silent"; exit 1; }; \
		$$cmd --script build/cli1075/probe.scm >build/cli1075/out.txt 2>build/cli1075/err.txt || { echo "FAIL: $$cmd --script"; exit 1; }; \
		test ! -s build/cli1075/out.txt && test ! -s build/cli1075/err.txt || { echo "FAIL: $$cmd --script must be silent"; exit 1; }; \
		rex=$$($$cmd -p -e '(begin (display "hello\n") (exit 0))'); \
		test "$$rex" = "hello" || { echo "FAIL: $$cmd -p + exit 0 -> [$$rex]"; exit 1; }; \
		echo "  [PASS] $$cmd (silent default/-p/--stats/-v/-q/--script/(exit 0)) -> PASS"; \
	done

test_interpreter_gauche_compat_cli: bin/proteus-vm bin/proteus bin/proteus-cng tools/r7rs_define_macro_loader.scm
	@echo "=== Testing Gauche/Chibi Compat CLI Options (-l/-e/-I/-A/-F) & Auto (command-line) Shift Across All 4 Modes (#1074) ==="
	@mkdir -p build/cli1074/dir_a build/cli1074/dir_b
	@printf '(define x 42)\n' > build/cli1074/preload.scm
	@printf '(define lib-origin (quote from-a))\n' > build/cli1074/dir_a/lib_probe_1074.scm
	@printf '(define lib-origin (quote from-b))\n' > build/cli1074/dir_b/lib_probe_1074.scm
	@printf '(define only-b-val 77)\n' > build/cli1074/dir_b/only_b_1074.scm
	@printf '(define inc-origin (quote inc-from-a))\n' > build/cli1074/dir_a/inc_probe_1074.scm
	@printf '(define inc-origin (quote inc-from-b))\n' > build/cli1074/dir_b/inc_probe_1074.scm
	@printf '(command-line)\n' > build/cli1074/main_args.scm
	@printf '(begin (write (command-line)) (newline))\n' > build/cli1074/loader_target.scm
	@for cmd in "./bin/proteus-vm" "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus-cng"; do \
		rm -f build/cli1074/err.txt; \
		r1=$$($$cmd -p -l build/cli1074/preload.scm -e '(set! x (+ x 10))' -e 'x'); \
		test "$$r1" = "52" || { echo "FAIL: $$cmd -l/-e/-e -> $$r1"; exit 1; }; \
		r2=$$($$cmd -p -e '(define y 10)' -e '(set! y (* y 3))' -l build/cli1074/preload.scm -e '(+ y x)'); \
		test "$$r2" = "72" || { echo "FAIL: $$cmd interleaved -e/-e/-l/-e -> $$r2"; exit 1; }; \
		r3=$$($$cmd -p -I build/cli1074/dir_a -A build/cli1074/dir_b -l lib_probe_1074.scm -e 'lib-origin'); \
		test "$$r3" = "from-a" || { echo "FAIL: $$cmd -I vs -A load -> $$r3"; exit 1; }; \
		r4=$$($$cmd -p -A build/cli1074/dir_b -l only_b_1074.scm -e 'only-b-val'); \
		test "$$r4" = "77" || { echo "FAIL: $$cmd -A load -> $$r4"; exit 1; }; \
		r5=$$($$cmd -p -F my-custom-1074 -e '(list (and (memq (quote my-custom-1074) (features)) #t) (cond-expand (my-custom-1074 (quote yes)) (else (quote no))))'); \
		test "$$r5" = "(#t yes)" || { echo "FAIL: $$cmd -F add -> $$r5"; exit 1; }; \
		r6=$$($$cmd -p -F -r7rs -e '(list (and (memq (quote r7rs) (features)) #t) (cond-expand (r7rs (quote has)) (else (quote gone))))'); \
		test "$$r6" = "(#f gone)" || { echo "FAIL: $$cmd -F remove -> $$r6"; exit 1; }; \
		r7=$$($$cmd -p -I build/cli1074/dir_a build/cli1074/main_args.scm -o out.s --foo bar); \
		test "$$r7" = '("build/cli1074/main_args.scm" "-o" "out.s" "--foo" "bar")' || { echo "FAIL: $$cmd (command-line) shift -> $$r7"; exit 1; }; \
		r8=$$(PROTEUS_LOADER_SILENT=1 $$cmd -p -I build/cli1074/dir_a -F my-custom-1074 tools/r7rs_define_macro_loader.scm build/cli1074/loader_target.scm --flag arg1); \
		echo "$$r8" | grep -q '("build/cli1074/loader_target.scm" "--flag" "arg1")' || { echo "FAIL: $$cmd loader (command-line) -> $$r8"; exit 1; }; \
		if $$cmd -l /nonexistent/missing_1074.scm -e '1' >build/cli1074/out.txt 2>build/cli1074/err.txt; then echo "FAIL: $$cmd missing -l must fail"; exit 1; fi; \
		test ! -s build/cli1074/out.txt && test -s build/cli1074/err.txt || { echo "FAIL: $$cmd missing -l polluted stdout or empty stderr"; exit 1; }; \
		if $$cmd -F "" -e '1' >build/cli1074/out.txt 2>build/cli1074/err.txt; then echo "FAIL: $$cmd empty -F must fail"; exit 1; fi; \
		test ! -s build/cli1074/out.txt && test -s build/cli1074/err.txt || { echo "FAIL: $$cmd empty -F bad stdio"; exit 1; }; \
		if $$cmd -F "-" -e '1' >build/cli1074/out.txt 2>build/cli1074/err.txt; then echo "FAIL: $$cmd dash -F must fail"; exit 1; fi; \
		test ! -s build/cli1074/out.txt && test -s build/cli1074/err.txt || { echo "FAIL: $$cmd dash -F bad stdio"; exit 1; }; \
		if $$cmd -F "bad feat" -e '1' >build/cli1074/out.txt 2>build/cli1074/err.txt; then echo "FAIL: $$cmd whitespace -F must fail"; exit 1; fi; \
		test ! -s build/cli1074/out.txt && test -s build/cli1074/err.txt || { echo "FAIL: $$cmd whitespace -F bad stdio"; exit 1; }; \
		if $$cmd -I "" -e '1' >build/cli1074/out.txt 2>build/cli1074/err.txt; then echo "FAIL: $$cmd empty -I must fail"; exit 1; fi; \
		test ! -s build/cli1074/out.txt && test -s build/cli1074/err.txt || { echo "FAIL: $$cmd empty -I bad stdio"; exit 1; }; \
		echo "  [PASS] $$cmd (-l/multi -e/-I/-A/-F/(command-line)/loader/neg-guards) -> PASS"; \
	done
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus-cng"; do \
		ri=$$($$cmd -p -I build/cli1074/dir_a -A build/cli1074/dir_b -e '(include "inc_probe_1074.scm")' -e 'inc-origin'); \
		test "$$ri" = "inc-from-a" || { echo "FAIL: $$cmd -I include -> $$ri"; exit 1; }; \
		echo "  [PASS] $$cmd (-I include search path) -> PASS"; \
	done

test_interpreter_cli_common: bin/proteus-vm bin/proteus bin/proteus-cng
	@echo "=== Testing Unified CLI Parser & Core Options Across All 4 Modes (#1073) ==="
	@mkdir -p build
	@printf '(+ 40 2)\n' > build/cli_1073_probe.scm
	@for cmd in "./bin/proteus-vm" "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus-cng"; do \
		$$cmd -h >build/out_1073.txt 2>build/err_1073.txt || { echo "FAIL: $$cmd -h"; exit 1; }; \
		grep -q "Usage:" build/out_1073.txt || { echo "FAIL: $$cmd -h missing Usage:"; exit 1; }; \
		$$cmd --help >build/out_1073.txt 2>build/err_1073.txt || { echo "FAIL: $$cmd --help"; exit 1; }; \
		grep -q "Usage:" build/out_1073.txt || { echo "FAIL: $$cmd --help missing Usage:"; exit 1; }; \
		$$cmd -V >build/out_1073.txt 2>build/err_1073.txt || { echo "FAIL: $$cmd -V"; exit 1; }; \
		grep -q "Proteus" build/out_1073.txt && grep -q "2.0" build/out_1073.txt || { echo "FAIL: $$cmd -V invalid"; cat build/out_1073.txt; exit 1; }; \
		$$cmd --version >build/out_1073.txt 2>build/err_1073.txt || { echo "FAIL: $$cmd --version"; exit 1; }; \
		grep -q "Proteus" build/out_1073.txt && grep -q "2.0" build/out_1073.txt || { echo "FAIL: $$cmd --version invalid"; cat build/out_1073.txt; exit 1; }; \
		if $$cmd --unknown-opt-1073 >build/out_1073.txt 2>build/err_1073.txt; then echo "FAIL: $$cmd unknown opt must fail"; exit 1; fi; \
		test ! -s build/out_1073.txt || { echo "FAIL: $$cmd unknown opt polluted stdout"; exit 1; }; \
		test -s build/err_1073.txt || { echo "FAIL: $$cmd unknown opt empty stderr"; exit 1; }; \
		r0=$$($$cmd --fuel 0 -p -e "(+ 20 22)"); test "$$r0" = "42" || { echo "FAIL: $$cmd --fuel 0 -> $$r0"; exit 1; }; \
		ru=$$($$cmd --fuel unlimited -p -e "(+ 20 22)"); test "$$ru" = "42" || { echo "FAIL: $$cmd --fuel unlimited -> $$ru"; exit 1; }; \
		if $$cmd --fuel -1 -p -e "(+ 1 1)" >build/out_1073.txt 2>build/err_1073.txt; then echo "FAIL: $$cmd --fuel -1 must fail"; exit 1; fi; \
		test ! -s build/out_1073.txt && test -s build/err_1073.txt || { echo "FAIL: $$cmd --fuel -1 bad stdio"; exit 1; }; \
		if $$cmd --max-stack 100 -p -e "(+ 1 1)" >build/out_1073.txt 2>build/err_1073.txt; then echo "FAIL: $$cmd --max-stack 100 must fail"; exit 1; fi; \
		test ! -s build/out_1073.txt && test -s build/err_1073.txt || { echo "FAIL: $$cmd --max-stack 100 bad stdio"; exit 1; }; \
		rb=$$($$cmd -p build/cli_1073_probe.scm --unknown-script-flag); test "$$rb" = "42" || { echo "FAIL: $$cmd script boundary -> $$rb"; exit 1; }; \
		echo "  [PASS] $$cmd (-h/-V/unknown-opt/--fuel 0|--fuel -1/--max-stack 100/script-boundary) -> PASS"; \
	done

test_interpreter_stdout_exit: bin/proteus-vm bin/proteus bin/proteus-cng tools/r7rs_define_macro_loader.scm
	@echo "=== Testing Clean Stdout, Stderr Routing & R7RS Exit Normalization Across All 4 Modes (#1071) ==="
	@mkdir -p build
	@printf '(display ".text\\n")\n' > build/dm_silent_probe.scm
	@for cmd in "./bin/proteus-vm" "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus-cng"; do \
		$$cmd -e "(exit)" >/dev/null 2>&1 || { echo "FAIL: $$cmd (exit)"; exit 1; }; \
		$$cmd -e "(exit #t)" >/dev/null 2>&1 || { echo "FAIL: $$cmd (exit #t)"; exit 1; }; \
		$$cmd -e "(exit 0)" >/dev/null 2>&1 || { echo "FAIL: $$cmd (exit 0)"; exit 1; }; \
		if $$cmd -e "(exit #f)" >/dev/null 2>&1; then echo "FAIL: $$cmd (exit #f) must exit 1"; exit 1; fi; \
		if $$cmd -e "(exit 1)" >/dev/null 2>&1; then echo "FAIL: $$cmd (exit 1) must exit 1"; exit 1; fi; \
		$$cmd -e "(eval '(exit) (interaction-environment))" >/dev/null 2>&1 || { echo "FAIL: $$cmd eval (exit)"; exit 1; }; \
		$$cmd -e "(eval '(exit #t) (interaction-environment))" >/dev/null 2>&1 || { echo "FAIL: $$cmd eval (exit #t)"; exit 1; }; \
		if $$cmd -e "(eval '(exit #f) (interaction-environment))" >/dev/null 2>&1; then echo "FAIL: $$cmd eval (exit #f) must exit 1"; exit 1; fi; \
		out_scr=$$($$cmd --script -e '(display ".text\n")'); \
		test "$$out_scr" = ".text" || { echo "FAIL: $$cmd --script stdout -> [$$out_scr]"; exit 1; }; \
		out_sil=$$(PROTEUS_LOADER_SILENT=1 PROTEUS_LOADER_TARGET=build/dm_silent_probe.scm $$cmd tools/r7rs_define_macro_loader.scm); \
		test "$$out_sil" = ".text" || { echo "FAIL: $$cmd PROTEUS_LOADER_SILENT=1 stdout -> [$$out_sil]"; exit 1; }; \
		if $$cmd /nonexistent/proteus_missing_1071.scm >build/out_1071.txt 2>build/err_1071.txt; then \
			echo "FAIL: $$cmd missing file must fail"; exit 1; \
		fi; \
		test ! -s build/out_1071.txt || { echo "FAIL: $$cmd missing file polluted stdout"; cat build/out_1071.txt; exit 1; }; \
		test -s build/err_1071.txt || { echo "FAIL: $$cmd missing file emitted empty stderr"; exit 1; }; \
		echo "  [PASS] $$cmd (exit codes, --script, PROTEUS_LOADER_SILENT, stderr routing) -> PASS"; \
	done

test_run_r7rs_jit_cng: bin/proteus
	./bin/proteus -l tests/r7rs/run_r7rs_jit_cng_core.scm tests/r7rs/test_run_r7rs_jit_cng.scm
	./bin/proteus -l tests/r7rs/run_r7rs_jit_cng_core.scm tests/r7rs/run_r7rs_jit_cng.scm --help >/dev/null

test_r7rs_jit_cng: bin/proteus bin/proteus-cng bin/proteus-vm
	./bin/proteus -l tests/r7rs/run_r7rs_jit_cng_core.scm tests/r7rs/run_r7rs_jit_cng.scm --include-vm --include-no-jit --strict
	@echo "=== Running Issue #1063 Regression Suite Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus -p" "./bin/proteus --no-jit -p" "./bin/proteus-cng -p" "./bin/proteus-vm -p"; do \
		out=$$($$cmd tests/r7rs/test_r7rs_conformance_regressions.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done

test_r7rs_vm_cng: bin/proteus bin/proteus-cng bin/proteus-vm
	./bin/proteus -l tests/r7rs/run_r7rs_jit_cng_core.scm tests/r7rs/run_r7rs_jit_cng.scm --include-vm --strict

test_r7rs_aot: bin/proteus bin/proteus-cng
	./bin/proteus -l tests/r7rs/run_r7rs_jit_cng_core.scm tests/r7rs/run_r7rs_jit_cng.scm --only-pure-aot --strict
	@echo "=== Running Issue #1064 Pure-AOT Regression Suite ==="
	@out=$$(./bin/proteus-cng --pure-aot -p tests/r7rs/test_r7rs_aot_regressions.scm | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: proteus-cng --pure-aot -> $$out"; exit 1; }; \
	echo "  [PASS] ./bin/proteus-cng --pure-aot -p -> PASS"

test_r7rs_define_macro_loader: bin/proteus bin/proteus-cng bin/proteus-vm tools/r7rs_define_macro_loader.scm tests/r7rs/test_r7rs_define_macro_loader.scm
	@echo "=== [1/6] Testing R7RS define-macro Loader Across All 4 Interpreter Modes (#1067) ==="
	@for cmd in "./bin/proteus-vm -p" "./bin/proteus -p" "./bin/proteus --no-jit -p" "./bin/proteus-cng -p"; do \
		out=$$(PROTEUS_LOADER_TARGET=tests/r7rs/test_r7rs_define_macro_loader.scm $$cmd tools/r7rs_define_macro_loader.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd (loader) -> PASS"; \
	done
	@echo "=== [2/6] Verifying Dump Mode (PROTEUS_LOADER_DUMP=1) ==="
	@mkdir -p build
	@PROTEUS_LOADER_DUMP=1 PROTEUS_LOADER_TARGET=tests/r7rs/test_r7rs_define_macro_loader.scm ./bin/proteus-vm tools/r7rs_define_macro_loader.scm > build/dm_loader_dump.scm
	@test -s build/dm_loader_dump.scm || { echo "FAIL: empty dump output"; exit 1; }
	@if grep -q "^(define-macro " build/dm_loader_dump.scm; then echo "FAIL: unexpanded top-level define-macro in dump"; exit 1; fi
	@dump_res=$$(./bin/proteus-vm -p build/dm_loader_dump.scm | tail -n 1); \
	test "$$dump_res" = "PASS" || { echo "FAIL: standalone dump execution -> $$dump_res"; exit 1; }; \
	echo "  [PASS] Dump output non-empty, stripped of top-level define-macro, and standalone PASS"
	@echo "=== [3/6] Verifying CWE-400 Cyclic Macro Depth Guard (> 256) ==="
	@printf "(define-macro (dm-cyc x) (list 'dm-cyc x))\n(dm-cyc 1)\n" > build/dm_cyclic_test.scm
	@if PROTEUS_LOADER_TARGET=build/dm_cyclic_test.scm ./bin/proteus-vm tools/r7rs_define_macro_loader.scm > build/dm_cyclic_out.txt 2>&1; then \
		echo "FAIL: cyclic macro should have failed"; exit 1; \
	fi
	@grep -q "CWE-400" build/dm_cyclic_out.txt || { echo "FAIL: expected CWE-400 diagnostic"; cat build/dm_cyclic_out.txt; exit 1; }
	@echo "  [PASS] Cyclic macro halted with CWE-400 guard"
	@echo "=== [4/6] Verifying Fail-Closed Behavior on Missing Input File ==="
	@if PROTEUS_LOADER_TARGET=/nonexistent/proteus_no_such_file.scm ./bin/proteus-vm tools/r7rs_define_macro_loader.scm >/dev/null 2>&1; then \
		echo "FAIL: missing file should fail closed"; exit 1; \
	fi
	@echo "  [PASS] Missing input file failed closed"
	@echo "=== [5/6] Testing R7RS sys-* Compat Shims Across All 4 Interpreter Modes (#1069) ==="
	@if [ -f tests/r7rs/test_r7rs_sys_compat_shim.scm ]; then \
		mkdir -p build; \
		for cmd in "./bin/proteus-vm -p" "./bin/proteus -p" "./bin/proteus --no-jit -p" "./bin/proteus-cng -p"; do \
			out=$$(PROTEUS_LOADER_COMPAT=1 PROTEUS_COMPAT_TEST_VAR=compat-ok PROTEUS_LOADER_TARGET=tests/r7rs/test_r7rs_sys_compat_shim.scm $$cmd tools/r7rs_define_macro_loader.scm | tail -n 1); \
			test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
			echo "  [PASS] $$cmd (sys-* compat) -> PASS"; \
		done; \
	else \
		echo "  [SKIP] tests/r7rs/test_r7rs_sys_compat_shim.scm not present (tracked under #1069)"; \
	fi
	@echo "=== [6/6] Testing Loader (command-line) Argument Shift Across All 4 Modes (#1070) ==="
	@mkdir -p build
	@printf "(command-line)\n" > build/dm_argv_probe.scm
	@for cmd in "./bin/proteus-vm -p" "./bin/proteus -p" "./bin/proteus --no-jit -p" "./bin/proteus-cng -p"; do \
		out_a=$$(PROTEUS_LOADER_TARGET=build/dm_argv_probe.scm $$cmd tools/r7rs_define_macro_loader.scm -- -o out.s --target-elf -e x input.scm | tail -n 1); \
		test "$$out_a" = '("build/dm_argv_probe.scm" "-o" "out.s" "--target-elf" "-e" "x" "input.scm")' || { echo "FAIL Mode A: $$cmd -> $$out_a"; exit 1; }; \
		out_b=$$($$cmd tools/r7rs_define_macro_loader.scm build/dm_argv_probe.scm -o out.s --target-elf input.scm | tail -n 1); \
		test "$$out_b" = '("build/dm_argv_probe.scm" "-o" "out.s" "--target-elf" "input.scm")' || { echo "FAIL Mode B: $$cmd -> $$out_b"; exit 1; }; \
		out_c=$$(PROTEUS_LOADER_TARGET=build/dm_argv_probe.scm $$cmd tools/r7rs_define_macro_loader.scm | tail -n 1); \
		test "$$out_c" = '("build/dm_argv_probe.scm")' || { echo "FAIL Mode C: $$cmd -> $$out_c"; exit 1; }; \
		echo "  [PASS] $$cmd (Modes A/B/C command-line shift) -> PASS"; \
	done
	@if ./bin/proteus-vm tools/r7rs_define_macro_loader.scm -- >/dev/null 2>&1; then \
		echo "FAIL: isolated -- without target must fail closed"; exit 1; \
	fi
	@echo "  [PASS] Isolated -- without target failed closed"

run_jit: bin/proteus
	@echo "=== [1/2] Verifying proteus JIT Loop Execution ==="
	@echo "(let loop ((i 0) (sum 0)) (if (< i 10) (loop (+ i 1) (+ sum i)) sum))" > build/test_jit_eval.scm
	@./bin/proteus -p --stats build/test_jit_eval.scm
	@echo "=== [2/2] Verifying proteus AOT Compilation ==="
	@printf "(!compile)\n(define (fact n) (if (<= n 1) 1 (* n (fact (- n 1)))))\n(fact 5)\n" > build/test_jit_aot.scm
	@./bin/proteus build/test_jit_aot.scm > build/test_jit_aot.s
	@$(AS) $(ASFLAGS) build/test_jit_aot.s -o build/test_jit_aot.o
	@$(LD) $(LDFLAGS) -o build/test_jit_aot build/test_jit_aot.o
	@test "$$(PROTEUS_PRINT_RESULT=1 ./build/test_jit_aot)" = "120"
	@echo "SUCCESS: proteus AOT compilation verified (fact 5) = 120!"

test_unified_jit_toggle: bin/proteus bin/proteus-cng
	@echo "=== Verifying Unified Runtime Alias & Toggleable JIT Options (#1028) ==="
	@test -L bin/proteus-cng
	@./bin/proteus --help >/dev/null
	@if ./bin/proteus --unknown-flag >/dev/null 2>&1; then exit 1; fi
	@if ./bin/proteus --mode=invalid -e "1" >/dev/null 2>&1; then exit 1; fi
	@EXPR="(let loop ((i 0) (s 0)) (if (< i 10) (loop (+ i 1) (+ s i)) s))"; \
	for FLAGS in "--no-jit -p" "--jit=off -p" "--mode=eval -p" "--jit -p" "--jit=on -p" "--mode=trace -p" "--mode=cng -p" "--mode=tiered -p"; do \
		RES="$$(./bin/proteus $$FLAGS -e "$$EXPR")"; \
		test "$$RES" = "45" || { echo "FAIL: $$FLAGS returned $$RES"; exit 1; }; \
	done; \
	RES_CNG="$$(./bin/proteus-cng -p -e "$$EXPR")"; \
	test "$$RES_CNG" = "45" || { echo "FAIL: proteus-cng returned $$RES_CNG"; exit 1; }; \
	OUT_NOJIT="$$(./bin/proteus --no-jit -p --stats -e "$$EXPR" 2>build/err_nojit.txt)"; \
	test "$$OUT_NOJIT" = "45" || { echo "FAIL: --no-jit stdout -> $$OUT_NOJIT"; exit 1; }; \
	grep -q "\[No-JIT Stats\]" build/err_nojit.txt || { echo "FAIL: missing No-JIT Stats on stderr"; exit 1; }; \
	if grep -q "Dispatched Native JIT Loops" build/err_nojit.txt; then echo "FAIL: trace stats leaked into --no-jit"; exit 1; fi; \
	OUT_TRACE="$$(./bin/proteus --mode=trace -p --stats -e "$$EXPR" 2>build/err_trace.txt)"; \
	test "$$OUT_TRACE" = "45" && grep -q "Dispatched Native JIT Loops:" build/err_trace.txt || { echo "FAIL: missing trace stats on stderr"; exit 1; }; \
	OUT_CNG="$$(./bin/proteus --mode=cng -p --stats -e "$$EXPR" 2>build/err_cng.txt)"; \
	test "$$OUT_CNG" = "45" && grep -q "\[CNG Native Stats\]" build/err_cng.txt || { echo "FAIL: missing CNG stats on stderr"; exit 1; }; \
	OUT_CNG_ALIAS="$$(./bin/proteus-cng -p --stats -e "$$EXPR" 2>build/err_cnga.txt)"; \
	test "$$OUT_CNG_ALIAS" = "45" && grep -q "\[CNG Native Stats\]" build/err_cnga.txt || { echo "FAIL: missing CNG alias stats on stderr"; exit 1; }; \
	OUT_DEFAULT="$$(./bin/proteus -p --stats -e "42" 2>build/err_def.txt)"; \
	test "$$OUT_DEFAULT" = "42" && grep -q "\[Tiered JIT Stats\]" build/err_def.txt || { echo "FAIL: default mode is not tiered"; exit 1; }; \
	OUT_TIERED_STARTUP="$$(./bin/proteus --mode=tiered -p --stats -e "42" 2>build/err_ts.txt)"; \
	test "$$OUT_TIERED_STARTUP" = "42" || { echo "FAIL: tiered startup did not return 42: $$OUT_TIERED_STARTUP"; exit 1; }; \
	grep -q "\[Tiered JIT Stats\]" build/err_ts.txt || { echo "FAIL: missing Tiered JIT Stats on startup"; exit 1; }; \
	grep -q "promotions=0" build/err_ts.txt || { echo "FAIL: expected promotions=0 on startup"; exit 1; }; \
	grep -q "code-bytes=0" build/err_ts.txt || { echo "FAIL: expected code-bytes=0 on startup"; exit 1; }; \
	OUT_TIERED_HOT="$$(./bin/proteus --mode=tiered --tier1-threshold=8 -p --stats -e "(letrec ((f (lambda (n) (if (< n 2) n (+ (f (- n 1)) (f (- n 2))))))) (f 20))" 2>build/err_th.txt)"; \
	test "$$OUT_TIERED_HOT" = "6765" || { echo "FAIL: tiered hot fib(20) did not return 6765: $$OUT_TIERED_HOT"; exit 1; }; \
	grep -q "\[Tiered JIT Stats\]" build/err_th.txt || { echo "FAIL: missing Tiered JIT Stats on hot path"; exit 1; }; \
	grep -q "promotions=1" build/err_th.txt || { echo "FAIL: expected promotions=1 on hot fib(20)"; exit 1; }; \
	LOOP100K="(let loop ((i 0) (acc 0)) (if (= i 100000) acc (loop (+ i 1) (+ acc i))))"; \
	RES_L100K_NJ="$$(./bin/proteus --no-jit -p -e "$$LOOP100K")"; \
	test "$$RES_L100K_NJ" = "4999950000" || { echo "FAIL: --no-jit loop_100k returned $$RES_L100K_NJ"; exit 1; }; \
	RES_L100K_TR="$$(./bin/proteus --mode=trace -p -e "$$LOOP100K")"; \
	test "$$RES_L100K_TR" = "4999950000" || { echo "FAIL: --mode=trace loop_100k returned $$RES_L100K_TR"; exit 1; }; \
	RES_L100K_TIERED="$$(./bin/proteus --mode=tiered -p -e "$$LOOP100K")"; \
	test "$$RES_L100K_TIERED" = "4999950000" || { echo "FAIL: --mode=tiered loop_100k returned $$RES_L100K_TIERED"; exit 1; }; \
	CAP_EXPR="(let loop ((i 0) (fns (quote ()))) (if (= i 5) (map (lambda (f) (f)) fns) (loop (+ i 1) (cons (lambda () i) fns))))"; \
	RES_CAP_NJ="$$(./bin/proteus --no-jit -p -e "$$CAP_EXPR")"; \
	test "$$RES_CAP_NJ" = "(4 3 2 1 0)" || { echo "FAIL: --no-jit closure capture returned $$RES_CAP_NJ"; exit 1; }; \
	if ./bin/proteus --no-jit --fuel 200 -e "(let loop ((n 0)) (loop (+ n 1)))" >/dev/null 2>&1; then echo "FAIL: --fuel 200 did not stop"; exit 1; fi
	@echo "PASS: All unified JIT toggle & alias checks passed!"

test_gc_stats: compiler
	@bash tests/runtime/test_gc_stats.sh

test_numeric_tower: $(COMPILER_DEP) build/proteus_stdlib.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/test_numeric_tower_input.scm
	@cat lib/core/stdlib_macros.scm tests/runtime/test_numeric_tower.scm >> build/test_numeric_tower_input.scm
	$(PROTEUS_COMPILER) build/test_numeric_tower_input.scm > build/test_numeric_tower.s
	$(AS) $(ASFLAGS) build/test_numeric_tower.s -o build/test_numeric_tower.o
	$(LD) $(LDFLAGS) build/test_numeric_tower.o build/proteus_stdlib.o -o build/test_numeric_tower
	./build/test_numeric_tower < /dev/null

test_port_stream_io: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running Port Stream I/O & FD Hardening Suite (#1115) Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/runtime/test_port_stream_io.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF Pipe Short-Write / EAGAIN / Shared-FD / EBADF Suite (#1115) ==="
	./build/proteus-modular --target=elf -o build/test_port_stream_pipe_aot tests/runtime/test_port_stream_pipe_aot.scm
	@out=$$(./build/test_port_stream_pipe_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_port_stream_pipe_aot -> $$out"; exit 1; }
	./build/proteus-modular --target=elf -o build/test_port_stream_io_aot tests/runtime/test_port_stream_io.scm
	@out=$$(./build/test_port_stream_io_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_port_stream_io_aot -> $$out"; exit 1; }
	@echo "PASS: test_port_stream_io (4 modes + AOT pipe/EOF/EAGAIN/FD-cell)"

test_dynamic_import: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running Dynamic Import & R7RS-large Integration Suite (#1115) ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd -I tests/fixtures tests/r7rs/test_dynamic_import.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Verifying .ubc Bytecode Cache Emit & Load with (import ...) ==="
	@./bin/proteus-vm -I tests/fixtures --emit-ubc build/test_dynamic_import_1115.ubc tests/r7rs/test_dynamic_import.scm
	@out=$$(./bin/proteus-vm -I tests/fixtures --load-ubc build/test_dynamic_import_1115.ubc | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: proteus-vm --load-ubc -> $$out"; exit 1; }
	@echo "  [PASS] proteus-vm --emit-ubc / --load-ubc -> PASS"
	@echo "=== Verifying CWE-22 / CWE-400 / Immutable-Env Security Guards (#1115) ==="
	@if ./bin/proteus-vm -I tests/fixtures -e '(import (acme cycle_a))' >/dev/null 2>&1; then echo "FAIL: cycle should fail"; exit 1; fi
	@if ./bin/proteus-vm -e '(import (.. .. etc passwd))' >/dev/null 2>&1; then echo "FAIL: CWE-22 traversal should fail"; exit 1; fi
	@if ./bin/proteus-vm -e '(eval (quote (import (scheme list))) (environment (quote (scheme base))))' >/dev/null 2>&1; then echo "FAIL: immutable env import should fail"; exit 1; fi
	@echo "  [PASS] CWE-22 / CWE-400 / immutable env guards -> PASS"
	@echo "=== Compiling & Running AOT ELF (--target=elf) Dynamic Import Suite ==="
	./build/proteus-modular -I tests/fixtures --target=elf -o build/test_dynamic_import_aot tests/r7rs/test_dynamic_import.scm
	@out=$$(./build/test_dynamic_import_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_dynamic_import_aot -> $$out"; exit 1; }
	@echo "PASS: test_dynamic_import (4 modes + .ubc + security + AOT ELF)"

test_aot_gc_stdlib: compiler build/proteus_stdlib_gc.o
	@echo "=== Compiling & Running AOT GC-Enabled Stdlib Test (build/proteus_stdlib_gc.o) ==="
	./build/proteus-modular --target=elf -o build/test_aot_gc_stdlib tests/runtime/test_aot_gc_stdlib.scm
	@out=$$(./build/test_aot_gc_stdlib | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: test_aot_gc_stdlib -> $$out"; exit 1; }
	@echo "PASS: test_aot_gc_stdlib"

test_srfi_106: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running SRFI 106 Socket Suite (#1116) Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_106.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 106 Suite (#1116) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_106_aot tests/srfi/test_srfi_106.scm
	@out=$$(./build/test_srfi_106_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_106_aot -> $$out"; exit 1; }
	@echo "=== Smoke-testing examples/tcp/minimal_echo_server.scm (AOT + Interpreter) ==="
	./build/proteus-modular --target=elf -o build/minimal_echo_server_aot examples/tcp/minimal_echo_server.scm
	@bash -c 'set -e; \
		rm -f build/echo_port.txt; \
		./build/minimal_echo_server_aot 0 2 > build/echo_port.txt & \
		PID=$$!; \
		trap "kill $$PID 2>/dev/null || true; rm -f build/echo_port.txt" EXIT; \
		for i in $$(seq 1 40); do \
			if grep -q "^LISTENING " build/echo_port.txt 2>/dev/null; then break; fi; \
			sleep 0.05; \
		done; \
		PORT=$$(awk "/^LISTENING / {print \$$2; exit}" build/echo_port.txt); \
		test -n "$$PORT"; \
		./bin/proteus-vm -e "(import (scheme base) (srfi 106)) (let ((c (make-client-socket \"127.0.0.1\" $$PORT))) (socket-send c (string->utf8 \"HELLO-ECHO\")) (let ((r (utf8->string (socket-recv c 64)))) (if (not (string=? r \"HELLO-ECHO\")) (exit 1))) (socket-close c)) (let ((c2 (make-client-socket \"127.0.0.1\" $$PORT))) (socket-close c2))"; \
		wait $$PID; \
		echo "  [PASS] minimal_echo_server_aot echo + abrupt disconnect -> PASS"'
	@echo "PASS: test_srfi_106 (4 modes + AOT ELF + minimal_echo_server)"

test_srfi_170: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running SRFI 170 POSIX API Suite (#1117) Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_170.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 170 Suite (#1117) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_170_aot tests/srfi/test_srfi_170.scm
	@out=$$(./build/test_srfi_170_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_170_aot -> $$out"; exit 1; }
	@echo "PASS: test_srfi_170 (4 modes + AOT ELF)"

test_process_capture: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running (proteus process) Capture & OS Suite (#1108) Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/runtime/test_process_capture.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF Process Capture Suite (#1108) ==="
	./build/proteus-modular --target=elf -o build/test_process_capture_aot tests/runtime/test_process_capture.scm
	@out=$$(./build/test_process_capture_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_process_capture_aot -> $$out"; exit 1; }
	@echo "PASS: test_process_capture (5 interpreter modes + AOT ELF)"

test_srfi_207: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running SRFI 207 & (scheme bytevector) Suite (#1118) Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_207.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 207 Suite (#1118) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_207_aot tests/srfi/test_srfi_207.scm
	@out=$$(./build/test_srfi_207_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_207_aot -> $$out"; exit 1; }
	@echo "PASS: test_srfi_207 (4 modes + AOT ELF)"

test_srfi_19_27_m1: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running SRFI 19 & SRFI 27 Suites (#1119) Across All 4 Interpreter Modes ==="
	@for t in tests/srfi/test_srfi_19.scm tests/srfi/test_srfi_27.scm; do \
		for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
			out=$$($$cmd $$t | tail -n 1); \
			test "$$out" = "PASS" || { echo "FAIL: $$cmd $$t -> $$out"; exit 1; }; \
		done; \
		echo "  [PASS] $$t (all 4 interpreter modes)"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 19 & SRFI 27 Suites ==="
	./build/proteus-modular --target=elf -o build/test_srfi_19_aot tests/srfi/test_srfi_19.scm
	@out=$$(./build/test_srfi_19_aot | tail -n 1); test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_19_aot"; exit 1; }
	./build/proteus-modular --target=elf -o build/test_srfi_27_aot tests/srfi/test_srfi_27.scm
	@out=$$(./build/test_srfi_27_aot | tail -n 1); test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_27_aot"; exit 1; }
	@echo "=== M1 Single-Source Dual Execution HTTP/1.1 Keep-Alive E2E Verification ==="
	./build/proteus-modular --target=elf -o build/minimal_http_server_aot examples/http/minimal_http_server.scm
	@for srv in "./build/minimal_http_server_aot" "./bin/proteus-vm examples/http/minimal_http_server.scm"; do \
		bash -c 'set -e; \
			SRV="'"$$srv"'"; \
			rm -f build/m1_http_port.txt; \
			$$SRV 0 2 > build/m1_http_port.txt & \
			PID=$$!; \
			trap "kill $$PID 2>/dev/null || true; rm -f build/m1_http_port.txt" EXIT; \
			for i in $$(seq 1 60); do \
				if grep -q "^LISTENING " build/m1_http_port.txt 2>/dev/null; then break; fi; \
				sleep 0.05; \
			done; \
			PORT=$$(awk "/^LISTENING / {print \$$2; exit}" build/m1_http_port.txt); \
			test -n "$$PORT"; \
			python3 -c "import socket, json, time; \
s=socket.create_connection((\"127.0.0.1\", int(\"$$PORT\")), timeout=5); \
s.sendall(b\"GET / HTTP/1.1\r\nHost: localhost\r\n\r\n\"); \
d=s.recv(4096).decode(); \
assert \"HTTP/1.1 200 OK\" in d and \"Date: \" in d and \"Hello from Proteus HTTP/1.1 Server!\" in d, d; \
s.sendall(b\"GET /json HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n\"); \
d2=s.recv(4096).decode(); \
assert \"HTTP/1.1 200 OK\" in d2 and \"application/json\" in d2, d2; \
body2=json.loads(d2.split(\"\r\n\r\n\",1)[1]); \
assert body2[\"status\"]==\"ok\" and isinstance(body2[\"nonce\"], int), body2; \
s.sendall(b\"GET /missing HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n\"); \
d3=s.recv(4096).decode(); \
assert \"HTTP/1.1 404 Not Found\" in d3, d3; \
s.close(); \
s2=socket.create_connection((\"127.0.0.1\", int(\"$$PORT\")), timeout=5); \
s2.sendall(b\"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n\"); \
d4=s2.recv(4096).decode(); \
assert \"HTTP/1.1 200 OK\" in d4 and d4.endswith(\"OK\n\"), d4; \
s2.close()"; \
			wait $$PID; \
			echo "  [PASS] M1 Dual Execution E2E: $$SRV -> PASS"'; \
	done
	@echo "PASS: test_srfi_19_27_m1 (4 modes + AOT ELF + M1 Dual Execution HTTP/1.1 Keep-Alive E2E)"

test_srfi_18: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running SRFI 18 M:1 Green Threads & Epoll Suite (#1120) Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_srfi_18.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF SRFI 18 Suite (#1120) ==="
	./build/proteus-modular --target=elf -o build/test_srfi_18_aot tests/srfi/test_srfi_18.scm
	@out=$$(./build/test_srfi_18_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_srfi_18_aot -> $$out"; exit 1; }
	@echo "PASS: test_srfi_18 (4 modes + AOT ELF)"

test_eval_fallback_and_fuel: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running Eval Fallback Elimination & ASCII O(1) Suite (#1121) Across All 4 Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/jit/test_eval_fallback_and_fuel.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Running Request-Scoped (with-fuel-limit) Infinite-Loop Isolation Suite (#1121) ==="
	@for cmd in "./bin/proteus --mode=tiered --fuel unlimited" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-vm --fuel unlimited"; do \
		out=$$($$cmd -e '(import (scheme base) (scheme write)) (let ((r1 (guard (ex ((fuel-exhausted-error? ex) (quote timed-out)) (else (quote other))) (with-fuel-limit 500 (lambda () (let lp ((i 0)) (lp (+ i 1)))))))) (let ((r2 (with-fuel-limit 2000 (lambda () (+ 40 2))))) (display (list r1 r2)) (newline)))' | tail -n 1); \
		test "$$out" = "(timed-out 42)" || { echo "FAIL fuel isolation: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] fuel isolation: $$cmd -> $$out"; \
	done
	@echo "=== Compiling & Running AOT ELF Suite (#1121) ==="
	./build/proteus-modular --target=elf -o build/test_eval_fallback_and_fuel_aot tests/jit/test_eval_fallback_and_fuel.scm
	@out=$$(timeout 10 ./build/test_eval_fallback_and_fuel_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_eval_fallback_and_fuel_aot -> $$out"; exit 1; }
	@echo "PASS: test_eval_fallback_and_fuel (4 modes + fuel isolation + AOT ELF)"

test_cng_import_no_fallback: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running CNG Builtin Import No-Fallback Suite (#1123) Across All 4 Modes + AOT ELF ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/jit/test_cng_import_no_fallback.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Verifying proteus-cng --stats Emits Non-Zero Native Slab Code ==="
	@cng_err=$$(./bin/proteus-cng --stats tests/jit/test_cng_import_no_fallback.scm 2>&1 >/dev/null); \
	echo "$$cng_err" | grep -q 'code-bytes=[1-9][0-9]*' || { echo "FAIL: proteus-cng fell back to eval ($$cng_err)"; exit 1; }; \
	echo "  [PASS] proteus-cng native compilation verified ($$cng_err)"
	@echo "=== Compiling & Running AOT ELF Suite (#1123) ==="
	./build/proteus-modular --target=elf -o build/test_cng_import_no_fallback_aot tests/jit/test_cng_import_no_fallback.scm
	@out=$$(timeout 10 ./build/test_cng_import_no_fallback_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_cng_import_no_fallback_aot -> $$out"; exit 1; }
	@echo "PASS: test_cng_import_no_fallback (4 modes + CNG native stats + AOT ELF)"

test_tiered_tier1_srfi_promotion: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running Tiered JIT Tier-1 Promotion Suite (#1124) Across All 4 Modes + AOT ELF ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/jit/test_tiered_tier1_srfi_promotion.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Verifying --mode=tiered --stats Promotes & Dispatches Native Tier-1 Slabs ==="
	@tier_err=$$(./bin/proteus --mode=tiered --stats tests/jit/test_tiered_tier1_srfi_promotion.scm 2>&1 >/dev/null); \
	echo "$$tier_err" | grep -q 'promotions=[1-9][0-9]*' || { echo "FAIL: zero Tier-1 promotions ($$tier_err)"; exit 1; }; \
	echo "$$tier_err" | grep -q 'dispatches=[1-9][0-9]*' || { echo "FAIL: zero Tier-1 dispatches ($$tier_err)"; exit 1; }; \
	echo "$$tier_err" | grep -q 'code-bytes=[1-9][0-9]*' || { echo "FAIL: zero Tier-1 code-bytes ($$tier_err)"; exit 1; }; \
	echo "  [PASS] Tier-1 native promotion verified ($$tier_err)"
	@echo "=== Verifying Global Redefinition Invalidation & Higher-Order Guard (#1124) ==="
	@redef_out=$$(./bin/proteus --mode=tiered -e '(import (scheme base) (scheme write)) (define (h x) (+ x 1)) (define (c x) (+ (h x) 10)) (let lp ((i 0)) (if (< i 48) (begin (c i) (lp (+ i 1))))) (define pre (c 5)) (set! h (lambda (x) (+ x 100))) (define post (c 5)) (display (list pre post)) (newline)' | tail -n 1); \
	test "$$redef_out" = "(16 115)" || { echo "FAIL redef invalidation: $$redef_out"; exit 1; }; \
	ho_out=$$(./bin/proteus --mode=tiered -e '(import (scheme base) (scheme write)) (define (h x) (+ x 1)) (define (c xs) (map h xs)) (define sum 0) (let lp ((i 0)) (if (< i 48) (begin (set! sum (+ sum (car (c (list i))))) (lp (+ i 1))))) (display sum) (newline)' | tail -n 1); \
	test "$$ho_out" = "1176" || { echo "FAIL higher-order guard: $$ho_out"; exit 1; }; \
	cb_err=$$(./bin/proteus --mode=tiered --stats -e '(import (scheme base) (scheme write) (proteus net http)) (define *r* (http-text 200 "A")) (define (named req) (http-json 200 (list (cons (quote p) (http-request-path req))))) (define rt (http-router (list (http-route (quote GET) "/a" (lambda (req) *r*)) (http-route (quote GET) "/b" named)))) (define req1 (vector (string->utf8 "GET /a HTTP/1.1\r\n\r\n") 0 3 4 6 19 19 0 #f (make-bytevector 0) (quote read) (make-bytevector 0))) (define req2 (vector (string->utf8 "GET /b HTTP/1.1\r\n\r\n") 0 3 4 6 19 19 0 #f (make-bytevector 0) (quote read) (make-bytevector 0))) (let lp ((i 0)) (if (< i 48) (begin (rt req1) (rt req2) (lp (+ i 1))))) (define pre (utf8->string (vector-ref (rt req1) 3))) (set! *r* (http-text 200 "B")) (define post (utf8->string (vector-ref (rt req1) 3))) (display (list pre post)) (newline)' 2>build/cb_1130_err.txt); \
	test "$$(echo "$$cb_err" | tail -n 1)" = "(A B)" || { echo "FAIL host-cb router redef: $$cb_err"; exit 1; }; \
	grep -qE 'promotions=[2-9][0-9]* dispatches=[1-9][0-9]*' build/cb_1130_err.txt || { echo "FAIL host-cb promotions: $$(cat build/cb_1130_err.txt)"; exit 1; }; \
	io_err=$$(./bin/proteus --mode=tiered --stats -e '(import (scheme base) (scheme write) (srfi 106) (proteus net http)) (define (io-fn req) (http-text 200 (if #f (socket-recv req 8) (http-request-body req)))) (define req (vector (string->utf8 "GET /a HTTP/1.1\r\n\r\n") 0 3 4 6 19 19 0 #f (make-bytevector 0) (quote read) (string->utf8 "ok"))) (define rt (http-router (list (http-route (quote GET) "/a" io-fn)))) (let lp ((i 0)) (if (< i 48) (begin (rt req) (lp (+ i 1))))) (display (utf8->string (vector-ref (rt req) 3))) (newline)' 2>build/io_1130_err.txt); \
	test "$$(echo "$$io_err" | tail -n 1)" = "ok" || { echo "FAIL blocking io guard: $$io_err"; exit 1; }; \
	grep -q 'promotions=0' build/io_1130_err.txt || { echo "FAIL blocking io must not promote: $$(cat build/io_1130_err.txt)"; exit 1; }; \
	fuel_cb=$$(./bin/proteus --mode=tiered --fuel unlimited -e '(import (scheme base) (scheme write) (proteus net http)) (define (spin req) (let lp ((i 0)) (lp (+ i 1)))) (define rt (http-router (list (http-route (quote GET) "/spin" spin)))) (define req (vector (string->utf8 "GET /spin HTTP/1.1\r\n\r\n") 0 3 4 9 22 22 0 #f (make-bytevector 0) (quote read) (make-bytevector 0))) (let ((r1 (guard (ex ((fuel-exhausted-error? ex) (quote timed-out)) (else (quote other))) (with-fuel-limit 500 (lambda () (rt req)))))) (let ((r2 (with-fuel-limit 2000 (lambda () (+ 40 2))))) (display (list r1 r2)) (newline)))' | tail -n 1); \
	test "$$fuel_cb" = "(timed-out 42)" || { echo "FAIL host-cb fuel isolation: $$fuel_cb"; exit 1; }; \
	rm -f build/cb_1130_err.txt build/io_1130_err.txt; \
	echo "  [PASS] redef invalidation=(16 115), higher-order guard=1176, host-cb + io-guard + fuel-cb (#1130)"
	@echo "=== Compiling & Running AOT ELF Suite (#1124) ==="
	./build/proteus-modular --target=elf -o build/test_tiered_tier1_srfi_promotion_aot tests/jit/test_tiered_tier1_srfi_promotion.scm
	@out=$$(timeout 10 ./build/test_tiered_tier1_srfi_promotion_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_tiered_tier1_srfi_promotion_aot -> $$out"; exit 1; }
	@echo "PASS: test_tiered_tier1_srfi_promotion (4 modes + Tier-1 stats + AOT ELF)"

test_http_alloc_and_date_cache: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running HTTP Zero-Alloc, Non-Aliasing & Date Cache Suite (#1125) ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/srfi/test_http_alloc_and_date_cache.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF Suite (#1125) ==="
	./build/proteus-modular --target=elf -o build/test_http_alloc_and_date_cache_aot tests/srfi/test_http_alloc_and_date_cache.scm
	@out=$$(timeout 10 ./build/test_http_alloc_and_date_cache_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT -> $$out"; exit 1; }
	@echo "=== Running Zero-Copy HTTP Pipelining, Edge Cases & Tiered Promotion E2E (#1125) ==="
	./build/proteus-modular --target=elf -o build/minimal_http_server_1125_aot examples/http/minimal_http_server.scm
	@for runner in "./build/minimal_http_server_1125_aot" "./bin/proteus-cng examples/http/minimal_http_server.scm" "./bin/proteus --mode=tiered --stats examples/http/minimal_http_server.scm"; do \
		( set -e; \
			SRV="$$runner"; \
			TMPLOG=build/http_1125_srv.err; \
			rm -f build/http_1125_srv.out "$$TMPLOG"; \
			$$SRV 0 3 > build/http_1125_srv.out 2> "$$TMPLOG" & \
			PID=$$!; \
			trap "kill $$PID 2>/dev/null || true; rm -f build/http_1125_srv.out" EXIT; \
			PORT=""; \
			for i in $$(seq 1 50); do \
				if grep -q "^LISTENING " build/http_1125_srv.out 2>/dev/null; then \
					PORT=$$(awk "/^LISTENING / {print \$$2; exit}" build/http_1125_srv.out); \
					break; \
				fi; \
				sleep 0.05; \
			done; \
			test -n "$$PORT" || { echo "FAIL: server did not listen ($$SRV)"; cat "$$TMPLOG"; exit 1; }; \
			printf '%s\n' \
				'import sys, socket, re, json' \
				'port = int(sys.argv[1])' \
				's = socket.create_connection(("127.0.0.1", port), timeout=5)' \
				's.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n\r\nGET /json HTTP/1.1\r\nHost: localhost\r\n\r\n")' \
				'buf = b""' \
				'while buf.count(b"HTTP/1.1 ") < 2 or not buf.endswith(b"}"):' \
				'    buf += s.recv(4096)' \
				'txt = buf.decode()' \
				'assert "OK\nHTTP/1.1 200 OK" in txt, txt' \
				'assert json.loads(txt.split("\r\n\r\n")[-1])["server"] == "proteus-m1", txt' \
				'assert re.search(r"Date: [A-Z][a-z]{2}, [0-9]{2} [A-Z][a-z]{2} 20[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} GMT", txt), txt' \
				'for _ in range(40):' \
				'    s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")' \
				'    r = b""' \
				'    while not r.endswith(b"OK\n"):' \
				'        r += s.recv(4096)' \
				's.sendall(b"GET /missing HTTP/1.1\r\nConnection: close\r\n\r\n")' \
				'r4 = b""' \
				'while True:' \
				'    c = s.recv(4096)' \
				'    if not c: break' \
				'    r4 += c' \
				'assert b"404 Not Found" in r4 and r4.endswith(b"Not Found\n"), r4' \
				's.close()' \
				's2 = socket.create_connection(("127.0.0.1", port), timeout=5)' \
				's2.sendall(b"BADREQUEST\r\n\r\n")' \
				'r400 = s2.recv(4096)' \
				'assert b"400 Bad Request" in r400, r400' \
				's2.close()' \
				's3 = socket.create_connection(("127.0.0.1", port), timeout=5)' \
				's3.sendall(b"GET / HTTP/1.1\r\nX-Pad: " + b"A"*8500 + b"\r\n\r\n")' \
				'r431 = s3.recv(4096)' \
				'assert b"431 Request Header Fields Too Large" in r431, r431' \
				's3.close()' \
			| $(PYTHON) - "$$PORT"; \
			wait $$PID; \
			echo "  [PASS] HTTP Zero-Alloc E2E: $$SRV -> PASS" ); \
	done
	@echo "PASS: test_http_alloc_and_date_cache"

test_trace_eval_import_startup: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running Trace/Eval Import Startup & Isolation Suite (#1126) ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/r7rs/test_trace_eval_import_startup.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Verifying Environment Cell Isolation Across Modes (#1126) ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd -e '(import (scheme base) (scheme write) (scheme eval) (scheme repl)) (let ((ie (interaction-environment)) (e2 (environment (quote (scheme base))))) (eval (quote (define x-iso 100)) ie) (eval (quote (set! x-iso 999)) ie) (let ((isolated? (guard (ex (else #t)) (eval (quote x-iso) e2) #f))) (display (list (eval (quote x-iso) ie) isolated?)) (newline)))' | tail -n 1); \
		test "$$out" = "(999 #t)" || { echo "FAIL isolation: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] env isolation: $$cmd -> $$out"; \
	done
	@echo "=== Verifying Pure R7RS-small Loop Continues Trace JIT Dispatch (#1126) ==="
	@tr_err=$$(./bin/proteus --mode=trace --stats -e '(import (scheme base)) (let lp ((i 0) (s 0)) (if (< i 200) (lp (+ i 1) (+ s i)) s))' 2>&1 >/dev/null); \
	echo "$$tr_err" | grep -q 'Dispatched Native JIT Loops: [1-9][0-9]*' || { echo "FAIL: trace JIT loops dropped ($$tr_err)"; exit 1; }; \
	echo "  [PASS] pure R7RS-small trace JIT preserved"
	@echo "=== Verifying SRFI Import Cold Startup < 40ms in --mode=trace and --mode=eval ==="
	@printf '%s\n' \
		'import subprocess, time' \
		'expr = "(import (scheme base) (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json)) 42"' \
		'for m in ("trace", "eval"):' \
		'    times = []' \
		'    for _ in range(3):' \
		'        t0 = time.perf_counter()' \
		'        subprocess.run(["./bin/proteus", f"--mode={m}", "-e", expr], check=True)' \
		'        times.append((time.perf_counter() - t0) * 1000.0)' \
		'    med = sorted(times)[1]' \
		'    assert med < 40.0, f"{m} too slow: {med:.1f} ms"' \
		'    print(f"  [PASS] --mode={m} cold startup median={med:.1f} ms")' \
	| $(PYTHON) -
	@echo "=== Compiling & Running AOT ELF Suite (#1126) ==="
	./build/proteus-modular --target=elf -o build/test_trace_eval_import_startup_aot tests/r7rs/test_trace_eval_import_startup.scm
	@out=$$(timeout 10 ./build/test_trace_eval_import_startup_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT -> $$out"; exit 1; }
	@echo "PASS: test_trace_eval_import_startup"

test_m2_concurrent_http: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	./build/proteus-modular --target=elf -o build/concurrent_http_server_aot examples/http/concurrent_http_server.scm
	$(PYTHON) tests/runtime/test_m2_concurrent_http.py

test_m2_multiworker_http: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	./build/proteus-modular --target=elf -o build/concurrent_http_server_aot examples/http/concurrent_http_server.scm
	$(PYTHON) tests/runtime/test_m2_multiworker_http.py

test_ucng_cache: bin/proteus bin/proteus-cng
	@bash tests/jit/test_ucng_cache.sh

test_fast_baseline_tier: bin/proteus bin/proteus-cng build/proteus-modular
	@bash tests/jit/test_fast_baseline_tier.sh

test_tiered_jit_upcall_cost_model: bin/proteus bin/proteus-vm
	@bash tests/jit/test_tiered_jit_upcall_cost_model.sh

test_binary_code_size_compression: bin/proteus bin/proteus-boot bin/proteus-vm
	@bash tests/backend/test_binary_code_size_compression.sh

test_http_low_rss_footprint: bin/proteus-boot
	@bash tests/concurrency/test_http_low_rss_footprint.sh

test_mn_threads_mt_gc_io_uring: bin/proteus-boot build/proteus_stdlib_gc.o build/context.o build/thread.o build/futex.o build/io_uring.o
	@bash tests/concurrency/test_mn_threads_mt_gc_io_uring.sh

test_safepoint_elision_and_budget: bin/proteus-boot build/proteus_stdlib_gc.o build/context.o build/thread.o build/futex.o
	@PROTEUS_BIN=./bin/proteus-boot bash tests/concurrency/test_safepoint_elision_and_budget.sh

test_simd_byte_scan_and_http_static_cache: bin/proteus-boot bin/proteus bin/proteus-cng bin/proteus-vm build/proteus_stdlib_gc.o
	@PROTEUS_BIN=./bin/proteus-boot bash tests/runtime/test_simd_byte_scan_and_http_static_cache.sh

test_proteus_net_libs: bin/proteus bin/proteus-cng bin/proteus-vm compiler build/proteus_stdlib_gc.o
	@echo "=== Running (proteus net tcp/http) Unit Suite (#1133) Across All 4 Interpreter Modes ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/runtime/test_proteus_net_libs.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@echo "=== Compiling & Running AOT ELF (proteus net tcp/http) Unit Suite (#1133) ==="
	./build/proteus-modular --target=elf -o build/test_proteus_net_libs_aot tests/runtime/test_proteus_net_libs.scm
	@out=$$(timeout 15 ./build/test_proteus_net_libs_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_proteus_net_libs_aot -> $$out"; exit 1; }
	@echo "=== Compiling 3 Refactored Example ELFs & Running 5-Mode E2E Suite (#1133) ==="
	./build/proteus-modular --target=elf -o build/minimal_echo_server_1133_aot examples/tcp/minimal_echo_server.scm
	./build/proteus-modular --target=elf -o build/minimal_http_server_1133_aot examples/http/minimal_http_server.scm
	./build/proteus-modular --target=elf -o build/concurrent_http_server_1133_aot examples/http/concurrent_http_server.scm
	$(PYTHON) tests/runtime/test_proteus_net_e2e.py
	@if [ "$(PROTEUS_STATIC_EMBED)" != "1" ]; then \
		echo "=== Verifying Zero-Embed & Hot-Reload Without Rebuild (#1149) ==="; \
		cnt_jit=$$(nm bin/proteus | grep -cE "tcp_serve_|http_serve_" || true); \
		cnt_vm=$$(nm bin/proteus-vm | grep -cE "tcp_serve_|http_serve_" || true); \
		test "$$cnt_jit" = "0" || { echo "FAIL: bin/proteus still embeds $$cnt_jit tcp_serve_/http_serve_ symbols"; exit 1; }; \
		test "$$cnt_vm" = "0" || { echo "FAIL: bin/proteus-vm still embeds $$cnt_vm tcp_serve_/http_serve_ symbols"; exit 1; }; \
		echo "  [PASS] nm zero-embed: bin/proteus=0, bin/proteus-vm=0"; \
		TMP_HR=$$(mktemp -d /tmp/proteus_hotreload_1149.XXXXXX); \
		trap 'rm -rf "$$TMP_HR"' EXIT; \
		mkdir -p "$$TMP_HR/proteus/net"; \
		cp lib/proteus/net/* "$$TMP_HR/proteus/net/"; \
		sed -i 's/text\/plain; charset=utf-8/text\/plain; charset=utf-8; x-hr=1149/g' "$$TMP_HR/proteus/net/http_impl.scm"; \
		for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
			out=$$(PROTEUS_LIB_PATH="$$TMP_HR" $$cmd -e '(import (scheme base) (scheme write) (proteus net tcp) (proteus net http)) (display (utf8->string (vector-ref (http-text 200 "ok") 2))) (newline)' | tail -n 1); \
			echo "$$out" | grep -q "x-hr=1149" || { echo "FAIL: hot-reload $$cmd -> $$out"; rm -rf "$$TMP_HR"; exit 1; }; \
			echo "  [PASS] hot-reload $$cmd -> $$out"; \
		done; \
		rm -rf "$$TMP_HR"; \
	fi
	@echo "PASS: test_proteus_net_libs (unit 5 modes+AOT + 3 servers x 5 modes E2E + zero-embed + hot-reload)"

test_library_search_path: bin/proteus bin/proteus-cng bin/proteus-vm build/proteus-modular build/proteus_stdlib.o build/proteus_stdlib_gc.o
	@echo "=== Running Library Search Path & CWE-22 Unit Suite (#1148) ==="
	@for cmd in "./bin/proteus --mode=tiered" "./bin/proteus --mode=trace" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-vm"; do \
		out=$$($$cmd tests/runtime/test_library_search_path.scm | tail -n 1); \
		test "$$out" = "PASS" || { echo "FAIL: $$cmd -> $$out"; exit 1; }; \
		echo "  [PASS] $$cmd -> PASS"; \
	done
	@./build/proteus-modular --target=elf -o build/test_library_search_path_aot tests/runtime/test_library_search_path.scm
	@out=$$(timeout 15 ./build/test_library_search_path_aot | tail -n 1); \
	test "$$out" = "PASS" || { echo "FAIL: AOT test_library_search_path_aot -> $$out"; exit 1; }; \
	echo "  [PASS] AOT -> PASS"
	@bash tests/runtime/test_library_search_path_e2e.sh
	@echo "PASS: test_library_search_path"

test_lib_cache_and_split_aot: bin/proteus bin/proteus-cng bin/proteus-vm test_split_link
	@echo "=== Running Per-Library .ubc/.ucng Cache & Security E2E Suite (#1150) ==="
	$(PYTHON) tests/runtime/test_lib_cache_and_split_aot.py
	@echo "PASS: test_lib_cache_and_split_aot"

# --- Extended SRFI 21 Suites (6 interpreter modes + AOT ELF, Issue #1216) ---
define RUN_SRFI_IMPORT_TEST
	@mkdir -p build
	@echo "=== Running $(1) across 6 interpreter modes + AOT ELF (#1216) ==="
	@for cmd in "./bin/proteus" "./bin/proteus --no-jit" "./bin/proteus --mode=eval" "./bin/proteus-cng" "./bin/proteus-cng -X frozen-modules=off" "./bin/proteus-vm"; do \
		out=$$(timeout 15 $$cmd $(2) 2>&1) || { echo "$$out"; echo "FAIL: $$cmd $(2)"; exit 1; }; \
	done
	@out=$$(timeout 30 ./build/proteus-modular --target=elf -o build/$(1)_aot $(2) 2>&1) || { echo "$$out"; echo "FAIL: AOT compile $(2)"; exit 1; }
	@out=$$(timeout 15 ./build/$(1)_aot 2>&1) || { echo "$$out"; echo "FAIL: AOT run build/$(1)_aot"; exit 1; }
	@echo "PASS: $(1) (6 interpreter modes + AOT ELF)"
endef

SRFI_EXTENDED_TESTS = test_srfi_35 test_srfi_88 test_srfi_89 test_srfi_139 test_srfi_166 test_srfi_178 test_srfi_179 test_srfi_188 test_srfi_190 test_srfi_196 test_srfi_209 test_srfi_210 test_srfi_212 test_srfi_213 test_srfi_216 test_srfi_217 test_srfi_222 test_srfi_223 test_srfi_224 test_srfi_225 test_srfi_228

$(SRFI_EXTENDED_TESTS): $(COMPILER_DEP) bin/proteus bin/proteus-cng bin/proteus-vm build/proteus-modular
	$(call RUN_SRFI_IMPORT_TEST,$@,tests/srfi/$@.scm)

test_srfi_extended: $(SRFI_EXTENDED_TESTS)
	@echo "[PASS] test_srfi_extended completed (21 SRFI suites x 6 interpreter modes + AOT ELF)."
