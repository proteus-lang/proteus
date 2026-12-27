#!/usr/bin/env bash
# ==============================================================================
# Proteus Route 1 C-Derived External .sld Library Factory (Issue #1290)
#
# Modes:
#   --list          List manifest entries
#   --build         Validate, sanitize-check, deterministically emit & lint .sld
#   --verify        Validate, sanitize-check & lint (no writes to output_sld)
#   --check-fresh   Regenerate in temp dir and verify SHA-256 parity with output_sld
#
# Options:
#   --manifest=PATH Override manifest path (default: third_party/c_libs/manifest.tsv)
#   --lib=ID        Process only the specified library id
#   --out-dir=DIR   Write/check outputs under DIR/<id>.sld instead of output_sld
#   --offline       Force PROTEUS_OFFLINE=1 (no network fetches)
#
# Security:
#   - Zero shell eval; strict IFS=$'\t' parsing with exact 14-column check (CWE-20/78)
#   - Pinned SHA-256 verification on vendored/tarball sources & tests (CWE-354/494)
#   - Relative path & tar-entry traversal checks (CWE-22)
#   - Allow-listed SPDX licenses, cflags, mem_bytes, reserved namespaces (CWE-20/78/94/400)
#   - Mandatory pre-conversion proteus-cc --sanitize-bounds gate (CWE-119/125/787)
#   - Double-generation SHA-256 determinism & zero timestamp/abs-path provenance header
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=./third_party_cache.sh
source "$SCRIPT_DIR/third_party_cache.sh"

PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"
LINT_BIN="${LINT_BIN:-$PROTEUS_DIR/build/lint_sexpr}"
MANIFEST="$PROTEUS_DIR/third_party/c_libs/manifest.tsv"
MODE=""
ONLY_LIB=""
OUT_DIR=""
MAX_SLD_BYTES=4194304 # 4 MiB CWE-400 per-library output cap

SYS_INCS=(-I/usr/include -I/usr/include/x86_64-linux-gnu)

usage() {
    echo "Usage: gen_c_derived_sld.sh (--list|--build|--verify|--check-fresh) [--manifest=PATH] [--lib=ID] [--out-dir=DIR] [--offline]" >&2
    exit 1
}

for arg in "$@"; do
    case "$arg" in
        --list) MODE="list" ;;
        --build) MODE="build" ;;
        --verify) MODE="verify" ;;
        --check-fresh) MODE="check-fresh" ;;
        --manifest=*) MANIFEST="${arg#--manifest=}" ;;
        --lib=*) ONLY_LIB="${arg#--lib=}" ;;
        --out-dir=*) OUT_DIR="${arg#--out-dir=}" ;;
        --offline) PROTEUS_OFFLINE=1; export PROTEUS_OFFLINE ;;
        -h|--help) usage ;;
        *) echo "ERROR: Unknown argument: $arg" >&2; usage ;;
    esac
done

[ -n "$MODE" ] || usage
[ -f "$MANIFEST" ] || { echo "ERROR: Manifest not found: $MANIFEST" >&2; exit 1; }

TMP_WORK="$(mktemp -d /tmp/proteus_sld_factory.XXXXXX)"
trap 'rm -rf "$TMP_WORK"' EXIT

