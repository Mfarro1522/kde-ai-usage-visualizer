// Smoke test of the Windows app: loads the real QML with the real shims, opens
// the popup and both settings pages, and fails on any QML warning.
//
// Set AIUSAGE_GRAB_DIR=<dir> to save PNGs of every window and tray icon style.
// The windows then show real quota data of the CLIs on this machine.
//
// SPDX-License-Identifier: MIT
// Copyright (c) 2026 mauri (Mfarro1522)

#include <QtTest/QtTest>
#include <QApplication>
#include <QPainter>
#include <QQmlPropertyMap>
#include <QQuickItem>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QStyleHints>
#include <QTemporaryDir>

#include "app.h"
#include "catalog.h"
#include "providerregistry.h"
#include "trayicon.h"

static QStringList g_qmlWarnings;

static void collect(QtMsgType type, const QMessageLogContext &, const QString &msg) {
    fprintf(stderr, "%s\n", qPrintable(msg));
    if (type != QtDebugMsg && (msg.contains(QLatin1String("qrc:")) || msg.contains(QLatin1String("QQml"))))
        g_qmlWarnings << msg;
}

class TestWindowsApp : public QObject {
    Q_OBJECT
private slots:
    void initTestCase();
    void popupOpensAndCloses();
    void settingsPagesLoad();
    void settingsApplyAndPersist();
    void trayIconRenders_data();
    void trayIconRenders();
    void catalogTranslates();
    void cleanupTestCase();

private:
    void grab(QQuickWindow *window, const QString &name);

    QTemporaryDir m_dir;
    std::unique_ptr<App> m_app;
    QQuickWindow *m_popup = nullptr;
    QQuickWindow *m_settings = nullptr;
    QString m_grabDir = qEnvironmentVariable("AIUSAGE_GRAB_DIR");
};

void TestWindowsApp::grab(QQuickWindow *window, const QString &name) {
    if (!m_grabDir.isEmpty())
        QVERIFY(window->grabWindow().save(m_grabDir + QLatin1Char('/') + name));
}

void TestWindowsApp::initTestCase() {
    qInstallMessageHandler(collect);
    m_app = std::make_unique<App>(m_dir.filePath(QStringLiteral("settings.ini")));
    QVERIFY(m_app->load());
    m_popup = m_app->root()->property("popup").value<QQuickWindow *>();
    m_settings = m_app->root()->property("settings").value<QQuickWindow *>();
    QVERIFY(m_popup && m_settings);
}

void TestWindowsApp::popupOpensAndCloses() {
    emit m_app->tray().toggleRequested();
    QTRY_VERIFY(m_popup->isVisible());
    if (!m_grabDir.isEmpty())
        (void)QTest::qWaitFor([] { return !ProviderRegistry::instance()->refreshBusy(); }, 15000);
    QVERIFY(m_popup->height() > 60);
    if (m_popup->isVisible())
        grab(m_popup, QStringLiteral("popup.png"));
#if QT_VERSION >= QT_VERSION_CHECK(6, 8, 0)
    const QColor before = m_popup->color();
    const auto other = QGuiApplication::styleHints()->colorScheme() == Qt::ColorScheme::Dark
                     ? Qt::ColorScheme::Light : Qt::ColorScheme::Dark;
    QGuiApplication::styleHints()->setColorScheme(other);
    QTRY_VERIFY(m_popup->color() != before);
    QTest::qWait(100);
    if (m_popup->isVisible())
        grab(m_popup, QStringLiteral("popup-other-scheme.png"));
    QGuiApplication::styleHints()->unsetColorScheme();
    QTRY_COMPARE(m_popup->color(), before);
#endif
    m_popup->hide();
    // A click that arrives right after the focus loss must not reopen it.
    emit m_app->tray().toggleRequested();
    QVERIFY(!m_popup->isVisible());
}

void TestWindowsApp::settingsPagesLoad() {
    emit m_app->tray().configureRequested();
    QTRY_VERIFY(m_settings->isVisible());
    for (int i = 0; i < 2; ++i) {
        m_settings->setProperty("currentIndex", i);
        QVERIFY(m_settings->property("_page").value<QObject *>());
        QTest::qWait(500);
        grab(m_settings, QStringLiteral("settings-%1.png").arg(i));
    }
    // Unfold "Advanced", which holds most of the appearance controls.
    for (QQuickItem *item : m_settings->property("_page").value<QQuickItem *>()->findChildren<QQuickItem *>()) {
        if (item->property("expanded").isValid())
            item->setProperty("expanded", true);
    }
    m_settings->setHeight(780);
    QTest::qWait(300);
    grab(m_settings, QStringLiteral("settings-advanced.png"));
}

