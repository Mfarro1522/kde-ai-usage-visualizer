// Unit tests for the JSON parsers of the HTTP-based providers.
//
// We instantiate ZaiProvider / MiniMaxProvider directly and drive their
// protected parseResponse() via a thin test-only subclass. The parsers
// are pure (no network, no settings writes), so this isolates the
// response-shape contract from the network layer.
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QStandardPaths>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QCoreApplication>

#include "zaiprovider.h"
#include "minimaxprovider.h"

namespace {
// Lift the protected parseResponse into a public wrapper for testing.
class ZaiTestHarness : public ZaiProvider {
public:
    using ZaiProvider::ZaiProvider;
    UsageSnapshot parse(const QJsonDocument &doc) { return parseResponse(doc); }
};

class MiniMaxTestHarness : public MiniMaxProvider {
public:
    using MiniMaxProvider::MiniMaxProvider;
    UsageSnapshot parse(const QJsonDocument &doc) { return parseResponse(doc); }
};

QJsonDocument loadFixture(const char *json) {
    return QJsonDocument::fromJson(QByteArray::fromRawData(json, int(qstrlen(json))));
}
} // namespace

class TestParsers : public QObject {
    Q_OBJECT
private slots:
    // ── Z.ai ────────────────────────────────────────────────────────────
    void zaiParses5hAndWeeklyLimits();
    void zaiSkipsNonTokensLimits();
    void zaiClampsOutOfRangePercentages();
    void zaiIgnoresMalformedPayload();

    // ── MiniMax ─────────────────────────────────────────────────────────
    void minimaxParsesCodingModelFromList();
    void minimaxFallsBackToFirstModel();
    void minimaxHandlesUnlimitedStatus();
    void minimaxClampsNegativeRemaining();
};

// ── Z.ai ────────────────────────────────────────────────────────────────

void TestParsers::zaiParses5hAndWeeklyLimits() {
    auto doc = loadFixture(R"({
        "code": 0,
        "data": {
            "limits": [
                { "type": "TOKENS_LIMIT", "unit": 3, "number": 5,
                  "percentage": 42.0, "nextResetTime": 0 },
                { "type": "TOKENS_LIMIT", "unit": 6, "number": 1,
                  "percentage": 71.0, "nextResetTime": 0 }
            ]
        }
    })");
    ZaiTestHarness h;
    const auto snap = h.parse(doc);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].label, QStringLiteral("5h"));
    QCOMPARE(snap.limits[1].label, QStringLiteral("Weekly"));
    QCOMPARE(snap.limits[0].used, 42.0);
    QCOMPARE(snap.limits[0].remainingPercent(), 58.0);
    QCOMPARE(snap.limits[1].used, 71.0);
    QCOMPARE(snap.limits[1].remainingPercent(), 29.0);
}

void TestParsers::zaiSkipsNonTokensLimits() {
    // TIME_LIMIT entries must be ignored; only TOKENS_LIMIT counts.
    auto doc = loadFixture(R"({
        "data": { "limits": [
            { "type": "TIME_LIMIT", "unit": 3, "number": 5, "percentage": 99.0 },
            { "type": "TOKENS_LIMIT", "unit": 3, "number": 5, "percentage": 30.0 },
            { "type": "TOKENS_LIMIT", "unit": 9, "number": 2, "percentage": 50.0 }
        ]}
    })");
    ZaiTestHarness h;
    const auto snap = h.parse(doc);
    QCOMPARE(snap.limits.size(), 1);
    QCOMPARE(snap.limits[0].label, QStringLiteral("5h"));
    QCOMPARE(snap.limits[0].used, 30.0);
}

void TestParsers::zaiClampsOutOfRangePercentages() {
    // A compromised/buggy server returning >100% or <0% must not break the UI.
    auto doc = loadFixture(R"({
        "data": { "limits": [
            { "type": "TOKENS_LIMIT", "unit": 3, "number": 5, "percentage": 250.0 },
            { "type": "TOKENS_LIMIT", "unit": 6, "number": 1, "percentage": -42.0 }
        ]}
    })");
    ZaiTestHarness h;
    const auto snap = h.parse(doc);
    QCOMPARE(snap.limits[0].used, 100.0);   // clamped down
    QCOMPARE(snap.limits[1].used, 0.0);     // clamped up
}

