#include "app.h"

#include "qmltypes.h"
#include "shell.h"
#include "theme.h"
#include "trayicon.h"
#include "widgetconfig.h"

#include <QApplication>
#include <QLocale>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSGRendererInterface>

App::App(const QString &settingsPath) {
    // Draw with the CPU. Our windows are small and almost static, while a Direct3D
    // device costs 40 MB or more of driver memory from the first popup until the
    // process ends. QT_QUICK_BACKEND=rhi in the environment restores the GPU.
    if (!qEnvironmentVariableIsSet("QT_QUICK_BACKEND"))
        QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);

    // windows/style/AiusageBreeze, which falls back to Fusion for the controls
    // it does not define. Must precede any QML.
    QQuickStyle::setStyle(QStringLiteral("AiusageBreeze"));
    Theme::install();

    for (const QString &name : QLocale().uiLanguages()) {
        const QString lang = name.section(QLatin1Char('-'), 0, 0);
        if (lang == QLatin1String("en"))
            break; // source language
        if (m_catalog.loadPo(QStringLiteral(":/po/%1/aiusage.po").arg(lang)))
            break;
    }
    QCoreApplication::installTranslator(&m_catalog);

    registerAiusageQmlTypes("io.github.mfarro1522.aiusage");

    m_i18n = std::make_unique<I18nContext>(&m_catalog);
    m_config = std::make_unique<WidgetConfig>(QStringLiteral(":/contents/config/main.xml"),
                                              settingsPath);
    m_plasmoid = std::make_unique<PlasmoidCompat>(m_config.get());
    m_tray = std::make_unique<TrayIcon>();
    m_tray->installMenu();
    m_shell = std::make_unique<Shell>(m_tray.get());

    m_engine = std::make_unique<QQmlApplicationEngine>();
    m_engine->addImportPath(QStringLiteral("qrc:/windows/shim"));
    m_engine->addImportPath(QStringLiteral("qrc:/windows/style"));
    QQmlContext *context = m_engine->rootContext();
    // The context object makes i18n() callable unqualified, as in Plasma.
    context->setContextObject(m_i18n.get());
    context->setContextProperty(QStringLiteral("plasmoid"), m_plasmoid.get());
    context->setContextProperty(QStringLiteral("trayIcon"), m_tray.get());
    context->setContextProperty(QStringLiteral("shell"), m_shell.get());
}

App::~App() {
    m_engine.reset();
    QCoreApplication::removeTranslator(&m_catalog);
}

bool App::load() {
    m_engine->load(QUrl(QStringLiteral("qrc:/windows/qml/Main.qml")));
    return !m_engine->rootObjects().isEmpty();
}

QObject *App::root() const {
    return m_engine->rootObjects().value(0);
}
