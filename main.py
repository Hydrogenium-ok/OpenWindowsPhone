#!/usr/bin/env python3
"""OWP desktop shell launcher.

A thin Python host for the QML shell.  It exposes a ``systemLauncher``
object to QML so the Metro interface can start native Linux applications
and list the applications installed on the system.

PySide6 is preferred; PyQt6 is used as a fallback.
"""

from __future__ import annotations

import email
import email.header
import email.utils
import html
import imaplib
import json
import math
import os
import re
import shlex
import shutil
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import wave
from pathlib import Path

# --------------------------------------------------------------------------
# Qt bindings (PySide6 first, then PyQt6)
# --------------------------------------------------------------------------
BINDING = ""
try:  # pragma: no cover - depends on the host installation
    from PySide6.QtCore import (  # type: ignore
        Property,
        QObject,
        QProcess,
        QUrl,
        Qt,
        Signal,
        Slot,
    )
    from PySide6.QtGui import (  # type: ignore
        QColor,
        QFont,
        QGuiApplication,
        QImage,
        QLinearGradient,
        QPainter,
    )
    from PySide6.QtQml import QQmlApplicationEngine  # type: ignore

    BINDING = "PySide6"
except ImportError:  # pragma: no cover
    try:
        from PyQt6.QtCore import (  # type: ignore
            QObject,
            QProcess,
            QUrl,
            Qt,
            pyqtProperty as Property,
            pyqtSignal as Signal,
            pyqtSlot as Slot,
        )
        from PyQt6.QtGui import (  # type: ignore
            QColor,
            QFont,
            QGuiApplication,
            QImage,
            QLinearGradient,
            QPainter,
        )
        from PyQt6.QtQml import QQmlApplicationEngine  # type: ignore

        BINDING = "PyQt6"
    except ImportError:
        BINDING = ""

if not BINDING:  # pragma: no cover - only used for the qml6 fallback
    # Minimal stubs so the module can be imported (and the qml6 fallback in
    # main() can run) on systems without Qt Python bindings.
    class QObject:  # type: ignore[no-redef]
        def __init__(self, parent=None) -> None:
            self._parent = parent

    class _BoundSignal:  # type: ignore[no-redef]
        def emit(self, *_args) -> None:
            return

        def connect(self, *_args) -> None:
            return

    class Signal:  # type: ignore[no-redef]
        def __init__(self, *_args, **_kwargs) -> None:
            self._name = ""

        def __set_name__(self, _owner, name) -> None:
            self._name = name

        def __get__(self, obj, _objtype=None):
            if obj is None:
                return self
            bound = obj.__dict__.get(self._name)
            if bound is None:
                bound = _BoundSignal()
                obj.__dict__[self._name] = bound
            return bound

    def Slot(*_args, **_kwargs):  # type: ignore[no-redef]
        def decorator(function):
            return function
        return decorator

    def Property(*_args, **_kwargs):  # type: ignore[no-redef]
        def decorator(function):
            return property(function)
        return decorator


# .desktop Exec field codes.  The shell is application-centric, so URL/file
# placeholders are simply removed instead of being expanded.
_FIELD_CODES = re.compile(r"%(?:[uUfFick])")
_SHELL_META = re.compile(r"[|&;<>()$`\n]")
_WHITESPACE = re.compile(r"\s+")
_HTML_TAG = re.compile(r"<[^>]+>")

# --------------------------------------------------------------------------
# Store / F-Droid constants
# --------------------------------------------------------------------------
_FDROID_INDEX_URL = "https://f-droid.org/repo/index-v1.json"
_FDROID_REPO = "https://f-droid.org/repo/"
_FDROID_CACHE = Path.home() / ".cache" / "owp" / "fdroid-index.json"
_STORE_TMP = Path("/tmp/owp-store")
_FDROID_CACHE_MAX_AGE = 7 * 24 * 60 * 60  # one week
_USER_AGENT = "OWP-Store/1.0 (+https://github.com/owp)"

# --------------------------------------------------------------------------
# Shell state (OOBE) / weather
# --------------------------------------------------------------------------
_STATE_DIR = Path(os.environ.get("XDG_CONFIG_HOME")
                  or (Path.home() / ".config")) / "owp"
_STATE_FILE = _STATE_DIR / "state.json"
_WEATHER_UA = "OWPMetroShell/1.0"
_GEOCODE_URL = "https://geocoding-api.open-meteo.com/v1/search"
_FORECAST_URL = "https://api.open-meteo.com/v1/forecast"

# --------------------------------------------------------------------------
# Music library
# --------------------------------------------------------------------------
_AUDIO_EXTENSIONS = {".mp3", ".flac", ".ogg", ".wav", ".m4a", ".opus"}
_DEMO_MUSIC_DIR = Path("/tmp/owp-music")

# --------------------------------------------------------------------------
# Pictures library
# --------------------------------------------------------------------------
_PICTURE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp"}
_DEMO_PICTURES_DIR = Path("/tmp/owp-pictures")

# Files app / text preview
_TEXT_EXTENSIONS = {
    ".txt", ".md", ".json", ".py", ".qml", ".sh", ".log", ".conf",
}
_MAIL_FILE = _STATE_DIR / "mail.json"
_MAIL_ACCOUNTS_FILE = _STATE_DIR / "mail-accounts.json"

# IMAP/SMTP endpoints for the mail account wizard.  Only the IMAP side is used
# by the shell (to validate the credentials and download the latest messages);
# SMTP is kept alongside so the account description is complete.
_MAIL_PROVIDERS = {
    "gmail": {
        "name": "Gmail",
        "imapHost": "imap.gmail.com",
        "imapPort": 993,
        "smtpHost": "smtp.gmail.com",
        "smtpPort": 587,
    },
    "outlook": {
        "name": "Outlook",
        "imapHost": "outlook.office365.com",
        "imapPort": 993,
        "smtpHost": "smtp.office365.com",
        "smtpPort": 587,
    },
}

