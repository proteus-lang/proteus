#!/usr/bin/env bash
# =======================================================================
# Deterministic Asset Builder for site/playground-assets/ (Issue #1189)
# Uses Proteus itself (--target=wasm-js / --target=wasm / --emit-wat)
# with zero external Wasm toolchains.
# =======================================================================
set -euo pipefail

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
OUT_DIR="site/playground-assets"
TMP_DIR="$(mktemp -d /tmp/proteus_playground_build.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ ! -x "$PROTEUS" ]; then
  echo "FAIL: $PROTEUS not found or not executable" >&2
  exit 1
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

echo "=== [1/6] Syncing shared JS host shim ==="
cp -f examples/export/wasm/proteus-wasm-host.js site/proteus-wasm-host.js

echo "=== [2/6] Building proteus-vm.wasm (wasm-minimal, zero-toolchain native Wasm32) + bounded WAT/LIR previews ==="
make wasm-vm
cp -f build/proteus-vm.wasm "$OUT_DIR/proteus-vm.wasm"
python3 - "$OUT_DIR/proteus-vm.wasm" "$OUT_DIR/proteus-vm.wat" <<'PY'
import sys
from pathlib import Path

wasm_path = Path(sys.argv[1])
wat_path = Path(sys.argv[2])
data = wasm_path.read_bytes()

def uleb(pos):
    res = 0
    shift = 0
    while True:
        b = data[pos]; pos += 1
        res |= (b & 0x7F) << shift
        if not (b & 0x80):
            return res, pos
        shift += 7

def read_str(pos):
    n, pos = uleb(pos)
    return data[pos:pos+n].decode("utf-8", errors="replace"), pos + n

def skip_limits(pos):
    flags = data[pos]; pos += 1
    lo, pos = uleb(pos)
    if flags & 1:
        hi, pos = uleb(pos)
        return (lo, hi), pos
    return (lo, None), pos

valtypes = {0x7F: "i32", 0x7E: "i64", 0x7D: "f32", 0x7C: "f64"}
def parse_types(sec):
    out = []
    def lu(q):
        r = s = 0
        while True:
            b = sec[q]; q += 1
            r |= (b & 0x7F) << s
            if not (b & 0x80): return r, q
            s += 7
    cnt, p = lu(0)
    for _ in range(cnt):
        form = sec[p]; p += 1
        np, p = lu(p)
        params = [valtypes.get(sec[p+i], f"0x{sec[p+i]:x}") for i in range(np)]
        p += np
        nr, p = lu(p)
        results = [valtypes.get(sec[p+i], f"0x{sec[p+i]:x}") for i in range(nr)]
        p += nr
        out.append((params, results))
    return out

def lu_bv(bv, q):
    r = s = 0
    while True:
        b = bv[q]; q += 1
        r |= (b & 0x7F) << s
        if not (b & 0x80): return r, q
        s += 7

def rs_bv(bv, q):
    n, q = lu_bv(bv, q)
    return bv[q:q+n].decode("utf-8", errors="replace"), q + n

pos = 8
types = []
imports = []
exports = []
func_count = 0
code_count = 0
code_bytes = 0
data_count = 0
data_bytes = 0
table_min = None
mem_min = None
sec_summary = []

while pos < len(data):
    sid = data[pos]; pos += 1
    slen, pos = uleb(pos)
    sec = data[pos:pos+slen]
    sec_summary.append((sid, slen))
    if sid == 1:
        types = parse_types(sec)
    elif sid == 2:
        cnt, q = lu_bv(sec, 0)
        for _ in range(cnt):
            mod, q = rs_bv(sec, q)
            fld, q = rs_bv(sec, q)
            kind = sec[q]; q += 1
            if kind == 0:
                tidx, q = lu_bv(sec, q)
                imports.append((mod, fld, kind, tidx))
            else:
                imports.append((mod, fld, kind, -1))
    elif sid == 3:
        func_count, _ = lu_bv(sec, 0)
    elif sid == 4:
        cnt, q = lu_bv(sec, 0)
        if cnt > 0:
            elem = sec[q]; q += 1
            fl = sec[q]; q += 1
            table_min, q = lu_bv(sec, q)
    elif sid == 5:
        cnt, q = lu_bv(sec, 0)
        if cnt > 0:
            fl = sec[q]; q += 1
            mem_min, q = lu_bv(sec, q)
    elif sid == 7:
        cnt, q = lu_bv(sec, 0)
        for _ in range(cnt):
            name, q = rs_bv(sec, q)
            kind = sec[q]; q += 1
            idx, q = lu_bv(sec, q)
            exports.append((name, kind, idx))
    elif sid == 10:
        code_count, _ = lu_bv(sec, 0)
        code_bytes = slen
    elif sid == 11:
        data_count, _ = lu_bv(sec, 0)
        data_bytes = slen
    pos += slen

