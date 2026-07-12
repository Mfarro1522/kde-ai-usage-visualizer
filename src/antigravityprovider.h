#pragma once

#include "provider.h"
#include <QNetworkAccessManager>
#include <QNetworkReply>

/// Antigravity — local language_server probe (no external auth).
class AntigravityProvider : public Provider {
    Q_OBJECT
public:
    explicit AntigravityProvider(QObject *parent = nullptr);

    void refresh() override;
    void recheckAvailability() override;
    QString authHint() const override { return QStringLiteral("Reads local Antigravity language server"); }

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
    void fetchUserStatus(int port, const QString &token);
    void fail(const QString &msg);
    ProcessInfo parseProcessLine(const QString &line);
    QList<int> parseLsofOutput(const QString &output);

    QNetworkAccessManager m_nam;
    bool m_fetching = false;
};
