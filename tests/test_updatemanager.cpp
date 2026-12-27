// UpdateManager against a local server that answers like GitHub Releases.
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QTcpServer>
#include <QTcpSocket>

#include "updatemanager.h"

class TestUpdateManager : public QObject {
    Q_OBJECT
private slots:
    void initTestCase();
    void check_data();
    void check();
    void unreachableServerFails();
    void startChecksOnlyOnce();
    void doesNotInstallWithoutUpdate();

private:
    QTcpServer m_server;
    QByteArray m_location;
    int m_requests = 0;
};

void TestUpdateManager::initTestCase() {
    QVERIFY(m_server.listen(QHostAddress::LocalHost));
    connect(&m_server, &QTcpServer::newConnection, this, [this]() {
        QTcpSocket *peer = m_server.nextPendingConnection();
        connect(peer, &QTcpSocket::readyRead, peer, [this, peer]() {
            if (!peer->peek(65536).contains("\r\n\r\n"))
                return;
            QVERIFY(peer->readAll().startsWith("HEAD /releases/latest "));
            ++m_requests;
            peer->write("HTTP/1.1 302 Found\r\nLocation: https://example.invalid" + m_location
                        + "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
            peer->disconnectFromHost();
        });
        connect(peer, &QTcpSocket::disconnected, peer, &QObject::deleteLater);
    });
}

void TestUpdateManager::check_data() {
    QTest::addColumn<QByteArray>("location");
    QTest::addColumn<bool>("available");
    QTest::addColumn<UpdateManager::State>("state");
    // The test is compiled as version 1.9.0.
    QTest::newRow("newer") << QByteArray("/releases/tag/v1.10.0") << true << UpdateManager::Idle;
    QTest::newRow("same") << QByteArray("/releases/tag/v1.9.0") << false << UpdateManager::UpToDate;
    QTest::newRow("older") << QByteArray("/releases/tag/v1.8.9") << false << UpdateManager::UpToDate;
    QTest::newRow("no releases") << QByteArray("/releases") << false << UpdateManager::CheckFailed;
    QTest::newRow("odd tag") << QByteArray("/releases/tag/nightly") << false << UpdateManager::CheckFailed;
}

void TestUpdateManager::check() {
    QFETCH(QByteArray, location);
    QFETCH(bool, available);
    QFETCH(UpdateManager::State, state);
    qputenv("AIUSAGE_RELEASES_URL",
            "http://127.0.0.1:" + QByteArray::number(m_server.serverPort()) + "/releases");
    m_location = location;
    UpdateManager updates;
    QVERIFY(!updates.isAvailable());
    updates.check();
    QCOMPARE(updates.state(), UpdateManager::Checking);
    QTRY_COMPARE(updates.state(), state);
    QCOMPARE(updates.isAvailable(), available);
}

void TestUpdateManager::unreachableServerFails() {
    qputenv("AIUSAGE_RELEASES_URL", "http://127.0.0.1:1/releases");
    UpdateManager updates;
    updates.check();
    QTRY_COMPARE_WITH_TIMEOUT(updates.state(), UpdateManager::CheckFailed, 16000);
}

void TestUpdateManager::startChecksOnlyOnce() {
    qputenv("AIUSAGE_RELEASES_URL",
            "http://127.0.0.1:" + QByteArray::number(m_server.serverPort()) + "/releases");
    m_location = "/releases/tag/v1.9.0";
    m_requests = 0;
    UpdateManager updates;
    updates.start();
    QTRY_COMPARE(updates.state(), UpdateManager::UpToDate);
    updates.start(); // the popup was created again
    QTest::qWait(100);
    QCOMPARE(m_requests, 1);
}

void TestUpdateManager::doesNotInstallWithoutUpdate() {
    UpdateManager updates;
    updates.install();
    QCOMPARE(updates.state(), UpdateManager::Idle);
}

QTEST_GUILESS_MAIN(TestUpdateManager)
#include "test_updatemanager.moc"
