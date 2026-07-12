#include "providerregistry.h"
#include "zaiprovider.h"
#include "minimaxprovider.h"

#include <QSettings>

static ProviderRegistry *g_instance = nullptr;

static QString settingsKeyForProvider(const QString &provider) {
    if (provider == QLatin1String("Z.ai") || provider == QLatin1String("zai"))
        return QStringLiteral("zai_api_key");
    if (provider == QLatin1String("MiniMax") || provider == QLatin1String("minimax"))
        return QStringLiteral("minimax_api_key");
    return {};
}

ProviderRegistry::ProviderRegistry(QObject *parent)
    : QObject(parent)
{
    m_providers.append(new ZaiProvider(this));
    m_providers.append(new MiniMaxProvider(this));
    g_instance = this;
}

ProviderRegistry *ProviderRegistry::instance() {
    return g_instance;
}

Provider *ProviderRegistry::providerByName(const QString &name) const {
    for (auto *p : m_providers) {
        if (p->name() == name) return p;
    }
    return nullptr;
}

void ProviderRegistry::refreshAll() {
    for (auto *p : m_providers) p->refresh();
}

QString ProviderRegistry::apiKey(const QString &provider) const {
    const QString key = settingsKeyForProvider(provider);
    if (key.isEmpty()) return {};
    return QSettings(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid")).value(key).toString();
}

void ProviderRegistry::setApiKey(const QString &provider, const QString &value) {
    const QString key = settingsKeyForProvider(provider);
    if (key.isEmpty()) return;
    QSettings s(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
    s.setValue(key, value);
    s.sync();
}