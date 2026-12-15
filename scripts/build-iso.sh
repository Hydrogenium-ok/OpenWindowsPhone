#!/usr/bin/env bash
# Build a standalone, bootable OWP Metro Shell ISO on CachyOS / Arch Linux.
#
# The image embeds the release build of owp-shell, its QML/asset tree and,
# when available on the host, the Waydroid system/vendor images.  On first
# boot a systemd unit initialises the Waydroid container offline.
#
# Usage:
#   ./scripts/build-iso.sh
#
# Optional environment variables:
#   OWP_WAYDROID_DOWNLOAD=1          Download Waydroid images into the build cache
#   OWP_WAYDROID_SYSTEM_URL=<url>    system.img archive/URL (used with the above)
#   OWP_WAYDROID_VENDOR_URL=<url>    vendor.img archive/URL (used with the above)
#   ARCHISO_RELENG=<dir>             Override /usr/share/archiso/configs/releng
#   OWP_JOBS=<n>                     CMake build parallelism
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
DIST="$ROOT/dist"
PROFILE_NAME="owp-metro-shell"
PROFILE="$BUILD/iso-profile"
AIROOTFS="$PROFILE/airootfs"
WORK="$BUILD/archiso-work"
OUT="$BUILD/archiso-out"
RELEASE_BUILD="$BUILD/release"
ISO_VERSION="1.1"
ISO_NAME="${PROFILE_NAME}-${ISO_VERSION}-x86_64.iso"
ARCHISO_RELENG="${ARCHISO_RELENG:-/usr/share/archiso/configs/releng}"
JOBS="${OWP_JOBS:-$(nproc 2>/dev/null || echo 2)}"

log()  { printf '\033[1;34m[owp-iso]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[owp-iso]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[owp-iso]\033[0m %s\n' "$*" >&2; exit 1; }

if [ "$(id -u)" -eq 0 ]; then
    SUDO=()
else
    command -v sudo >/dev/null 2>&1 || die "sudo is required to run mkarchiso as root."
    SUDO=(sudo)
fi

need_cmd() {
    command -v "$1" >/dev/null 2>&1 || die "Missing '$1'. Install it first: sudo pacman -S $2"
}

log "Checking build prerequisites"
need_cmd cmake cmake
need_cmd mkarchiso archiso
[ -d "$ARCHISO_RELENG" ] || die "archiso releng profile not found at $ARCHISO_RELENG (install the 'archiso' package)."
[ -f "$ROOT/CMakeLists.txt" ] || die "CMakeLists.txt not found in $ROOT"
[ -d "$ROOT/qml" ] || die "qml/ directory not found in $ROOT"
[ -d "$ROOT/assets" ] || die "assets/ directory not found in $ROOT"

# --------------------------------------------------------------- build shell
log "Configuring release build (runtime data dir: /opt/owp)"
cmake -S "$ROOT" -B "$RELEASE_BUILD" \
    -DCMAKE_BUILD_TYPE=Release \
    -DOWP_SOURCE_DIR=/opt/owp

log "Building owp-shell"
cmake --build "$RELEASE_BUILD" --parallel "$JOBS"
[ -x "$RELEASE_BUILD/owpfetch" ] || die "owpfetch was not produced in $RELEASE_BUILD"

install -Dm755 "$RELEASE_BUILD/owp-shell" "$BUILD/owp-shell"
log "Release binary: $BUILD/owp-shell"

# ------------------------------------------------------------ archiso profile
log "Preparing archiso profile in $PROFILE"
rm -rf "$PROFILE"
mkdir -p "$PROFILE"
cp -a "$ARCHISO_RELENG/." "$PROFILE/"

# Overlay our own profile definition.
cat > "$PROFILE/profiledef.sh" <<'EOF'
#!/usr/bin/env bash
# shellcheck disable=SC2034
iso_name="owp-metro-shell"
iso_label="OWP_METRO_1_1"
iso_publisher="OWP Project"
iso_application="OWP Metro Shell"
iso_version="1.1"
install_dir="arch"
buildmodes=('iso')
bootmodes=('bios.syslinux' 'uefi.systemd-boot')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86' '-b' '1M' '-Xdict-size' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/opt/owp/owp-shell"]="0:0:755"
  ["/opt/owp/owpfetch"]="0:0:755"
  ["/usr/local/bin/owpfetch"]="0:0:755"
  ["/usr/local/bin/owp-session"]="0:0:755"
  ["/usr/local/bin/owp-waydroid-init"]="0:0:755"
)
EOF

