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

bench_concurrency_gate: $(COMPILER_DEP) build/proteus_stdlib.o build/context.o build/thread.o build/futex.o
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

profile_lua: bin/proteus-cc build/c_driver_runner.scm scripts/profile_lua_build.py tests/c99/test_compile_lua.sh
	@mkdir -p build
	@$(PYTHON) scripts/profile_lua_build.py

# --- Performance Benchmark ---
bench: compiler
	@mkdir -p build
	$(PYTHON) benchmarks/benchmark_c_vs_x86.py

bench_baseline: compiler
	@mkdir -p build
	$(PYTHON) benchmarks/benchmark_c_vs_x86.py --perf --iterations 30 --warmup 5 --baseline

bench_verify: compiler
	@mkdir -p build
	$(PYTHON) benchmarks/benchmark_c_vs_x86.py --perf --iterations 5
	$(RUN_PROTEUS_SCRIPT) -l $(ROOT_DIR)/lib/core/json.scm -l $(ROOT_DIR)/benchmarks/stats_regression.scm $(ROOT_DIR)/benchmarks/verify_regression.scm --threshold-latency 15.0 --threshold-size 5.0

bench_stage2_vs_jit: bin/proteus
	$(PYTHON) benchmarks/benchmark_stage2_vs_proteus.py

bench_trio: bin/proteus
	$(PYTHON) benchmarks/benchmark_proteus.py --iterations 10

bench_perf: compiler
	$(PYTHON) benchmarks/benchmark_c_vs_x86.py --perf

bench_ci: bin/proteus
	$(PYTHON) benchmarks/benchmark_proteus.py --iterations 5 --compare benchmarks/baselines/latest.json --threshold 2.5

test_verify_regression:
	@mkdir -p $(ROOT_DIR)/build/test_verify_regression_tmp
	@$(RUN_PROTEUS_SCRIPT) -l $(ROOT_DIR)/lib/core/json.scm -l $(ROOT_DIR)/benchmarks/stats_regression.scm $(ROOT_DIR)/tests/compiler/test_verify_regression.scm --tmp-dir $(ROOT_DIR)/build/test_verify_regression_tmp
	@$(RUN_PROTEUS_SCRIPT) -l $(ROOT_DIR)/lib/core/json.scm -l $(ROOT_DIR)/benchmarks/stats_regression.scm $(ROOT_DIR)/benchmarks/verify_regression.scm --report $(ROOT_DIR)/build/test_verify_regression_tmp/cli_report.md --json-out $(ROOT_DIR)/build/test_verify_regression_tmp/cli_report.json >/dev/null
	@rm -rf $(ROOT_DIR)/build/test_verify_regression_tmp

diff_test: bin/proteus
	$(PYTHON) tools/differential_test_proteus.py
