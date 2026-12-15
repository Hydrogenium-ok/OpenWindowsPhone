#!/usr/bin/env bash
# Build a Debian .deb package of OWP Metro Shell.
#
# Native (tablets: amd64 / Irbis TW31 etc.):
#   ./scripts/build-deb.sh
#     -> dist/owp-metro-shell_1.1.0_$(dpkg --print-architecture).deb
#
# ARM64 (Droidian / Halium phones) through an arm64 Debian container:
#   ./scripts/build-deb.sh --arm64
#     -> dist/owp-metro-shell_1.1.0_arm64.deb
#
# Optional environment variables:
#   OWP_JOBS=<n>   Build parallelism (default: nproc)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
PKG_NAME="owp-metro-shell"
VERSION="1.1.0"
PREFIX="/opt/owp"
JOBS="${OWP_JOBS:-$(nproc 2>/dev/null || echo 2)}"

log()  { printf '\033[1;34m[owp-deb]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[owp-deb]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[owp-deb]\033[0m %s\n' "$*" >&2; exit 1; }

ARM64=0
for arg in "$@"; do
    case "$arg" in
        --arm64) ARM64=1 ;;
        -h|--help)
            sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *) die "Unknown argument: $arg" ;;
    esac
done

# ---------------------------------------------------------- arm64 via Docker
# On a non-ARM host we delegate the whole build to an emulated arm64 Debian
# rootfs, which is how Droidian / Halium phones get a working binary.
if [ "$ARM64" -eq 1 ] && [ "${OWP_DEB_IN_DOCKER:-0}" != "1" ]; then
    command -v docker >/dev/null 2>&1 \
        || die "Docker is required for --arm64. Install docker and retry."
    log "Building arm64 package inside arm64v8/debian:bookworm"
    docker run --rm \
        --platform linux/arm64 \
        -v "$ROOT":/work \
        -w /work \
        -e OWP_DEB_IN_DOCKER=1 \
        -e OWP_JOBS="$JOBS" \
        arm64v8/debian:bookworm \
        bash scripts/build-deb.sh --arm64
    log "arm64 package: $DIST/${PKG_NAME}_${VERSION}_arm64.deb"
    exit 0
fi

ARCH="$(dpkg --print-architecture)"
[ "$ARCH" = "amd64" ] || [ "$ARCH" = "arm64" ] \
    || warn "Packaging for architecture '$ARCH' (untested)."

BUILD="$ROOT/build/deb-$ARCH"

build_deps_missing() {
    command -v cmake >/dev/null 2>&1 || return 0
    dpkg-query -W -f='${Status}' qt6-base-dev 2>/dev/null \
        | grep -q 'install ok installed' || return 0
    return 1
}

if command -v apt-get >/dev/null 2>&1; then
    if build_deps_missing; then
        if [ "$(id -u)" -eq 0 ]; then
            SUDO=()
        else
            command -v sudo >/dev/null 2>&1 || die "Need root or sudo to install build dependencies."
            SUDO=(sudo)
        fi
        log "Installing Qt 6 build dependencies"
        "${SUDO[@]}" apt-get update
        "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
            build-essential cmake pkg-config \
            qt6-base-dev qt6-declarative-dev qt6-multimedia-dev qt6-webengine-dev \
            libqt6svg6 qt6-svg-dev qt6-wayland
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
    fi
else
    log "Non-Debian host detected: assuming Qt 6 build dependencies are installed"
fi

[ -f "$ROOT/CMakeLists.txt" ] || die "CMakeLists.txt not found in $ROOT"
[ -d "$ROOT/qml" ] || die "qml/ directory not found in $ROOT"
[ -d "$ROOT/assets" ] || die "assets/ directory not found in $ROOT"

log "Configuring release build (runtime data dir: $PREFIX)"
cmake -S "$ROOT" -B "$BUILD" \
    -DCMAKE_BUILD_TYPE=Release \
    -DOWP_SOURCE_DIR="$PREFIX"

