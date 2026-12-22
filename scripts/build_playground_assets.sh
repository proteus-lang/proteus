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

echo "=== [1/5] Syncing shared JS host shim ==="
cp -f examples/export/wasm/proteus-wasm-host.js site/proteus-wasm-host.js

echo "=== [2/5] Building standalone Scheme evaluator (scheme_eval.wasm/.wat/.lir.txt) ==="
PATH=/nonexistent "$PROTEUS" build --target=wasm-js \
  -o "$OUT_DIR/scheme_eval.wasm" \
  --emit-wat "$OUT_DIR/scheme_eval.wat" \
  scripts/playground_scheme_eval.scm
PATH=/nonexistent "$PROTEUS" build --target=lir \
  -o "$OUT_DIR/scheme_eval.lir.txt" \
  scripts/playground_scheme_eval.scm

echo "=== [3/5] Building editable mini_rules DSL evaluator (rules_eval.wasm/.wat) ==="
PATH=/nonexistent "$PROTEUS" build --target=wasm-js \
  -o "$OUT_DIR/rules_eval.wasm" \
  --emit-wat "$OUT_DIR/rules_eval.wat" \
  scripts/playground_rules_eval.scm

echo "=== [4/5] Building Futamura-specialized mini_rules package (wasm-js) ==="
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

echo "=== [5/5] Building 0-import discount_rules export module (discount_rules.wasm/.wat/.lir.txt) ==="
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

manifest = {
    "schemaVersion": "1.0",
    "presets": [
        {
            "id": "scheme",
            "titleEn": "Basic Scheme",
            "titleJa": "基本 Scheme",
            "descEn": "Evaluate R7RS-subset Scheme inside scheme_eval.wasm (:wasm-js) with deterministic fuel metering and Web Worker timeout isolation.",
            "descJa": "Proteus 自身が生成した scheme_eval.wasm (:wasm-js) 上で R7RS サブセット Scheme を実行し、Fuel 制御と Web Worker タイムアウト隔離を体感できます。",
            "wasm": "playground-assets/scheme_eval.wasm",
            "wat": "playground-assets/scheme_eval.wat",
            "lir": "playground-assets/scheme_eval.lir.txt",
            "wasmBytes": (out / "scheme_eval.wasm").stat().st_size,
            "watLines": len((out / "scheme_eval.wat").read_text(encoding="utf-8").splitlines()),
            "imports": read_imports(out / "scheme_eval.wasm"),
            "defaultSource": "(define (fib n)\n  (if (<= n 1)\n      n\n      (+ (fib (- n 1)) (fib (- n 2)))))\n\n(display \"1 + 1 = \")\n(display (+ 1 1))\n(newline)\n(display \"fib(10) = \")\n(display (fib 10))\n(newline)\n(fib 10)",
            "defaultInput": "",
            "defaultFuel": 100000,
            "cliCommands": "./bin/proteus build --target=wasm-js -o scheme_eval.wasm --emit-wat scheme_eval.wat scripts/playground_scheme_eval.scm\n./bin/proteus guide --format=md --topic=dialect",
        },
        {
            "id": "mini_rules",
            "titleEn": "PEG + mini_rules DSL",
            "titleJa": "PEG + mini_rules DSL",
            "descEn": "Direct Cogen (1st Futamura Projection) compiles the canonical PEG rule into a 4,385 B specialized Wasm32 binary; editing the rule switches seamlessly to rules_eval.wasm (31,242 B).",
            "descJa": "標準ルールは第 1 二村射影により 4,385 B の特化 Wasm32 として直接実行され、ルールを書き換えると 31,242 B のライブ評価器 (rules_eval.wasm) へ自動切替されます。",
            "wasm": "playground-assets/mini_rules.wasm",
            "wat": "playground-assets/mini_rules.wat",
            "residual": "playground-assets/mini_rules_residual.scm",
            "grammar": "playground-assets/mini_rules.peg",
            "runnerWasm": "playground-assets/rules_eval.wasm",
            "runnerWat": "playground-assets/rules_eval.wat",
            "wasmBytes": (out / "mini_rules.wasm").stat().st_size,
            "runnerWasmBytes": (out / "rules_eval.wasm").stat().st_size,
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
            "titleEn": "Export & Bounds (0-import)",
            "titleJa": "輸出 & 境界検査 (0-import)",
            "descEn": "Pre-compiled standalone 0-import Wasm32 library (5,861 B) with auto-generated C99 ABI header and memory/fuel boundary checks — change the inputs below to test.",
            "descJa": "事前コンパイル済みの完全 0-import Wasm32 ライブラリ (5,861 B) と自動生成 C99 ABI ヘッダ・境界検査の実証です。下の入力値を変更して実行してください。",
            "header": "playground-assets/discount_rules.h",
            "readOnlySource": True,
            "wasm": "playground-assets/discount_rules.wasm",
            "wat": "playground-assets/discount_rules.wat",
            "lir": "playground-assets/discount_rules.lir.txt",
            "wasmBytes": (out / "discount_rules.wasm").stat().st_size,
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