# Packages required by the shell, Waydroid and the kiosk session.  A handful of
# runtime extras (syslinux for BIOS boot, qt6-wayland/qt6-svg for a Wayland Qt
# session, seatd as a libseat fallback) are appended below the requested set.
cat > "$PROFILE/packages.x86_64" <<'EOF'
base
linux
mkinitcpio-archiso
linux-firmware
systemd
mesa
vulkan-virtio
xf86-video-vesa
cage
xorg-xwayland
qt6-base
qt6-declarative
qt6-multimedia
qt6-webengine
waydroid
networkmanager
wpa_supplicant
iw
modemmanager
bluez
bluez-utils
pipewire
pipewire-pulse
wireplumber
ttf-dejavu
noto-fonts
noto-fonts-cjk
qt6-imageformats
# --- runtime extras ---
sudo
syslinux
efibootmgr
seatd
polkit
qt6-wayland
qt6-svg
EOF

mkdir -p \
    "$AIROOTFS/opt/owp" \
    "$AIROOTFS/etc/profile.d" \
    "$AIROOTFS/etc/polkit-1/rules.d" \
    "$AIROOTFS/etc/systemd/system/getty@tty1.service.d" \
    "$AIROOTFS/etc/systemd/system/multi-user.target.wants" \
    "$AIROOTFS/etc/systemd/system/getty.target.wants" \
    "$AIROOTFS/usr/local/bin" \
    "$AIROOTFS/home/owp" \
    "$AIROOTFS/root" \
    "$AIROOTFS/var/lib/waydroid/images"

# Marker that enables real hardware control (power, radios) in SystemLauncher.
touch "$AIROOTFS/etc/owp-live-iso"

# Let the unprivileged 'wheel' kiosk user power off, reboot and control
# NetworkManager/BlueZ through polkit without a password prompt.
cat > "$AIROOTFS/etc/polkit-1/rules.d/50-owp.rules" <<'EOF'
// OWP Live ISO: allow the wheel kiosk user to manage power and radios.
polkit.addRule(function(action, subject) {
    if (!subject.isInGroup("wheel"))
        return polkit.Result.NOT_HANDLED;
    var allowed = [
        "org.freedesktop.login1.power-off",
        "org.freedesktop.login1.power-off-multiple-sessions",
        "org.freedesktop.login1.reboot",
        "org.freedesktop.login1.reboot-multiple-sessions",
        "org.freedesktop.login1.suspend",
        "org.freedesktop.login1.suspend-multiple-sessions"
    ];
    if (allowed.indexOf(action.id) >= 0)
        return polkit.Result.YES;
    if (action.id.indexOf("org.freedesktop.NetworkManager.") === 0)
        return polkit.Result.YES;
    if (action.id.indexOf("org.bluez.") === 0)
        return polkit.Result.YES;
    return polkit.Result.NOT_HANDLED;
});
EOF
chmod 0644 "$AIROOTFS/etc/polkit-1/rules.d/50-owp.rules"

log "Installing owp-shell, owpfetch, qml/ and assets/ into the image"
install -Dm755 "$BUILD/owp-shell" "$AIROOTFS/opt/owp/owp-shell"
chmod 755 "$AIROOTFS/opt/owp/owp-shell"
install -Dm755 "$RELEASE_BUILD/owpfetch" "$AIROOTFS/opt/owp/owpfetch"
install -Dm755 "$RELEASE_BUILD/owpfetch" "$AIROOTFS/usr/local/bin/owpfetch"
rm -rf "$AIROOTFS/opt/owp/qml" "$AIROOTFS/opt/owp/assets"
cp -a "$ROOT/qml" "$AIROOTFS/opt/owp/qml"
cp -a "$ROOT/assets" "$AIROOTFS/opt/owp/assets"
# The unprivileged 'owp' user must be able to read the QML/asset tree and
# traverse its directories; otherwise the shell dies with "Permission denied".
chmod -R a+rX "$AIROOTFS/opt/owp"