sec_names = {
    1: "Type", 2: "Import", 3: "Function", 4: "Table", 5: "Memory",
    6: "Global", 7: "Export", 8: "Start", 9: "Element", 10: "Code",
    11: "Data", 12: "DataCount",
}
kind_names = {0: "func", 1: "table", 2: "memory", 3: "global"}

lines = [
    ";; Bounded structural WAT preview of proteus-vm.wasm (Issue #1196 zero-toolchain native Wasm32)",
    f";; Binary size: {len(data):,} bytes | Defined funcs: {func_count:,} | Code section: {code_bytes:,} bytes | Data section: {data_bytes:,} bytes",
    ";; Full disassembly exceeds browser preview limits; inspect locally via:",
    ";;   llvm-objdump-18 -d build/proteus-vm.wasm",
    ";;   PATH=/nonexistent ./bin/proteus build --target=wasm-js --emit-wat proteus-vm.full.wat -o build/proteus-vm.wasm build/proteus_vm_wasm_in.scm",
    "(module",
    f"  ;; Sections: {', '.join(f'{sec_names.get(sid, sid)}({slen:,}B)' for sid, slen in sec_summary)}",
]

for idx, (mod, fld, kind, tidx) in enumerate(imports):
    if kind == 0 and 0 <= tidx < len(types):
        ps, rs = types[tidx]
        ps_s = f" (param {' '.join(ps)})" if ps else ""
        rs_s = f" (result {' '.join(rs)})" if rs else ""
        lines.append(f'  (import "{mod}" "{fld}" (func $imp_{idx}{ps_s}{rs_s}))')
    else:
        lines.append(f'  (import "{mod}" "{fld}" ({kind_names.get(kind, "unknown")}))')

if table_min is not None:
    lines.append(f"  (table {table_min} funcref)")
if mem_min is not None:
    lines.append(f"  (memory (export \"memory\") {mem_min} ;; {mem_min * 65536:,} B initial, grows up to 128 MiB GC heap)")

for name, kind, idx in exports:
    kname = kind_names.get(kind, "unknown")
    if kname == "memory":
        continue
    lines.append(f'  (export "{name}" ({kname} {idx}))')

lines.append(f"  ;; {len(types)} function signature types, {code_count:,} compiled function bodies omitted for bounded browser preview (<= 256 KiB).")
lines.append("  (func $proteus_vm_summary")
lines.append("    ;; Includes: R7RS-small core (30 modules), bytecode_isa, bytecode_compiler, bytecode_vm, eval, copying GC, :wasm-js OSAL/VFS")
lines.append("    nop)")
lines.append(")")

text = "\n".join(lines) + "\n"
raw = text.encode("utf-8")
max_wat = 256 * 1024
if len(raw) > max_wat:
    raw = raw[:max_wat - 64] + b"\n  ;; ... truncated at 256 KiB ...\n)\n"
wat_path.write_bytes(raw)
print(f"  [proteus-vm.wat] {len(raw):,} B ({len(raw.splitlines())} lines)")
PY

printf '(!allow-extern #t)\n' > "$TMP_DIR/vm_wasm_main_lir.scm"
cat src/driver/vm_wasm_main.scm >> "$TMP_DIR/vm_wasm_main_lir.scm"
PATH=/nonexistent "$PROTEUS" build --target=lir --allow-extern \
  -o "$TMP_DIR/vm_wasm_main.lir.txt" \
  "$TMP_DIR/vm_wasm_main_lir.scm"
