#!/usr/bin/env bash
# ==============================================================================
# Shared Third-Party Tarball Cache & Integrity Verifier (Issue #1283)
# Lookup order:
#   1. Caller-provided *_SRC_DIR (handled by caller)
#   2. $PROTEUS_THIRD_PARTY_DIR/<name>  (default: <repo>/build/third_party)
#   3. $PROTEUS_CACHE_DIR/<name>        (default: $HOME/.cache/proteus/third_party)
#   4. Online download (only when PROTEUS_OFFLINE != 1)
# Security:
#   - Mandatory pinned SHA-256 verification on BOTH downloaded & cached archives (CWE-354/494)
#   - Mandatory tar path-traversal check before extraction (CWE-22)
# Exit code 2 from proteus_fetch_tarball means offline & missing cache.
# ==============================================================================

_TPC_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_TPC_PROTEUS_DIR="$(cd "$_TPC_SCRIPT_DIR/.." && pwd)"

PROTEUS_THIRD_PARTY_DIR="${PROTEUS_THIRD_PARTY_DIR:-$_TPC_PROTEUS_DIR/build/third_party}"
PROTEUS_CACHE_DIR="${PROTEUS_CACHE_DIR:-$HOME/.cache/proteus/third_party}"
PROTEUS_OFFLINE="${PROTEUS_OFFLINE:-0}"

MUSL_125_NAME="musl-1.2.5.tar.gz"
MUSL_125_URL="${MUSL_URL:-https://musl.libc.org/releases/${MUSL_125_NAME}}"
MUSL_125_SHA256="a9a118bbe84d8764da0ea0d28b3ab3fae8477fc7e4085d90102b8596fc7c75e4"

LUA_547_NAME="lua-5.4.7.tar.gz"
LUA_547_URL="${LUA_URL:-https://www.lua.org/ftp/${LUA_547_NAME}}"
LUA_547_SHA256="9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30"

LUA_547_TESTS_NAME="lua-5.4.7-tests.tar.gz"
LUA_547_TESTS_URL="${LUA_TESTS_URL:-https://www.lua.org/tests/${LUA_547_TESTS_NAME}}"
LUA_547_TESTS_SHA256="8a4898ffe4c7613c8009327a0722db7a41ef861d526c77c5b46114e59ebf811e"

proteus_tar_list() {
    local tarball="$1"
    case "$tarball" in
        *.tar.xz|*.txz) tar -tJf "$tarball" ;;
        *.tar.gz|*.tgz) tar -tzf "$tarball" ;;
        *) tar -tf "$tarball" ;;
    esac
}

proteus_verify_tarball() {
    local tarball="$1"
    local expected_sha="$2"
    local label="${3:-$(basename "$tarball")}"

    if [ ! -f "$tarball" ]; then
        echo "ERROR: Tarball not found: $tarball" >&2
        return 1
    fi

    local actual_sha
    actual_sha="$(sha256sum "$tarball" | awk '{print $1}')"
    if [ "$actual_sha" != "$expected_sha" ]; then
        echo "ERROR: SHA-256 mismatch for $tarball!" >&2
        echo "       Expected: $expected_sha" >&2
        echo "       Actual:   $actual_sha" >&2
        rm -f "$tarball"
        return 1
    fi
    echo "  [PASS] Verified SHA-256 digest of $label"

    if proteus_tar_list "$tarball" | grep -q -E '(^/|^\.\./|/\.\./|/\.\.$)'; then
        echo "ERROR: Unsafe path entry (CWE-22) detected in $tarball!" >&2
        return 1
    fi
    echo "  [PASS] Archive path traversal check (CWE-22) passed"
    return 0
}

proteus_has_tarball_or_extracted() {
    local marker_file="$1"
    local name="$2"
    local third_party_dir="${3:-$PROTEUS_THIRD_PARTY_DIR}"
    if [ -f "$marker_file" ] || [ -f "$third_party_dir/$name" ] || [ -f "$PROTEUS_CACHE_DIR/$name" ]; then
        return 0
    fi
    return 1
}