validate_entry() {
    local id="$1" version="$2" kind="$3" src_ref="$4" src_sha="$5"
    local spdx="$6" lib_name="$7" prefix="$8" mem_bytes="$9"
    local exports="${10}" cflags="${11}" tv_src="${12}" tv_sha="${13}" out_sld="${14}"

    if ! [[ "$id" =~ ^[a-z][a-z0-9_]*$ ]]; then
        echo "ERROR: Invalid library id '$id' (CWE-20)" >&2; return 1
    fi
    if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([+-][A-Za-z0-9.-]+)?$ ]]; then
        echo "ERROR: Invalid version '$version' for $id (CWE-20)" >&2; return 1
    fi
    case "$kind" in
        vendored|tarball) ;;
        *) echo "ERROR: Invalid source_kind '$kind' for $id (CWE-20)" >&2; return 1 ;;
    esac
    if ! [[ "$src_sha" =~ ^[0-9a-f]{64}$ ]]; then
        echo "ERROR: Invalid source_sha256 for $id (CWE-494)" >&2; return 1
    fi
    if ! [[ "$tv_sha" =~ ^[0-9a-f]{64}$ ]]; then
        echo "ERROR: Invalid test_vector_sha256 for $id (CWE-494)" >&2; return 1
    fi
    if ! [[ "$spdx" =~ ^(MIT|BSD-2-Clause|BSD-3-Clause|Zlib|Apache-2\.0|Unlicense|0BSD)$ ]]; then
        echo "ERROR: Disallowed SPDX license '$spdx' for $id (CWE-20)" >&2; return 1
    fi
    if ! [[ "$lib_name" =~ ^[a-zA-Z][a-zA-Z0-9_-]*(\.[a-zA-Z][a-zA-Z0-9_-]*){0,7}$ ]]; then
        echo "ERROR: Invalid lib_name '$lib_name' for $id (CWE-94)" >&2; return 1
    fi
    local head_seg
    head_seg="$(printf '%s' "${lib_name%%.*}" | tr '[:upper:]' '[:lower:]')"
    if [ "$head_seg" = "scheme" ] || [ "$head_seg" = "srfi" ]; then
        echo "ERROR: Reserved library namespace '$head_seg' forbidden for $id (CWE-94)" >&2; return 1
    fi
    if ! [[ "$prefix" =~ ^[a-zA-Z][a-zA-Z0-9_-]*$ ]]; then
        echo "ERROR: Invalid prefix '$prefix' for $id (CWE-94)" >&2; return 1
    fi
    if ! [[ "$mem_bytes" =~ ^[0-9]+$ ]] || [ "$mem_bytes" -lt 65536 ] || [ "$mem_bytes" -gt 67108864 ]; then
        echo "ERROR: mem_bytes '$mem_bytes' out of [65536, 67108864] for $id (CWE-400)" >&2; return 1
    fi
    if ! [[ "$exports" =~ ^[a-zA-Z_][a-zA-Z0-9_]*(,[a-zA-Z_][a-zA-Z0-9_]*)*$ ]]; then
        echo "ERROR: Invalid exports list '$exports' for $id (CWE-20)" >&2; return 1
    fi
    # Validate cflags token by token against strict allow-list (CWE-78)
    local tok
    for tok in $cflags; do
        if ! [[ "$tok" =~ ^(-O|-O0|-O2|-std=c99|-std=c11|-D[A-Za-z_][A-Za-z0-9_=]*)$ ]]; then
            echo "ERROR: Disallowed cflag token '$tok' for $id (CWE-78)" >&2; return 1
        fi
    done
    if [ "$kind" = "vendored" ]; then
        proteus_verify_safe_relpath "$src_ref" || return 1
    else
        local url_part="${src_ref%%#*}"
        local frag_part=""
        if [ "$url_part" != "$src_ref" ]; then
            frag_part="${src_ref#*#}"
            proteus_verify_safe_relpath "$frag_part" || return 1
        fi
        case "$url_part" in
            https://*|http://*) ;;
            *) proteus_verify_safe_relpath "$url_part" || return 1 ;;
        esac
    fi
    proteus_verify_safe_relpath "$tv_src" || return 1
    proteus_verify_safe_relpath "$out_sld" || return 1
    if ! [[ "$out_sld" =~ ^lib/proteus/contrib/[a-z][a-z0-9_-]*(/[a-z][a-z0-9_-]*)?\.sld$ ]]; then
        echo "ERROR: output_sld must reside under lib/proteus/contrib/<name>[/<subname>].sld (CWE-22): $out_sld" >&2; return 1
    fi
    return 0
}

