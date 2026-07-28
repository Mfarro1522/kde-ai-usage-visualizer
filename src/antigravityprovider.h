#pragma once

#include "provider.h"
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QJsonObject>
#include <QTimer>

QT_BEGIN_NAMESPACE
class QProcess;
QT_END_NAMESPACE

/// Antigravity — local language_server / `agy` probe (no external auth).
///
/// SECURITY NOTE: this provider reads the CSRF token from `ps` output, which
/// is visible to all local users by default on Linux. On shared systems,
/// enable `hidepid=2` on `/proc` (e.g. `mount -o remount,hidepid=2 /proc`)
/// to prevent other users from reading the token.
class AntigravityProvider : public Provider {
    Q_OBJECT
public:
    explicit AntigravityProvider(QObject *parent = nullptr);

    void refresh() override;
    void recheckAvailability() override;
    void forceAbort() override;
    QString authHint() const override { return QStringLiteral("Local `agy` / Antigravity language server"); }

private:
    struct ProcessInfo {
        int pid = 0;
        int extensionPort = 0;
        QString csrfToken;
        QString commandLine;
    };

    void detectProcess();
    void findPorts(const ProcessInfo &info);
    void probePorts(const QList<int> &ports, const ProcessInfo &info);
    void tryPorts(const QList<int> &ports, int index, const QString &token);
    void fetchQuota(int port, const QString &token, const QList<int> &ports, int index);
    void fetchUserStatusFallback(int port, const QString &token,
                                 const QList<int> &ports, int index,
                                 const QJsonObject &meta);
    bool applyQuotaSummary(const QJsonObject &root);
    bool applyUserStatus(const QJsonObject &root);
    void fail(const QString &msg);
    ProcessInfo parseProcessLine(const QString &line);
    QList<int> parseLsofOutput(const QString &output);

    QNetworkAccessManager m_nam;
    QNetworkReply *m_activeReply = nullptr;
    QTimer m_timeout;
    QProcess *m_availProbe = nullptr;
    bool m_fetching = false;
};
