#include "quoparsers.h"
#include "util.h"

#include <QJsonArray>
#include <QJsonValue>
#include <QJsonParseError>
#include <QRegularExpression>
#include <QPair>

namespace QuoParsers {

// ── Codex ──────────────────────────────────────────────────────────────────
// Mirrors the lambda `parseWin` + primary/secondary assembly that lived inline
// in CodexProvider::handleLine(). `result` is the top-level "result" object.

namespace {

UsageLimit parseCodexWindow(const QString &fallbackLabel, const QJsonObject &win) {
    UsageLimit lim;
    const qint64 durationMins =
        qint64(win.value(QStringLiteral("windowDurationMins")).toDouble(
            win.value(QStringLiteral("window_duration_mins")).toDouble()));
    if (durationMins == 300)
        lim.label = QStringLiteral("Session");
    else if (durationMins == 10080)
        lim.label = QStringLiteral("Weekly");
    else if (durationMins > 0 && durationMins % 60 == 0)
        lim.label = QStringLiteral("%1h").arg(durationMins / 60);
    else
        lim.label = fallbackLabel;

    lim.total = 100.0;
    lim.unit = QStringLiteral("%");
    if (win.isEmpty()) return lim;
    lim.used = win.value(QStringLiteral("usedPercent")).toDouble(
        win.value(QStringLiteral("used_percent")).toDouble());
    lim.resetDescription = win.value(QStringLiteral("resetDescription")).toString(
        win.value(QStringLiteral("reset_description")).toString());
    if (lim.resetDescription.isEmpty()) {
        const qint64 resetsAt =
            qint64(win.value(QStringLiteral("resetsAt")).toDouble(
                win.value(QStringLiteral("resets_at")).toDouble()));
        if (resetsAt > 0) {
            lim.resetDescription = formatResetFromSecs(
                QDateTime::currentSecsSinceEpoch() < resetsAt
                    ? resetsAt - QDateTime::currentSecsSinceEpoch()
                    : 0);
        }
    }
    return lim;
}

} // namespace

UsageSnapshot parseCodexRateLimits(const QJsonObject &result) {
    QJsonObject rate = result.value(QStringLiteral("rateLimits")).toObject();
    if (rate.isEmpty()) {
        const QJsonObject buckets =
            result.value(QStringLiteral("rateLimitsByLimitId")).toObject();
        rate = buckets.value(QStringLiteral("codex")).toObject();
        if (rate.isEmpty() && !buckets.isEmpty())
            rate = buckets.constBegin().value().toObject();
    }
    if (rate.isEmpty())
        rate = result; // some versions nest differently

    UsageSnapshot snap;
    snap.timestamp = QDateTime::currentDateTime();
    QJsonObject primary = rate.value(QStringLiteral("primary")).toObject();
    if (primary.isEmpty())
        primary = rate.value(QStringLiteral("primary_window")).toObject();
    QJsonObject secondary = rate.value(QStringLiteral("secondary")).toObject();
    if (secondary.isEmpty())
        secondary = rate.value(QStringLiteral("secondary_window")).toObject();

    if (!primary.isEmpty())
        snap.limits.append(parseCodexWindow(QStringLiteral("Session"), primary));
    if (!secondary.isEmpty())
        snap.limits.append(parseCodexWindow(QStringLiteral("Weekly"), secondary));

    return snap;
}

// ── Antigravity ────────────────────────────────────────────────────────────

UsageSnapshot parseAgyQuotaSummary(const QJsonObject &root) {
    QJsonObject response = root.value(QStringLiteral("response")).toObject();
    if (response.isEmpty())
        response = root;
    QJsonArray groups = response.value(QStringLiteral("groups")).toArray();

    UsageSnapshot snap;
    snap.timestamp = QDateTime::currentDateTime();
    for (const QJsonValue &gv : groups) {
        QJsonObject g = gv.toObject();
        QString gName = g.value(QStringLiteral("displayName")).toString();
        // Shorten group names for UI
        if (gName.contains(QLatin1String("Gemini"), Qt::CaseInsensitive))
            gName = QStringLiteral("Gemini");
        else if (gName.contains(QLatin1String("Claude"), Qt::CaseInsensitive)
                 || gName.contains(QLatin1String("GPT"), Qt::CaseInsensitive))
            gName = QStringLiteral("Claude+GPT");

        for (const QJsonValue &bv : g.value(QStringLiteral("buckets")).toArray()) {
            QJsonObject b = bv.toObject();
            UsageLimit lim;
            QString bucket = b.value(QStringLiteral("displayName")).toString(
                b.value(QStringLiteral("bucketId")).toString());
            lim.label = gName + QStringLiteral(" · ") + bucket;
            lim.total = 100.0;
            lim.unit = QStringLiteral("%");
            double rem = b.value(QStringLiteral("remainingFraction")).toDouble(-1);
            if (rem < 0)
                rem = b.value(QStringLiteral("remaining")).toObject()
                          .value(QStringLiteral("remainingFraction")).toDouble(0);
            lim.used = (1.0 - rem) * 100.0;
            lim.resetDescription = formatResetFromIso(b.value(QStringLiteral("resetTime")).toString());
            if (lim.resetDescription.isEmpty())
                lim.resetDescription = b.value(QStringLiteral("description")).toString();
            snap.limits.append(lim);
        }
    }
    return snap;
}

UsageSnapshot parseAgyUserStatus(const QJsonObject &root) {
    QJsonObject userStatus = root.value(QStringLiteral("userStatus")).toObject();
    QJsonArray configs = userStatus.value(QStringLiteral("cascadeModelConfigData")).toObject()
                             .value(QStringLiteral("clientModelConfigs")).toArray();

    UsageSnapshot snap;
    snap.timestamp = QDateTime::currentDateTime();
    for (const QJsonValue &v : configs) {
        QJsonObject c = v.toObject();
        QJsonObject q = c.value(QStringLiteral("quotaInfo")).toObject();
        if (!q.contains(QStringLiteral("remainingFraction"))) continue;
        UsageLimit lim;
        lim.label = c.value(QStringLiteral("label")).toString(QStringLiteral("Model"));
        lim.total = 100.0;
        lim.unit = QStringLiteral("%");
        lim.used = (1.0 - q.value(QStringLiteral("remainingFraction")).toDouble()) * 100.0;
        lim.resetDescription = formatResetFromIso(q.value(QStringLiteral("resetTime")).toString());
        snap.limits.append(lim);
    }

    if (!snap.limits.isEmpty()) {
        // Curate down to the three brand lines the UI cares about, when present.
        QList<UsageLimit> curated;
        auto pick = [&](const QString &needle, const QString &label) {
            for (const auto &l : snap.limits) {
                if (l.label.contains(needle, Qt::CaseInsensitive)) {
                    UsageLimit c = l;
                    c.label = label;
                    curated.append(c);
                    return;
                }
            }
        };
        pick(QStringLiteral("claude"), QStringLiteral("Claude"));
        pick(QStringLiteral("pro"), QStringLiteral("Pro"));
        pick(QStringLiteral("flash"), QStringLiteral("Flash"));
        if (!curated.isEmpty())
            snap.limits = curated;
    }
    return snap;
}

// ── OpenCode ───────────────────────────────────────────────────────────────

UsageSnapshot parseOpenCodeSubscription(const QString &text) {
    // Try regex first (responses may be JS-serialized), fall back to JSON.
    // The non-greedy `.{0,N}?` tolerates the `{` that opens a JSON object
    // between the prefix and the fields — the old `[^{]` variant could not
    // match standard `"rollingUsage":{...}` payloads at all.
    auto grab = [&](const QString &prefix) -> QPair<double, qint64> {
        QRegularExpression rx(
            prefix + QStringLiteral(R"(.{0,40}?usagePercent["\s:]+([0-9.]+).{0,80}?resetInSec["\s:]+(\d+))"),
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
    return snap;
}

} // namespace QuoParsers
