#pragma once

#include <QObject>
#include <QList>

#include "provider.h"

/// Holds the active list of providers and exposes them to QML.
class ProviderRegistry : public QObject {
    Q_OBJECT

    Q_PROPERTY(QList<Provider*> providers READ providers CONSTANT)
public:
    explicit ProviderRegistry(QObject *parent = nullptr);
    ~ProviderRegistry() override = default;

    static ProviderRegistry *instance();

    QList<Provider *> providers() const { return m_providers; }
    Q_INVOKABLE Provider *providerByName(const QString &name) const;
    Q_INVOKABLE void refreshAll();

    // API keys live in QSettings("kde-cuotas","plasmoid") — same store C++ providers read.
    Q_INVOKABLE QString apiKey(const QString &provider) const;
    Q_INVOKABLE void setApiKey(const QString &provider, const QString &key);

private:
    QList<Provider *> m_providers;
};