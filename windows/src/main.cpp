// KDE AI Usage Visualizer — Windows tray application.

#include "app.h"
#include "trayicon.h"

#include <QApplication>
#include <QDir>
#include <QLocalServer>
#include <QLocalSocket>
#include <QMessageBox>
#include <QStandardPaths>

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    QApplication::setApplicationName(QStringLiteral("kde-ai-usage-visualizer"));
    QApplication::setApplicationDisplayName(QStringLiteral("KDE AI Usage Visualizer"));
    QApplication::setApplicationVersion(QStringLiteral(AIUSAGE_VERSION_STRING));
    QApplication::setWindowIcon(QIcon(QStringLiteral(":/windows/src/aiusage.ico")));
    QApplication::setQuitOnLastWindowClosed(false);

    // The CLIs we spawn inherit it; plasmashell also runs from $HOME.
    QDir::setCurrent(QDir::homePath());

    // Single instance: starting it again opens the popup of the running one, and
    // --quit closes it (used by the install and uninstall scripts).
    const bool quit = QApplication::arguments().contains(QStringLiteral("--quit"));
    const QString serverName = QStringLiteral("io.github.mfarro1522.aiusage.")
                             + qEnvironmentVariable("USERNAME");
    QLocalSocket probe;
    probe.connectToServer(serverName);
    if (probe.waitForConnected(300)) {
        probe.write(quit ? "quit" : "show");
        probe.waitForBytesWritten(1000);
        return 0;
    }
    if (quit)
        return 0;
    QLocalServer server;
    server.setSocketOptions(QLocalServer::UserAccessOption);
    server.listen(serverName);

    App ui(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
           + QStringLiteral("/aiusage/settings.ini"));
    if (!ui.load()) {
        // A GUI program has no console, so failing silently would look like
        // nothing happened. QT_FORCE_STDERR_LOGGING=1 shows the QML errors.
        QMessageBox::critical(nullptr, QApplication::applicationDisplayName(),
                              QObject::tr("The interface could not be loaded. Please reinstall the app."));
        return 1;
    }
    QObject::connect(&server, &QLocalServer::newConnection, &ui.tray(), [&]() {
        while (QLocalSocket *peer = server.nextPendingConnection()) {
            QObject::connect(peer, &QLocalSocket::disconnected, &ui.tray(), [&ui, peer]() {
                if (peer->readAll() == "quit")
                    QApplication::quit();
                else
                    emit ui.tray().toggleRequested();
                peer->deleteLater();
            });
        }
    });
    ui.tray().show();

    return QApplication::exec();
}
