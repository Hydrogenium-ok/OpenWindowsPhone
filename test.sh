#!/usr/bin/env bash
#
# OWP Setup — end-to-end QML tests (QtTest / qmltestrunner).
#
#   ./test.sh              run the whole suite
#   ./test.sh -functions   list the test functions
#
# The suite drives the real pages with synthetic mouse clicks: language
# selection, the Wi-Fi "skip" dialog, the on-screen keyboard, the accent
# picker, the completion screen and "Restart OOBE".
#
set -u
cd "$(dirname "$0")"

find_runner() {
    if command -v qmltestrunner >/dev/null 2>&1; then
        command -v qmltestrunner
        return 0
    fi
    if command -v qmltestrunner6 >/dev/null 2>&1; then
        command -v qmltestrunner6
        return 0
    fi
    for candidate in /usr/lib/qt6/bin/qmltestrunner \
                     /usr/lib/x86_64-linux-gnu/qt6/bin/qmltestrunner \
                     /usr/lib64/qt6/bin/qmltestrunner; do
        if [ -x "$candidate" ]; then
            echo "$candidate"
            return 0
        fi
    done
    return 1
}

RUNNER="$(find_runner || true)"

if [ -z "${RUNNER:-}" ]; then
    echo "qmltestrunner not found — cannot run the tests" >&2
    exit 1
fi

echo "==> using $RUNNER"
# offscreen: the tests need a window but not a visible display
QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}" "$RUNNER" -input qml/tests "$@"
