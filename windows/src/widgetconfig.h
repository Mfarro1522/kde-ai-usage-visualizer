#pragma once

#include <QObject>
#include <QQmlPropertyMap>

QT_BEGIN_NAMESPACE
class QQmlEngine;
class QQuickItem;
class QUrl;
QT_END_NAMESPACE

/// Appearance configuration, equivalent to Plasmoid.configuration.
///
/// Keys, types and defaults are read from contents/config/main.xml, the same
/// schema Plasma uses, so a new entry there works here without C++ changes.
/// Values are stored in %LOCALAPPDATA%/aiusage/settings.ini. Never put secrets
/// here: they belong in SecureSettings.
class WidgetConfig : public QQmlPropertyMap {
    Q_OBJECT
public:
    WidgetConfig(const QString &schemaPath, const QString &storePath, QObject *parent = nullptr);

    /// Set and persist a value from C++ (QML assignments persist by themselves).
    void store(const QString &key, const QVariant &value);

private:
    QString m_storePath;
};

/// Exposed to QML as `plasmoid`, because the shared settings pages read
/// `plasmoid.configuration`. Also hosts those pages the way Plasma's own
/// configuration dialog does.
class PlasmoidCompat : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQmlPropertyMap *configuration READ configuration CONSTANT)
public:
    explicit PlasmoidCompat(WidgetConfig *config, QObject *parent = nullptr)
        : QObject(parent), m_config(config) {}

    QQmlPropertyMap *configuration() const { return m_config; }

    /// Create a settings page inside `parent`. Every `cfg_<key>` property is set
    /// before the page completes and written back whenever it changes, so
    /// changes apply immediately (there is no Apply button on Windows).
    Q_INVOKABLE QQuickItem *createConfigPage(const QUrl &url, QQuickItem *parent);

private slots:
    void savePage();

private:
    WidgetConfig *m_config;
};
