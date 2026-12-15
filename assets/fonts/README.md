# Fonts

`qml/Main.qml` registers every `*.ttf` file in this folder through
`FontLoader` before the OOBE wizard is created (see `qml/Theme.qml`).

Drop the Metro UI faces here to use them:

- `segoeui.ttf`  — Segoe UI (body text)
- `segoeuil.ttf` — Segoe UI Light (large screen titles)
- `segoeuib.ttf` — Segoe UI Bold

When the folder is empty, Qt falls back to the platform UI font and the
prototype still runs unchanged.
