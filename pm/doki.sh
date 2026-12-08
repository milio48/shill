#!/bin/sh
# ==============================================================================
# Shill PM Installer: doki
# Rootless Docker & Podman compatible container engine (OpceanAI/Doki)
# Installs: doki, dokid, doki-compose (optional: DOKI_WITH_KUBE=1 for kube/kubectl)
# ==============================================================================

set -e

DOKI_VERSION="v0.12.0"   # pinned fallback

# Latest by default (skipped for 'remove'); explicit pin via SHILL_PKG_VERSION.
if [ -z "${SHILL_PKG_VERSION:-}" ] && [ "$1" != "remove" ] && [ "$1" != "uninstall" ]; then
    _latest=$(curl -fsSL "https://api.github.com/repos/OpceanAI/Doki/releases/latest" 2>/dev/null \
        | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
    [ -n "$_latest" ] && DOKI_VERSION="$_latest"
fi
[ -n "${SHILL_PKG_VERSION:-}" ] && DOKI_VERSION="$SHILL_PKG_VERSION"
case "$DOKI_VERSION" in
    v*) ;;
    *)  DOKI_VERSION="v$DOKI_VERSION" ;;
esac

_log()  { printf '[shill:doki] %s\n' "$*"; }
_die()  { printf '[shill:doki] ❌ %s\n' "$*" >&2; exit 1; }
_ok()   { printf '[shill:doki] ✅ %s\n' "$*"; }

[ -z "$SHILL_CORE" ] && _die "SHILL_CORE is not set."

_append_env() {
    _env_file="$SHILL_CORE/etc/env.sh"
    mkdir -p "$SHILL_CORE/etc"
    [ -f "$_env_file" ] || printf '# Shill environment contract (managed automatically by pm/*.sh)\n' > "$_env_file"
    grep -q '>>> shill:doki >>>' "$_env_file" && return 0
    cat <<EOF >> "$_env_file"

# >>> shill:doki >>>
# Keep Doki daemon socket and image/container data inside the Shill core.
export DOKI_DATA_DIR="$SHILL_CORE/lib/doki/data"
export DOKI_HOST="unix://$SHILL_CORE/lib/doki/doki.sock"
# <<< shill:doki <<<
EOF
}

_verify_sha256() {
    _file="$1"
    _want="$2"
    if command -v sha256sum >/dev/null 2>&1; then
        _got=$(sha256sum "$_file" | awk '{print $1}')
    elif command -v shasum >/dev/null 2>&1; then
        _got=$(shasum -a 256 "$_file" | awk '{print $1}')
    else
        _log "⚠️  No sha256 tool available; skipping integrity check."
        return 0
    fi
    if [ "$_got" != "$_want" ]; then
        rm -f "$_file"
        _die "Checksum mismatch for $(basename "$_file") (expected $_want, got $_got)."
    fi
}

_fetch_bin() {
    _name="$1"
    _asset="${_name}-linux-${_arch}"
    _url="${_base_url}/${_asset}"
    _tmp="$_cache_dir/$_asset"

    _log "Downloading ${_asset}..."
    curl -fsSL "$_url" -o "$_tmp" || { rm -rf "$_cache_dir"; _die "Download failed. URL: $_url"; }
    [ -s "$_tmp" ] || { rm -rf "$_cache_dir"; _die "Downloaded file is empty: $_asset"; }

    _want=$(curl -fsSL "${_url}.sha256" 2>/dev/null | awk '{print $1}' | head -n 1 || true)
    if [ -n "$_want" ]; then
        _verify_sha256 "$_tmp" "$_want"
    else
        _log "⚠️  No checksum published for ${_asset}; skipping verification."
    fi

    cp -f "$_tmp" "$SHILL_CORE/bin/$_name"
    chmod +x "$SHILL_CORE/bin/$_name"
}

_install() {
    _os_raw=$(uname -s)
    [ "$_os_raw" != "Linux" ] && _die "doki daemon & compose binaries are only supported on Linux."

    _arch_raw=$(uname -m)
    case "$_arch_raw" in
        x86_64|amd64)   _arch="amd64" ;;
        aarch64|arm64)  _arch="arm64" ;;
        armv7l|armv7)   _arch="armv7" ;;
        *)              _die "Unsupported architecture: $_arch_raw (doki releases support amd64, arm64, armv7)." ;;
    esac

    _base_url="https://github.com/OpceanAI/Doki/releases/download/${DOKI_VERSION}"
    _cache_dir="$SHILL_CORE/cache/doki_dl"
    mkdir -p "$_cache_dir" "$SHILL_CORE/lib/doki/data"

    _log "Installing doki ${DOKI_VERSION} (linux-${_arch})..."

    _bins="doki dokid doki-compose"
    if [ "${DOKI_WITH_KUBE:-0}" = "1" ]; then
        _bins="$_bins doki-kube doki-kubectl"
    fi

    for _bin in $_bins; do
        _fetch_bin "$_bin"
    done

    rm -rf "$_cache_dir"
    _append_env

    _ok "doki ${DOKI_VERSION} installed at $SHILL_CORE/bin/doki"
    _log "Start daemon: dokid &"
    if ! command -v proot >/dev/null 2>&1; then
        _log "Tip: if user namespaces are restricted on this host, install 'proot-alpine' so proot fallback is available."
    fi
}

_remove() {
    _log "Removing doki..."
    rm -f "$SHILL_CORE/bin/doki" \
          "$SHILL_CORE/bin/dokid" \
          "$SHILL_CORE/bin/doki-compose" \
          "$SHILL_CORE/bin/doki-init" \
          "$SHILL_CORE/bin/doki-kube" \
          "$SHILL_CORE/bin/doki-kubectl"
    rm -rf "$SHILL_CORE/lib/doki"
    if [ -f "$SHILL_CORE/etc/env.sh" ]; then
        sed -i '/# >>> shill:doki >>>/,/# <<< shill:doki <<</d' "$SHILL_CORE/etc/env.sh" 2>/dev/null || true
    fi
    _ok "doki removed."
}

# --- Router ---
case "$1" in
    remove|uninstall) _remove ;;
    *) _install ;;
esac