void TestWindowsApp::settingsApplyAndPersist() {
    auto *page = m_settings->property("_page").value<QObject *>();
    QVERIFY(page);
    QCOMPARE(page->property("cfg_compact_style").toString(), QStringLiteral("bar"));
    page->setProperty("cfg_compact_style", QStringLiteral("circle"));
    QCOMPARE(m_app->tray().property("meterStyle").toString(), QStringLiteral("circle"));
    const QSettings stored(m_dir.filePath(QStringLiteral("settings.ini")), QSettings::IniFormat);
    QCOMPARE(stored.value(QStringLiteral("compact_style")).toString(), QStringLiteral("circle"));
    m_settings->close();
}

void TestWindowsApp::trayIconRenders_data() {
    QTest::addColumn<QString>("style");
    QTest::addColumn<bool>("logo");
    QTest::newRow("bar") << "bar" << true;
    QTest::newRow("bar-number") << "bar" << false;
    QTest::newRow("circle") << "circle" << true;
    QTest::newRow("circle-number") << "circle" << false;
    QTest::newRow("minimal") << "minimal" << true;
}

void TestWindowsApp::trayIconRenders() {
    QFETCH(QString, style);
    QFETCH(bool, logo);
    TrayIcon::Look look;
    look.percent = 73;
    look.accent = QColor(0xd9, 0x77, 0x57);
    look.meterStyle = style;
    look.health = QStringLiteral("active");
    look.logoPath = QCoreApplication::applicationDirPath()
                  + QStringLiteral("/resources/claudecode-color-dark.png");
    look.showLogo = logo;
    QVERIFY(QFile::exists(look.logoPath));

    const QImage full = TrayIcon::render(look, 32);
    look.percent = 10;
    const QImage low = TrayIcon::render(look, 32);
    QVERIFY(full != low);
    look.health = QStringLiteral("error");
    const QImage error = TrayIcon::render(look, 32);
    QVERIFY(low != error);
    if (!m_grabDir.isEmpty()) {
        // One strip per style: 16, 24 and 32 px on a dark and a light taskbar.
        QImage sheet(6 * 48, 48, QImage::Format_RGB32);
        sheet.fill(QColor(0xee, 0xee, 0xee));
        QPainter p(&sheet);
        p.fillRect(0, 0, 3 * 48, 48, QColor(0x20, 0x20, 0x20));
        look.percent = 73;
        look.health = QStringLiteral("active");
        for (int i = 0; i < 6; ++i) {
            const int size = 16 + 8 * (i % 3);
            look.lightTaskbar = i >= 3;
            p.drawImage(i * 48 + 8, 8, TrayIcon::render(look, size));
        }
        p.end();
        QVERIFY(sheet.scaled(sheet.size() * 4).save(
            QStringLiteral("%1/tray-%2.png").arg(m_grabDir, QLatin1String(QTest::currentDataTag()))));
    }
}

void TestWindowsApp::catalogTranslates() {
    Catalog es;
    QVERIFY(es.loadPo(QStringLiteral(":/po/es/aiusage.po")));
    const I18nContext i18n(&es);
    QCOMPARE(i18n.i18np(QStringLiteral("1 provider"), QStringLiteral("%1 providers"), 3),
             QStringLiteral("3 proveedores"));
    QCOMPARE(i18n.i18n(QStringLiteral("not in the catalog %1/%2"), 4, QStringLiteral("%1")),
             QStringLiteral("not in the catalog 4/%1"));
}

void TestWindowsApp::cleanupTestCase() {
    m_app.reset();
    qInstallMessageHandler(nullptr);
    QVERIFY2(g_qmlWarnings.isEmpty(), qPrintable(g_qmlWarnings.join(QLatin1Char('\n'))));
}

int main(int argc, char **argv) {
    // No request to GitHub from the tests, unless a server was chosen on purpose.
    if (!qEnvironmentVariableIsSet("AIUSAGE_RELEASES_URL"))
        qputenv("AIUSAGE_RELEASES_URL", "http://127.0.0.1:1/releases");
    // Never touch the developer's real credentials, cache or settings.
    QStandardPaths::setTestModeEnabled(true);
    QApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    TestWindowsApp tc;
    return QTest::qExec(&tc, argc, argv);
}
#include "test_windows_app.moc"
