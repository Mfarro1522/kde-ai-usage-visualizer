// PtySession on Windows (ConPTY): roundtrip, exit notification, teardown.
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QSignalSpy>
#include <windows.h>
#include "ptysession.h"

static QString cmdExe() { return qEnvironmentVariable("ComSpec"); }

static bool processAlive(int pid) {
    HANDLE h = OpenProcess(SYNCHRONIZE, FALSE, DWORD(pid));
    if (!h)
        return false;
    const bool alive = WaitForSingleObject(h, 0) == WAIT_TIMEOUT;
    CloseHandle(h);
    return alive;
}

static QByteArray received(const QSignalSpy &spy) {
    QByteArray all;
    for (const auto &call : spy)
        all += call.first().toByteArray();
    return all;
}

class TestPty : public QObject {
    Q_OBJECT
private slots:
    void roundtripAndTeardown();
    void reportsExitCodeAfterOutput();
    void missingProgramFails();
};

void TestPty::roundtripAndTeardown() {
    PtySession session;
    QSignalSpy spy(&session, &PtySession::dataRead);
    QVERIFY(session.start(cmdExe(), {QStringLiteral("/q"), QStringLiteral("/k")}));
    QVERIFY(session.isRunning());
    const int pid = session.childPid();
    QVERIFY(processAlive(pid));

    // 6*7 is computed by the shell, so this cannot match our own echoed input.
    session.write("set /a 6*7\r");
    QTRY_VERIFY_WITH_TIMEOUT(received(spy).contains("42"), 5000);

    session.close();
    QVERIFY(!session.isRunning());
    QTRY_VERIFY_WITH_TIMEOUT(!processAlive(pid), 2000);
}

void TestPty::reportsExitCodeAfterOutput() {
    PtySession session;
    QSignalSpy data(&session, &PtySession::dataRead);
    QSignalSpy exited(&session, &PtySession::processExited);
    QVERIFY(session.start(cmdExe(), {QStringLiteral("/c"), QStringLiteral("echo bye& exit 7")}));
    QVERIFY(exited.wait(5000));
    QCOMPARE(exited.first().first().toInt(), 7);
    QVERIFY(received(data).contains("bye"));
    QVERIFY(!session.isRunning());
}

void TestPty::missingProgramFails() {
    PtySession session;
    QTest::ignoreMessage(QtWarningMsg, QRegularExpression(QStringLiteral("could not start")));
    QVERIFY(!session.start(QStringLiteral("C:/does/not/exist.exe")));
    QVERIFY(!session.isRunning());
}

QTEST_GUILESS_MAIN(TestPty)
#include "test_pty_windows.moc"