# Curated starter catalogue.  Versions, sizes and APK links are resolved from
# the F-Droid index (cached locally) whenever they are available.
_STARTER_APPS: list[dict[str, object]] = [
    {
        "appId": "newpipe",
        "packageName": "org.schabi.newpipe",
        "name": "NewPipe",
        "developer": "Team NewPipe",
        "category": "multimedia",
        "summary": "Lightweight YouTube frontend without Google services.",
        "description": "A lightweight YouTube frontend for Android. Play videos and music, "
                       "download audio or video, and follow channels without Google services. "
                       "Subscriptions, playlists and background playback work without a "
                       "Google account or proprietary libraries.",
        "featured": True,
    },
    {
        "appId": "vlc",
        "packageName": "org.videolan.vlc",
        "name": "VLC for Android",
        "developer": "VideoLAN",
        "category": "multimedia",
        "summary": "Plays almost any audio and video format.",
        "description": "A free and open source cross-platform multimedia player that plays "
                       "most video and audio formats without extra codecs. It supports "
                       "playlists, subtitles, network streams and audio-only playback.",
        "featured": True,
    },
    {
        "appId": "kore",
        "packageName": "org.xbmc.kore",
        "name": "Kore",
        "developer": "XBMC Foundation",
        "category": "multimedia",
        "summary": "Official Kodi remote control.",
        "description": "The official remote control for Kodi. Browse your media library, "
                       "control playback and manage your Kodi media center. It can also "
                       "start and stop the Kodi application on the local network.",
        "featured": False,
    },
    {
        "appId": "termux",
        "packageName": "com.termux",
        "name": "Termux",
        "developer": "Termux",
        "category": "development",
        "summary": "Terminal emulator and Linux environment.",
        "description": "A terminal emulator and Linux environment for Android, with a full "
                       "package manager and support for common command line tools. It can "
                       "run scripts, edit files and install many command line packages.",
        "featured": True,
    },
    {
        "appId": "organicmaps",
        "packageName": "app.organicmaps",
        "name": "Organic Maps",
        "developer": "Organic Maps",
        "category": "navigation",
        "summary": "Offline maps and navigation without tracking.",
        "description": "Offline maps and navigation for hiking, biking and driving. "
                       "Privacy-focused, with no tracking and no ads. Maps can be "
                       "downloaded for entire regions and used without a connection.",
        "featured": True,
    },
    {
        "appId": "fdroid",
        "packageName": "org.fdroid.fdroid",
        "name": "F-Droid",
        "developer": "F-Droid Limited",
        "category": "system",
        "summary": "Catalogue of free and open source Android apps.",
        "description": "An installable catalogue of free and open source Android applications. "
                       "Browse, install and keep apps up to date. F-Droid only distributes "
                       "apps built from publicly available source code.",
        "featured": False,
    },
    {
        "appId": "antennapod",
        "packageName": "de.danoeh.antennapod",
        "name": "AntennaPod",
        "developer": "AntennaPod",
        "category": "multimedia",
        "summary": "Open source podcast manager.",
        "description": "A podcast manager for Android. Subscribe to feeds, stream or download "
                       "episodes and control playback with a sleep timer. It also supports "
                       "playback speed control and automatic episode cleanup.",
        "featured": False,
    },
    {
        "appId": "keepassdx",
        "packageName": "com.kunzisoft.keepass.libre",
        "name": "KeePassDX",
        "developer": "Kunzisoft",
        "category": "security",
        "summary": "Secure KeePass-compatible password manager.",
        "description": "A secure and open source password manager compatible with KeePass "
                       "databases. Fill credentials with the built-in keyboard. Databases "
                       "stay encrypted and can be unlocked with a key file or biometrics.",
        "featured": False,
    },
    {
        "appId": "fossify-gallery",
        "packageName": "org.fossify.gallery",
        "name": "Fossify Gallery",
        "developer": "Fossify",
        "category": "multimedia",
        "summary": "Fast and private photo and video gallery.",
        "description": "A simple, fast and privacy-friendly photo and video gallery with "
                       "editing, slideshow and widget support. It also offers folder "
                       "sorting, favourites and basic image adjustments.",
        "featured": False,
    },
    {
        "appId": "fossify-messages",
        "packageName": "org.fossify.messages",
        "name": "Fossify Messages",
        "developer": "Fossify",
        "category": "communication",
        "summary": "Lightweight open source SMS and MMS messenger.",
        "description": "A lightweight open source SMS and MMS messenger with a clean "
                       "interface, blocking and backup support. Messages can be searched, "
                       "archived and exported without cloud services.",
        "featured": False,
    },
]

# Packages that belong to the Android/Waydroid system image itself.
_SYSTEM_PACKAGE_PREFIXES = (
    "com.android.",
    "org.lineageos.",
    "org.waydroid.",
    "android.",
)
_PACKAGE_LINE = re.compile(
    r"^\s*([A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)+)\s*(?::\s*(.*))?$"
)