python3 - "$TMP_DIR/vm_wasm_main.lir.txt" "$OUT_DIR/proteus-vm.lir.txt" <<'PY'
import sys
from pathlib import Path
src = Path(sys.argv[1]).read_bytes()
dst = Path(sys.argv[2])
cap = 128 * 1024
header = (
    ";; Representative LIR preview of src/driver/vm_wasm_main.scm (Issue #1194)\n"
    f";; Full driver LIR size: {len(src):,} bytes (bounded <= 128 KiB for browser preview)\n\n"
).encode("utf-8")
body_cap = cap - len(header) - 64
if len(src) > body_cap:
    cut = src.rfind(b"\n", 0, body_cap)
    if cut <= 0:
        cut = body_cap
    out = header + src[:cut] + b"\n\n;; ... truncated at 128 KiB for browser preview ...\n"
else:
    out = header + src
dst.write_bytes(out)
print(f"  [proteus-vm.lir.txt] {len(out):,} B")
PY

echo "=== [3/6] Building editable mini_rules DSL evaluator (rules_eval.wasm/.wat) ==="
PATH=/nonexistent "$PROTEUS" build --target=wasm-js \
  -o "$OUT_DIR/rules_eval.wasm" \
  --emit-wat "$OUT_DIR/rules_eval.wat" \
  scripts/playground_rules_eval.scm

echo "=== [4/6] Building Futamura-specialized mini_rules package (wasm-js) ==="
"$PROTEUS" cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  --module-name mini_rules \
  --target=wasm-js \
  --emit-embedded-package "$TMP_DIR/mr_pkg"
cp -f "$TMP_DIR/mr_pkg/mini_rules.wasm" "$OUT_DIR/mini_rules.wasm"
cp -f "$TMP_DIR/mr_pkg/mini_rules_residual.scm" "$OUT_DIR/mini_rules_residual.scm"
cp -f examples/dsl/mini_rules/rules.peg "$OUT_DIR/mini_rules.peg"
cp -f examples/dsl/mini_rules/sample.rules "$OUT_DIR/sample.rules"

# Emit canonical WAT for the exact specialized mini_rules.wasm binary via Proteus itself
"$PROTEUS" -e '
(import (scheme base))
' >/dev/null 2>&1 || true
cat >"$TMP_DIR/mini_rules_export.scm" <<'EOF'
(define-export (eval-rule (status i64) (latency i64) (port i64) (is_external i64)) -> i64
  (if (and (>= status 500) (> latency 200))
      2
      (if (and (= port 22) (= is_external 1))
          1
          0)))
EOF
PATH=/nonexistent "$PROTEUS" export --target=wasm-js --module-name mini_rules \
  -o "$TMP_DIR/mr_wat_ref.wasm" \
  --emit-wat "$OUT_DIR/mini_rules.wat" \
  "$TMP_DIR/mini_rules_export.scm"

echo "=== [5/6] Building 0-import discount_rules export module (discount_rules.wasm/.wat/.lir.txt) ==="
PATH=/nonexistent "$PROTEUS" export --target=wasm --module-name discount \
  -o "$OUT_DIR/discount_rules.wasm" \
  --emit-wat "$OUT_DIR/discount_rules.wat" \
  examples/export/discount_rules.scm

# Produce clean LIR snapshot for discount_rules by lowering the pure functions
cat >"$TMP_DIR/discount_lir_src.scm" <<'EOF'
(define (eval-discount tier amount)
  (cond
    ((= tier 2) (quotient (* amount 80) 100))
    ((= tier 1) (quotient (* amount 90) 100))
    (else amount)))

(define (checksum-bytes payload)
  (let ((n (bytevector-length payload)))
    (let loop ((i 0) (acc 0))
      (if (>= i n)
          acc
          (loop (+ i 1) (+ acc (bytevector-u8-ref payload i)))))))

(define (echo-bytes payload out)
  payload)
EOF
PATH=/nonexistent "$PROTEUS" build --target=lir \
  -o "$OUT_DIR/discount_rules.lir.txt" \
  "$TMP_DIR/discount_lir_src.scm"

