#pragma once

#include "provider.h"
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QTimer>
#include <QJsonDocument>
#include <QUrl>

/// Base class for providers that fetch usage over HTTP.
/// Subclasses implement apiKey() + requestUrl() + authHeader() + parseResponse().
class HttpProvider : public Provider {
    Q_OBJECT
public:
    explicit HttpProvider(const QString &name, QObject *parent = nullptr);
    ~HttpProvider() override = default;

    void refresh() override;
    void forceAbort() override;

protected:
    virtual QString apiKey() const = 0;
    virtual QUrl requestUrl() const = 0;
    /// Full value for the Authorization header. Default: "Bearer " + apiKey().
    virtual QString authHeader() const;
    /// Parse the successful JSON body into a UsageSnapshot.
    virtual UsageSnapshot parseResponse(const QJsonDocument &doc) = 0;

private slots:
    void onReplyFinished();
    void onTimeout();

private:
    QNetworkAccessManager m_nam;
    QNetworkReply *m_reply = nullptr;
    QTimer m_timeout;
    bool m_fetching = false;
    void fail();

    static constexpr qint64 kMaxResponseSize = 1024 * 1024; // 1 MiB
};