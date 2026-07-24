#include "providerregistry.h"
#include "zaiprovider.h"
#include "minimaxprovider.h"
#include "codexprovider.h"
#include "claudeprovider.h"
#include "antigravityprovider.h"
#include "opencodeprovider.h"

#include "securesettings.h"
#include "logging.h"

#include <QFileSystemWatcher>
#include <QTimer>
#include <QFileInfo>
#include <QDir>
#include <QDateTime>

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
        // Also update busy count when a provider is enabled/disabled mid-flight
        connect(p, &Provider::enabledChanged, this, &ProviderRegistry::onProviderStateChanged);
        connect(p, &Provider::changed, this, &ProviderRegistry::providersChanged);
        // Track Loading transitions so refreshBusy reflects a real cycle
        // (PLAN §7.2 / Fase 3) instead of QML guessing with a timer.
        connect(p, &Provider::stateChanged, this, &ProviderRegistry::onProviderStateChanged);
    }

    autoEnableAvailable();

    // Bug B fix: providers start in Loading state (provider.h: m_state = Loading).
    // m_activeRefreshes was always 0 at construction, so first completion caused
    // a backwards 0->N transition and left refreshBusy stuck if a provider
    // remained Loading. Initialize to current count.
    m_activeRefreshes = 0;
    for (const auto *p : m_providers) {
        if (p->isEnabled() && p->state() == ProviderState::Loading)
            ++m_activeRefreshes;
    }

    setupSettingsWatcher();

    // A QML timer may not be delivered immediately after suspend/resume.
    // Keep a low-frequency wall-clock watchdog so a wake-up can force a
    // fresh cycle even when the previous provider operation was interrupted.
    m_lastWatchdogAtMs = QDateTime::currentMSecsSinceEpoch();
    m_resumeWatchdog = new QTimer(this);
    m_resumeWatchdog->setInterval(30000);
    m_resumeWatchdog->setTimerType(Qt::VeryCoarseTimer);
    connect(m_resumeWatchdog, &QTimer::timeout,
            this, &ProviderRegistry::onResumeWatchdog);
    m_resumeWatchdog->start();

    g_instance = this;
}

void ProviderRegistry::setupSettingsWatcher() {
    // QSettings does an atomic rename on save: it writes plasmoid.conf.NEW
    // and renames over plasmoid.conf. Watching the file itself therefore
    // stops firing after the first save. Watch the parent directory instead
    // and react to any change inside it.
    const QString cfgPath = SecureSettings::path();
    if (cfgPath.isEmpty()) {
        qCWarning(aiUsage) << "ProviderRegistry: cannot resolve settings path,"
                           << "external settings changes will not be detected";
        return;
    }
    const QString dir = QFileInfo(cfgPath).absolutePath();

    m_settingsWatcher = new QFileSystemWatcher(this);
    m_settingsWatcher->addPath(dir);

    // QFileSystemWatcher often emits directoryChanged twice in quick
    // succession (once for the temp file, once for the rename). Debounce
    // to a single notification 200ms after the last event.
    m_settingsDebounce = new QTimer(this);
    m_settingsDebounce->setSingleShot(true);
    m_settingsDebounce->setInterval(200);

    connect(m_settingsWatcher, &QFileSystemWatcher::directoryChanged,
            this, &ProviderRegistry::onSettingsDirChanged);
    connect(m_settingsDebounce, &QTimer::timeout, this, [this]() {
        // Before notifying, confirm our target file actually changed —
        // other writes in the directory are none of our business.
        syncEnabledFromSettings();
        emit settingsChangedExternally();
    });

    qCDebug(aiUsage) << "ProviderRegistry: watching" << dir << "for settings changes";
}

void ProviderRegistry::onSettingsDirChanged() {
    if (m_settingsDebounce)
        m_settingsDebounce->start();
}

void ProviderRegistry::onProviderStateChanged() {
    // Count enabled providers currently loading. We only care about the
    // busy/not-busy edge so QML binds a simple bool; the count itself is not
    // exposed. Counting only enabled providers prevents a disabled provider
    // stuck in Loading from keeping refreshBusy true (Bug B).
    int loading = 0;
    for (const auto *p : m_providers) {
        if (p->isEnabled() && p->state() == ProviderState::Loading)
            ++loading;
    }
    const bool wasBusy = m_activeRefreshes > 0;
    m_activeRefreshes = loading;
    if (wasBusy != (m_activeRefreshes > 0))
        emit refreshBusyChanged();
}

