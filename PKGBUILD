# Maintainer: Ventura <ventura@owp.local>
pkgname=owp-shell
pkgver=1.2.0
pkgrel=1
pkgdesc="Open Windows Phone (OWP) Metro Shell for Linux"
arch=("x86_64" "aarch64")
url="https://github.com"
license=("MIT")
depends=("qt6-base" "qt6-declarative" "qt6-multimedia" "qt6-svg" "qt6-webengine")
makedepends=("cmake" "ninja" "gcc")
optdepends=(
    "cage: Wayland kiosk compositor for full-screen OWP session"
    "openbox: Lightweight X11 window manager for OWP X11 session"
    "waydroid: Android application compatibility layer"
)
source=()

build() {
    cmake -B build -S "${startdir}"         -DCMAKE_BUILD_TYPE=Release         -DCMAKE_INSTALL_PREFIX=/usr
    cmake --build build -j"$(nproc)"
}

package() {
    DESTDIR="${pkgdir}" cmake --install build
}