log "Building owp-shell"
cmake --build "$BUILD" --parallel "$JOBS"
[ -x "$BUILD/owp-shell" ] || die "owp-shell was not produced in $BUILD"
[ -x "$BUILD/owpfetch" ] || die "owpfetch was not produced in $BUILD"

# ------------------------------------------------------------- package tree
STAGE="$(mktemp -d "$ROOT/build/deb-stage-$ARCH.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

log "Staging package tree in $STAGE"
install -d \
    "$STAGE/DEBIAN" \
    "$STAGE$PREFIX" \
    "$STAGE/usr/local/bin" \
    "$STAGE/usr/share/wayland-sessions"

install -m755 "$BUILD/owp-shell" "$STAGE$PREFIX/owp-shell"
install -m755 "$BUILD/owpfetch" "$STAGE$PREFIX/owpfetch"
cp -a "$ROOT/qml" "$STAGE$PREFIX/qml"
cp -a "$ROOT/assets" "$STAGE$PREFIX/assets"
chmod -R a+rX "$STAGE$PREFIX"

# Ship the real binary in both locations: /opt/owp is what the shell puts on
# PATH inside its PTY, /usr/local/bin makes `owpfetch` work in any login shell.
install -m755 "$BUILD/owpfetch" "$STAGE/usr/local/bin/owpfetch"

cat > "$STAGE/usr/local/bin/owp-session" <<EOF
#!/bin/sh
export XDG_SESSION_TYPE=wayland
export XDG_CURRENT_DESKTOP=OWP
export QT_QPA_PLATFORM=wayland
export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
export OWP_SYSTEM_MODE=1
export LIBSEAT_BACKEND="\${LIBSEAT_BACKEND:-logind}"
exec cage -s -- $PREFIX/owp-shell
EOF
chmod 0755 "$STAGE/usr/local/bin/owp-session"

cat > "$STAGE/usr/share/wayland-sessions/owp-metro.desktop" <<'EOF'
[Desktop Entry]
Name=OWP Metro Shell
Comment=Touch-first Metro / Modern UI shell
Exec=/usr/local/bin/owp-session
Type=Application
DesktopNames=OWP
EOF
chmod 0644 "$STAGE/usr/share/wayland-sessions/owp-metro.desktop"

INSTALLED_SIZE="$(du -sk --apparent-size "$STAGE" | cut -f1)"

cat > "$STAGE/DEBIAN/control" <<EOF
Package: $PKG_NAME
Version: $VERSION
Section: x11
Priority: optional
Architecture: $ARCH
Installed-Size: $INSTALLED_SIZE
Maintainer: OWP Project <owp@example.org>
Depends: libqt6core6, libqt6gui6, libqt6qml6, libqt6quick6, libqt6network6, libqt6multimedia6, libqt6dbus6, libqt6svg6
Recommends: cage, qml6-module-qtquick, qml6-module-qtquick-controls, qml6-module-qtquick-templates, qml6-module-qtquick-window, qml6-module-qtquick-layouts, qml6-module-qtquick-shapes, qml6-module-qtqml, qml6-module-qtqml-workerscript, qml6-module-qtmultimedia, qml6-module-qtwebengine, qml6-module-qtwebchannel, fonts-noto-core, fonts-noto-cjk
Suggests: geoclue-2.0, iio-sensor-proxy, network-manager, waydroid
Description: OWP Metro Shell
 A touch-first Metro / Modern UI shell for Linux built natively with Qt 6.
 It runs on top of a Wayland kiosk session (cage) and ships a C11/C++17
 backend with a Qt 6/QML frontend, an app store for Waydroid and a built-in
 browser. Optimised for tablets, convertibles and touch screens, including
 Debian/Ubuntu tablets and Droidian / Halium phones.
EOF

# Deterministic ownership inside the archive.
chmod 0755 "$STAGE/DEBIAN"

mkdir -p "$DIST"
DEB="$DIST/${PKG_NAME}_${VERSION}_${ARCH}.deb"
log "Building $DEB"
dpkg-deb --build --root-owner-group "$STAGE" "$DEB" >/dev/null
log "Package ready: $DEB"
dpkg-deb --info "$DEB" | sed -n '1,12p'
