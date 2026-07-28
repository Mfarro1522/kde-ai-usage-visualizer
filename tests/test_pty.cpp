// PTY roundtrip + fork-safety regression for PtySession.
//
// Spawns /bin/cat through PtySession, echoes data back, then verifies that
// close() fully reaps the child (no zombie) even if it ignores SIGTERM timing.
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QSignalSpy>
#include <signal.h>
#include <errno.h>
#include "ptysession.h"

class TestPty : public QObject {
    Q_OBJECT
private slots:
    void echoRoundtripAndReaping();
};

void TestPty::echoRoundtripAndReaping() {
    PtySession session;
    QVERIFY(session.start(QStringLiteral("/bin/cat"), {}));
    QVERIFY(session.isRunning());
    const int pid = session.childPid();
    QVERIFY(pid > 0);

    QSignalSpy spy(&session, &PtySession::dataRead);
    session.write("aiusage-pty-test\n");
    QVERIFY(spy.wait(3000));
    QVERIFY(spy.first().first().toByteArray().contains("aiusage-pty-test"));

    session.close();
    QVERIFY(!session.isRunning());
    // After close() the child must be fully reaped: kill() must report ESRCH.
    QTest::qWait(100);
    QCOMPARE(::kill(pid, 0), -1);
    QCOMPARE(errno, ESRCH);
}

QTEST_GUILESS_MAIN(TestPty)
#include "test_pty.moc"
