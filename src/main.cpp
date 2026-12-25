#include "SystemLauncher.h"
#include "owpfetch.h"

#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>

#include <cstdio>
#include <cstring>

#ifdef OWP_HAVE_WEBENGINE
#include <QtWebEngineQuick/QtWebEngineQuick>
#endif

#ifndef OWP_SOURCE_DIR
#define OWP_SOURCE_DIR "."
#endif

int main(int argc, char *argv[])
{
    const char *argv0 = (argc > 0 && argv[0]) ? argv[0] : "";
    const char *base = std::strrchr(argv0, '/');
    base = base ? (base + 1) : argv0;
    const bool invoked_as_fetch =
            (std::strcmp(base, "owpfetch") == 0
             || std::strcmp(base, "owp-fetch") == 0);

    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--fetch") == 0
                || std::strcmp(argv[i], "--owpfetch") == 0) {
            owp_fetch_print(stdout);
            return 0;
        }
    }
    if (invoked_as_fetch) {
        owp_fetch_print(stdout);
        return 0;
    }

#ifdef OWP_HAVE_WEBENGINE
    // Must be called before QGuiApplication is constructed.
    QtWebEngineQuick::initialize();
#endif

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("OWP"));
    app.setApplicationDisplayName(QStringLiteral("OWP"));

    SystemLauncher launcher;
    QQmlApplicationEngine engine;
    QString dataDir = qEnvironmentVariable("OWP_DATA_DIR");
    if (dataDir.isEmpty() || !QFileInfo::exists(dataDir + QStringLiteral("/qml/Main.qml"))) {
        const QStringList candidates = {
            QStringLiteral("/usr/share/owp"),
            QStringLiteral("/usr/local/share/owp"),
            QStringLiteral(OWP_SOURCE_DIR)
        };
        for (const QString &cand : candidates) {
            if (QFileInfo::exists(cand + QStringLiteral("/qml/Main.qml"))) {
                dataDir = cand;
                break;
            }
        }
    }
    engine.addImportPath(dataDir + QStringLiteral("/qml"));
    engine.rootContext()->setContextProperty(QStringLiteral("systemLauncher"),
                                             &launcher);
    engine.load(QUrl::fromLocalFile(dataDir + QStringLiteral("/qml/Main.qml")));

    if (engine.rootObjects().isEmpty())
        return 1;
    return app.exec();
}
