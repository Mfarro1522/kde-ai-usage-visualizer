#include "zaiprovider.h"

#include "util.h"
#include "securesettings.h"
#include "logging.h"

#include <QCoreApplication>
#include <QJsonObject>
#include <QJsonArray>

ZaiProvider::ZaiProvider(QObject *parent)
    : HttpProvider(QStringLiteral("Z.ai"), parent)
{
    m_accent = QColor("#E85A6A");
    recheckAvailability();
}

void ZaiProvider::recheckAvailability() {
    const bool ok = !apiKey().isEmpty();
    setAvailable(ok);
    if (!ok) {
        setState(ProviderState::Unavailable);
        setStatusMessage(tr("Add API key in Settings"));
    } else {
        setStatusMessage({});
    }
}

QString ZaiProvider::apiKey() const {
    return SecureSettings::value("zai_api_key");
}

QUrl ZaiProvider::requestUrl() const {
    return QUrl(QStringLiteral("https://api.z.ai/api/monitor/usage/quota/limit"));
}

QString ZaiProvider::authHeader() const {
    // Z.ai expects the raw API key as the Authorization header value,
    // without a "Bearer " prefix (confirmed via live curl test).
    return apiKey();
}

UsageSnapshot ZaiProvider::parseResponse(const QJsonDocument &doc) {
    UsageSnapshot snapshot;
    snapshot.timestamp = QDateTime::currentDateTime();

    QJsonObject root = doc.object();
    QJsonObject data = root.value("data").toObject();
    QJsonArray limits = data.value("limits").toArray();

    // TOKENS_LIMIT with (unit=3, number=5) = 5h window, (unit=6, number=1) = weekly
    for (const QJsonValue &v : limits) {
        QJsonObject item = v.toObject();
        QString type = item.value("type").toString();
        int unit = item.value("unit").toInt();
        int number = item.value("number").toInt();

        if (type != QLatin1String("TOKENS_LIMIT")) continue;
        bool is5h = (unit == 3 && number == 5);
        bool isWeekly = (unit == 6 && number == 1);
        if (!is5h && !isWeekly) continue;

        UsageLimit limit;
        limit.label = is5h ? QStringLiteral("5h") : QStringLiteral("Weekly");
        limit.unit = QStringLiteral("%");
        limit.total = 100.0;
        limit.used = item.value("percentage").toDouble();
        // Clamp to valid range
        if (limit.used < 0.0) limit.used = 0.0;
        if (limit.used > 100.0) limit.used = 100.0;

        qint64 resetMs = static_cast<qint64>(item.value("nextResetTime").toDouble());
        if (resetMs > 0)
            limit.resetDescription = formatResetFromSecs(
                (resetMs / 1000) - QDateTime::currentSecsSinceEpoch());

        snapshot.limits.append(limit);
    }

    qCDebug(aiUsage) << "ZaiProvider: parsed" << snapshot.limits.size() << "limits";
    return snapshot;
}