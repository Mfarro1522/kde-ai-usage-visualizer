// Static check that the Windows stand-ins for org.kde.* cover what the shared QML
// uses. Runs on every OS and needs neither Plasma nor Windows.
//
// If this fails after you changed something under contents/ui, add the missing
// piece to windows/shim (types, properties) or windows/icons/aiusage (icons).
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QDirIterator>

static const QString kRoot = QStringLiteral(AIUSAGE_SOURCE_DIR);

static QString readAll(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

/// Shared QML without comments. main.qml is Plasma-only.
static QMap<QString, QString> sharedQml() {
    static const QRegularExpression comments(
        QStringLiteral(R"((?<!:)//[^\n]*|/\*.*?\*/)"),
        QRegularExpression::DotMatchesEverythingOption);
    QMap<QString, QString> out;
    QDirIterator it(kRoot + QStringLiteral("/contents/ui"), {QStringLiteral("*.qml")},
                    QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString path = it.next();
        if (it.fileName() != QLatin1String("main.qml"))
            out.insert(path, readAll(path).remove(comments));
    }
    return out;
}

class TestShim : public QObject {
    Q_OBJECT
private slots:
    void importsAreAvailable();
    void typesExist();
    void singletonPropertiesExist();
    void iconsExist();
};

void TestShim::importsAreAvailable() {
    static const QRegularExpression rx(QStringLiteral(R"(^\s*import\s+(org\.kde\.[\w.]+))"),
                                       QRegularExpression::MultilineOption);
    const auto files = sharedQml();
    QVERIFY(files.size() > 5);
    for (auto it = files.begin(); it != files.end(); ++it) {
        auto m = rx.globalMatch(it.value());
        while (m.hasNext()) {
            const QString module = m.next().captured(1);
            const QString dir = kRoot + QStringLiteral("/windows/shim/")
                              + QString(module).replace(QLatin1Char('.'), QLatin1Char('/'));
            QVERIFY2(QFile::exists(dir + QStringLiteral("/qmldir")),
                     qPrintable(it.key() + QStringLiteral(" imports ") + module));
        }
    }
}

void TestShim::typesExist() {
    const QMap<QString, QString> modules{
        {QStringLiteral("Kirigami"), QStringLiteral("kirigami")},
        {QStringLiteral("PlasmaComponents"), QStringLiteral("plasma/components")},
        {QStringLiteral("PlasmaCore"), QStringLiteral("plasma/core")},
    };
    static const QRegularExpression rx(
        QStringLiteral(R"(\b(Kirigami|PlasmaComponents|PlasmaCore)\.([A-Z]\w*))"));
    const auto files = sharedQml();
    for (auto it = files.begin(); it != files.end(); ++it) {
        auto m = rx.globalMatch(it.value());
        while (m.hasNext()) {
            const auto match = m.next();
            const QString path = QStringLiteral("%1/windows/shim/org/kde/%2/%3.qml")
                .arg(kRoot, modules.value(match.captured(1)), match.captured(2));
            QVERIFY2(QFile::exists(path),
                     qPrintable(it.key() + QStringLiteral(" uses ") + match.captured(0)));
        }
    }
}

void TestShim::singletonPropertiesExist() {
    static const QRegularExpression rx(
        QStringLiteral(R"(\bKirigami\.(Theme|Units)\.([a-z]\w*)(?:\.([a-z]\w*))?)"));
    const auto files = sharedQml();
    for (auto it = files.begin(); it != files.end(); ++it) {
        auto m = rx.globalMatch(it.value());
        while (m.hasNext()) {
            const auto match = m.next();
            const QString shim = readAll(QStringLiteral("%1/windows/shim/org/kde/kirigami/%2.qml")
                                             .arg(kRoot, match.captured(1)));
            QStringList names{match.captured(2)};
            if (match.captured(2) == QLatin1String("iconSizes"))
                names << match.captured(3);
            for (const QString &name : names) {
                const QRegularExpression decl(
                    QStringLiteral(R"(readonly property \w+ %1\b)").arg(name));
                QVERIFY2(shim.contains(decl),
                         qPrintable(it.key() + QStringLiteral(" uses ") + match.captured(0)));
            }
        }
    }
}

void TestShim::iconsExist() {
    // Every "kebab-case" literal on a line that sets an icon. "configure" is the
    // one single-word name in use.
    static const QRegularExpression line(
        QStringLiteral(R"((?:icon\.name|\bsource|iconName)\s*:[^\n]*(?:\n\s*[?:][^\n]*)*)"));
    static const QRegularExpression literal(QStringLiteral(R"re("([a-z]+(?:-[a-z]+)+|configure)")re"));
    int seen = 0;
    const auto files = sharedQml();
    for (auto it = files.begin(); it != files.end(); ++it) {
        auto lines = line.globalMatch(it.value());
        while (lines.hasNext()) {
            auto names = literal.globalMatch(lines.next().captured(0));
            while (names.hasNext()) {
                const QString name = names.next().captured(1);
                ++seen;
                QVERIFY2(QFile::exists(QStringLiteral("%1/windows/icons/aiusage/scalable/actions/%2.svg")
                                           .arg(kRoot, name)),
                         qPrintable(it.key() + QStringLiteral(" uses icon ") + name));
            }
        }
    }
    QVERIFY(seen > 10);
}

QTEST_GUILESS_MAIN(TestShim)
#include "test_shim.moc"
