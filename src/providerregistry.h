#pragma once

#include <QObject>
#include <QList>
#include <QDateTime>

#include "provider.h"

class QFileSystemWatcher;
class QTimer;

/// Holds all providers; exposes enabled subset + settings helpers to QML.
class ProviderRegistry : public QObject {
    Q_OBJECT

    Q_PROPERTY(QList<Provider*> providers READ providers NOTIFY providersChanged)
    Q_PROPERTY(QList<Provider*> enabledProviders READ enabledProviders NOTIFY providersChanged)
    /// True while at least one provider fetch triggered by refreshAll() is
    /// still in flight. The popup header binds to this so it can show a busy
    /// state and disable duplicate activations WITHOUT inferring it from
    /// per-provider state changes with a visual timer (PLAN §7.2 / Fase 3).
    Q_PROPERTY(bool refreshBusy READ refreshBusy NOTIFY refreshBusyChanged)
public:
    explicit ProviderRegistry(QObject *parent = nullptr);
    ~ProviderRegistry() override = default;

    static ProviderRegistry *instance();

    QList<Provider *> providers() const { return m_providers; }
    QList<Provider *> enabledProviders() const;
    bool refreshBusy() const { return m_activeRefreshes > 0; }

    Q_INVOKABLE Provider *providerByName(const QString &name) const;
    Q_INVOKABLE void refreshAll();
    Q_INVOKABLE void recheckAll();
    /// Abort any provider stuck in Loading (hung reply/process/PTY after a
    /// suspend or a stalled CLI) and immediately start a fresh cycle. This is
    /// what the manual "Recover" action invokes; it is safe to call even when
    /// refreshBusy is already true.
    Q_INVOKABLE void recoverQuotas();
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
    /// Emitted when the settings file changes on disk (written by the
    /// Settings dialog in another process). QML should call
    /// syncEnabledFromSettings() in response — the registry debounces
    /// multiple rapid notifications internally.
    void settingsChangedExternally();
    void refreshBusyChanged();

private:
    void autoEnableAvailable();
    void setupSettingsWatcher();
    void onSettingsDirChanged();
    /// Track in-flight fetches so refreshBusy reflects a real cycle. Called
    /// when a provider enters/leaves the Loading state due to our refreshAll().
    void onProviderStateChanged();
    void onResumeWatchdog();
    /// Abort providers that have been in Loading past the staleness threshold
    /// (covers both real suspend/resume and a hung reply while awake). Returns
    /// the number of providers that were force-aborted.
    int abortStaleLoadingProviders(qint64 nowMs, qint64 staleThresholdMs);

    QList<Provider *> m_providers;
    QFileSystemWatcher *m_settingsWatcher = nullptr;
    QTimer *m_settingsDebounce = nullptr;
    QTimer *m_resumeWatchdog = nullptr;
    qint64 m_lastRefreshAtMs = 0;
    qint64 m_lastWatchdogAtMs = 0;
    int m_activeRefreshes = 0;
};