void ProviderRegistry::onResumeWatchdog() {
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const qint64 gap = now - m_lastWatchdogAtMs;
    m_lastWatchdogAtMs = now;

    // QElapsedTimer / monotonic timer values can pause while the machine is
    // suspended. A wall-clock gap tells us that the next refresh must not be
    // coalesced with the pre-suspend cycle.
    const bool resumedFromSleep = (gap < 0 || gap > 90000);

    // Independently of suspend, a provider can be stuck in Loading because its
    // QNetworkReply / QProcess / PTY never emits the completion signal (hung
    // socket, dead CLI, etc.). Those providers' own refresh() guards then
    // reject every subsequent refreshAll(), so refreshBusy never drops to
    // false and the popup spins forever. Force-abort anything that has been
    // Loading longer than its request could legitimately take.
    constexpr qint64 kStaleLoadingMs = 60000;
    const int aborted = abortStaleLoadingProviders(now, kStaleLoadingMs);

    if (resumedFromSleep) {
        qCWarning(aiUsage) << "ProviderRegistry: detected resume after" << gap
                           << "ms; forcing quota refresh";
        m_lastRefreshAtMs = 0;
        refreshAll();
    } else if (aborted > 0) {
        // A provider was hung while the machine was awake: start a fresh cycle
        // without waiting for the user to notice the spinner.
        qCWarning(aiUsage) << "ProviderRegistry: force-aborted" << aborted
                           << "stale provider(s); refreshing";
        m_lastRefreshAtMs = 0;
        refreshAll();
    }
}

int ProviderRegistry::abortStaleLoadingProviders(qint64 nowMs, qint64 staleThresholdMs) {
    int aborted = 0;
    for (auto *p : m_providers) {
        if (!p->isEnabled() || p->state() != ProviderState::Loading)
            continue;
        const qint64 startedAt = p->refreshStartedAtMs();
        if (startedAt <= 0 || nowMs - startedAt < staleThresholdMs)
            continue;
        qCWarning(aiUsage) << "ProviderRegistry: provider" << p->name()
                           << "stuck in Loading for" << (nowMs - startedAt)
                           << "ms; aborting";
        p->forceAbort();
        ++aborted;
    }
    return aborted;
}

void ProviderRegistry::autoEnableAvailable() {
    for (auto *p : m_providers) {
        const QString key = enableKey(p->name());
        if (!SecureSettings::contains(key)) {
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
    // Plasma can deliver several refresh triggers together (startup timer,
    // popup opening and external-settings notification). A completed CLI RPC
    // may be followed immediately by another trigger, so coalesce those
    // triggers into one cycle and leave a short quiet period after completion.
    // Use wall-clock time: unlike QElapsedTimer, it includes time spent asleep.
    constexpr qint64 kRefreshCoalesceMs = 15000;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (m_lastRefreshAtMs > 0 && now >= m_lastRefreshAtMs
        && now - m_lastRefreshAtMs < kRefreshCoalesceMs)
        return;
    m_lastRefreshAtMs = now;

    // Do not use the aggregate refreshBusy flag as an admission lock. A
    // provider can remain Loading if it was interrupted by suspend; its own
    // refresh() guard still prevents duplicate work, while allowing it to
    // recover a stale operation is what breaks the permanent busy loop.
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

void ProviderRegistry::recoverQuotas() {
    // Manually triggered recovery (the popup "Recover" button): abort every
    // provider currently in Loading — not only those past the staleness
    // threshold — so an obviously-stuck cycle is torn down right away.
    int aborted = 0;
    for (auto *p : m_providers) {
        if (p->isEnabled() && p->state() == ProviderState::Loading) {
            p->forceAbort();
            ++aborted;
        }
    }
    if (aborted > 0)
        qCWarning(aiUsage) << "ProviderRegistry: manual recover aborted"
                           << aborted << "provider(s)";
    // Bypass the refresh-coalesce window: the user explicitly asked for a
    // fresh cycle, regardless of how recently the last one started.
    m_lastRefreshAtMs = 0;
    refreshAll();
}

void ProviderRegistry::syncEnabledFromSettings() {
    for (auto *p : m_providers)
        p->reloadEnabledFromSettings();
    emit providersChanged();
}

QString ProviderRegistry::apiKey(const QString &provider) const {
    const QString key = settingsKeyForProvider(provider);
    if (key.isEmpty()) return {};
    return SecureSettings::value(key);
}

void ProviderRegistry::setApiKey(const QString &provider, const QString &value) {
    const QString key = settingsKeyForProvider(provider);
    if (key.isEmpty()) return;
    SecureSettings::setValue(key, value);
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
    return SecureSettings::value(key);
}

void ProviderRegistry::setSetting(const QString &key, const QString &value) {
    SecureSettings::setValue(key, value);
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
