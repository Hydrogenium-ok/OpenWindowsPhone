<div align="center">

# OWP Metro Shell

**A touch-first Metro / Modern UI shell for Linux, built natively with Qt 6.**

[![Version](https://img.shields.io/badge/version-1.1.0-0b6e4f?logo=git&logoColor=white)](#)
[![Platform](https://img.shields.io/badge/Linux-Arch%20%2F%20CachyOS-%20Debian%20%2F%20Droidian-1793d1?logo=linux&logoColor=white)](https://github.com)
[![Language](https://img.shields.io/badge/C11%20%2F%20C%2B%2B17-native-00599c?logo=cplusplus&logoColor=white)](https://isocpp.org)
[![UI](https://img.shields.io/badge/Qt%206%20%2F%20QML-6.x-41cd52?logo=qt&logoColor=white)](https://www.qt.io)
[![Android](https://img.shields.io/badge/Waydroid-native%20Android-3ddc84?logo=android&logoColor=white)](https://waydro.id)

</div>

---

## ✨ Overview

**OWP Metro Shell** is a custom, animation-rich desktop environment inspired by
the Metro / Modern UI design language. It runs directly on top of a Wayland
kiosk session (`cage`) and pairs a **C11 / C++17 backend** with a **Qt 6 / QML**
frontend — no Electron, no web wrapper, just native performance.

It is designed for tablets, convertibles and touch screens, and it boots from a
ready-to-flash Arch Linux / CachyOS live ISO. Version **v1.1.0** adds real GPS
support through **GeoClue2** (D-Bus) and native `.deb` packages for Debian
tablets and Droidian / Halium phones.

---

## 🚀 Key Features

| | Feature | Description |
|---|---|---|
| 🧱 | **Live tiles** | Metro-style tiles with a real 3D flip animation and free resize up to **4×4**. |
| 🖼️ | **Wallpaper-through tiles** | Translucent, frosted tiles let the desktop wallpaper shine through. |
| ⚙️ | **Native backend** | C/C++ core with a POSIX **PTY terminal**, fast startup and low memory use. |
| 🌐 | **Built-in browser** | Full **Qt WebEngine** browser, tabs and a native address bar. |
| 🛍️ | **App Store** | Discover and launch **Android apps natively via Waydroid**. |
| 🔒 | **Lock screen** | PIN, graphical pattern key and password unlock modes. |
| ⌨️ | **On-screen keyboard** | Multiple layouts, modifier keys and clipboard integration. |
| 📍 | **Real GPS** | Device coordinates via **GeoClue2** (D-Bus), falling back to IP geolocation. |

---

## 🧩 Requirements

- **Arch Linux** or **CachyOS** (tested)
- CMake ≥ 3.19, a C/C++ toolchain (GCC or Clang)
- Qt 6: `qt6-base`, `qt6-declarative`, `qt6-webengine`, `qt6-svg`, `qt6-wayland`
- Optional: `waydroid`, `cage`, `qemu-desktop`, `archiso` (for the ISO image)

Install the core dependencies:

```bash
sudo pacman -S --needed base-devel cmake qt6-base qt6-declarative \
    qt6-webengine qt6-svg qt6-wayland
```

---

## 🛠️ Build & Run

### Run the shell on your desktop

```bash
git clone <your-repo-url> owp
cd owp
./run.sh
```

`run.sh` lints the QML (when `qmllint` is available), builds `build/owp-shell`
with CMake and launches it.

### Build a bootable ISO

Requires `archiso` and root privileges (the script calls `sudo` itself):

```bash
sudo pacman -S --needed archiso qemu-desktop
./scripts/build-iso.sh
```

The image is written to `dist/owp-metro-shell-1.1-x86_64.iso`.
To embed Android support, install Waydroid once
(`sudo waydroid init -f`) **or** install `cachyos/waydroid-image` — the script
looks for images in both `/var/lib/waydroid/images/` and
`/usr/share/waydroid-extra/images/`.

### Boot the ISO in QEMU

```bash
./scripts/run-qemu.sh dist/owp-metro-shell-1.1-x86_64.iso
```

QEMU runs with KVM and VirGL acceleration by default. Useful overrides:
`OWP_QEMU_MEM`, `OWP_QEMU_SMP`, `OWP_QEMU_XRES`, `OWP_QEMU_YRES`,
`OWP_QEMU_DISPLAY`, `OWP_QEMU_NO_KVM=1`, `OWP_QEMU_SOFTWARE=1`.

### Install on a Debian / Ubuntu tablet (amd64)

Tested on x86 tablets such as the **Irbis TW31**. The installer pulls the Qt 6
packages from `apt`, builds `owp-shell`, installs it into `/opt/owp/`, creates
`/usr/local/bin/owpfetch` and registers a Wayland login session:

```bash
sudo ./scripts/install-debian.sh
```

After installation, log out and pick **OWP Metro Shell** in your display
manager, or start it from a TTY with `owp-session`.

### Install on Droidian / Halium phones (arm64)

Build an ARM64 package, cross-building inside Docker when you are on an `amd64`
host:

```bash
./scripts/build-deb.sh --arm64
# -> dist/owp-metro-shell_1.1.0_arm64.deb
```

On the phone itself:

```bash
sudo apt install ./owp-metro-shell_1.1.0_arm64.deb
```

To build a package for the current architecture, run `./scripts/build-deb.sh`
without arguments.

### Real GPS with GeoClue2

Version 1.1.0 reads real device coordinates through the system
`org.freedesktop.GeoClue2` D-Bus service when it is installed and running
(Debian, Ubuntu Touch, Droidian / Halium). If GeoClue2 is missing, denied or
produces no fix in time, the shell falls back to IP geolocation. A fix is only
requested while the *Location* toggle in the action centre is enabled.

---

<div align="center">

## 🇷🇺 OWP Metro Shell — на русском

**Нативная оболочка в стиле Metro / Modern UI для Linux на Qt 6.**

</div>

### ✨ Возможности

- 🧱 **Живые плитки** — объёмный 3D-переворот и свободный ресайз вплоть до **4×4**.
- 🖼️ **Обои сквозь плитки** — полупрозрачные матовые плитки пропускают фон рабочего стола.
- ⚙️ **Нативный бэкенд** — ядро на C/C++ с **POSIX PTY-терминалом**, быстрый старт и низкое потребление памяти.
- 🌐 **Встроенный браузер** — полноценный **Qt WebEngine** с вкладками и адресной строкой.
- 🛍️ **Store** — каталог и **нативный запуск Android-приложений через Waydroid**.
- 🔒 **Экран блокировки** — PIN-код, графический ключ и пароль.
- ⌨️ **Экранная клавиатура** — несколько раскладок, модификаторы и работа с буфером обмена.
- 📍 **Реальный GPS** — координаты устройства через **GeoClue2** (D-Bus) с откатом на IP-геолокацию.
- 📦 **Пакеты `.deb`** — установка на планшеты Debian/Ubuntu и смартфоны Droidian / Halium.

### 🧩 Зависимости

```bash
sudo pacman -S --needed base-devel cmake qt6-base qt6-declarative \
    qt6-webengine qt6-svg qt6-wayland
```

### 🛠️ Сборка и запуск

Запустить оболочку на рабочем столе:

```bash
git clone <your-repo-url> owp
cd owp
./run.sh
```

Собрать загрузочный образ (нужны `archiso` и права root):

```bash
sudo pacman -S --needed archiso qemu-desktop
./scripts/build-iso.sh
```

Готовый образ появится в `dist/owp-metro-shell-1.1-x86_64.iso`.
Для поддержки Android инициализируйте Waydroid один раз
(`sudo waydroid init -f`) **или** установите `cachyos/waydroid-image` — скрипт
ищет образы как в `/var/lib/waydroid/images/`, так и в
`/usr/share/waydroid-extra/images/`.

Проверить образ в QEMU:

```bash
./scripts/run-qemu.sh dist/owp-metro-shell-1.1-x86_64.iso
```

### 📱 Установка на планшет Debian / Ubuntu (amd64)

Проверено на x86-планшетах, например **Irbis TW31**. Скрипт ставит зависимости
Qt 6 из `apt`, собирает `owp-shell`, устанавливает его в `/opt/owp/`, создаёт
`/usr/local/bin/owpfetch` и регистрирует Wayland-сессию входа:

```bash
sudo ./scripts/install-debian.sh
```

После установки выйдите из сеанса и выберите **OWP Metro Shell** в менеджере
входа либо запустите из TTY командой `owp-session`.

### 📲 Установка на смартфон Droidian / Halium (arm64)

Соберите ARM64-пакет (на хосте `amd64` сборка идёт в Docker-контейнере):

```bash
./scripts/build-deb.sh --arm64
# -> dist/owp-metro-shell_1.1.0_arm64.deb
```

На самом смартфоне:

```bash
sudo apt install ./owp-metro-shell_1.1.0_arm64.deb
```

Пакет для текущей архитектуры собирается командой `./scripts/build-deb.sh`
без аргументов.

### 📍 Реальный GPS через GeoClue2

С версии 1.1.0 оболочка получает реальные координаты устройства через системный
D-Bus-сервис `org.freedesktop.GeoClue2`, если он установлен и запущен (Debian,
Ubuntu Touch, Droidian / Halium). Если GeoClue2 отсутствует, доступ запрещён или
не выдал координаты вовремя, используется IP-геолокация. Запрос выполняется
только при включённом переключателе **«Геолокация»** в центре действий.

---

## ❤️ Support the Project / Поддержать разработку

If OWP Metro Shell is useful to you, you can support its development.
Если проект вам полезен — вы можете поддержать разработку.

### 🇷🇺 ЮMoney / СБП

> Переведите любую сумму по ссылке или через СБП по номеру телефона.

- **ЮMoney:** [`https://yoomoney.ru`](https://yoomoney.ru/to/https://yoomoney.ru)
- **СБП:** `+7 (___) ___-__-__` — *(замените на свой номер)*

### 🪙 Криптовалюта (TON / USDT)

- **TON:** `YOUR_TON_ADDRESS`
- **USDT (TON, из Telegram Wallet):** `YOUR_TON_ADDRESS`

> Замените `https://yoomoney.ru`, `YOUR_TON_ADDRESS` и номер СБП на свои
> реквизиты перед публикацией.

---

<div align="center">

Made with ☕ and Qt · **OWP Metro Shell**

</div>