class SystemLauncher(QObject):
    """QML-facing launcher and application catalogue."""

    # Waydroid / Store signals consumed by StoreApp.qml.
    installProgress = Signal(str, int, str)
    installFinished = Signal(str, bool, str)
    catalogUpdated = Signal()
    # Built-in terminal: one signal per line of output (isError for stderr).
    terminalOutput = Signal(str, bool)
    # Weather backend (Open-Meteo requests run off the UI thread).
    weatherLoaded = Signal(str)
    weatherError = Signal(str)
    citiesLoaded = Signal(str)
    citiesError = Signal(str)
    # City picker + automatic IP-based location detection.
    weatherCitiesFound = Signal(str)
    weatherLocationFound = Signal(str)
    # Mail account check / latest-message download (imaplib worker thread).
    # (account JSON, success, messages JSON or error text)
    mailAccountResult = Signal(str, bool, str)

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._cwd = os.path.expanduser("~")

        self._catalog_lock = threading.Lock()
        self._catalog_cache: list[dict[str, object]] | None = None
        self._catalog_refreshing = False
        self._fdroid_index: dict[str, object] | None = None

    # -------------------------------------------------------------- state
    @Slot(result=str)
    def loadState(self) -> str:
        """Return the persisted shell/OOBE state as a JSON object string."""
        try:
            text = _STATE_FILE.read_text(encoding="utf-8")
        except OSError:
            return "{}"
        try:
            payload = json.loads(text)
        except ValueError:
            return "{}"
        if not isinstance(payload, dict):
            return "{}"
        return text

    @Slot(str)
    def saveState(self, payload: str) -> None:
        """Persist the shell/OOBE state (``~/.config/owp/state.json``)."""
        try:
            data = json.loads(payload or "{}")
        except ValueError:
            return
        if not isinstance(data, dict):
            return
        try:
            _STATE_DIR.mkdir(parents=True, exist_ok=True)
            temporary = _STATE_FILE.with_suffix(".tmp")
            temporary.write_text(
                json.dumps(data, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
            temporary.replace(_STATE_FILE)
        except OSError as exc:  # pragma: no cover - defensive
            print(f"systemLauncher: cannot save state: {exc}",
                  file=sys.stderr)

    # ---------------------------------------------------------- music library
    @Slot(result="QVariantList")
    def scanMusicLibrary(self) -> list[dict[str, str]]:
        """Return the audio files in ``~/Music`` as QML-friendly records.

        Tags are not read (no mutagen dependency); the file name becomes the
        title and the containing folders provide album/artist information.
        When the folder is missing or empty, three short WAV melodies are
        generated in ``/tmp/owp-music`` so the player always has real audio.
        """
        music_dir = Path.home() / "Music"
        tracks: list[dict[str, str]] = []
        if music_dir.is_dir():
            try:
                files = sorted(
                    path for path in music_dir.rglob("*")
                    if path.is_file()
                    and path.suffix.lower() in _AUDIO_EXTENSIONS
                )
            except OSError:
                files = []
            for path in files:
                try:
                    relative = path.relative_to(music_dir)
                except ValueError:
                    relative = Path(path.name)
                folders = relative.parts[:-1]
                if folders:
                    album = folders[-1]
                    artist = folders[-2] if len(folders) >= 2 else folders[-1]
                else:
                    album = "Music"
                    artist = "Unknown Artist"
                tracks.append({
                    "title": path.stem,
                    "artist": artist,
                    "album": album,
                    "url": path.as_uri(),
                })
        if not tracks:
            tracks = self._demo_music_tracks()
        tracks.sort(key=lambda item: (
            item["artist"].casefold(),
            item["album"].casefold(),
            item["title"].casefold(),
        ))
        return tracks

    @staticmethod
    def _demo_music_tracks() -> list[dict[str, str]]:
        """Generate (once) and return three short synth melodies."""
        try:
            _DEMO_MUSIC_DIR.mkdir(parents=True, exist_ok=True)
        except OSError:
            return []

        demos = [
            ("aurora.wav", "Aurora", [
                261.63, 329.63, 392.00, 523.25, 392.00, 329.63,
                293.66, 349.23, 440.00, 349.23, 293.66, 261.63,
            ]),
            ("cobalt.wav", "Cobalt", [
                220.00, 246.94, 277.18, 329.63, 277.18, 246.94,
                196.00, 246.94, 293.66, 246.94, 220.00, 196.00,
            ]),
            ("ember.wav", "Ember", [
                174.61, 220.00, 261.63, 349.23, 261.63, 220.00,
                196.00, 233.08, 293.66, 233.08, 196.00, 174.61,
            ]),
        ]

        tracks: list[dict[str, str]] = []
        for filename, title, notes in demos:
            path = _DEMO_MUSIC_DIR / filename
            if not path.exists():
                try:
                    SystemLauncher._write_demo_wav(path, notes)
                except (OSError, ValueError):
                    continue
            tracks.append({
                "title": title,
                "artist": "OWP Sessions",
                "album": "Demo Sessions",
                "url": path.as_uri(),
            })
        return tracks

    @staticmethod
    def _write_demo_wav(path: Path, notes: list[float]) -> None:
        """Write a small 16-bit mono WAV melody with the stdlib only."""
        sample_rate = 22050
        note_length = 0.32
        amplitude = 0.3
        frames = bytearray()
        for frequency in notes:
            count = int(sample_rate * note_length)
            for sample_index in range(count):
                moment = sample_index / sample_rate
                attack = min(1.0, moment * 20.0)
                release = min(1.0, (note_length - moment) * 10.0)
                envelope = max(0.0, attack * release)
                wave_value = math.sin(2.0 * math.pi * frequency * moment)
                wave_value += 0.3 * math.sin(
                    2.0 * math.pi * frequency * 2.0 * moment)
                value = wave_value * amplitude * envelope
                value = max(-1.0, min(1.0, value))
                frames += int(value * 32767).to_bytes(
                    2, "little", signed=True)
        with wave.open(str(path), "wb") as handle:
            handle.setnchannels(1)
            handle.setsampwidth(2)
            handle.setframerate(sample_rate)
            handle.writeframes(bytes(frames))

    # -------------------------------------------------------- pictures library
    @Slot(result="QVariantList")
    def scanPicturesLibrary(self) -> list[dict[str, str]]:
        """Return the images in ``~/Pictures`` as QML-friendly records.

        Sub-folders become albums.  When the folder is missing or contains no
        supported images, three abstract Metro wallpapers are generated in
        ``/tmp/owp-pictures`` so the gallery is never empty out of the box.
        """
        pictures_dir = Path.home() / "Pictures"
        pictures: list[dict[str, str]] = []
        if pictures_dir.is_dir():
            try:
                files = sorted(
                    path for path in pictures_dir.rglob("*")
                    if path.is_file()
                    and path.suffix.lower() in _PICTURE_EXTENSIONS
                )
            except OSError:
                files = []
            for path in files:
                try:
                    relative = path.relative_to(pictures_dir)
                except ValueError:
                    relative = Path(path.name)
                folders = relative.parts[:-1]
                album = folders[-1] if folders else "Camera Roll"
                pictures.append({
                    "name": path.stem,
                    "album": album,
                    "url": path.as_uri(),
                    "path": str(path),
                })
        if not pictures:
            pictures = self._demo_pictures()
        pictures.sort(key=lambda item: (
            item["album"].casefold(),
            item["name"].casefold(),
        ))
        return pictures

    @staticmethod
    def _demo_pictures() -> list[dict[str, str]]:
        """Generate (once) and return three abstract Metro wallpapers."""
        try:
            _DEMO_PICTURES_DIR.mkdir(parents=True, exist_ok=True)
        except OSError:
            return []

        demos = [
            ("metro-aurora.jpg", "Aurora", "#04121F", "#0B3C5D",
             "#39D5C8", "#0FA3B1"),
            ("metro-cobalt.jpg", "Cobalt", "#080B24", "#101C58",
             "#5B8CFF", "#2447C9"),
            ("metro-ember.jpg", "Ember", "#1B0700", "#4A1305",
             "#FF9E3D", "#C1440E"),
        ]

        pictures: list[dict[str, str]] = []
        for filename, title, top, bottom, accent, shape in demos:
            path = _DEMO_PICTURES_DIR / filename
            if not path.exists():
                try:
                    SystemLauncher._write_demo_picture(
                        path, title, top, bottom, accent, shape)
                except (OSError, ValueError):
                    continue
            pictures.append({
                "name": title,
                "album": "Demo",
                "url": path.as_uri(),
                "path": str(path),
            })
        return pictures

    @staticmethod
    def _write_demo_picture(path: Path, title: str, top: str, bottom: str,
                            accent: str, shape: str) -> None:
        """Paint one abstract Metro wallpaper with QImage/QPainter."""
        width, height = 960, 600
        image = QImage(width, height, QImage.Format_RGB32)
        image.fill(QColor(bottom))

        painter = QPainter(image)
        try:
            painter.setRenderHint(QPainter.Antialiasing, True)

            gradient = QLinearGradient(0, 0, width, height)
            gradient.setColorAt(0.0, QColor(top))
            gradient.setColorAt(0.55, QColor(bottom))
            gradient.setColorAt(1.0, QColor(shape))
            painter.fillRect(image.rect(), gradient)

            painter.setPen(Qt.NoPen)
            painter.setBrush(QColor(shape))
            painter.drawEllipse(-140, 340, 560, 560)
            painter.setBrush(QColor(accent))
            painter.drawEllipse(620, -180, 520, 520)
            painter.setBrush(QColor(255, 255, 255, 28))
            painter.drawEllipse(180, 60, 460, 460)

            painter.setBrush(QColor(255, 255, 255, 235))
            painter.drawRect(64, 470, 270, 6)
            painter.setBrush(QColor(255, 255, 255, 120))
            painter.drawRect(64, 492, 150, 4)

            title_font = QFont("Sans Serif", 52)
            title_font.setBold(True)
            painter.setFont(title_font)
            painter.setPen(QColor(255, 255, 255, 240))
            painter.drawText(64, 80, width - 128, 90,
                             Qt.AlignLeft | Qt.AlignVCenter, title)

            small_font = QFont("Sans Serif", 15)
            painter.setFont(small_font)
            painter.setPen(QColor(255, 255, 255, 170))
            painter.drawText(64, 170, width - 128, 40,
                             Qt.AlignLeft | Qt.AlignVCenter,
                             "OWP  ·  METRO COLLECTION")
        finally:
            painter.end()

        path.parent.mkdir(parents=True, exist_ok=True)
        if not image.save(str(path), "JPG", 92):
            raise ValueError(f"cannot write {path}")

    @Slot(result=str)
    def getNewPhotoPath(self) -> str:
        """Return a fresh path inside ``~/Pictures/Camera Roll``."""
        camera_roll = Path.home() / "Pictures" / "Camera Roll"
        try:
            camera_roll.mkdir(parents=True, exist_ok=True)
        except OSError:
            pass
        stamp = time.strftime("%Y%m%d_%H%M%S")
        candidate = camera_roll / f"IMG_{stamp}.jpg"
        counter = 1
        while candidate.exists():
            candidate = camera_roll / f"IMG_{stamp}_{counter}.jpg"
            counter += 1
        return str(candidate)

    @Slot(str, str, int, int, int, int, result=bool)
    def saveCroppedImage(self, source: str, destination: str,
                         x: int, y: int, width: int, height: int) -> bool:
        """Crop ``source`` to the given rectangle and save it to ``destination``."""
        try:
            image = QImage(source)
            if image.isNull():
                return False
            left = max(0, min(int(x), image.width() - 1))
            top = max(0, min(int(y), image.height() - 1))
            right = max(left + 1, min(int(x) + int(width), image.width()))
            bottom = max(top + 1, min(int(y) + int(height), image.height()))
            cropped = image.copy(left, top, right - left, bottom - top)
            target = Path(os.path.expanduser(destination or ""))
            if not target.parent.is_dir():
                target.parent.mkdir(parents=True, exist_ok=True)
            return bool(cropped.save(str(target)))
        except (OSError, ValueError, TypeError):
            return False

    # --------------------------------------------------------------- files
    @Slot(result=str)
    def homeDirectory(self) -> str:
        """Return the current user's home directory (without a trailing slash)."""
        return os.path.expanduser("~").rstrip(os.sep) or os.sep

    @Slot(str, result="QVariantList")
    def listDirectory(self, path: str) -> list[dict[str, object]]:
        """List a directory: folders first, then files, both sorted by name."""
        target = os.path.abspath(os.path.expanduser(
            (path or "").strip() or "~"))
        try:
            names = os.listdir(target)
        except OSError:
            return []

        entries: list[dict[str, object]] = []
        for name in names:
            full = os.path.join(target, name)
            try:
                stat = os.stat(full)
                is_dir = os.path.isdir(full)
            except OSError:
                continue
            if is_dir:
                size_text = ""
            else:
                size_text = self._format_size(stat.st_size)
            entries.append({
                "name": name,
                "path": full,
                "isDir": is_dir,
                "sizeText": size_text,
                "modified": time.strftime("%d.%m.%Y %H:%M",
                                          time.localtime(stat.st_mtime)),
                "ext": ("" if is_dir
                        else os.path.splitext(name)[1].lower().lstrip(".")),
            })
        entries.sort(key=lambda item: (
            0 if item["isDir"] else 1,
            str(item["name"]).casefold(),
        ))
        return entries

    @staticmethod
    def _format_size(size: int) -> str:
        value = float(max(0, size))
        for unit in ("B", "KB", "MB", "GB", "TB"):
            if value < 1024.0 or unit == "TB":
                if unit == "B":
                    return f"{int(value)} {unit}"
                return f"{value:.1f} {unit}"
            value /= 1024.0
        return f"{int(size)} B"

    @Slot(str, result=str)
    def readTextFile(self, path: str) -> str:
        """Return at most 32 KiB of a supported text file."""
        target = Path(os.path.expanduser(path or ""))
        if target.suffix.lower() not in _TEXT_EXTENSIONS:
            return ""
        try:
            with target.open("r", encoding="utf-8", errors="replace") as handle:
                return handle.read(32 * 1024)
        except OSError:
            return ""

    @Slot(str, result=bool)
    def deletePath(self, path: str) -> bool:
        """Delete a file, a symbolic link, or an empty directory."""
        target = Path(os.path.expanduser(path or ""))
        try:
            if target.is_symlink() or target.is_file():
                target.unlink()
                return True
            if target.is_dir():
                target.rmdir()
                return True
        except OSError:
            return False
        return False

    @Slot(str, str, result=bool)
    def createFolder(self, parentPath: str, folderName: str) -> bool:
        """Create ``folderName`` inside ``parentPath``."""
        name = (folderName or "").strip()
        if not name or name in (".", "..") or "/" in name or os.sep in name:
            return False
        parent = Path(os.path.expanduser(
            (parentPath or "").strip() or "~"))
        try:
            (parent / name).mkdir()
            return True
        except OSError:
            return False

    # --------------------------------------------------------------- mail
    @Slot(result=str)
    def loadMail(self) -> str:
        """Return the persisted mailbox JSON (``[]`` when missing)."""
        try:
            return _MAIL_FILE.read_text(encoding="utf-8")
        except OSError:
            return "[]"

    @Slot(str, result=bool)
    def saveMail(self, payload: str) -> bool:
        """Persist the mailbox JSON to ``~/.config/owp/mail.json``."""
        try:
            data = json.loads(payload or "[]")
        except ValueError:
            return False
        if not isinstance(data, list):
            return False
        try:
            _STATE_DIR.mkdir(parents=True, exist_ok=True)
            temporary = _MAIL_FILE.with_suffix(".tmp")
            temporary.write_text(
                json.dumps(data, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
            temporary.replace(_MAIL_FILE)
            return True
        except OSError:
            return False

    @Slot(result=str)
    def loadMailAccounts(self) -> str:
        """Return the saved mail accounts (``[]`` when missing)."""
        try:
            return _MAIL_ACCOUNTS_FILE.read_text(encoding="utf-8")
        except OSError:
            return "[]"

    @Slot(str, result=bool)
    def saveMailAccounts(self, payload: str) -> bool:
        """Persist the account list (credentials are never written to disk)."""
        try:
            data = json.loads(payload or "[]")
        except ValueError:
            return False
        if not isinstance(data, list):
            return False
        try:
            _STATE_DIR.mkdir(parents=True, exist_ok=True)
            temporary = _MAIL_ACCOUNTS_FILE.with_suffix(".tmp")
            temporary.write_text(
                json.dumps(data, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
            temporary.replace(_MAIL_ACCOUNTS_FILE)
            return True
        except OSError:
            return False

    @Slot(str, str, str)
    def fetchMailAccount(self, provider: str, address: str,
                         password: str) -> None:
        """Validate Gmail/Outlook IMAP credentials in a worker thread.

        The worker logs in with ``imaplib``, downloads the newest messages
        from INBOX and emits ``mailAccountResult``.  The UI thread never
        blocks on the network.
        """
        key = (provider or "").strip().lower()
        account = {
            "provider": key,
            "email": (address or "").strip(),
        }
        if key not in _MAIL_PROVIDERS:
            self.mailAccountResult.emit(
                json.dumps(account), False, "unknown-provider")
            return
        if not account["email"]:
            self.mailAccountResult.emit(
                json.dumps(account), False, "empty-email")
            return
        if not (password or "").strip():
            self.mailAccountResult.emit(
                json.dumps(account), False, "empty-password")
            return
        threading.Thread(
            target=self._mail_account_worker,
            args=(account, password),
            daemon=True,
        ).start()

    @staticmethod
    def _mail_error_text(exc: BaseException) -> str:
        parts: list[str] = []
        for argument in exc.args:
            if isinstance(argument, bytes):
                argument = argument.decode("utf-8", "replace")
            parts.append(str(argument))
        return " ".join(parts).strip() or exc.__class__.__name__

    @staticmethod
    def _decode_mail_header(value: object) -> str:
        if value is None:
            return ""
        try:
            return str(email.header.make_header(
                email.header.decode_header(str(value)))).strip()
        except (UnicodeError, ValueError):
            return str(value).strip()

    @staticmethod
    def _mail_date_label(value: object) -> str:
        raw = str(value or "").strip()
        if not raw:
            return ""
        try:
            stamp = email.utils.parsedate_to_datetime(raw).timestamp()
            return time.strftime("%d.%m %H:%M", time.localtime(stamp))
        except (TypeError, ValueError, OverflowError, OSError):
            return SystemLauncher._decode_mail_header(raw)

    @staticmethod
    def _mail_body_text(message: email.message.Message) -> str:
        plain = ""
        markup = ""
        for part in message.walk():
            if part.get_content_maintype() == "multipart":
                continue
            if str(part.get("Content-Disposition") or "").lower().startswith(
                    "attachment"):
                continue
            content_type = part.get_content_type()
            if content_type not in ("text/plain", "text/html"):
                continue
            try:
                payload = part.get_payload(decode=True)
                charset = part.get_content_charset() or "utf-8"
                text = payload.decode(charset, "replace") if payload else ""
            except (LookupError, UnicodeError, ValueError):
                continue
            if content_type == "text/plain" and not plain:
                plain = text
            elif content_type == "text/html" and not markup:
                markup = text
        if plain.strip():
            return plain.strip()[:8000]
        return SystemLauncher._clean_fdroid_text(markup)[:8000]

    def _mail_account_worker(self, account: dict[str, str],
                             password: str) -> None:
        provider = _MAIL_PROVIDERS[account["provider"]]
        address = account["email"]
        client: imaplib.IMAP4_SSL | None = None
        try:
            client = imaplib.IMAP4_SSL(
                str(provider["imapHost"]), int(provider["imapPort"]))
            client.login(address, password)
            client.select("INBOX", readonly=True)
            status, data = client.search(None, "ALL")
            if status != "OK":
                raise imaplib.IMAP4.error("cannot list the inbox")
            sequence = data[0].split() if data and data[0] else []
            records: list[dict[str, object]] = []
            for seq in reversed(sequence[-15:]):
                status, parts = client.fetch(seq, "(RFC822)")
                if status != "OK" or not parts:
                    continue
                raw = next((part[1] for part in parts
                            if isinstance(part, tuple) and len(part) > 1),
                           None)
                if not isinstance(raw, (bytes, bytearray)):
                    continue
                message = email.message_from_bytes(bytes(raw))
                body = self._mail_body_text(message)
                subject = self._decode_mail_header(message.get("Subject"))
                sender = self._decode_mail_header(message.get("From"))
                recipient = self._decode_mail_header(message.get("To"))
                message_id = (str(message.get("Message-ID") or "").strip()
                              or str(seq))
                records.append({
                    "id": f"imap:{address}:{message_id}",
                    "from": sender or address,
                    "to": recipient,
                    "subject": subject,
                    "preview": _WHITESPACE.sub(" ", body)[:180],
                    "body": body,
                    "date": self._mail_date_label(message.get("Date")),
                    "read": False,
                })
            account = dict(account)
            account["name"] = str(provider["name"])
            account["imapHost"] = str(provider["imapHost"])
            account["smtpHost"] = str(provider["smtpHost"])
            account["lastSync"] = time.strftime("%d.%m.%Y %H:%M")
            self.mailAccountResult.emit(
                json.dumps(account, ensure_ascii=False), True,
                json.dumps(records, ensure_ascii=False))
        except (imaplib.IMAP4.error, OSError, ValueError,
                UnicodeError) as exc:
            self.mailAccountResult.emit(
                json.dumps(account, ensure_ascii=False), False,
                self._mail_error_text(exc)[:500])
        except Exception as exc:  # pragma: no cover - defensive
            self.mailAccountResult.emit(
                json.dumps(account, ensure_ascii=False), False,
                self._mail_error_text(exc)[:500])
        finally:
            if client is not None:
                try:
                    client.logout()
                except (imaplib.IMAP4.error, OSError):
                    pass

    # ------------------------------------------------------------ weather
    @Slot(str, str)
    def requestWeatherByCity(self, city: str, language: str) -> None:
        """Geocode a city and fetch its forecast in a worker thread."""
        name = (city or "").strip()
        if not name:
            self.weatherError.emit("empty-city")
            return
        threading.Thread(
            target=self._weather_city_worker,
            args=(name, (language or "en").strip() or "en"),
            daemon=True,
        ).start()

    @Slot(float, float, str, str)
    def requestWeatherByCoords(self, latitude: float, longitude: float,
                               name: str, region: str) -> None:
        """Fetch a forecast for known coordinates in a worker thread."""
        threading.Thread(
            target=self._weather_coords_worker,
            args=(float(latitude), float(longitude), name or "", region or ""),
            daemon=True,
        ).start()

    @Slot(str, str)
    def searchCities(self, query: str, language: str) -> None:
        """Search Open-Meteo geocoding for matching cities."""
        text = (query or "").strip()
        if not text:
            self.citiesLoaded.emit('{"results": []}')
            return
        threading.Thread(
            target=self._cities_worker,
            args=(text, (language or "en").strip() or "en"),
            daemon=True,
        ).start()

    @Slot(str)
    def searchWeatherCity(self, query: str) -> None:
        """Search cities with the language fixed to Russian (Weather app)."""
        text = (query or "").strip()
        if not text:
            self.weatherCitiesFound.emit('{"results": []}')
            return
        threading.Thread(
            target=self._weather_cities_worker,
            args=(text,),
            daemon=True,
        ).start()

    @Slot()
    def detectWeatherLocation(self) -> None:
        """Detect the current city/coordinates from the public IP address."""
        threading.Thread(
            target=self._detect_location_worker,
            daemon=True,
        ).start()

    @staticmethod
    def _fetch_json(url: str) -> dict[str, object]:
        request = urllib.request.Request(
            url, headers={"User-Agent": _WEATHER_UA})
        with urllib.request.urlopen(request, timeout=30) as response:
            payload = json.loads(response.read().decode("utf-8"))
        if not isinstance(payload, dict):
            raise ValueError("unexpected weather response")
        return payload

    def _weather_city_worker(self, city: str, language: str) -> None:
        try:
            query = urllib.parse.urlencode({
                "name": city,
                "count": 1,
                "language": language.split("_")[0],
            })
            payload = self._fetch_json(f"{_GEOCODE_URL}?{query}")
            results = payload.get("results")
            if not isinstance(results, list) or not results:
                raise ValueError("city-not-found")
            result = results[0]
            if not isinstance(result, dict):
                raise ValueError("city-not-found")
            self._fetch_and_emit_weather(
                float(result.get("latitude") or 0),
                float(result.get("longitude") or 0),
                str(result.get("name") or city),
                str(result.get("admin1") or result.get("country") or ""),
            )
        except (urllib.error.URLError, OSError, ValueError,
                TypeError) as exc:
            self.weatherError.emit(str(exc) or exc.__class__.__name__)

    def _weather_coords_worker(self, latitude: float, longitude: float,
                               name: str, region: str) -> None:
        try:
            self._fetch_and_emit_weather(latitude, longitude, name, region)
        except (urllib.error.URLError, OSError, ValueError,
                TypeError) as exc:
            self.weatherError.emit(str(exc) or exc.__class__.__name__)

    def _fetch_and_emit_weather(self, latitude: float, longitude: float,
                                name: str, region: str) -> None:
        query = urllib.parse.urlencode({
            "latitude": latitude,
            "longitude": longitude,
            "current": ("temperature_2m,relative_humidity_2m,"
                        "apparent_temperature,weather_code,"
                        "wind_speed_10m,surface_pressure"),
            "daily": "weather_code,temperature_2m_max,temperature_2m_min",
            "timezone": "auto",
        })
        data = self._fetch_json(f"{_FORECAST_URL}?{query}")
        current = data.get("current")
        daily = data.get("daily")
        payload = {
            "name": name,
            "region": region,
            "latitude": latitude,
            "longitude": longitude,
            "current": current if isinstance(current, dict) else {},
            "daily": daily if isinstance(daily, dict) else {},
            "timezone": str(data.get("timezone") or ""),
        }
        self.weatherLoaded.emit(json.dumps(payload, ensure_ascii=False))

    def _cities_worker(self, query: str, language: str) -> None:
        try:
            params = urllib.parse.urlencode({
                "name": query,
                "count": 5,
                "language": language.split("_")[0],
            })
            payload = self._fetch_json(f"{_GEOCODE_URL}?{params}")
            results = payload.get("results")
            if not isinstance(results, list):
                results = []
            self.citiesLoaded.emit(json.dumps(
                {"results": results}, ensure_ascii=False))
        except (urllib.error.URLError, OSError, ValueError,
                TypeError) as exc:
            self.citiesError.emit(str(exc) or exc.__class__.__name__)

    def _weather_cities_worker(self, query: str) -> None:
        try:
            params = urllib.parse.urlencode({
                "name": query,
                "count": 6,
                "language": "ru",
            })
            payload = self._fetch_json(f"{_GEOCODE_URL}?{params}")
            results = payload.get("results")
            if not isinstance(results, list):
                results = []
            self.weatherCitiesFound.emit(json.dumps(
                {"results": results}, ensure_ascii=False))
        except (urllib.error.URLError, OSError, ValueError,
                TypeError) as exc:
            self.weatherError.emit(str(exc) or exc.__class__.__name__)

    def _detect_location_worker(self) -> None:
        try:
            request = urllib.request.Request(
                "http://ip-api.com/json/?fields=status,city,lat,lon",
                headers={"User-Agent": _WEATHER_UA},
            )
            with urllib.request.urlopen(request, timeout=20) as response:
                data = json.loads(response.read().decode("utf-8"))
            if not isinstance(data, dict) or data.get("status") != "success":
                raise ValueError("location-not-found")
            latitude = float(data.get("lat"))
            longitude = float(data.get("lon"))
            name = str(data.get("city") or "").strip() or "My location"
            region = str(data.get("regionName") or data.get("country") or "")
            self._save_weather_state(name, region, latitude, longitude)
            self.weatherLocationFound.emit(json.dumps({
                "name": name,
                "region": region,
                "latitude": latitude,
                "longitude": longitude,
            }, ensure_ascii=False))
            self._fetch_and_emit_weather(latitude, longitude, name, region)
        except (urllib.error.URLError, OSError, ValueError,
                TypeError) as exc:
            self.weatherError.emit(str(exc) or exc.__class__.__name__)

    def _save_weather_state(self, name: str, region: str,
                            latitude: float, longitude: float) -> None:
        """Merge the selected city/coordinates into state.json."""
        try:
            data = json.loads(self.loadState() or "{}")
        except ValueError:
            data = {}
        if not isinstance(data, dict):
            data = {}
        data.update({
            "weatherCity": name,
            "weatherRegion": region,
            "weatherLatitude": latitude,
            "weatherLongitude": longitude,
        })
        try:
            _STATE_DIR.mkdir(parents=True, exist_ok=True)
            temporary = _STATE_FILE.with_suffix(".tmp")
            temporary.write_text(
                json.dumps(data, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
            temporary.replace(_STATE_FILE)
        except OSError as exc:  # pragma: no cover - defensive
            print(f"systemLauncher: cannot save weather location: {exc}",
                  file=sys.stderr)

    # ---------------------------------------------------------------- launch
    @staticmethod
    def _clean_command(command: str) -> str:
        cleaned = _FIELD_CODES.sub("", command or "")
        return _WHITESPACE.sub(" ", cleaned).strip()

    @Slot(str)
    def launchCommand(self, cmd: str) -> None:
        """Start an arbitrary command detached from the shell."""
        command = self._clean_command(cmd)
        if not command:
            return

        if _SHELL_META.search(command):
            program, args = "sh", ["-c", command]
        else:
            try:
                parts = shlex.split(command)
            except ValueError:
                parts = []
            if parts:
                program, args = parts[0], parts[1:]
            else:
                program, args = "sh", ["-c", command]

        if not program:
            return

        try:
            started = QProcess.startDetached(program, args)
        except Exception as exc:  # pragma: no cover - defensive
            print(f"systemLauncher: cannot start {command!r}: {exc}",
                  file=sys.stderr)
            return
        if not started:
            print(f"systemLauncher: failed to start {command!r}",
                  file=sys.stderr)

    @Slot(str)
    def launchApp(self, appId: str) -> None:
        """Launch one of the shell's own native backends.

        Only the built-in Metro apps (handled in QML) and Waydroid packages
        installed through the Store can be started.  Desktop applications are
        deliberately no longer discovered or spawned.
        """
        app_id = (appId or "").strip()
        if not app_id:
            return
        if app_id.lower() == "waydroid":
            self.launchCommand("waydroid show-full-ui")

    @staticmethod
    def _terminal_command() -> str:
        for candidate in ("kitty", "alacritty", "konsole",
                          "xfce4-terminal", "gnome-terminal", "xterm"):
            if shutil.which(candidate):
                return candidate
        return "xterm"

    # ------------------------------------------------------------ terminal
    @Slot(str)
    def runTerminalCommand(self, cmd: str) -> None:
        """Run a command for the built-in terminal.

        ``cd`` and ``clear`` are handled in-process; everything else runs in
        a worker thread and streams its output back through ``terminalOutput``.
        """
        command = (cmd or "").strip()
        if not command:
            return

        lowered = command.lower()
        if lowered == "clear":
            # Form feed tells TerminalApp.qml to wipe the scrollback.
            self.terminalOutput.emit("\f", False)
            return

        if lowered == "cd" or lowered.startswith("cd "):
            self._change_directory(command[2:].strip())
            return

        threading.Thread(
            target=self._terminal_worker, args=(command,), daemon=True,
        ).start()

    def _change_directory(self, target: str) -> None:
        if not target or target == "~":
            path = os.path.expanduser("~")
        else:
            path = os.path.expanduser(os.path.expandvars(target))
            if not os.path.isabs(path):
                path = os.path.join(self._cwd, path)
        path = os.path.normpath(path)
        if os.path.isdir(path):
            self._cwd = path
        else:
            self.terminalOutput.emit(
                f"cd: no such file or directory: {target}\n", True)

    def _terminal_worker(self, command: str) -> None:
        try:
            process = subprocess.Popen(
                command,
                shell=True,
                cwd=self._cwd,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                bufsize=1,
            )
        except OSError as exc:
            self.terminalOutput.emit(f"{exc}\n", True)
            return

        output = process.stdout
        try:
            if output is not None:
                for line in output:
                    self.terminalOutput.emit(line, False)
            process.wait()
        except (OSError, ValueError) as exc:  # pragma: no cover - defensive
            self.terminalOutput.emit(f"{exc}\n", True)
        finally:
            if output is not None:
                try:
                    output.close()
                except OSError:
                    pass

    @Slot(result=str)
    def getTerminalPrompt(self) -> str:
        return "ventura@owp:~/owp$ "

    @Slot()
    def openExternalTerminal(self) -> None:
        """Open a native GUI terminal window in the current CWD."""
        candidates = ("kitty", "alacritty", "konsole", "xfce4-terminal",
                      "gnome-terminal", "xterm")
        for candidate in candidates:
            program = shutil.which(candidate)
            if not program:
                continue
            try:
                subprocess.Popen(
                    [program],
                    cwd=self._cwd,
                    start_new_session=True,
                )
            except OSError as exc:
                print(f"systemLauncher: cannot start {candidate!r}: {exc}",
                      file=sys.stderr)
                continue
            return
        print("systemLauncher: no GUI terminal found", file=sys.stderr)

    # ---------------------------------------------------------- waydroid
    @Slot(str, str, str)
    def installWaydroidApp(self, appId: str, packageName: str,
                           apkUrl: str) -> None:
        """Download an APK and install it into the Waydroid image."""
        app_id = (appId or packageName or "").strip()
        package = (packageName or "").strip()
        if not package:
            self.installFinished.emit(app_id, False, "missing-package")
            return
        if not shutil.which("waydroid"):
            self.installFinished.emit(app_id, False, "waydroid-missing")
            return
        thread = threading.Thread(
            target=self._install_worker,
            args=(app_id, package, (apkUrl or "").strip()),
            daemon=True,
        )
        thread.start()

    def _install_worker(self, app_id: str, package: str,
                        apk_url: str) -> None:
        target = _STORE_TMP / (re.sub(r"[^A-Za-z0-9_.-]", "_", package)
                               + ".apk")
        try:
            self.installProgress.emit(app_id, 0, "preparing")
            if not apk_url:
                apk_url = self._resolve_apk_url(package)
            if not apk_url:
                self.installFinished.emit(app_id, False, "no-apk")
                return

            _STORE_TMP.mkdir(parents=True, exist_ok=True)
            self.installProgress.emit(app_id, 0, "connecting")

            request = urllib.request.Request(
                apk_url, headers={"User-Agent": _USER_AGENT})
            with urllib.request.urlopen(request, timeout=90) as response:
                total = int(response.headers.get("Content-Length") or 0)
                downloaded = 0
                last_percent = -1
                with target.open("wb") as handle:
                    while True:
                        chunk = response.read(64 * 1024)
                        if not chunk:
                            break
                        handle.write(chunk)
                        downloaded += len(chunk)
                        if total > 0:
                            percent = min(95, int(downloaded * 95 / total))
                        else:
                            percent = 50
                        if percent != last_percent:
                            last_percent = percent
                            self.installProgress.emit(
                                app_id, percent, "downloading")

            self.installProgress.emit(app_id, 97, "installing")
            if not self._waydroid_session_running():
                self._start_waydroid_session()
            result = subprocess.run(
                ["waydroid", "app", "install", str(target)],
                capture_output=True, text=True, timeout=300,
            )
            if result.returncode != 0:
                detail = (result.stderr or result.stdout or "").strip()
                raise RuntimeError(detail or "waydroid app install failed")

            self.installProgress.emit(app_id, 100, "installed")
            self.installFinished.emit(app_id, True, package)
        except (urllib.error.URLError, OSError, ValueError,
                RuntimeError, subprocess.SubprocessError) as exc:
            message = str(exc).strip() or exc.__class__.__name__
            self.installFinished.emit(app_id, False, message[:500])
        finally:
            try:
                target.unlink()
            except OSError:
                pass

    @Slot(str)
    def launchWaydroidApp(self, packageName: str) -> None:
        """Launch an Android app as a native window (no Android launcher)."""
        package = (packageName or "").strip()
        if not package:
            return
        if not shutil.which("waydroid"):
            print("systemLauncher: waydroid is not installed", file=sys.stderr)
            return
        threading.Thread(
            target=self._launch_worker, args=(package,), daemon=True,
        ).start()

    def _launch_worker(self, package: str) -> None:
        # Multi-window mode makes Waydroid open every task in its own native
        # window instead of showing the LineageOS/AOSP desktop launcher.
        self._set_multi_window()
        if not self._waydroid_session_running():
            self._start_waydroid_session()
        if not self._waydroid_session_running():
            print("systemLauncher: Waydroid session did not start",
                  file=sys.stderr)
            return

        # Re-apply the property inside the running session as well.
        self._set_multi_window()
        self._apply_immersive_mode()
        try:
            subprocess.run(
                ["waydroid", "app", "launch", package],
                capture_output=True, text=True, timeout=60,
            )
        except (OSError, subprocess.SubprocessError) as exc:
            print(f"systemLauncher: cannot launch {package!r}: {exc}",
                  file=sys.stderr)

    @staticmethod
    def _set_multi_window() -> None:
        try:
            subprocess.run(
                ["waydroid", "prop", "set",
                 "persist.waydroid.multi_windows", "true"],
                capture_output=True, text=True, timeout=15,
            )
        except (OSError, subprocess.SubprocessError):
            pass

    @staticmethod
    def _waydroid_session_running() -> bool:
        try:
            result = subprocess.run(
                ["waydroid", "status"],
                capture_output=True, text=True, timeout=10,
            )
        except (OSError, subprocess.SubprocessError):
            return False
        output = (result.stdout + "\n" + result.stderr).lower()
        return bool(re.search(r"session\s*:\s*(running|active)", output))

    @staticmethod
    def _start_waydroid_session() -> None:
        try:
            subprocess.Popen(
                ["waydroid", "session", "start"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except OSError:
            return
        for _ in range(45):
            if SystemLauncher._waydroid_session_running():
                return
            time.sleep(1.0)

    @staticmethod
    def _apply_immersive_mode() -> None:
        # Hide Android system bars where the image supports it.  Both calls
        # are best-effort: older Waydroid builds simply ignore them.
        commands = [
            ["waydroid", "shell", "settings", "put", "global",
             "policy_control", "immersive.full=*"],
            ["waydroid", "shell", "wm", "overscan", "0,0,0,0"],
        ]
        for command in commands:
            try:
                subprocess.run(command, capture_output=True, text=True,
                               timeout=8)
            except (OSError, subprocess.SubprocessError):
                pass

    @Slot(result="QVariantList")
    def getInstalledWaydroidPackages(self) -> list[dict[str, str]]:
        """Return user-installed Waydroid packages (system apps filtered)."""
        if not shutil.which("waydroid"):
            return []
        try:
            result = subprocess.run(
                ["waydroid", "app", "list"],
                capture_output=True, text=True, timeout=20,
            )
        except (OSError, subprocess.SubprocessError):
            return []
        if result.returncode != 0:
            return []

        packages: list[dict[str, str]] = []
        seen: set[str] = set()
        for line in (result.stdout + "\n" + result.stderr).splitlines():
            match = _PACKAGE_LINE.match(line.strip())
            if not match:
                continue
            package = match.group(1)
            if package in seen or self._is_system_package(package):
                continue
            seen.add(package)
            label = (match.group(2) or "").strip() or package.rsplit(".", 1)[-1]
            packages.append({
                "id": f"waydroid:{package}",
                "appId": f"waydroid:{package}",
                "packageName": package,
                "name": label,
                "exec": package,
                "icon": "",
                "kind": "android",
            })
        packages.sort(key=lambda item: item["name"].casefold())
        return packages

    @staticmethod
    def _is_system_package(package: str) -> bool:
        lowered = package.casefold()
        return lowered == "android" or any(
            lowered.startswith(prefix) for prefix in _SYSTEM_PACKAGE_PREFIXES)

    # ----------------------------------------------------------- fdroid
    @Property("QVariantList", notify=catalogUpdated)
    def storeCatalog(self) -> list[dict[str, object]]:
        """Bindable catalogue for StoreApp.qml (same data as getStoreCatalog)."""
        return self.getStoreCatalog()

    @Slot(result="QVariantList")
    def getStoreCatalog(self) -> list[dict[str, object]]:
        """Return the F-Droid catalogue merged with the curated starter list."""
        stale = False
        with self._catalog_lock:
            if self._catalog_cache is None:
                index = self._fdroid_index or self._read_index_cache()
                self._catalog_cache = self._build_catalog(index)
                try:
                    age = time.time() - _FDROID_CACHE.stat().st_mtime
                except OSError:
                    age = _FDROID_CACHE_MAX_AGE + 1
                stale = age > _FDROID_CACHE_MAX_AGE
            catalog = list(self._catalog_cache)
        if stale:
            self._start_catalog_refresh()
        return catalog

    def _start_catalog_refresh(self) -> None:
        with self._catalog_lock:
            if self._catalog_refreshing:
                return
            self._catalog_refreshing = True
        threading.Thread(target=self._catalog_refresh_worker,
                         daemon=True).start()

    def _catalog_refresh_worker(self) -> None:
        try:
            index = self._fetch_fdroid_index()
            catalog = self._build_catalog(index)
            with self._catalog_lock:
                self._catalog_cache = catalog
            self.catalogUpdated.emit()
        except (urllib.error.URLError, OSError, ValueError) as exc:
            print(f"systemLauncher: F-Droid refresh failed: {exc}",
                  file=sys.stderr)
        finally:
            with self._catalog_lock:
                self._catalog_refreshing = False

    def _read_index_cache(self) -> dict[str, object] | None:
        try:
            payload = json.loads(_FDROID_CACHE.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return None
        if not isinstance(payload, dict):
            return None
        self._fdroid_index = payload
        return payload

    @staticmethod
    def _fetch_fdroid_index() -> dict[str, object]:
        request = urllib.request.Request(
            _FDROID_INDEX_URL, headers={"User-Agent": _USER_AGENT})
        with urllib.request.urlopen(request, timeout=120) as response:
            payload = json.loads(response.read().decode("utf-8"))
        if not isinstance(payload, dict):
            raise ValueError("unexpected F-Droid index format")
        try:
            _FDROID_CACHE.parent.mkdir(parents=True, exist_ok=True)
            temporary = _FDROID_CACHE.with_suffix(".tmp")
            temporary.write_text(json.dumps(payload), encoding="utf-8")
            temporary.replace(_FDROID_CACHE)
        except OSError:
            pass
        return payload

    def _build_catalog(
            self, index: dict[str, object] | None) -> list[dict[str, object]]:
        merged: dict[str, dict[str, object]] = {}
        if index:
            packages = index.get("packages")
            if not isinstance(packages, dict):
                packages = {}
            entries = index.get("apps")
            if not isinstance(entries, list):
                entries = []
            for entry in entries:
                if not isinstance(entry, dict):
                    continue
                record = self._record_from_fdroid(entry, packages)
                if record is not None:
                    merged[str(record["packageName"])] = record

        for starter in _STARTER_APPS:
            package = str(starter["packageName"])
            record = merged.get(package) or self._empty_record(package)
            record["appId"] = starter["appId"]
            record["name"] = starter["name"]
            record["developer"] = starter["developer"]
            record["summary"] = str(starter.get("summary")
                                    or starter["description"])
            record["description"] = starter["description"]
            record["category"] = starter["category"]
            record["featured"] = bool(starter.get("featured", False))
            if not record.get("version"):
                record["version"] = "latest"
            merged[package] = record

        ordered: list[dict[str, object]] = []
        for starter in _STARTER_APPS:
            record = merged.pop(str(starter["packageName"]), None)
            if record is not None:
                ordered.append(record)
        ordered.extend(sorted(merged.values(),
                              key=lambda item: str(item["name"]).casefold()))
        return ordered

    @staticmethod
    def _empty_record(package: str) -> dict[str, object]:
        return {
            "appId": package,
            "packageName": package,
            "name": package,
            "developer": "",
            "version": "",
            "description": "",
            "category": "other",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": False,
        }

    @staticmethod
    def _localized_fdroid_value(entry: dict[str, object],
                                key: str) -> str:
        localized = entry.get("localized")
        if isinstance(localized, dict):
            for code in ("ru", "en-US", "en"):
                values = localized.get(code)
                if isinstance(values, dict) and values.get(key):
                    return str(values[key])
        return str(entry.get(key) or "")

    @staticmethod
    def _clean_fdroid_text(value: object) -> str:
        """Strip HTML markup/entities and collapse whitespace."""
        text = _HTML_TAG.sub(" ", str(value or ""))
        text = html.unescape(text)
        return _WHITESPACE.sub(" ", text).strip()

    @staticmethod
    def _display_name(package: str, raw_name: object) -> str:
        """Return a human-readable app name, never a raw package id."""
        name = _WHITESPACE.sub(" ", str(raw_name or "")).strip()
        lowered = name.casefold()
        if (not name
                or lowered.startswith(("com.", "org.", "net."))):
            segment = package.rstrip(".").split(".")[-1]
            segment = re.sub(r"[-_]+", " ", segment).strip()
            if segment:
                name = segment[:1].upper() + segment[1:]
        return name or package

    def _record_from_fdroid(
            self, entry: dict[str, object],
            packages: dict[str, object]) -> dict[str, object] | None:
        package = str(entry.get("packageName") or "").strip()
        if not package:
            return None

        versions = packages.get(package)
        latest: dict[str, object] = {}
        if isinstance(versions, list) and versions:
            candidates = [item for item in versions if isinstance(item, dict)]
            if candidates:
                latest = max(
                    candidates,
                    key=lambda item: int(item.get("versionCode") or 0),
                )

        name = self._display_name(
            package, self._localized_fdroid_value(entry, "name"))
        summary = self._clean_fdroid_text(
            self._localized_fdroid_value(entry, "summary"))
        description = self._clean_fdroid_text(
            self._localized_fdroid_value(entry, "description"))
        if not description:
            description = summary
        if not summary:
            summary = description

        author = entry.get("authorName") or entry.get("author") or ""
        categories = entry.get("categories")
        category = "other"
        if isinstance(categories, list) and categories:
            category = str(categories[0]).lower()
        elif isinstance(categories, str) and categories:
            category = categories.split(",")[0].lower()

        apk_name = str(latest.get("apkName") or "")
        icon_name = str(entry.get("icon") or "")
        if icon_name.startswith("http"):
            icon = icon_name
        elif icon_name:
            icon = _FDROID_REPO + "icons-640/" + icon_name.lstrip("/")
        else:
            icon = ""

        return {
            "appId": package,
            "packageName": package,
            "name": name[:120],
            "developer": str(author)[:120],
            "version": str(latest.get("versionName")
                           or entry.get("suggestedVersionName") or ""),
            "description": description[:1800],
            "summary": summary[:300],
            "category": category,
            "size": int(latest.get("size") or 0),
            "apkUrl": (_FDROID_REPO + apk_name) if apk_name else "",
            "icon": icon,
            "featured": False,
        }

    def _resolve_apk_url(self, package: str) -> str:
        with self._catalog_lock:
            for record in self._catalog_cache or []:
                if record.get("packageName") == package and record.get("apkUrl"):
                    return str(record["apkUrl"])

        index = self._fdroid_index or self._read_index_cache()
        if index is None:
            try:
                index = self._fetch_fdroid_index()
                self._fdroid_index = index
            except (urllib.error.URLError, OSError, ValueError):
                return ""

        packages = index.get("packages")
        if not isinstance(packages, dict):
            packages = {}
        entries = index.get("apps")
        if not isinstance(entries, list):
            return ""
        for entry in entries:
            if isinstance(entry, dict) and entry.get("packageName") == package:
                record = self._record_from_fdroid(entry, packages)
                if record is not None:
                    return str(record.get("apkUrl") or "")
        return ""

    # Desktop application discovery was intentionally removed: the phone
    # shell only exposes its own Metro apps and Store-installed Waydroid apps.


def main() -> int:
    script_dir = Path(__file__).resolve().parent
    qml_file = script_dir / "qml" / "Main.qml"

    if not BINDING:
        message = ("No Qt Python bindings found. Install PySide6 or PyQt6 "
                   "(e.g. 'python3 -m pip install --user PySide6').")
        # Keep the prototype runnable on systems that only have the qml6
        # runtime; the QML screens fall back to AppStub in that case.
        if shutil.which("qml6"):
            print(f"warning: {message} Falling back to qml6.", file=sys.stderr)
            os.execvp("qml6", ["qml6", str(qml_file)])
        print(f"error: {message}", file=sys.stderr)
        return 1

    # QtWebEngine must be initialised before the QGuiApplication is created,
    # otherwise WebEngineView cannot render inside the in-phone browser.
    try:
        from PySide6.QtWebEngineQuick import QtWebEngineQuick  # type: ignore
        QtWebEngineQuick.initialize()
    except Exception:
        try:
            from PyQt6.QtWebEngineQuick import QtWebEngineQuick  # type: ignore
            QtWebEngineQuick.initialize()
        except Exception:
            pass

    app = QGuiApplication(sys.argv)
    app.setApplicationName("OWP")
    app.setApplicationDisplayName("OWP")

    launcher = SystemLauncher()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("systemLauncher", launcher)
    engine.load(QUrl.fromLocalFile(str(qml_file)))

    if not engine.rootObjects():
        print(f"error: failed to load {qml_file}", file=sys.stderr)
        return 1

    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