# ------------------------------------------------------------- Waydroid images
WD_HOST_IMAGES="/var/lib/waydroid/images"
# The cachyos/waydroid-image package installs prebuilt images here.
WD_EXTRA_IMAGES="/usr/share/waydroid-extra/images"
WD_IMAGE_DIRS=("$WD_HOST_IMAGES" "$WD_EXTRA_IMAGES")
WD_CACHE="$BUILD/waydroid-cache"
WD_DEST="$AIROOTFS/var/lib/waydroid/images"
mkdir -p "$WD_CACHE" "$WD_DEST"

fetch_waydroid_cache() {
    [ "${OWP_WAYDROID_DOWNLOAD:-0}" = "1" ] || return 1
    [ -n "${OWP_WAYDROID_SYSTEM_URL:-}" ] && [ -n "${OWP_WAYDROID_VENDOR_URL:-}" ] || {
        warn "OWP_WAYDROID_DOWNLOAD=1 requires OWP_WAYDROID_SYSTEM_URL and OWP_WAYDROID_VENDOR_URL."
        return 1
    }
    command -v curl >/dev/null 2>&1 || { warn "curl is required to download Waydroid images."; return 1; }
    log "Downloading Waydroid images into $WD_CACHE"
    curl -fL --retry 3 -o "$WD_CACHE/system.img" "$OWP_WAYDROID_SYSTEM_URL"
    curl -fL --retry 3 -o "$WD_CACHE/vendor.img" "$OWP_WAYDROID_VENDOR_URL"
    return 0
}

copy_waydroid_images() {
    local src="$1"
    install -Dm644 "$src/system.img" "$WD_DEST/system.img"
    install -Dm644 "$src/vendor.img" "$WD_DEST/vendor.img"
    log "Embedded Waydroid images from $src"
}

WAYDROID_EMBEDDED=0
for src in "${WD_IMAGE_DIRS[@]}"; do
    [ -f "$src/system.img" ] && [ -f "$src/vendor.img" ] || continue
    if [ -r "$src/system.img" ] && [ -r "$src/vendor.img" ]; then
        copy_waydroid_images "$src"
    else
        "${SUDO[@]}" install -Dm644 "$src/system.img" "$WD_DEST/system.img"
        "${SUDO[@]}" install -Dm644 "$src/vendor.img" "$WD_DEST/vendor.img"
        log "Embedded Waydroid images from $src"
    fi
    WAYDROID_EMBEDDED=1
    break
done

if [ "$WAYDROID_EMBEDDED" -eq 0 ] \
    && [ -f "$WD_CACHE/system.img" ] && [ -f "$WD_CACHE/vendor.img" ]; then
    copy_waydroid_images "$WD_CACHE"
    WAYDROID_EMBEDDED=1
fi

if [ "$WAYDROID_EMBEDDED" -eq 0 ] && fetch_waydroid_cache; then
    copy_waydroid_images "$WD_CACHE"
    WAYDROID_EMBEDDED=1
fi

if [ "$WAYDROID_EMBEDDED" -eq 0 ]; then
    warn "Waydroid images were not found on this host."
    warn "The ISO will still boot, but Waydroid will not be pre-initialised."
    cat >&2 <<'INSTRUCTION'
  To embed Waydroid offline, do one of the following and rerun this script:
    1) Install and initialise Waydroid once on the host:
         sudo pacman -S waydroid
         sudo waydroid init -f
       (this creates /var/lib/waydroid/images/{system,vendor}.img)
       Or install cachyos/waydroid-image, which ships the images in
       /usr/share/waydroid-extra/images/.
    2) Download images into the build cache:
         OWP_WAYDROID_DOWNLOAD=1 \
         OWP_WAYDROID_SYSTEM_URL=<system.img url> \
         OWP_WAYDROID_VENDOR_URL=<vendor.img url> \
         ./scripts/build-iso.sh