process_entry() {
    local id="$1" version="$2" kind="$3" src_ref="$4" src_sha="$5"
    local spdx="$6" lib_name="$7" prefix="$8" mem_bytes="$9"
    local exports="${10}" cflags="${11}" tv_src="${12}" tv_sha="${13}" out_sld="${14}"

    validate_entry "$id" "$version" "$kind" "$src_ref" "$src_sha" "$spdx" \
        "$lib_name" "$prefix" "$mem_bytes" "$exports" "$cflags" "$tv_src" "$tv_sha" "$out_sld" || return 1

    if [ "$MODE" = "list" ]; then
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$version" "$kind" "$spdx" "$lib_name" "$out_sld"
        return 0
    fi

    echo "=== Processing C-derived .sld library: $id ($lib_name v$version, SPDX: $spdx) ==="
    local entry_tmp="$TMP_WORK/$id"
    local src_dir="$entry_tmp/src"
    mkdir -p "$src_dir"

    # 1. Supply-chain fetch & pinned SHA-256 verification (CWE-22/354/494)
    local url_part="${src_ref%%#*}"
    local frag_part=""
    if [ "$url_part" != "$src_ref" ]; then
        frag_part="${src_ref#*#}"
    fi
    local fetch_rc=0
    proteus_fetch_manifest_source "$kind" "$url_part" "$src_sha" "$src_dir" "$id source" || fetch_rc=$?
    if [ "$fetch_rc" -ne 0 ]; then
        return "$fetch_rc"
    fi

    local src_c=""
    if [ "$kind" = "vendored" ]; then
        src_c="$src_dir/$(basename "$url_part")"
    elif [ -n "$frag_part" ]; then
        src_c="$src_dir/$frag_part"
    else
        local found_cnt
        found_cnt="$(find "$src_dir" -maxdepth 3 -type f -name '*.c' ! -name 'test*' | wc -l | tr -d ' ')"
        if [ "$found_cnt" != "1" ]; then
            echo "ERROR: Expected exactly 1 non-test .c file in tarball for $id (found $found_cnt); specify #<relpath> in source_ref" >&2
            return 1
        fi
        src_c="$(find "$src_dir" -maxdepth 3 -type f -name '*.c' ! -name 'test*' | head -n 1)"
    fi
    [ -f "$src_c" ] || { echo "ERROR: Source C file not found after fetch: $src_c" >&2; return 1; }

    local tv_c="$PROTEUS_DIR/$tv_src"
    proteus_verify_file_sha256 "$tv_c" "$tv_sha" "$id test_vectors" || return 1

    # 2. Pre-conversion bounds & NULL safety gate (CWE-119/125/787)
    local -a cflag_arr=()
    local tok
    for tok in $cflags; do
        cflag_arr+=("$tok")
    done

    local san_bin="$entry_tmp/${id}_san"
    env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" --sanitize-bounds --linker=host -O2 \
        "${SYS_INCS[@]}" "$src_c" "$tv_c" -o "$san_bin" >/dev/null
    local san_out
    san_out="$(timeout 30 "$san_bin")"
    echo "  [PASS] --sanitize-bounds test vectors passed ($san_out)"

    # 3. Double-generation determinism check (--target=scheme-lib)
    local is_dual=0
    local -a ctx_args=()
    if [ "$kind" = "vendored" ] && [ "$out_sld" = "lib/proteus/contrib/${id}/portable.sld" ] && [ "$lib_name" = "proteus.contrib.${id}.portable" ]; then
        is_dual=1
        ctx_args=(--scheme-lib-ctx-name="$id")
    fi

    local raw1="$entry_tmp/${id}_raw1.sld"
    local raw2="$entry_tmp/${id}_raw2.sld"
    env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" --target=scheme-lib \
        --scheme-lib-name="$lib_name" \
        --scheme-lib-prefix="$prefix" \
        --scheme-lib-mem="$mem_bytes" \
        --scheme-lib-export="$exports" \
        "${ctx_args[@]}" \
        "${cflag_arr[@]}" -o "$raw1" "$src_c"
    env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" --target=scheme-lib \
        --scheme-lib-name="$lib_name" \
        --scheme-lib-prefix="$prefix" \
        --scheme-lib-mem="$mem_bytes" \
        --scheme-lib-export="$exports" \
        "${ctx_args[@]}" \
        "${cflag_arr[@]}" -o "$raw2" "$src_c"

    local h1 h2
    h1="$(sha256sum "$raw1" | awk '{print $1}')"
    h2="$(sha256sum "$raw2" | awk '{print $1}')"
    if [ "$h1" != "$h2" ]; then
        echo "ERROR: Non-deterministic .sld output for $id ($h1 != $h2)" >&2
        return 1
    fi
    echo "  [PASS] Deterministic double-generation verified (body SHA-256: ${h1:0:16}...)"

    # 4. Prepend Traceability & zero-timestamp/zero-abspath provenance header
    local staged="$entry_tmp/${id}.sld"
    {
        printf ';;; Traceability: docs/ref_r7rs_compliance.md\n'
        printf ';;; Auto-generated by scripts/gen_c_derived_sld.sh (Issue #1290) -- DO NOT EDIT\n'
        printf ';;; Provenance: id=%s version=%s spdx=%s source_sha256=%s\n' \
            "$id" "$version" "$spdx" "$src_sha"
        cat "$raw1"
    } > "$staged"

    local sz
    sz="$(wc -c < "$staged" | tr -d ' ')"
    if [ "$sz" -gt "$MAX_SLD_BYTES" ]; then
        echo "ERROR: Generated .sld exceeds CWE-400 limit ($sz > $MAX_SLD_BYTES bytes)" >&2
        return 1
    fi
    if grep -qE '(/workspace/|/root/)' "$staged"; then
        echo "ERROR: Absolute workspace path leaked into generated .sld for $id" >&2
        return 1
    fi

    # 5. S-expression lint verification
    "$LINT_BIN" -q "$staged"
    echo "  [PASS] lint_sexpr passed ($sz bytes)"

    # 5b. Dual-Mode facade generation & 5-gate verification (Issue #1305)
    local dual_staged=""
    local dual_dest=""
    local dual_sz=0
    if [ "$is_dual" -eq 1 ]; then
        local hdr_ref="${src_ref%.c}.h"
        proteus_verify_safe_relpath "$hdr_ref" || return 1
        case "$hdr_ref" in
            "third_party/c_libs/${id}/"*) ;;
            *) echo "ERROR: Dual-Mode header must reside under third_party/c_libs/${id}/ (CWE-22): $hdr_ref" >&2; return 1 ;;
        esac
        local hdr_abs="$PROTEUS_DIR/$hdr_ref"
        if [ ! -f "$hdr_abs" ]; then
            echo "ERROR: Missing public C header for Dual-Mode facade $id: $hdr_ref" >&2
            return 1
        fi
        local hdr_sha
        hdr_sha="$(sha256sum "$hdr_abs" | awk '{print $1}')"

        local dual_raw1="$entry_tmp/${id}_dual1.sld"
        local dual_raw2="$entry_tmp/${id}_dual2.sld"
        env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" --target=scheme-lib \
            --scheme-lib-name="proteus.contrib.${id}" \
            --scheme-lib-ctx-name="$id" \
            --scheme-lib-prefix="$prefix" \
            --scheme-lib-mem="$mem_bytes" \
            --scheme-lib-export="$exports" \
            --scheme-lib-dual-header="$hdr_ref" \
            --scheme-lib-dual-source="$src_ref" \
            --scheme-lib-portable-lib="$lib_name" \
            "${cflag_arr[@]}" -o "$dual_raw1" "$src_c"
        env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" --target=scheme-lib \
            --scheme-lib-name="proteus.contrib.${id}" \
            --scheme-lib-ctx-name="$id" \
            --scheme-lib-prefix="$prefix" \
            --scheme-lib-mem="$mem_bytes" \
            --scheme-lib-export="$exports" \
            --scheme-lib-dual-header="$hdr_ref" \
            --scheme-lib-dual-source="$src_ref" \
            --scheme-lib-portable-lib="$lib_name" \
            "${cflag_arr[@]}" -o "$dual_raw2" "$src_c"

        local dh1 dh2
        dh1="$(sha256sum "$dual_raw1" | awk '{print $1}')"
        dh2="$(sha256sum "$dual_raw2" | awk '{print $1}')"
        if [ "$dh1" != "$dh2" ]; then
            echo "ERROR: Non-deterministic Dual-Mode facade output for $id ($dh1 != $dh2)" >&2
            return 1
        fi
        echo "  [PASS] Dual-Mode facade deterministic double-generation verified (body SHA-256: ${dh1:0:16}...)"

        dual_staged="$entry_tmp/${id}_dual.sld"
        {
            printf ';;; Traceability: docs/ref_r7rs_compliance.md\n'
            printf ';;; Auto-generated by scripts/gen_c_derived_sld.sh (Issue #1305) -- DO NOT EDIT\n'
            printf ';;; Provenance: id=%s version=%s spdx=%s source_sha256=%s\n' \
                "$id" "$version" "$spdx" "$src_sha"
            printf ';;; Header-Provenance: header=%s header_sha256=%s\n' \
                "$hdr_ref" "$hdr_sha"
            cat "$dual_raw1"
        } > "$dual_staged"

        dual_sz="$(wc -c < "$dual_staged" | tr -d ' ')"
        if [ "$dual_sz" -gt "$MAX_SLD_BYTES" ]; then
            echo "ERROR: Generated Dual-Mode facade exceeds CWE-400 limit ($dual_sz > $MAX_SLD_BYTES bytes)" >&2
            return 1
        fi
        if grep -qE '(/workspace/|/root/)' "$dual_staged"; then
            echo "ERROR: Absolute workspace path leaked into generated Dual-Mode facade for $id" >&2
            return 1
        fi
        "$LINT_BIN" -q "$dual_staged"
        echo "  [PASS] Dual-Mode facade lint_sexpr passed ($dual_sz bytes)"

        dual_dest="$PROTEUS_DIR/lib/proteus/contrib/${id}.sld"
        if [ -n "$OUT_DIR" ]; then
            dual_dest="$OUT_DIR/${id}.sld"
        fi
    fi

    # 6. Output / freshness action
    local dest="$PROTEUS_DIR/$out_sld"
    if [ -n "$OUT_DIR" ]; then
        if [ "$is_dual" -eq 1 ]; then
            mkdir -p "$OUT_DIR/${id}"
            dest="$OUT_DIR/${id}/portable.sld"
        else
            mkdir -p "$OUT_DIR"
            dest="$OUT_DIR/$(basename "$out_sld")"
        fi
    fi

    case "$MODE" in
        verify)
            echo "  [PASS] Verified $id (no output written)"
            ;;
        build)
            mkdir -p "$(dirname "$dest")"
            cp -f "$staged" "$dest.tmp" && mv -f "$dest.tmp" "$dest"
            echo "  [PASS] Wrote $dest ($sz bytes, SHA-256: $(sha256sum "$dest" | awk '{print $1}'))"
            if [ "$is_dual" -eq 1 ]; then
                mkdir -p "$(dirname "$dual_dest")"
                cp -f "$dual_staged" "$dual_dest.tmp" && mv -f "$dual_dest.tmp" "$dual_dest"
                echo "  [PASS] Wrote $dual_dest ($dual_sz bytes, SHA-256: $(sha256sum "$dual_dest" | awk '{print $1}'))"
            fi
            ;;
        check-fresh)
            if [ ! -f "$dest" ]; then
                echo "ERROR: Committed .sld missing for freshness check: $dest" >&2
                return 1
            fi
            local dh sh
            dh="$(sha256sum "$dest" | awk '{print $1}')"
            sh="$(sha256sum "$staged" | awk '{print $1}')"
            if [ "$dh" != "$sh" ]; then
                echo "ERROR: Drift detected for $id! committed=$dh regenerated=$sh" >&2
                return 1
            fi
            echo "  [PASS] Freshness verified for $id ($dest == regenerated, SHA-256: ${sh:0:16}...)"
            if [ "$is_dual" -eq 1 ]; then
                if [ ! -f "$dual_dest" ]; then
                    echo "ERROR: Committed Dual-Mode facade missing for freshness check: $dual_dest" >&2
                    return 1
                fi
                local ddh dsh
                ddh="$(sha256sum "$dual_dest" | awk '{print $1}')"
                dsh="$(sha256sum "$dual_staged" | awk '{print $1}')"
                if [ "$ddh" != "$dsh" ]; then
                    echo "ERROR: Drift detected for Dual-Mode facade $id! committed=$ddh regenerated=$dsh" >&2
                    return 1
                fi
                echo "  [PASS] Freshness verified for Dual-Mode facade $id ($dual_dest == regenerated, SHA-256: ${dsh:0:16}...)"
            fi
            ;;
    esac
    return 0
}

