#pragma once

#include "httpprovider.h"

/// Z.ai (GLM Coding Plan) usage provider.
/// GETs https://api.z.ai/api/monitor/usage/quota/limit
/// Response shape (confirmed via live API):
///   { code, data: { limits: [
///       { type: "TOKENS_LIMIT", unit:3, number:5, percentage, nextResetTime },
///       { type: "TOKENS_LIMIT", unit:6, number:1, percentage, nextResetTime },
///       { type: "TIME_LIMIT", ... }
///   ] } }
class ZaiProvider : public HttpProvider {
    Q_OBJECT
public:
    explicit ZaiProvider(QObject *parent = nullptr);
    void recheckAvailability() override;
    QString authHint() const override { return QStringLiteral("API key in Settings"); }

protected:
    QString apiKey() const override;
    QUrl requestUrl() const override;
    QString authHeader() const override; // Z.ai: raw token, no "Bearer " prefix
    UsageSnapshot parseResponse(const QJsonDocument &doc) override;
};