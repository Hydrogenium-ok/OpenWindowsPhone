#!/usr/bin/env bash
# Install OWP Metro Shell natively on Debian / Ubuntu tablets (amd64)
# and on Droidian / Halium phones (arm64).
#
# Installs the Qt 6 build dependencies from apt, compiles owp-shell and the
# owpfetch helper, installs them under /opt/owp together with qml/ and assets/,
# and registers a Wayland login session.
#
# Usage:
#   sudo ./scripts/install-debian.sh
#
# Optional environment variables:
#   OWP_PREFIX=/opt/owp      Runtime installation prefix (default: /opt/owp)
#   OWP_JOBS=<n>             Build parallelism (default: nproc)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREFIX="${OWP_PREFIX:-/opt/owp}"
BUILD="$ROOT/build/debian"
JOBS="${OWP_JOBS:-$(nproc 2>/dev/null || echo 2)}"

log()  { printf '\033[1;34m[owp-deb]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[owp-deb]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[owp-deb]\033[0m %s\n' "$*" >&2; exit 1; }

if [ "$(id -u)" -eq 0 ]; then
    SUDO=()
else
    command -v sudo >/dev/null 2>&1 || die "Run as root or install sudo."
    SUDO=(sudo)
fi

command -v apt-get >/dev/null 2>&1 \
    || die "apt-get not found: this installer targets Debian / Ubuntu / Droidian."

log "Installing Qt 6 build and runtime dependencies"
"${SUDO[@]}" apt-get update
"${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    build-essential cmake pkg-config \
    qt6-base-dev qt6-declarative-dev qt6-multimedia-dev qt6-webengine-dev \
    libqt6svg6 qt6-svg-dev qt6-wayland \
    cage fonts-noto-core fonts-noto-cjk

# QML modules vary between Debian releases and Droidian images, so a missing
# optional module must not abort the whole installation.
for module in \
    qml6-module-qtquick qml6-module-qtquick-controls \
    qml6-module-qtquick-templates qml6-module-qtquick-window \
    qml6-module-qtquick-layouts qml6-module-qtquick-shapes \
    qml6-module-qtquick-dialogs qml6-module-qtqml \
    qml6-module-qtqml-workerscript qml6-module-qtmultimedia \
    qml6-module-qtwebengine qml6-module-qtwebchannel
do
    "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        "$module" || warn "Optional QML module '$module' is unavailable."
done

log "Configuring release build (runtime data dir: $PREFIX)"
cmake -S "$ROOT" -B "$BUILD" \
    -DCMAKE_BUILD_TYPE=Release \
    -DOWP_SOURCE_DIR="$PREFIX"

log "Building owp-shell"
cmake --build "$BUILD" --parallel "$JOBS"
[ -x "$BUILD/owpfetch" ] || die "owpfetch was not produced in $BUILD"

log "Installing into $PREFIX"
"${SUDO[@]}" install -Dm755 "$BUILD/owp-shell" "$PREFIX/owp-shell"
"${SUDO[@]}" install -Dm755 "$BUILD/owpfetch" "$PREFIX/owpfetch"
"${SUDO[@]}" rm -rf "$PREFIX/qml" "$PREFIX/assets"
"${SUDO[@]}" cp -a "$ROOT/qml" "$PREFIX/qml"
"${SUDO[@]}" cp -a "$ROOT/assets" "$PREFIX/assets"
"${SUDO[@]}" chmod -R a+rX "$PREFIX"

write_root_file() {
    # usage: some_command | write_root_file <mode> <destination>
    local mode="$1" dest="$2" tmp
    tmp="$(mktemp)"
    cat > "$tmp"
    "${SUDO[@]}" install -Dm"$mode" "$tmp" "$dest"
    rm -f "$tmp"
}

log "Installing /usr/local/bin/owpfetch"
"${SUDO[@]}" install -Dm755 "$BUILD/owpfetch" /usr/local/bin/owpfetch

log "Creating kiosk session launcher and Wayland session entry"
write_root_file 755 /usr/local/bin/owp-session <<EOF
#!/bin/sh
export XDG_SESSION_TYPE=wayland
export XDG_CURRENT_DESKTOP=OWP
export QT_QPA_PLATFORM=wayland
export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
export OWP_SYSTEM_MODE=1
export LIBSEAT_BACKEND="\${LIBSEAT_BACKEND:-logind}"
exec cage -s -- $PREFIX/owp-shell
EOF

write_root_file 644 /usr/share/wayland-sessions/owp-metro.desktop <<'EOF'
[Desktop Entry]
Name=OWP Metro Shell
Comment=Touch-first Metro / Modern UI shell
Exec=/usr/local/bin/owp-session
Type=Application
DesktopNames=OWP
EOF

log "Done. Log out and pick 'OWP Metro Shell' in your display manager,"
log "or start it from a TTY with: owp-session"
