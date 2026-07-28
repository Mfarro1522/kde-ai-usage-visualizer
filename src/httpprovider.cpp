#include "httpprovider.h"

#include <QCoreApplication>
#include <QNetworkRequest>
#include <QNetworkProxy>
#include <QSettings>
#include <QJsonParseError>
#include <QDebug>

HttpProvider::HttpProvider(const QString &name, QObject *parent)
    : Provider(name, parent)
{
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, &HttpProvider::onTimeout);
    // Don't route credential-bearing requests through the system proxy.
    m_nam.setProxy(QNetworkProxy::NoProxy);
}

QString HttpProvider::authHeader() const {
    return QStringLiteral("Bearer ") + apiKey();
}

void HttpProvider::refresh() {
    if (m_fetching) return;
    recheckAvailability();
    const QString key = apiKey();
    if (key.isEmpty()) {
        qWarning() << name() << ": no API key configured, skipping";
        setStatusMessage(tr("Add API key in Settings"));
        setState(ProviderState::Unavailable);
        return;
    }

    m_fetching = true;
    if (m_reply) {
        m_reply->abort();
        m_reply->deleteLater();
        m_reply = nullptr;
    }

    QNetworkRequest req(requestUrl());
    // No Content-Type on a GET: there is no request body, and some servers
    // reject or misroute a GET that carries one.
    req.setRawHeader("Authorization", authHeader().toUtf8());
    req.setRawHeader("Accept-Language", "en-US,en");
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                     QNetworkRequest::ManualRedirectPolicy);

    setState(ProviderState::Loading);

    m_reply = m_nam.get(req);
    m_reply->setReadBufferSize(kMaxResponseSize);
    connect(m_reply, &QNetworkReply::finished, this, &HttpProvider::onReplyFinished);
    m_timeout.start(15000);
}

void HttpProvider::onReplyFinished() {
    if (!m_reply) return;
    m_timeout.stop();

    QNetworkReply::NetworkError err = m_reply->error();
    const QByteArray body = m_reply->readAll();

    if (err != QNetworkReply::NoError) {
        qWarning() << name() << ": HTTP error" << int(err);
        m_reply->deleteLater();
        m_reply = nullptr;
        fail();
        return;
    }

    QJsonParseError parseError;
    QJsonDocument doc = QJsonDocument::fromJson(body, &parseError);
    if (parseError.error != QJsonParseError::NoError) {
        qWarning() << name() << ": JSON parse error:" << parseError.errorString();
        m_reply->deleteLater();
        m_reply = nullptr;
        fail();
        return;
    }

    m_reply->deleteLater();
    m_reply = nullptr;

    UsageSnapshot snapshot = parseResponse(doc);
    if (snapshot.limits.isEmpty()) {
        qWarning() << name() << ": parseResponse returned no limits";
        fail();
        return;
    }
    if (!snapshot.timestamp.isValid())
        snapshot.timestamp = QDateTime::currentDateTime();

    setSnapshot(snapshot);
    m_fetching = false;
}

void HttpProvider::onTimeout() {
    if (m_reply) {
        qWarning() << name() << ": request timed out";
        m_reply->abort();
    }
    fail();
}

void HttpProvider::fail() {
    setStatusMessage(tr("Error fetching usage"));
    setState(ProviderState::Error);
    m_fetching = false;
}

void HttpProvider::forceAbort() {
    Provider::forceAbort();
    m_timeout.stop();
    if (m_reply) {
        m_reply->abort();   // triggers onReplyFinished() with an error
        m_reply->deleteLater();
        m_reply = nullptr;
    }
    m_fetching = false;
    setStatusMessage(tr("Request aborted (stuck after suspend)"));
    setState(ProviderState::Error);
}