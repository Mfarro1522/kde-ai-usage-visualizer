#include "opencodeprovider.h"
#include "util.h"

#include "securesettings.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QRegularExpression>
#include <QDebug>
#include <QDir>
#include <QNetworkProxy>

// Server function IDs from CodexBar docs (may rotate — degrade gracefully).
// These are PUBLIC function identifiers, NOT secrets — they identify which
// server-side function to invoke, equivalent to an API endpoint path.
static const char *kFnWorkspaces = "def39973159c7f0483d8793a822b8dbb10d067e12c65455fcb4608459ba0234f";
static const char *kFnSubscription = "7abeebee372f304e050aaaf92be863f4a86490e382f8c79db68fd94040d691b4";

OpenCodeProvider::OpenCodeProvider(QObject *parent)
    : Provider(QStringLiteral("OpenCode"), parent)
{
    m_accent = QColor("#3B82F6");
    // Don't route credential-bearing requests through the system proxy.
    m_nam.setProxy(QNetworkProxy::NoProxy);

    // 15 s hard cap: a workspace lookup followed by a subscription fetch can
    // otherwise hang on a half-open socket until the 60 s suspend-watchdog.
    m_timeout.setSingleShot(true);
    m_timeout.setInterval(15000);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        qWarning() << "OpenCodeProvider: request timed out";
        if (m_activeReply) {
            m_activeReply->disconnect(this);
            m_activeReply->abort();
            m_activeReply->deleteLater();
            m_activeReply = nullptr;
        }
        fail(QStringLiteral("OpenCode request timed out"));
    });

    recheckAvailability();
}

QString OpenCodeProvider::cookie() const {
    return SecureSettings::value(QStringLiteral("opencode_cookie"));
}

QString OpenCodeProvider::workspaceId() const {
    return SecureSettings::value(QStringLiteral("opencode_workspace_id"));
}

void OpenCodeProvider::recheckAvailability() {
    const bool hasCookie = !cookie().isEmpty();
    const bool hasWs = !workspaceId().isEmpty();
    const QString db = QDir::homePath() + QStringLiteral("/.local/share/opencode/opencode.db");
    const bool hasDb = fileExists(db);
    setAvailable(hasCookie || hasWs || hasDb);
    if (!isAvailable()) {
        setState(ProviderState::Unavailable);
        setStatusMessage(QStringLiteral("Add cookie or workspace ID in Settings"));
    } else if (hasCookie || hasWs) {
        setStatusMessage(QStringLiteral("Configured"));
    } else {
        setStatusMessage(QStringLiteral("Local opencode.db found"));
    }
}

void OpenCodeProvider::refresh() {
    if (m_fetching) return;
    recheckAvailability();
    if (!isAvailable()) {
        setState(ProviderState::Unavailable);
        return;
    }

    m_fetching = true;
    setState(ProviderState::Loading);
    m_timeout.start();

    // Prefer HTTP if cookie present
    if (!cookie().isEmpty()) {
        QString ws = workspaceId();
        if (!ws.isEmpty()) {
            fetchSubscription(ws);
            return;
        }
        // Lookup workspaces
        QNetworkRequest req(QUrl(QStringLiteral("https://opencode.ai/_server")));
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        req.setRawHeader("Cookie", cookie().toUtf8());
        req.setRawHeader("Accept", "application/json, text/javascript, */*");
        req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                       QNetworkRequest::ManualRedirectPolicy);
        // SolidStart-style server functions vary; try a simple form
        QByteArray payload = QJsonDocument(QJsonObject{
            {QStringLiteral("functionId"), QString::fromUtf8(kFnWorkspaces)}}).toJson();

        QNetworkReply *reply = m_nam.post(req, payload);
        m_activeReply = reply;
        connect(reply, &QNetworkReply::finished, this, [this, reply]() {
            reply->deleteLater();
            if (m_activeReply == reply)
                m_activeReply = nullptr;
            if (reply->error() != QNetworkReply::NoError) {
                // Fall through to local db
                m_timeout.stop();
                m_fetching = false;
                // try local
                const QString db = QDir::homePath() + QStringLiteral("/.local/share/opencode/opencode.db");
                if (fileExists(db)) {
                    setStatusMessage(QStringLiteral("Web failed — set workspace ID manually"));
                    setState(ProviderState::Error);
                } else {
                    fail(QStringLiteral("OpenCode web request failed (error %1)").arg(int(reply->error())));
                }
                return;
            }
            const QByteArray body = reply->readAll();
            // Try to find wrk_… workspace id
            static QRegularExpression wrkRx(QStringLiteral(R"(wrk_[A-Za-z0-9]+)"));
            auto m = wrkRx.match(QString::fromUtf8(body));
            if (!m.hasMatch()) {
                fail(QStringLiteral("Could not parse workspace id — set it in Settings"));
                return;
            }
            fetchSubscription(m.captured(0));
        });
        return;
    }

    // Local SQLite fallback — best effort placeholder if schema unknown
    const QString dbPath = QDir::homePath() + QStringLiteral("/.local/share/opencode/opencode.db");
    if (fileExists(dbPath)) {
        // Without known schema we surface a soft status rather than fake numbers
        setStatusMessage(QStringLiteral("Local DB found — add web cookie for live quota"));
        setState(ProviderState::Unavailable);
        m_timeout.stop();
        m_fetching = false;
        return;
    }

    fail(QStringLiteral("No OpenCode credentials"));
}

