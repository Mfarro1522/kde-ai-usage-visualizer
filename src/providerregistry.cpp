#include "providerregistry.h"
#include "zaiprovider.h"
#include "minimaxprovider.h"
#include "codexprovider.h"
#include "claudeprovider.h"
#include "antigravityprovider.h"
#include "opencodeprovider.h"

#include <QSettings>

static ProviderRegistry *g_instance = nullptr;

static QString settingsKeyForProvider(const QString &provider) {
    if (provider == QLatin1String("Z.ai") || provider == QLatin1String("zai"))
        return QStringLiteral("zai_api_key");
    if (provider == QLatin1String("MiniMax") || provider == QLatin1String("minimax"))
        return QStringLiteral("minimax_api_key");
    return {};
}

static QString enableKey(const QString &name) {
    QString slug = name.toLower();
    slug.replace(QLatin1Char('.'), QLatin1String());
    slug.replace(QLatin1Char(' '), QLatin1String("_"));
    return QStringLiteral("provider_enabled_%1").arg(slug);
}

ProviderRegistry::ProviderRegistry(QObject *parent)
    : QObject(parent)
{
    m_providers.append(new ZaiProvider(this));
    m_providers.append(new MiniMaxProvider(this));
    m_providers.append(new CodexProvider(this));
    m_providers.append(new ClaudeProvider(this));
    m_providers.append(new AntigravityProvider(this));
    m_providers.append(new OpenCodeProvider(this));

    // Wire change signals so QML lists update
    for (auto *p : m_providers) {
        connect(p, &Provider::enabledChanged, this, &ProviderRegistry::providersChanged);
        connect(p, &Provider::changed, this, &ProviderRegistry::providersChanged);
    }

    autoEnableAvailable();
    g_instance = this;
}

void ProviderRegistry::autoEnableAvailable() {
    QSettings s(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
    for (auto *p : m_providers) {
        const QString key = enableKey(p->name());
        if (!s.contains(key)) {
            // First run: enable only if available (has key / CLI / process)
            p->recheckAvailability();
            p->setEnabled(p->isAvailable());
        }
    }
    emit providersChanged();
}

ProviderRegistry *ProviderRegistry::instance() {
    return g_instance;
}

QList<Provider *> ProviderRegistry::enabledProviders() const {
    QList<Provider *> out;
    for (auto *p : m_providers) {
        if (p->isEnabled())
            out.append(p);
    }
    return out;
}

Provider *ProviderRegistry::providerByName(const QString &name) const {
    for (auto *p : m_providers) {
        if (p->name() == name) return p;
    }
    return nullptr;
}

void ProviderRegistry::refreshAll() {
    // Settings dialog is a separate process — re-read enable flags from disk.
    for (auto *p : m_providers)
        p->reloadEnabledFromSettings();
    emit providersChanged();
    for (auto *p : m_providers) {
        if (p->isEnabled())
            p->refresh();
    }
}

void ProviderRegistry::recheckAll() {
    for (auto *p : m_providers) {
        p->reloadEnabledFromSettings();
        p->recheckAvailability();
    }
    emit providersChanged();
}

void ProviderRegistry::syncEnabledFromSettings() {
    for (auto *p : m_providers)
        p->reloadEnabledFromSettings();
    emit providersChanged();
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
    if (auto *p = providerByName(provider)) {
        p->recheckAvailability();
        if (p->isAvailable() && !p->isEnabled()) {
            // Don't force-enable if user disabled; just refresh availability
        }
        if (p->isEnabled())
            p->refresh();
    }
    emit providersChanged();
}

QString ProviderRegistry::setting(const QString &key) const {
    return QSettings(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid")).value(key).toString();
}

void ProviderRegistry::setSetting(const QString &key, const QString &value) {
    QSettings s(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
    s.setValue(key, value);
    s.sync();
    recheckAll();
    if (auto *p = providerByName(QStringLiteral("OpenCode"))) {
        if (p->isEnabled())
            p->refresh();
    }
}

bool ProviderRegistry::isProviderEnabled(const QString &name) const {
    if (auto *p = providerByName(name))
        return p->isEnabled();
    return false;
}

void ProviderRegistry::setProviderEnabled(const QString &name, bool on) {
    if (auto *p = providerByName(name)) {
        p->setEnabled(on);
        if (on)
            p->refresh();
        emit providersChanged();
    }
}
