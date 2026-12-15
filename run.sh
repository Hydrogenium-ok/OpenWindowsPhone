#!/usr/bin/env bash
#
# OWP Setup — launcher for the OOBE prototype (Qt 6 / QML).
#
#   ./run.sh            run a syntax check (if qmllint is installed) and start
#   ./run.sh --no-lint  skip the qmllint check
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

if [ "${1:-}" != "--no-lint" ] && [ "${SKIP_LINT:-0}" != "1" ]; then
    QMLLINT="$(find_qmllint || true)"
    if [ -n "${QMLLINT:-}" ]; then
        echo "==> qmllint: checking QML syntax"
        if ! "$QMLLINT" -I qml qml/*.qml; then
            echo "==> qmllint reported problems (continuing anyway)"
        fi
    else
        echo "==> qmllint not found, skipping syntax check"
    fi
fi

# Build and run the native C/C++/Qt6 backend.  main.py stays in the tree as
# a fallback for systems without a C++ toolchain or Qt6 development files.
if command -v cmake >/dev/null 2>&1; then
    echo "==> cmake: building native OWP shell"
    if cmake -B build -DCMAKE_BUILD_TYPE=Release \
            && cmake --build build -j"$(nproc)"; then
        if [ -x ./build/owp-shell ]; then
            if [ "${1:-}" = "--no-lint" ]; then
                shift
            fi
            exec ./build/owp-shell "$@"
        fi
    fi
    echo "==> native build failed, falling back to main.py" >&2
fi

exec python3 /home/ventura/owp/main.py

