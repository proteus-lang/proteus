#!/bin/sh
# =======================================================================
# E2E Test Suite: Synapse Dual-Plane Compiler Integration & HTTP Data Plane (#1139)
# =======================================================================
set -eu

COMPILER="${PROTEUS_COMPILER_BIN:-./build/proteus-modular}"
PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
TMP_DIR="$(mktemp -d /tmp/proteus_synapse_1139.XXXXXX)"
SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ]; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "=== [1/5] Synapse Dual-Plane Pass Unit Suites ==="
make -s test_pass_split_planes test_pass_check_affine test_pass_fbip test_pass_inline_hotpath test_pass_inject_safepoints
echo "  [PASS] All 5 Synapse pass unit suites passed"

echo "=== [2/5] --enable-synapse-planes Valid (define-data-plane ...) AOT Build ==="
cat > "$TMP_DIR/valid_dp.scm" <<'EOF'
(define-data-plane (dp-score a b)
  (+ (* a 10) b))
(dp-score 4 2)
EOF
"$PROTEUS" build --enable-synapse-planes --nostdlib -o "$TMP_DIR/valid_dp_bin" "$TMP_DIR/valid_dp.scm"
out_dp="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/valid_dp_bin")"
if [ "$out_dp" != "42" ]; then
  echo "FAIL: valid_dp_bin expected stdout 42, got '$out_dp'" >&2
  exit 1
fi
echo "  [PASS] Valid define-data-plane compiled & ran (stdout=42)"

echo "=== [3/5] Compile-Time Structured Diagnostics (SYNAPSE-AFFINE-001 & 002) ==="
cat > "$TMP_DIR/bad_mut.scm" <<'EOF'
(define-data-plane (bad-mut x)
  (set! x (+ x 1))
  x)
(bad-mut 1)
EOF
set +e
out_mut="$("$COMPILER" --enable-synapse-planes --target=elf -o "$TMP_DIR/bad_mut_bin" "$TMP_DIR/bad_mut.scm" 2>&1)"
rc_mut=$?
set -e
if [ "$rc_mut" -eq 0 ]; then
  echo "FAIL: bad_mut.scm must fail compilation" >&2
  exit 1
fi
echo "$out_mut" | grep -q "SYNAPSE-AFFINE-001" || { echo "FAIL: missing SYNAPSE-AFFINE-001 in: $out_mut" >&2; exit 1; }
echo "$out_mut" | grep -q "fix-hint" || { echo "FAIL: missing fix-hint in: $out_mut" >&2; exit 1; }
echo "  [PASS] SYNAPSE-AFFINE-001 rejected forbidden mutation with fix-hint"

cat > "$TMP_DIR/bad_uam.scm" <<'EOF'
(define-data-plane (bad-uam (: ch channel))
  (channel-close! ch)
  (channel-send! ch 42))
(bad-uam 0)
EOF
set +e
out_uam="$("$COMPILER" --enable-synapse-planes --target=elf -o "$TMP_DIR/bad_uam_bin" "$TMP_DIR/bad_uam.scm" 2>&1)"
rc_uam=$?
set -e
if [ "$rc_uam" -eq 0 ]; then
  echo "FAIL: bad_uam.scm must fail compilation" >&2
  exit 1
fi
echo "$out_uam" | grep -q "SYNAPSE-AFFINE-002" || { echo "FAIL: missing SYNAPSE-AFFINE-002 in: $out_uam" >&2; exit 1; }
echo "$out_uam" | grep -q "fix-hint" || { echo "FAIL: missing fix-hint in: $out_uam" >&2; exit 1; }
echo "  [PASS] SYNAPSE-AFFINE-002 rejected Use-After-Move with fix-hint"

echo "=== [4/5] Zero-libc Embedded DSL × Synapse Data Plane ==="
"$COMPILER" --enable-synapse-planes --nostdlib --target=elf \
  -o "$TMP_DIR/embedded_dp_dsl" examples/synapse/embedded_data_plane_dsl.scm
