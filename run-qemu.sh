#!/usr/bin/env bash
# Boot the built OWP Metro Shell ISO in QEMU with KVM.
#
# Usage:
#   ./scripts/run-qemu.sh [path/to/image.iso]
#
# Environment overrides:
#   OWP_QEMU_MEM=4096          guest RAM in MiB
#   OWP_QEMU_SMP=4             vCPUs
#   OWP_QEMU_XRES=720          portrait width
#   OWP_QEMU_YRES=1280         portrait height
#   OWP_QEMU_DISPLAY=gtk       QEMU -display value
#   OWP_QEMU_NO_KVM=1          force TCG (no /dev/kvm)
#   OWP_QEMU_SOFTWARE=1        use -vga std instead of virtio-vga
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ISO="${1:-$ROOT/dist/owp-metro-shell-1.0-x86_64.iso}"
MEM="${OWP_QEMU_MEM:-4096}"
SMP="${OWP_QEMU_SMP:-4}"
XRES="${OWP_QEMU_XRES:-720}"
YRES="${OWP_QEMU_YRES:-1280}"
DISPLAY_OPT="${OWP_QEMU_DISPLAY:-gtk}"

log()  { printf '\033[1;34m[owp-qemu]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[owp-qemu]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[owp-qemu]\033[0m %s\n' "$*" >&2; exit 1; }

command -v qemu-system-x86_64 >/dev/null 2>&1 \
    || die "qemu-system-x86_64 not found. Install it: sudo pacman -S qemu-desktop"
[ -f "$ISO" ] || die "ISO not found: $ISO (build it with ./scripts/build-iso.sh)"

KVM_ARGS=()
if [ "${OWP_QEMU_NO_KVM:-0}" != "1" ] && [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    KVM_ARGS=(-enable-kvm -cpu host)
else
    warn "KVM is unavailable; falling back to TCG (slow). Add your user to the 'kvm' group for acceleration."
    KVM_ARGS=(-accel tcg,thread=multi -cpu max)
fi

GPU_ARGS=()
if [ "${OWP_QEMU_SOFTWARE:-0}" = "1" ]; then
    GPU_ARGS=(-vga std)
else
    # Plain virtio-vga avoids the host's proprietary NVIDIA GL driver, which
    # hangs with virtio-vga-gl/gl=on; the guest still gets a working DRM device.
    GPU_ARGS=(-vga none -device "virtio-vga,xres=${XRES},yres=${YRES}")
fi

log "Booting $ISO"
log "KVM: $([ ${#KVM_ARGS[@]} -gt 0 ] && echo "${KVM_ARGS[*]}") | display: $DISPLAY_OPT | ${XRES}x${YRES}"

exec qemu-system-x86_64 \
    "${KVM_ARGS[@]}" \
    -machine q35 \
    -m "$MEM" \
    -smp "$SMP" \
    "${GPU_ARGS[@]}" \
    -display "$DISPLAY_OPT" \
    -audiodev pa,id=owp-audio \
    -device ich9-intel-hda \
    -device hda-duplex,audiodev=owp-audio \
    -netdev user,id=owp-net \
    -device virtio-net-pci,netdev=owp-net \
    -device qemu-xhci \
    -device usb-tablet \
    -boot d \
    -cdrom "$ISO"