void TestParsers::zaiIgnoresMalformedPayload() {
    ZaiTestHarness h;
    // Empty object, no data.limits array → no limits, no crash.
    QCOMPARE(h.parse(loadFixture("{}")).limits.size(), 0);
    // Completely invalid JSON → empty doc, no crash.
    QCOMPARE(h.parse(QJsonDocument()).limits.size(), 0);
}

// ── MiniMax ─────────────────────────────────────────────────────────────

void TestParsers::minimaxParsesCodingModelFromList() {
    auto doc = loadFixture(R"({
        "model_remains": [
            { "model_name": "abab",
              "current_interval_remaining_percent": 80.0,
              "current_interval_status": 1, "end_time": 0,
              "current_weekly_remaining_percent": 60.0,
              "current_weekly_status": 1, "weekly_end_time": 0 },
            { "model_name": "general",
              "current_interval_remaining_percent": 55.0,
              "current_interval_status": 1, "end_time": 0,
              "current_weekly_remaining_percent": 35.0,
              "current_weekly_status": 1, "weekly_end_time": 0 }
        ]
    })");
    MiniMaxTestHarness h;
    const auto snap = h.parse(doc);
    QCOMPARE(snap.limits.size(), 2);
    // Must select "general" (the coding plan), not the first entry.
    QCOMPARE(snap.limits[0].label, QStringLiteral("5h"));
    QCOMPARE(snap.limits[0].used, 45.0);     // 100 - 55
    QCOMPARE(snap.limits[1].label, QStringLiteral("Weekly"));
    QCOMPARE(snap.limits[1].used, 65.0);     // 100 - 35
}

void TestParsers::minimaxFallsBackToFirstModel() {
    // If no model is named "general", pick the first one rather than nothing.
    auto doc = loadFixture(R"({
        "model_remains": [
            { "model_name": "something_else",
              "current_interval_remaining_percent": 20.0,
              "current_interval_status": 1, "end_time": 0,
              "current_weekly_remaining_percent": 10.0,
              "current_weekly_status": 1, "weekly_end_time": 0 }
        ]
    })");
    MiniMaxTestHarness h;
    const auto snap = h.parse(doc);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].used, 80.0);
}

void TestParsers::minimaxHandlesUnlimitedStatus() {
    // status == 3 means unlimited plan — should be flagged as such,
    // not computed as "100% used" (which 100 - remaining would give).
    auto doc = loadFixture(R"({
        "model_remains": [
            { "model_name": "general",
              "current_interval_remaining_percent": 0.0,
              "current_interval_status": 3, "end_time": 0,
              "current_weekly_remaining_percent": 0.0,
              "current_weekly_status": 3, "weekly_end_time": 0 }
        ]
    })");
    MiniMaxTestHarness h;
    const auto snap = h.parse(doc);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].used, 0.0);
    QCOMPARE(snap.limits[0].unit, QStringLiteral("unlimited"));
    QCOMPARE(snap.limits[0].resetDescription, QStringLiteral("Unlimited"));
}

void TestParsers::minimaxClampsNegativeRemaining() {
    // remaining > 100 (server bug) would yield negative used; must clamp.
    auto doc = loadFixture(R"({
        "model_remains": [
            { "model_name": "general",
              "current_interval_remaining_percent": 150.0,
              "current_interval_status": 1, "end_time": 0,
              "current_weekly_remaining_percent": 130.0,
              "current_weekly_status": 1, "weekly_end_time": 0 }
        ]
    })");
    MiniMaxTestHarness h;
    const auto snap = h.parse(doc);
    QCOMPARE(snap.limits[0].used, 0.0);   // 100 - 150 = -50 → clamped to 0
    QCOMPARE(snap.limits[1].used, 0.0);
}

// Custom main (instead of QTEST_GUILESS_MAIN) so XDG_CONFIG_HOME / XDG_DATA_HOME
// are redirected BEFORE QCoreApplication touches QStandardPaths/QSettings. The
// parser test instantiates real providers that read+write ~/.config/aiusage and
// ~/.local/share/aiusage — without this, ctest would mutate the developer's
// own credentials/cache (ARQ-12 / S-05).
int main(int argc, char **argv) {
#ifdef Q_OS_WIN
    QStandardPaths::setTestModeEnabled(true); // XDG_* has no effect there
#endif
    qputenv("XDG_CONFIG_HOME", "/tmp/aiusage-test-config");
    qputenv("XDG_DATA_HOME", "/tmp/aiusage-test-data");
    QCoreApplication app(argc, argv);
    TestParsers tc;
    return QTest::qExec(&tc, argc, argv);
}
#include "test_parsers.moc"
