#pragma once

#include "httpprovider.h"

/// MiniMax (Coding Plan / Token Plan) usage provider.
/// GETs https://api.minimax.io/v1/token_plan/remains
/// Response shape:
///   { model_remains: [
///       { model_name: "general" (coding plan entry),
///         current_interval_total_count, current_interval_usage_count,
///         current_interval_remaining_percent, current_interval_status,
///         current_weekly_total_count, current_weekly_usage_count,
///         current_weekly_remaining_percent, current_weekly_status,
///         start_time, end_time, weekly_start_time, weekly_end_time }
///   ] }
class MiniMaxProvider : public HttpProvider {
    Q_OBJECT
public:
    explicit MiniMaxProvider(QObject *parent = nullptr);
    void recheckAvailability() override;
    QString authHint() const override { return QStringLiteral("API key in Settings"); }

protected:
    QString apiKey() const override;
    QUrl requestUrl() const override;
    UsageSnapshot parseResponse(const QJsonDocument &doc) override;
};