void OpenCodeProvider::fetchSubscription(const QString &workspaceId) {
    QNetworkRequest req(QUrl(QStringLiteral("https://opencode.ai/_server")));
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    if (!cookie().isEmpty())
        req.setRawHeader("Cookie", cookie().toUtf8());
    req.setRawHeader("Accept", "application/json, text/javascript, */*");
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                       QNetworkRequest::ManualRedirectPolicy);

    QJsonObject payload{
        {QStringLiteral("functionId"), QString::fromUtf8(kFnSubscription)},
        {QStringLiteral("workspaceId"), workspaceId},
    };

    QNetworkReply *reply = m_nam.post(req, QJsonDocument(payload).toJson());
    m_activeReply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        if (m_activeReply == reply)
            m_activeReply = nullptr;
        m_timeout.stop();
        m_fetching = false;
        if (reply->error() != QNetworkReply::NoError) {
            fail(QStringLiteral("subscription.get failed (error %1)").arg(int(reply->error())));
            return;
        }
        const QString text = QString::fromUtf8(reply->readAll());

        // Parse rollingUsage / weeklyUsage via regex (responses may be JS-serialized)
        auto grab = [&](const QString &prefix) -> QPair<double, qint64> {
            QRegularExpression rx(
                prefix + QStringLiteral(R"([^{]{0,40}usagePercent["\s:]+([0-9.]+)[^}]{0,80}resetInSec["\s:]+(\d+))"),
                QRegularExpression::CaseInsensitiveOption);
            auto m = rx.match(text);
            if (!m.hasMatch()) {
                // try JSON object path
                QJsonParseError err;
                QJsonDocument doc = QJsonDocument::fromJson(text.toUtf8(), &err);
                if (err.error == QJsonParseError::NoError && doc.isObject()) {
                    QJsonObject o = doc.object();
                    QJsonObject u = o.value(prefix).toObject();
                    if (u.isEmpty() && o.contains(QStringLiteral("subscription")))
                        u = o.value(QStringLiteral("subscription")).toObject().value(prefix).toObject();
                    if (!u.isEmpty())
                        return {u.value(QStringLiteral("usagePercent")).toDouble(),
                                qint64(u.value(QStringLiteral("resetInSec")).toDouble())};
                }
                return {-1, 0};
            }
            return {m.captured(1).toDouble(), m.captured(2).toLongLong()};
        };

        auto rolling = grab(QStringLiteral("rollingUsage"));
        auto weekly = grab(QStringLiteral("weeklyUsage"));

        UsageSnapshot snap;
        snap.timestamp = QDateTime::currentDateTime();
        if (rolling.first >= 0) {
            UsageLimit lim;
            lim.label = QStringLiteral("5h");
            lim.total = 100.0;
            lim.unit = QStringLiteral("%");
            lim.used = rolling.first;
            lim.resetDescription = formatResetFromSecs(rolling.second);
            snap.limits.append(lim);
        }
        if (weekly.first >= 0) {
            UsageLimit lim;
            lim.label = QStringLiteral("Weekly");
            lim.total = 100.0;
            lim.unit = QStringLiteral("%");
            lim.used = weekly.first;
            lim.resetDescription = formatResetFromSecs(weekly.second);
            snap.limits.append(lim);
        }

        if (snap.limits.isEmpty()) {
            fail(QStringLiteral("Could not parse OpenCode usage — cookie may be stale"));
            return;
        }
        setSnapshot(snap);
    });
}

void OpenCodeProvider::fail(const QString &msg) {
    m_timeout.stop();
    qWarning() << "OpenCodeProvider:" << msg;
    setStatusMessage(msg);
    setState(ProviderState::Error);
    m_fetching = false;
}

void OpenCodeProvider::forceAbort() {
    Provider::forceAbort();
    m_timeout.stop();
    if (m_activeReply) {
        m_activeReply->abort();
        m_activeReply->deleteLater();
        m_activeReply = nullptr;
    }
    m_fetching = false;
    setStatusMessage(QStringLiteral("OpenCode request aborted (stuck after suspend)"));
    setState(ProviderState::Error);
}