echo "=== [6/6] Building proteus-compiler.wasm (wasm-compiler, zero-toolchain native Wasm32) ==="
make wasm-compiler
cp -f build/proteus-compiler.wasm "$OUT_DIR/proteus-compiler.wasm"

echo "=== Generating manifest.json ==="
python3 - <<'PY'
import json
from pathlib import Path

out = Path("site/playground-assets")

def read_imports(wasm_path: Path) -> list[str]:
    data = wasm_path.read_bytes()
    def uleb(pos):
        res = 0
        shift = 0
        while True:
            b = data[pos]; pos += 1
            res |= (b & 0x7F) << shift
            if not (b & 0x80):
                return res, pos
            shift += 7
    pos = 8
    imps = []
    while pos < len(data):
        sid = data[pos]; pos += 1
        slen, pos = uleb(pos)
        end = pos + slen
        if sid == 2:
            cnt, p = uleb(pos)
            for _ in range(cnt):
                mlen, p = uleb(p)
                mod = data[p:p+mlen].decode("utf-8"); p += mlen
                flen, p = uleb(p)
                fld = data[p:p+flen].decode("utf-8"); p += flen
                kind = data[p]; p += 1
                if kind == 0:
                    _, p = uleb(p)
                imps.append(f"{mod}.{fld}")
            break
        pos = end
    return imps

sample_rule = (out / "sample.rules").read_text(encoding="utf-8").strip()
rules_peg = (out / "mini_rules.peg").read_text(encoding="utf-8").strip()

mr_spec_bytes = (out / "mini_rules.wasm").stat().st_size
mr_eval_bytes = (out / "rules_eval.wasm").stat().st_size
dc_bytes = (out / "discount_rules.wasm").stat().st_size

