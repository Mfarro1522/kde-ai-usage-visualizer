#pragma once

#include "provider.h"
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QTimer>

/// OpenCode — HTTP subscription usage (cookie or workspace id in settings).
class OpenCodeProvider : public Provider {
    Q_OBJECT
public:
    explicit OpenCodeProvider(QObject *parent = nullptr);

    void refresh() override;
    void recheckAvailability() override;
    void forceAbort() override;
    QString authHint() const override {
        return QStringLiteral("Cookie or workspace ID in Settings");
    }

private:
    void fail(const QString &msg);
    void fetchSubscription(const QString &workspaceId);
    QString cookie() const;
    QString workspaceId() const;

    QNetworkAccessManager m_nam;
    QNetworkReply *m_activeReply = nullptr;
    QTimer m_timeout;
    bool m_fetching = false;
};
