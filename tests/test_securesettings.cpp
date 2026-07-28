// SecureSettings regression: the credential file must end up at 0600 with its
// directory at 0700, and (since Tarea 4) there must be no 0644 umask window
// during the write. The race window itself is not measurable from a test, but
// this asserts the end state and guards the regression where setValue stopped
// locking the file.
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QTemporaryDir>
#include <QTemporaryFile>
#include <QFileInfo>
#include <QDir>

#include <sys/stat.h>

#include "securesettings.h"

namespace {
// Captured in main() before QCoreApplication exists — XDG_CONFIG_HOME must be
// redirected before QSettings/QStandardPaths cache their locations at first use.
QTemporaryDir *g_tmp = nullptr;
}

class TestSecureSettings : public QObject {
    Q_OBJECT
private slots:
    void credentialsAre0600Dir0700();
};

void TestSecureSettings::credentialsAre0600Dir0700() {
    SecureSettings::setValue(QStringLiteral("test_api_key"), QStringLiteral("sekret"));

    const QString p = SecureSettings::path();
    QVERIFY(p.startsWith(g_tmp->path()));

    struct stat st {};
    QCOMPARE(::stat(QFile::encodeName(p).constData(), &st), 0);
    QCOMPARE(st.st_mode & 0777, mode_t(0600));

    const QString dirPath = QFileInfo(p).absolutePath();
    struct stat dst {};
    QCOMPARE(::stat(QFile::encodeName(dirPath).constData(), &dst), 0);
    QCOMPARE(dst.st_mode & 0777, mode_t(0700));
}

int main(int argc, char **argv) {
    // Must be set before QCoreApplication construction touches QStandardPaths,
    // otherwise QSettings resolves the real ~/.config/aiusage and the test
    // would mutate the developer's credentials.
    QTemporaryDir tmp;
    if (!tmp.isValid())
        return 1;
    g_tmp = &tmp;
    qputenv("XDG_CONFIG_HOME", QFile::encodeName(tmp.path()));

    TestSecureSettings tc;
    return QTest::qExec(&tc, argc, argv);
}

#include "test_securesettings.moc"
