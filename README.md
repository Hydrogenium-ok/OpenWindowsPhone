# OpenWindowsPhone
Authentic Windows Phone 8.1 / 10 Mobile shell for Linux. Built with native C11/C++17, Qt 6 / QML, and seamless Waydroid Android app integration.

## OWP Metro Shell v1.0.0 — Initial Release

**OWP (Open Windows Phone)** is an authentic mobile shell and standalone Linux distribution inspired by Windows Phone 8.1 and Windows 10 Mobile, powered by a native **C11 / C++17 & Qt 6** core with seamless **Waydroid** support.

### What's Included in v1.0.0
* **Authentic Metro Start Screen:** Dynamic Live Tiles with 3D flip animations, freeform corner resizing (up to `4×4`), `Pin to Start`, and unified wallpaper shining through translucent tiles.
* **Native C/C++ Engine (`owp-shell`):** Fast POSIX-based backend with real Linux PTY terminal, D-Bus notification daemon (`org.freedesktop.Notifications`), and hardware telemetry.
* **Seamless Android App Support:** Built-in Metro Store powered by F-Droid & **Waydroid Multi-Window Mode** — Android apps run as native windows directly inside the Metro shell.
* **Full Built-in Mobile Suite:**
  * Lock Screen with PIN, 3×3 Pattern, and Password security + OOBE Setup Wizard
  * Multi-layout Virtual Keyboard with built-in clipboard history
  * Action Center (WP8.1 / W10M hybrid quick toggles, Night Light, Screenshot, Power Menu)
  * Native WebEngine Browser, Maps, Weather, Music Hub, Photos & Editor, Camera, IMAP/SMTP Mail, Files, Clock & Calculator
  * On-the-fly localization (`English`, `Русский`, `Deutsch`, `Français`, `Español`, `中文`)

### Quick Test in QEMU
```bash
# Decompress if you downloaded the .zst archive:
zstd -d owp-metro-shell-1.0-x86_64.iso.zst

# Boot in QEMU with KVM:
qemu-system-x86_64 -enable-kvm -cpu host -m 6144 -smp 4 \
  -cdrom owp-metro-shell-1.0-x86_64.iso \
  -device virtio-vga,xres=540,yres=960 -display gtk
```
### ☕ Support Development / Поддержать разработку
* **Поддержка из РФ (ЮMoney / СБП):** [Перевести через ЮMoney](https://yoomoney.ru/to/4100119662863791)
* **Crypto Support (TON / USDT TON):** `UQBZKaPSbiL112IJN5ziumTrT_bTzKhtfrx9kcIlyBLteWOY`