proteus_fetch_tarball() {
    local name="$1"
    local url="$2"
    local expected_sha="$3"
    local dest_tarball="$4"
    local dest_dir
    dest_dir="$(dirname "$dest_tarball")"
    mkdir -p "$dest_dir"

    # 1. Local build/third_party cache
    if [ -f "$dest_tarball" ]; then
        proteus_verify_tarball "$dest_tarball" "$expected_sha" "$name"
        return $?
    fi

    # 2. Shared PROTEUS_CACHE_DIR
    local shared_path="$PROTEUS_CACHE_DIR/$name"
    if [ -f "$shared_path" ]; then
        echo "  [INFO] Using cached archive from PROTEUS_CACHE_DIR: $shared_path"
        if ! proteus_verify_tarball "$shared_path" "$expected_sha" "$name (cache)"; then
            return 1
        fi
        cp -f "$shared_path" "$dest_tarball"
        return 0
    fi

    # 3. Offline guard
    if [ "$PROTEUS_OFFLINE" = "1" ]; then
        echo "ERROR: Offline mode (PROTEUS_OFFLINE=1) and archive '$name' is not cached." >&2
        echo "       Expected SHA-256: $expected_sha" >&2
        echo "       Provide at:       $dest_tarball" >&2
        echo "       Or cache at:      $shared_path" >&2
        echo "       Or run online:    make prefetch_third_party" >&2
        return 2
    fi

    # 4. Online fetch
    echo "  [INFO] Downloading $name from $url ..."
    if command -v curl >/dev/null 2>&1; then
        if ! curl --fail --location --retry 3 --connect-timeout 15 -o "$dest_tarball.tmp" "$url"; then
            rm -f "$dest_tarball.tmp"
            echo "ERROR: Failed to download $url (offline?)." >&2
            echo "       Provide pre-fetched archive at $dest_tarball or $shared_path" >&2
            return 1
        fi
        mv -f "$dest_tarball.tmp" "$dest_tarball"
    elif command -v wget >/dev/null 2>&1; then
        if ! wget -q --tries=3 --timeout=15 -O "$dest_tarball.tmp" "$url"; then
            rm -f "$dest_tarball.tmp"
            echo "ERROR: Failed to download $url (offline?)." >&2
            echo "       Provide pre-fetched archive at $dest_tarball or $shared_path" >&2
            return 1
        fi
        mv -f "$dest_tarball.tmp" "$dest_tarball"
    else
        echo "ERROR: Neither curl nor wget available and $dest_tarball is missing." >&2
        return 1
    fi

    proteus_verify_tarball "$dest_tarball" "$expected_sha" "$name" || return 1

    # Best-effort mirror into shared cache so archives survive make clean
    if mkdir -p "$PROTEUS_CACHE_DIR" 2>/dev/null && [ -w "$PROTEUS_CACHE_DIR" ]; then
        cp -f "$dest_tarball" "$shared_path.tmp" && mv -f "$shared_path.tmp" "$shared_path"
    fi
    return 0
}

# ------------------------------------------------------------------------------
# Manifest Source Verification & Acquisition Helpers (Issue #1290)
# ------------------------------------------------------------------------------

