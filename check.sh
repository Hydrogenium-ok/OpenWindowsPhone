#!/usr/bin/env bash
#
# OWP Setup — QML syntax check with qmllint (if it is installed).
#
set -u
cd "$(dirname "$0")"

find_qmllint() {
    if command -v qmllint >/dev/null 2>&1; then
        command -v qmllint
        return 0
    fi
    if command -v qmllint6 >/dev/null 2>&1; then
        command -v qmllint6
        return 0
    fi
    for candidate in /usr/lib/qt6/bin/qmllint \
                     /usr/lib/x86_64-linux-gnu/qt6/bin/qmllint \
                     /usr/lib64/qt6/bin/qmllint; do
        if [ -x "$candidate" ]; then
            echo "$candidate"
            return 0
        fi
    done
    return 1
}

QMLLINT="$(find_qmllint || true)"

if [ -z "${QMLLINT:-}" ]; then
    echo "qmllint not found — nothing to check"
    exit 0
fi

echo "==> using $QMLLINT"
"$QMLLINT" -i qml/qmldir qml/*.qml qml/components/*.qml qml/tests/*.qml
status=$?

if [ "$status" -eq 0 ]; then
    echo "==> OK: no QML syntax errors found (non-fatal warnings may remain)"
else
    echo "==> FAILED: qmllint reported problems" >&2
fi
exit "$status"
