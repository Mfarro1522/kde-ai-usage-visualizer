#pragma once

#include <QObject>
#include <QList>

#include "provider.h"

/// Holds all providers; exposes enabled subset + settings helpers to QML.
class ProviderRegistry : public QObject {
    Q_OBJECT

    Q_PROPERTY(QList<Provider*> providers READ providers NOTIFY providersChanged)
    Q_PROPERTY(QList<Provider*> enabledProviders READ enabledProviders NOTIFY providersChanged)
public:
    explicit ProviderRegistry(QObject *parent = nullptr);
    ~ProviderRegistry() override = default;

    static ProviderRegistry *instance();

    QList<Provider *> providers() const { return m_providers; }
    QList<Provider *> enabledProviders() const;

    Q_INVOKABLE Provider *providerByName(const QString &name) const;
    Q_INVOKABLE void refreshAll();
    Q_INVOKABLE void recheckAll();
    /// Lightweight: re-read enable flags from QSettings only.
    Q_INVOKABLE void syncEnabledFromSettings();

    Q_INVOKABLE QString apiKey(const QString &provider) const;
    Q_INVOKABLE void setApiKey(const QString &provider, const QString &key);

    Q_INVOKABLE QString setting(const QString &key) const;
    Q_INVOKABLE void setSetting(const QString &key, const QString &value);

    Q_INVOKABLE bool isProviderEnabled(const QString &name) const;
    Q_INVOKABLE void setProviderEnabled(const QString &name, bool on);

signals:
    void providersChanged();

private:
    void autoEnableAvailable();
    QList<Provider *> m_providers;
};
