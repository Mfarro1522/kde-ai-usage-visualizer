// Windows implementation of Platform and its effect on SecureSettings: secrets
// are encrypted on disk, executables in shared directories are rejected, and
// process / port discovery finds this very process.
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QStandardPaths>
#include <QTcpServer>
#include <QTemporaryDir>

#include "securesettings.h"
#include "util.h"

class TestPlatformWindows : public QObject {
    Q_OBJECT
private slots:
    void initTestCase();
    void secretsAreEncryptedOnDisk();
    void booleansRoundtrip();
    void corruptSecretReadsAsEmpty();
    void trustsOnlyProtectedExecutables();
    void findsOwnProcessAndPort();
    void cleanupTestCase();
};

void TestPlatformWindows::initTestCase() {
    // Guards the developer's real credentials: main() enables Qt's test mode.
    QVERIFY2(SecureSettings::path().contains(QLatin1String("qttest")),
             qPrintable(SecureSettings::path()));
    QFile::remove(SecureSettings::path());
}

void TestPlatformWindows::secretsAreEncryptedOnDisk() {
    const QString secret = QStringLiteral("sk-cp-sekret-ñ-€");
    SecureSettings::setValue(QStringLiteral("test_api_key"), secret);
    QCOMPARE(SecureSettings::value(QStringLiteral("test_api_key")), secret);
    QCOMPARE(SecureSettings::value(QStringLiteral("missing"), QStringLiteral("d")),
             QStringLiteral("d"));

    QFile f(SecureSettings::path());
    QVERIFY(f.open(QIODevice::ReadOnly));
    const QByteArray raw = f.readAll();
    QVERIFY(raw.contains("test_api_key"));
    QVERIFY(raw.contains("dpapi:"));
    QVERIFY(!raw.contains("sekret"));
}

void TestPlatformWindows::booleansRoundtrip() {
    SecureSettings::setValue(QStringLiteral("provider_enabled_x"), false);
    QVERIFY(SecureSettings::contains(QStringLiteral("provider_enabled_x")));
    QCOMPARE(SecureSettings::valueBool(QStringLiteral("provider_enabled_x"), true), false);
}

void TestPlatformWindows::corruptSecretReadsAsEmpty() {
    QTest::ignoreMessage(QtWarningMsg, QRegularExpression(QStringLiteral("CryptUnprotectData")));
    QCOMPARE(Platform::unprotectSecret(QStringLiteral("dpapi:AAAA")), QString());
}

void TestPlatformWindows::trustsOnlyProtectedExecutables() {
    QVERIFY(Platform::isExecutableSafe(qEnvironmentVariable("ComSpec")));
    QVERIFY(!Platform::isExecutableSafe(QStringLiteral("C:/does/not/exist.exe")));
    QVERIFY(!Platform::isExecutableSafe(QStringLiteral("C:/Windows"))); // not a file

    QTemporaryDir dir;
    const QString exe = dir.filePath(QStringLiteral("tool.exe"));
    QVERIFY(QFile::copy(qEnvironmentVariable("ComSpec"), exe));
    QVERIFY(Platform::isExecutableSafe(exe));
    // S-1-1-0 = Everyone. The name is localised, the SID is not.
    QCOMPARE(QProcess::execute(QStringLiteral("icacls"),
                               {QDir::toNativeSeparators(dir.path()), QStringLiteral("/grant"),
                                QStringLiteral("*S-1-1-0:(M)"), QStringLiteral("/q")}), 0);
    QVERIFY(!Platform::isExecutableSafe(exe));
}

void TestPlatformWindows::findsOwnProcessAndPort() {
    QTcpServer server;
    QVERIFY(server.listen(QHostAddress::LocalHost));
    const qint64 self = QCoreApplication::applicationPid();

    QStringList lines;
    Platform::listProcesses(this, [&](bool ok, const QStringList &l) { if (ok) lines = l; });
    QTRY_VERIFY(!lines.isEmpty());
    const QStringList own = lines.filter(QRegularExpression(QStringLiteral("^%1 ").arg(self)));
    QCOMPARE(own.size(), 1);
    QVERIFY2(own.first().contains(QLatin1String("test_securesettings")), qPrintable(own.first()));

    QList<int> ports;
    Platform::listListeningPorts(this, self, [&](bool, const QList<int> &p) { ports = p; });
    QTRY_VERIFY(ports.contains(int(server.serverPort())));
}

void TestPlatformWindows::cleanupTestCase() {
    QFile::remove(SecureSettings::path());
}

int main(int argc, char **argv) {
    QStandardPaths::setTestModeEnabled(true);
    QCoreApplication app(argc, argv);
    TestPlatformWindows tc;
    return QTest::qExec(&tc, argc, argv);
}
#include "test_platform_windows.moc"