PROCESSED=0
while IFS= read -r line || [ -n "$line" ]; do
    # Skip blanks and comment lines
    case "$line" in
        ""|\#*) continue ;;
    esac
    # Enforce exact 14 tab-separated columns (zero eval)
    col_cnt="$(printf '%s' "$line" | awk -F'\t' '{print NF}')"
    if [ "$col_cnt" != "14" ]; then
        echo "ERROR: Manifest line must have exactly 14 tab-separated columns (got $col_cnt): $line" >&2
        exit 1
    fi
    IFS=$'\t' read -r c_id c_ver c_kind c_ref c_sha c_spdx c_lib c_pfx c_mem c_exp c_cflags c_tv c_tvsha c_out <<< "$line"
    if [ -n "$ONLY_LIB" ] && [ "$c_id" != "$ONLY_LIB" ]; then
        continue
    fi
    process_entry "$c_id" "$c_ver" "$c_kind" "$c_ref" "$c_sha" "$c_spdx" \
        "$c_lib" "$c_pfx" "$c_mem" "$c_exp" "$c_cflags" "$c_tv" "$c_tvsha" "$c_out"
    PROCESSED=$((PROCESSED + 1))
done < "$MANIFEST"

if [ "$PROCESSED" -eq 0 ]; then
    echo "ERROR: No matching manifest entries processed (lib='$ONLY_LIB')" >&2
    exit 1
fi
if [ "$MODE" != "list" ]; then
    echo "[PASS] gen_c_derived_sld.sh ($MODE): $PROCESSED library(ies) succeeded."
fi
