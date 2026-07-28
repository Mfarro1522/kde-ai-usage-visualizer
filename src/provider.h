#pragma once

#include <QString>
#include <QDateTime>
#include <QObject>
#include <QColor>
#include <QList>
#include <QHash>

enum class ProviderState {
    Loading = 0,
    Active = 1,
    Error = 2,
    Unavailable = 3, // CLI missing / not signed in / coming soon — non-fatal
};

struct UsageLimit {
    Q_GADGET
    Q_PROPERTY(QString label MEMBER label)
    Q_PROPERTY(double used MEMBER used)
    Q_PROPERTY(double total MEMBER total)
    Q_PROPERTY(QString unit MEMBER unit)
    Q_PROPERTY(QString resetDescription MEMBER resetDescription)
    Q_PROPERTY(double percent READ percent)
    Q_PROPERTY(double remainingPercent READ remainingPercent)
public:
    QString label;
    double used = 0.0;
    double total = 0.0;
    QString unit;
    QString resetDescription;

    double percent() const {
        return (total <= 0) ? 0.0 : (used / total) * 100.0;
    }
    double remainingPercent() const {
        return 100.0 - percent();
    }

    bool operator==(const UsageLimit &other) const {
        return label == other.label && used == other.used
            && total == other.total && unit == other.unit
            && resetDescription == other.resetDescription;
    }
};
Q_DECLARE_METATYPE(UsageLimit)

struct UsageSnapshot {
    Q_GADGET
    Q_PROPERTY(QList<UsageLimit> limits MEMBER limits)
    Q_PROPERTY(QDateTime timestamp MEMBER timestamp)
public:
    QList<UsageLimit> limits;
    QDateTime timestamp;
};
Q_DECLARE_METATYPE(UsageSnapshot)

class Provider : public QObject {
    Q_OBJECT

    Q_PROPERTY(QString name READ name NOTIFY changed)
    Q_PROPERTY(QString displayName READ displayName NOTIFY changed)
    // brandIconPath is kept as the dark-asset alias for compatibility with
    // older QML. New views choose between the explicit light/dark paths.
    Q_PROPERTY(QString brandIconPath READ brandIconPath NOTIFY changed)
    Q_PROPERTY(QString brandIconLightPath READ brandIconLightPath NOTIFY changed)
    Q_PROPERTY(QString brandIconDarkPath READ brandIconDarkPath NOTIFY changed)
    Q_PROPERTY(QColor accentColor READ accentColor CONSTANT)
    Q_PROPERTY(int state READ stateInt NOTIFY stateChanged)
    Q_PROPERTY(QList<UsageLimit> limits READ limits NOTIFY dataChanged)
    Q_PROPERTY(QDateTime lastUpdated READ lastUpdated NOTIFY dataChanged)
    Q_PROPERTY(bool enabled READ isEnabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool available READ isAvailable NOTIFY availabilityChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusMessageChanged)
    Q_PROPERTY(QString authHint READ authHint CONSTANT)
public:
    explicit Provider(const QString &name, QObject *parent = nullptr);
    ~Provider() override = default;

    QString name() const { return m_name; }
    QString displayName() const;
    QString brandIconPath() const;
    QString brandIconLightPath() const;
    QString brandIconDarkPath() const;
    QColor accentColor() const;
    ProviderState state() const { return m_state; }
    int stateInt() const { return static_cast<int>(m_state); }
    QList<UsageLimit> limits() const;
    QDateTime lastUpdated() const { return m_snapshot.timestamp; }

    bool isEnabled() const { return m_enabled; }
    void setEnabled(bool on);
    /// Re-read enable flag from QSettings (Settings dialog is another process).
    void reloadEnabledFromSettings();

    /// True if credentials/CLI/process look usable right now (may still fail to fetch).
    bool isAvailable() const { return m_available; }
    QString statusMessage() const { return m_statusMessage; }
    virtual QString authHint() const { return {}; }

    Q_INVOKABLE virtual void refresh() = 0;
    /// Re-check CLI/credentials without a full fetch.
    Q_INVOKABLE virtual void recheckAvailability() {}

    /// Wall-clock (ms since epoch) at which the provider last entered the
    /// Loading state. The registry's resume watchdog reads this to detect
    /// providers stuck in Loading after a suspend or a hung network reply
    /// (which would otherwise keep refreshBusy true forever).
    qint64 refreshStartedAtMs() const { return m_refreshStartedAtMs; }

    /// Abort any in-flight fetch and leave the provider in a state from which
    /// refresh() can run again (Error). Releases the hung reply / process /
    /// PTY and clears the per-subclass fetching guard. The base implementation
    /// only clears the Loading-start timestamp; subclasses override to perform
    /// their own cleanup and should call Provider::forceAbort() first.
    virtual void forceAbort();

signals:
    void dataChanged();
    void stateChanged();
    void changed();
    void enabledChanged();
    void availabilityChanged();
    void statusMessageChanged();

protected:
    void setSnapshot(const UsageSnapshot &snapshot);
    void setState(ProviderState s);
    void setAvailable(bool ok);
    void setStatusMessage(const QString &msg);
    QColor m_accent = QColor("#7A69DB");

private:
    QString brandIconPathForTheme(const QString &theme) const;
    void loadCachedSnapshot();
    void saveCachedSnapshot() const;
    QString cachePath() const;

    QString m_name;
    ProviderState m_state = ProviderState::Loading;
    UsageSnapshot m_snapshot;
    bool m_enabled = true;
    bool m_available = false;
    QString m_statusMessage;
    /// Wall-clock at the last Loading transition (see refreshStartedAtMs()).
    qint64 m_refreshStartedAtMs = 0;
    /// Resolved brand-icon paths (cache hits only). QML queries
    /// brandIconPathForTheme() per repaint and the resolution probes up to ~96
    /// paths on the FS; caching the successful hits keeps that off the hot path.
    /// A package installed after startup still resolves on first success.
    mutable QHash<QString, QString> m_iconCache;
};
