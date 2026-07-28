// Unit tests for the extracted parsers in quoparsers.h (ARQ-08).
//
// Exercises the pure parsing of Codex JSON-RPC, Antigravity quota/user-status
// and OpenCode subscription payloads without instantiating any provider,
// QProcess or QNetworkAccessManager.
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>

#include "quoparsers.h"

class TestQuoParsers : public QObject {
    Q_OBJECT
private slots:
    void codexPrimarySecondary();
    void codexEmptyResult();
    void agyQuotaSummaryBuckets();
    void agyUserStatusCurated();
    void opencodeRegexAndJson();
};

void TestQuoParsers::codexPrimarySecondary() {
    const auto result = QJsonDocument::fromJson(
        QStringLiteral(R"({"rateLimits":{
            "primary":{"windowDurationMins":300,"usedPercent":42.0},
            "secondary":{"windowDurationMins":10080,"usedPercent":80.5}}})")
            .toUtf8()).object();
    const auto snap = QuoParsers::parseCodexRateLimits(result);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].label, QStringLiteral("Session"));
    QCOMPARE(snap.limits[0].used, 42.0);
    QCOMPARE(snap.limits[1].label, QStringLiteral("Weekly"));
}

void TestQuoParsers::codexEmptyResult() {
    QCOMPARE(QuoParsers::parseCodexRateLimits(QJsonObject{}).limits.size(), 0);
}

void TestQuoParsers::agyQuotaSummaryBuckets() {
    const auto root = QJsonDocument::fromJson(
        QStringLiteral(R"({"response":{"groups":[
            {"displayName":"Gemini models","buckets":[
              {"displayName":"5h","remainingFraction":0.25,
               "resetTime":"2999-01-01T00:00:00Z"}]}]}})")
        .toUtf8()).object();
    const auto snap = QuoParsers::parseAgyQuotaSummary(root);
    QCOMPARE(snap.limits.size(), 1);
    QCOMPARE(snap.limits[0].label, QStringLiteral("Gemini · 5h"));
    QCOMPARE(snap.limits[0].used, 75.0);
}

void TestQuoParsers::agyUserStatusCurated() {
    const auto root = QJsonDocument::fromJson(
        QStringLiteral(R"({"userStatus":
            {"cascadeModelConfigData":{"clientModelConfigs":[
              {"label":"Claude Sonnet","quotaInfo":{"remainingFraction":0.4}},
              {"label":"Gemini Pro","quotaInfo":{"remainingFraction":0.9}}]}}})")
        .toUtf8()).object();
    const auto snap = QuoParsers::parseAgyUserStatus(root);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].label, QStringLiteral("Claude"));
    QCOMPARE(snap.limits[0].used, 60.0);
}

void TestQuoParsers::opencodeRegexAndJson() {
    // JS-serialized text: the regex path must fish out usagePercent/resetInSec.
    const QString text = QStringLiteral(
        R"(foo "rollingUsage":{"usagePercent":33.5,"resetInSec":18000}, bar
            "weeklyUsage":{"usagePercent":61.0,"resetInSec":518400} baz)");
    const auto snap = QuoParsers::parseOpenCodeSubscription(text);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].label, QStringLiteral("5h"));
    QCOMPARE(snap.limits[0].used, 33.5);
    QCOMPARE(snap.limits[1].label, QStringLiteral("Weekly"));

    // Well-formed JSON also works.
    const auto snap2 = QuoParsers::parseOpenCodeSubscription(
        QStringLiteral(R"({"weeklyUsage":{"usagePercent":10.0,"resetInSec":100}})"));
    QCOMPARE(snap2.limits.size(), 1);
}

QTEST_GUILESS_MAIN(TestQuoParsers)
#include "test_quoparsers.moc"