proteus_verify_safe_relpath() {
    local rel="$1"
    if [ -z "$rel" ]; then
        echo "ERROR: Empty relative path rejected (CWE-22)" >&2
        return 1
    fi
    # Reject control characters, newlines, or backslashes
    if printf '%s' "$rel" | LC_ALL=C grep -q '[[:cntrl:]\\]'; then
        echo "ERROR: Unsafe character in relative path (CWE-22): $rel" >&2
        return 1
    fi
    # Reject absolute paths and any '..' path segment
    case "$rel" in
        /*|..|../*|*/..|*/../*)
            echo "ERROR: Path traversal detected in relative path (CWE-22): $rel" >&2
            return 1
            ;;
    esac
    return 0
}

proteus_verify_file_sha256() {
    local file="$1"
    local expected_sha="$2"
    local label="${3:-$(basename "$file")}"

    if ! [[ "$expected_sha" =~ ^[0-9a-f]{64}$ ]]; then
        echo "ERROR: Invalid pinned SHA-256 format for $label: $expected_sha" >&2
        return 1
    fi
    if [ ! -f "$file" ]; then
        echo "ERROR: File not found: $file" >&2
        return 1
    fi
    local actual_sha
    actual_sha="$(sha256sum "$file" | awk '{print $1}')"
    if [ "$actual_sha" != "$expected_sha" ]; then
        echo "ERROR: SHA-256 mismatch for $label!" >&2
        echo "       Expected: $expected_sha" >&2
        echo "       Actual:   $actual_sha" >&2
        return 1
    fi
    echo "  [PASS] Verified SHA-256 digest of $label"
    return 0
}

proteus_fetch_manifest_source() {
    local kind="$1"
    local ref="$2"
    local expected_sha="$3"
    local dest_dir="$4"
    local label="${5:-$ref}"

    if ! [[ "$expected_sha" =~ ^[0-9a-f]{64}$ ]]; then
        echo "ERROR: Invalid pinned SHA-256 format for $label: $expected_sha" >&2
        return 1
    fi
    mkdir -p "$dest_dir"

    case "$kind" in
        vendored)
            proteus_verify_safe_relpath "$ref" || return 1
            local src_path="$_TPC_PROTEUS_DIR/$ref"
            proteus_verify_file_sha256 "$src_path" "$expected_sha" "$label" || return 1
            cp -f "$src_path" "$dest_dir/$(basename "$ref")"
            return 0
            ;;
        tarball)
            local url="$ref"
            local name
            case "$url" in
                https://*|http://*)
                    name="$(basename "${url%%\?*}")"
                    ;;
                *)
                    proteus_verify_safe_relpath "$url" || return 1
                    name="$(basename "$url")"
                    ;;
            esac
            if [ -z "$name" ] || [ "$name" = "." ] || [ "$name" = ".." ]; then
                echo "ERROR: Invalid tarball archive name derived from '$ref' (CWE-22)" >&2
                return 1
            fi
            local dest_tarball="$PROTEUS_THIRD_PARTY_DIR/$name"
            proteus_fetch_tarball "$name" "$url" "$expected_sha" "$dest_tarball" || return $?
            case "$dest_tarball" in
                *.tar.xz|*.txz) tar -xJf "$dest_tarball" -C "$dest_dir" ;;
                *.tar.gz|*.tgz) tar -xzf "$dest_tarball" -C "$dest_dir" ;;
                *) tar -xf "$dest_tarball" -C "$dest_dir" ;;
            esac
            return 0
            ;;
        *)
            echo "ERROR: Unknown manifest source_kind '$kind' (expected vendored or tarball)" >&2
            return 1
            ;;
    esac
}

proteus_prefetch_all() {
    mkdir -p "$PROTEUS_THIRD_PARTY_DIR"
    echo "=== Prefetching pinned third-party archives into $PROTEUS_THIRD_PARTY_DIR (cache: $PROTEUS_CACHE_DIR) ==="
    proteus_fetch_tarball "$MUSL_125_NAME" "$MUSL_125_URL" "$MUSL_125_SHA256" "$PROTEUS_THIRD_PARTY_DIR/$MUSL_125_NAME"
    proteus_fetch_tarball "$LUA_547_NAME" "$LUA_547_URL" "$LUA_547_SHA256" "$PROTEUS_THIRD_PARTY_DIR/$LUA_547_NAME"
    proteus_fetch_tarball "$LUA_547_TESTS_NAME" "$LUA_547_TESTS_URL" "$LUA_547_TESTS_SHA256" "$PROTEUS_THIRD_PARTY_DIR/$LUA_547_TESTS_NAME"
    echo "[PASS] All pinned third-party archives verified and cached."
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    set -euo pipefail
    cmd="${1:-prefetch}"
    case "$cmd" in
        prefetch)
            proteus_prefetch_all
            ;;
        *)
            echo "Usage: third_party_cache.sh [prefetch]" >&2
            exit 1
            ;;
    esac
fi
