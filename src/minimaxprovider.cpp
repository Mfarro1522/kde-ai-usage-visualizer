#include "minimaxprovider.h"

#include "securesettings.h"
#include "logging.h"

#include <QJsonObject>
#include <QJsonArray>

MiniMaxProvider::MiniMaxProvider(QObject *parent)
    : HttpProvider(QStringLiteral("MiniMax"), parent)
{
    m_accent = QColor("#FF6E33");
    recheckAvailability();
}

void MiniMaxProvider::recheckAvailability() {
    const bool ok = !apiKey().isEmpty();
    setAvailable(ok);
    if (!ok) {
        setState(ProviderState::Unavailable);
        setStatusMessage(QStringLiteral("Add API key in Settings"));
    } else {
        setStatusMessage({});
    }
}

QString MiniMaxProvider::apiKey() const {
    return SecureSettings::value("minimax_api_key");
}

QUrl MiniMaxProvider::requestUrl() const {
    return QUrl(QStringLiteral("https://api.minimax.io/v1/token_plan/remains"));
}

UsageSnapshot MiniMaxProvider::parseResponse(const QJsonDocument &doc) {
    UsageSnapshot snapshot;
    snapshot.timestamp = QDateTime::currentDateTime();

    QJsonObject root = doc.object();
    QJsonArray models = root.value("model_remains").toArray();

    // The coding-plan model is named "general" (confirmed via live API).
    QJsonObject codingModel;
    for (const QJsonValue &v : models) {
        QJsonObject m = v.toObject();
        if (m.value("model_name").toString() == QLatin1String("general")) {
            codingModel = m;
            break;
        }
    }
    if (codingModel.isEmpty() && !models.isEmpty())
        codingModel = models.first().toObject();

    if (codingModel.isEmpty()) {
        qWarning() << "MiniMaxProvider: no model_remains in response";
        return snapshot;
    }

    auto formatReset = [](qint64 endEpochMs) {
        qint64 secsLeft = (endEpochMs / 1000) - QDateTime::currentSecsSinceEpoch();
        if (secsLeft <= 0) return QStringLiteral("Resets soon");
        int days = secsLeft / 86400;
        int hours = (secsLeft % 86400) / 3600;
        int mins = (secsLeft % 3600) / 60;
        if (days > 0) return QStringLiteral("Resets in %1d %2h").arg(days).arg(hours);
        if (hours > 0) return QStringLiteral("Resets in %1h %2m").arg(hours).arg(mins);
        return QStringLiteral("Resets in %1m").arg(mins);
    };

    auto buildLimit = [&](const QString &label, const char *remainingKey,
                          const char *statusKey, const char *endKey) {
        UsageLimit limit;
        limit.label = label;
        limit.total = 100.0;
        limit.unit = QStringLiteral("%");

        int status = codingModel.value(statusKey).toInt();
        if (status == 3) {
            limit.used = 0.0;
            limit.unit = QStringLiteral("unlimited");
            limit.resetDescription = QStringLiteral("Unlimited");
            return limit;
        }
        double remaining = codingModel.value(remainingKey).toDouble();
        limit.used = 100.0 - remaining;
        // Clamp to valid range
        if (limit.used < 0.0) limit.used = 0.0;
        if (limit.used > 100.0) limit.used = 100.0;

        qint64 endMs = static_cast<qint64>(codingModel.value(endKey).toDouble());
        if (endMs > 0) limit.resetDescription = formatReset(endMs);
        return limit;
    };

    snapshot.limits.append(buildLimit(QStringLiteral("5h"),
        "current_interval_remaining_percent", "current_interval_status", "end_time"));
    snapshot.limits.append(buildLimit(QStringLiteral("Weekly"),
        "current_weekly_remaining_percent", "current_weekly_status", "weekly_end_time"));

    qCDebug(aiUsage) << "MiniMaxProvider: parsed" << snapshot.limits.size() << "limits";
    return snapshot;
}