INSTRUCTION
fi

# ------------------------------------------------ pre-initialised Waydroid config
# Bake a ready-to-use Waydroid configuration into the image so first boot does
# not have to run `waydroid init`, which would require network access before the
# graphical session is available.
log "Writing pre-initialised Waydroid configuration"
mkdir -p "$AIROOTFS/var/lib/waydroid"
cat > "$AIROOTFS/var/lib/waydroid/waydroid.cfg" <<'EOF'
[waydroid]
arch = x86_64
images_path = /var/lib/waydroid/images
vendor_type = MAINLINE
EOF
cat > "$AIROOTFS/var/lib/waydroid/waydroid_base.prop" <<'EOF'
persist.waydroid.multi_windows=true
EOF

# ------------------------------------------------ first-boot Waydroid setup
cat > "$AIROOTFS/usr/local/bin/owp-waydroid-init" <<'EOF'
#!/usr/bin/env bash
# First boot: start the Waydroid container without blocking the graphical
# session. The configuration and images are already baked into the ISO, so
# `waydroid init` must never run here (it would try to reach the network).
set -u

mkdir -p /var/lib/waydroid

systemctl start --no-block waydroid-container.service || true
exit 0
EOF
chmod 0755 "$AIROOTFS/usr/local/bin/owp-waydroid-init"

cat > "$AIROOTFS/etc/systemd/system/owp-waydroid-init.service" <<'EOF'
[Unit]
Description=OWP Waydroid first-boot initialisation
After=local-fs.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/bin/owp-waydroid-init
TimeoutStartSec=10s
TimeoutStopSec=5s
IgnoreSIGPIPE=no
SuccessExitStatus=0 1

[Install]
WantedBy=multi-user.target
EOF

# ------------------------------------------------------- autologin / kiosk session
cat > "$AIROOTFS/usr/local/bin/owp-session" <<'EOF'
#!/usr/bin/env bash
# Launch the OWP Metro Shell in a cage Wayland kiosk session.
export XDG_SESSION_TYPE=wayland
export XDG_CURRENT_DESKTOP=OWP
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-wayland}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export LIBSEAT_BACKEND="${LIBSEAT_BACKEND:-logind}"
export WLR_RENDERER_ALLOW_SOFTWARE=1

# Qt 6 Quick + QtWebEngine rendering inside cage on kms_swrast (QEMU, no GPU).
export QT_QPA_PLATFORM=wayland
export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
export LIBGL_ALWAYS_SOFTWARE=1
export QTWEBENGINE_CHROMIUM_FLAGS="--no-sandbox --disable-gpu --disable-gpu-compositing"
export OWP_SYSTEM_MODE=1

if [ ! -d "$XDG_RUNTIME_DIR" ]; then
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 700 "$XDG_RUNTIME_DIR"
fi

# Start per-user audio services when a user manager is available.
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user start pipewire pipewire-pulse wireplumber >/dev/null 2>&1 || true
fi

exec cage -s -- /opt/owp/owp-shell 2>&1 | tee /tmp/owp-shell.log
EOF
chmod 0755 "$AIROOTFS/usr/local/bin/owp-session"

cat > "$AIROOTFS/etc/systemd/system/getty@tty1.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/usr/bin/agetty --autologin owp --noclear %I 38400 linux
Type=simple
EOF

cat > "$AIROOTFS/home/owp/.bash_profile" <<'EOF'
# OWP Metro Shell kiosk session on tty1.
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty 2>/dev/null)" = "/dev/tty1" ]; then
    exec /usr/local/bin/owp-session
fi
EOF
cp -f "$AIROOTFS/home/owp/.bash_profile" "$AIROOTFS/home/owp/.profile"

cat > "$AIROOTFS/etc/hostname" <<'EOF'
owp
EOF

cat > "$AIROOTFS/root/customize_airootfs.sh" <<'EOF'
#!/usr/bin/env bash
# Runs inside the airootfs chroot while the ISO is being built.
set -euo pipefail

