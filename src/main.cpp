#include "SystemLauncher.h"

#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>

#ifdef OWP_HAVE_WEBENGINE
#include <QtWebEngineQuick/QtWebEngineQuick>
#endif

#ifndef OWP_SOURCE_DIR
#define OWP_SOURCE_DIR "."
#endif

int main(int argc, char *argv[])
{
#ifdef OWP_HAVE_WEBENGINE
    // Must be called before QGuiApplication is constructed.
    QtWebEngineQuick::initialize();
#endif

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("OWP"));
    app.setApplicationDisplayName(QStringLiteral("OWP"));

    SystemLauncher launcher;
    QQmlApplicationEngine engine;
    engine.addImportPath(QStringLiteral(OWP_SOURCE_DIR "/qml"));
    engine.rootContext()->setContextProperty(QStringLiteral("systemLauncher"),
                                             &launcher);
    engine.load(QUrl::fromLocalFile(
        QStringLiteral(OWP_SOURCE_DIR "/qml/Main.qml")));

    if (engine.rootObjects().isEmpty())
        return 1;
    return app.exec();
}