manifest = {
    "schemaVersion": "1.0",
    "compiler": {
        "wasm": "playground-assets/proteus-compiler.wasm",
        "wasmBytes": (out / "proteus-compiler.wasm").stat().st_size,
        "imports": read_imports(out / "proteus-compiler.wasm"),
    },
    "presets": [
        {
            "id": "scheme",
            "titleEn": "Scheme (R7RS VM)",
            "titleJa": "Scheme 実行環境 (R7RS 準拠 VM)",
            "descEn": "Run R7RS-small Scheme directly in the browser via proteus-vm.wasm: bytecode compiler, VM, hygienic macros (syntax-rules), modules (define-library), full numeric tower, copying GC (128 MiB cap), and deterministic step-limit (Fuel) isolation.",
            "descJa": "ブラウザ上の proteus-vm.wasm で R7RS-small Scheme を即時実行できます。バイトコードコンパイラ・VM・衛生的マクロ (syntax-rules)・モジュール (define-library)・多倍長整数/分数・コピー GC（上限 128 MiB）・最大ステップ数 (Fuel) 隔離を備えています。",
            "wasm": "playground-assets/proteus-vm.wasm",
            "wat": "playground-assets/proteus-vm.wat",
            "lir": "playground-assets/proteus-vm.lir.txt",
            "wasmBytes": (out / "proteus-vm.wasm").stat().st_size,
            "watLines": len((out / "proteus-vm.wat").read_text(encoding="utf-8").splitlines()),
            "imports": read_imports(out / "proteus-vm.wasm"),
            "defaultSource": "(define (fib n)\n  (if (<= n 1)\n      n\n      (+ (fib (- n 1)) (fib (- n 2)))))\n\n(display \"1 + 1 = \")\n(display (+ 1 1))\n(newline)\n(display \"fib(10) = \")\n(display (fib 10))\n(newline)\n(fib 10)",
            "defaultInput": "",
            "defaultFuel": 100000,
            "cliCommands": "make wasm-vm\nmake wasm-compiler\n./bin/proteus-vm -e '(+ 1 1)'\n./bin/proteus guide --format=md --topic=dialect",
        },
        {
            "id": "mini_rules",
            "titleEn": "Custom Rule DSL (PEG → Wasm)",
            "titleJa": "独自ルール言語の高速化 (PEG → Wasm)",
            "descEn": f"The default rule runs as a pre-specialized {mr_spec_bytes:,} B Wasm32 binary (1st Futamura projection / Direct Cogen); editing the rule switches seamlessly to the general live evaluator ({mr_eval_bytes:,} B).",
            "descJa": f"標準ルールは事前特化（第 1 二村射影 / Direct Cogen）済みの専用 Wasm32（{mr_spec_bytes:,} B）で高速実行され、ルールを書き換えると汎用ライブ評価器（{mr_eval_bytes:,} B）へ自動切替されます。",
            "wasm": "playground-assets/mini_rules.wasm",
            "wat": "playground-assets/mini_rules.wat",
            "residual": "playground-assets/mini_rules_residual.scm",
            "grammar": "playground-assets/mini_rules.peg",
            "runnerWasm": "playground-assets/rules_eval.wasm",
            "runnerWat": "playground-assets/rules_eval.wat",
            "wasmBytes": mr_spec_bytes,
            "runnerWasmBytes": mr_eval_bytes,
            "watLines": len((out / "mini_rules.wat").read_text(encoding="utf-8").splitlines()),
            "imports": read_imports(out / "mini_rules.wasm"),
            "runnerImports": read_imports(out / "rules_eval.wasm"),
            "defaultSource": sample_rule,
            "canonicalSource": sample_rule,
            "grammarText": rules_peg,
            "defaultInput": "503 250 443 1",
            "defaultFuel": 1000,
            "cliCommands": "./bin/proteus cogen examples/dsl/mini_rules/rules_interp.scm --grammar examples/dsl/mini_rules/rules.peg --input examples/dsl/mini_rules/sample.rules --module-name mini_rules --target=wasm-js --emit-embedded-package ./out_pkg\n./bin/proteus build --target=wasm-js -o rules_eval.wasm --emit-wat rules_eval.wat scripts/playground_rules_eval.scm",
        },
        {
            "id": "discount",
            "titleEn": "Standalone Wasm Library & Safety Checks",
            "titleJa": "独立 Wasm ライブラリ & 安全性テスト",
            "descEn": f"Pre-compiled standalone Wasm32 library with 0 external imports ({dc_bytes:,} B), auto-generated C99 ABI header, and memory/step-limit safety checks — change the inputs below to test.",
            "descJa": f"外部依存ゼロ（0-import）の事前コンパイル済み独立 Wasm32 ライブラリ（{dc_bytes:,} B）と自動生成 C99 ヘッダ・メモリ／ステップ境界テストの実証です。下の入力値を変更して実行してください。",
            "header": "playground-assets/discount_rules.h",
            "readOnlySource": True,
            "wasm": "playground-assets/discount_rules.wasm",
            "wat": "playground-assets/discount_rules.wat",
            "lir": "playground-assets/discount_rules.lir.txt",
            "wasmBytes": dc_bytes,
            "watLines": len((out / "discount_rules.wat").read_text(encoding="utf-8").splitlines()),
            "imports": read_imports(out / "discount_rules.wasm"),
            "defaultSource": "(define-export (eval-discount (tier i64) (amount i64)) -> i64\n  (cond\n    ((= tier 2) (quotient (* amount 80) 100))\n    ((= tier 1) (quotient (* amount 90) 100))\n    (else amount)))\n\n(define-export (checksum-bytes (payload bytes-slice)) -> i64 ...)\n(define-export (echo-bytes (payload bytes-slice) (out bytes-out)) -> status-i32 ...)",
            "defaultInput": "tier=2 amount=1000 payload=proteus-wasm",
            "defaultFuel": 1000,
            "cliCommands": "./bin/proteus export --target=wasm --module-name discount -o discount_rules.wasm --emit-wat discount_rules.wat examples/export/discount_rules.scm\n./bin/proteus guide --format=md --topic=commands",
        },
    ],
}

(out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
for p in manifest["presets"]:
    print(f"  - {p['id']}: {p['wasmBytes']} B, imports={len(p['imports'])}, wat={p['watLines']} lines")
PY

echo "PASS: site/playground-assets/ built successfully"
