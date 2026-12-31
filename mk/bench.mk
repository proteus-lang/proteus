# Proteus Benchmarks & Regression Suites


bench_microtasks: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/bench_microtasks_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/benchmarks/concurrency/bench_microtasks.scm >> build/bench_microtasks_input.scm
	$(PROTEUS_COMPILER) build/bench_microtasks_input.scm > build/bench_microtasks.s
	$(AS) $(ASFLAGS) build/bench_microtasks.s -o build/bench_microtasks.o
	$(LD) $(LDFLAGS) build/bench_microtasks.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/bench_microtasks
	./build/bench_microtasks < /dev/null

bench_latency_under_gc: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/bench_latency_under_gc_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/benchmarks/concurrency/bench_latency_under_gc.scm >> build/bench_latency_under_gc_input.scm
	$(PROTEUS_COMPILER) build/bench_latency_under_gc_input.scm > build/bench_latency_under_gc.s
	$(AS) $(ASFLAGS) build/bench_latency_under_gc.s -o build/bench_latency_under_gc.o
	$(LD) $(LDFLAGS) build/bench_latency_under_gc.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/bench_latency_under_gc
	./build/bench_latency_under_gc < /dev/null

bench_concurrency: bench_microtasks bench_latency_under_gc

bench_scaling: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/bench_microtasks_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/benchmarks/concurrency/bench_microtasks.scm >> build/bench_microtasks_input.scm
	$(PROTEUS_COMPILER) build/bench_microtasks_input.scm > build/bench_microtasks.s
	$(AS) $(ASFLAGS) build/bench_microtasks.s -o build/bench_microtasks.o
	$(LD) $(LDFLAGS) build/bench_microtasks.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/bench_microtasks
	PROTEUS_BENCH_SCALING=1 ./build/bench_microtasks < /dev/null

bench_concurrency_gate: $(COMPILER_DEP) $(RUN_PROTEUS_SCRIPT_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
	@mkdir -p $(ROOT_DIR)/build
	@mkdir -p build
	@echo "(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)" > build/bench_microtasks_input.scm
	@cat lib/core/stdlib_macros.scm $(ROOT_DIR)/benchmarks/concurrency/bench_microtasks.scm >> build/bench_microtasks_input.scm
	$(PROTEUS_COMPILER) build/bench_microtasks_input.scm > build/bench_microtasks.s
	$(AS) $(ASFLAGS) build/bench_microtasks.s -o build/bench_microtasks.o
	$(LD) $(LDFLAGS) build/bench_microtasks.o build/proteus_stdlib.o build/context.o build/thread.o build/futex.o -o build/bench_microtasks
	PROTEUS_BENCH_JSON_OUT=$(ROOT_DIR)/build/current_concurrency.json ./build/bench_microtasks < /dev/null
	$(RUN_PROTEUS_SCRIPT) -l $(ROOT_DIR)/lib/core/json.scm $(ROOT_DIR)/scripts/verify_concurrency_regression.scm \
		--current $(ROOT_DIR)/build/current_concurrency.json \
		--baseline $(ROOT_DIR)/docs/benchmarks/baseline_concurrency.json

RUN_BENCH_DRIVER = ./bin/proteus --no-jit

profile_lua: bin/proteus bin/proteus-cc build/c_driver_runner.scm benchmarks/bench_common.scm scripts/profile_lua_build.scm tests/c99/test_compile_lua.sh
	@mkdir -p build
	@$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/scripts/profile_lua_build.scm

# --- Performance Benchmark ---
bench: compiler bin/proteus
	@mkdir -p build
	$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/benchmarks/benchmark_c_vs_x86.scm

bench_baseline: compiler bin/proteus
	@mkdir -p build
	$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/benchmarks/benchmark_c_vs_x86.scm --perf --iterations 30 --warmup 5 --baseline

bench_verify: compiler bin/proteus
	@mkdir -p build
	$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/benchmarks/benchmark_c_vs_x86.scm --perf --iterations 5
	$(RUN_PROTEUS_SCRIPT) -l $(ROOT_DIR)/lib/core/json.scm -l $(ROOT_DIR)/benchmarks/stats_regression.scm $(ROOT_DIR)/benchmarks/verify_regression.scm --threshold-latency 15.0 --threshold-size 5.0

bench_stage2_vs_jit: bin/proteus
	$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/benchmarks/benchmark_stage2_vs_proteus.scm

bench_trio: bin/proteus
	$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/benchmarks/benchmark_proteus.scm --iterations 10

bench_perf: compiler bin/proteus
	$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/benchmarks/benchmark_c_vs_x86.scm --perf

bench_ci: bin/proteus
	$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/benchmarks/benchmark_proteus.scm --iterations 5 --compare benchmarks/baselines/latest.json --threshold 2.5

test_verify_regression: $(RUN_PROTEUS_SCRIPT_DEP)
	@mkdir -p $(ROOT_DIR)/build/test_verify_regression_tmp
	@$(RUN_PROTEUS_SCRIPT) -l $(ROOT_DIR)/lib/core/json.scm -l $(ROOT_DIR)/benchmarks/stats_regression.scm $(ROOT_DIR)/tests/compiler/test_verify_regression.scm --tmp-dir $(ROOT_DIR)/build/test_verify_regression_tmp
	@$(RUN_PROTEUS_SCRIPT) -l $(ROOT_DIR)/lib/core/json.scm -l $(ROOT_DIR)/benchmarks/stats_regression.scm $(ROOT_DIR)/benchmarks/verify_regression.scm --report $(ROOT_DIR)/build/test_verify_regression_tmp/cli_report.md --json-out $(ROOT_DIR)/build/test_verify_regression_tmp/cli_report.json >/dev/null
	@rm -rf $(ROOT_DIR)/build/test_verify_regression_tmp

test_bench_drivers: bin/proteus
	@mkdir -p $(ROOT_DIR)/build/test_bench_drivers_tmp
	@PROTEUS_LIBRARY_ONLY=1 $(RUN_PROTEUS_SCRIPT) \
		-l $(ROOT_DIR)/benchmarks/bench_common.scm \
		-l $(ROOT_DIR)/scripts/profile_lua_build.scm \
		-l $(ROOT_DIR)/tests/c99/c99_test_helpers.scm \
		-l $(ROOT_DIR)/tests/c99/verify_sse2_disasm.scm \
		-l $(ROOT_DIR)/tests/c99/report_lua_perf.scm \
		$(ROOT_DIR)/tests/compiler/test_bench_drivers.scm --tmp-dir $(ROOT_DIR)/build/test_bench_drivers_tmp
	@rm -rf $(ROOT_DIR)/build/test_bench_drivers_tmp

diff_test: bin/proteus
	$(RUN_BENCH_DRIVER) -l $(ROOT_DIR)/benchmarks/bench_common.scm $(ROOT_DIR)/tools/differential_test_proteus.scm
