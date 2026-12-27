#pragma once

#include "catalog.h"

#include <QQmlApplicationEngine>

#include <memory>

class PlasmoidCompat;
class Shell;
class TrayIcon;
class WidgetConfig;

/// Owns the QML engine and every object the QML side expects. Shared by main()
/// and by the smoke test, so the test loads exactly what users run.
class App {
public:
    /// `settingsPath` is the appearance INI file.
    explicit App(const QString &settingsPath);
    ~App();

    /// Load windows/qml/Main.qml. Returns false when it does not compile.
    bool load();

    TrayIcon &tray() { return *m_tray; }
    QObject *root() const;

private:
    // Destruction runs bottom-up: the engine goes first, while everything its
    // bindings refer to is still alive.
    Catalog m_catalog;
    std::unique_ptr<I18nContext> m_i18n;
    std::unique_ptr<WidgetConfig> m_config;
    std::unique_ptr<PlasmoidCompat> m_plasmoid;
    std::unique_ptr<TrayIcon> m_tray;
    std::unique_ptr<Shell> m_shell;
    std::unique_ptr<QQmlApplicationEngine> m_engine;
};