if ! id owp >/dev/null 2>&1; then
    useradd -m -G wheel,video,render,input,audio,seat,network -s /bin/bash owp
fi
passwd -d owp >/dev/null 2>&1 || true
chown -R owp:owp /home/owp

# Wayland compositor needs a seat: enable seatd and polkit when available.
systemctl enable seatd.service >/dev/null 2>&1 || true
if [ -f /usr/lib/systemd/system/polkit.service ]; then
    systemctl enable polkit.service >/dev/null 2>&1 || true
fi
# Real Wi-Fi (NetworkManager + wpa_supplicant) and the BlueZ stack.
systemctl enable NetworkManager.service >/dev/null 2>&1 || true
systemctl enable bluetooth.service >/dev/null 2>&1 || true
if [ -f /usr/lib/systemd/system/ModemManager.service ]; then
    systemctl enable ModemManager.service >/dev/null 2>&1 || true
fi

# Recovery console password (live image only).
echo "root:owp" | chpasswd

mkdir -p /var/lib/waydroid/images
exit 0
EOF
chmod 0755 "$AIROOTFS/root/customize_airootfs.sh"

# Enable services via symlinks (systemctl --root is not reliable in a chroot).
ln -sf /usr/lib/systemd/system/NetworkManager.service \
    "$AIROOTFS/etc/systemd/system/multi-user.target.wants/NetworkManager.service"
ln -sf /usr/lib/systemd/system/bluetooth.service \
    "$AIROOTFS/etc/systemd/system/multi-user.target.wants/bluetooth.service"
ln -sf /etc/systemd/system/owp-waydroid-init.service \
    "$AIROOTFS/etc/systemd/system/multi-user.target.wants/owp-waydroid-init.service"
ln -sf /usr/lib/systemd/system/getty@.service \
    "$AIROOTFS/etc/systemd/system/getty.target.wants/getty@tty1.service"
ln -sf /usr/lib/systemd/system/seatd.service \
    "$AIROOTFS/etc/systemd/system/multi-user.target.wants/seatd.service" 2>/dev/null || true

# Make the QML session discoverable even if the shell is launched manually.
mkdir -p "$AIROOTFS/etc/profile.d"
cat > "$AIROOTFS/etc/profile.d/owp.sh" <<'EOF'
export OWP_DATA_DIR=/opt/owp
# Let cage/libseat acquire a seat through systemd-logind (fallback: seatd) and
# allow software rendering when no GPU/VirGL is available (e.g. plain QEMU).
export LIBSEAT_BACKEND="${LIBSEAT_BACKEND:-logind}"
export WLR_RENDERER_ALLOW_SOFTWARE=1

# Qt 6 Quick + QtWebEngine rendering inside cage on kms_swrast (QEMU, no GPU).
export QT_QPA_PLATFORM=wayland
export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
export LIBGL_ALWAYS_SOFTWARE=1
export QTWEBENGINE_CHROMIUM_FLAGS="--no-sandbox --disable-gpu --disable-gpu-compositing"
export OWP_SYSTEM_MODE=1
EOF

# ------------------------------------------------------------------- mkarchiso
log "Building ISO with mkarchiso (this needs root and may take a while)"
rm -rf "$WORK" "$OUT"
"${SUDO[@]}" mkarchiso -v -w "$WORK" -o "$OUT" "$PROFILE"

BUILT_ISO="$(find "$OUT" -maxdepth 1 -type f -name '*.iso' -print -quit)"
[ -n "$BUILT_ISO" ] || die "mkarchiso finished but no ISO was produced in $OUT"

mkdir -p "$DIST"
install -Dm644 "$BUILT_ISO" "$DIST/$ISO_NAME"
log "ISO ready: $DIST/$ISO_NAME"

# Return root-owned build artefacts to the invoking user when using sudo.
if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER:-}" != "root" ]; then
    "${SUDO[@]}" chown -R "$SUDO_USER":"$(id -gn "$SUDO_USER")" "$PROFILE" "$WORK" "$OUT" "$DIST" 2>/dev/null || true
fi

log "Test the image with: ./scripts/run-qemu.sh"
