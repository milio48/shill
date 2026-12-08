#!/bin/sh
# ==============================================================================
# Shill PM Installer: zapper
# Conceal process command-line arguments and environment variables from ps
# ==============================================================================

set -e

ZAPPER_VERSION="v1.1"   # pinned fallback

# Latest by default (skipped for 'remove'); explicit pin via SHILL_PKG_VERSION.
if [ -z "${SHILL_PKG_VERSION:-}" ] && [ "$1" != "remove" ] && [ "$1" != "uninstall" ]; then
    _latest=$(curl -fsSL "https://api.github.com/repos/hackerschoice/zapper/releases/latest" 2>/dev/null \
        | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
    [ -n "$_latest" ] && ZAPPER_VERSION="$_latest"
fi
[ -n "${SHILL_PKG_VERSION:-}" ] && ZAPPER_VERSION="$SHILL_PKG_VERSION"
case "$ZAPPER_VERSION" in
    v*) ;;
    *)  ZAPPER_VERSION="v$ZAPPER_VERSION" ;;
esac

_log()  { printf '[shill:zapper] %s\n' "$*"; }
_die()  { printf '[shill:zapper] ❌ %s\n' "$*" >&2; exit 1; }
_ok()   { printf '[shill:zapper] ✅ %s\n' "$*"; }

[ -z "$SHILL_CORE" ] && _die "SHILL_CORE is not set."

_install() {
    _os_raw=$(uname -s)
    [ "$_os_raw" != "Linux" ] && _die "zapper pre-compiled static binaries are only available for Linux."

    _arch_raw=$(uname -m)
    case "$_arch_raw" in
        x86_64|amd64)   _arch="x86_64" ;;
        aarch64|arm64)  _arch="aarch64" ;;
        *)              _die "Unsupported architecture: $_arch_raw (zapper releases are x86_64/aarch64 only)." ;;
    esac

    _target_bin="$SHILL_CORE/bin/zapper"
    _cache_dir="$SHILL_CORE/cache/zapper_dl"
    _filename="zapper-linux-${_arch}"
    _url="https://github.com/hackerschoice/zapper/releases/download/${ZAPPER_VERSION}/${_filename}"

    _log "Installing zapper ${ZAPPER_VERSION} (${_arch})..."

    mkdir -p "$_cache_dir"
    _cache_bin="$_cache_dir/$_filename"

    _log "Downloading zapper..."
    curl -fsSL "$_url" -o "$_cache_bin" || { rm -rf "$_cache_dir"; _die "Download failed. URL: $_url"; }

    [ -s "$_cache_bin" ] || { rm -rf "$_cache_dir"; _die "Downloaded file is empty."; }

    _log "Installing binary..."
    cp -f "$_cache_bin" "$_target_bin"
    chmod +x "$_target_bin"

    rm -rf "$_cache_dir"

    _ok "zapper installed successfully at $_target_bin"
}

_remove() {
    _log "Removing zapper..."
    rm -f "$SHILL_CORE/bin/zapper"
    _ok "zapper removed."
}

# --- Router ---
case "$1" in
    remove|uninstall) _remove ;;
    *) _install ;;
esac
