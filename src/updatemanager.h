#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QString>
#include <QTimer>

/// In-app updates, exposed to QML as the `UpdateManager` singleton.
///
/// It asks GitHub once a day which release is the latest and, when the user
/// presses the button (UpdateBanner.qml, UpdateRow.qml), runs the same installer
/// that the curl command uses. Nothing is ever installed without that click.
///
/// The installer closes and restarts the host (plasmashell or the tray app), so on
/// success this object simply stops existing. Only a failure is reported back.
class UpdateManager : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString currentVersion READ currentVersion CONSTANT)
    /// Latest published version, or empty before the first successful check.
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY changed)
    Q_PROPERTY(bool available READ isAvailable NOTIFY changed)
    /// False for system-wide and source installs: QML then links to releasesUrl.
    Q_PROPERTY(bool canInstall READ canInstall CONSTANT)
    Q_PROPERTY(State state READ state NOTIFY changed)
    Q_PROPERTY(QString releasesUrl READ releasesUrl CONSTANT)
public:
    enum State { Idle, Checking, UpToDate, CheckFailed, Installing, InstallFailed };
    Q_ENUM(State)

    explicit UpdateManager(QObject *parent = nullptr);

    QString currentVersion() const;
    QString latestVersion() const { return m_latest; }
    bool isAvailable() const;
    bool canInstall() const;
    State state() const { return m_state; }
    QString releasesUrl() const;

    /// Begin the daily checks. Safe to call more than once.
    Q_INVOKABLE void start();
    Q_INVOKABLE void check();
    Q_INVOKABLE void install();

signals:
    void changed();

private:
    void checkIfDue();
    void setState(State state);

    QNetworkAccessManager m_network;
    QTimer m_timer;
    qint64 m_lastCheckMs = 0;
    QString m_latest;
    State m_state = Idle;
};