set +e
dsl_out="$(PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STATS=1 "$TMP_DIR/embedded_dp_dsl" 2>&1)"
rc_dsl=$?
set -e
if [ "$rc_dsl" -ne 0 ]; then
  echo "FAIL: embedded_data_plane_dsl exited non-zero ($rc_dsl): $dsl_out" >&2
  exit 1
fi
echo "$dsl_out" | grep -q "^30$" || { echo "FAIL: embedded_data_plane_dsl expected 30, got: $dsl_out" >&2; exit 1; }
echo "$dsl_out" | grep -q "Collections: 0" || { echo "FAIL: embedded_data_plane_dsl triggered GC: $dsl_out" >&2; exit 1; }
echo "$dsl_out" | grep -q "GC Time: 0 ms" || { echo "FAIL: embedded_data_plane_dsl non-zero GC time: $dsl_out" >&2; exit 1; }
sz="$(stat -c %s "$TMP_DIR/embedded_dp_dsl")"
echo "  [PASS] Zero-libc embedded DSL ran (stdout=30, Collections=0, GC Time=0 ms, size=${sz}B)"

echo "=== [5/5] (proteus net http) c=1,000 Keep-Alive Data Plane Check ==="
"$COMPILER" --target=elf -o "$TMP_DIR/concurrent_http_server_aot" examples/http/concurrent_http_server.scm
go build -o "$TMP_DIR/loadgen" benchmarks/network/loadgen.go
PROTEUS_GC_STATS=1 "$TMP_DIR/concurrent_http_server_aot" 0 1000 > "$TMP_DIR/srv.out" 2> "$TMP_DIR/srv.err" &
SERVER_PID=$!
port=""
for _ in $(seq 1 50); do
  if [ -s "$TMP_DIR/srv.out" ]; then
    port="$(grep -oE '[0-9]+' "$TMP_DIR/srv.out" | tail -n 1 || true)"
    [ -n "$port" ] && break
  fi
  sleep 0.05
done
if [ -z "$port" ]; then
  echo "FAIL: HTTP server did not print listening port" >&2
  cat "$TMP_DIR/srv.err" >&2 || true
  exit 1
fi
bench_json="$("$TMP_DIR/loadgen" -mode http -addr "127.0.0.1:$port" -concurrency 1000 -warmup-ms 400 -duration-ms 1200)"
echo "  [INFO] loadgen: $bench_json"
wait "$SERVER_PID" 2>/dev/null || true
SERVER_PID=""
errs="$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d["errors"])' "$bench_json")"
reqs="$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d["requests"])' "$bench_json")"
if [ "$errs" -ne 0 ] || [ "$reqs" -le 0 ]; then
  echo "FAIL: c=1000 HTTP loadgen failed (requests=$reqs, errors=$errs)" >&2
  exit 1
fi
if [ ! -s "$TMP_DIR/srv.err" ]; then
  echo "FAIL: PROTEUS_GC_STATS=1 produced no stats output" >&2
  exit 1
fi
echo "  [INFO] GC stats: $(cat "$TMP_DIR/srv.err")"
echo "$TMP_DIR/srv.err" >/dev/null
grep -q "Collections: 0" "$TMP_DIR/srv.err" || { echo "FAIL: Non-zero GC collections under c=1000 Keep-Alive!" >&2; cat "$TMP_DIR/srv.err" >&2; exit 1; }
grep -q "GC Time: 0 ms" "$TMP_DIR/srv.err" || { echo "FAIL: Non-zero STW-GC pause time detected under c=1000 Keep-Alive!" >&2; cat "$TMP_DIR/srv.err" >&2; exit 1; }
echo "  [PASS] HTTP c=1,000 Keep-Alive Data Plane (requests=$reqs, errors=0, Collections=0, STW-GC=0ms)"
echo "PASS: test_synapse_dual_plane_e2e (all 5 groups verified)"
